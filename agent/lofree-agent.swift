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
// 3. "`" on the Lofree in the Turkish-QWERTY-PC layout. That layout types "<" on keycode 50 (the
//    Lofree's key left of "1") and has no plain key for "`". On ANSI keyboards only, while that
//    layout is selected, a press of this key with no ⌘ ⌃ ⌥ ⇧ held types "`" instead.
//    - The decision is made once at keyDown and kept for its auto-repeats and keyUp, so a press
//      that starts as ⌘` (window switching) is never retyped, even if ⌘ is released first.
//    - The selected layout is cached and refreshed on input source change notifications, so the
//      tap callback never calls into the Text Input Sources service.
//    - ⇧ still types ">". The Apple keyboards (ISO) keep "<" on their key next to left Shift.
//
// Needs Accessibility permission (System Settings → Privacy & Security → Accessibility).
// Rebuilding the binary changes its signature, and the permission must then be granted again.

import AppKit
import ApplicationServices
import Carbon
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

// Rule 3: "`" on the Lofree in Turkish-QWERTY-PC.
let turkishPCLayoutID = "com.apple.keylayout.Turkish-QWERTY-PC"
let typingModifiers: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
var graveCharacter: UniChar = 0x60
var turkishPCSelected = false
// Set at the keyDown of a press that types "`", cleared at its keyUp.
var graveKeyIsRetyped = false
var ansiByKeyboardType: [Int64: Bool] = [:]

// Temporary: logs every press of the Lofree's key left of "1" (keyDown/keyUp, modifiers, decision)
// to find the cause if the earlier window-switching glitch comes back. Logs nothing else.
let traceGraveKey = true
let traceFormatter: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "HH:mm:ss.SSS"
    return f
}()

func trace(_ phase: String, _ event: CGEvent, retyped: Bool) {
    guard traceGraveKey else { return }
    let names: [(CGEventFlags, String)] = [(.maskControl, "⌃"), (.maskAlternate, "⌥"), (.maskShift, "⇧"), (.maskCommand, "⌘")]
    let modifiers = names.filter { event.flags.contains($0.0) }.map { $0.1 }.joined()
    let repeatMark = event.getIntegerValueField(.keyboardEventAutorepeat) != 0 ? " repeat" : ""
    print("\(traceFormatter.string(from: Date())) trace: kc50 \(phase)\(repeatMark) [\(modifiers)] "
        + "layout=\(turkishPCSelected ? "TR" : "other") → \(retyped ? "`" : "untouched")")
}

func refreshSelectedLayout() {
    guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
          let idPointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else {
        return
    }
    let id = Unmanaged<CFString>.fromOpaque(idPointer).takeUnretainedValue() as String
    let changed = (id == turkishPCLayoutID) != turkishPCSelected
    turkishPCSelected = id == turkishPCLayoutID
    if changed || traceGraveKey { log("keyboard layout: \(id)") }
}

func isANSI(_ event: CGEvent) -> Bool {
    let keyboardType = event.getIntegerValueField(.keyboardEventKeyboardType)
    if let known = ansiByKeyboardType[keyboardType] { return known }
    let ansi = KBGetLayoutType(Int16(truncatingIfNeeded: keyboardType)) == PhysicalKeyboardLayoutType(kKeyboardANSI)
    ansiByKeyboardType[keyboardType] = ansi
    return ansi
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
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        if keyCode == sectionKeyCode && (event.flags.contains(.maskCommand) || (heldKeyIsRewritten && isRepeat)) {
            heldKeyIsRewritten = true
            postGraveReplacement(of: event, keyDown: true, proxy: proxy)
            return nil
        }
        if keyCode == graveKeyCode && isANSI(event) {
            let unmodified = event.flags.intersection(typingModifiers).isEmpty
            if !isRepeat { graveKeyIsRetyped = turkishPCSelected && unmodified }
            let retype = graveKeyIsRetyped && unmodified
            if retype { event.keyboardSetUnicodeString(stringLength: 1, unicodeString: &graveCharacter) }
            trace("down", event, retyped: retype)
        }
    case .keyUp:
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        if heldKeyIsRewritten && keyCode == sectionKeyCode {
            heldKeyIsRewritten = false
            postGraveReplacement(of: event, keyDown: false, proxy: proxy)
            return nil
        }
        if keyCode == graveKeyCode && isANSI(event) {
            let retype = graveKeyIsRetyped
            graveKeyIsRetyped = false
            if retype { event.keyboardSetUnicodeString(stringLength: 1, unicodeString: &graveCharacter) }
            trace("up", event, retyped: retype)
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

// Async, so the Text Input Sources service has handled the change before it is read.
refreshSelectedLayout()
CFNotificationCenterAddObserver(CFNotificationCenterGetDistributedCenter(), nil, { _, _, _, _, _ in
    DispatchQueue.main.async { refreshSelectedLayout() }
}, kTISNotifySelectedKeyboardInputSourceChanged, nil, .deliverImmediately)

log("running (\(location)): ⌘§ → ⌘`, volume keys in quarter steps, \"`\" on the Lofree in Turkish-QWERTY-PC")
CFRunLoopRun()
