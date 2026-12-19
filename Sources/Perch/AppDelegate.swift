import AppKit
import Carbon.HIToolbox

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = ShelfStore()
    private let watcher = DragWatcher()
    private lazy var shelf = IslandController(store: store)
    private var statusItem: NSStatusItem!
    private var hotKey: HotKey?
    private var cycleTimer: Timer?

    private static let toggleCombo = KeyCombo(
        keyCode: UInt32(kVK_ANSI_P), carbonModifiers: UInt32(controlKey | optionKey), label: "P"
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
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
        // Debug aid: open and close on a timer so the animation can be recorded.
        if CommandLine.arguments.contains("--cycle") {
            cycleTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in self?.shelf.toggle() }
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
        menu.addItem(withTitle: "Quit Perch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func toggleShelf() {
        shelf.toggle()
    }

    @objc private func clearShelf() {
        store.clear()
    }
}
