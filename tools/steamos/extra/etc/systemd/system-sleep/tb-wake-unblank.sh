#!/bin/sh
# TB710FU: post-resume helpers.
#
# 1) Hold a "sleep" inhibitor for a few seconds.  The power key that wakes the
#    system is delivered to GNOME after resume, and GNOME's power-button action
#    is "suspend", so the wake press used to suspend the device again ~0.5 s
#    after the screen came back (screen flashes on and off).  The inhibitor
#    keeps logind from honouring that self-inflicted suspend request.
# 2) Emit a KEY_WAKEUP so the compositor unblanks the panel even when the wake
#    key was swallowed as a wake-up event.
case "$1" in
  post)
    logger -t tb-wake-unblank "post-resume: sleep inhibitor 3s + KEY_WAKEUP"
    systemd-inhibit --what=sleep --mode=block --who=tb710fu \
      --why="resume guard: power key must not re-suspend" sleep 3 >/dev/null 2>&1 &
    sleep 0.5
    /usr/local/sbin/tb-wake-unblank >/dev/null 2>&1
    logger -t tb-wake-unblank "post-resume: done"
    ;;
esac
