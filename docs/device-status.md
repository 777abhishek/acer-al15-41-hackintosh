# Device and feature status

Machine-specific notes for the Acer Aspire Lite AL15-41 with Ryzen 7 5700U. This status is based on the owner's reported testing and the local generated config snapshot; it is not an independent hardware validation. Results can change with macOS updates, kext versions, BIOS settings, or USB maps.

## Tested/reported status

| Component | Hardware / configuration | Status | Known details and caveats |
|---|---|---|---|
| macOS boot | macOS Tahoe 26.7.5 (`25G450`), OpenCore 1.0.8-based config | Boots with the known-good EFI | Keep a separate recovery EFI. A later experimental Wi-Fi configuration caused a boot hang; do not treat every config in local build folders as bootable. |
| CPU | AMD Ryzen 7 5700U, 8 cores / 16 threads | Working in the reported setup | AMD kernel patches must match the installed macOS build. |
| Integrated graphics | Radeon Vega-class iGPU (`1002:164C`), NootedRed 0.9.0 | Acceleration reported working | No claim is made for external display, all video codecs, or every Tahoe update. |
| Wi-Fi | Realtek RTL8851BE (`10EC:B851`), AirportRTW 2.3.3 | Open-network/hotspot use reported working | WPA2-Enterprise EAP-TLS authentication fails. Wi-Fi 6 is untested. If connection is slow, turning Private Wi-Fi Address off for that network helped on this machine. |
| Experimental Wi-Fi | AirPort_RTW89 0.8.5 | **Failed on this machine; do not use as the known-good setup** | An attempted configuration hung during boot and was associated with a missing menu bar. RTL8851BE support was explicitly experimental in the checklist. Keep this driver on a disposable test EFI only, if retesting at all. |
| Bluetooth | Realtek USB Bluetooth `13D3:3601`; RealtekBluetoothFirmware, RealtekBTPatcher, BlueToolFixup | Phone and earbuds reported working on the known-good EFI | A test configuration using `-owlyeb1off` made the Bluetooth toggle turn itself off. That experimental result is not resolved and should not be represented as working. |
| Speakers / microphone | Realtek ALC256, `alcid=21`, AppleALC | Working, reported | Headphone jack is untested. |
| Touchpad | FocalTech FTCS1000 on AMD I2C (`AMDI0010`); VoodooI2C 2.9.1 + VoodooI2CHID; `-vi2c-force-polling` | Working, reported | GPIO/interrupt-mode behavior is not established; polling is part of the reported setup. |
| Keyboard | Internal keyboard; VoodooPS2Controller in the local config snapshot | Basic use reported | Some special/function-key mappings remain incomplete. |
| Brightness keys | BrightnessKeys | Mostly working, reported | Verify screen brightness after macOS updates. |
| Keyboard backlight | ClevoCtl and the Keyboard Light helper | Working, reported | The helper requires a narrowly-scoped privileged helper. It no longer mounts or edits an EFI automatically. |
| Fan boost | Firmware `Fn+1` shortcut | Working, reported | No macOS fan-control kext behavior is claimed. |
| Android USB tethering | HoRNDIS | Working, reported | Not a substitute for validating Wi-Fi. |
| Ethernet | RealtekRTL8111 | Configured | No explicit end-to-end throughput/reliability result was recorded here. |
| USB ports | USBToolBox + UTBMap | Configured | The map is machine-specific. Recheck internal Bluetooth, keyboard, and installer ports after hardware or BIOS changes. |
| Battery / power telemetry | SMCBatteryManager; AMD power-management tools were used during development | Partial / not fully documented | No claim for accurate battery health, temperature, or every power mode. |
| NVMe | NVMeFix | Present in local config snapshot | No separate benchmark or stress test recorded. |
| Sleep / wake | Lid-close sleep | **Does not work reliably** | Fan continues running with the lid closed. Shut down instead of relying on sleep. Sleep/wake recovery is not validated. |
| iMessage / FaceTime | MacBookPro16,2 SMBIOS model | **Not reliable** | iMessage registration was rejected (`6009`); FaceTime requested sign-in again. Never reuse or publish this machine's serial, MLB, ROM, or UUID. Generate unique values for each machine. |

## Driver/config snapshot versions

The following versions were read from a local generated EFI snapshot on 2026-12-28. That EFI and its config are excluded from this repository because they contain machine identity data and third-party binaries. This table is a historical reference, **not** a release manifest and not proof that each kext is in the user's currently booted EFI.

| Component | Version in local snapshot |
|---|---:|
| OpenCore | 1.0.8-based config |
| Lilu | 1.7.3 |
| VirtualSMC | 1.3.9 |
| NootedRed | 0.9.0 |
| AirportRTW | 2.3.3 |
| AMFIPass | 1.4.1 |
| BlueToolFixup | 2.7.3 |
| RealtekBluetoothFirmware | 1.0.2 |
| RealtekBTPatcher | 1.0.2 |
| VoodooI2C | 2.9.1 |
| VoodooI2CHID | 1.0 |
| AppleALC | 1.9.9 |
| USBToolBox | 1.2.0 |
| UTBMap | 1.1 |
| RealtekRTL8111 | 3.0.0 |

## Recovery and change-control notes

- Keep a bootable, untouched backup EFI and Windows Boot Manager available before testing.
- Test bootloader, kernel, ACPI, and kext changes from a separate USB EFI first. Do not overwrite the internal EFI until multiple cold boots and device tests pass.
- Change one variable at a time and record the last verbose line. A boot hang is not, by itself, evidence of APFS corruption; do not run snapshot-revert or destructive disk commands without an identified volume-level fault and a backup.
- Do not reset NVRAM as a generic troubleshooting step on this laptop; it removed boot entries during earlier testing.
- The EFI/config and raw logs are intentionally not published. They can contain unique SMBIOS values, network identifiers, firmware details, or other machine-specific data.
