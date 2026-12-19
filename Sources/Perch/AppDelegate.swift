import AppKit
import Carbon.HIToolbox
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = ShelfStore()
    private let watcher = DragWatcher()
    private let inbox = PromiseInbox()
    private lazy var shelf = IslandController(store: store, inbox: inbox)
    private var statusItem: NSStatusItem!
    private var hotKey: HotKey?
    private var demoBackdrop: DemoBackdrop?

    private static let toggleCombo = KeyCombo(
        keyCode: UInt32(kVK_ANSI_P), carbonModifiers: UInt32(controlKey | optionKey), label: "P"
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        inbox.purge()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        updateStatusIcon()

        shelf.isDragInProgress = { [weak self] in self?.watcher.isDragging ?? false }
        store.onChange = { [weak self] in
            self?.shelf.storeDidChange()
            self?.updateStatusIcon()
        }

        watcher.onFileDragBegan = { [weak self] in self?.shelf.expand() }
        watcher.onDragEnded = { [weak self] in self?.shelf.scheduleSettle(after: 0.5) }
        watcher.start()

        hotKey = HotKey(Self.toggleCombo) { [weak self] in self?.shelf.toggle() }

        if let index = CommandLine.arguments.firstIndex(of: "--add") {
            store.add(CommandLine.arguments[(index + 1)...].map { URL(fileURLWithPath: $0) })
        }
        if CommandLine.arguments.contains("--show") { shelf.expand() }
        if let index = CommandLine.arguments.firstIndex(of: "--demo") {
            runDemo(files: CommandLine.arguments[(index + 1)...].map { URL(fileURLWithPath: $0) })
        }
    }

    /// Plays a fixed open, drop, shrink, reopen sequence over a plain backdrop, for recording the README demo.
    private func runDemo(files: [URL]) {
        guard let screen = NSScreen.main else { return }
        let level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 2)
        // `--demo-size 640x400` (given before `--demo`) changes the backdrop from the default 720x240.
        var size = CGSize(width: 720, height: 240)
        if let index = CommandLine.arguments.firstIndex(of: "--demo-size"), index + 1 < CommandLine.arguments.count {
            let parts = CommandLine.arguments[index + 1].split(separator: "x").compactMap { Double($0) }
            if parts.count == 2 { size = CGSize(width: parts[0], height: parts[1]) }
        }
        demoBackdrop = DemoBackdrop(screen: screen, size: size, below: level)
        let steps: [(TimeInterval, () -> Void)] = [
            (2.5, { [weak self] in self?.shelf.expand(on: screen) }),
            (3.9, { [weak self] in self?.store.add(files) }),
            (5.6, { [weak self] in self?.shelf.settle() }),
            (7.2, { [weak self] in self?.shelf.expand(on: screen) }),
            (9.0, { [weak self] in self?.shelf.settle() }),
            (11.5, { NSApp.terminate(nil) }),
        ]
        for (delay, step) in steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: step)
        }
    }

    private func updateStatusIcon() {
        let name = store.items.isEmpty ? "tray" : "tray.full"
        statusItem.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: "Perch")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let count = store.items.count
        let summary = count == 0 ? "Shelf is empty" : (count == 1 ? "1 file on the shelf" : "\(count) files on the shelf")
        menu.addItem(withTitle: summary, action: nil, keyEquivalent: "")
        menu.addItem(.separator())

        let toggle = NSMenuItem(
            title: shelf.state == .expanded ? "Hide Shelf" : "Show Shelf", action: #selector(toggleShelf), keyEquivalent: "p"
        )
        toggle.keyEquivalentModifierMask = [.control, .option]
        toggle.target = self
        menu.addItem(toggle)

        let clear = NSMenuItem(title: "Clear Shelf", action: count == 0 ? nil : #selector(clearShelf), keyEquivalent: "")
        clear.target = self
        menu.addItem(clear)

        menu.addItem(.separator())
        let login = NSMenuItem(title: "Start at Login", action: #selector(toggleStartAtLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Perch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func toggleShelf() {
        shelf.toggle()
    }

    @objc private func toggleStartAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Start at Login"
            alert.informativeText = "\(error.localizedDescription)\n\nPerch needs to be in the Applications folder for this to work."
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    @objc private func clearShelf() {
        store.clear()
    }
}
