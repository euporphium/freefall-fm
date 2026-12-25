#!/usr/bin/env swift
// Proves that the running Freefall FM can be summoned, takes exact text, reports its
// status and gives the keyboard back.
//
// It presses the default speak shortcut and types with CGEvent, the way an
// input-synthesizing agent would, then reads the result through the accessibility tree.
// The terminal running it needs Accessibility permission. Leave the keyboard and mouse
// alone for the few seconds it runs.
//
//   swift Scripts/probe-input.swift
//
// What it types is sent to ElevenLabs and spoken aloud if a key and voice are configured.
import AppKit
import ApplicationServices

let bundleID = ProcessInfo.processInfo.environment["FREEFALL_BUNDLE_ID"] ?? "fm.freefall.FreefallFM"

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
let inputWindow = "Freefall FM", statusWindow = "Freefall FM status"

/// Only windows that are on screen are listed, so nil also means "not showing".
func window(_ title: String) -> AXUIElement? {
    (attribute(axApp, kAXWindowsAttribute) as? [AXUIElement] ?? [])
        .first { attribute($0, kAXTitleAttribute) as? String == title }
}

func value(_ title: String, _ label: String) -> String? {
    guard let window = window(title),
          let element = find(window, where: { attribute($0, kAXDescriptionAttribute) as? String == label })
    else { return nil }
    return attribute(element, kAXValueAttribute) as? String
}

func pause(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

/// The app that keystrokes go to, which is not the frontmost one while the input is up.
func keyboardOwner() -> pid_t {
    var pid: pid_t = 0
    if let focused = attribute(AXUIElementCreateSystemWide(), kAXFocusedApplicationAttribute) {
        AXUIElementGetPid(focused as! AXUIElement, &pid)
    }
    return pid
}

let source = CGEventSource(stateID: .hidSystemState)

func post(_ code: CGKeyCode, flags: CGEventFlags = [], unicode: String? = nil) {
    for down in [true, false] {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { continue }
        event.flags = flags
        if let unicode {
            let units = Array(unicode.utf16)
            event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
        }
        event.post(tap: .cghidEventTap)
        pause(0.01)
    }
}

/// Keystrokes land wherever the keyboard is. Stop rather than type into someone else's
/// window if that is not Freefall FM.
func key(_ code: CGKeyCode, unicode: String? = nil) {
    pause(0)
    guard keyboardOwner() == app.processIdentifier
    else { fail("the keyboard left Freefall FM, so nothing more was typed") }
    post(code, unicode: unicode)
}

func type(_ text: String) {
    for character in text { key(0, unicode: String(character)) }
    pause(0.3)
}

/// ⌃⌥⌘Space. Only Freefall FM acts on it, so it needs no focus check.
func summon() {
    post(49, flags: [.maskControl, .maskAlternate, .maskCommand])
    pause(0.6)
}

var failures = 0
func check(_ name: String, _ ok: Bool, _ detail: String = "") {
    if !ok { failures += 1 }
    print("\(ok ? "PASS" : "FAIL")  \(name)  \(detail)")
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

waitForIdle()
let previous = NSWorkspace.shared.frontmostApplication?.processIdentifier

summon()
check("the shortcut shows the input", window(inputWindow) != nil)
check("the input has the keyboard", keyboardOwner() == app.processIdentifier)
check("the previous app stays frontmost", NSWorkspace.shared.frontmostApplication?.processIdentifier == previous)

// Everything the system likes to "correct".
let text = "Probe: \"it's\" -- fine...  (c) omw teh i  end. ok"
type(text)
let typed = value(inputWindow, "Freefall FM message")
check("the text is exactly as typed", typed == text, typed.debugDescription)

key(36)  // Return
pause(0.6)
check("Return hides the input", window(inputWindow) == nil)
let status = value(statusWindow, "Status") ?? "<no status shown>"
let detail = value(statusWindow, "Status detail") ?? ""
check("a status is shown", ["Speaking", "Idle", "Error"].contains { status.hasPrefix($0) }, "\(status): \(detail)")
check("the keyboard is back where it was", keyboardOwner() == previous)

summon()
check("the next summon is empty", value(inputWindow, "Freefall FM message") == "")
check("the status is readable on demand", value(inputWindow, "Status") != nil, value(inputWindow, "Status") ?? "")
key(53)  // Escape
pause(0.4)
check("Escape hides the input", window(inputWindow) == nil)

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
