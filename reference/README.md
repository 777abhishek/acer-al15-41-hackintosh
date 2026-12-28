# Sanitized OpenCore config sample

`config.sample.plist` is a sanitized reference generated from a local EFI snapshot. The original SMBIOS serial number, board serial (MLB), ROM address, and system UUID have been removed.

## Important

- This is **not a complete EFI and is not ready to boot**. OpenCore, ACPI tables, UEFI drivers, resources, and kext bundles are not included.
- Before using it, build an EFI for your own hardware, obtain current dependencies from their official upstream projects, and follow each project's license.
- Generate unique `SystemSerialNumber`, `MLB`, `ROM`, and `SystemUUID` values for your own machine. Do not copy values from any sample or another person's EFI.
- Recheck every ACPI path, device property, USB map, kernel patch, kext version/load order, boot argument, and Secure Boot/SIP setting for your exact hardware and macOS version.
- The source EFI used to make this sample has been reported working on one Acer Aspire Lite AL15-41; that report does not mean this redacted sample will boot or work on another machine.

The matching feature status and limitations are documented in [device-status.md](../docs/device-status.md).
