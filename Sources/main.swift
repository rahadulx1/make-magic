// Make Magic — makes any non-Apple keyboard behave like a Mac Magic Keyboard.
//
// Layer 1 (hidutil UserKeyMapping, per non-Apple keyboard only):
//   Win <-> Alt swap (so Win = Option, Alt = Command), F2 -> F12,
//   F7..F12 -> media keys, F1/F3/F4/F5/F6 -> F13..F17 (private trigger keys).
// Layer 2 (CGEvent tap): F13..F17 -> lock / Mission Control / Apps / Cmd+R / area screenshot,
//   plus the Apple keyboard Eject key -> lock.

import Cocoa
import ServiceManagement
import IOKit

// MARK: - Key mapping

private func kb(_ usage: UInt64) -> UInt64 { 0x7_0000_0000 | usage }       // Keyboard usage page
private func consumer(_ usage: UInt64) -> UInt64 { 0xC_0000_0000 | usage } // Consumer usage page

private let userKeyMapping: [(UInt64, UInt64)] = [
    (kb(0xE3), kb(0xE2)), // Left Win  -> Left Option
    (kb(0xE2), kb(0xE3)), // Left Alt  -> Left Command
    (kb(0xE7), kb(0xE6)), // Right Win -> Right Option
    (kb(0xE6), kb(0xE7)), // Right Alt -> Right Command
    (kb(0x3A), kb(0x68)), // F1  -> F13 (lock)
    (kb(0x3B), kb(0x45)), // F2  -> F12
    (kb(0x3C), kb(0x69)), // F3  -> F14 (Mission Control)
    (kb(0x3D), kb(0x6A)), // F4  -> F15 (Apps)
    (kb(0x3E), kb(0x6B)), // F5  -> F16 (Cmd+R)
    (kb(0x3F), kb(0x6C)), // F6  -> F17 (area screenshot)
    (kb(0x40), consumer(0xB6)), // F7  -> previous track
    (kb(0x41), consumer(0xCD)), // F8  -> play/pause
    (kb(0x42), consumer(0xB5)), // F9  -> next track
    (kb(0x43), consumer(0xE2)), // F10 -> mute
    (kb(0x44), consumer(0xEA)), // F11 -> volume down
    (kb(0x45), consumer(0xE9)), // F12 -> volume up
]

private let mappingJSON: String = {
    let items = userKeyMapping.map {
        "{\"HIDKeyboardModifierMappingSrc\":\($0.0),\"HIDKeyboardModifierMappingDst\":\($0.1)}"
    }
    return "{\"UserKeyMapping\":[\(items.joined(separator: ","))]}"
}()
// Apple (Magic) keyboards: only F5 / F6 are changed, to match the PC keyboard.
private let appleMappingJSON: String = {
    let items = [(kb(0x3E), kb(0x6B)), (kb(0x3F), kb(0x6C))].map {
        "{\"HIDKeyboardModifierMappingSrc\":\($0.0),\"HIDKeyboardModifierMappingDst\":\($0.1)}"
    }
    return "{\"UserKeyMapping\":[\(items.joined(separator: ","))]}"
}()
private let clearJSON = "{\"UserKeyMapping\":[]}"

enum Action { case lock, missionControl, apps, reload, screenshot }

// macOS virtual key codes for F13..F17
private let actionForKeyCode: [Int64: Action] = [
    105: .lock,           // F13
    107: .missionControl, // F14
    113: .apps,           // F15
    106: .reload,         // F16
    64:  .screenshot,     // F17
]

// MARK: - Keyboard discovery (hidutil)

struct Keyboard: Hashable {
    let vendor: Int
    let product: Int
    let name: String
    let isApple: Bool
    var matching: String { "{\"VendorID\":\(vendor),\"ProductID\":\(product)}" }
}

private let appleVendors: Set<Int> = [0x05AC, 0x004C]

@discardableResult
private func hidutil(_ args: [String]) -> String {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/hidutil")
    p.arguments = args
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return "" }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return String(decoding: data, as: UTF8.self)
}

/// External (non-built-in) keyboards currently connected, Apple and non-Apple.
private func externalKeyboards() -> [Keyboard] {
    let out = hidutil(["list", "--matching", "keyboard"])
    var result: [Keyboard] = []
    var seen = Set<String>()
    var inServices = false
    for line in out.split(separator: "\n", omittingEmptySubsequences: false) {
        if line.hasPrefix("Services:") { inServices = true; continue }
        if line.hasPrefix("Devices:") { break }
        guard inServices, !line.hasPrefix("VendorID") else { continue }
        let cols = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        guard cols.count >= 9,
              let vendor = Int(cols[0].replacingOccurrences(of: "0x", with: ""), radix: 16),
              let product = Int(cols[1].replacingOccurrences(of: "0x", with: ""), radix: 16)
        else { continue }
        let builtIn = cols.last == "1"
        if builtIn || vendor == 0 { continue }
        let isApple = appleVendors.contains(vendor)
        let key = "\(vendor):\(product)"
        if seen.contains(key) { continue }
        seen.insert(key)
        var name = cols.count > 10 ? cols[8..<(cols.count - 2)].joined(separator: " ") : "Keyboard"
        if isApple && name == "Keyboard" { name = "Apple Keyboard" }
        result.append(Keyboard(vendor: vendor, product: product, name: name, isApple: isApple))
    }
    return result
}

// MARK: - Actions

private func postCombo(_ key: CGKeyCode, _ flags: CGEventFlags) {
    let src = CGEventSource(stateID: .hidSystemState)
    for down in [true, false] {
        guard let e = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: down) else { continue }
        e.flags = flags
        e.post(tap: .cghidEventTap)
    }
}

private func openApp(_ paths: [String]) {
    for path in paths where FileManager.default.fileExists(atPath: path) {
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path),
                                           configuration: NSWorkspace.OpenConfiguration())
        return
    }
}

private func lockScreen() {
    typealias LockFn = @convention(c) () -> Void
    if let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
       let sym = dlsym(handle, "SACLockScreenImmediate") {
        unsafeBitCast(sym, to: LockFn.self)()
        return
    }
    postCombo(0x0C, [.maskCommand, .maskControl]) // Ctrl+Cmd+Q
}

private func perform(_ action: Action) {
    switch action {
    case .lock:           lockScreen()
    case .missionControl: openApp(["/System/Applications/Mission Control.app"])
    case .apps:           openApp(["/System/Applications/Apps.app", "/System/Applications/Launchpad.app"])
    case .reload:         postCombo(0x0F, .maskCommand)                 // Cmd+R
    case .screenshot:     postCombo(0x15, [.maskCommand, .maskShift])   // Cmd+Shift+4
    }
}

// MARK: - Event tap

private var eventTap: CFMachPort?
private let nxSysDefined: UInt32 = 14   // NSEvent.EventType.systemDefined
private let nxKeyTypeEject = 14        // NX_KEYTYPE_EJECT

private func tapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                         refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let t = eventTap { CGEvent.tapEnable(tap: t, enable: true) }
        return Unmanaged.passUnretained(event)
    }
    // Eject key (Apple keyboards) -> lock. Arrives as an NX_SYSDEFINED event (subtype 8, key 14).
    if type.rawValue == nxSysDefined {
        guard let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == 8 else {
            return Unmanaged.passUnretained(event)
        }
        let keyCode = (ns.data1 & 0xFFFF0000) >> 16
        let keyDown = ((ns.data1 & 0xFF00) >> 8) == 0xA
        let isRepeat = (ns.data1 & 0x1) == 1
        guard keyCode == nxKeyTypeEject else { return Unmanaged.passUnretained(event) }
        if keyDown && !isRepeat { DispatchQueue.main.async { perform(.lock) } }
        return nil
    }
    let code = event.getIntegerValueField(.keyboardEventKeycode)
    guard let action = actionForKeyCode[code] else { return Unmanaged.passUnretained(event) }
    if type == .keyDown && event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
        DispatchQueue.main.async { perform(action) }
    }
    return nil // swallow the trigger key
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let hidQueue = DispatchQueue(label: "makemagic.hid")
    private var mapped: [Keyboard] = []
    private var trustTimer: Timer?
    private var notifyPort: IONotificationPortRef?
    private var addedIter: io_iterator_t = 0
    private var reapplyWork: DispatchWorkItem?

    private var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "enabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "enabled") }
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        watchDevices()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(scheduleReapply),
            name: NSWorkspace.didWakeNotification, object: nil)
        applyState()
    }

    func applicationWillTerminate(_ note: Notification) {
        hidQueue.sync { self.clearMappings() }
    }

    // MARK: State

    private func applyState() {
        if enabled {
            startTap()
            hidQueue.async { self.applyMappings() }
        } else {
            if let t = eventTap { CGEvent.tapEnable(tap: t, enable: false) }
            hidQueue.async { self.clearMappings() }
        }
        rebuildMenu()
    }

    private func applyMappings() {
        let kbs = externalKeyboards()
        for k in kbs {
            hidutil(["property", "--matching", k.matching, "--set", k.isApple ? appleMappingJSON : mappingJSON])
        }
        mapped = kbs
        DispatchQueue.main.async { self.rebuildMenu() }
    }

    private func clearMappings() {
        for k in mapped {
            hidutil(["property", "--matching", k.matching, "--set", clearJSON])
        }
        mapped = []
        DispatchQueue.main.async { self.rebuildMenu() }
    }

    @objc private func scheduleReapply() {
        reapplyWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.enabled else { return }
            self.hidQueue.async { self.applyMappings() }
        }
        reapplyWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
    }

    /// Re-apply mappings whenever a HID device appears (keyboard plugged in / reconnected).
    private func watchDevices() {
        notifyPort = IONotificationPortCreate(kIOMainPortDefault)
        guard let port = notifyPort else { return }
        IONotificationPortSetDispatchQueue(port, DispatchQueue.main)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        let cb: IOServiceMatchingCallback = { refcon, iter in
            while case let s = IOIteratorNext(iter), s != 0 { IOObjectRelease(s) }
            guard let refcon else { return }
            Unmanaged<AppDelegate>.fromOpaque(refcon).takeUnretainedValue().scheduleReapply()
        }
        IOServiceAddMatchingNotification(port, kIOFirstMatchNotification,
                                         IOServiceMatching("IOHIDEventService"), cb, ctx, &addedIter)
        while case let s = IOIteratorNext(addedIter), s != 0 { IOObjectRelease(s) } // arm
    }

    // MARK: Event tap

    private func startTap() {
        if let t = eventTap { CGEvent.tapEnable(tap: t, enable: true); return }
        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue) | (1 << nxSysDefined)
        guard let tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap,
                                          options: .defaultTap, eventsOfInterest: CGEventMask(mask),
                                          callback: tapCallback, userInfo: nil) else {
            // No Accessibility permission yet — retry until granted.
            if trustTimer == nil {
                trustTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                    guard let self, AXIsProcessTrusted() else { return }
                    self.trustTimer?.invalidate(); self.trustTimer = nil
                    if self.enabled { self.startTap() }
                    self.rebuildMenu()
                }
            }
            return
        }
        eventTap = tap
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    // MARK: Menu

    private func rebuildMenu() {
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: enabled ? "keyboard.fill" : "keyboard",
                                   accessibilityDescription: "Make Magic")
            button.appearsDisabled = !enabled
        }
        let menu = NSMenu()

        let toggle = NSMenuItem(title: enabled ? "Turn Off" : "Turn On",
                                action: #selector(toggleEnabled), keyEquivalent: "")
        toggle.target = self
        menu.addItem(withTitle: enabled ? "Make Magic: On" : "Make Magic: Off", action: nil, keyEquivalent: "")
        menu.addItem(toggle)
        menu.addItem(.separator())

        let header = NSMenuItem(title: "Remapped keyboards", action: nil, keyEquivalent: "")
        menu.addItem(header)
        if !enabled {
            menu.addItem(withTitle: "  —", action: nil, keyEquivalent: "")
        } else if mapped.isEmpty {
            menu.addItem(withTitle: "  None detected", action: nil, keyEquivalent: "")
        } else {
            for k in mapped {
                menu.addItem(withTitle: "  " + k.name + (k.isApple ? " (F5, F6, Eject)" : ""), action: nil, keyEquivalent: "")
            }
        }

        if !AXIsProcessTrusted() {
            menu.addItem(.separator())
            let ax = NSMenuItem(title: "Grant Accessibility Access…", action: #selector(openAccessibility),
                                keyEquivalent: "")
            ax.target = self
            menu.addItem(ax)
        }

        menu.addItem(.separator())
        let login = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Make Magic", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        statusItem.menu = menu
    }

    @objc private func toggleEnabled() { enabled.toggle(); applyState() }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Launch at Login"
            alert.informativeText = error.localizedDescription + "\n\nTip: move Make Magic to /Applications first."
            alert.runModal()
        }
        rebuildMenu()
    }

    @objc private func openAccessibility() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
