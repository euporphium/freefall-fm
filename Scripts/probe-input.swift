#!/usr/bin/env swift
// Proves that the running Freefall FM panel takes focus and receives synthetic input.
//
// It clicks and types with CGEvent, the way an input-synthesizing agent would, then reads
// the result back through the accessibility tree. It moves the real cursor for a few
// seconds. The terminal running it needs Accessibility permission.
//
//   swift Scripts/probe-input.swift [pid-of-app-to-start-from]
//
// Anything it types is spoken aloud if an API key and voice are configured.
import AppKit
import ApplicationServices

let bundleID = "fm.freefall.FreefallFM"

func fail(_ message: String) -> Never {
    print("FAIL: \(message)")
    exit(1)
}

guard AXIsProcessTrusted() else { fail("this terminal needs Accessibility permission") }
guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
else { fail("Freefall FM is not running") }

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(element, name as CFString, &value)
    return value
}

func find(_ element: AXUIElement, where matches: (AXUIElement) -> Bool) -> AXUIElement? {
    if matches(element) { return element }
    for child in attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
        if let found = find(child, where: matches) { return found }
    }
    return nil
}

let axApp = AXUIElementCreateApplication(app.processIdentifier)
func element(describedAs label: String) -> AXUIElement? {
    for window in attribute(axApp, kAXWindowsAttribute) as? [AXUIElement] ?? [] {
        if let found = find(window, where: {
            (attribute($0, kAXDescriptionAttribute) as? String)?.hasPrefix(label) == true
        }) { return found }
    }
    return nil
}

guard let field = element(describedAs: "Freefall FM: type here") else { fail("field not found in the accessibility tree") }

func fieldValue() -> String { attribute(field, kAXValueAttribute) as? String ?? "" }
func lastLine() -> String {
    element(describedAs: "Last line spoken").flatMap { attribute($0, kAXValueAttribute) as? String } ?? ""
}
func frontmost() -> String { NSWorkspace.shared.frontmostApplication?.localizedName ?? "?" }
func pause(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

func fieldCenter() -> CGPoint {
    var position = CGPoint.zero
    var size = CGSize.zero
    AXValueGetValue(attribute(field, kAXPositionAttribute) as! AXValue, .cgPoint, &position)
    AXValueGetValue(attribute(field, kAXSizeAttribute) as! AXValue, .cgSize, &size)
    return CGPoint(x: position.x + size.width / 2, y: position.y + size.height / 2)
}

let source = CGEventSource(stateID: .hidSystemState)

func click(_ point: CGPoint) {
    for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
        CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?
            .post(tap: .cghidEventTap)
        pause(0.05)
    }
}

/// Keystrokes sent to the system land in whichever app has focus. Stop rather than type
/// into someone else's window if focus has moved.
func requireFocus() {
    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier
    else { fail("focus left Freefall FM (front is \(frontmost())), so nothing more was typed") }
}

func key(_ code: CGKeyCode, flags: CGEventFlags = [], unicode: String? = nil, toPid: pid_t? = nil) {
    for down in [true, false] {
        // Checked before every key press; a release is always delivered.
        if down, toPid == nil { pause(0); requireFocus() }
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { continue }
        event.flags = flags
        if let unicode {
            let units = Array(unicode.utf16)
            event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
        }
        if let toPid { event.postToPid(toPid) } else { event.post(tap: .cghidEventTap) }
        pause(0.01)
    }
}

func type(_ text: String, toPid: pid_t? = nil) {
    for character in text { key(0, unicode: String(character), toPid: toPid) }
    pause(0.3)
}

func pressReturn(toPid: pid_t? = nil) {
    key(36, toPid: toPid)
    pause(0.4)
}

/// Waits until nobody has touched the keyboard or mouse for a moment.
func waitForIdle() {
    let deadline = Date().addingTimeInterval(90)
    let anyInput = CGEventType(rawValue: ~0)!
    while CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput) < 4 {
        if Date() > deadline { fail("the Mac stayed busy; try again when idle") }
        pause(0.5)
    }
}

/// The app to start from. Pass a process ID to test on top of that app instead of
/// Finder, for example one that is in full screen.
func deactivateTarget() {
    let other = CommandLine.arguments.dropFirst().first.flatMap { pid_t($0) }
        .flatMap { NSRunningApplication(processIdentifier: $0) }
        ?? NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
    other?.activate()
    pause(0.8)
}

var failures = 0
func check(_ name: String, _ expected: String) {
    pause(0.2)
    let ok = lastLine() == expected && fieldValue().isEmpty
    if !ok { failures += 1 }
    print("\(ok ? "PASS" : "FAIL")  \(name): last=\(lastLine().debugDescription) field=\(fieldValue().debugDescription) front=\(frontmost())")
}

waitForIdle()
let originalMouse = CGEvent(source: nil)?.location
let originalClipboard = NSPasteboard.general.string(forType: .string)

// 1. From another app: click the field, type, press Return.
deactivateTarget()
print("      before click, front=\(frontmost())")
click(fieldCenter())
pause(0.5)
print("      after click,  front=\(frontmost())")
type("Probe one, typed after a click.")
pressReturn()
check("click, type, Return from an inactive app", "Probe one, typed after a click.")

// 2. A second message with no click in between: the field kept focus.
type("Probe two, no extra click.")
pressReturn()
check("second message without clicking", "Probe two, no extra click.")

// 3. Non-ASCII text delivered as one large keyboard event.
key(0, unicode: "Probe three: café, naïve — 👋")
pause(0.3)
pressReturn()
check("unicode string in a single event", "Probe three: café, naïve — 👋")

// 4. Paste.
NSPasteboard.general.clearContents()
NSPasteboard.general.setString("Probe four, pasted.", forType: .string)
key(9, flags: .maskCommand)
pause(0.3)
pressReturn()
check("Command-V paste", "Probe four, pasted.")

// 5. Events posted straight to the app's process.
type("Probe five, posted to the process.", toPid: app.processIdentifier)
pressReturn(toPid: app.processIdentifier)
check("keystrokes posted to the pid", "Probe five, posted to the process.")

// 6. Value set through the accessibility API, then Return.
AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString, "Probe six, set through accessibility." as CFString)
pause(0.2)
pressReturn()
check("accessibility set value + Return", "Probe six, set through accessibility.")

// 7. Whitespace-only input is ignored.
type("    ")
pressReturn()
if lastLine() == "Probe six, set through accessibility." { print("PASS  whitespace-only ignored") }
else { failures += 1; print("FAIL  whitespace-only: last=\(lastLine().debugDescription)") }

// 8. Escape must not close the panel.
key(53)
pause(0.3)
type("Probe eight, after Escape.")
pressReturn()
check("Escape does not close the panel", "Probe eight, after Escape.")

NSPasteboard.general.clearContents()
if let originalClipboard { NSPasteboard.general.setString(originalClipboard, forType: .string) }
if let originalMouse { CGWarpMouseCursorPosition(originalMouse) }
deactivateTarget()
print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
