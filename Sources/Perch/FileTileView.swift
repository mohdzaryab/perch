import AppKit
import QuickLookThumbnailing

/// A view that can drag a set of files out of the shelf into any other app.
class FileDragSourceView: NSView, NSDraggingSource {
    /// Fired when any drag out of the shelf starts or finishes.
    static var onSessionBegan: (() -> Void)?
    static var onSessionEnded: (() -> Void)?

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
        Self.onSessionBegan?()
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
        Self.onSessionEnded?()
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

