import AppKit
import QuickLookThumbnailing

/// A view that can drag a set of files out of the shelf into any other app.
class FileDragSourceView: NSView, NSDraggingSource {
    /// Called with the files that were dropped somewhere outside the shelf.
    var onDroppedElsewhere: (([URL]) -> Void)?

    private var mouseDownPoint: NSPoint?

    /// The files this view drags, and the image shown for each while dragging.
    func dragPayload() -> [(url: URL, image: NSImage)] { [] }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // Take clicks on the icon and label too, so the whole tile is one drag handle.
        guard let superview else { return nil }
        return frame.contains(point) && !isHidden ? self.hitTarget(at: convert(point, from: superview)) : nil
    }

    /// Subclasses with real controls inside can return them here.
    func hitTarget(at point: NSPoint) -> NSView? { self }

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = event.locationInWindow
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownPoint else { return }
        let now = event.locationInWindow
        guard hypot(now.x - start.x, now.y - start.y) > 3 else { return }
        mouseDownPoint = nil

        let payload = dragPayload()
        guard !payload.isEmpty else { return }
        let origin = convert(now, from: nil)
        let items = payload.enumerated().map { index, entry -> NSDraggingItem in
            let item = NSDraggingItem(pasteboardWriter: entry.url as NSURL)
            let offset = CGFloat(min(index, 4)) * 4
            let frame = NSRect(x: origin.x - 24 + offset, y: origin.y - 24 - offset, width: 48, height: 48)
            item.setDraggingFrame(frame, contents: entry.image)
            return item
        }
        let session = beginDraggingSession(with: items, event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
        draggedURLs = payload.map(\.url)
    }

    override func mouseUp(with event: NSEvent) {
        mouseDownPoint = nil
    }

    private var draggedURLs: [URL] = []

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .move, .link, .generic] : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        let urls = draggedURLs
        draggedURLs = []
        if operation != [] { onDroppedElsewhere?(urls) }
    }
}

/// One file on the shelf: thumbnail above, name below.
final class FileTileView: FileDragSourceView {
    let url: URL
    var onRemove: ((URL) -> Void)?

    private let imageView = NSImageView()
    private let label = NSTextField(wrappingLabelWithString: "")

    init(url: URL) {
        self.url = url
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10

        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.image = NSWorkspace.shared.icon(forFile: url.path)
        addSubview(imageView)

        label.stringValue = url.lastPathComponent
        label.font = .systemFont(ofSize: 10.5)
        label.textColor = .labelColor
        label.alignment = .center
        label.maximumNumberOfLines = 2
        label.lineBreakMode = .byTruncatingMiddle
        label.cell?.truncatesLastVisibleLine = true
        addSubview(label)

        toolTip = url.path
        loadThumbnail()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        imageView.frame = NSRect(x: (bounds.width - 52) / 2, y: 6, width: 52, height: 52)
        label.frame = NSRect(x: 4, y: 60, width: bounds.width - 8, height: 28)
    }

    override func dragPayload() -> [(url: URL, image: NSImage)] {
        [(url, imageView.image ?? NSWorkspace.shared.icon(forFile: url.path))]
    }

    var thumbnail: NSImage { imageView.image ?? NSWorkspace.shared.icon(forFile: url.path) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }

    override func mouseEntered(with event: NSEvent) {
        layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
    }

    override func mouseExited(with event: NSEvent) {
        layer?.backgroundColor = nil
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(withTitle: "Show in Finder", action: #selector(revealInFinder), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Remove from Shelf", action: #selector(removeFromShelf), keyEquivalent: "").target = self
        return menu
    }

    @objc private func revealInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @objc private func removeFromShelf() {
        onRemove?(url)
    }

    private func loadThumbnail() {
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let request = QLThumbnailGenerator.Request(
            fileAt: url, size: CGSize(width: 52, height: 52), scale: scale, representationTypes: .thumbnail
        )
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] representation, _ in
            guard let image = representation?.nsImage else { return }
            DispatchQueue.main.async { self?.imageView.image = image }
        }
    }
}

/// The strip at the top: a count that doubles as a "drag everything" handle, and a clear button.
final class ShelfHeaderView: FileDragSourceView {
    var payloadProvider: (() -> [(url: URL, image: NSImage)])?
    var onClear: (() -> Void)?

    private let label = NSTextField(labelWithString: "")
    private let clearButton = NSButton()

    override init(frame: NSRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = .secondaryLabelColor
        addSubview(label)

        clearButton.isBordered = false
        clearButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Clear shelf")
        clearButton.contentTintColor = .tertiaryLabelColor
        clearButton.target = self
        clearButton.action = #selector(clearClicked)
        clearButton.toolTip = "Clear shelf"
        addSubview(clearButton)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    func update(count: Int) {
        label.stringValue = count == 0 ? "Perch" : (count == 1 ? "1 file" : "\(count) files")
        clearButton.isHidden = count == 0
        toolTip = count > 1 ? "Drag from here to take all \(count) files" : nil
    }

    override func layout() {
        super.layout()
        label.frame = NSRect(x: 12, y: 8, width: bounds.width - 40, height: 16)
        clearButton.frame = NSRect(x: bounds.width - 26, y: 6, width: 18, height: 18)
    }

    override func hitTarget(at point: NSPoint) -> NSView? {
        !clearButton.isHidden && clearButton.frame.insetBy(dx: -4, dy: -4).contains(point) ? clearButton : self
    }

    override func dragPayload() -> [(url: URL, image: NSImage)] {
        payloadProvider?() ?? []
    }

    @objc private func clearClicked() {
        onClear?()
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// The shelf itself: accepts dropped files and lists what it holds.
final class ShelfView: NSVisualEffectView {
    private let store: ShelfStore
    private let header = ShelfHeaderView(frame: .zero)
    private let scrollView = NSScrollView()
    private let tileContainer = FlippedView()
    private let emptyIcon = NSImageView()
    private let emptyLabel = NSTextField(labelWithString: "Drop files here")
    private var tiles: [FileTileView] = []

    init(store: ShelfStore) {
        self.store = store
        super.init(frame: NSRect(origin: .zero, size: ShelfMetrics.size(itemCount: 0)))
        material = .hudWindow
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        setHighlighted(false)

        header.onClear = { [weak store] in store?.clear() }
        header.onDroppedElsewhere = { [weak store] urls in store?.remove(urls) }
        header.payloadProvider = { [weak self] in
            self?.tiles.map { ($0.url, $0.thumbnail) } ?? []
        }
        addSubview(header)

        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = tileContainer
        addSubview(scrollView)

        emptyIcon.image = NSImage(systemSymbolName: "tray.and.arrow.down", accessibilityDescription: nil)
        emptyIcon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 26, weight: .regular)
        emptyIcon.contentTintColor = .secondaryLabelColor
        addSubview(emptyIcon)

        emptyLabel.font = .systemFont(ofSize: 11)
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.alignment = .center
        addSubview(emptyLabel)

        registerForDraggedTypes([.fileURL])
        reload()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    /// Rebuilds the tiles from the store.
    func reload() {
        tiles.forEach { $0.removeFromSuperview() }
        tiles = store.items.map { url in
            let tile = FileTileView(url: url)
            tile.onDroppedElsewhere = { [weak store] urls in store?.remove(urls) }
            tile.onRemove = { [weak store] url in store?.remove([url]) }
            tileContainer.addSubview(tile)
            return tile
        }
        header.update(count: tiles.count)
        emptyIcon.isHidden = !tiles.isEmpty
        emptyLabel.isHidden = !tiles.isEmpty
        scrollView.isHidden = tiles.isEmpty
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let m = ShelfMetrics.self
        header.frame = NSRect(x: 0, y: 0, width: bounds.width, height: m.headerHeight)
        scrollView.frame = NSRect(x: 0, y: m.headerHeight, width: bounds.width, height: bounds.height - m.headerHeight)

        let step = m.tileHeight + m.gap
        tileContainer.frame = NSRect(x: 0, y: 0, width: bounds.width, height: CGFloat(tiles.count) * step + m.gap)
        for (index, tile) in tiles.enumerated() {
            tile.frame = NSRect(x: 6, y: m.gap + CGFloat(index) * step, width: bounds.width - 12, height: m.tileHeight)
        }

        let bodyMid = m.headerHeight + (bounds.height - m.headerHeight) / 2
        emptyIcon.frame = NSRect(x: (bounds.width - 40) / 2, y: bodyMid - 34, width: 40, height: 34)
        emptyLabel.frame = NSRect(x: 4, y: bodyMid + 6, width: bounds.width - 8, height: 16)
    }

    private func setHighlighted(_ highlighted: Bool) {
        layer?.borderWidth = highlighted ? 2 : 1
        layer?.borderColor = highlighted
            ? NSColor.controlAccentColor.cgColor
            : NSColor.white.withAlphaComponent(0.14).cgColor
    }

    // MARK: Drop destination

    private func accepts(_ sender: NSDraggingInfo) -> Bool {
        // Files dragged from the shelf itself are already here.
        !(sender.draggingSource is FileDragSourceView) && DragWatcher.holdsFiles(sender.draggingPasteboard)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard accepts(sender) else { return [] }
        setHighlighted(true)
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        accepts(sender) ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        setHighlighted(false)
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        setHighlighted(false)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        setHighlighted(false)
        guard accepts(sender) else { return false }
        let urls = DragWatcher.fileURLs(from: sender.draggingPasteboard)
        guard !urls.isEmpty else { return false }
        store.add(urls)
        return true
    }
}
