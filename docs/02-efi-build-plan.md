# Staged EFI build plan

This plan builds a tailored EFI rather than installing a prebuilt one. Do each stage with the laptop's internal drive untouched until USB boot, input and graphics have been checked.

## Stage 0 — collect and protect

1. Back up the Windows data and existing EFI/recovery information. Make a Windows recovery USB.
2. Record exact Acer model/SKU, BIOS settings, current Tahoe version targeted, screen resolution/refresh, and whether BIOS offers UMA/framebuffer memory or graphics mode.
3. Keep hardware reports, Windows driver exports, SMBIOS data, and raw ACPI dumps private and out of public commits. Get the full ACPI DSDT/SSDT dump from this Acer using SSDTTime; do not borrow one from another laptop.
4. Identify the USB keyboard path in Device Manager/tree and record ports. Windows report says USB HID child `3554:FC03`; verify it is not an auxiliary hotkey interface.

## Stage 1 — create baseline OpenCore EFI

1. Start from the current Dortania OpenCore guide plus ChefKiss AMD laptop/NootedRed notes. Use the AMD kernel patches for the exact Tahoe release and CPU core count (8 cores); verify patch source/version before building.
2. Use current stable OpenCore and matching kext versions. Build minimal EFI: OpenRuntime, HfsPlus (if needed), Lilu, VirtualSMC, AppleMCEReporterDisabler, AMD CPU patches, laptop ACPI. Do not add graphics/input experiments all at once.
3. Generate a unique SMBIOS with GenSMBIOS only when needed; do not publish serial/MLB/ROM. Keep Secure Boot disabled for OpenCore as required by the chosen config.
4. Validate `config.plist` with ocvalidate from the exact OpenCore package. Boot only from USB; keep Windows Boot Manager intact.

## Stage 2 — boot installer / recovery path

1. First aim for stable verbose boot and installer using a fallback display mode. Keep a second bootable EFI USB.
2. If the installer stalls, capture the full verbose stop and OpenCore log; change one variable per attempt. Save each known-good config.
3. Don't enable NootedRed during initial install unless the current NootedRed instructions for the targeted Tahoe build say to. Once the OS boots reliably, enable Lilu before NootedRed and verify GPU attach/Metal/QE.
4. Confirm internal panel and brightness. If blank, boot with the graphics kext disabled from the EFI picker/config backup; inspect panel routing and logs before changing device properties.

## Stage 3 — keyboard and touchpad

1. Confirm keyboard enumeration. If macOS sees it as USB HID, include its physical USB port in the USB map; native HID should handle it without PS/2 emulation. If it is PS/2, use VoodooPS2 keyboard plugin. Avoid duplicate keyboard/input providers.
2. For touchpad use AMD-enabled VoodooI2C, VoodooGPIO and VoodooI2CHID in compatible versions, with their documented dependency/load order. Inspect IORegistry to verify `AMDI0010` controller and `FTCS1000` device attach.
3. If touchpad attaches but has no movement, try `-vi2c-force-polling`. If polling makes it work, use that as a baseline, then determine GPIO/interrupt configuration from this Acer's ACPI tables. Test click, movement, two-finger scroll and gestures.
4. Map USB ports with USBToolBox from Windows after basic input works; keep internal keyboard and installer USB functional. For AMD controllers, use Dortania's AMD mapping guidance and add an RHUB reset only if enumeration evidence calls for it.

## Stage 4 — make repeatable and document

1. Test cold boot, restart, shutdown, sleep/wake, display brightness, keyboard keys and touchpad gestures after each change.
2. Save EFI snapshots named by stage/date. Keep one untouched recovery USB and one working Windows boot route.
3. Only after repeated USB boots succeed, consider installing OpenCore to a separate EFI partition/drive. Do not overwrite Windows boot files.
4. Record exact Tahoe build, OpenCore/kext versions, ACPI files, config diff, logs and known failures in a build log.

## Stop points

- No boot: revert to last saved EFI and inspect verbose log.
- Graphics panic/black panel: disable NootedRed for recovery; check Tahoe compatibility, device ID and panel routing.
- Keyboard absent: identify USB vs PS/2 path and confirm port mapping/provider; use external USB keyboard for recovery.
- Touchpad absent: check I2C controller/device attachment before trying more kexts; compare polling and interrupt paths; inspect ACPI GPIO resources.

This document is an investigation/build sequence, not authorization to download binaries from unofficial mirrors or to flash firmware. Use upstream project releases and checksums where available.
