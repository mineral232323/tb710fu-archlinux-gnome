#!/bin/sh
# Adopt the TB710FU-Archlinux v1.3 VA-API driver + Firefox prefs on our Arch setup.
set -e
SRC="$(dirname "$0")"
DRI=/usr/lib/dri
# keep our old builds around
[ -e "$DRI/qcom_drv_video.so" ] && cp -a "$DRI/qcom_drv_video.so" /root/qcom_drv_video.so.bak 2>/dev/null || true
install -m 0755 "$SRC/v4l2_drv_video.so" "$DRI/v4l2_drv_video.so"
ln -sfn v4l2_drv_video.so "$DRI/msm_drv_video.so"
ln -sfn v4l2_drv_video.so "$DRI/qcom_drv_video.so"
install -d /usr/lib/firefox/defaults/pref
cat > /usr/lib/firefox/defaults/pref/tb710fu-vaapi.js <<'JS'
// TB710FU: enable VA-API hardware video decoding (qcom-va-driver / v4l2 driver).
pref("media.ffmpeg.vaapi.enabled", true);
pref("media.hardware-video-decoding.force-enabled", true);
pref("media.ffmpeg.vaapi.force-surface-zero-copy", true);
pref("gfx.blacklist.hw-video-zero-copy", false);
JS
echo "installed:"
ls -l "$DRI"/v4l2_drv_video.so "$DRI"/msm_drv_video.so "$DRI"/qcom_drv_video.so /usr/lib/firefox/defaults/pref/tb710fu-vaapi.js
