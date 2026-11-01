#!/bin/bash
# TB710FU: finish the offline SteamOS rootfs image after work/steamos/apply_payload.sh.
#
# apply_payload.sh calls lichwang's steamos/install_payload.sh, which aborts at its
# `chown /home/steamos/.ssh` step on this image (the UFS install has no /home/steamos
# yet, and the script runs under `set -e`). Everything after that point -- hwdb
# rebuild, gamescope-session patch, sshd enable -- therefore never ran. This script
# is idempotent and completes those steps, then adds:
#   * /home/steamos + our key (ssh steamos@172.16.42.1 as well as root)
#   * the UFS-install masks (home.mount, steamos-sm8550-expand-home) in the LOWER /etc
#   * tb-bootlog.service: persist boot diagnostics to /var/log/tb-boot (blind boot)
#   * persistent journal (/var/log/journal)
# Usage: bash work/steamos/finalize_image.sh [IMAGE]
set -euo pipefail
REPO=$(cd "$(dirname "$0")/../.." && pwd)
IMG=${1:-$REPO/work/steamos/steamos-root.ext4}
[ -f "$IMG" ] || { echo "no image: $IMG" >&2; exit 1; }
[ -f "$REPO/work/steamos/keys/tb710fu_ed25519.pub" ] || { echo "no ssh key" >&2; exit 1; }

docker run --rm --privileged -e DEBIAN_FRONTEND=noninteractive -e TERM=dumb -v "$REPO:/w" debian:trixie bash -c '
set -euo pipefail
mknod /dev/loop-control c 10 237 2>/dev/null || true
for i in $(seq 0 7); do mknod /dev/loop$i b 7 $i 2>/dev/null || true; done
apt-get update -qq >/dev/null
apt-get install -y -qq systemd udev patch kmod >/dev/null 2>&1
mkdir -p /mnt/root
LOOP=$(losetup -f --show /w/work/steamos/steamos-root.ext4)
trap "sync; umount /mnt/root; losetup -d $LOOP" EXIT
mount "$LOOP" /mnt/root
R=/mnt/root
KEY=$(cat /w/work/steamos/keys/tb710fu_ed25519.pub)

echo "== /home/steamos + keys"
mkdir -p $R/home/steamos/.ssh
install -d -m 700 $R/root/.ssh $R/home/steamos/.ssh
printf "%s\n" "$KEY" > $R/root/.ssh/authorized_keys
printf "%s\n" "$KEY" > $R/home/steamos/.ssh/authorized_keys
chmod 600 $R/root/.ssh/authorized_keys $R/home/steamos/.ssh/authorized_keys
chown -R 1000:1000 $R/home/steamos/.ssh
chown 1000:1000 $R/home/steamos

echo "== sshd enabled (lower /etc)"
S=$R/etc/systemd/system
mkdir -p $S/multi-user.target.wants
ln -sfn /usr/lib/systemd/system/sshd.service $S/multi-user.target.wants/sshd.service
ln -sfn /usr/lib/systemd/system/sshdgenkeys.service $S/multi-user.target.wants/sshdgenkeys.service

echo "== UFS-install masks (lower /etc)"
ln -sf /dev/null $S/home.mount
ln -sf /dev/null $S/steamos-sm8550-expand-home.service
rm -f $R/etc/sudoers.d/90-tb710fu-test

echo "== persistent journal + bootlog"
mkdir -p $R/var/log/journal $R/var/log/tb-boot
install -m 755 /w/tools/steamos/extra/usr/local/sbin/tb-bootlog $R/usr/local/sbin/tb-bootlog
install -m 644 /w/tools/steamos/extra/etc/systemd/system/tb-bootlog.service $S/tb-bootlog.service
ln -sfn /etc/systemd/system/tb-bootlog.service $S/multi-user.target.wants/tb-bootlog.service

echo "== systemd-hwdb"
ORIG=$(dd if=$R/usr/lib/udev/hwdb.bin bs=1 skip=8 count=8 2>/dev/null | tr -d "\0")
/usr/bin/systemd-hwdb update --usr --root=$R
NEW=$(dd if=$R/usr/lib/udev/hwdb.bin bs=1 skip=8 count=8 2>/dev/null | tr -d "\0")
echo "   hwdb magic: before=$ORIG after=$NEW"
if [ "$ORIG" != "$NEW" ]; then
  echo "   !! hwdb.bin format differs -> restoring the stock file, hwdb.d source stays"
  cp -f /w/work/steamos/scratch/orig/hwdb.bin $R/usr/lib/udev/hwdb.bin
fi

echo "== gamescope-session touch-mode patch"
G=$R/usr/lib/steamos/gamescope-session
if grep -q tb710fu/touch-mode "$G"; then echo "   already patched"; else
  cp -p "$G" "$G.tb710fu-orig"
  patch -N -p1 -d $R < /w/work/lichwang/steamos/patches/gamescope-session-touch-mode.patch
fi

echo "== verify"
echo "   modules 7.2.6 ko: $(find $R/usr/lib/modules/7.2.6-tb710fu -name "*.ko" | wc -l), modules.dep lines: $(wc -l < $R/usr/lib/modules/7.2.6-tb710fu/modules.dep)"
echo "   tb units wanted: $(ls $S/multi-user.target.wants | grep -c "^tb-")"
echo "   tb-bootlog: $(readlink $S/multi-user.target.wants/tb-bootlog.service)"
echo "   sshd: $(readlink $S/multi-user.target.wants/sshd.service)"
echo "   masks: $(readlink $S/home.mount) / $(readlink $S/steamos-sm8550-expand-home.service)"
echo "   root key: $(cut -c1-32 $R/root/.ssh/authorized_keys)"
echo "   steamos uid: $(stat -c %u:%g $R/home/steamos), key: $(cut -c1-32 $R/home/steamos/.ssh/authorized_keys)"
grep -q tb710fu/touch-mode $G && echo "   gamescope patch: ok"
test -x $R/usr/local/sbin/tb-bootlog && echo "   tb-bootlog: executable"
echo "   zero-byte files in our payload:"; find $R/usr/local/sbin $R/usr/local/bin -size 0 2>/dev/null || true
sync
'
echo "== e2fsck"
e2fsck -fn "$IMG" 2>&1 | tail -4
