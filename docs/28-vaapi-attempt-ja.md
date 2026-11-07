# 28. Qualcomm VA-API（qcom-va-driver）試行と結果 — 2026-11-06

## 背景

- Chromium の `chrome://gpu` で **Video Decode: Software only**
- Qualcomm が最近サポートを進めている **qcom-va-driver**（VA-API を V4L2 stateful M2M 経由で提供）が
  公開されている（[radxa-pkg/qcom-va-driver](https://github.com/radxa-pkg/qcom-va-driver)、Debian にも 1.1.0 が
  NEW キュー通過。作者: Xilin Wu / Qualcomm）
- 「Iris HFI Gen2」前提で、SC8280XP と X1E80100 でテスト済み。SM8650（Iris VPU33）は未検証

## 実施したこと

1. **qcom-va-driver のビルド**（実機 aarch64、meson）
   - `meson setup build -Dcdsp_vpp=disabled && ninja -C build` → `qcom_drv_video.so`
   - `/usr/lib/dri/qcom_drv_video.so` に配置、`LIBVA_DRIVER_NAME=qcom`
2. **カーネル iris へ VA-API 用 5 パッチをバックポート**
   - リポジトリ同梱の `patches/0001..0005` を適用（1 本の enum hunk だけ手動修正）
     - decode-order output (HFI gen2) / larger capture buffer pools / deblocking controls /
       error-buffer timestamps / recycle non-display pictures
   - `qcom-iris.ko` を再ビルドして配置（`/root/qcom-iris.ko.bak` に旧版バックアップ）
3. **検証**
   - `vainfo`: `Driver version: Iris V4L2 stateful VA-API backend` で
     H.264 (CB/Main/High), HEVC (Main/Main10), VP9 (P0/P2), AV1 (P0) を認識 ✅
   - ffmpeg `-hwaccel vaapi`: H.264/HEVC/VP9 で成功（rc=0）
   - Firefox 159（VA-API 有効化）: `iris-vaapi: initial SOURCE_CHANGE timeout (VA status 0x26)` で失敗
   - Chromium 156 (Arch): **libva をロードせず VA-API 未使用**（strace で確認。V4L2 はカメラ列挙で
     O_RDONLY するだけ）

## 性能測定

| 方式 | 1080p 8 秒のデコード時間 |
|---|---|
| ffmpeg VA-API (`-hwaccel vaapi`) | **5.46 秒**（実時間より遅い） |
| ffmpeg ソフトウェア | 0.18 秒 |
| GStreamer stateful V4L2 (`v4l2h264dec`) | 0.2 秒（25 倍速） |

→ VA-API 経由は**コピー過多で実用速度にならない**（zero-copy 未達、SOURCE_CHANGE 待ち等）。

## 結論

- qcom-va-driver は **SM8650 でも「ロード・初期化」は可能**（vainfo が通る）が、
  **実用的な速度・安定性には未達**（Firefox はタイムアウト、速度はソフト以下）
- Chromium は Arch のビルドが VA-API を使わないため、どちらにせよ現状では不可
- グローバルな `LIBVA_DRIVER_NAME=qcom` は**無効化**（`20-vaapi.conf.disabled`）。
  パッチ済み `qcom-iris.ko` は残す（GStreamer 側の安定性向上のため）
- **動画再生の HW デコードは GStreamer 経由（GNOME Web / gst-play / totem）が最適**のまま

## 副次的な問題（重要）

- 再起動後、NVT タッチの probe が **`chip is not identified`（-22）で失敗**することがある
  （表示初期化との順序競合）。復旧: `modprobe -r nvt_36xxx; modprobe nvt_36xxx`
  - 恒久対策案: 表示初期化後に NVT をロードする仕組み（`tb-native-display` の後段に
    `modprobe nvt_36xxx` を追加する等）

---

## その後: 元に戻した（2026-11-06 22:10）

- VA-API 版 `qcom-iris.ko` は**在庫（パッチ前）に戻した**（`/root/qcom-iris.ko.bak`、sha256 先頭 `043d09…`）
  → 再起動後、GStreamer stateful V4L2 の HW デコードは正常（`Got EOS`）に復帰
- `/usr/lib/dri/qcom_drv_video.so` は残置、`LIBVA_DRIVER_NAME` のグローバル設定は無効化、
  Chromium の追加フラグも元に戻した
- 記録: `28`、パッチは `work/arch/iris-va-patches/` に保存（将来カーネルを上げた際に再試行可能）

## 追加: NVT タッチの boot 時 probe 失敗を自動復旧

- 症状: 起動後 `NVT-ts spi0.0: probe with driver NVT-ts failed with error -22`
  （`chip is not identified`）→ タッチ・ペンが使えない。`modprobe -r/insmod nvt_36xxx` で復旧
- 原因: パネル電源/表示初期化より先に NVT probe が走る競合（iris 有効化以降に再発しやすくなった）
- 対策: `tb-touch-recover.service`（graphical.target、display-manager の 8 秒後に実行）を追加。
  ドライバが未バインドなら最大 5 回まで `modprobe -r/insmod nvt_36xxx` を試す
  - スクリプト: `/usr/local/sbin/tb-touch-recover`
  - ユニット: `/etc/systemd/system/tb-touch-recover.service`（enabled）

## 追加: Android フォールバックからの復帰手順

起動失敗時に ABL が Android（slot a）へフォールバックすることがある。復帰:

```bash
adb devices                       # Android が見えることを確認
adb reboot bootloader             # fastboot へ
fastboot --set-active=b           # Arch（boot_b）を有効化
fastboot reboot
```

---

## 追記: Thorium で実用化（2026-11-06 23:0x）

VA-API 試行の結論「実用速度に達しない」は **純正 Chromium / Firefox では** という条件付きだった。
**Thorium Browser（VA-API 入り arm64 ビルド）** では、`tb_poll_off` 問題とは別に
**iris の decode-order パッチが必要**というメッセージ（`Iris decode-order patch required`）を確認し、
パッチ版 iris + qcom-va-driver + Thorium の組み合わせで **HW デコードが実用速度で動作**した。
詳細は [30-thorium-vaapi-success-ja.md](30-thorium-vaapi-success-ja.md) を参照。
