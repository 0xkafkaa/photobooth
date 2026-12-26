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
print("UI smoke test passed: live menu actions, cycling, preferences, panel Escape, and no last-window termination.")
