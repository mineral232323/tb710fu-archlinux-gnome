#!/bin/bash
# TB710FU: talk to the tablet from this host even though the DSH bash sandbox hides
# /dev/bus/usb. Everything runs in the privileged `tb-usb` container, which shares the
# host's /dev and network namespace (the docker daemon is on the host).
#
#   tools/steamos/usb-tools.sh up            # (re)create/refresh the container
#   tools/steamos/usb-tools.sh fb devices    # fastboot ...
#   tools/steamos/usb-tools.sh adb shell ... # adb ...
#   tools/steamos/usb-tools.sh ncm           # show the host interfaces (usb0 should appear
#                                            # ~15 s after the SteamOS kernel starts)
#   tools/steamos/usb-tools.sh ncm-up        # give the usb0 side 172.16.42.2/24
#   tools/steamos/usb-tools.sh ssh [cmd...]  # ssh root@172.16.42.1 with the payload key
set -euo pipefail
REPO=$(cd "$(dirname "$0")/../.." && pwd)
NAME=tb-usb
KEY=$REPO/work/steamos/keys/tb710fu_ed25519
cmd=${1:-}; shift || true

up() {
  docker rm -f $NAME >/dev/null 2>&1 || true
  docker run -d --name $NAME --privileged --network host \
    -v /dev/bus/usb:/dev/bus/usb -v "$REPO:/w" tb-usb-tools >/dev/null
  sleep 1
  echo "container $NAME up"
}

case "$cmd" in
  up) up ;;
  fb) docker exec -i $NAME fastboot "$@" ;;
  adb) docker exec -i $NAME adb "$@" ;;
  ncm) docker exec $NAME ip -br a ;;
  ncm-up)
    IF=$(docker exec $NAME sh -c "ip -br link | awk '/^usb|^enp.*usb/ {print \$1; exit}'")
    [ -n "${IF:-}" ] || { echo "no usb* interface yet" >&2; exit 1; }
    docker exec $NAME ip addr replace 172.16.42.2/24 dev "$IF"
    docker exec $NAME ip link set "$IF" up
    echo "$IF = 172.16.42.2/24"
    docker exec $NAME ping -c2 -W2 172.16.42.1 || true
    ;;
  ssh)
    docker exec -i $NAME ssh -i "/w/${KEY#$REPO/}" -o StrictHostKeyChecking=no \
      -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 root@172.16.42.1 "$@" ;;
  *) sed -n '2,20p' "$0"; exit 2 ;;
esac
