#!/bin/bash
# TB710FU: collect the device-specific files SteamOS needs, from the tablet while it
# runs ANDROID (slot A). Nothing here writes to the device.
#
#   bash tools/steamos/fetch_vendor_firmware.sh              # firmware + pstore
#   bash tools/steamos/fetch_vendor_firmware.sh --steamos-dd  # + 12 GiB of the steamos partition
#
# Writes:
#   work/steamos/android-fw/<name>.tar      firmware trees as tar (root needed)
#   work/steamos/android-fw/listings/*.txt  directory listings (no root needed)
#   work/device/pstore-<ts>/                pstore (ramoops) = previous boot's kernel log
#   work/steamos/android-steamos.bin        (--steamos-dd) first 12 GiB of the steamos
#                                           partition -> /var/log/tb-boot from tb-bootlog
#
# pstore is the important one: the author's DTB reserves ramoops at 0xac300000, the same
# region Android uses, so the kernel console of the LAST (black-screen) SteamOS boot is
# still in /sys/fs/pstore when Android boots. Grab it BEFORE flashing anything new.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$REPO/work/steamos/android-fw
PS=$REPO/work/device/pstore-$(date +%Y%m%d-%H%M%S)
STEAMOS_DD=0
for a in "$@"; do case "$a" in --steamos-dd) STEAMOS_DD=1;; *) echo "unknown arg: $a" >&2; exit 2;; esac; done

command -v adb >/dev/null || { echo "adb not found" >&2; exit 1; }
adb devices | sed -n '2p' | grep -q device || { echo "no adb device (boot Android, enable USB debugging)" >&2; exit 1; }
mkdir -p "$OUT/listings" "$PS"

# root? try the usual spellings through `su`
SU=""
for cand in "su -c" "su 0" "su root -c"; do
	if adb shell "$cand 'id -u'" 2>/dev/null | tr -d '\r' | grep -qx 0; then SU="$cand"; break; fi
done
echo "== root: ${SU:-NO (firmware extraction will fail)}"

echo "== listings"
for d in /vendor/firmware_mnt/image /vendor/firmware /vendor/etc/wifi /vendor/etc/audio \
         /vendor/etc/firmware /vendor/lib/firmware /vendor/etc/audio/sku_pineapple; do
	name=$(echo "$d" | tr '/' '_')
	adb shell "ls -l $d" 2>/dev/null | tr -d '\r' > "$OUT/listings/$name.txt" || true
	echo "   $d -> $(wc -l < "$OUT/listings/$name.txt") entries"
done
adb shell 'getprop ro.product.device; getprop ro.build.version.release' | tr -d '\r' > "$OUT/listings/props.txt"

if [ -n "$SU" ]; then
	echo "== firmware trees (tar)"
	for d in /vendor/firmware_mnt/image /vendor/firmware /vendor/etc/wifi /vendor/etc/audio \
	         /vendor/etc/firmware /vendor/lib/firmware; do
		name=$(echo "$d" | tr '/' '_')
		[ -s "$OUT/listings/$name.txt" ] || continue
		echo "   $d"
		adb exec-out "$SU 'tar cf - -C $d . 2>/dev/null'" > "$OUT/$name.tar"
	done
else
	echo "!! no root: run 'adb shell su' manually, or use the HyperOS root session notes in 09"
fi

echo "== pstore (previous boot's kernel console)"
adb shell 'ls -l /sys/fs/pstore' | tr -d '\r' | tee "$PS/listing.txt" || true
if [ -n "$SU" ]; then
	adb exec-out "$SU 'tar cf - /sys/fs/pstore 2>/dev/null'" > "$PS/pstore.tar"
else
	for f in console-ramoops-0 dmesg-ramoops-0 pmsg-ramoops-0 console-ramoops dmesg-ramoops; do
		adb shell "cat /sys/fs/pstore/$f" 2>/dev/null > "$PS/$f.raw" || true
	done
fi
echo "   -> $PS"
grep -q . "$PS/listing.txt" && cat "$PS/listing.txt"

if [ "$STEAMOS_DD" = 1 ]; then
	echo "== steamos partition (12 GiB, read-only)"
	BY=$(adb shell 'ls -l /dev/block/by-name/steamos' | tr -d '\r' | awk '{print $NF}')
	echo "   $BY"
	# count = 12 GiB / 4 MiB; the ext4 is 12.1 GB, the partition itself is 128 GiB
	adb exec-out "$SU 'dd if=/dev/block/by-name/steamos bs=4M count=3072 2>/dev/null'" \
		> "$REPO/work/steamos/android-steamos.bin"
	ls -l "$REPO/work/steamos/android-steamos.bin"
fi
echo "done"
