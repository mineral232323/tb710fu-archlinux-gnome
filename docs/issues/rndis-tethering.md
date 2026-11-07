Title: USB tethering from an Android phone (RNDIS) does not work

## Summary

Plugging a phone in USB-tethering mode does not create a network interface. The phone
enumerates, but `rndis_host` fails with `missing cdc ether descriptor`.

## Environment

- Device: Lenovo Xiaoxin Pad Pro GT (TB710FU), SM8650
- Kernel: `7.2.6-tb710fu` (same base tree as this project)
- Phone used: Samsung Galaxy (`04e8:6863`, "tethering mode"), SuperSpeed

## Root cause (two parts)

1. `CONFIG_USB_NET_RNDIS_HOST` is **not set** in the kernel config (the base tree has
   `# CONFIG_USB_NET_RNDIS_HOST is not set`; `build/fragments/arch.config` does not
   add it either). Without it there is no `rndis_host` at all.
2. Even with `rndis_host` built, probe fails:

```
rndis_host 2-1:1.0: missing cdc ether descriptor
```

Android exposes RNDIS as class 224 (Wireless) / subclass 1 / protocol 3, but
`drivers/net/usb/cdc_ether.c:is_rndis()` only accepts class 2 (COMM) / subclass 2 /
protocol 0xff, so `usbnet_generic_cdc_bind()` requires a CDC Ethernet functional
descriptor and gives up.

## Fix that works on my setup

- `CONFIG_USB_NET_RNDIS_HOST=m` (and `CONFIG_USB_NET_CDC_MBIM=m` if you want MBIM,
  but that needs `cdc_wdm` too — not required for RNDIS).
- `cdc_ether.c:is_rndis()` also accepts
  `USB_CLASS_WIRELESS_CONTROLLER (224) / subclass 1 / protocol 3`.

## Result after the fix

```
rndis_host 2-1:1.0 usb1: register 'rndis_host' ... RNDIS device
rndis_host 2-1:1.0 enu1: renamed from usb1
```

- `enu1` appears and NetworkManager auto-connects it ("Wired connection 1").
- DHCP works (`172.22.82.x`), `ping` and HTTP to the outside work.
- The tablet's own NCM gadget still owns `usb0`, so there is no name clash
  (`usb0` DOWN when the phone is connected in host mode).
- USB hub / wired Ethernet through the same hub keep working.

## Proposal

I can send a PR with:

- `build/fragments/arch.config`: `CONFIG_USB_NET_RNDIS_HOST=m`
  (optionally `CONFIG_USB_NET_CDC_MBIM=m` + `CONFIG_USB_WDM=m`),
- a small `drivers/net/usb/cdc_ether.c` patch (Android RNDIS class) under
  `build/patches/`,
- a docs note ("USB tethering from a phone works; phone shows up as `enu1`").

Happy to split it or keep it as one patch. Is this something you'd want in the repo?
