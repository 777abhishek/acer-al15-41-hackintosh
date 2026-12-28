#!/bin/bash
# Installs "Menu Stats": CPU, temperature, power, RAM and network speed in the menu bar.
set -e
[ "$(id -u)" != 0 ] || { echo "Run without sudo"; exit 1; }
W=$(mktemp -d)
cd "$W"

cat > main.swift <<'SWIFT'
import AppKit
import IOKit
import IOKit.ps
import IOKit.pwr_mgt

// Live values from the AMD power kext (reading needs no special rights).
final class CPU {
    private var connection: io_connect_t = 0

    init() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AMDRyzenCPUPowerManagement"))
        if service != 0 {
            IOServiceOpen(service, mach_task_self_, 0, &connection)
            IOObjectRelease(service)
        }
    }

    // Package power (W), temperature, and the clock of every core in GHz.
    func sample() -> (watts: Double, temp: Double, clocks: [Double]) {
        var values = [Float](repeating: 0, count: 67)
        var size = values.count * MemoryLayout<Float>.stride
        var cores: UInt64 = 0
        var scalarCount: UInt32 = 1
        let result = values.withUnsafeMutableBytes {
            IOConnectCallMethod(connection, 4, nil, 0, nil, 0, &cores, &scalarCount, $0.baseAddress, &size)
        }
        guard result == KERN_SUCCESS else { return (0, 0, []) }
        let count = min(Int(cores), 64)
        let clocks = (0..<count).map { i -> Double in
            let v = Double(values[i + 3])
            return v > 100 ? v / 1000 : v
        }
        return (Double(values[0]), Double(values[1]), clocks)
    }

    private func numbers(_ selector: UInt32, _ count: Int) -> [UInt64] {
        var values = [UInt64](repeating: 0, count: count)
        var size = count * 8
        _ = values.withUnsafeMutableBytes {
            IOConnectCallMethod(connection, selector, nil, 0, nil, 0, nil, nil, $0.baseAddress, &size)
        }
        return values
    }

    func mode() -> Mode {
        if numbers(18, 1)[0] == 1 { return .quiet }
        return numbers(11, 2)[1] == 1 ? .performance : .balanced
    }
}

enum Mode: String, CaseIterable {
    case quiet, balanced, performance
    var title: String { rawValue.capitalized }
    var note: String {
        switch self {
        case .quiet: return "Low power, coolest and quietest"
        case .balanced: return "Automatic speed, turbo off"
        case .performance: return "Turbo on: faster, warmer, more battery"
        }
    }
}

func onBattery() -> Bool {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
    return (type as String) == kIOPSBatteryPowerValue
}

func cpuTicks() -> (busy: Double, total: Double) {
    var info = host_cpu_load_info()
    var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
    _ = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
        }
    }
    let busy = Double(info.cpu_ticks.0) + Double(info.cpu_ticks.1) + Double(info.cpu_ticks.3)
    return (busy, busy + Double(info.cpu_ticks.2))
}

func usedMemory() -> Double {
    var v = vm_statistics64()
    var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
    _ = withUnsafeMutablePointer(to: &v) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
        }
    }
    let pages = Double(v.internal_page_count) - Double(v.purgeable_count)
        + Double(v.wire_count) + Double(v.compressor_page_count)
    return pages * Double(sysconf(_SC_PAGESIZE))
}

// Bytes received and sent so far, per network interface.
func netBytes() -> [String: (UInt32, UInt32)] {
    var result: [String: (UInt32, UInt32)] = [:]
    var list: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&list) == 0 else { return result }
    defer { freeifaddrs(list) }
    var next = list
    while let p = next {
        let entry = p.pointee
        next = entry.ifa_next
        let name = String(cString: entry.ifa_name)
        guard name.hasPrefix("en"), let address = entry.ifa_addr,
              address.pointee.sa_family == UInt8(AF_LINK), let data = entry.ifa_data else { continue }
        let stats = data.assumingMemoryBound(to: if_data.self).pointee
        result[name] = (stats.ifi_ibytes, stats.ifi_obytes)
    }
    return result
}

struct Stats {
    var load = 0.0, temp = 0.0, watts = 0.0, ram = 0.0, ramUsed = 0.0, ramTotal = 16.0
    var clocks: [Double] = []
    var mode = Mode.balanced
}

func heat(_ value: Double, _ warn: Double, _ high: Double) -> NSColor {
    value >= high ? .systemRed : (value >= warn ? .systemOrange : .systemGreen)
}

final class PanelView: NSView {
    static let size = NSSize(width: 300, height: 432)

    var stats = Stats()
    var loadHistory: [Double] = []
    var tempHistory: [Double] = []
    var options = [false, false, false]   // battery saver, cool-down, keep awake
    var message: String?
    var pickMode: ((Mode) -> Void)?
    var flipOption: ((Int) -> Void)?

    let labels = ["Balanced on battery", "Cool down at 90\u{00B0}", "Keep screen awake"]

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func modeRect(_ i: Int) -> NSRect { NSRect(x: 19 + CGFloat(i) * 88, y: 279, width: 86, height: 28) }
    func optionRect(_ i: Int) -> NSRect { NSRect(x: 16, y: 338 + CGFloat(i) * 29, width: 268, height: 28) }

    func gray(_ alpha: CGFloat) -> NSColor { NSColor(white: 1, alpha: alpha) }

    // align: 0 = left edge at x, 0.5 = centred on x, 1 = right edge at x
    func text(_ s: String, _ x: CGFloat, _ y: CGFloat, size: CGFloat = 11,
              weight: NSFont.Weight = .regular, color: NSColor = .white, align: CGFloat = 0) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight),
            .foregroundColor: color
        ]
        let width = (s as NSString).size(withAttributes: attributes).width
        (s as NSString).draw(at: NSPoint(x: x - width * align, y: y), withAttributes: attributes)
    }

    func box(_ rect: NSRect, _ radius: CGFloat, _ color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    }

    func graph(_ values: [Double], in rect: NSRect, color: NSColor) {
        guard values.count > 1 else { return }
        let path = NSBezierPath()
        for (i, v) in values.enumerated() {
            let point = NSPoint(x: rect.minX + rect.width * CGFloat(i) / 59,
                                y: rect.maxY - rect.height * CGFloat(min(max(v, 0), 100) / 100))
            if i == 0 { path.move(to: point) } else { path.line(to: point) }
        }
        color.setStroke()
        path.lineWidth = 1.5
        path.lineJoinStyle = .round
        path.stroke()
    }

    override func draw(_ dirtyRect: NSRect) {
        text("Performance", 16, 12, size: 16, weight: .semibold)
        text("\(stats.mode.title) mode", 16, 33, color: gray(0.5))

        // Temperature ring
        let centre = NSPoint(x: 66, y: 105)
        let ring = NSBezierPath()
        ring.appendArc(withCenter: centre, radius: 44, startAngle: 135, endAngle: 45)
        ring.lineWidth = 7
        ring.lineCapStyle = .round
        gray(0.09).setStroke()
        ring.stroke()
        let share = CGFloat(min(max(stats.temp, 0), 100) / 100)
        if share > 0 {
            let arc = NSBezierPath()
            arc.appendArc(withCenter: centre, radius: 44, startAngle: 135, endAngle: 135 + 270 * share)
            arc.lineWidth = 7
            arc.lineCapStyle = .round
            heat(stats.temp, 65, 80).setStroke()
            arc.stroke()
        }
        text(String(format: "%.0f\u{00B0}", stats.temp), 66, 88, size: 24, weight: .semibold, align: 0.5)
        text("CPU temp", 66, 118, size: 10, color: gray(0.45), align: 0.5)

        let rows = [
            ("Load", String(format: "%.0f%%", stats.load)),
            ("Power", String(format: "%.1f W", stats.watts)),
            ("Top clock", String(format: "%.2f GHz", stats.clocks.max() ?? 0)),
            ("Memory", String(format: "%.1f / %.0f GB", stats.ramUsed, stats.ramTotal))
        ]
        for (i, row) in rows.enumerated() {
            let y = 62 + CGFloat(i) * 22
            text(row.0, 138, y, size: 12, color: gray(0.5))
            text(row.1, 284, y, size: 12, weight: .medium, align: 1)
        }

        // History
        box(NSRect(x: 16, y: 160, width: 268, height: 66), 10, gray(0.05))
        let plot = NSRect(x: 24, y: 180, width: 252, height: 38)
        text("Load", 24, 164, size: 10, weight: .medium, color: .systemTeal)
        text("Temp", 58, 164, size: 10, weight: .medium, color: .systemOrange)
        text("2 min", 276, 164, size: 10, color: gray(0.35), align: 1)
        graph(loadHistory, in: plot, color: .systemTeal)
        graph(tempHistory, in: plot, color: .systemOrange)

        // Core clocks
        text("Core clocks", 16, 232, size: 10, color: gray(0.45))
        if !stats.clocks.isEmpty {
            let width = 268 / CGFloat(stats.clocks.count)
            for (i, clock) in stats.clocks.enumerated() {
                let x = 16 + CGFloat(i) * width
                box(NSRect(x: x + 1.5, y: 248, width: width - 3, height: 22), 3, gray(0.07))
                let h = max(2, 22 * CGFloat(min(clock / 4.3, 1)))
                box(NSRect(x: x + 1.5, y: 270 - h, width: width - 3, height: h), 3, .systemTeal)
            }
        }

        // Mode selector
        box(NSRect(x: 16, y: 276, width: 268, height: 34), 10, gray(0.08))
        for (i, mode) in Mode.allCases.enumerated() {
            let selected = mode == stats.mode
            if selected { box(modeRect(i), 8, .white) }
            text(mode.title, modeRect(i).midX, 285, size: 12, weight: .medium,
                 color: selected ? .black : gray(0.7), align: 0.5)
        }
        text(message ?? stats.mode.note, 150, 316, size: 10,
             color: message == nil ? gray(0.45) : .systemOrange, align: 0.5)

        // Options
        for (i, label) in labels.enumerated() {
            let row = optionRect(i)
            text(label, row.minX, row.minY + 6, size: 12, color: gray(0.85))
            let track = NSRect(x: row.maxX - 34, y: row.minY + 4, width: 34, height: 20)
            box(track, 10, options[i] ? .systemGreen : gray(0.15))
            box(NSRect(x: track.minX + (options[i] ? 16 : 2), y: track.minY + 2, width: 16, height: 16), 8, .white)
        }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        for (i, mode) in Mode.allCases.enumerated() where modeRect(i).contains(p) { pickMode?(mode) }
        for i in 0..<labels.count where optionRect(i).contains(p) { flipOption?(i) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let cpu = CPU()
    let store = UserDefaults.standard
    let popover = NSPopover()
    let panel = PanelView(frame: NSRect(origin: .zero, size: PanelView.size))
    let queue = DispatchQueue(label: "menustats")
    var item: NSStatusItem!
    var lastCPU = cpuTicks()
    var lastNet = netBytes()
    var lastTime = Date()
    var wasOnBattery = false
    var restoreOnPower: Mode?
    var hotTicks = 0
    var awakeAssertion: IOPMAssertionID = 0

    func applicationDidFinishLaunching(_ note: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])

        let controller = NSViewController()
        controller.view = panel
        popover.contentViewController = controller
        popover.contentSize = PanelView.size
        popover.behavior = .transient
        popover.appearance = NSAppearance(named: .darkAqua)
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self = self, self.popover.isShown else { return }
            if let frame = self.item.button?.window?.frame, frame.contains(NSEvent.mouseLocation) { return }
            self.popover.performClose(nil)
        }

        panel.options = [store.bool(forKey: "battery"), store.bool(forKey: "cooldown"), false]
        panel.pickMode = { [weak self] mode in
            self?.restoreOnPower = nil
            self?.panel.message = nil
            self?.apply(mode)
        }
        panel.flipOption = { [weak self] i in self?.flip(i) }

        update()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.update() }
        RunLoop.main.add(timer, forMode: .common)
    }

    func apply(_ mode: Mode) {
        queue.async {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
            task.arguments = ["-n", "/Library/PrivilegedHelperTools/menustats-mode", mode.rawValue]
            var ok = false
            if (try? task.run()) != nil {
                task.waitUntilExit()
                ok = task.terminationStatus == 0
            }
            DispatchQueue.main.async {
                if !ok { self.panel.message = "Couldn't change the mode" }
                self.panel.stats.mode = self.cpu.mode()
                self.panel.needsDisplay = true
            }
        }
    }

    func flip(_ i: Int) {
        panel.options[i].toggle()
        if i == 0 { store.set(panel.options[0], forKey: "battery"); wasOnBattery = false }
        if i == 1 { store.set(panel.options[1], forKey: "cooldown") }
        if i == 2 {
            if panel.options[2] {
                IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                            IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                            "Menu Stats keep awake" as CFString, &awakeAssertion)
            } else {
                IOPMAssertionRelease(awakeAssertion)
            }
        }
        panel.needsDisplay = true
    }

    func speed(_ bytes: Double) -> String {
        if bytes >= 1_048_576 { return String(format: "%.1f MB/s", bytes / 1_048_576) }
        return String(format: "%.0f KB/s", bytes / 1024)
    }

    func update() {
        var s = Stats()
        let ticks = cpuTicks()
        let total = ticks.total - lastCPU.total
        s.load = total > 0 ? (ticks.busy - lastCPU.busy) / total * 100 : 0
        lastCPU = ticks

        let used = usedMemory()
        let installed = Double(ProcessInfo.processInfo.physicalMemory)
        s.ram = used / installed * 100
        s.ramUsed = used / 1_073_741_824
        s.ramTotal = installed / 1_073_741_824

        let net = netBytes()
        let seconds = max(Date().timeIntervalSince(lastTime), 0.5)
        var down = 0.0, up = 0.0
        for (name, now) in net {
            guard let before = lastNet[name] else { continue }
            down += Double(now.0 &- before.0)
            up += Double(now.1 &- before.1)
        }
        lastNet = net
        lastTime = Date()

        let sample = cpu.sample()
        s.temp = sample.temp
        s.watts = sample.watts
        s.clocks = sample.clocks
        s.mode = cpu.mode()

        panel.stats = s
        panel.loadHistory = Array((panel.loadHistory + [s.load]).suffix(60))
        panel.tempHistory = Array((panel.tempHistory + [s.temp]).suffix(60))
        panel.needsDisplay = true

        // Option: leave turbo off while running on battery, restore it on the charger.
        let battery = onBattery()
        if panel.options[0] && battery != wasOnBattery {
            if battery && s.mode == .performance {
                restoreOnPower = .performance
                apply(.balanced)
            } else if !battery, let mode = restoreOnPower {
                restoreOnPower = nil
                apply(mode)
            }
        }
        wasOnBattery = battery

        // Option: drop turbo after about 6 seconds at 90 degrees or more.
        hotTicks = s.temp >= 90 ? hotTicks + 1 : 0
        if panel.options[1] && hotTicks == 3 && s.mode == .performance {
            panel.message = "Turbo turned off to cool down"
            apply(.balanced)
        }

        let line = NSMutableAttributedString()
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        func add(_ text: String, _ color: NSColor) {
            line.append(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color]))
        }
        add("CPU ", .secondaryLabelColor)
        add(String(format: "%.0f%%", s.load), heat(s.load, 50, 80))
        if s.temp > 0 { add(String(format: " %.0f\u{00B0}", s.temp), heat(s.temp, 65, 80)) }
        if s.watts > 0 { add(String(format: " %.0fW", s.watts), .labelColor) }
        add("   RAM ", .secondaryLabelColor)
        add(String(format: "%.0f%%", s.ram), heat(s.ram, 65, 85))
        add("   \u{2193} ", .secondaryLabelColor)
        add(speed(down / seconds), .labelColor)
        add("  \u{2191} ", .secondaryLabelColor)
        add(speed(up / seconds), .labelColor)
        item.button?.attributedTitle = line
    }

    @objc func clicked() {
        guard let button = item.button else { return }
        if NSApp.currentEvent?.type == .rightMouseUp {
            popover.performClose(nil)
            let menu = NSMenu()
            menu.addItem(withTitle: "Quit Menu Stats", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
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

cat > helper.swift <<'HELPER'
import Foundation
import IOKit

// Runs as root. Accepts only three fixed modes for the AMD power kext.
let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AMDRyzenCPUPowerManagement"))
var connection: io_connect_t = 0
guard service != 0, IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { exit(2) }

func set(_ selector: UInt32, _ value: UInt64) -> Bool {
    var input = value
    return IOConnectCallMethod(connection, selector, &input, 1, nil, 0, nil, nil, nil, nil) == KERN_SUCCESS
}

var ok = false
switch CommandLine.arguments.dropFirst().first ?? "" {
case "quiet":       ok = set(12, 0) && set(19, 1)   // turbo off, low power on
case "balanced":    ok = set(19, 0) && set(12, 0)   // automatic speed, turbo off
case "performance": ok = set(19, 0) && set(12, 1)   // automatic speed, turbo on
default: exit(1)
}
exit(ok ? 0 : 3)
HELPER

echo "Building app..."
swiftc -O helper.swift -o menustats-mode
A="$W/Menu Stats.app"
mkdir -p "$A/Contents/MacOS"
swiftc -O main.swift -o "$A/Contents/MacOS/MenuStats"
cat > "$A/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MenuStats</string>
<key>CFBundleIdentifier</key><string>local.menustats</string>
<key>CFBundleName</key><string>Menu Stats</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force -s - "$A"

echo "Installing the mode switcher (password needed once)..."
echo "$(id -un) ALL=(root) NOPASSWD: /Library/PrivilegedHelperTools/menustats-mode" > sudoers
sudo visudo -cf sudoers
sudo mkdir -p /Library/PrivilegedHelperTools
sudo install -o root -g wheel -m 755 menustats-mode /Library/PrivilegedHelperTools/menustats-mode
sudo install -o root -g wheel -m 440 sudoers /private/etc/sudoers.d/menustats

pkill -x MenuStats 2>/dev/null || true
rm -rf "/Applications/Menu Stats.app"
cp -R "$A" /Applications/

mkdir -p "$HOME/Library/LaunchAgents"
cat > "$HOME/Library/LaunchAgents/local.menustats.plist" <<'AGENT'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>local.menustats</string>
<key>ProgramArguments</key><array><string>/Applications/Menu Stats.app/Contents/MacOS/MenuStats</string></array>
<key>RunAtLoad</key><true/>
</dict></plist>
AGENT
open "/Applications/Menu Stats.app"
echo "APP INSTALLED"
