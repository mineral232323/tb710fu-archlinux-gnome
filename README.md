# TB710FU Arch Linux ARM

English | [日本語版](README-jp.md)

A project for daily-driving **mainline Linux + Arch Linux ARM + GNOME** on the
**Lenovo Xiaoxin Pad Pro GT** (TB710FU / Snapdragon 8 Gen 3 `SM8650Q` "pineapple").
Android (ZUXOS) stays on `boot_a`, and you dual-boot from the kShimC menu.

> Status: **running as a daily driver on real hardware** (12 GB / 256 GB model)
> Targets TB710FU only. Do not use this on other models or on locked devices.

---

## Overview

- **Kernel**: mainline-based `7.2.6-tb710fu` (QCOM/MSM patches + this project's fixes)
- **Boot**: ABL → kShimC menu on `boot_b` → Image (built-in initramfs) → `switch_root`
- **rootfs**: Arch Linux ARM (ext4, `sda15`)
- **Desktop**: GNOME 51 (Wayland) + GDM, Japanese UI / fcitx5-mozc
- **Video**: iris VPU hardware decoding (H.264 / HEVC / VP9 / AV1) + VA-API
- This repository manages the **build/flash scripts, device-side fixes, and documentation**

---

## Hardware status

| Hardware | Status | Notes |
|---|---|---|
| Internal display 3200×2000 | ✅ | Dual DSI + DSC, **120 Hz only** (60 Hz gives a black screen) |
| Touch / pen | ✅ | NT36532. Auto-recovery service for probe failures at boot |
| Audio | ✅ | 4× AW882xx + TDM, speakers / headphones / BT |
| Wi-Fi 7 (WCN7850 / ath12k) | ✅ | Measured **393 Mbps down / 347 Mbps up** (Ookla, same server) |
| Bluetooth | ✅ | Including BLE HID (keyboards) |
| **USB host (OTG)** | ✅ | USB-C hub, keyboard, wired LAN (`dr_mode=otg` + role switch) |
| **USB tethering (Android RNDIS)** | ✅ | Connects as `enu1` with DHCP when attached to a phone |
| **USB-C DP-alt (external display)** | ✅ | 1080p output; extended desktop on internal + external works |
| Suspend | ✅ | s2idle (pinned at boot). entry 23 ms / resume 13 ms / touch back in 0.3–0.5 s |
| Charging status | ✅ | Current sign fixed |
| Screen rotation | ✅ | Display handled by mutter, **pen corrected via libinput** (touch follows automatically) |
| **HW video decode** | ✅ | iris (`/dev/video0`). Verified up to 4K in Thorium / Firefox |
| HW encode (VA-API) | ⚠️ | Driver supports it (intended for OBS/VLC). Not verified in this setup |
| Camera | ❌ | No Linux driver |

---

## Boot chain and partitions

```
ABL
 └─ boot_b: kShimC menu (8 s, default Arch)
     └─ Image 7.2.6-tb710fu (built-in initramfs)
         └─ mount PARTNAME=arch-root (ext4, rw)
             └─ switch_root /sbin/init → systemd → GDM → GNOME
```

| Area | Contents |
|---|---|
| `sde11` (`boot_a`) | Android (ZUXOS). **Do not touch** |
| `sde41` (`boot_b`) | kShimC + Arch kernel |
| `sda15` (PARTLABEL `steamos` / LABEL `arch-root`) | Arch rootfs (126 GiB ext4) |

- Back to Android: `fastboot --set-active=a` → `fastboot reboot`
- Back to Arch: `fastboot --set-active=b` → `fastboot reboot`

---

## Setup (overview)

> This involves destructive operations. Always take a **full EDL backup** and
> save `boot_a` before you start.

1. **Build environment**: Linux PC + Docker (`kernel-build-x` image, `ARCH=arm64` cross-compile)
2. **Kernel**: build `Image` and modules from the upstream author's tree plus this project's patches
   (pin `KBUILD_BUILD_TIMESTAMP` etc. for reproducibility)
3. **Boot image**: pack kShimC + `Image` + DTB, then verify with `tools/steamos/verify_boot_image.py`
4. **Flashing**: `fastboot flash boot_b`, or `dd` from the diag shell
5. **rootfs**: unpack the Arch Linux ARM rootfs onto ext4 (raw `dd`, no sparse flash)
6. **First-time configuration**: firmware injection, display init order (`tb-native-display`),
   touch recovery, Wi-Fi/video/VA-API configuration

For detailed steps see **[docs/16-how-we-booted-ja.md](docs/16-how-we-booted-ja.md)**,
**[docs/17-arch-gnome-plan-ja.md](docs/17-arch-gnome-plan-ja.md)**, and
**[docs/19-arch-gnome-boots-ja.md](docs/19-arch-gnome-boots-ja.md)**.
Scripts live in [`tools/steamos/`](tools/steamos/).

---

## Operations

| What you want | Command |
|---|---|
| Screen is black (nothing drawn) | `sudo tb-screen-reset` (suspend→resume via rtcwake, ~8 s) |
| Pen position is off after rotation | `sudo tb-rotate-sync` (detect orientation → apply matrix → restart session) |
| Set orientation manually | `sudo tb-apply-matrix <0\|1\|2\|3>` |
| Touch not working (probe failed at boot) | `sudo modprobe -r nvt_36xxx && sudo modprobe nvt_36xxx` (usually auto-recovers) |
| Browsers with HW decode | `thorium` (Chromium with VA-API) / Firefox (prefs applied) |
| Adding packages | `pacman -S --needed --disable-sandbox <pkg>` (**`-Syu` is not allowed**) |

---

## Main fixes (differences from upstream)

| Fix | Details | Record |
|---|---|---|
| initramfs busybox architecture | x86_64 → aarch64 (the real cause of boot failure) | [12](docs/12-why-not-booting-hypotheses-ja.md) / [16](docs/16-how-we-booted-ja.md) |
| rootfs corruption from sparse flash | stale inodes → switched to raw `dd` | [18](docs/18-arch-migration-status-ja.md) / [19](docs/19-arch-gnome-boots-ja.md) |
| ath12k Oops | CE polling race → `tb_poll_off=1` | [21](docs/21-ath12k-oops-ja.md) |
| **Wi-Fi downlink throughput** | Fixed RX A-MPDU rejection (`tb_rx_ampdu=1`), 30 → 393 Mbps | [29](docs/29-wifi-throughput-fix-ja.md) |
| Charging status | Inverted current sign in `qcom_battmgr` | [20](docs/20-charging-state-ja.md) |
| USB host | DTB set to `dr_mode=otg` + `usb-role-switch` | [22](docs/22-usb-host-and-login-ja.md) |
| USB-C DP-alt | Enabled DP node + `typec_displayport` | [23](docs/23-dp-altmode-ja.md) |
| Android USB tethering | `CONFIG_USB_NET_RNDIS_HOST` + `is_rndis()` fix | [22](docs/22-usb-host-and-login-ja.md) |
| Pen correction on rotation | libinput calibration matrix + switch tool | [24](docs/24-rotation-ja.md) |
| Recovery from black screen | Automated suspend/resume via `rtcwake` | [25](docs/25-display-recovery-ja.md) |
| HW video decode | iris enabled (`/dev/video0`) | [27](docs/27-hw-video-decode-ja.md) |
| VA-API / browsers | qcom-va-driver + iris patch + Thorium / Firefox | [28](docs/28-vaapi-attempt-ja.md) / [30](docs/30-thorium-vaapi-success-ja.md) / [31](docs/31-firefox-vaapi-ja.md) |

---

## Known issues and limitations

- ~~Slow resume and a dead touchscreen after resume~~ → **fixed**. The 4.2 s pre-suspend
  filesystem sync is skipped (entry 4.24 s → 23 ms) and the NT36532 touch FW is revived
  by a RESX pulse + re-init right after resume (touch usable again in 0.3–0.5 s).
  See [34](docs/34-suspend-resume-fix-ja.md).
- **`deep` suspend hangs this firmware** (no wake). `mem_sleep` is pinned to s2idle at
  boot, so even tools that write `/sys/power/state` directly (e.g. `rtcwake`) are safe.
- ~~Plugging in a PD charger while suspended reboots the device~~ → **fixed** (pmic_glink
  defers client notifications during suspend). Plugging a charger while suspended now
  charges silently without waking the screen (set `pmic_glink.tb_defer_wake=1` to wake
  instead). See [32](docs/32-suspend-charging-reset-ja.md) and
  [33](docs/33-suspend-charging-reset-fix-ja.md).
- **Black screen after logging in at GDM** (DRM handover from greeter to session).
  Currently the login screen is used as-is; if it goes black, reboot to recover (root cause under investigation).
- The panel is **locked to 120 Hz**. Setting 60 Hz causes a black screen/breakage.
- The internal panel sometimes goes black on the first DP-alt hotplug (recovers by re-plugging or rebooting).
- Automatic rotation via the accelerometer is not supported (use manual rotation + pen correction).
- Auto brightness and camera are not supported.
- Chromium (stock Arch) does not support VA-API. Use **Thorium** or **Firefox** for HW decode.
- `pacman -Syu` is not allowed (it would overwrite the kernel). `IgnorePkg` is configured.

---

## Repository layout

| Path | Contents |
|---|---|
| [`docs/`](docs/) | Documentation (setup, hardware fixes, upstream research, work logs) |
| [`tools/steamos/`](tools/steamos/) | Build/flash/verify scripts, patches, rotation/display/Firefox tools |
| [`packaging/`](packaging/) | PKGBUILDs for extra packages (e.g. `thorium-browser-raspi-bin`) |
| `fcc/` | Primary sources of FCC filings (PDF/images, not tracked by git) |
| `work/` | Local working data and large binaries (not tracked by git) |
| `tb710fu-hyperos-steamos/` | Reference clone of the upstream author's repo (40 GB, not tracked by git) |

---

## Documentation

### Overview and getting started
- [16-how-we-booted-ja.md](docs/16-how-we-booted-ja.md) — Full record of getting to boot (the 9 decisive changes, reproduction steps)
- [26-own-vs-upstream-ja.md](docs/26-own-vs-upstream-ja.md) — Separating upstream (author/mainline/ALARM) work from this project's results
- [TB710FU-統合ドキュメント.md](docs/TB710FU-統合ドキュメント.md) — Consolidated early device analysis and research
- 01–03: Device analysis / GitHub survey / next steps

### Setup
- [17-arch-gnome-plan-ja.md](docs/17-arch-gnome-plan-ja.md) / [18-arch-migration-status-ja.md](docs/18-arch-migration-status-ja.md) / [19-arch-gnome-boots-ja.md](docs/19-arch-gnome-boots-ja.md)
- [22-usb-host-and-login-ja.md](docs/22-usb-host-and-login-ja.md) (USB host / login screen experiments)

### Hardware fixes
- [20-charging-state-ja.md](docs/20-charging-state-ja.md) / [21-ath12k-oops-ja.md](docs/21-ath12k-oops-ja.md) / [29-wifi-throughput-fix-ja.md](docs/29-wifi-throughput-fix-ja.md)
- [23-dp-altmode-ja.md](docs/23-dp-altmode-ja.md) / [24-rotation-ja.md](docs/24-rotation-ja.md) / [25-display-recovery-ja.md](docs/25-display-recovery-ja.md)
- [32-suspend-charging-reset-ja.md](docs/32-suspend-charging-reset-ja.md) — Reboot when plugging a PD charger during suspend (workaround and recovery)
- [33-suspend-charging-reset-fix-ja.md](docs/33-suspend-charging-reset-fix-ja.md) — **Fix for that issue** (pmic_glink defers notifications; verified resume + charging)
- [34-suspend-resume-fix-ja.md](docs/34-suspend-resume-fix-ja.md) — **Fast suspend/resume and touch recovery** (skip fs sync, re-init NT36532; note on the deep-suspend hang)

### Video / VA-API
- [27-hw-video-decode-ja.md](docs/27-hw-video-decode-ja.md) / [28-vaapi-attempt-ja.md](docs/28-vaapi-attempt-ja.md) / [30-thorium-vaapi-success-ja.md](docs/30-thorium-vaapi-success-ja.md) / [31-firefox-vaapi-ja.md](docs/31-firefox-vaapi-ja.md)

### Upstream research and references
- [06](docs/06-tb710fu-hyperos-steamos-ja.md) / [07a](docs/07a-tb710fu-linux-docs-ja.md) / [07b](docs/07b-tb710fu-linux-code-ja.md) — Survey of the upstream author's repository
- [04](docs/04-abl-rpmb-unlock-ja.md) / [05](docs/05-fcc-filing-ja.md) — ABL/RPMB, FCC filings
- [docs/fcc/](docs/fcc/) / [docs/sources/](docs/sources/) / [docs/issues/](docs/issues/)

### Past records (SteamOS port)
- [08](docs/08-plan-arch-ja.md) – [15](docs/15-steam-login-warp-ja.md) — How we got SteamOS booting (now running Arch)

---

## Credits

This project builds on the following upstream work.

- [lich-wang/tb710fu-hyperos-steamos](https://github.com/lich-wang/tb710fu-hyperos-steamos) — kernel patches, kShimC integration, board support
- [MeteoricmeteorLL/tb710fu-linux](https://github.com/MeteoricmeteorLL/tb710fu-linux) — DTS, panel/touch/audio/Wi-Fi patches
- [sunflower2333/kShimC](https://github.com/sunflower2333/kShimC), [Project-Aloha/DualBootKernelPatcher](https://github.com/Project-Aloha/DualBootKernelPatcher)
- [deinthoedoka/TB710FU-Archlinux](https://github.com/deinthoedoka/TB710FU-Archlinux) — VA-API driver (v1.3), Firefox prefs, some Wi-Fi/RNDIS findings
- [radxa-pkg/qcom-va-driver](https://github.com/radxa-pkg/qcom-va-driver) — VA-API backend for Qualcomm Iris
- Arch Linux ARM / GNOME / KDE / Thorium Browser / Linux mainline / Qualcomm

Firmware remains under the licenses of its respective rights holders. **Extract it from
your own device** (it is not included in this repository).

## License

- Scripts and documentation in this repository: **MIT** ([LICENSE](LICENSE))
- Kernel patches (`tools/steamos/patches/`, patches under `docs/`): **GPL-2.0**
- Third-party components: under their respective licenses
