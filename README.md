# macOS Tahoe on Acer Aspire Lite AL15-41

OpenCore Hackintosh notes for this laptop, dual-booted with Windows 11.

> This is a machine-specific research log, not a ready-to-boot EFI or an installation guide. It is not supported or guaranteed. Back up your data and keep a known-good recovery EFI before making changes.

## Hardware and software

| Item | Detail |
|---|---|
| Laptop | Acer Aspire Lite AL15-41 |
| CPU / GPU | AMD Ryzen 7 5700U, integrated Radeon |
| RAM | 16 GB |
| Wi-Fi | Realtek RTL8851BE (`10ec:b851`) |
| Bluetooth | Realtek USB adapter (`13d3:3601`) |
| Audio | Realtek ALC256 |
| macOS | Tahoe 26.7.5 (25G450) |
| Bootloader | OpenCore |
| SMBIOS | MacBookPro16,2 |

## Status

| Feature | Status | Notes |
|---|---|---|
| Graphics acceleration | Works | NootedRed 0.9.0 |
| Wi-Fi (open, hotspot) | Works | AirportRTW 2.3.3 |
| Wi-Fi WPA2-Enterprise (EAP-TLS) | **Does not work** | EAP authentication fails |
| Wi-Fi 6 | Untested | |
| Bluetooth | Works | Phone and earbuds |
| Speakers, microphone | Works | `alcid=21` |
| Headphone jack | Untested | |
| Trackpad | Works | VoodooI2C, polling mode |
| Keyboard, brightness keys | Mostly works | Some special keys incomplete |
| RGB keyboard backlight | Works | ClevoCtl |
| Fan boost | Works | `Fn+1` (firmware) |
| Android USB tethering | Works | HoRNDIS |
| Sleep | **Does not work** | Fan keeps running with lid closed |
| iMessage / FaceTime | **Not reliable** | Sign-in problems |

These are owner-reported results on one laptop. Details: [device-status.md](./docs/device-status.md). Older build and boot-hang notes are in [docs/history](./docs/history/).

## EFI configuration notes

**ACPI:** `SSDT-EC`, `SSDT-USBX`, `SSDT-PNLF`, `SSDT-XOSI`, `SSDT-PLUG-ALT`, `SSDT-CLVK`

**Main kexts**

- Core: Lilu 1.7.3, VirtualSMC, RestrictEvents, ForgedInvariant, AppleMCEReporterDisabler
- Graphics and audio: NootedRed, AppleALC
- Wi-Fi: AMFIPass, AirportRTW
- Bluetooth: BlueToolFixup, RealtekBluetoothFirmware, RealtekBTPatcher, RTLAirBridge 1.1.1
- Input: VoodooI2C, VoodooI2CHID, VoodooPS2Controller, BrightnessKeys, ClevoCtl
- Power: SMCBatteryManager, AMDRyzenCPUPowerManagement 0.7.8, SMCAMDProcessor
- Other: NVMeFix, USBToolBox + UTBMap, RealtekRTL8111, HoRNDIS

**boot-args**

```
-lilubetaall revblock=media npci=0x3000 -amfipassbeta -rtbtlefix -btlfxallowanyaddr -btlfxboardid -vi2c-force-polling alcid=21
```

## Wi-Fi notes

- The reported working configuration uses AirportRTW 2.3.3. Its load order and requirements are release-specific; follow that project's current documentation.
- AirPort_RTW89 0.8.5 caused a boot hang on this machine. Do not copy its configuration to a working/internal EFI; experimental driver changes belong on a separate test USB first.
- An experimental Wi-Fi driver was also associated with a missing menu bar. Treat boot hangs, missing networking, and menu-bar loss as rollback conditions, not as evidence to repair APFS.
- If connecting is slow, try setting Private Wi-Fi address to Off for that network. It helped here.

## Known limitations

- Sleep/wake is unreliable; the fan continues running when the lid is closed.
- WPA2-Enterprise EAP-TLS does not authenticate. Wi-Fi 6 and the headphone jack have not been tested.
- Some keyboard/function-key mappings are incomplete.
- iMessage registration and FaceTime sign-in are unreliable.

## What is and is not published

The complete generated EFI, kext/driver binaries, SMBIOS data, raw ACPI dumps, and Windows hardware inventory are intentionally excluded. They contain machine-specific identifiers, third-party code and/or hardware details. A sanitized, **non-bootable** configuration reference is available at [reference/config.sample.plist](./reference/config.sample.plist); its use and limitations are described in [reference/README.md](./reference/README.md). Do not reuse another person's SMBIOS values. Build your own EFI from current upstream OpenCore and kext releases, and review each upstream license before downloading or redistributing it.

The local `build_efi.py` script is not included: it depends on an omitted base EFI and a private SMBIOS file, so it is not a reproducible public build. The documentation and small helper scripts are references; they do not create or validate a complete EFI.

The original content in this repository is under the [MIT License](./LICENSE). Third-party components remain under their own licenses.

## Keyboard backlight (ClevoCtl)

Do this before running `kblight-install.sh`. Back up your EFI first.

1. Fork [ClevoCtl](https://github.com/rccce/ClevoCtl) and run the **ClevoCtl build** workflow under Actions. Download the `ClevoCtl` artifact to get `ClevoCtl.kext`. Its README is in Chinese.
2. Copy `ClevoCtl.kext` to `EFI/OC/Kexts/` and `SSDT-CLVK.aml` from the same repo to `EFI/OC/ACPI/`.
3. Add the kext under `Kernel -> Add` and the table under `ACPI -> Add` in `config.plist`.
4. On this RGB keyboard, if colours do not work, set `KeyboardType` to `rgb` in the kext's `Info.plist`.
5. Reboot and check with `sysctl debug.clevoctl`.

## Tools in this repo

| File | What it does |
|---|---|
| `kblight-install.sh` | Builds the "Keyboard Light" menu bar app (needs ClevoCtl) |
| `menustats-install.sh` | Builds "Menu Stats": CPU, temperature, power, RAM, network speed |
| `efi_map.py` | Read-only map of EFI kexts and dependencies |

The installers need the Xcode Command Line Tools. Run them without `sudo`; they ask for the password when needed. Each installs a narrowly-scoped helper and a passwordless `sudo` rule for that helper. Review the scripts before running them and remove the helper and sudoers entry if you uninstall the app.

`kblight-install.sh` does not edit or mount an EFI. If ClevoCtl needs RGB mode, back up your EFI and make the required kext change manually after confirming the correct volume.

`efi_map.py` can wrongly report AirportRTW as missing `IOSkywalkFamily`, because it does not count Apple's built-in copy.

## Uninstall

Keyboard Light:

```sh
launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/local.keyboardlight.plist
pkill -x KeyboardLight
rm -rf "/Applications/Keyboard Light.app" ~/Library/LaunchAgents/local.keyboardlight.plist
sudo rm /Library/PrivilegedHelperTools/kblight /private/etc/sudoers.d/clevo
```

Menu Stats:

```sh
launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/local.menustats.plist
pkill -x MenuStats
rm -rf "/Applications/Menu Stats.app" ~/Library/LaunchAgents/local.menustats.plist
sudo rm /Library/PrivilegedHelperTools/menustats-mode /private/etc/sudoers.d/menustats
```

A "no such process" message from `launchctl` or `pkill` only means the app was not running.

## Setup cautions

- Generate your own SMBIOS serial, board serial, UUID and ROM. Never reuse or publish them.
- Keep a bootable USB or a copy of your working EFI before changing anything.
- Do not use OpenCore's Reset NVRAM on this laptop without a recovery plan; it removed boot entries here.

## Credits

[OpenCore](https://github.com/acidanthera/OpenCorePkg), [Lilu and Acidanthera kexts](https://github.com/acidanthera), [NootedRed](https://github.com/ChefKissInc/NootedRed), [ClevoCtl](https://github.com/rccce/ClevoCtl), AirportRTW by souissiak1-maker, and the authors of the other kexts listed above.
