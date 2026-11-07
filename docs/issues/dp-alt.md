Title: USB-C DP-alt (external display) support: DTB node is disabled

## Summary

`displayport-controller@af54000` (`qcom,sm8650-dp`) is `status = "disabled"` in
`sm8650-lenovo-tb710fu-kshim.dtb`, so USB-C DP-alt output never comes up. Enabling the
node and loading `typec_displayport` makes an external display work on a TB710FU
(12/256) running this project's kernel (7.2.6-tb710fu, built from the same base tree).

## Environment

- Device: Lenovo Xiaoxin Pad Pro GT (TB710FU), SM8650, 12/256
- Kernel: `7.2.6-tb710fu` built from the `lich-wang/tb710fu-hyperos-steamos` tree
- Desktop: GNOME 51 / mutter (Wayland)
- Also tested with: USB-C → HDMI adapter and a USB-C hub with HDMI

## What I changed (tested)

1. DTB: set `status = "okay"` on `displayport-controller@af54000`
   (the rest of the node — `phys`, `power-domains`, `operating-points-v2`,
   `ports` with `remote-endpoint` to the pmic-glink connector — is already present
   and correct in the base DTS).
2. Userspace: load `typec_displayport` (CONFIG_TYPEC_DP_ALTMODE=m) so the DP altmode
   gets registered on the UCSI port.
3. No kernel config change needed: `CONFIG_DRM_MSM_DP=y` is already set.

## Result

```
msm_dpu ae01000.display-controller: bound af54000.displayport-controller
  (ops msm_dp_display_comp_ops [msm])
```

- New DRM connector `card1-DP-1` appears, modes 1920x1080.
- Plugging a USB-C → HDMI adapter/hub shows video on the external display.
- Internal panel (3200x2000) and external 1920x1080 can be used extended
  (mutter DisplayConfig reports both enabled at the same time).
- `snd_soc_hdmi_codec` autoloads for DP audio.

## Known caveats

- On the first hotplug the internal panel sometimes goes black and stays black until
  the cable is re-plugged (functional again after one replug in my tests; reboot also
  recovers). Likely a DPU/DSI hotplug race, not a blocker.
- Occasional `Cursor update failed: drmModeAtomicCommit: EINVAL` in the journal, no
  visible effect.

## Proposal

If this is in scope, I can open a PR containing:

- the DTS change (in `build/patches/0001-tb710fu-local.patch` or a new patch file),
- a modules-load (or deploy script) entry for `typec_displayport`,
- a row in the hardware support table + a short "USB-C video out" note in the docs.

I have the logs/screenshots and can re-test against a build from this repo.
Would you prefer a single PR or an opt-in deploy step (so the DTB change stays
default-off)?
