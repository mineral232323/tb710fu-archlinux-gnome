# 32. サスペンド中に PD 充電器を挿すと再起動する問題 — 2026-11-08

## 症状

- **充電器を挿さずにサスペンド**し、その状態で **PD 充電器を挿す**と、約 40〜60 秒後に
  ハードリセット（パニックではなく電源断相当）→ 再起動。繰り返すと ABL のリトライを使い切り、
  **Android（ZUXOS）へフォールバック**する
- **PD ではない充電器**（5V のみ）なら問題が出にくい（ユーザー報告）
- **充電器を挿してからサスペンド**する場合は安定（3 分・10 分の suspend を実測し、正常復帰）

## 証拠

- `journalctl -b -1` は `PM: suspend entry (s2idle)` の直後で途切れ、`post` 側の記録が無い
- クラッシュ記録（pstore/ramoops）は空 → カーネルパニックではなく**ハードリセット**と推定
- 自作のサスペンド前後ログ（`/usr/lib/systemd/system-sleep/tb-suspend-log.sh`）でも、
  失敗時は `pre` のみで `post` が無い
- 発生時刻の直前に PD 充電器の接続（UCSI 通知）がある

## 原因の推定

- `pmic_glink` の GLINK IRQ は **`IRQF_NO_SUSPEND`** で、サスペンド中でも通知が届く
- s2idle 中に届いた通知は、クライアント（`pmic_glink_altmode` の I2C アクセス、UCSI など）の
  ワーカーを **デバイスが停止したまま**実行させうる → 停止中バスへのアクセスでハング
- その結果、APSS ウォッチドッグ/PMIC リセットで再起動、という流れ
- 上流でも同種の問題が議論されている:
  - `soc: qcom: pmic_glink: Fix device access from worker during suspend`（RFC, 2025-01）
  - `usb: typec: ucsi: ucsi_glink: Prevent suspend during UCSI notification handling`（2026-07）
  - `soc: qcom: pmic_glink: Report wakeup events on behalf of clients`（RFC, 2026-10）

## 試したこと

| 試行 | 結果 |
|---|---|
| UCSI glink に `pm_wakeup_ws_event()` を追加（上流 2026-07 パッチのバックポート） | ❌ リセットは再発（約 50 秒後） |
| `qcom_glink_smem` で全メッセージにウェイク（`device_init_wakeup` + `enable_irq_wake` + `pm_wakeup_dev_event`） | ❌ 逆効果。約 60 秒おきに勝手に復帰し、ADSP の `Handover signaled` スパムが発生。サスペンドが成立しなくなった |
| `pmic_glink`（built-in）に wakeup を追加 | ⏸ カーネル本体の再ビルドが必要なため未実施（将来の候補） |

→ いずれも在庫版に戻した。パッチの成果物は `work/arch/ucsi_glink-wakeup.ko` /
`work/arch/qcom_glink_smem-wakeup.ko`、実機の旧版は `/root/*.ko.bak` に保存。

## 回避策（現状の推奨）

1. **充電器を挿してからサスペンドする**（最も確実。実測で安定）
2. 充電器なしでサスペンドする場合、**サスペンド中に PD 充電器を挿さない**
   - 挿す必要があるなら **PD 非対応の 5V 充電器**を使う、または一度起こしてから挿す
3. 再起動ループで Android に落ちた場合の復帰:

```bash
adb reboot bootloader
fastboot --set-active=b
fastboot reboot
```

## 今後の本命修正

- `pmic_glink` をバスドライバ的にし、**サスペンド中はクライアント通知をキューに貯めて
  レジューム後に配る**（上流の RFC の方向性）
- または「通知で中断し、ワーカー実行前に必ずレジュームさせる」glink wakeup 設計
- どちらも `pmic_glink` が built-in のため**カーネル Image の再ビルド＋flash**が必要
