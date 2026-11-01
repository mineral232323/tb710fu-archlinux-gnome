#!/bin/bash
# TB710FU: rebuild the kShimC boot_b images from a (fixed) kernel Image + DTBs, then
# verify each one offline with verify_boot_image.py.
#
#   bash tools/steamos/pack_boot_fixed.sh [IMAGE] [OUTDIR]
#     IMAGE  defaults to work/steamos/kernel-out/Image-fixed2
#     OUTDIR defaults to work/steamos/boot-fixed
#
# Variants:
#   normal       dr_mode=peripheral, no diag flag -> full SteamOS boot; the initramfs
#                init falls back to /diag.sh by itself if the steamos partition cannot
#                be mounted.  ssh comes from tb-usb-ncm.service.
#   diag         + tb710fu.diag                   -> /diag.sh first: NCM gadget + telnetd,
#                prints UDC / deferred devices / dmesg greps on the serial console.
#   visible-diag diag + /chosen/simple-framebuffer status=okay -> fbcon on the ABL
#                scanout, so the kernel log and diag.sh output are VISIBLE on the panel.
#
# Why a rebuilt Image is needed: the author's kernel/build.sh does `cp /bin/busybox`
# from the *build container*, so an x86_64 host produced an x86_64 busybox inside the
# arm64 initramfs; the kernel then cannot exec /init and halts with no output
# (simple-framebuffer is disabled in the DTB, PANIC_TIMEOUT=0, PSTORE_RAM=m).
set -euo pipefail
REPO=$(cd "$(dirname "$0")/../.." && pwd)
IMG=${1:-$REPO/work/steamos/kernel-out/Image-fixed4}
OUT=${2:-$REPO/work/steamos/boot-fixed}
STOCK=$REPO/work/device/backup/boot_b-stock-20261101-1352.img
SHIM=$REPO/work/kshim-build/out/tb710fu/kShimC.bin
PACKER=$REPO/work/kshim-build/src/DBKP/build/MultiBootKernelPatcher
AVB=$REPO/work/kshim-build/src/avb/avbtool.py
KEY=$REPO/work/kshim-build/src/avb/test/data/testkey_rsa4096.pem
D=$REPO/work/steamos/dtb

for f in "$IMG" "$STOCK" "$SHIM" "$PACKER" "$AVB" "$KEY"; do
  [ -e "$f" ] || { echo "missing: $f" >&2; exit 1; }
done
for d in usb-peripheral.dtb diag.dtb visible-diag.dtb; do
  [ -e "$D/$d" ] || { echo "missing DTB: $D/$d" >&2; exit 1; }
done
mkdir -p "$OUT"

pack() { # name dtb
  local name=$1 dtb=$2
  echo "== pack $name ($dtb)"
  python3 "$REPO/work/kshim-build/pack_boot_kshim.py" \
    --boot "$STOCK" --shim "$SHIM" --linux "$IMG" --dtb "$D/$dtb" \
    --packer "$PACKER" --avbtool "$AVB" --key "$KEY" \
    --out "$OUT" --linux-name "SteamOS-$name" --no-sign \
    | grep -E 'cmdline|linux +[0-9]|dtb +[0-9]|boot img'
  mv "$OUT/boot_b-mainline-kshim.img" "$OUT/boot_b-steamos-fixed-$name.img"
}

pack normal       usb-peripheral.dtb
pack diag         diag.dtb
pack visible-diag visible-diag.dtb

echo
echo "== verify (busybox must be aarch64; DTB must be embedded)"
python3 "$REPO/tools/steamos/verify_boot_image.py" "$OUT"/*.img || true
python3 "$REPO/tools/steamos/verify_boot_image.py" "$OUT/boot_b-steamos-fixed-normal.img" --dtb "$D/usb-peripheral.dtb" >/dev/null && \
python3 "$REPO/tools/steamos/verify_boot_image.py" "$OUT/boot_b-steamos-fixed-diag.img" --dtb "$D/diag.dtb" >/dev/null && \
python3 "$REPO/tools/steamos/verify_boot_image.py" "$OUT/boot_b-steamos-fixed-visible-diag.img" --dtb "$D/visible-diag.dtb" >/dev/null && \
  echo "== all three verified OK"
sha256sum "$OUT"/*.img | tee "$OUT/SHA256SUMS"
