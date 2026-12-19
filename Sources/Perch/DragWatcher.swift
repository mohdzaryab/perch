import AppKit

/// Notices when a file drag starts or ends anywhere on the system.
///
/// Mouse events are observed with global and local monitors (no Accessibility permission needed
/// for mouse events). A drag is recognised when the drag pasteboard changes after the mouse went
/// down and it holds file URLs or file promises (what Photos and Mail drag).
final class DragWatcher {
    var onFileDragBegan: (() -> Void)?
    var onDragEnded: (() -> Void)?
    private(set) var isDragging = false

    private let pasteboard = NSPasteboard(name: .drag)
    private var monitors: [Any] = []
    private var changeCountAtMouseDown = 0
    private var inspectedThisPress = false

    func start() {
        guard monitors.isEmpty else { return }
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handle(event.type)
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handle(event.type)
            return event
        }) {
            monitors.append(local)
        }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
    }

    private func handle(_ type: NSEvent.EventType) {
        switch type {
        case .leftMouseDown:
            changeCountAtMouseDown = pasteboard.changeCount
            inspectedThisPress = false
            endDragIfNeeded()
        case .leftMouseDragged:
            guard !isDragging, !inspectedThisPress,
                  pasteboard.changeCount != changeCountAtMouseDown else { return }
            inspectedThisPress = true
            if Self.holdsFiles(pasteboard) {
                isDragging = true
                onFileDragBegan?()
            }
        case .leftMouseUp:
            endDragIfNeeded()
        default:
            break
        }
    }

    private func endDragIfNeeded() {
        guard isDragging else { return }
        isDragging = false
        onDragEnded?()
    }

    static func holdsFiles(_ pasteboard: NSPasteboard) -> Bool {
        pasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
            || pasteboard.canReadObject(forClasses: [NSFilePromiseReceiver.self], options: nil)
    }

    static func promiseReceivers(from pasteboard: NSPasteboard) -> [NSFilePromiseReceiver] {
        (pasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self], options: nil) as? [NSFilePromiseReceiver]) ?? []
    }

    static func fileURLs(from pasteboard: NSPasteboard) -> [URL] {
        let objects = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
        return (objects as? [URL]) ?? []
    }
}
