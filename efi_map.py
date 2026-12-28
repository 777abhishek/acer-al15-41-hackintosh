#!/usr/bin/env python3
"""Read-only map of an OpenCore EFI: load order, dependencies, what breaks what.
Usage: python3 efi_map.py [path/to/config.plist]
Writes efi-map.txt to the Desktop. Changes nothing in the EFI."""
import os, plistlib, sys

cfg = sys.argv[1] if len(sys.argv) > 1 else ""
if not os.path.isfile(cfg):
    sys.exit("Pass the path to the config.plist you want to inspect.")
oc = os.path.dirname(cfg)
with open(cfg, "rb") as f:
    c = plistlib.load(f)
out = []
say = out.append

say("BOOT ORDER")
say("Laptop firmware -> OpenCore -> UEFI drivers -> ACPI tables -> kext blocks/patches -> kexts (order below) -> macOS")

say("\nUEFI DRIVERS")
for d in c.get("UEFI", {}).get("Drivers", []):
    if isinstance(d, str):
        say("  " + d)
    else:
        say("  %s %s" % ("on " if d.get("Enabled") else "off", d.get("Path", "?")))

say("\nACPI TABLES")
for a in c.get("ACPI", {}).get("Add", []):
    say("  %s %s" % ("on " if a.get("Enabled") else "off", a.get("Path", "?")))

kern = c.get("Kernel", {})
say("\nKERNEL BLOCKS (Apple parts switched off)")
for b in kern.get("Block", []):
    if b.get("Enabled"):
        say("  %s (%s)" % (b.get("Identifier"), b.get("Strategy", "Disable")))

nvram = c.get("NVRAM", {}).get("Add", {}).get("7C436110-AB2A-4BBB-A880-FE41995C9F82", {})
say("\nBOOT-ARGS\n  " + str(nvram.get("boot-args", "(none)")))

kexts = []
for n, k in enumerate(kern.get("Add", []), 1):
    path = os.path.join(oc, "Kexts", k.get("BundlePath", ""))
    try:
        with open(os.path.join(path, "Contents", "Info.plist"), "rb") as f:
            info = plistlib.load(f)
    except Exception:
        info = None
    i = info or {}
    match = set()
    for p in i.get("IOKitPersonalities", {}).values():
        for key in ("IOPCIMatch", "IOPCIPrimaryMatch", "IONameMatch"):
            v = p.get(key)
            if v:
                match.add(" ".join(v) if isinstance(v, list) else str(v))
        if "idVendor" in p and "idProduct" in p:
            match.add("USB %04x:%04x" % (p["idVendor"], p["idProduct"]))
    kexts.append(dict(
        n=n, on=bool(k.get("Enabled")), path=k.get("BundlePath", "?"),
        found=info is not None, id=i.get("CFBundleIdentifier", "?"),
        ver=i.get("CFBundleShortVersionString") or i.get("CFBundleVersion", "?"),
        libs=list(i.get("OSBundleLibraries", {})), match=sorted(match)))

by_id = {}
for k in kexts:
    if k["id"] != "?" and (k["id"] not in by_id or k["on"]):
        by_id[k["id"]] = k

def name(k):
    return k["path"].split("/")[-1]

say("\nKEXTS IN LOAD ORDER")
problems = []
for k in kexts:
    say("%3d %s %s %s" % (k["n"], "on " if k["on"] else "off", k["path"], k["ver"]))
    if not k["found"]:
        say("        Info.plist missing")
        if k["on"]:
            problems.append("%s is on but its files are missing" % k["path"])
    needs = [by_id[x] for x in k["libs"] if x in by_id]
    if needs:
        say("        needs: " + ", ".join(name(d) for d in needs))
    if k["match"]:
        text = "; ".join(k["match"])
        say("        claims: " + (text[:160] + " ..." if len(text) > 160 else text))
    if k["on"]:
        for d in needs:
            if not d["on"]:
                problems.append("%s needs %s, which is off" % (name(k), name(d)))
            elif d["n"] > k["n"]:
                problems.append("%s loads before %s, which it needs" % (name(k), name(d)))

say("\nWHAT STOPS IF YOU SWITCH ONE OFF (declared links only)")
for k in kexts:
    if not k["on"]:
        continue
    users, todo = [], [k["id"]]
    while todo:
        t = todo.pop()
        for u in kexts:
            if u["on"] and t in u["libs"] and name(u) not in users:
                users.append(name(u))
                todo.append(u["id"])
    if users:
        say("  %s -> %s" % (name(k), ", ".join(users)))

say("\nPROBLEMS FOUND")
for p in problems or ["none in declared dependencies"]:
    say("  " + p)

dest = os.path.expanduser("~/Desktop/efi-map.txt")
if not os.path.isdir(os.path.dirname(dest)):
    dest = "efi-map.txt"
with open(dest, "w") as f:
    f.write("\n".join(out) + "\n")
print("\n".join(out))
print("\nSaved to", dest)
