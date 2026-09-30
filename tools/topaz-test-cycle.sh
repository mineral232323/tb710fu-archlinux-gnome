#!/usr/bin/env bash
# =============================================================================
# TB710FU (topaz) — ワンショット実機テスト + 自動復旧
#
#  1. boot_a に指定イメージを焼き、dtbo を消して再起動
#  2. 指定秒間 USB を監視（fastboot 復帰 / gadget 出現を記録）
#  3. 自動で純正 boot_a + dtbo に戻して Android を再起動
#  4. Android 復帰後に logfs と pmsg を回収して /tmp に保存
#
#  使い方:
#    bash topaz-test-cycle.sh <boot.img> [--watch <秒>] [--keep-mainline]
#    デフォルトは監視 40 秒後、自動で純正へ復旧。
# =============================================================================
set -euo pipefail

IMG="${1:?usage: topaz-test-cycle.sh <boot.img> [--watch N] [--keep-mainline]}"
S=HA28JCTZ
BK=/home/ryouta/tb710fu-work/kernel-backup
WATCH=70
KEEP=0
shift || true
while [ $# -gt 0 ]; do
  case "$1" in
    --watch) WATCH="$2"; shift 2 ;;
    --keep-mainline) KEEP=1; shift ;;
    *) echo "unknown: $1" >&2; exit 1 ;;
  esac
done
[ -f "$IMG" ] || { echo "image not found: $IMG" >&2; exit 1; }

LOG=/tmp/topaz-usb-monitor.log
: > "$LOG"
echo "monitor start $(date +%H:%M:%S)" >> "$LOG"
( for i in $(seq 1 "$((WATCH+20))"); do
    now=$(date +%H:%M:%S)
    usb=$( { lsusb 2>/dev/null || true; } | grep -oE '18d1:d00d|1d6b:0104|05c6:9008' | head -1 || true)
    [ -z "$usb" ] && usb=absent
    echo "[$now] $usb" >> "$LOG" 2>/dev/null || true
    sleep 1
  done
  echo "monitor end $(date +%H:%M:%S)" >> "$LOG" 2>/dev/null || true
) &
MON=$!

fb() { timeout 30 fastboot -s "$S" "$@" 2>&1; }

echo "=== 1) bootloader へ ==="
adb reboot bootloader 2>/dev/null || true
for i in $(seq 1 20); do sleep 2; fb getvar current-slot >/dev/null 2>&1 && break; done
fb getvar current-slot | head -1

echo "=== 2) flash $IMG / erase dtbo / set_active a ==="
fb flash boot_a "$IMG"
fb erase dtbo
fb set_active a
fb getvar slot-unbootable:a | head -1

echo "=== 3) reboot（監視 ${WATCH} 秒） ==="
fb reboot || true
sleep "$WATCH"
echo "--- monitor（要約: absent 帯） ---"
{ grep -E '\[' "$LOG" | uniq -c | grep -E 'absent|d00d|0104' | tail -25; } || true
echo "--- monitor（素の最後 10 行） ---"
{ tail -10 "$LOG"; } || true

if [ "$KEEP" = 1 ]; then
  echo "=== --keep-mainline: このまま残す（復旧は手動で） ==="
  exit 0
fi

echo "=== 4) 自動復旧（純正 boot_a + dtbo → Android） ==="
for i in $(seq 1 20); do sleep 2; fb getvar current-slot >/dev/null 2>&1 && break; done
fb flash boot_a "$BK/boot-stock-latest.img"
fb flash dtbo "$BK/dtbo_a-stock-20260924-2346.img"
fb set_active a
fb reboot || true

echo "=== 5) Android 起動待ち ==="
adb wait-for-device
for i in $(seq 1 30); do
  sleep 3
  b=$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
  [ "$b" = "1" ] && { echo "boot completed"; break; }
done

echo "=== 6) 観測データ回収 ==="
adb exec-out 'su -c "cat /sys/fs/pstore/pmsg-ramoops-0 2>/dev/null"' > /tmp/pmsg-after-test.txt || true
adb shell 'su -c "dd if=/dev/block/by-name/logfs bs=1M 2>/dev/null"' > /tmp/logfs-after-test.img || true
echo "pmsg: $(stat -c %s /tmp/pmsg-after-test.txt 2>/dev/null || echo 0) bytes"
echo "logfs: $(stat -c %s /tmp/logfs-after-test.img 2>/dev/null || echo 0) bytes"
echo "logfs 内 TOPAZ-LOGFS: $(grep -a -c 'TOPAZ-LOGFS v1' /tmp/logfs-after-test.img 2>/dev/null || true)"
echo "pmsg 内 topaz-initramfs: $(grep -a -c 'topaz-initramfs' /tmp/pmsg-after-test.txt 2>/dev/null || true)"
echo "done. monitor: $LOG"