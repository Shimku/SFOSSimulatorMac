// Sailfish Simulator.app: a native window for the sfsim QEMU guest.
// Shows the screen over QEMU's VNC socket, maps clicks to touches, rotates with the phone,
// and wraps the sfsim CLI (run, install, rotate, screenshot) in menus and a toolbar.
// SPDX-License-Identifier: Apache-2.0
import AppKit
import UniformTypeIdentifiers

let sfsimHome: String = {
    if let h = Bundle.main.object(forInfoDictionaryKey: "SFSimHome") as? String { return h }
    return ProcessInfo.processInfo.environment["SFSIM_HOME"] ?? (NSHomeDirectory() + "/SFOSSimulatorMac")
}()
let sfsim = sfsimHome + "/sfsim"
let sockDir = "/tmp/sfsim-\(getuid())"
let vncSocket = sockDir + "/vnc.sock"
let orientationFile = sockDir + "/orientation"
let screenFile = sockDir + "/screen"          // "720 1600": the phone's pixels, written by sfsim start
let deviceFile = sfsimHome + "/work/vm/device" // c2, c or phone (sfsim device)
let orientationNames = ["portrait", "landscape", "portrait-inverted", "landscape-inverted"]

// MARK: - running sfsim

final class Job {
    let process = Process()
    private let pipe = Pipe()
    var onOutput: ((String) -> Void)?

    init(_ args: [String]) {
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [sfsim] + args
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        process.environment = env
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            guard !d.isEmpty, let s = String(data: d, encoding: .utf8) else { return }
            DispatchQueue.main.async { self?.onOutput?(s) }
        }
    }

    @discardableResult
    func run(done: ((Int32) -> Void)? = nil) -> Job {
        process.terminationHandler = { p in
            DispatchQueue.main.async { done?(p.terminationStatus) }
        }
        try? process.run()
        return self
    }

    static func quick(_ args: [String], done: ((Int32, String) -> Void)? = nil) {
        var out = ""
        let j = Job(args)
        j.onOutput = { out += $0 }
        j.run { st in DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { done?(st, out) } }
    }
}

// MARK: - console window (Run output, app log)

final class Console: NSWindowController {
    private let text = NSTextView()

    init(title: String) {
        let w = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 620, height: 380),
                        styleMask: [.titled, .closable, .resizable, .utilityWindow], backing: .buffered, defer: false)
        w.title = title
        w.isFloatingPanel = false
        let scroll = NSScrollView(frame: w.contentView!.bounds)
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        text.frame = scroll.bounds
        text.autoresizingMask = [.width]
        text.isEditable = false
        text.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        text.textContainerInset = NSSize(width: 6, height: 6)
        scroll.documentView = text
        w.contentView = scroll
        super.init(window: w)
    }
    required init?(coder: NSCoder) { fatalError() }

    func clear() { text.string = "" }
    func append(_ s: String) {
        let clean = s.replacingOccurrences(of: "\u{1b}\\[[0-9;]*m", with: "", options: .regularExpression)
        text.textStorage?.append(NSAttributedString(string: clean, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular), .foregroundColor: NSColor.textColor]))
        text.scrollToEndOfDocument(nil)
    }
}

// MARK: - the screen

final class ScreenView: NSView {
    var client: VNCClient?
    var orientation = 0 { didSet { layoutImage() } }
    private let imageLayer = CALayer()
    private var buttons: UInt8 = 0
    private var keysDown: [UInt16: UInt32] = [:]
    private var mods: NSEvent.ModifierFlags = []
    var onDropFiles: (([URL]) -> Void)?
    var onCopy: (() -> Void)?
    var onPaste: (() -> Void)?

    // Edit > Copy / Paste while the phone has focus: between the Mac and the phone's clipboard
    @objc func copy(_ sender: Any?) { onCopy?() }
    @objc func paste(_ sender: Any?) { onPaste?() }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        imageLayer.contentsGravity = .resize
        imageLayer.magnificationFilter = .linear
        imageLayer.minificationFilter = .trilinear
        layer?.addSublayer(imageLayer)
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var isFlipped: Bool { false }

    override func layout() { super.layout(); layoutImage() }

    private func layoutImage() {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let b = bounds
        let landscape = orientation % 2 == 1
        imageLayer.bounds = CGRect(x: 0, y: 0, width: landscape ? b.height : b.width, height: landscape ? b.width : b.height)
        imageLayer.position = CGPoint(x: b.midX, y: b.midY)
        // the phone turned counter-clockwise (landscape) shows its screen turned counter-clockwise
        let angle: CGFloat = [0, .pi / 2, .pi, -.pi / 2][orientation]
        imageLayer.setAffineTransform(CGAffineTransform(rotationAngle: angle))
        CATransaction.commit()
    }

    func refresh() {
        guard let img = client?.snapshot() else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        imageLayer.contents = img
        CATransaction.commit()
    }

    /// view point -> framebuffer pixel
    private func fbPoint(_ e: NSEvent) -> (Int, Int)? {
        guard let c = client, c.width > 0 else { return nil }
        let p = convert(e.locationInWindow, from: nil)
        let u = max(0, min(1, p.x / bounds.width)), v = max(0, min(1, 1 - p.y / bounds.height)) // top-left origin
        var x = u, y = v
        switch orientation {
        case 1: x = 1 - v; y = u
        case 2: x = 1 - u; y = 1 - v
        case 3: x = v; y = 1 - u
        default: break
        }
        return (Int(x * CGFloat(c.width - 1)), Int(y * CGFloat(c.height - 1)))
    }

    override func mouseDown(with e: NSEvent) { buttons = 1; if let (x, y) = fbPoint(e) { client?.pointer(x: x, y: y, buttons: 1) } }
    override func mouseDragged(with e: NSEvent) { if let (x, y) = fbPoint(e) { client?.pointer(x: x, y: y, buttons: buttons) } }
    override func mouseUp(with e: NSEvent) { buttons = 0; if let (x, y) = fbPoint(e) { client?.pointer(x: x, y: y, buttons: 0) } }
    override func scrollWheel(with e: NSEvent) {} // a phone has no scroll wheel: drag instead

    // keyboard: printable characters go as their keysym, special keys by key code
    private static let special: [UInt16: UInt32] = [
        36: 0xff0d, 76: 0xff0d, 48: 0xff09, 51: 0xff08, 53: 0xff1b, 117: 0xffff,
        123: 0xff51, 124: 0xff53, 125: 0xff54, 126: 0xff52, 115: 0xff50, 119: 0xff57, 116: 0xff55, 121: 0xff56,
    ]

    override func keyDown(with e: NSEvent) {
        if e.modifierFlags.contains(.command) { super.keyDown(with: e); return }
        var sym: UInt32? = ScreenView.special[e.keyCode]
        if sym == nil, let ch = e.charactersIgnoringModifiers?.unicodeScalars.first, ch.value >= 0x20 {
            // with Shift held the guest applies it itself, so send the unshifted key
            let base = e.modifierFlags.contains(.shift) ? (e.characters?.unicodeScalars.first ?? ch) : ch
            sym = base.value < 0x100 ? base.value : 0x0100_0000 | base.value
        }
        guard let s = sym else { return }
        keysDown[e.keyCode] = s
        client?.key(s, down: true)
    }

    override func keyUp(with e: NSEvent) {
        if let s = keysDown.removeValue(forKey: e.keyCode) { client?.key(s, down: false) }
    }

    override func flagsChanged(with e: NSEvent) {
        let pairs: [(NSEvent.ModifierFlags, UInt32)] = [(.shift, 0xffe1), (.control, 0xffe3), (.option, 0xffe9)]
        for (flag, sym) in pairs where e.modifierFlags.contains(flag) != mods.contains(flag) {
            client?.key(sym, down: e.modifierFlags.contains(flag))
        }
        mods = e.modifierFlags
    }

    // drag an .rpm onto the phone to install it
    override func draggingEntered(_ s: NSDraggingInfo) -> NSDragOperation { .copy }
    override func performDragOperation(_ s: NSDraggingInfo) -> Bool {
        let urls = (s.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL]) ?? []
        onDropFiles?(urls)
        return !urls.isEmpty
    }
}

// MARK: - main window

final class SimWindow: NSWindowController, NSWindowDelegate, NSToolbarDelegate {
    let screen = ScreenView(frame: NSRect(x: 0, y: 0, width: 360, height: 640))
    private let overlay = NSVisualEffectView()
    private let overlayLabel = NSTextField(labelWithString: "")
    private let spinner = NSProgressIndicator()
    private let toastBox = NSView()
    private let toastLabel = NSTextField(wrappingLabelWithString: "")
    private var toastGen = 0
    private var client: VNCClient?
    private var frameScheduled = false
    /// the phone's screen in pixels (from QEMU's framebuffer)
    var phoneSize: NSSize = {
        let parts = ((try? String(contentsOfFile: screenFile, encoding: .utf8)) ?? "").split(separator: " ").compactMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return parts.count == 2 ? NSSize(width: parts[0], height: parts[1]) : NSSize(width: 720, height: 1600)
    }()
    /// 1.0 = one phone pixel per Retina pixel
    var scale: CGFloat = 1.0
    var orientation = 0

    init() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 640),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        w.title = "Sailfish Simulator"
        w.titleVisibility = .hidden   // the phone is narrow: leave the title bar to the buttons
        w.tabbingMode = .disallowed
        w.backgroundColor = .black
        super.init(window: w)
        fixingShape = true   // the window is not the phone's shape until applySize below
        w.delegate = self
        let container = NSView(frame: w.contentView!.bounds)
        container.autoresizingMask = [.width, .height]
        screen.frame = container.bounds
        screen.autoresizingMask = [.width, .height]
        container.addSubview(screen)
        overlay.frame = container.bounds
        overlay.autoresizingMask = [.width, .height]
        overlay.material = .hudWindow
        overlay.blendingMode = .withinWindow
        spinner.style = .spinning
        spinner.controlSize = .regular
        spinner.translatesAutoresizingMaskIntoConstraints = false
        overlayLabel.translatesAutoresizingMaskIntoConstraints = false
        overlayLabel.alignment = .center
        overlayLabel.textColor = .white
        overlayLabel.font = .systemFont(ofSize: 14, weight: .medium)
        overlayLabel.maximumNumberOfLines = 4
        overlay.addSubview(spinner); overlay.addSubview(overlayLabel)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: overlay.centerYAnchor, constant: -16),
            overlayLabel.topAnchor.constraint(equalTo: spinner.bottomAnchor, constant: 12),
            overlayLabel.leadingAnchor.constraint(equalTo: overlay.leadingAnchor, constant: 20),
            overlayLabel.trailingAnchor.constraint(equalTo: overlay.trailingAnchor, constant: -20),
        ])
        container.addSubview(overlay)
        toastBox.translatesAutoresizingMaskIntoConstraints = false
        toastBox.wantsLayer = true
        toastBox.layer?.backgroundColor = NSColor(white: 0.08, alpha: 0.85).cgColor
        toastBox.layer?.cornerRadius = 9
        toastBox.isHidden = true
        toastLabel.translatesAutoresizingMaskIntoConstraints = false
        toastLabel.textColor = .white
        toastLabel.font = .systemFont(ofSize: 12, weight: .medium)
        toastLabel.alignment = .center
        toastLabel.maximumNumberOfLines = 4
        toastBox.addSubview(toastLabel)
        container.addSubview(toastBox)
        NSLayoutConstraint.activate([
            toastBox.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            toastBox.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -24),
            toastBox.widthAnchor.constraint(lessThanOrEqualTo: container.widthAnchor, constant: -24),
            toastLabel.topAnchor.constraint(equalTo: toastBox.topAnchor, constant: 7),
            toastLabel.bottomAnchor.constraint(equalTo: toastBox.bottomAnchor, constant: -7),
            toastLabel.leadingAnchor.constraint(equalTo: toastBox.leadingAnchor, constant: 12),
            toastLabel.trailingAnchor.constraint(equalTo: toastBox.trailingAnchor, constant: -12),
        ])
        w.contentView = container
        w.initialFirstResponder = screen   // keys, Cmd+C and Cmd+V go to the phone from the start
        let tb = NSToolbar(identifier: "sim")
        tb.delegate = self
        tb.displayMode = .iconOnly
        w.toolbar = tb
        w.toolbarStyle = .unifiedCompact
        scale = fitScale()
        applySize()
        w.center()
        fixingShape = false
    }
    required init?(coder: NSCoder) { fatalError() }

    /// a short message over the bottom of the phone, gone after a few seconds
    func flash(_ text: String) {
        toastLabel.stringValue = text
        toastBox.alphaValue = 1
        toastBox.isHidden = false
        toastGen += 1
        let g = toastGen
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, self.toastGen == g else { return }
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.3; self.toastBox.animator().alphaValue = 0 }) {
                if self.toastGen == g { self.toastBox.isHidden = true }
            }
        }
    }

    func showOverlay(_ text: String?, busy: Bool = true) {
        overlay.isHidden = text == nil
        overlayLabel.stringValue = text ?? ""
        if busy { spinner.startAnimation(nil); spinner.isHidden = false } else { spinner.stopAnimation(nil); spinner.isHidden = true }
    }

    /// the window content at 100%: half the phone's pixels in points (1:1 on Retina)
    func baseSize() -> NSSize {
        let w = phoneSize.width / 2, h = phoneSize.height / 2
        return orientation % 2 == 1 ? NSSize(width: h, height: w) : NSSize(width: w, height: h)
    }

    /// the largest scale (up to 100%) at which the window fits on the screen, upright
    func fitScale() -> CGFloat {
        guard let scr = window?.screen ?? NSScreen.main else { return 1 }
        var avail = scr.visibleFrame.height
        // with an auto-hiding menu bar the visible frame includes the menu bar and notch
        avail = min(avail, scr.frame.height - max(scr.safeAreaInsets.top, 30))
        // title bar + toolbar
        let chrome = window.map { $0.frameRect(forContentRect: NSRect(x: 0, y: 0, width: 100, height: 100)).height - 100 } ?? 52
        let w = phoneSize.width / 2, h = phoneSize.height / 2
        return min(1, (avail - chrome - 16) / h, (scr.visibleFrame.width - 40) / w)
    }

    /// macOS shrinks a window that is taller than the screen; keep the phone's shape anyway
    private var fixingShape = false
    func windowDidResize(_ notification: Notification) {
        guard let w = window, !w.inLiveResize, !fixingShape else { return }
        let c = w.contentRect(forFrameRect: w.frame), b = baseSize()
        guard c.height > 0, abs(c.width / c.height - b.width / b.height) > 0.01 else { return }
        fixingShape = true
        scale = min(c.width / b.width, c.height / b.height)
        applySize(animate: false)
        fixingShape = false
    }

    /// The phone's screen size changed (another device profile): resize to fit.
    func setPhoneSize(_ size: NSSize) {
        guard size.width > 0, size != phoneSize else { return }
        phoneSize = size
        scale = fitScale()
        applySize()
    }

    // Window size follows the phone: half its pixels in points at 100% (1:1 pixels on Retina)
    func applySize(animate: Bool = true) {
        guard let w = window else { return }
        let b = baseSize()
        let size = NSSize(width: (b.width * scale).rounded(), height: (b.height * scale).rounded())
        w.contentAspectRatio = size
        var f = w.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        let old = w.frame
        f.origin = NSPoint(x: old.midX - f.width / 2, y: old.maxY - f.height)
        w.setFrame(f, display: true, animate: animate && w.isVisible)
        screen.orientation = orientation
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        guard let w = window else { return }
        let c = w.contentRect(forFrameRect: w.frame)
        scale = c.width / baseSize().width
    }

    func setOrientation(_ o: Int) {
        guard o != orientation else { return }
        orientation = o
        applySize()
    }

    // MARK: VNC connection

    func connect(retry: Bool, done: @escaping (Bool) -> Void) {
        let c = VNCClient(path: vncSocket)
        do {
            try c.connect()
        } catch {
            if retry { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.connect(retry: true, done: done) } }
            else { done(false) }
            return
        }
        client?.disconnect()
        client = c
        screen.client = c
        setPhoneSize(NSSize(width: c.width, height: c.height))
        c.onResize = { [weak self] w, h in DispatchQueue.main.async { self?.setPhoneSize(NSSize(width: w, height: h)) } }
        c.onFrame = { [weak self] in
            guard let self else { return }
            DispatchQueue.main.async {
                guard !self.frameScheduled else { return }
                self.frameScheduled = true
                // coalesce to the display's pace
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.012) { self.frameScheduled = false; self.screen.refresh() }
            }
        }
        c.onDisconnect = { [weak self] in
            DispatchQueue.main.async {
                self?.client = nil
                self?.screen.client = nil
                (NSApp.delegate as? AppDelegate)?.simulatorStopped()
            }
        }
        done(true)
    }

    func disconnect() { client?.disconnect(); client = nil }

    // MARK: toolbar

    private let items: [(String, String, String, Selector)] = [
        ("run", "play.fill", "Run Project", #selector(AppDelegate.runProject(_:))),
        ("home", "house", "Home", #selector(AppDelegate.home(_:))),
        ("close", "xmark.square", "Close App", #selector(AppDelegate.closeApp(_:))),
        ("rotL", "rotate.left", "Rotate Left", #selector(AppDelegate.rotateLeft(_:))),
        ("rotR", "rotate.right", "Rotate Right", #selector(AppDelegate.rotateRight(_:))),
        ("shot", "camera", "Screenshot", #selector(AppDelegate.screenshot(_:))),
    ]

    func toolbarAllowedItemIdentifiers(_ t: NSToolbar) -> [NSToolbarItem.Identifier] { items.map { .init($0.0) } + [.flexibleSpace] }
    func toolbarDefaultItemIdentifiers(_ t: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, .init("run"), .init("home"), .init("close"), .init("rotL"), .init("rotR"), .init("shot")]
    }
    func toolbar(_ t: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar: Bool) -> NSToolbarItem? {
        guard let spec = items.first(where: { $0.0 == id.rawValue }) else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        item.label = spec.2
        item.toolTip = spec.2
        item.image = NSImage(systemSymbolName: spec.1, accessibilityDescription: spec.2)
        item.action = spec.3
        item.isBordered = true
        return item
    }

    func windowWillClose(_ notification: Notification) { NSApp.terminate(nil) }
}

// MARK: - app

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    var win: SimWindow!
    var console: Console?
    var recorder: ScreenRecorder?
    var startedHere = false
    var stopped = false   // the phone is off and the window says so
    var lastProject: URL? {
        get { UserDefaults.standard.url(forKey: "lastProject") }
        set { UserDefaults.standard.set(newValue, forKey: "lastProject") }
    }
    private var orientationTimer: Timer?

    func applicationDidFinishLaunching(_ n: Notification) {
        buildMenu()
        win = SimWindow()
        win.screen.onDropFiles = { [weak self] urls in self?.install(urls) }
        win.screen.onCopy = { [weak self] in self?.copyFromPhone() }
        win.screen.onPaste = { [weak self] in self?.pasteToPhone() }
        win.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        boot()
        orientationTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in self?.syncOrientation() }
    }

    func boot() {
        stopped = false
        win.showOverlay("Connecting…")
        win.connect(retry: false) { [weak self] ok in
            guard let self else { return }
            if ok { self.win.showOverlay(nil); return }
            // not running yet: boot it headless; this window is its screen
            self.startedHere = true
            self.win.showOverlay("Starting Sailfish OS…")
            let job = Job(["start", "--headless"])
            var log = ""
            job.onOutput = { log += $0 }
            job.run { st in
                if st == 0 {
                    self.win.connect(retry: true) { _ in self.win.showOverlay(nil) }
                } else {
                    self.win.showOverlay("Could not start the simulator.\n" + log.suffix(300), busy: false)
                }
            }
        }
    }

    func simulatorStopped() {
        stopped = true
        stopRecording()
        win.showOverlay("The simulator stopped.\nDevice > Start to boot it again.", busy: false)
    }

    // `sfsim start` and a click on the Dock icon reopen the app: boot the phone if it is off
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if stopped { boot() }
        return true
    }

    func syncOrientation() {
        guard let s = try? String(contentsOfFile: orientationFile, encoding: .utf8) else { return }
        if let i = orientationNames.firstIndex(of: s.trimmingCharacters(in: .whitespacesAndNewlines)) { win.setOrientation(i) }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if recorder != nil {   // save the recording first, then quit as usual
            stopRecording { NSApp.terminate(nil) }
            return .terminateCancel
        }
        guard startedHere else { win.disconnect(); return .terminateNow }
        // stop saves the phone, so the next launch resumes it in a couple of seconds
        win.showOverlay("Saving…")
        win.disconnect()
        Job(["stop"]).run { _ in NSApp.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    // MARK: actions

    func sfsimAction(_ args: [String]) { Job.quick(args) }

    @objc func home(_ s: Any?) { sfsimAction(["gesture", "home"]) }
    @objc func closeApp(_ s: Any?) { sfsimAction(["gesture", "close-app"]) }
    @objc func unlock(_ s: Any?) { sfsimAction(["gesture", "unlock"]) }
    @objc func toggleKeyboard(_ s: Any?) { sfsimAction(["keyboard"]) }
    @objc func rotateLeft(_ s: Any?) { sfsimAction(["rotate", "left"]) }
    @objc func rotateRight(_ s: Any?) { sfsimAction(["rotate", "right"]) }
    /// the last line sfsim printed, without "sfsim: " and colours
    func lastLine(_ out: String) -> String {
        let lines = out.replacingOccurrences(of: "\u{1b}\\[[0-9;]*m", with: "", options: .regularExpression)
            .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let l = lines.last ?? ""
        return l.hasPrefix("sfsim: ") ? String(l.dropFirst(7)) : l
    }

    /// Cmd+C: copy the selection in the phone's app, then bring the phone's clipboard to the Mac
    func copyFromPhone() {
        Job.quick(["key", "ctrl+c"]) { _, _ in
            Job.quick(["copy"]) { st, out in
                self.win.flash(st == 0 ? "Copied to the Mac clipboard" : self.lastLine(out))
            }
        }
    }

    /// Cmd+V: the Mac clipboard onto the phone's clipboard, pasted into the focused field
    func pasteToPhone() {
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
            win.flash("The Mac clipboard has no text"); return
        }
        Job.quick(["paste", text]) { st, out in
            self.win.flash(st == 0 ? "Pasted \(text.count) characters" : self.lastLine(out))
        }
    }

    static let places: [(String, String)] = [
        ("London", "london"), ("Helsinki", "helsinki"), ("Tampere", "tampere"), ("Berlin", "berlin"),
        ("Paris", "paris"), ("New York", "new-york"), ("San Francisco", "san-francisco"), ("Tokyo", "tokyo"),
    ]
    static let screens: [(String, String)] = [
        ("Jolla C2 (720x1600)", "c2"), ("Jolla C (720x1280)", "c"), ("Jolla Phone 2026 (approximate, slower)", "phone"),
    ]

    @objc func setLocation(_ s: NSMenuItem) {
        guard let place = s.representedObject as? String else { return }
        Job.quick(["location", place]) { st, out in self.win.flash(st == 0 ? "Location: \(s.title)" : self.lastLine(out)) }
    }

    @objc func customLocation(_ s: Any?) {
        let a = NSAlert()
        a.messageText = "Set the phone's location"
        a.informativeText = "Latitude and longitude in degrees, for example 60.1699, 24.9384. Apps see it as a GPS fix."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.placeholderString = "60.1699, 24.9384"
        a.accessoryView = field
        a.addButton(withTitle: "Set"); a.addButton(withTitle: "Cancel")
        a.window.initialFirstResponder = field
        guard a.runModal() == .alertFirstButtonReturn else { return }
        let nums = field.stringValue.split(whereSeparator: { $0 == "," || $0 == " " }).compactMap { Double($0) }
        guard nums.count >= 2, abs(nums[0]) <= 90, abs(nums[1]) <= 180 else { win.flash("Expected latitude, longitude"); return }
        Job.quick(["location"] + nums.prefix(3).map { String($0) }) { st, out in
            self.win.flash(st == 0 ? "Location: \(nums[0]), \(nums[1])" : self.lastLine(out))
        }
    }

    func currentDevice() -> String {
        ((try? String(contentsOfFile: deviceFile, encoding: .utf8)) ?? "c2").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @objc func setScreen(_ s: NSMenuItem) {
        guard let dev = s.representedObject as? String, dev != currentDevice() else { return }
        win.showOverlay("Switching to \(s.title)…")
        win.disconnect()
        Job.quick(["device", dev]) { _, _ in Job(["stop", "--shutdown"]).run { _ in self.boot() } }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(recordScreen(_:)) {
            item.title = recorder == nil ? "Record Screen" : "Stop Recording"
        }
        if item.action == #selector(setScreen(_:)) {
            item.state = (item.representedObject as? String) == currentDevice() ? .on : .off
        }
        return true
    }

    @objc func zoomIn(_ s: Any?) { win.scale = min(2.5, win.scale + 0.25); win.applySize() }
    @objc func zoomOut(_ s: Any?) { win.scale = max(0.5, win.scale - 0.25); win.applySize() }
    @objc func actualSize(_ s: Any?) { win.scale = 1; win.applySize() }

    @objc func screenshot(_ s: Any?) {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let path = NSHomeDirectory() + "/Desktop/Sailfish Screenshot \(f.string(from: Date())).png"
        let rot = [0, 270, 180, 90][win.orientation]
        Job.quick(["shot", path]) { st, _ in
            guard st == 0 else { return }
            if rot != 0 {
                let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
                p.arguments = ["-r", String(rot), path]; p.standardOutput = FileHandle.nullDevice
                try? p.run(); p.waitUntilExit()
            }
            NSSound(named: "Grab")?.play()
        }
    }

    /// File > Record Screen: the phone's screen to a .mov on the Desktop, until chosen again
    @objc func recordScreen(_ s: Any?) {
        if recorder != nil { stopRecording(); return }
        guard let c = win.screen.client else { NSSound.beep(); return }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let url = URL(fileURLWithPath: NSHomeDirectory() + "/Desktop/Sailfish Recording \(f.string(from: Date())).mov")
        do {
            let r = try ScreenRecorder(client: c, url: url, rotation: [0, 270, 180, 90][win.orientation])
            r.start()
            recorder = r
            win.window?.title = "Sailfish Simulator (recording)"
        } catch {
            let a = NSAlert(); a.messageText = "Could not start recording"; a.informativeText = error.localizedDescription; a.runModal()
        }
    }

    func stopRecording(then: (() -> Void)? = nil) {
        guard let r = recorder else { then?(); return }
        recorder = nil
        win.window?.title = "Sailfish Simulator"
        r.finish { err in
            if let err {
                let a = NSAlert(); a.messageText = "Could not save the recording"; a.informativeText = err.localizedDescription; a.runModal()
            } else {
                NSWorkspace.shared.activateFileViewerSelecting([r.url])
            }
            then?()
        }
    }

    func showConsole(_ title: String) -> Console {
        let c = console ?? Console(title: title)
        console = c
        c.window?.title = title
        c.clear()
        if let w = c.window, let main = win.window, !w.isVisible {
            w.setFrameTopLeftPoint(NSPoint(x: main.frame.maxX + 12, y: main.frame.maxY))
        }
        c.showWindow(nil)
        return c
    }

    func run(project: URL) {
        lastProject = project
        let c = showConsole("Run: " + project.lastPathComponent)
        let job = Job(["run", project.path])
        job.onOutput = { c.append($0) }
        job.run { st in c.append(st == 0 ? "\nrunning\n" : "\nfailed (exit \(st))\n") }
    }

    /// The project last run from anywhere (Terminal, an AI tool, this app)
    func currentProject() -> URL? {
        if let t = try? String(contentsOfFile: sockDir + "/last-project", encoding: .utf8) {
            let p = URL(fileURLWithPath: t.trimmingCharacters(in: .whitespacesAndNewlines))
            if FileManager.default.fileExists(atPath: p.path + "/rpm") { return p }
        }
        if let p = lastProject, FileManager.default.fileExists(atPath: p.path + "/rpm") { return p }
        return nil
    }

    @objc func runProject(_ s: Any?) {
        if let p = currentProject() { run(project: p) } else { openProject(s) }
    }

    @objc func openProject(_ s: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.message = "Choose a Sailfish app project (a folder with an rpm/ folder inside)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        run(project: url)
    }

    @objc func appLog(_ s: Any?) {
        guard let p = currentProject() else { return }
        let c = showConsole("Log: " + p.lastPathComponent)
        let job = Job(["logs", "-f", p.path])
        job.onOutput = { c.append($0) }
        job.run()
    }

    @objc func installApp(_ s: Any?) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "rpm") ?? .data]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        install(panel.urls)
    }

    func install(_ urls: [URL]) {
        let rpms = urls.filter { $0.pathExtension == "rpm" }
        let dirs = urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
        if let d = dirs.first, FileManager.default.fileExists(atPath: d.path + "/rpm") { run(project: d); return }
        guard !rpms.isEmpty else { return }
        let c = showConsole("Install")
        let job = Job(["deploy"] + rpms.map { $0.path })
        job.onOutput = { c.append($0) }
        job.run { st in c.append(st == 0 ? "\ninstalled: find it in the app grid\n" : "\nfailed (exit \(st))\n") }
    }

    @objc func startSim(_ s: Any?) { boot() }
    @objc func restartSim(_ s: Any?) {
        win.showOverlay("Restarting…")
        win.disconnect()
        Job(["stop", "--shutdown"]).run { _ in self.boot() }
    }
    @objc func eraseSim(_ s: Any?) {
        let a = NSAlert()
        a.messageText = "Erase all content and settings?"
        a.informativeText = "Installed apps and data are removed and the simulator starts from the clean image."
        a.addButton(withTitle: "Erase"); a.addButton(withTitle: "Cancel")
        guard a.runModal() == .alertFirstButtonReturn else { return }
        win.showOverlay("Erasing…")
        win.disconnect()
        Job(["stop", "--shutdown"]).run { _ in Job(["reset"]).run { _ in self.boot() } }
    }
    @objc func openGuide(_ s: Any?) { NSWorkspace.shared.open(URL(fileURLWithPath: sfsimHome + "/docs/GUIDE.md")) }
    @objc func openTerminalHelp(_ s: Any?) {
        let c = showConsole("sfsim help")
        let j = Job(["help"]); j.onOutput = { c.append($0) }; j.run()
    }

    // MARK: menus

    func buildMenu() {
        let main = NSMenu()
        func menu(_ title: String, _ items: [NSMenuItem]) {
            let m = NSMenu(title: title); items.forEach { m.addItem($0) }
            let top = NSMenuItem(); top.submenu = m; main.addItem(top)
        }
        func item(_ t: String, _ a: Selector?, _ k: String = "", _ mods: NSEvent.ModifierFlags = [.command]) -> NSMenuItem {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: k); i.keyEquivalentModifierMask = mods; return i
        }
        let arrowL = String(Character(UnicodeScalar(NSLeftArrowFunctionKey)!))
        let arrowR = String(Character(UnicodeScalar(NSRightArrowFunctionKey)!))
        menu("Sailfish Simulator", [
            item("About Sailfish Simulator", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            item("Hide Sailfish Simulator", #selector(NSApplication.hide(_:)), "h"),
            item("Quit Sailfish Simulator", #selector(NSApplication.terminate(_:)), "q"),
        ])
        menu("File", [
            item("Run Project", #selector(runProject(_:)), "r"),
            item("Open Project…", #selector(openProject(_:)), "o"),
            item("Install App (RPM)…", #selector(installApp(_:)), "i"),
            .separator(),
            item("App Log", #selector(appLog(_:)), "l", [.command, .shift]),
            item("Save Screenshot", #selector(screenshot(_:)), "s"),
            item("Record Screen", #selector(recordScreen(_:)), "r", [.command, .shift]),
            .separator(),
            item("Close Window", #selector(NSWindow.performClose(_:)), "w"),
        ])
        menu("Edit", [
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            item("Select All", #selector(NSText.selectAll(_:)), "a"),
        ])
        func sub(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
            let m = NSMenu(title: title); items.forEach { m.addItem($0) }
            let i = NSMenuItem(title: title, action: nil, keyEquivalent: ""); i.submenu = m; return i
        }
        let places = AppDelegate.places.map { p -> NSMenuItem in let i = item(p.0, #selector(setLocation(_:))); i.representedObject = p.1; return i }
        let screens = AppDelegate.screens.map { p -> NSMenuItem in let i = item(p.0, #selector(setScreen(_:))); i.representedObject = p.1; return i }
        menu("Device", [
            item("Home", #selector(home(_:)), "h", [.command, .shift]),
            item("Close App", #selector(closeApp(_:)), "w", [.command, .shift]),
            item("Unlock", #selector(unlock(_:)), "u", [.command, .shift]),
            item("Toggle On-Screen Keyboard", #selector(toggleKeyboard(_:)), "k"),
            .separator(),
            item("Rotate Left", #selector(rotateLeft(_:)), arrowL),
            item("Rotate Right", #selector(rotateRight(_:)), arrowR),
            .separator(),
            sub("Location", places + [.separator(), item("Custom Location…", #selector(customLocation(_:)))]),
            sub("Screen", screens),
            .separator(),
            item("Start", #selector(startSim(_:))),
            item("Restart", #selector(restartSim(_:))),
            item("Erase All Content and Settings…", #selector(eraseSim(_:))),
        ])
        menu("View", [
            item("Actual Size", #selector(actualSize(_:)), "0"),
            item("Zoom In", #selector(zoomIn(_:)), "+"),
            item("Zoom Out", #selector(zoomOut(_:)), "-"),
        ])
        menu("Help", [
            item("Guide", #selector(openGuide(_:))),
            item("sfsim Commands", #selector(openTerminalHelp(_:))),
        ])
        NSApp.mainMenu = main
    }
}

if CommandLine.arguments.contains("--record") { recordFromCommandLine(CommandLine.arguments) }
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
