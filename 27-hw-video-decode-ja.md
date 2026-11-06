# 27. ハードウェア動画デコードの有効化（iris / VPU33）— 2026-11-06

## 背景

- Chromium の `chrome://gpu` で **Video Decode: Software only**、`Video Acceleration Information` が空
- 原因は「ハードウェアデコーダのドライバが無い」こと（VA-API 前提の Chromium から見ても、
  `/dev/video*` が存在しないため V4L2 デコーダも無い）

## 調査結果（ドライバは既に上流にあった）

| 項目 | 状態 |
|---|---|
| カーネル config | `CONFIG_VIDEO_QCOM_VENUS=m`, `CONFIG_VIDEO_QCOM_IRIS=m`（両方ビルド済み） |
| SM8650 のドライバ | mainline **iris** ドライバが `qcom,sm8650-iris` に対応（`iris_platform_sm8650.h` / `sm8650_data`） |
| DTB | `video-codec@aa00000`（compatible `qcom,sm8650-iris`）は存在するが **`status = "disabled"`** |
| ファーム | `qcom/sm8650/xiaoxin/gt/vpu33_4v.mbn` が実機に配置済み（2.3 MB） |
| GStreamer | `gst-plugins-bad` の `v4l2codecs` プラグインは**要素 0 個**（Arch ビルドでは stateless デコーダ無し） |

## 実施

1. DTB の `video-codec@aa00000` を **`status = "okay"`** に変更
2. boot イメージ再パック: `work/arch/boot/boot_b-arch-iris.img`
   （sha256 `b696a5fb22c032c8dc04dacfc3ca65260fc753bca845e737924f5d1b7a35cbea`）を `/dev/sde41` に `dd`
3. 再起動（モジュール `qcom_iris` は modalias で自動ロード）

## 結果（実測）

```
/dev/video0 : Iris Decoder  (H.264 / HEVC / VP9 / AV1, Memory-to-Memory Multiplanar)
/dev/video1 : Iris Encoder
```

- dmesg: `platform aa00000.video-codec: Adding to iommu group 9`、`qcom_iris` ロード
- GStreamer で動作確認（video4linux2 の stateful 要素が iris で動く）:

| テスト | 結果 |
|---|---|
| H.264 640x360 3s | `v4l2h264dec` で **90 フレーム全デコード**（NV12 raw 出力で確認） |
| H.264 1080p 5s | 0.2 秒（≒25 倍速）・`Got EOS` |
| HEVC 720p 2s | `v4l2h265dec` で `Got EOS` |
| VP9 720p 2s | `v4l2vp9dec` で `Got EOS` |

（`video4linux2` プラグインの stateful 要素 `v4l2h264dec` / `v4l2h265dec` / `v4l2vp9dec` /
`v4l2av1dec` が iris で動作。`v4l2codecs` の stateless 要素は Arch のビルドに含まれていないが不要だった）

## ブラウザは依然ソフトウェア

- Chromium（Linux）は **V4L2 デコード非対応**（VA-API のみ）→ YouTube はソフトウェアデコードのまま
- Firefox も ffmpeg/VA-API 経由で、V4L2 デコーダは使わない
- ブラウザに V4L2 デコードを実装するのは大改造なので現実的でない

## 動画再生はハードウェアデコードできる（推奨）

| 用途 | 方法 |
|---|---|
| ローカル動画 | **`gst-play-1.0 <file>`**、または **`totem`（GNOME Videos、導入済み）** |
| YouTube | **`yt-dlp`（導入済み）でダウンロード → `gst-play-1.0` / `totem` で再生**（HW デコード） |
| その他 | GStreamer を使うアプリ全般 |

例:
```bash
yt-dlp -f "bv*[height<=1080]+ba/b" -o "/tmp/%(title)s.%(ext)s" "<URL>"
gst-play-1.0 "/tmp/<title>.mp4"     # v4l2h264dec/h265dec で HW デコード
```

## 現在の状態

- `boot_b` = `boot_b-arch-iris.img`（iris 有効）。動画再生アプリは HW デコード可能
- ブラウザ内の YouTube はソフトウェアデコード（CPU 負荷高め。1080p 以下推奨）
