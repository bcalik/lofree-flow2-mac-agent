// lofree-agent
//
// 1. Window switching: rewrites ⌘ + keycode 10 (kVK_ISO_Section: "§" in the ABC layout, the key
//    left of "1" on Turkish Q Apple keyboards) into ⌘ + keycode 50 (kVK_ANSI_Grave, "`"). macOS's
//    default "Move focus to next window" shortcut is ⌘ + keycode 50, which the Lofree (ANSI) sends
//    from that same physical key, so with this agent both keyboards switch windows with it.
//    - Only presses made while ⌘ is held are changed; typing "§" without ⌘ is untouched.
//    - Other modifiers are kept, so ⇧⌘§ becomes ⇧⌘` (previous window).
//    - The Lofree never sends keycode 10, so it is not affected.
//    Changing the keycode of the hardware event in place is not enough: the app sees "`", but
//    macOS still matches its system shortcuts against the original key. So the original press
//    is dropped and a new ⌘` event is posted in its place.
//
// 2. Fine volume steps: every volume up/down key event (any keyboard, and the Lofree's touch
//    slider) gets ⌥⇧ added, which makes macOS change the volume in quarter steps (1/64 instead
//    of 1/16) and show them in the volume HUD. Mute is not changed.
//
// Needs Accessibility permission (System Settings → Privacy & Security → Accessibility).
// Rebuilding the binary changes its signature, and the permission must then be granted again.

import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)

let sectionKeyCode: Int64 = 10  // kVK_ISO_Section
let graveKeyCode: Int64 = 50    // kVK_ANSI_Grave

var tap: CFMachPort?
// Keeps the keyDown, auto-repeats and keyUp of one rewritten press consistent,
// even if ⌘ is released before the key.
var heldKeyIsRewritten = false

let formatter: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return f
}()

func log(_ message: String) {
    print("\(formatter.string(from: Date())) lofree-agent: \(message)")
}

// A private source keeps the posted events' modifiers exactly as copied from the original.
let eventSource = CGEventSource(stateID: .privateState)

// Posts a ⌘` replacement right after this tap, so it continues through the normal pipeline
// (including system shortcut matching) without passing through this callback again.
func postGraveReplacement(of event: CGEvent, keyDown: Bool, proxy: CGEventTapProxy) {
    guard let replacement = CGEvent(keyboardEventSource: eventSource, virtualKey: CGKeyCode(graveKeyCode), keyDown: keyDown) else {
        return
    }
    replacement.flags = event.flags
    replacement.setIntegerValueField(.keyboardEventAutorepeat, value: event.getIntegerValueField(.keyboardEventAutorepeat))
    replacement.setIntegerValueField(.keyboardEventKeyboardType, value: event.getIntegerValueField(.keyboardEventKeyboardType))
    replacement.tapPostEvent(proxy)
}

// Media keys arrive as NX_SYSDEFINED events of subtype NX_SUBTYPE_AUX_CONTROL_BUTTONS; the key
// is in the upper 16 bits of data1.
let systemDefinedEventType: UInt32 = 14  // NX_SYSDEFINED
let auxControlButtonsSubtype: Int16 = 8  // NX_SUBTYPE_AUX_CONTROL_BUTTONS
let volumeKeys: Set<Int> = [0, 1]        // NX_KEYTYPE_SOUND_UP, NX_KEYTYPE_SOUND_DOWN
let fineStepModifiers: CGEventFlags = [.maskAlternate, .maskShift]

func isVolumeKey(_ event: CGEvent) -> Bool {
    guard let nsEvent = NSEvent(cgEvent: event), nsEvent.subtype.rawValue == auxControlButtonsSubtype else {
        return false
    }
    return volumeKeys.contains((nsEvent.data1 & 0xFFFF0000) >> 16)
}

let callback: CGEventTapCallBack = { proxy, type, event, _ in
    if type.rawValue == systemDefinedEventType {
        if isVolumeKey(event) { event.flags.formUnion(fineStepModifiers) }
        return Unmanaged.passUnretained(event)
    }
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        if let tap = tap { CGEvent.tapEnable(tap: tap, enable: true) }
    case .keyDown:
        let isSection = event.getIntegerValueField(.keyboardEventKeycode) == sectionKeyCode
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        if isSection && (event.flags.contains(.maskCommand) || (heldKeyIsRewritten && isRepeat)) {
            heldKeyIsRewritten = true
            postGraveReplacement(of: event, keyDown: true, proxy: proxy)
            return nil
        }
    case .keyUp:
        if heldKeyIsRewritten && event.getIntegerValueField(.keyboardEventKeycode) == sectionKeyCode {
            heldKeyIsRewritten = false
            postGraveReplacement(of: event, keyDown: false, proxy: proxy)
            return nil
        }
    default:
        break
    }
    return Unmanaged.passUnretained(event)
}

let mask = CGEventMask(1 << CGEventType.keyDown.rawValue) | CGEventMask(1 << CGEventType.keyUp.rawValue)
    | CGEventMask(1 << systemDefinedEventType)

// The HID-level tap sees keys before macOS matches them against system shortcuts.
func createTap() -> (CFMachPort, String)? {
    if let t = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                 eventsOfInterest: mask, callback: callback, userInfo: nil) {
        return (t, "HID level")
    }
    if AXIsProcessTrusted(),
       let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                 eventsOfInterest: mask, callback: callback, userInfo: nil) {
        return (t, "session level")
    }
    return nil
}

let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
if !AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary) {
    log("waiting for Accessibility permission (System Settings → Privacy & Security → Accessibility)")
}

var created = createTap()
while created == nil {
    Thread.sleep(forTimeInterval: 3)
    created = createTap()
}
let (eventTap, location) = created!
tap = eventTap
CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0), .commonModes)
CGEvent.tapEnable(tap: eventTap, enable: true)
log("running (\(location)): ⌘§ → ⌘`, volume keys in quarter steps")
CFRunLoopRun()
