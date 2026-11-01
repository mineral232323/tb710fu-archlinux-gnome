#!/bin/bash
# TB710FU: write the assembled SteamOS (slot B) with fastboot.
#
#   bash tools/steamos/flash.sh --yes          # steamos partition + boot_b, active=b, reboot
#   bash tools/steamos/flash.sh --yes --rootfs-only
#
# Requires the tablet in fastboot (power+vol-down from off, or kShimC menu -> Advanced).
# Android is on slot A and is not touched. userdata is not touched either (the 86.7 GiB
# userdata only gets re-formatted by Android itself on its next boot).
#
# steamOS: 12.1 GB image -> 128 GiB partition; after the first ssh, grow the fs:
#   resize2fs /dev/sda15
set -euo pipefail
REPO=$(cd "$(dirname "$0")/../.." && pwd)
IMG=$REPO/work/steamos/steamos-root.ext4
BOOT=$REPO/work/kshim-build/boot_b-steamos-clean.img
YES=0; ROOTFS_ONLY=0
for a in "$@"; do case "$a" in
  --yes) YES=1;; --rootfs-only) ROOTFS_ONLY=1;;
  *) echo "unknown arg: $a" >&2; exit 2;; esac; done

[ -f "$IMG" ] || { echo "no image $IMG" >&2; exit 1; }
[ -f "$BOOT" ] || { echo "no boot image $BOOT" >&2; exit 1; }
fastboot devices | grep -q . || { echo "no fastboot device (power+vol-down)" >&2; exit 1; }

echo "== image sha256 (expect 816b12e878d5b71639130d7ce43aaf64293c8cb529e57eb08b8b4f60086b98c6)"
echo "   $(sha256sum "$IMG" | cut -c1-64)  $(stat -c %s "$IMG") B"
if [ "$YES" != 1 ]; then
  echo "This writes the steamos partition (12.1 GB, several minutes) and boot_b."
  read -r -p "type YES to continue: " a; [ "$a" = YES ] || exit 1
fi

if [ "$ROOTFS_ONLY" != 1 ]; then
  echo "== flash steamos ($(date +%H:%M:%S))"
  time fastboot flash steamos "$IMG"
  echo "== flash boot_b"
  fastboot flash boot_b "$BOOT"
fi

echo "== set-active=b + reboot (keep the USB cable plugged in: USB NCM comes up ~15 s in)"
fastboot --set-active=b
fastboot reboot
echo "== now wait for ssh root@172.16.42.1 (key: work/steamos/keys/tb710fu_ed25519)"
