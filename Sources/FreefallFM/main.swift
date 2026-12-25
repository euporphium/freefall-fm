import AppKit

SpeechField.disableTypingCorrections()
let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
// Menu bar only: no Dock icon, no app switcher entry (Info.plist sets LSUIElement too).
application.setActivationPolicy(.accessory)
application.run()
