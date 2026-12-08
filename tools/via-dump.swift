// via-dump: reads the Lofree Flow2's keymap (every layer) over the VIA raw HID interface.
//
// READ-ONLY. It only sends these VIA queries and refuses anything else:
//   0x01 get protocol version, 0x11 get layer count, 0x12 get keymap buffer.
// Nothing is written to the keyboard. Works only over the USB cable (VIA is wired-only).
//
// Usage: swift tools/via-dump.swift
import Foundation
import IOKit.hid

setvbuf(stdout, nil, _IOLBF, 0)

let vendorID = 0x388D, productID = 0x0028
let rows = 6, cols = 15
let readOnlyCommands: Set<UInt8> = [0x01, 0x11, 0x12]

// ---------- device ----------
let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(manager, [
    kIOHIDVendorIDKey: vendorID, kIOHIDProductIDKey: productID,
    kIOHIDPrimaryUsagePageKey: 0xFF60, kIOHIDPrimaryUsageKey: 0x61,
] as CFDictionary)
IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
guard IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess,
      let device = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>)?.first else {
    print("VIA interface of the Lofree not found (is it connected by cable?)"); exit(1)
}

var response = [UInt8](repeating: 0, count: 32)
var gotResponse = false
let inputBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
IOHIDDeviceRegisterInputReportCallback(device, inputBuffer, 64, { _, _, _, _, _, report, length in
    response = Array(UnsafeBufferPointer(start: report, count: min(length, 32)))
    gotResponse = true
}, nil)

func query(_ bytes: [UInt8]) -> [UInt8] {
    precondition(readOnlyCommands.contains(bytes[0]), "refusing non-read VIA command")
    var packet = bytes + [UInt8](repeating: 0, count: 32 - bytes.count)
    gotResponse = false
    let r = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, &packet, packet.count)
    guard r == kIOReturnSuccess else { print("send failed: \(r)"); exit(1) }
    let deadline = Date().addingTimeInterval(1)
    while !gotResponse && Date() < deadline { CFRunLoopRunInMode(.defaultMode, 0.02, true) }
    guard gotResponse, response.first == bytes[0] else { print("no answer for command \(bytes[0])"); exit(1) }
    return response
}

// ---------- read ----------
let v = query([0x01])
let protocolVersion = Int(v[1]) << 8 | Int(v[2])
let layerCount = Int(query([0x11])[1])
print("VIA protocol \(protocolVersion), layers: \(layerCount)")

let total = layerCount * rows * cols * 2
var buffer: [UInt8] = []
var offset = 0
while offset < total {
    let size = min(28, total - offset)
    let r = query([0x12, UInt8(offset >> 8), UInt8(offset & 0xFF), UInt8(size)])
    buffer += r[4..<(4 + size)]
    offset += size
}
func keycode(_ layer: Int, _ row: Int, _ col: Int) -> Int {
    let i = ((layer * rows + row) * cols + col) * 2
    return Int(buffer[i]) << 8 | Int(buffer[i + 1])
}

// ---------- names (QMK keycodes as used by VIA protocol 12) ----------
func basic(_ k: Int) -> String {
    switch k {
    case 0x00: return "·"
    case 0x01: return "▽"
    case 0x04...0x1D: return String(UnicodeScalar(UInt8(0x61 + k - 0x04)))
    case 0x1E...0x26: return String(k - 0x1D)
    case 0x27: return "0"
    case 0x3A...0x45: return "F\(k - 0x39)"
    case 0x68...0x73: return "F\(k - 0x68 + 13)"
    default: break
    }
    let names: [Int: String] = [
        0x28: "Enter", 0x29: "Esc", 0x2A: "Bspc", 0x2B: "Tab", 0x2C: "Space", 0x2D: "-", 0x2E: "=",
        0x2F: "[", 0x30: "]", 0x31: "\\", 0x32: "NUHS", 0x33: ";", 0x34: "'", 0x35: "`", 0x36: ",",
        0x37: ".", 0x38: "/", 0x39: "Caps", 0x46: "PrtSc", 0x47: "ScrLk", 0x48: "Pause", 0x49: "Ins",
        0x4A: "Home", 0x4B: "PgUp", 0x4C: "Del", 0x4D: "End", 0x4E: "PgDn", 0x4F: "→", 0x50: "←",
        0x51: "↓", 0x52: "↑", 0x64: "NUBS", 0x65: "App",
        0xA5: "Power", 0xA6: "Sleep", 0xA7: "Wake", 0xA8: "Mute", 0xA9: "Vol+", 0xAA: "Vol-",
        0xAB: "Next", 0xAC: "Prev", 0xAD: "Stop", 0xAE: "Play", 0xAF: "MSel", 0xB0: "Eject",
        0xB1: "Mail", 0xB2: "Calc", 0xB3: "MyComp", 0xB4: "Search", 0xB5: "WHome", 0xB6: "WBack",
        0xB7: "WFwd", 0xB8: "WStop", 0xB9: "WRefr", 0xBA: "WFav", 0xBB: "FFwd", 0xBC: "Rew",
        0xBD: "Bri+", 0xBE: "Bri-", 0xBF: "CtlPnl", 0xC0: "Assist", 0xC1: "MissionCtl", 0xC2: "Launchpad",
        0xE0: "LCtl", 0xE1: "LSft", 0xE2: "LAlt", 0xE3: "LGui", 0xE4: "RCtl", 0xE5: "RSft", 0xE6: "RAlt", 0xE7: "RGui",
    ]
    return names[k] ?? String(format: "0x%02X", k)
}
func mods(_ m: Int) -> String {
    var s = (m & 0x10) != 0 ? "R" : ""
    if m & 0x1 != 0 { s += "C" }
    if m & 0x2 != 0 { s += "S" }
    if m & 0x4 != 0 { s += "A" }
    if m & 0x8 != 0 { s += "G" }
    return s
}
func name(_ k: Int) -> String {
    switch k {
    case 0x0000...0x00FF: return basic(k)
    case 0x0100...0x1FFF: return "\(mods(k >> 8))(\(basic(k & 0xFF)))"
    case 0x2000...0x3FFF: return "MT(\(mods((k >> 8) & 0x1F)),\(basic(k & 0xFF)))"
    case 0x4000...0x4FFF: return "LT\((k >> 8) & 0xF)(\(basic(k & 0xFF)))"
    case 0x5000...0x51FF: return "LM\((k >> 5) & 0xF)"
    case 0x5200...0x521F: return "TO(\(k & 0x1F))"
    case 0x5220...0x523F: return "MO(\(k & 0x1F))"
    case 0x5240...0x525F: return "DF(\(k & 0x1F))"
    case 0x5260...0x527F: return "TG(\(k & 0x1F))"
    case 0x5280...0x529F: return "OSL(\(k & 0x1F))"
    case 0x52A0...0x52BF: return "OSM"
    case 0x52C0...0x52DF: return "TT(\(k & 0x1F))"
    case 0x52E0...0x52FF: return "PDF(\(k & 0x1F))"
    case 0x7000...0x70FF: return String(format: "MAGIC_%02X", k & 0xFF)
    case 0x7700...0x777F: return "M\(k & 0x7F)"
    case 0x7800...0x78FF: return String(format: "LIGHT_%02X", k & 0xFF)
    case 0x7C00...0x7DFF: return String(format: "QK_%03X", k & 0x1FF)
    case 0x7E00...0x7E3F: return "KB_\(k & 0x3F)"
    case 0x7E40...0x7FFF: return "USER_\(k - 0x7E40)"
    default: return String(format: "0x%04X", k)
    }
}

// ---------- print ----------
for layer in 0..<layerCount {
    print("\n=== layer \(layer) ===")
    for row in 0..<rows {
        let cells = (0..<cols).map { col -> String in
            let s = name(keycode(layer, row, col))
            return s.padding(toLength: max(s.count, 9), withPad: " ", startingAt: 0)
        }
        print("r\(row): " + cells.joined(separator: " "))
    }
}
print("\n=== non-basic keycodes (raw) ===")
for layer in 0..<layerCount { for row in 0..<rows { for col in 0..<cols {
    let k = keycode(layer, row, col)
    if k > 0xFF { print(String(format: "layer %d  r%d c%-2d  0x%04X  %@", layer, row, col, k, name(k))) }
} } }
