# 33. サスペンド中の PD 充電器接続で再起動する問題の修正 — 2026-11-08

[32](32-suspend-charging-reset-ja.md) で記録した「サスペンド中に PD 充電器を挿すと
ハードリセット」を、**カーネルの pmic_glink を修正して解決**した。

## 方式

`pmic_glink`（built-in）に「サスペンド中はクライアント通知をキューに貯め、
レジューム後に配信する」処理を追加した。

```c
/* drivers/soc/qcom/pmic_glink.c */
struct pmic_glink {
	...
	bool suspended;          /* .prepare() で true、.complete() で false */
	spinlock_t defer_lock;
	struct list_head deferred;
};

struct pmic_glink_deferred { struct list_head node; u32 owner; u32 len; u8 data[]; };
```

- `.prepare`: `pg->suspended = true`
- `rpmsg_callback`: `suspended` ならメッセージを `kmalloc` してコピーし `deferred` に追加、
  `pm_wakeup_dev_event(dev, 0, true)` でレジュームを要求（**停止中バスへのアクセスを防ぐ**）
- `.complete`: `suspended = false` にして溜めたメッセージを通常のディスパッチで配信

これにより、サスペンド中に届いた UCSI/altmode/battmgr 通知が
**停止中の I2C/UCSI デバイスへワーカーを走らせない**。

## ビルドと適用

```
# カーネルツリーで
python3 tools/steamos/patches/pmic_glink-suspend-defer-tb710fu.py
make -s LOCALVERSION= Image -j"$(nproc)"
# ブートイメージ再パック（kShimC + Image + DTB）
python3 work/kshim-build/pack_boot_kshim.py ... --linux arch/arm64/boot/Image
# 書き込み
dd if=boot_b-arch-pmicglink.img of=/dev/sde41 bs=1M conv=fsync
```

- 生成物: `work/arch/Image-pmicglink`、`work/arch/boot/boot_b-arch-pmicglink.img`
  （sha256 `52b6c8793cc4bbe0d8a9f786779b146bbfcf47715f35c04730ce56a11059ac14`）

## 検証（実測）

| テスト | 結果 |
|---|---|
| 充電器なしで suspend → その状態で PD 充電器を接続 | ✅ **約 60 秒で復帰（再起動せず）**、`online=1` / `Charging` を確認 |
| uptime | 238 → 298 と**継続**（リセットではない） |
| suspend 前後フック | `pre` / `post` ともに記録 |
| 充電器を挿してから suspend（従来の安定ケース） | 変更なしで安定 |

- 動作: サスペンド中に充電器を挿すと**自動的に復帰**する（充電状態を反映するため）。
  従来の「リセット→Android フォールバック」は解消。

## 注意

- 以前の試験で入れた `ucsi_glink` の wakeup パッチと、`qcom_glink_smem` の全メッセージ
  wakeup パッチは**採用していない**（後者は約 60 秒で勝手に復帰する副作用があった）。
  適用したのは `pmic_glink` の遅延配信のみ。
- 本修正は**カーネル Image の変更**なので、今後のカーネル再ビルド時も
  `pmic_glink-suspend-defer-tb710fu.py` を再適用すること。
- パッチは `tools/steamos/patches/pmic_glink-suspend-defer-tb710fu.py` に保存。

## サイレント充電（既定）— 2026-11-08 追加

サスペンド中に充電器を挿しても**画面を点けずに充電だけ**できるようにした（既定）。

- `pmic_glink` のモジュールパラメータ `tb_defer_wake`（既定 0）で制御
  - `0`（既定）: 通知はキューに貯めるだけで**復帰しない**。ユーザーが起こしたときに配信
  - `1`: 従来どおり通知で即復帰（`pmic_glink.tb_defer_wake=1` をカーネル cmdline に、
    または `/sys/module/pmic_glink/parameters/tb_defer_wake` に書き込み）
- 実測（`tb_defer_wake=0`）: 充電器なしで suspend → サスペンド中に PD 充電器を接続 →
  **画面は点かず、3 分後の RTC 復帰までサスペンド継続**（`PM: suspend entry 09:19:05 → exit 09:22:10`）。
  復帰後は `online=1` / PD 8.7V で充電され、再起動なし（uptime 継続）
- 充電そのものは PMIC/ADSP 側が処理するため、サスペンド中も進行する
- 生成物: `boot_b-arch-pmicglink-silent.img`
  （sha256 `4982dd4b632e83be790d21460c6d229c29a2906753fa8187a86c08b9f4b508fb`）
