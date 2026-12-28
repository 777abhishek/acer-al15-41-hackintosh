# Research links and what they establish

## Closest hardware matches

- [Tahoe on Huawei MateBook D15, Ryzen 7 5700U + Vega 8](https://www.reddit.com/r/hackintosh/comments/1oyr8wh/tahoe_running_on_huawei_matebook_d15_ryzen_7/) — user reports Tahoe, 3D acceleration; other features in that post were incomplete. Same CPU/iGPU family, different laptop.
- [Lenovo Air 15ALC Tahoe 26.2 listing](https://imacos.top/2026/04/08/air-15alc-2021/) — lists Ryzen 7 5700U, Radeon `164C`, NootedRed, and VoodooI2C. Third-party EFI listing, not upstream validation; useful exact device-ID lead.
- [5700U OpenCore EFI project](https://github.com/pietrovieira/hackintosh-ryzen-7-5700u-opencore-efi) — reports Vega acceleration via NootedRed, keyboard via VoodooPS2, I2C touchpad via VoodooI2C/HID. Its README targets Ventura–Sequoia and Intel Wi-Fi; do not assume its EFI supports Tahoe or Acer.
- [NootedRed 5700U discussion](https://github.com/ChefKissInc/NootedRed/discussions/239) — 5700U user reports Sonoma and Sequoia success.
- [Dell Inspiron 7415 NootedRed video](https://www.youtube.com/watch?v=CdLvTaBCYyA) — setup demonstrated on a Ryzen 7 5700U laptop (Ventura/Sonoma period).

## Upstream build guidance

- [ChefKiss Hackintosh guide](https://chefkiss.dev/guides/hackintosh/) — AMD laptop and NootedRed workflow entry point; follow current pages and matching macOS version.
- [NootedRed project](https://github.com/ChefKissInc/NootedRed) — upstream source/releases/discussions; check current Tahoe notes and known issues before enabling.
- [Dortania AMD guide](https://dortania.github.io/OpenCore-Install-Guide/AMD/zen.html) — AMD kernel patches/OpenCore basics; adapt desktop examples carefully for laptop ACPI.
- [VoodooI2C releases](https://github.com/VoodooI2C/VoodooI2C/releases) — release notes announce AMD controller support (2.9). Use compatible current release, not old Intel-only builds.
- [VoodooI2C installation and polling guidance](https://github.com/VoodooI2C/VoodooI2C/blob/master/Documentation/Installation.md) — polling fallback and GPIO/interrupt troubleshooting.
- [Dortania laptop kext/input guide](https://dortania.github.io/OpenCore-Install-Guide/ktext.html) — keyboard bus identification and VoodooPS2 vs I2C-HID driver roles.
- [USBToolBox](https://github.com/USBToolBox/tool) and [Dortania AMD USB mapping](https://github.com/dortania/OpenCore-Post-Install/blob/master/usb/amd-mapping/amd.md) — build the per-machine USB map and handle AMD controllers.
- [Dortania USB mapping guide](https://dortania.github.io/OpenCore-Post-Install/usb/manual/manual.html) — map ports; AMD systems may need RHUB reset for ports not enumerating.
- [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) — generate unique platform identity; never reuse another EFI's values.
- [OpenCorePkg](https://github.com/acidanthera/OpenCorePkg) — upstream OpenCore binaries, docs and validation tool.

## Notes on evidence

A matching CPU or PCI device ID raises confidence, but does not establish identical ACPI, panel wiring, BIOS behavior, USB layout, or touchpad GPIO mapping. The exact Acer AL15-41 / FTCS1000 macOS EFI was not found during this search. Treat public EFI folders as reference material, not ready-to-install artifacts. Verify current release versions and Tahoe build compatibility before use.
