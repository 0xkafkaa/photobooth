import AppKit
import AVFoundation

final class Camera: @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "Mirror.camera")
    private let renderer = VideoRenderer()
    private let output = AVCaptureVideoDataOutput()

    func setEffect(_ effect: CameraEffect) {
        renderer.queue.async { self.renderer.mode = effect }
    }

    func setColorScheme(_ scheme: ASCIIColorScheme) {
        renderer.queue.async { self.renderer.setColorScheme(scheme) }
    }

    func setCharacterStyle(_ style: CharacterStyle) {
        renderer.queue.async { self.renderer.setCharacterStyle(style) }
    }

    func setViewport(size: CGSize, scale: CGFloat) {
        renderer.queue.async { self.renderer.setViewport(size: size, scale: scale) }
    }

    func setPortraitEnabled(_ enabled: Bool) {
        renderer.queue.async { self.renderer.setPortraitEnabled(enabled) }
    }

    func start(onFrame: @escaping (CGImage) -> Void, completion: @escaping (String?) -> Void) {
        renderer.onFrame = onFrame
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configure(completion: completion)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted {
                    self.configure(completion: completion)
                } else {
                    completion("Camera access is off.\nEnable Mirror in System Settings → Privacy & Security → Camera, then reopen the app.")
                }
            }
        default:
            completion("Camera access is off.\nEnable Mirror in System Settings → Privacy & Security → Camera, then reopen the app.")
        }
    }

    private func configure(completion: @escaping (String?) -> Void) {
        queue.async {
            do {
                guard let device = AVCaptureDevice.default(for: .video) else {
                    completion("No camera found.\nConnect a camera and reopen Mirror.")
                    return
                }
                let input = try AVCaptureDeviceInput(device: device)
                self.session.beginConfiguration()
                self.session.sessionPreset = self.session.canSetSessionPreset(.hd1280x720) ? .hd1280x720 : .high
                guard self.session.canAddInput(input) else {
                    self.session.commitConfiguration()
                    completion("The camera couldn't be opened.\nClose other camera apps and try again.")
                    return
                }
                self.session.addInput(input)
                self.output.alwaysDiscardsLateVideoFrames = true
                self.output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
                self.output.setSampleBufferDelegate(self.renderer, queue: self.renderer.queue)
                guard self.session.canAddOutput(self.output) else {
                    self.session.commitConfiguration()
                    completion("Couldn't configure the camera preview.\nReopen Mirror to try again.")
                    return
                }
                self.session.addOutput(self.output)
                self.session.commitConfiguration()
                self.session.startRunning()
                completion(self.session.isRunning ? nil : "The camera couldn't start.\nClose other camera apps and reopen Mirror.")
            } catch {
                completion("Couldn't open the camera.\n\(error.localizedDescription)")
            }
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }
}

final class PreviewView: NSView {
    private let preview = CALayer()
    private let message = NSTextField(wrappingLabelWithString: "Waiting for camera…")
    private let hint = NSTextField(labelWithString: "Drag to move · Double-click for fullscreen · ⌘Q to quit")
    private var hintTimer: Timer?
    var onResize: ((CGSize, CGFloat) -> Void)?
    private var lastSize = CGSize.zero
    private var lastScale: CGFloat = 0

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        preview.contentsGravity = .resizeAspectFill
        layer?.addSublayer(preview)

        message.textColor = .white
        message.alignment = .center
        message.font = .systemFont(ofSize: 15)
        message.translatesAutoresizingMaskIntoConstraints = false
        addSubview(message)

        hint.textColor = NSColor.white.withAlphaComponent(0.85)
        hint.font = .systemFont(ofSize: 12, weight: .medium)
        hint.alignment = .center
        hint.wantsLayer = true
        hint.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.55).cgColor
        hint.layer?.cornerRadius = 6
        hint.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hint)

        NSLayoutConstraint.activate([
            message.centerXAnchor.constraint(equalTo: centerXAnchor),
            message.centerYAnchor.constraint(equalTo: centerYAnchor),
            message.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -48),
            hint.centerXAnchor.constraint(equalTo: centerXAnchor),
            hint.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -20),
            hint.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -24),
            hint.heightAnchor.constraint(equalToConstant: 30)
        ])
        showHint()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // Match the restrained rounding of standard macOS windows; fullscreen
        // stays edge-to-edge without transparent corners.
        layer?.cornerRadius = window?.styleMask.contains(.fullScreen) == true ? 0 : 12
        preview.frame = bounds
        CATransaction.commit()
        reportViewport()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        reportViewport()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        reportViewport()
    }

    private func reportViewport() {
        let scale = window?.backingScaleFactor ?? 1
        guard bounds.width > 0, bounds.height > 0,
              bounds.size != lastSize || scale != lastScale else { return }
        lastSize = bounds.size
        lastScale = scale
        onResize?(bounds.size, scale)
    }

    func setEffect(_ effect: CameraEffect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // Preserve the clip-inspired 4:3 image with black bars instead of
        // cropping it again to the shape of the floating window.
        preview.contentsGravity = effect == .vhs ? .resizeAspect : .resizeAspectFill
        CATransaction.commit()
    }

    func display(_ image: CGImage) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        preview.contents = image
        CATransaction.commit()
    }

    func cameraReady(error: String?) {
        message.stringValue = error ?? ""
        message.isHidden = error == nil
    }

    private func showHint() {
        hint.isHidden = false
        hintTimer?.invalidate()
        hintTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: false) { [weak self] _ in
            self?.hint.isHidden = true
        }
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            window?.toggleFullScreen(nil)
        } else if window?.styleMask.contains(.fullScreen) != true {
            window?.performDrag(with: event)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        showHint()
        let menu = NSMenu()
        menu.addItem(withTitle: "Toggle Fullscreen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Toggle ASCII Effect", action: #selector(AppDelegate.toggleASCII(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Toggle VHS Effect", action: #selector(AppDelegate.toggleVHS(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Toggle Cartoon Effect", action: #selector(AppDelegate.toggleCartoon(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Clean Camera", action: #selector(AppDelegate.showClean(_:)), keyEquivalent: "")
        if let delegate = NSApp.delegate as? AppDelegate {
            let colors = NSMenuItem(title: "ASCII Colors", action: nil, keyEquivalent: "")
            colors.submenu = delegate.makeColorSchemeMenu()
            menu.addItem(colors)
            let characters = NSMenuItem(title: "Characters", action: nil, keyEquivalent: "")
            characters.submenu = delegate.makeCharacterStyleMenu()
            menu.addItem(characters)
            menu.addItem(delegate.makePortraitMenuItem())
        }
        menu.addItem(withTitle: "Camera Privacy Settings…", action: #selector(AppDelegate.openCameraSettings), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Mirror", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
}

// AeroSpace leaves floating accessibility panels unmanaged, so workspace
// changes don't move or retile the camera preview.
final class CameraWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    // NSPanel's default cancel behavior can close the panel. This app has no
    // close control: Escape only exits fullscreen; quitting is always explicit.
    override func cancelOperation(_ sender: Any?) {
        if styleMask.contains(.fullScreen) { toggleFullScreen(sender) }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53, styleMask.contains(.fullScreen) {
            toggleFullScreen(nil)
        } else {
            super.keyDown(with: event)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let camera = Camera()
    private var window: CameraWindow!
    private var observers: [NSObjectProtocol] = []
    private var effect: CameraEffect = .ascii
    private var asciiMenuItem: NSMenuItem?
    private var vhsMenuItem: NSMenuItem?
    private var cartoonMenuItem: NSMenuItem?
    private var cleanMenuItem: NSMenuItem?
    private let preferences: UserDefaults
    private var colorScheme: ASCIIColorScheme
    private var colorSchemeMenu: NSMenu?
    private var portraitEnabled: Bool
    private var portraitMenuItem: NSMenuItem?
    private var characterStyle: CharacterStyle
    private var characterStyleMenu: NSMenu?

    init(preferences: UserDefaults = .standard) {
        self.preferences = preferences
        colorScheme = ASCIIColorScheme(rawValue: preferences.string(forKey: "asciiColorScheme") ?? "") ?? .reference
        portraitEnabled = preferences.object(forKey: "portraitFraming") as? Bool ?? true
        characterStyle = CharacterStyle(rawValue: preferences.string(forKey: "characterStyle") ?? "") ?? .symbols
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        makeMenu()
        camera.setColorScheme(colorScheme)
        camera.setPortraitEnabled(portraitEnabled)
        camera.setCharacterStyle(characterStyle)
        window = CameraWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 600),
            styleMask: [.borderless, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.title = "Mirror"
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        window.hidesOnDeactivate = false
        window.isFloatingPanel = true
        window.minSize = NSSize(width: 360, height: 240)
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        let preview = PreviewView()
        preview.onResize = { [weak self] size, scale in
            self?.camera.setViewport(size: size, scale: scale)
        }
        window.contentView = preview
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .AVCaptureSessionRuntimeError, object: camera.session, queue: .main) { [weak preview] _ in
            preview?.cameraReady(error: "The camera stopped.\nReopen Mirror to reconnect.")
        })
        observers.append(center.addObserver(forName: .AVCaptureSessionWasInterrupted, object: camera.session, queue: .main) { [weak preview] _ in
            preview?.cameraReady(error: "Camera temporarily unavailable.")
        })
        observers.append(center.addObserver(forName: .AVCaptureSessionInterruptionEnded, object: camera.session, queue: .main) { [weak preview] _ in
            preview?.cameraReady(error: nil)
        })
        camera.start(onFrame: { [weak preview] image in
            preview?.display(image)
        }, completion: { [weak preview] error in
            DispatchQueue.main.async { preview?.cameraReady(error: error) }
        })
    }

    private func makeMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Camera Privacy Settings…", action: #selector(openCameraSettings), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Mirror", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit Mirror", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let viewItem = NSMenuItem()
        main.addItem(viewItem)
        let viewMenu = NSMenu(title: "View")
        let fullscreen = NSMenuItem(title: "Toggle Fullscreen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fullscreen.keyEquivalentModifierMask = [.command, .control]
        viewMenu.addItem(fullscreen)
        viewMenu.addItem(.separator())
        let ascii = NSMenuItem(title: "ASCII Effect", action: #selector(toggleASCII(_:)), keyEquivalent: "a")
        ascii.keyEquivalentModifierMask = [.command, .shift]
        ascii.state = .on
        viewMenu.addItem(ascii)
        asciiMenuItem = ascii
        let vhs = NSMenuItem(title: "VHS Effect", action: #selector(toggleVHS(_:)), keyEquivalent: "e")
        viewMenu.addItem(vhs)
        vhsMenuItem = vhs
        let cartoon = makeCartoonMenuItem()
        cartoonMenuItem = cartoon
        viewMenu.addItem(cartoon)
        let clean = NSMenuItem(title: "Clean Camera", action: #selector(showClean(_:)), keyEquivalent: "0")
        viewMenu.addItem(clean)
        cleanMenuItem = clean
        let colors = NSMenuItem(title: "ASCII Colors", action: nil, keyEquivalent: "")
        let schemes = makeColorSchemeMenu()
        colors.submenu = schemes
        colorSchemeMenu = schemes
        viewMenu.addItem(colors)
        let characters = NSMenuItem(title: "Characters", action: nil, keyEquivalent: "")
        let styles = makeCharacterStyleMenu()
        characters.submenu = styles
        characterStyleMenu = styles
        viewMenu.addItem(characters)
        let portrait = makePortraitMenuItem()
        portraitMenuItem = portrait
        viewMenu.addItem(portrait)
        viewItem.submenu = viewMenu
        NSApp.mainMenu = main
    }

    func makeCartoonMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: "Cartoon Effect", action: #selector(toggleCartoon(_:)), keyEquivalent: "t")
        item.keyEquivalentModifierMask = [.command, .shift]
        item.target = self
        item.state = effect == .cartoon ? .on : .off
        return item
    }

    func makeCharacterStyleMenu() -> NSMenu {
        let menu = NSMenu(title: "Characters")
        for style in CharacterStyle.allCases {
            let item = NSMenuItem(title: style.title, action: #selector(chooseCharacterStyle(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = style.rawValue
            item.state = style == characterStyle ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let cycle = NSMenuItem(title: "Next Character Style", action: #selector(cycleCharacterStyle(_:)), keyEquivalent: "g")
        cycle.keyEquivalentModifierMask = [.command, .shift]
        cycle.target = self
        menu.addItem(cycle)
        return menu
    }

    private func selectCharacterStyle(_ style: CharacterStyle) {
        characterStyle = style
        preferences.set(style.rawValue, forKey: "characterStyle")
        for item in characterStyleMenu?.items ?? [] {
            if let value = item.representedObject as? String { item.state = value == style.rawValue ? .on : .off }
        }
        camera.setCharacterStyle(style)
        selectEffect(.ascii)
        DispatchQueue.main.async { [weak self] in self?.window?.orderFrontRegardless() }
    }

    @objc func chooseCharacterStyle(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String, let style = CharacterStyle(rawValue: value) else { return }
        selectCharacterStyle(style)
    }

    @objc func cycleCharacterStyle(_ sender: Any?) {
        selectCharacterStyle(characterStyle.next)
    }

    func makePortraitMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: "Portrait Framing", action: #selector(togglePortrait(_:)), keyEquivalent: "p")
        item.keyEquivalentModifierMask = [.command, .shift]
        item.target = self
        item.state = portraitEnabled ? .on : .off
        return item
    }

    @objc func togglePortrait(_ sender: Any?) {
        portraitEnabled.toggle()
        preferences.set(portraitEnabled, forKey: "portraitFraming")
        portraitMenuItem?.state = portraitEnabled ? .on : .off
        camera.setPortraitEnabled(portraitEnabled)
        selectEffect(.ascii)
        DispatchQueue.main.async { [weak self] in self?.window?.orderFrontRegardless() }
    }

    func makeColorSchemeMenu() -> NSMenu {
        let menu = NSMenu(title: "ASCII Colors")
        for scheme in ASCIIColorScheme.allCases {
            let item = NSMenuItem(title: scheme.title, action: #selector(chooseColorScheme(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = scheme.rawValue
            item.state = scheme == colorScheme ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let cycle = NSMenuItem(title: "Next Color Scheme", action: #selector(cycleColorScheme(_:)), keyEquivalent: "c")
        cycle.keyEquivalentModifierMask = [.command, .shift]
        cycle.target = self
        menu.addItem(cycle)
        return menu
    }

    private func selectColorScheme(_ scheme: ASCIIColorScheme) {
        colorScheme = scheme
        preferences.set(scheme.rawValue, forKey: "asciiColorScheme")
        for item in colorSchemeMenu?.items ?? [] {
            if let value = item.representedObject as? String {
                item.state = value == scheme.rawValue ? .on : .off
            }
        }
        camera.setColorScheme(scheme)
        selectEffect(.ascii)
        // Run after menu tracking has unwound; don't steal keyboard focus from
        // the user's other app, but keep the nonactivating panel visible.
        DispatchQueue.main.async { [weak self] in
            self?.window?.orderFrontRegardless()
        }
    }

    @objc func chooseColorScheme(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String,
              let scheme = ASCIIColorScheme(rawValue: value) else { return }
        selectColorScheme(scheme)
    }

    @objc func cycleColorScheme(_ sender: Any?) {
        selectColorScheme(colorScheme.next)
    }

    private func selectEffect(_ selected: CameraEffect) {
        effect = selected
        asciiMenuItem?.state = effect == .ascii ? .on : .off
        vhsMenuItem?.state = effect == .vhs ? .on : .off
        cartoonMenuItem?.state = effect == .cartoon ? .on : .off
        cleanMenuItem?.state = effect == .clean ? .on : .off
        (window?.contentView as? PreviewView)?.setEffect(effect)
        camera.setEffect(effect)
    }

    @objc func toggleASCII(_ sender: Any?) {
        selectEffect(effect == .ascii ? .clean : .ascii)
    }

    @objc func toggleVHS(_ sender: Any?) {
        selectEffect(effect == .vhs ? .clean : .vhs)
    }

    @objc func toggleCartoon(_ sender: Any?) {
        selectEffect(effect == .cartoon ? .clean : .cartoon)
        DispatchQueue.main.async { [weak self] in self?.window?.orderFrontRegardless() }
    }

    @objc func showClean(_ sender: Any?) {
        selectEffect(.clean)
    }

    @objc func openCameraSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }

    // A floating NSPanel isn't a normal document window. Closing a transient
    // menu must never be treated as closing the last application window.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        window?.orderFrontRegardless()
        return true
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        camera.stop()
        observers.forEach(NotificationCenter.default.removeObserver)
    }
}

