# s8hid — S8 HID Keyboard+Mouse (CGM)

<div align="center">

![Version](https://img.shields.io/badge/version-v4.4%20(code%2045)-blue?style=for-the-badge)
![Platform](https://img.shields.io/badge/device-Samsung%20Galaxy%20S8%20(dreamlte)-orange?style=for-the-badge)
![KernelSU](https://img.shields.io/badge/KernelSU-module-green?style=for-the-badge)

**Own KernelSU/Magisk module turning a Samsung Galaxy S8 into a USB HID Keyboard (`/dev/hidg0`) + Mouse (`/dev/hidg1`) with auto-recovery, NetHunter chroot bridge, and WebUI.**

</div>

---

## Overview

`s8hid` is the companion HID KernelSU module built specifically for the [**CatGroupMeow Kernel (`4.4.302-catgroupmeow-v3.7.12+`)**](https://github.com/catgroupmeowoffical/kernel).

### Key Features

- **Dual USB HID Gadget:** Exposes both a USB HID keyboard (`/dev/hidg0`) and a USB HID mouse (`/dev/hidg1`) to a connected PC.
- **Auto-Recovery Watchdog:** Probes the host connection every 10 seconds and automatically performs USB rebind with PID rotation to bypass Windows HID descriptor caching.
- **Clean USB Composite Rebuild:** Rebuilds the USB configuration cleanly as `hid` (keyboard + mouse) + `adb`.
- **NetHunter Chroot Integration:** Bridges HID mouse/keyboard control into a Kali NetHunter chroot (`nhid.sh`).
- **CLI Mouse Control:** Send movement, clicks, and scroll events with `mouse.sh move|click|wheel`.
- **WebUI Control Panel:** Built-in KernelSU Manager WebUI (`webroot/index.html`).

---

## Requirements

- **Device:** Samsung Galaxy S8 (`SM-G950F` / `dreamlte`, Exynos 8895)
- **Kernel:** [`catgroupmeowoffical/kernel`](https://github.com/catgroupmeowoffical/kernel) `4.4.302-catgroupmeow-v3.7.12` or newer (with `CONFIG_USB_CONFIGFS=y`, `CONFIG_USB_CONFIGFS_F_HID=y`, and hardened `f_hid` patches)
- **Root:** KernelSU / BakaSU (or Magisk)

---

## Installation

Download `s8hid-v4.4.zip` from the [**`s8hid-v4.4` Release**](https://github.com/catgroupmeowoffical/s8hid/releases/tag/s8hid-v4.4) and install via `ksud`:

```bash
ksud module install /sdcard/Download/s8hid-v4.4.zip
```

Or flash/install it in the **KernelSU Manager** app, then **reboot**. After rebooting, open the **s8hid** WebUI or tap **Action** in KernelSU Manager.

---

## Module Contents

| File | Description |
| --- | --- |
| `module.prop` | Module metadata (`id=s8hid`, `version=v4.4`, `versionCode=45`, `author=catgroupmeow`) |
| `action.sh` | KernelSU Manager **Action** button handler (status, quick actions, recovery) |
| `customize.sh` | Installer hook (stops old daemon, sets permissions) |
| `post-fs-data.sh` | Early boot hook preparing gadget/module state |
| `service.sh` | Background service & auto-recovery watchdog (10s host probe + PID rotation) |
| `rebind.sh` | Clean USB configfs unbind/rebind script with PID rotation |
| `mouse.sh` | USB HID mouse CLI helper (`move`, `click`, `wheel`) |
| `typekey.sh` | USB HID keyboard typing helper (`/dev/hidg0`) |
| `nhid.sh` | NetHunter chroot HID bridge & control helper |
| `uninstall.sh` | Cleanly stops the daemon and removes lock/log files on uninstall |
| `webroot/index.html` | KernelSU WebUI remote control panel |

---

## Related Repository

- **Kernel source, config & patches:** [`catgroupmeowoffical/kernel`](https://github.com/catgroupmeowoffical/kernel)
