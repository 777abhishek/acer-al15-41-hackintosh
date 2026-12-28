# Hardware findings and feasibility

This is the pre-build feasibility assessment. For post-build owner-reported results and known failures, see [device-status.md](../device-status.md). Hypotheses below are not claims of current behavior.

## Graphics

**Machine ID:** Radeon `1002:164C`; CPU Ryzen 7 5700U with Vega 8-class integrated graphics.

**Evidence:** A Reddit Tahoe success post reports a Huawei MateBook D15 with the same Ryzen 7 5700U / Vega 8 and says 3D acceleration works. A separate Tahoe 26.2 listing for Lenovo Air 15ALC reports Ryzen 7 5700U, Radeon `164C`, and NootedRed. A 5700U EFI project documents NootedRed graphics acceleration on Ventura through Sequoia. These are strong family/device matches, not an Acer-specific test.

**Build approach:** AMD kernel patches for the exact macOS build; Lilu before NootedRed; enable graphics acceleration only once the installer can boot with a safe framebuffer/recovery path. Check actual resolution, Metal/QE acceleration, sleep/wake, external display and stability separately. Don't assume Tahoe updates behave identically. The laptop BIOS may not expose UMA memory settings; inspect rather than assume. Avoid random framebuffer/device-property recipes from other APUs.

## Keyboard

The report contains a USB Composite Device `VID_3554&PID_FC03` and a child `HID Keyboard Device` with the same VID/PID. This points to a USB HID keyboard path. A separate 5700U laptop EFI reports keyboard support via VoodooPS2. During macOS boot, inspect IORegistry/USB enumeration to determine whether this Acer exposes the internal keyboard as USB HID or PS/2; use the matching path. A correct USB map must retain the internal keyboard's port if it is USB. Test typing at installer, login, sleep/wake, and function/brightness keys.

## Touchpad

The report identifies `ACPI\FTCS1000` as I2C HID and controller nodes `ACPI\AMDI0010`. This is not enough to assume an ELAN-specific satellite: start with VoodooI2C + VoodooI2CHID, with the AMD-capable VoodooGPIO/VoodooI2C release. AMD support was added upstream in VoodooI2C 2.9. If detected but silent, try polling (`-vi2c-force-polling`) as a diagnostic/fallback; if polling works, then tune ACPI GPIO/interrupt resources for proper interrupt mode. Confirm the HID device attaches and gestures work. No exact Acer + FTCS1000 macOS success report was found in this research.

## Other setup dependencies that affect these targets

- **ACPI:** dump this Acer's own tables; generate laptop-specific EC/USBX, PLUG-ALT, XOSI (if needed), and touchpad/GPIO SSDTs only from evidence. AMD generic desktop SSDTs are not automatically appropriate.
- **USB:** create a real map for this laptop in Windows with USBToolBox; retain internal keyboard, installer USB, and any internal USB devices needed. Follow AMD controller guidance, including RHUB reset only if enumeration requires it.
- **Tahoe bootstrap:** build and validate OpenCore and AMD kernel patches against the exact Tahoe build. Maintain a USB fallback EFI and verbose logs.
- **Display wiring:** verify built-in panel ownership and backlight behavior. Similar GPU ID does not prove same panel routing or framebuffer configuration.

## Confidence snapshot

| Item | Evidence level | Remaining Acer-specific check |
|---|---|---|
| Vega acceleration | Strong precedent: same 5700U on Tahoe; exact `164C` Tahoe configuration | Display ownership, acceleration stability, current Tahoe build |
| Keyboard | USB HID identity in report; known PS/2 method on comparable 5700U EFI | Confirm actual macOS bus; USB port map or PS/2 attach; hotkeys |
| Touchpad | Exact `FTCS1000` I2C HID ID; AMD VoodooI2C support and comparable 5700U success | ACPI GPIO resources, attach, polling/interrupt behavior, gestures |
