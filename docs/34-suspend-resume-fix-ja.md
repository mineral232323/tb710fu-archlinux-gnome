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

## 追加修正（v4 / v5）— 復帰処理中の NULL 参照 2 件

初版（v3）の実機検証中に、復帰時の復旧処理でカーネル oops が 2 回発生した
（`system_wq` が詰まり、load が 16 まで上昇して SSH のシェルすら起動不能になった）。

### ① `nvt_update_firmware()` が `ts->mmap` を NULL 参照（v4 で修正）

```
[  904.664] fw health: touch FW dead, re-initialising
[  904.665] nvt_irq_enable 247: enable=0
[  905.096] Unable to handle kernel NULL pointer dereference at 0x00000000000000a4
            pc : nvt_update_firmware+0x5b0/0xf40 [nvt_36xxx]
            Workqueue: events nvt_fw_health_work
```

`nvt_ts_check_chip_ver_trim_loop()` はチップが応答しないと `ts->mmap = NULL` にする。
その直後に FW 再書き込みへフォールバックすると `ts->mmap->…` で落ちる。

**修正**: チップが応答しなかった場合は FW 再書き込みを行わない（次回ポーリングで再試行）。
`fw_broken && ts->mmap` の両方が真のときだけダウンロードする。

### ② `nvt_fw_alive_probe()` が `ts->mmap` を NULL 参照（v5 で修正）

```
[ 23:18:20] hw reinit: chip is not identified      ← ts->mmap = NULL
[ 23:18:22] Unable to handle kernel NULL pointer dereference at 0x0
            pc : nvt_fw_health_work+0xcc/0x278 [nvt_36xxx]
```

①で「チップが応答しない」ケースを放置するようにしたため、
2 秒後の次回ポーリングの `nvt_fw_alive_probe()`（`ts->mmap->EVENT_BUF_ADDR` を参照）で落ちる。

**修正**: `nvt_fw_alive_probe()` の先頭で `if (!ts->mmap) return -1;` を返し、
ヘルスワークも `ts->mmap` が NULL のときはプローブを飛ばして再初期化へ直行する。

### 教訓

- `ts->mmap` は「チップが応答した証拠」であり、`NULL` の間は **SPI 経由の FW 情報アクセスは
  すべて禁止**（probe / re-init / download のどれも）。
- PM コールバック（`.suspend` / `.resume`）では workqueue 操作・バスアクセス・
  `request_firmware()` を行わない。復旧は周期ポーリング側で行う。
- 検証は「復帰成功」だけでなく、**チップが応答しないケース**（パネル電源断中など）も
  必ず通すこと。

## 復帰時に画面を点けるフック（v5 と同時に導入）

電源キーで復帰したとき、そのキー入力はウェイクイベントとして消費され
GNOME に届かないことがあり、グリーターが blank のまま（パネル DPMS off）になる
ことがある。復帰後に合成入力 `KEY_WAKEUP` を 1 発だけ送って unblank を促す。

- `tools/steamos/display/tb-wake-unblank`（uinput で `KEY_WAKEUP` を送る）
- `tools/steamos/extra/etc/systemd/system-sleep/tb-wake-unblank.sh`
  （`post` で 0.5 秒後に実行。`systemctl suspend` 経由のサスペンドでのみ動作する）
- ログ: `journalctl -t tb-wake-unblank`

## 計測用ツール

`tools/steamos/display/tb-wake-watch`（+ `extra/etc/systemd/system/tb-wake-watch.service`）は
50 ms 間隔で `dpms` / `enabled` / バックライト値を `/run/tb-wake-watch.log` に記録する。
`/run` は tmpfs なのでサスペンドを跨いで残り、フラッシュへの書き込みもない。
サスペンド/復帰の前後関係は `journalctl -b -k -o short-monotonic` の
`PM: suspend entry/exit` と、このログの uptime を突き合わせて解析する。

## 実測（v5 導入後）

| テスト | 結果 |
|---|---|
| `rtcwake` 直書き（s2idle） | `PM: suspend exit` → タッチ再初期化 + FW 再書き込み **約 0.3 秒**。画面は On のまま |
| `systemctl suspend`（電源キーと同じ経路）+ RTC 復帰 | 復帰フック実行を確認（`tb-wake-unblank`）。タッチ復旧 **約 0.2 秒**。画面 On |
| 連続 2 回の電源キー サスペンド/復帰（v4 以前） | 画面 On まで 1.5 秒 / 10 秒とばらつき → **フックで unblank を保証** |
| oops | v5 導入後 0 件 |

## 実測（v5 + 復帰フック、実際の電源キー操作）

2026-11-08 13:14 の実機計測（`tb-wake-watch` 50 ms 間隔 + `journalctl -k -o short-monotonic`）:

| イベント | 時刻（uptime） | 復帰からの経過 |
|---|---|---|
| `PM: suspend entry (s2idle)` | 3692.5 | — |
| `PM: suspend exit`（復帰） | 3700.1 | 0 |
| 画面 DPMS On | 3700.8 | **+0.7 s** |
| `tb-wake-unblank`（KEY_WAKEUP 送出） | 13:14:36-37 | 復帰直後 |
| タッチ再初期化開始（`fw health: touch FW dead`） | 復帰 +0.3 s | — |
| FW 再書き込み成功 → タッチ有効 | 復帰 +0.5 s | **+0.5 s** |

- サスペンド入り: 電源キー押下（13:14:29 pre フック）→ `PM: suspend entry` 13:14:32（約 3 秒は
  GNOME のフェード/blank 等のユーザー空間処理）。
- 復帰後、画面・タッチとも **1 秒以内**に使用可能。
- グリーターは復帰後しばらく（約 30 秒）で再度 blank する。blank 中はタッチチップの電源が
  落ちるため `chip is not identified` のポーリングが続く（無害だがログが増えるので、
  次回はログの間引きを入れる予定）。


## 追加調査: 「画面が点かない」の正体は DSI/DPU の resume 不具合（2026-11-08 13:42）

復帰直後の実測は速い（画面 +0.7 s、タッチ +0.5 s）のに体感が遅いため、復帰後の
画面状態を追跡した。結果、**復帰して 7〜31 秒後に必ず `MDP FIFO underflow`
（`dsi_err_worker`）が発生し、パネルが Off になる**ことが判明した。

```
[1264.09] PM: suspend exit
[1271.36] dsi_err_worker: MDP FIFO underflow, sw_reset skipped (TB710FU)   ← +7.3 s
[1275.64] PM: suspend exit
[1284.40] MDP FIFO underflow                                                ← +8.8 s
[1288.66] PM: suspend exit
[1298.09] MDP FIFO underflow                                                ← +9.4 s
[1302.33] PM: suspend exit
[1333.25] MDP FIFO underflow                                                ← +30.9 s
```

つまり「復帰 → 画面が点く → 数秒〜30 秒で画面が落ちる → ユーザーは電源キーを押す →
（グリーター/セッションでは）それはサスペンドになる → また復帰…」の往復が
「画面まで 5 秒 / タッチまで 9 秒」の実体。

追加で判明した点:

- 復帰のキー入力は GNOME に届き、`gsd-media-keys` が **その場で再度 suspend を要求**する
  ことがある（`Power key pressed short.` → `suspend requested from client gsd-media-keys`）。
  画面が 0.5 秒だけ点いて消える現象はこれ。
  → 復帰直後 3 秒間は `systemd-inhibit --what=sleep --mode=block` でサスペンドを抑止する
  ガードを入れた（`tb-wake-unblank.sh`）。
- グリーターの 30 秒消灯は `dconf` で無効化した
  （`tools/steamos/extra/etc/dconf/db/gdm.d/99-tb710fu-no-blank`）。
- 残る根本原因は **msm DPU/DSI の resume 不具合（FIFO underflow）** で、
  [25](25-display-recovery-ja.md) の既知の黒画面問題と同根。当時の回避策は
  `tb-screen-reset`（suspend→resume で復旧）だが、根本修正はディスプレイドライバ側の作業が必要。

## 結論: 体感の「5 秒 / 9 秒」の正体はグリーターの 30 秒消灯（2026-11-08 13:52）

計測の結果、**画面点灯から正確に 30.25 秒後に DPMS Off**（2 回連続で同値）していた。
0.6 秒後に出る `MDP FIFO underflow` は「画面を消した後の後始末」であって原因ではない
（順序は Off → underflow）。

```
5327.63 On  enabled   ← 復帰（13:41:43）
5357.88 Off disabled  ← ちょうど +30.25 秒
[13:42:14.5] dsi_err_worker: MDP FIFO underflow
```

ユーザーの操作は次の往復になっていた:

1. グリーターが 30 秒で消灯 → 画面が真っ暗
2. 点けようと電源キーを押す
3. **グリーターでは電源キー = サスペンド**（`gsd-media-keys` が suspend を要求）→ 画面は点かない
4. もう一度押して復帰（画面 +0.7 秒 / タッチ +0.5 秒）→ また 30 秒後に消灯
5. さらに、復帰のキー入力自体が GNOME に届いて **その場で再サスペンド**することがあり、
   画面が 0.5 秒だけ点いて消える

### 対策（実機適用済み）

- **グリーターの消灯を無効化**: `/etc/dconf/db/gdm.d/99-tb710fu-no-blank`
  （`org/gnome/desktop/session idle-delay=uint32 0`）
  - グリーターは systemd の **DynamicUser**（uid 60578）で動くため dconf の反映には
    `systemctl restart gdm` が必要
  - 反映後、計測で **95 秒以上 On のまま**（従来は 30 秒で Off）を確認
- 復帰直後 3 秒間のサスペンド抑止（`systemd-inhibit --what=sleep --mode=block`、sleep フック内）
- 復帰時の `KEY_WAKEUP` 送出（compositor の unblank）

### 注意

- `systemctl restart gdm` は既存のユーザーセッションを終了させる（今回は uid 1001 の
  セッションが終了した）。
- ユーザーセッション側は `idle-delay=0` が設定済みだったため、ログイン後は 30 秒消灯は起きない。
