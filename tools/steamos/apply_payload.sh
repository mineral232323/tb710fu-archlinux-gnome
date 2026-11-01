#!/bin/bash
# TB710FU: apply lichwang's SteamOS payload (kernel modules, rootfs overlay, extra
# UFS-install steps) to work/steamos/steamos-root.ext4 OFFLINE.
#
# The host has no working sudo (sudo.conf is broken), so we use a privileged Docker
# container to loop-mount the ext4 image. Nothing is written to the device here.
#
# Usage:  bash work/steamos/apply_payload.sh [IMAGE]
#   IMAGE defaults to work/steamos/steamos-root.ext4
#
# What it does (mirrors steamos/install_payload.sh + the UFS-specific steps of
# steamOS/steamos_install_ufs.sh that are NOT in install_payload.sh):
#   1. /usr/lib/modules/7.2.6-tb710fu  from work/lichwang/out/modules-7.2.6-tb710fu.tar + depmod
#   2. steamos/rootfs/usr -> /usr, steamos/rootfs/etc -> lower /etc (the /etc overlay trap)
#   3. systemd .wants links for tb-* services (lower /etc)
#   4. gamescope-session touch-mode patch + systemd-hwdb update
#   5. mask home.mount / steamos-sm8550-expand-home.service (lower /etc) = UFS install step
#   6. sshd enabled + our SSH key for root/steamos -> ssh root@172.16.42.1 over USB NCM
set -euo pipefail

REPO=$(cd "$(dirname "$0")/../.." && pwd)
IMG=${1:-$REPO/work/steamos/steamos-root.ext4}
MOD=$REPO/work/lichwang/out/modules-7.2.6-tb710fu.tar
SSHKEY=${SSHKEY:-$REPO/work/steamos/keys/tb710fu_ed25519.pub}

[ -f "$IMG" ] || { echo "no image: $IMG" >&2; exit 1; }
[ -f "$MOD" ] || { echo "no modules tar: $MOD" >&2; exit 1; }
[ -f "$SSHKEY" ] || { echo "no ssh key: $SSHKEY (run ssh-keygen -t ed25519 -N '' -f $REPO/work/steamos/keys/tb710fu_ed25519)" >&2; exit 1; }

echo "== image : $IMG"
echo "== sha256(before): $(sha256sum "$IMG" | cut -c1-16)..."
# （既存の backup/steamos-root.ext4.pre-payload2 を使う）

exec docker run --rm --privileged \
  -e DEBIAN_FRONTEND=noninteractive \
  -v "$REPO:/w" \
  -v "$REPO/work/steamos/empty-firmware:/fw:ro" \
  debian:trixie bash -c '
set -euo pipefail
mkdir -p /dev/shm/loop
# loop devices + control node are not in the default container /dev
mknod /dev/loop-control c 10 237 2>/dev/null || true
for i in $(seq 0 7); do mknod /dev/loop$i b 7 $i 2>/dev/null || true; done
apt-get update -qq
apt-get install -y -qq kmod systemd patch >/dev/null
mkdir -p /mnt/root
LOOP=$(losetup -f --show /w/work/steamos/steamos-root.ext4)
echo "== loop: $LOOP"
mount "$LOOP" /mnt/root
trap "umount /mnt/root; losetup -d $LOOP" EXIT

echo "== hwdb.bin format before: $(dd if=/mnt/root/usr/lib/udev/hwdb.bin bs=1 skip=8 count=8 2>/dev/null || true)"

ROOT=/mnt/root SSH_PUBKEY=/w/work/steamos/keys/tb710fu_ed25519.pub \
  bash /w/work/lichwang/steamos/install_payload.sh \
       /w/work/lichwang/out/modules-7.2.6-tb710fu.tar /fw

echo "== extra: UFS-install steps (masks must live in the LOWER /etc)"
mkdir -p /mnt/root/etc/systemd/system/multi-user.target.wants
ln -sf /dev/null /mnt/root/etc/systemd/system/home.mount
ln -sf /dev/null /mnt/root/etc/systemd/system/steamos-sm8550-expand-home.service
rm -f /mnt/root/etc/sudoers.d/90-tb710fu-test
# /home is a directory of root on the UFS install: fstab must not try to mount it
/bin/true

echo "== verify"
ls /mnt/root/usr/lib/modules
echo "ko count 7.2.6: $(find /mnt/root/usr/lib/modules/7.2.6-tb710fu -name "*.ko" | wc -l)"
echo "modules.dep: $(test -f /mnt/root/usr/lib/modules/7.2.6-tb710fu/modules.dep && wc -l < /mnt/root/usr/lib/modules/7.2.6-tb710fu/modules.dep)"
for m in msm sy7758 dispcc_sm8550; do
  grep -q "/$m\.ko" /mnt/root/usr/lib/modules/7.2.6-tb710fu/modules.dep && echo "  dep ok: $m"
done
grep -q "aw37503-regulator.ko" /mnt/root/usr/lib/modules/7.2.6-tb710fu/modules.dep && echo "  dep ok: aw37503_regulator"
ls -l /mnt/root/etc/systemd/system/home.mount
readlink /mnt/root/etc/systemd/system/multi-user.target.wants/tb-native-display.service
readlink /mnt/root/etc/systemd/system/multi-user.target.wants/sshd.service 2>/dev/null || echo "  sshd wants: MISSING"
grep -c tb710fu/touch-mode /mnt/root/usr/lib/steamos/gamescope-session && echo "  gamescope patch ok"
cat /mnt/root/root/.ssh/authorized_keys | head -1 | cut -c1-40

echo "== sync"
sync
'
echo "== e2fsck"
e2fsck -fn "$IMG" 2>&1 | tail -5
echo "== sha256(after): $(sha256sum "$IMG" | cut -c1-16)..."
