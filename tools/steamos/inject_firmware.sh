#!/bin/bash
# TB710FU: copy work/steamos/firmware/ (produced by map_vendor_firmware.py) into the
# offline SteamOS rootfs image, then fsck it.
#
#   bash tools/steamos/inject_firmware.sh [IMAGE] [FWTREE]
#
# The device-specific blobs (ADSP/CDSP, GPU zap shader, NT36532 touch firmware, the
# audio topology and the AW882xx speaker parameters) are not redistributable and are
# not in the SteamOS image; lichwang's DTB looks for them under
# /usr/lib/firmware/qcom/sm8650/xiaoxin/gt/ and friends (see map_vendor_firmware.py).
set -euo pipefail
REPO=$(cd "$(dirname "$0")/../.." && pwd)
IMG=${1:-$REPO/work/steamos/steamos-root.ext4}
FW=${2:-$REPO/work/steamos/firmware}
[ -f "$IMG" ] || { echo "no image: $IMG" >&2; exit 1; }
[ -d "$FW" ] || { echo "no firmware tree: $FW (run map_vendor_firmware.py)" >&2; exit 1; }

echo "== injecting $(find "$FW" -type f | wc -l) files / $(du -sh "$FW" | cut -f1) into $IMG"
docker run --rm --privileged -e TERM=dumb \
  -v "$REPO:/w" \
  debian:trixie bash -c '
set -euo pipefail
mknod /dev/loop-control c 10 237 2>/dev/null || true
for i in $(seq 0 7); do mknod /dev/loop$i b 7 $i 2>/dev/null || true; done
mkdir -p /mnt/root
LOOP=$(losetup -f --show /w/work/steamos/steamos-root.ext4)
trap "sync; umount /mnt/root; losetup -d $LOOP" EXIT
mount "$LOOP" /mnt/root
R=/mnt/root
cp -a /w/work/steamos/firmware/. $R/usr/lib/firmware/
chown -R 0:0 $R/usr/lib/firmware
echo "== verify (DTB paths)"
for f in novatek/novatek_nt36532_fw.bin \
         qcom/sm8650/xiaoxin/gt/gen70900_zap.mbn \
         qcom/sm8650/xiaoxin/gt/adsp.mdt \
         qcom/sm8650/xiaoxin/gt/cdsp.mdt \
         qcom/sm8650/Lenovo-TB710FU-tplg.bin; do
  if [ -s "$R/usr/lib/firmware/$f" ]; then echo "  ok   $f ($(stat -c %s $R/usr/lib/firmware/$f) B)"
  else echo "  MISS $f"; fi
done
echo "== adsp segments: $(ls $R/usr/lib/firmware/qcom/sm8650/xiaoxin/gt/ 2>/dev/null | grep -c "^adsp\.b")"
sync
'
echo "== e2fsck"
e2fsck -fn "$IMG" 2>&1 | tail -3
