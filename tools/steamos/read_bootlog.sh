#!/bin/bash
# TB710FU: read /var/log/tb-boot out of a steamos-partition dump taken from Android.
#
#   bash tools/steamos/read_bootlog.sh work/steamos/android-steamos.bin [OUTDIR]
#
# The dump comes from:  bash tools/steamos/fetch_vendor_firmware.sh --steamos-dd
# Use this when USB NCM/ssh never came up on a black-screen boot: tb-bootlog.service
# has written 0/60/180/300 s snapshots of journal, dmesg, lsmod, DRM and UDC state to
# /var/log/tb-boot on the steamos ext4, so they survive a power-off.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/../.." && pwd)
BIN=${1:?usage: read_bootlog.sh <steamos partial image> [outdir]}
OUT=${2:-$REPO/work/steamos/bootlog-$(date +%Y%m%d-%H%M%S)}
[ -f "$BIN" ] || { echo "no file: $BIN" >&2; exit 1; }
mkdir -p "$OUT"

docker run --rm --privileged -e TERM=dumb \
  -v "$(cd "$(dirname "$BIN")" && pwd):/in:ro" \
  -v "$(cd "$OUT" && pwd):/out" \
  debian:trixie bash -c "
set -euo pipefail
mknod /dev/loop-control c 10 237 2>/dev/null || true
for i in \$(seq 0 7); do mknod /dev/loop\$i b 7 \$i 2>/dev/null || true; done
mount -o ro /in/$(basename "$BIN") /mnt
echo '== fs'; df -h /mnt | tail -1
echo '== /var/log/tb-boot'
ls -lR /mnt/var/log/tb-boot 2>/dev/null | head -40 || echo '  (nothing: tb-bootlog did not run)'
cp -a /mnt/var/log/tb-boot/. /out/ 2>/dev/null || true
cp -a /mnt/run/tb-native-display.log /out/ 2>/dev/null || true
umount /mnt
"
echo "== copied to $OUT"
find "$OUT" -name '*.gz' -print0 2>/dev/null | xargs -0 -r gzip -df 2>/dev/null || true
ls -lR "$OUT" | head -30
