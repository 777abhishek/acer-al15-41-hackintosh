# Hackintosh Tahoe Boot Hang Findings — Acer Aspire Lite AL15-41

Historical troubleshooting notes. Statements below distinguish observed behavior from hypotheses and may not describe the current working EFI. No EFI/configuration or raw logs are included in this public repository.

**Hardware:** Acer Aspire Lite AL15-41 · AMD Ryzen 7 5700U (8C/16T) · Radeon Vega 8 (`1002:164C`) · 16 GB RAM.
**OpenCore:** `1.0.8 DEBUG` (historical development snapshot; not included).

---

## 1. Facts Observed

### A. `IOPCIFamily` Flow (`apple-oss-distributions/IOPCIFamily`)
- **`pci (build ...)` → `[ PCI configuration begin ]`:**
  - `IOPCIBridge.cpp` logs `"pci (build ...)"` and flag bits during PCI bridge startup; `npci` clears flag bits (`0xc1080` for `npci=0x2000`, `0xc0080` for `npci=0x3000`). Both were observed on screen and both hang before `[ PCI configuration begin ]`.
  - `[ PCI configuration begin ]` is printed in `IOPCIConfigurator::configure()` (`IOPCIConfigurator.cpp`), reached from `addHostBridge(IOPCIHostBridge *)` (which binds root bridges into `IOPCIConfigEntry` structures before enumerating child devices/BARs).
  - Reference: `https://github.com/apple-oss-distributions/IOPCIFamily` (`IOPCIBridge.cpp`, `IOPCIConfigurator.cpp`).

### B. GitHub Issue References
- **`github.com/nullmoth/1401/issues/235`:** *Acer S16-41L (Ryzen 7 8745H, Radeon 780M only): macOS 15 & 26 stop right after "pci (build ...)" before `[ PCI configuration begin ]`.* (Same Acer + Insyde + AMD APU symptom.)
- **`github.com/nullmoth/nvidia-macos-driver/issues/558`:** *Lenovo Legion R9000P ARH7H (Ryzen 7 6800H + RTX 3060 Laptop): boot stops right after the pci banner, with SSDT CB-01 namespace failures.*
- **`github.com/nullmoth/1401/issues/124`:** *ASUS TUF A15 (Ryzen 7 7435HS): firmware mislabels MMIO ranges as RAM, requiring `DevirtualiseMmio = true`.*
- **`github.com/nullmoth/1401/issues/147`:** Not directly indexed in public search results (issue details unverified).

### C. `out5` vs `Vivobook-15-M1502YA-Hackintosh-main` (`config.plist`)
- **`Booter -> Quirks`:** Identical (`AvoidRuntimeDefrag=True`, `EnableSafeModeSlide=True`, `EnableWriteUnprotector=False`, `FixupAppleEfiImages=True`, `ProvideCustomSlide=True`, `RebuildAppleMemoryMap=True`, `SetupVirtualMap=True`, `SyncRuntimePermissions=True`, `DevirtualiseMmio=False`).
- **`UEFI -> Quirks`:** Identical.
- **`Kernel -> Quirks`:** Only differences: `CustomSMBIOSGuid` (`out5=False`, `vb=True`) and `DisableRtcChecksum` (`out5=False`, `vb=True`).
- **`Kernel -> Patch` (`probeBusGated`):** Both `12.0+` (`MaxKernel=24.99.99`, `Find=e0117200`, `Replace=00000300`) and `26.0+` (`MinKernel=25.0.0`, `MaxKernel=25.99.99`, `Find=e0117340`, `Replace=00000200`) are present and `Enabled=True` in `Resource\out5\EFI\OC\config.plist`.
- **PAT & non-monotonic time patches:** `out5` uses `Algrey / Zormeister` PAT + `Visual` non-monotonic time (`12.0+`); Vivobook uses `Shaneee / Zormeister` PAT + `laobamac` (`26.4+`).

### D. DSDT Inspection (`ACPI-Dump\DSDT.aml`)
- **`PCI0`:** Defined at offset `4476` with `_HID = PNP0A08`, `_CID = PNP0A03`, `_UID = 1`, `_BBN = 0`, `_INI` (+44), `_CRS` (+1066), no `_STA` override (default `0x0F`).
- **`EC__` vs `EC0`:** `DSDT.aml` defines `\_SB.PCI0.LPC0.EC__` (`PNP0C09`, offset `15814`). `EC0` appears in OEM `DSDT.aml` (1×), `SSDT7.aml` (6×), and `SSDT17.aml` (56×) — causing the OEM `\_SB.PCI0.LPC0.EC0 AE_NOT_FOUND` log. There is no `EC0` rename in `config.plist`.
- **`HPET` / `APIC`:** `HPET` (`PNP0103`), `PIC_`, and `TMR_` exist in `DSDT.aml`; `APIC` and `RTC0` names are not in `DSDT.aml` (`APIC.aml` is a separate OEM table).
- **`_OSI` / `XOSI`:** `DSDT.aml` contains 16 `_OSI` checks (`Windows 2001` through `Windows 2015`, plus `Linux`). `out5` has `SSDT-XOSI.aml` + `_OSI` → `XOSI` rename (`5F4F5349` → `584F5349`).

### E. Slow OpenCore Menu Cause (local debug log, not included)
- Elapsed time from `00:000` to `69:664` (~70 seconds) across 440 non-empty lines, with 1.5–2.0s pauses per log flush caused by `Misc -> Debug -> Target = 67` (`OC_LOG_FILE = 64` writing synchronously to FAT32 USB). Fixed in `out2`+ by setting `Target = 3`.

---

## 2. Hypotheses (Not Yet Confirmed)
1. **`ForgedInvariant.kext`:** May conflict or stall early PCI/TSC setup on this Renoir/Insyde firmware (Test A).
2. **Multi-core / APIC / TSC sync:** Booting with `cpus=1` tests whether the hang is SMP/APIC/core-init related before `[ PCI configuration begin ]` (Test B).
3. **Insyde MMIO map (`DevirtualiseMmio`):** Insyde firmware may require `DevirtualiseMmio = True` so `IOPCIFamily` / `addHostBridge` receives a clean MMIO map (Test C).
4. **`SSDT-XOSI.aml` + `_OSI` rename:** Spoofing `Windows 2015` in `DSDT.aml` (`OSTB` / `TPOS` / `OSSP`) may alter PCI/ACPI `_INI` or `_CRS` behavior on this Acer DSDT (Test D).

---

## 3. Isolated Test Matrix (One Change Per Copy from `out5`)

| Test | Folder | Single Change | `ocvalidate` | Last Screen Line |
|---|---|---|---|---|
| **A** | `build\tests\test-A\EFI` | `ForgedInvariant.kext` `Enabled = False` | Passed (0 issues, 4 ms) | *Pending boot test* |
| **B** | *(removed after test)* | `boot-args` += `cpus=1` | Passed (0 issues, 3 ms) | Still hangs at `"pci (build ...)"` (same issue) |
| **C** | *(removed after test)* | `Booter -> Quirks -> DevirtualiseMmio = True` | Passed (0 issues, 3 ms) | Still hangs at `"pci (build ...)"` (same issue) |
| **D** | `build\tests\test-D\EFI` | `SSDT-XOSI.aml` + `_OSI to XOSI` `Enabled = False` | Passed (0 issues, 3 ms) | *Pending boot test* |
