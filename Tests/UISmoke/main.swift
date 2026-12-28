import AppKit

// Exercise the real menu actions without starting capture or changing the
// user's preferences. In particular, a palette switch must not terminate us.
let app = NSApplication.shared
let suite = "local.photobooth.mirror.tests.\(UUID().uuidString)"
let preferences = UserDefaults(suiteName: suite)!
defer { preferences.removePersistentDomain(forName: suite) }
let delegate = AppDelegate(preferences: preferences)
app.delegate = delegate
precondition(!delegate.applicationShouldTerminateAfterLastWindowClosed(app),
             "Closing transient menus must not terminate a panel-only app")

let panel = CameraWindow(contentRect: NSRect(x: -10000, y: -10000, width: 100, height: 80),
                         styleMask: [.borderless, .resizable, .nonactivatingPanel],
                         backing: .buffered, defer: false)
panel.isReleasedWhenClosed = false
panel.orderFrontRegardless()
precondition(panel.isVisible)
panel.cancelOperation(nil)
precondition(panel.isVisible, "Escape must not close the floating camera panel")
panel.orderOut(nil)

for _ in 0..<3 {
    for scheme in ASCIIColorScheme.allCases {
        let menu = delegate.makeColorSchemeMenu()
        let item = menu.items.first { ($0.representedObject as? String) == scheme.rawValue }!
        precondition(app.sendAction(item.action!, to: item.target, from: item))
        precondition(preferences.string(forKey: "asciiColorScheme") == scheme.rawValue)
        let updated = delegate.makeColorSchemeMenu()
        let selected = updated.items.filter { $0.state == .on }
        precondition(selected.count == 1 && (selected[0].representedObject as? String) == scheme.rawValue)
        precondition(!delegate.applicationShouldTerminateAfterLastWindowClosed(app))
    }
}
let restored = AppDelegate(preferences: preferences).makeColorSchemeMenu()
precondition((restored.items.first { $0.state == .on }?.representedObject as? String) == ASCIIColorScheme.allCases.last?.rawValue)
let cycle = delegate.makeColorSchemeMenu().items.last!
precondition(app.sendAction(cycle.action!, to: cycle.target, from: cycle))
precondition(preferences.string(forKey: "asciiColorScheme") == ASCIIColorScheme.reference.rawValue)
let portrait = delegate.makePortraitMenuItem()
precondition(portrait.state == .on, "Portrait framing starts enabled")
precondition(app.sendAction(portrait.action!, to: portrait.target, from: portrait))
precondition(preferences.bool(forKey: "portraitFraming") == false)
precondition(AppDelegate(preferences: preferences).makePortraitMenuItem().state == .off)
precondition(app.sendAction(portrait.action!, to: portrait.target, from: portrait))
precondition(delegate.makePortraitMenuItem().state == .on)

let preview = PreviewView()
var viewport = CGSize.zero
preview.onResize = { size, _ in viewport = size }
preview.setFrameSize(CGSize(width: 360, height: 300))
preview.needsLayout = true
preview.layoutSubtreeIfNeeded()
precondition(viewport == CGSize(width: 360, height: 300), "View must report its actual size to the renderer")
preview.setFrameSize(CGSize(width: 960, height: 600))
preview.needsLayout = true
preview.layoutSubtreeIfNeeded()
precondition(viewport == CGSize(width: 960, height: 600))
preview.setEffect(.vhs)
precondition(preview.layer?.sublayers?.first?.contentsGravity == .resizeAspectFill, "VHS must fill the window without forced letterboxing")
preview.setEffect(.ascii)
precondition(preview.layer?.sublayers?.first?.contentsGravity == .resizeAspectFill, "Other modes keep their existing fill behavior")
precondition(delegate.makeCharacterStyleMenu().items.first?.state == .on, "Keep Symbols as the default")
for style in CharacterStyle.allCases.reversed() {
    let menu = delegate.makeCharacterStyleMenu()
    let item = menu.items.first { ($0.representedObject as? String) == style.rawValue }!
    precondition(app.sendAction(item.action!, to: item.target, from: item))
    precondition(preferences.string(forKey: "characterStyle") == style.rawValue)
    let selected = delegate.makeCharacterStyleMenu().items.filter { $0.state == .on }
    precondition(selected.count == 1 && (selected[0].representedObject as? String) == style.rawValue)
    let restored = AppDelegate(preferences: preferences).makeCharacterStyleMenu()
    precondition((restored.items.first { $0.state == .on }?.representedObject as? String) == style.rawValue)
    precondition(!delegate.applicationShouldTerminateAfterLastWindowClosed(app))
}
let nextStyle = delegate.makeCharacterStyleMenu().items.last!
precondition(app.sendAction(nextStyle.action!, to: nextStyle.target, from: nextStyle))
precondition(preferences.string(forKey: "characterStyle") == CharacterStyle.chinese.rawValue)
let cartoon = delegate.makeCartoonMenuItem()
precondition(cartoon.state == .off)
precondition(cartoon.keyEquivalent == "t" && cartoon.keyEquivalentModifierMask == [.command, .shift])
for _ in 0..<3 {
    precondition(app.sendAction(cartoon.action!, to: cartoon.target, from: cartoon))
    precondition(delegate.makeCartoonMenuItem().state == .on)
    precondition(app.sendAction(cartoon.action!, to: cartoon.target, from: cartoon))
    precondition(delegate.makeCartoonMenuItem().state == .off)
}
delegate.toggleCartoon(nil)
delegate.toggleASCII(nil)
precondition(delegate.makeCartoonMenuItem().state == .off, "Selecting ASCII must deselect Cartoon")
precondition(!delegate.applicationShouldTerminateAfterLastWindowClosed(app))
print("UI smoke test passed: existing menus, character styles, cartoon selection, shortcuts, and panel lifecycle.")
