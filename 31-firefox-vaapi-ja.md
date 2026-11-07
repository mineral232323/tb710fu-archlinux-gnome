# 31. Firefox の HW 動画デコードを有効化（TB710FU-Archlinux v1.3 ドライバ採用）— 2026-11-08

## 目的

Chromium 系（Thorium）に続き、**Firefox でも VA-API の HW デコード**を使えるようにする。
TB710FU-Archlinux プロジェクトの v1.3 が「エンコーダ修正入りの VA-API ドライバ + Firefox prefs」を
配布しているので、それを採用した（デスクトップ環境は我々の GNOME のまま）。

## 前提（満たしていること）

- カーネル: `7.2.6-tb710fu` + **iris VA-API パッチ版モジュール**（`qcom-iris.ko` sha 先頭 `76d05512…`）
- `/dev/video0`（Iris Decoder）が存在

## 実施内容

1. 配布 v1.3 の `v4l2_drv_video.so`（md5 `1928dd2a…`）を `/usr/lib/dri/` に配置
2. libva の自動検出用にシンボリックリンク:
   - `/usr/lib/dri/msm_drv_video.so` → `v4l2_drv_video.so`
   - `/usr/lib/dri/qcom_drv_video.so` → `v4l2_drv_video.so`（Thorium ラッパーが `LIBVA_DRIVER_NAME=qcom`
     を使うため。これで Thorium も v1.3 ドライバを使う）
3. Firefox の prefs: `/usr/lib/firefox/defaults/pref/tb710fu-vaapi.js`
   ```
   pref("media.ffmpeg.vaapi.enabled", true);
   pref("media.hardware-video-decoding.force-enabled", true);
   pref("media.ffmpeg.vaapi.force-surface-zero-copy", true);
   pref("gfx.blacklist.hw-video-zero-copy", false);
   ```
4. （Firefox は以前にアンインストールされていたため再導入: `firefox 159.0.1-1`）

スクリプト: `tools/steamos/firefox/install-firefox-vaapi.sh`
（`v4l2_drv_video.so` はリリースから取得して同ディレクトリに置いて実行）

## 検証結果

| 再生 | HW デコード | CPU |
|---|---|---|
| H.264 1080p60（ローカル 30 秒） | ✅ RDD プロセスが `/dev/video0` を open | firefox 本体 ~55%、RDD ~10% |
| H.264 4K（10 秒） | ✅ 再生中に RDD が `/dev/video0` を open | firefox 本体 ~55%、RDD ~12% |
| Thorium（参考） | ✅ v1.3 ドライバでも `/dev/video0` 使用・エラーなし | ~34% |

- `iris-vaapi` の `SOURCE_CHANGE timeout` や `vaBeginPicture failed` は**出なくなった**
  （以前の失敗はドライバ v1.1.1 と命名/設定の問題だった）
- Firefox の残 CPU は **合成/UI**（3200×2000 への描画）由来

## 注意

- `pacman -Syu` で Firefox を更新すると `/usr/lib/firefox/defaults/pref/tb710fu-vaapi.js` が
  消えるので、スクリプトを再実行する
- v1.3 ドライバは**エンコーダ修正入り**（OBS/VLC の H.264/HEVC エンコードが動く見込み。
  本環境では OBS/VLC 未導入のため未検証）
- `mpv` を使う場合は `hwdec=vaapi` / `vo=gpu` を設定すると HW デコードになる（未導入）
