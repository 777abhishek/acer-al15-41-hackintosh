#!/bin/bash
# Installs the "Keyboard Light" menu bar app for ClevoCtl.
set -e
[ "$(id -u)" != 0 ] || { echo "Run without sudo"; exit 1; }
W=$(mktemp -d)
cd "$W"

cat > main.swift <<'SWIFT'
import AppKit
import IOKit

func lidClosed() -> Bool {
    let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
    defer { IOObjectRelease(root) }
    let value = IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString,
                                                kCFAllocatorDefault, 0)?.takeRetainedValue()
    return (value as? Bool) ?? false
}

func color(_ hex: String) -> NSColor {
    let v = UInt32(hex, radix: 16) ?? 0xffffff
    return NSColor(srgbRed: CGFloat((v >> 16) & 255) / 255,
                   green: CGFloat((v >> 8) & 255) / 255,
                   blue: CGFloat(v & 255) / 255, alpha: 1)
}

final class PanelView: NSView {
    static let size = NSSize(width: 260, height: 236)

    let store = UserDefaults.standard
    let queue = DispatchQueue(label: "keyboardlight")
    let swatches: [(hex: String, name: String)] = [
        ("ffffff", "White"), ("ffb46b", "Warm"), ("ff0000", "Red"), ("ff7a00", "Orange"),
        ("00ff00", "Green"), ("00e5ff", "Cyan"), ("0000ff", "Blue"), ("b000ff", "Purple")
    ]
    // Key widths for each row of the preview; every row adds up to 13.
    let rows: [[CGFloat]] = [
        [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
        [1.5, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1.5],
        [2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2],
        [1, 1, 1, 5, 1, 1, 1, 1, 1]
    ]

    let powerRect = NSRect(x: 216, y: 14, width: 28, height: 28)
    let plateRect = NSRect(x: 16, y: 54, width: 228, height: 90)
    let trackRect = NSRect(x: 16, y: 158, width: 228, height: 28)

    var isOn = true
    var level = 255
    var hex = "ffffff"
    var dragging = false
    var lastSend = Date.distantPast
    var stateChanged: (() -> Void)?

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        store.register(defaults: ["on": true, "level": 255, "color": "ffffff"])
        isOn = store.bool(forKey: "on")
        level = store.integer(forKey: "level")
        hex = store.string(forKey: "color") ?? "ffffff"
    }

    required init?(coder: NSCoder) { fatalError() }

    func swatchRect(_ i: Int) -> NSRect {
        NSRect(x: 16 + CGFloat(i) * (208.0 / 7.0), y: 200, width: 20, height: 20)
    }

    var fraction: CGFloat { CGFloat(level - 5) / 250 }

    func text(_ s: String, at p: NSPoint, size: CGFloat, weight: NSFont.Weight, color: NSColor) {
        (s as NSString).draw(at: p, withAttributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: color
        ])
    }

    func symbol(_ name: String, in rect: NSRect, color: NSColor) {
        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return }
        let s = image.size
        image.draw(in: NSRect(x: rect.midX - s.width / 2, y: rect.midY - s.height / 2,
                              width: s.width, height: s.height),
                   from: .zero, operation: .sourceOver, fraction: 1,
                   respectFlipped: true, hints: nil)
    }

    func pill(_ rect: NSRect, _ radius: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    }

    override func draw(_ dirtyRect: NSRect) {
        let light = color(hex)
        let name = swatches.first { $0.hex == hex }?.name ?? "Custom"
        let percent = max(1, level * 100 / 255)

        text("Keyboard", at: NSPoint(x: 16, y: 10), size: 15, weight: .semibold, color: .white)
        text(isOn ? "\(name)  ·  \(percent)%" : "Off", at: NSPoint(x: 16, y: 30),
             size: 11, weight: .regular, color: NSColor(white: 1, alpha: 0.5))

        (isOn ? NSColor.white : NSColor(white: 1, alpha: 0.1)).setFill()
        NSBezierPath(ovalIn: powerRect).fill()
        symbol("power", in: powerRect, color: isOn ? .black : .white)

        NSColor(white: 0, alpha: 0.45).setFill()
        pill(plateRect, 12).fill()

        let glow: CGFloat = isOn ? 0.25 + 0.75 * fraction : 0
        let inner = plateRect.insetBy(dx: 10, dy: 9)
        let unit = inner.width / 13
        let rowHeight = inner.height / CGFloat(rows.count)
        for (r, row) in rows.enumerated() {
            var x = inner.minX
            for w in row {
                let key = pill(NSRect(x: x + 1.25, y: inner.minY + CGFloat(r) * rowHeight + 1.25,
                                      width: w * unit - 2.5, height: rowHeight - 2.5), 3)
                NSGraphicsContext.saveGraphicsState()
                if isOn {
                    let shadow = NSShadow()
                    shadow.shadowColor = light.withAlphaComponent(glow)
                    shadow.shadowBlurRadius = 7
                    shadow.shadowOffset = .zero
                    shadow.set()
                }
                NSColor(white: 0.12, alpha: 1).setFill()
                key.fill()
                NSGraphicsContext.restoreGraphicsState()
                (isOn ? light.withAlphaComponent(glow) : NSColor(white: 1, alpha: 0.08)).setStroke()
                key.lineWidth = 0.8
                key.stroke()
                x += w * unit
            }
        }

        NSColor(white: 1, alpha: 0.1).setFill()
        pill(trackRect, 14).fill()
        var fill = trackRect
        fill.size.width = trackRect.height + (trackRect.width - trackRect.height) * fraction
        (isOn ? light : NSColor(white: 1, alpha: 0.25)).setFill()
        pill(fill, 14).fill()
        let dark = isOn && (hex == "0000ff" || hex == "b000ff" || hex == "ff0000")
        symbol("sun.max.fill", in: NSRect(x: trackRect.minX, y: trackRect.minY, width: 28, height: 28),
               color: dark ? .white : .black)

        for (i, s) in swatches.enumerated() {
            let rect = swatchRect(i)
            let selected = s.hex == hex
            color(s.hex).setFill()
            NSBezierPath(ovalIn: selected ? rect.insetBy(dx: 3, dy: 3) : rect).fill()
            if selected {
                NSColor.white.setStroke()
                let ring = NSBezierPath(ovalIn: rect.insetBy(dx: -0.5, dy: -0.5))
                ring.lineWidth = 1.5
                ring.stroke()
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if powerRect.insetBy(dx: -6, dy: -6).contains(p) || plateRect.contains(p) {
            setPower(!isOn)
        } else if trackRect.insetBy(dx: 0, dy: -6).contains(p) {
            dragging = true
            turnOn()
            slide(to: p.x, final: false)
        } else if let i = swatches.indices.first(where: { swatchRect($0).insetBy(dx: -4, dy: -6).contains(p) }) {
            turnOn()
            hex = swatches[i].hex
            store.set(hex, forKey: "color")
            send(["color", hex])
            needsDisplay = true
        }
    }

    override func mouseDragged(with event: NSEvent) {
        if dragging { slide(to: convert(event.locationInWindow, from: nil).x, final: false) }
    }

    override func mouseUp(with event: NSEvent) {
        if dragging { slide(to: convert(event.locationInWindow, from: nil).x, final: true) }
        dragging = false
    }

    func setPower(_ on: Bool) {
        isOn = on
        store.set(on, forKey: "on")
        send([on ? "on" : "off"])
        needsDisplay = true
        stateChanged?()
    }

    func turnOn() {
        if !isOn { setPower(true) }
    }

    func slide(to x: CGFloat, final: Bool) {
        let t = (x - trackRect.minX - 14) / (trackRect.width - 28)
        level = 5 + Int((min(max(t, 0), 1) * 250).rounded())
        needsDisplay = true
        // While dragging, send at most about seven updates a second.
        if final || Date().timeIntervalSince(lastSend) > 0.15 {
            lastSend = Date()
            store.set(level, forKey: "level")
            send(["level", String(level)])
        }
    }

    func send(_ args: [String]) {
        queue.async {
            let task = Process()
            let pipe = Pipe()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
            task.arguments = ["-n", "/Library/PrivilegedHelperTools/kblight"] + args
            task.standardOutput = pipe
            do { try task.run() } catch { return }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            if task.terminationStatus != 0 || !String(decoding: data, as: UTF8.self).contains("-> ok") {
                DispatchQueue.main.async { NSSound.beep() }
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let popover = NSPopover()
    let panel = PanelView(frame: NSRect(origin: .zero, size: PanelView.size))
    var item: NSStatusItem!
    var lidWasClosed = false

    func applicationDidFinishLaunching(_ note: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])

        let controller = NSViewController()
        controller.view = panel
        popover.contentViewController = controller
        popover.contentSize = PanelView.size
        popover.behavior = .transient
        popover.appearance = NSAppearance(named: .darkAqua)

        panel.stateChanged = { [weak self] in self?.updateIcon() }

        // Light off while the lid is closed, back on when it opens.
        if panel.isOn { panel.send(["on"]) }
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            let closed = lidClosed()
            if closed == self.lidWasClosed { return }
            self.lidWasClosed = closed
            if self.panel.isOn { self.panel.send([closed ? "off" : "on"]) }
        }

        // Close the panel on any click elsewhere, including other menu bar icons.
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self = self, self.popover.isShown else { return }
            // A click on our own icon is left to clicked().
            if let frame = self.item.button?.window?.frame, frame.contains(NSEvent.mouseLocation) { return }
            self.popover.performClose(nil)
        }
        updateIcon()
    }

    func updateIcon() {
        item.button?.image = NSImage(systemSymbolName: panel.isOn ? "keyboard.fill" : "keyboard",
                                     accessibilityDescription: "Keyboard Light")
    }

    @objc func clicked() {
        guard let button = item.button else { return }
        if NSApp.currentEvent?.type == .rightMouseUp {
            popover.performClose(nil)
            let menu = NSMenu()
            menu.addItem(withTitle: "Quit Keyboard Light",
                         action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            item.menu = menu
            button.performClick(nil)
            item.menu = nil
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
SWIFT

echo "Building app..."
A="$W/Keyboard Light.app"
mkdir -p "$A/Contents/MacOS"
swiftc -O main.swift -o "$A/Contents/MacOS/KeyboardLight"
cat > "$A/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>KeyboardLight</string>
<key>CFBundleIdentifier</key><string>local.keyboardlight</string>
<key>CFBundleName</key><string>Keyboard Light</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force -s - "$A"

# Root-owned helper: accepts only on, off, level 0-255 and a 6-digit colour.
cat > kblight <<'HELPER'
#!/bin/sh
case "$1" in
  on|off) c="$1" ;;
  level) case "$2" in
           [0-9]|[0-9][0-9]|1[0-9][0-9]|2[0-4][0-9]|25[0-5]) c="level $2" ;;
           *) exit 1 ;;
         esac ;;
  color) case "$2" in
           [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]) c="color $2" ;;
           *) exit 1 ;;
         esac ;;
  *) exit 1 ;;
esac
exec /usr/sbin/sysctl "debug.clevoctl_cmd=$c"
HELPER
echo "$(id -un) ALL=(root) NOPASSWD: /Library/PrivilegedHelperTools/kblight" > sudoers

echo "Installing (password needed once)..."
sudo visudo -cf sudoers
sudo mkdir -p /Library/PrivilegedHelperTools
sudo install -o root -g wheel -m 755 kblight /Library/PrivilegedHelperTools/kblight
sudo install -o root -g wheel -m 440 sudoers /private/etc/sudoers.d/clevo

pkill -x KeyboardLight 2>/dev/null || true
rm -rf "/Applications/Keyboard Light.app" "$HOME/Desktop/Keyboard Light.app"
cp -R "$A" /Applications/

mkdir -p "$HOME/Library/LaunchAgents"
cat > "$HOME/Library/LaunchAgents/local.keyboardlight.plist" <<'AGENT'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>local.keyboardlight</string>
<key>ProgramArguments</key><array><string>/Applications/Keyboard Light.app/Contents/MacOS/KeyboardLight</string></array>
<key>RunAtLoad</key><true/>
</dict></plist>
AGENT
open "/Applications/Keyboard Light.app"

if ! sysctl -n debug.clevoctl | grep -q "keyboard rgb"; then
  echo "ClevoCtl is not in RGB mode."
  echo "Back up your EFI, identify the correct EFI volume, and update ClevoCtl manually."
fi
echo "APP INSTALLED"
