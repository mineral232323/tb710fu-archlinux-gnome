# 34. サスペンド復帰の高速化と復帰後タッチ復旧 — 2026-11-08

[32](32-suspend-charging-reset-ja.md) / [33](33-suspend-charging-reset-fix-ja.md) で
「サスペンド中に PD 充電器を挿すと再起動」を直した後も残っていた
**「サスペンドの復帰が遅い」** という体感を計測し、原因を 2 つ特定して修正した。

## 症状（ユーザー体感）

- 電源キーでサスペンド → 復帰に数秒かかる
- 復帰後しばらくタッチが効かない（画面は出ているのに操作できない）
- サスペンド入りも遅い（電源キーを押してから実際に眠るまで待たされる）

## 計測（修正前）

`rtcwake -m mem -s 6` で計測（`/sys/power/pm_print_times` 有効化）。

| 区間 | 実測 |
|---|---|
| サスペンド入り（`PM: suspend entry` → `Suspending console(s)`） | **4.24 s** |
| カーネル復帰（resume 全デバイス + `PM: suspend exit`） | 約 **20 ms**（最長は ath12k の 15.6 ms） |
| 復帰後のタッチ | **復旧しない**（`fw health: touch FW dead` が 5.8 秒ごとに永久リトライ） |

つまり「復帰が遅い」の実体は
**(1) サスペンド入りに毎回 4.2 秒かかっている**、
**(2) 復帰後タッチが死んでいて操作できない**、の 2 点で、カーネルの resume 自体は速かった。

## 原因 1: サスペンド前のファイルシステム同期（4.2 秒）

このカーネル（7.2.6）は `sync_on_suspend` が既定で有効で、
`enter_state()` → `pm_sleep_fs_sync()` が毎回 4.2 秒かかっていた
（`PM: suspend entry` と `Freezing user space processes` の間が毎回 4.24 秒で一定）。

```
PM: suspend entry (s2idle)          442.62
（4.24 秒の空白＝pm_sleep_fs_sync）
Freezing user space processes       446.86
```

`echo 0 > /sys/power/sync_on_suspend` で **4.2 s → 12 ms** になることを確認。

## 原因 2: 復帰後に NT36532 タッチ FW が死ぬ

復帰のたびに Novatek NT36532 の FW ハンドシェイクが応答しなくなり、
ドライバのヘルスチェックが `fw health: touch FW dead` を出して
**FW の再ダウンロードを試みるが必ず失敗**していた（`nvt_check_fw_reset_state failed (-1)`）。
タッチ IRQ も止まり、そのセッション中はタッチ不能（再起動するまで復旧しない）。

```
+1.697s  fw health: touch FW dead, re-flashing
         nvt_check_fw_reset_state failed (-1)     ← 永久に失敗
+5.78s   fw health: touch FW dead, re-flashing
```

起動直後にも同じ状態になることがある（DSI ホストの boot-window リセット、
[docs/25](25-display-recovery-ja.md) の黒画面対策で入れた `dsi_sw_reset` 経路）。

**原因**: パネル/DSI の電源シーケンスでタッチチップの SPI インターフェースが
wedged 状態になり、ブートローダのハンドシェイクが完了しない。
この状態からの FW ダウンロードは成功し得ない。
probe() が行っている **RESX パルス + チップ ID 再検出**だけが復旧手段。

## 原因 3（計測中に判明）: `deep` サスペンドの罠

再起動直後の `/sys/power/mem_sleep` は **既定で `deep`**。
systemd 経由のサスペンド（電源キー）は
`/etc/systemd/sleep.conf.d/10-tb-s2idle.conf`（`MemorySleepMode=s2idle`）で
s2idle に切り替わるため問題ないが、**`/sys/power/state` に直接 `mem` を書く経路
（`rtcwake`、一部のテスト、外部ツール）は deep サスペンドに入り、この機種の
ファームでは復帰せずハングする**（画面は消えたまま無応答、電源ボタン長押しが必要）。

対策として、起動時に `mem_sleep` を `s2idle` に固定する systemd ユニットを追加した。

## 修正

### A. タッチドライバ（`nvt_36xxx` モジュール）

`drivers/input/touchscreen/NT36XXX_SPI/nt36xxx.c`
（パッチ: `tools/steamos/patches/nvt-touch-resume-reinit-tb710fu.py`）

1. `nvt_hw_reinit_locked()` を追加
   - RESX を 20 ms ロー → ハイにパルス
   - `nvt_ts_check_chip_ver_trim_loop()` でチップ ID 再検出
   - `nvt_get_fw_info()` で FW 情報を再取得（壊れていれば -1 を返す）
2. `nvt_fw_recover()`: irq を止め `ts->lock` の下で再初期化。
   失敗時のみ従来の `nvt_update_firmware()`（FW 再書き込み）にフォールバック。
3. `nvt_fw_health_work()`: 再書き込みではなく上記の再初期化を使う。
   サスペンド中（`dev_pm_suspend`）は SPI に触らない。
   ポーリング周期を **5 s → 2 s** に短縮（復帰後すぐ復旧させるため）。
4. `.resume` では**バスに触らない**（下記の失敗を踏まえた設計）
5. `nvt_ts_remove()` / `nvt_ts_shutdown()` の
   `platform_device_unregister(nvt_ts_pdev)` を削除。
   kzalloc で手作りした platform_device は driver core が解体できず、
   `dpm_sysfs_remove()` → `sysfs_unmerge_group()` でカーネル oops する
   （調査中に `modprobe -r nvt_36xxx` で実際に oops した）。

**設計上の注意（一度失敗した点）**: 当初 `.resume` から直接再初期化＋FW 再書き込みを
呼んだところ、dpm resume 中は workqueue が凍結中かつユーザー空間も未 thaw のため
`request_firmware()` がデッドロックし、サスペンドから復帰できなくなった。
**PM コールバックでは SPI も firmware request も行わない**こと（周期ポーリング側で行う）。

### B. サスペンド設定（systemd）

`tools/steamos/extra/etc/systemd/system/tb-sync-on-suspend-off.service`
（`/etc/systemd/system/` に配置、有効化済み）

```ini
ExecStart=/bin/sh -c '[ -w /sys/power/mem_sleep ] && echo s2idle > /sys/power/mem_sleep || true'
ExecStart=/bin/sh -c '[ -w /sys/power/sync_on_suspend ] && echo 0 > /sys/power/sync_on_suspend || true'
```

- `mem_sleep` を **s2idle 固定**（deep ハングの再発防止）
- `sync_on_suspend=0`（サスペンド入りの FS 同期をスキップ）
- 既存の `/etc/systemd/sleep.conf.d/10-tb-s2idle.conf`（`MemorySleepMode=s2idle`）はそのまま

## 検証（実測）

モジュール `nvt_36xxx.ko` sha256 `fe6d7aed…`（2026-11-08 11:15 時点で実機に導入）。

| テスト | 結果 |
|---|---|
| サスペンド入り（`rtcwake -m mem`、計測 1 回目） | **23 ms**（4.24 s → 23 ms） |
| サスペンド入り（2・3 回目） | 実質 0 ms（同期なし） |
| カーネル復帰（`Restarting tasks` → `PM: suspend exit`） | **8〜13 ms** |
| 復帰後のタッチ復旧 | `PM: suspend exit` から **0.09〜0.30 s** で検知、
  RESX + チップ再検出 + FW 再書き込み（0.20〜0.22 s）を経て **約 0.3〜0.5 s** で復旧 |
| 3 回連続サスペンド/復帰 | すべて成功、再起動なし（boot_id 不変、uptime 継続） |
| 画面 | サスペンド前 On → 復帰後 On（消えたままにならない） |
| 復帰後の FW | `/proc/nvt_fw_version` = `fw_ver=22, x_num=60, y_num=40` |

## 注意

- 本修正は **カーネルモジュールの変更**なので、今後のカーネル再ビルド時も
  `nvt-touch-resume-reinit-tb710fu.py` を再適用すること。
  適用後は `make modules` → 生成した `nvt_36xxx.ko` を rootfs の
  `/lib/modules/7.2.6-tb710fu/kernel/drivers/input/touchscreen/NT36XXX_SPI/` に置き、
  `depmod -a` して再起動。
- `modprobe -r nvt_36xxx` は**サポート外**（手作り platform_device が残るため
  再 probe が失敗する）。`tb-touch-recover.service` は起動時にドライバが
  バインドされていない場合のみ動作する。
- 復帰ごとに FW 再書き込み（約 240 KB、0.2 秒）が走る。チップのフラッシュ寿命には
  十分余裕があるが、更に短縮したい場合は「RESX パルス後に FW 情報が有効なら
  再書き込みを省略する」最適化が可能（未実装）。
- **`deep` サスペンドは使わないこと**（ハングする）。`mem_sleep` は起動時に
  s2idle 固定にしてある。
