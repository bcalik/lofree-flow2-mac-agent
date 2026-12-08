// Read-only key capture: listens (does not modify or block) to
//  1) raw HID reports from the Lofree Flow 2 (VendorID 14477, ProductID 40)
//  2) the events macOS produces from them (keyDown / media keys)
// Letters, digits and other typing keys are NOT printed. Exits on Esc or after 180 s.
import Cocoa
import IOKit.hid
import CoreGraphics

setvbuf(stdout, nil, _IOLBF, 0)
let start = Date()
func ts() -> String { String(format: "%6.2f", Date().timeIntervalSince(start)) }
func hex(_ v: UInt32) -> String { "0x" + String(v, radix: 16) }

// ---------- names ----------
let vkNames: [Int64: String] = [
    122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
    101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
    106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    160: "MissionControl key", 131: "Launchpad key", 177: "Spotlight key", 176: "Dictation key",
    178: "DoNotDisturb key", 179: "Globe/fn key",
    126: "Up", 125: "Down", 123: "Left", 124: "Right", 53: "Esc",
]
let nxNames: [Int: String] = [
    0: "SOUND_UP", 1: "SOUND_DOWN", 2: "BRIGHTNESS_UP", 3: "BRIGHTNESS_DOWN", 7: "MUTE",
    16: "PLAY", 17: "NEXT", 18: "PREVIOUS", 19: "FAST", 20: "REWIND",
    21: "ILLUMINATION_UP", 22: "ILLUMINATION_DOWN", 23: "ILLUMINATION_TOGGLE",
]
func hidName(_ page: UInt32, _ usage: UInt32) -> String? {
    switch (page, usage) {
    case (0x07, 0x3A...0x45): return "F\(usage - 0x39)"
    case (0x07, 0x68...0x73): return "F\(usage - 0x68 + 13)"
    case (0x07, 0x29): return "Esc"
    case (0x07, 0x4F): return "Right"
    case (0x07, 0x50): return "Left"
    case (0x07, 0x51): return "Down"
    case (0x07, 0x52): return "Up"
    case (0x07, 0xE0): return "L-Ctrl"
    case (0x07, 0xE1): return "L-Shift"
    case (0x07, 0xE2): return "L-Opt"
    case (0x07, 0xE3): return "L-Cmd"
    case (0x07, 0xE4): return "R-Ctrl"
    case (0x07, 0xE5): return "R-Shift"
    case (0x07, 0xE6): return "R-Opt"
    case (0x07, 0xE7): return "R-Cmd"
    case (0x0C, 0x6F): return "Consumer: Brightness Up"
    case (0x0C, 0x70): return "Consumer: Brightness Down"
    case (0x0C, 0x29F): return "Consumer: Desktop Show All Windows (Mission Control)"
    case (0x0C, 0x2A2): return "Consumer: Desktop Show All Applications (Launchpad)"
    case (0x0C, 0x221): return "Consumer: AC Search (Spotlight)"
    case (0x0C, 0x223): return "Consumer: AC Home"
    case (0x0C, 0xCF): return "Consumer: Voice Command (Dictation)"
    case (0x0C, 0xB3): return "Consumer: Fast Forward"
    case (0x0C, 0xB4): return "Consumer: Rewind"
    case (0x0C, 0xB5): return "Consumer: Next Track"
    case (0x0C, 0xB6): return "Consumer: Previous Track"
    case (0x0C, 0xCD): return "Consumer: Play/Pause"
    case (0x0C, 0xE2): return "Consumer: Mute"
    case (0x0C, 0xE9): return "Consumer: Volume Up"
    case (0x0C, 0xEA): return "Consumer: Volume Down"
    case (0x01, 0x9B): return "GenericDesktop: Do Not Disturb"
    case (0xFF, 0x03): return "Apple TopCase: fn"
    case (0xFF, 0x04): return "Apple TopCase: Brightness Up"
    case (0xFF, 0x05): return "Apple TopCase: Brightness Down"
    case (0xFF01, 0x10): return "Apple Vendor: Mission Control"
    case (0xFF01, 0x04): return "Apple Vendor: Launchpad"
    case (0xFF01, 0x20): return "Apple Vendor: Brightness Up"
    case (0xFF01, 0x21): return "Apple Vendor: Brightness Down"
    default: return nil
    }
}

// ---------- 1) raw HID from the Lofree ----------
let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(mgr, [kIOHIDVendorIDKey: 14477, kIOHIDProductIDKey: 40] as CFDictionary)
let valueCB: IOHIDValueCallback = { _, _, _, value in
    let el = IOHIDValueGetElement(value)
    let page = IOHIDElementGetUsagePage(el)
    let usage = IOHIDElementGetUsage(el)
    if usage == 0 || usage == 0xFFFFFFFF { return }
    if page == 0x07 && usage <= 3 { return }                 // keyboard error/rollover codes
    if page == 0x01 && (0x30...0x38).contains(usage) { return } // pointer axes, if any
    if IOHIDValueGetLength(value) > 4 {
        print("\(ts())  [Lofree HID] page \(hex(page)) usage \(hex(usage))  (\(IOHIDValueGetLength(value))-byte vendor report)")
        return
    }
    let v = IOHIDValueGetIntegerValue(value)
    if v == 0 { return } // only presses
    if let n = hidName(page, usage) {
        print("\(ts())  [Lofree HID] page \(hex(page)) usage \(hex(usage))  = \(n)")
    } else if page == 0x07 {
        return // ordinary typing key: not recorded
    } else {
        print("\(ts())  [Lofree HID] page \(hex(page)) usage \(hex(usage)) value \(v)  (unrecognized)")
    }
}
IOHIDManagerRegisterInputValueCallback(mgr, valueCB, nil)
IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
let openResult = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
let devCount = (IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice>)?.count ?? 0
print("Lofree HID open: \(openResult == kIOReturnSuccess ? "ok" : "error \(openResult)"), interfaces: \(devCount)")

// ---------- 2) what macOS makes of it ----------
let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.flagsChanged.rawValue) | (1 << 14)
let tapCB: CGEventTapCallBack = { _, type, event, _ in
    let kbType = event.getIntegerValueField(.keyboardEventKeyboardType)
    if type == .keyDown {
        let kc = event.getIntegerValueField(.keyboardEventKeycode)
        guard let name = vkNames[kc] else { return Unmanaged.passUnretained(event) } // skip typing keys
        let f = event.flags
        var mods: [String] = []
        if f.contains(.maskSecondaryFn) { mods.append("fn") }
        if f.contains(.maskControl) { mods.append("ctrl") }
        if f.contains(.maskAlternate) { mods.append("opt") }
        if f.contains(.maskShift) { mods.append("shift") }
        if f.contains(.maskCommand) { mods.append("cmd") }
        print("\(ts())  [macOS] keyDown keycode \(kc) = \(name)  flags=\(mods.joined(separator: "+"))  kbdType=\(kbType)")
        if kc == 53 { print("Esc pressed -> done"); exit(0) }
    } else if type.rawValue == 14 {
        if let ns = NSEvent(cgEvent: event) {
            if ns.subtype.rawValue == 8 {
                let d1 = ns.data1
                let code = (d1 & 0xFFFF0000) >> 16
                if (d1 & 0xFF00) >> 8 == 0x0A {
                    print("\(ts())  [macOS] media key NX_KEYTYPE \(code) = \(nxNames[code] ?? "?")")
                }
            } else {
                print("\(ts())  [macOS] systemDefined subtype \(ns.subtype.rawValue) data1=\(ns.data1)")
            }
        }
    } else if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        print("\(ts())  (event tap disabled by system)")
    }
    return Unmanaged.passUnretained(event)
}
var tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .listenOnly,
                            eventsOfInterest: mask, callback: tapCB, userInfo: nil)
var where_ = "HID level"
if tap == nil {
    tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
                            eventsOfInterest: mask, callback: tapCB, userInfo: nil)
    where_ = "session level"
}
if let tap = tap {
    CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
    print("macOS event tap: ok (\(where_), listen-only)")
} else {
    print("macOS event tap: could not be created")
}

DispatchQueue.main.asyncAfter(deadline: .now() + 180) { print("180 s passed -> done"); exit(0) }
print("READY - press F1, F2, F3 (without fn), then fn+F1, fn+F2, fn+F3, then Esc")
CFRunLoopRun()
