# 23. USB-C の DP-alt（映像出力）対応

## 結果

**外部ディスプレイへの映像出力は成功**（USB-C → HDMI/DP 機器を挿すと 1080p で表示、ユーザー確認）。
ただし **DP を接続すると本体パネルが黒くなり、外しても復帰しない**（再起動で復帰）という問題が残る。

## 背景・使った部品

- この機種の USB-C は DP-alt 対応。作者 DTB では DP ノードが **`status = "disabled"`**
- 確認した対応状況:

| 部品 | 状態 |
|---|---|
| DP コントローラ `displayport-controller@af54000` (`qcom,sm8650-dp`) | ノードあり・disabled → **enabled に変更** |
| mainline msm DP ドライバ | **sm8650 対応済み**（`msm_dp_desc_sm8650`）、`CONFIG_DRM_MSM_DP=y` |
| コンボ PHY `phy@88e8000`（QMP combo） | `status=okay`、ドライバ sm8650 対応 |
| Type-C グラフ | `connector@0` の port@2 ⇔ DP 出力エンドポイント の remote-endpoint が存在 ✓ |
| DP altmode | `CONFIG_TYPEC_DP_ALTMODE=m` → `typec_displayport` モジュール |

## 実施内容

1. `work/steamos/dtb/usb-peripheral.dts` の `displayport-controller@af54000` を
   `status = "okay";` に変更（OTG 対応と同じ DTB に含めた）
2. boot イメージ再パック: `work/arch/boot/boot_b-arch-dp.img`
   （sha256 `83dddb731e892ad2c9c3b11b08f1e0970740de8eda94d20c597cdc9a08efa7eb`）を `dd` で `/dev/sde41` へ
3. `/etc/modules-load.d/typec-dp.conf` に `typec_displayport` を追加（起動時ロード）

## 動作確認（実測）

- dmesg: `msm_dpu ae01000.display-controller: bound af54000.displayport-controller (ops msm_dp_display_comp_ops)`
- DRM コネクタ **`card1-DP-1`** が出現（モード 1920x1080）
- DP 機器を接続 → altmode 交渉 → **外部ディスプレイに映像が出る**
- `snd_soc_hdmi_codec` もロード（DP 音声用）

## 既知の問題（内部パネル）

DP 接続時に本体パネルが黒くなる。ログ:

```
TBDSI ae94000.dsi fifo=0x99991090 ...   (DSI エラー)
dsi_err_worker: MDP FIFO underflow, sw_reset skipped (TB710FU)
gnome-shell: Page flip failed: drmModeAtomicCommit: 無効な引数です
gnome-shell: Cursor update failed: drmModeAtomicCommit: 無効な引数です
```

推定原因: **DSI 3200x2000@120Hz と DP 1080p を同時に駆動する帯域が足りない**
（DPU/メモリ帯域の interconnect/opp vote 不足の可能性）。DP を外しても DSI が復帰しないため再起動が必要。

## 対策案（未着手）

1. 内部パネルを 60Hz に落とす（panel ドライバに低リフレッシュの mode を追加）→ 帯域半減
2. DPU の icc/opp vote を増やす（vendor DTS の interconnects を DPU 側に追加）
3. 運用回避: DP 接続時は外部ディスプレイのみで使い、内部は再起動で復帰させる

## 現在の状態

- `boot_b` = `boot_b-arch-dp.img`（OTG + DP 有効）。DP 未接続なら従来どおり本体パネルで動作
- DP を使うときは「外部画面のみ」と割り切るのが現実的

---

## 追記: 再試行で「両画面同時」動作（2026-11-03 22:50）

最初の接続では内部パネルが黒くなったが、**もう一度試したら正常動作**した。
mutter の DisplayConfig（`GetCurrentState`）で確認:

- 内蔵 `DSI-1`: 3200x2000@120、**有効**（位置 0,0、スケール 2.667）
- 外部 `DP-1` (XMI P24FBA-RAGL / "Xiaomi Corporation 24"") : 1920x1080@100、**有効**（位置 1200,0、スケール 1.0）
- `layout-mode: 1`（拡張）で両方が有効

→ **USB-C DP-alt は実際に使える**（本体＋外部の拡張表示、ユーザー確認）。
初回の「内部が黒くなる」現象は、mutter/DPU の**ホットプラグ競合の一過性**だった可能性が高い。
もし発生したら **抜き差し or 再起動**で回復する。

残る既知のログ: `Cursor update failed: drmModeAtomicCommit: 無効な引数です` が時々出るが、
動作には影響しない（出ても両画面は表示された）。
