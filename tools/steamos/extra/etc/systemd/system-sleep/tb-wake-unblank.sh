#!/bin/sh
# systemd-sleep hook: after a resume, nudge the compositor so the panel is
# re-enabled (the power key that woke the system is eaten as a wake event and
# is not reliably delivered to GNOME, so the greeter can stay blanked).
case "$1" in
  post)
    logger -t tb-wake-unblank "post-resume: sending KEY_WAKEUP"
    sleep 0.5
    /usr/local/sbin/tb-wake-unblank >/dev/null 2>&1
    logger -t tb-wake-unblank "post-resume: done"
    ;;
esac
