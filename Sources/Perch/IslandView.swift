import AppKit

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// "3 files" beside the notch. Dragging from it takes every file at once.
final class IslandHandleView: FileDragSourceView {
    var payloadProvider: (() -> [(url: URL, image: NSImage)])?

    private let icon = NSImageView()
    private let label = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        icon.image = NSImage(systemSymbolName: "tray.full.fill", accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        icon.contentTintColor = .white
        addSubview(icon)

        label.font = .systemFont(ofSize: 12, weight: .semibold)
        label.textColor = .white
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    func update(count: Int) {
        label.stringValue = count == 0 ? "Perch" : (count == 1 ? "1 file" : "\(count) files")
        icon.image = NSImage(systemSymbolName: count == 0 ? "tray.fill" : "tray.full.fill", accessibilityDescription: nil)
        toolTip = count > 1 ? "Drag from here to take all \(count) files" : nil
    }

    override func layout() {
        super.layout()
        icon.frame = NSRect(x: 0, y: (bounds.height - 16) / 2, width: 20, height: 16)
        label.frame = NSRect(x: 24, y: (bounds.height - 16) / 2, width: bounds.width - 24, height: 16)
    }

    override func dragPayload() -> [(url: URL, image: NSImage)] {
        payloadProvider?() ?? []
    }
}

/// The dashed "drop here" target shown while the island is empty.
private final class DropHintView: NSView {
    var isHighlighted = false { didSet { needsDisplay = true } }

    private let icon = NSImageView()
    private let label = NSTextField(labelWithString: "Drop files to hold them here")

    override init(frame: NSRect) {
        super.init(frame: frame)
        icon.image = NSImage(systemSymbolName: "tray.and.arrow.down", accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 22, weight: .regular)
        icon.contentTintColor = NSColor.white.withAlphaComponent(0.7)
        addSubview(icon)
        label.font = .systemFont(ofSize: 12)
        label.textColor = NSColor.white.withAlphaComponent(0.7)
        label.alignment = .center
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        icon.frame = NSRect(x: (bounds.width - 36) / 2, y: bounds.height / 2 - 30, width: 36, height: 28)
        label.frame = NSRect(x: 8, y: bounds.height / 2 + 4, width: bounds.width - 16, height: 16)
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 14, yRadius: 14)
        if isHighlighted {
            NSColor.controlAccentColor.withAlphaComponent(0.22).setFill()
            path.fill()
        }
        path.lineWidth = 1.5
        path.setLineDash([5, 4], count: 2, phase: 0)
        (isHighlighted ? NSColor.controlAccentColor : NSColor.white.withAlphaComponent(0.28)).setStroke()
        path.stroke()
    }
}

/// The black island that hangs from the notch.
///
/// The view fills its whole window and never moves or re-lays-out during a transition. What you see
/// is a mask (`shape`) hanging from the top centre; opening and closing animate only that mask, on
/// the render server, so the motion stays smooth whatever the main thread is doing.
final class IslandView: NSView {
    var notch = NotchInfo(notchWidth: 0, topHeight: 24) { didSet { needsLayout = true } }
    var onHoverChanged: ((Bool) -> Void)?
    /// A drag reached the island while it was still compact (the watcher missed its start).
    var onDragArrived: (() -> Void)?

    private let store: ShelfStore
    private let inbox: PromiseInbox
    private var tiles: [FileTileView] = []

    enum ShapeAnimation { case none, open, close }

    private let shape = CALayer()
    private let dropGlow = CALayer()
    private(set) var shapeSize: CGSize = .zero

    /// The visible island, in this view's coordinates.
    var shapeRect: NSRect {
        NSRect(x: (bounds.width - shapeSize.width) / 2, y: 0, width: shapeSize.width, height: shapeSize.height)
    }

    // Compact: icon on the left wing, count on the right wing.
    private let compactView = FlippedView()
    private let compactIcon = NSImageView()
    private let compactCount = NSTextField(labelWithString: "")

    // Expanded: handle and clear button beside the notch, tiles below.
    private let expandedView = FlippedView()
    private let handle = IslandHandleView(frame: .zero)
    private let clearButton = NSButton()
    private let scrollView = NSScrollView()
    private let tileContainer = FlippedView()
    private let dropHint = DropHintView(frame: .zero)

    init(store: ShelfStore, inbox: PromiseInbox) {
        self.store = store
        self.inbox = inbox
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor

        // Only the bottom corners are rounded; the top is flush with the screen edge.
        shape.backgroundColor = NSColor.black.cgColor
        shape.cornerCurve = .continuous
        shape.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        shape.anchorPoint = CGPoint(x: 0.5, y: 0)
        layer?.mask = shape

        dropGlow.cornerCurve = .continuous
        dropGlow.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        dropGlow.cornerRadius = Self.expandedRadius
        dropGlow.borderColor = NSColor.controlAccentColor.cgColor
        dropGlow.borderWidth = 2
        dropGlow.isHidden = true
        dropGlow.zPosition = 10
        layer?.addSublayer(dropGlow)

        compactIcon.image = NSImage(systemSymbolName: "tray.full.fill", accessibilityDescription: nil)
        compactIcon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        compactIcon.contentTintColor = .white
        compactView.wantsLayer = true
        expandedView.wantsLayer = true
        compactView.addSubview(compactIcon)
        compactCount.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        compactCount.textColor = .white
        compactCount.alignment = .right
        compactView.addSubview(compactCount)
        addSubview(compactView)

        handle.payloadProvider = { [weak self] in self?.tiles.map { ($0.url, $0.thumbnail) } ?? [] }
        handle.onDroppedElsewhere = { [weak store] urls in store?.remove(urls) }
        expandedView.addSubview(handle)

        clearButton.isBordered = false
        clearButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Clear shelf")
        clearButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        clearButton.contentTintColor = NSColor.white.withAlphaComponent(0.55)
        clearButton.target = self
        clearButton.action = #selector(clearClicked)
        clearButton.toolTip = "Clear shelf"
        expandedView.addSubview(clearButton)

        scrollView.drawsBackground = false
        scrollView.hasHorizontalScroller = true
        scrollView.hasVerticalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = tileContainer
        expandedView.addSubview(scrollView)
        expandedView.addSubview(dropHint)
        addSubview(expandedView)

        registerForDraggedTypes(
            [.fileURL] + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }
        )
        setExpanded(false)
        reload()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    /// Rebuilds the tiles and counts from the store.
    func reload() {
        tiles.forEach { $0.removeFromSuperview() }
        tiles = store.items.map { url in
            let tile = FileTileView(url: url)
            tile.onDroppedElsewhere = { [weak store] urls in store?.remove(urls) }
            tile.onRemove = { [weak store] url in store?.remove([url]) }
            tileContainer.addSubview(tile)
            return tile
        }
        handle.update(count: tiles.count)
        compactCount.stringValue = "\(tiles.count)"
        clearButton.isHidden = tiles.isEmpty
        dropHint.isHidden = !tiles.isEmpty
        scrollView.isHidden = tiles.isEmpty
        needsLayout = true
    }

    static let expandedRadius: CGFloat = 24
    static let compactRadius: CGFloat = 11

    /// Swaps between compact and expanded contents. The outgoing layer fades quickly; the incoming one
    /// waits a beat so the two never read on top of each other, and the expanded contents grow from
    /// the notch along with the island.
    func setExpanded(_ expanded: Bool, animated: Bool = false) {
        guard let compact = compactView.layer, let open = expandedView.layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if expanded {
            Self.fade(compact, to: 0, duration: animated ? 0.07 : 0)
            Self.fade(open, to: 1, duration: animated ? 0.2 : 0, delay: animated ? 0.05 : 0)
        } else {
            Self.fade(open, to: 0, duration: animated ? 0.1 : 0)
            Self.fade(compact, to: 1, duration: animated ? 0.16 : 0, delay: animated ? 0.12 : 0)
        }
        compactView.alphaValue = expanded ? 0 : 1
        expandedView.alphaValue = expanded ? 1 : 0

        if animated {
            // Scale about the top centre, where the notch is.
            let centre = open.bounds.width / 2
            var small = CATransform3DMakeTranslation(centre, 0, 0)
            small = CATransform3DScale(small, 0.8, 0.8, 1)
            small = CATransform3DTranslate(small, -centre, 0, 0)
            let scale = Self.animation(keyPath: "transform", spring: expanded)
            scale.fromValue = NSValue(caTransform3D: expanded ? small : CATransform3DIdentity)
            scale.toValue = NSValue(caTransform3D: expanded ? CATransform3DIdentity : small)
            open.add(scale, forKey: "scale")
        }
        CATransaction.commit()
    }

    private static func fade(_ layer: CALayer, to opacity: Float, duration: CFTimeInterval, delay: CFTimeInterval = 0) {
        let from = layer.presentation()?.opacity ?? layer.opacity
        layer.removeAnimation(forKey: "fade")
        layer.opacity = opacity
        guard duration > 0 else { return }
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = from
        animation.toValue = opacity
        animation.duration = duration
        animation.beginTime = CACurrentMediaTime() + delay
        animation.fillMode = .backwards
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(animation, forKey: "fade")
    }

    /// Changes the visible island to `size`, hanging from the top centre.
    /// `.open` springs with a slight overshoot; `.close` eases without one.
    func setShape(_ size: CGSize, radius: CGFloat, animation: ShapeAnimation, completion: (() -> Void)? = nil) {
        let oldSize = shape.presentation()?.bounds.size ?? shape.bounds.size
        let oldRadius = shape.presentation()?.cornerRadius ?? shape.cornerRadius
        shapeSize = size

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock(completion)
        shape.removeAllAnimations()
        shape.position = CGPoint(x: bounds.midX, y: 0)
        shape.bounds = CGRect(origin: .zero, size: size)
        shape.cornerRadius = radius

        if animation != .none {
            let sizeAnimation = Self.animation(keyPath: "bounds.size", spring: animation == .open)
            sizeAnimation.fromValue = NSValue(size: oldSize)
            sizeAnimation.toValue = NSValue(size: size)
            shape.add(sizeAnimation, forKey: "size")

            let radiusAnimation = Self.animation(keyPath: "cornerRadius", spring: animation == .open)
            radiusAnimation.fromValue = oldRadius
            radiusAnimation.toValue = radius
            shape.add(radiusAnimation, forKey: "radius")
        }
        CATransaction.commit()
        updateTrackingAreas()
    }

    private static func animation(keyPath: String, spring: Bool) -> CABasicAnimation {
        if spring {
            let animation = CASpringAnimation(keyPath: keyPath)
            animation.mass = 1
            animation.stiffness = 320
            animation.damping = 26
            animation.duration = animation.settlingDuration
            return animation
        }
        let animation = CABasicAnimation(keyPath: keyPath)
        animation.duration = 0.24
        animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.2, 1)
        return animation
    }

    override func layout() {
        super.layout()
        let g = IslandGeometry.self
        let top = notch.topHeight

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shape.position = CGPoint(x: bounds.midX, y: 0)
        let open = g.expandedSize(notch)
        dropGlow.frame = CGRect(x: (bounds.width - open.width) / 2, y: -2, width: open.width, height: open.height + 2)
        CATransaction.commit()

        // Both content layers keep their natural size, centred under the notch; the island clips them.
        let compactSize = g.compactSize(notch)
        compactView.frame = NSRect(x: (bounds.width - compactSize.width) / 2, y: 0, width: compactSize.width, height: compactSize.height)
        compactIcon.frame = NSRect(x: 12, y: (top - 16) / 2, width: 20, height: 16)
        compactCount.frame = NSRect(x: compactSize.width - 12 - 28, y: (top - 16) / 2, width: 28, height: 16)

        let size = g.expandedSize(notch)
        expandedView.frame = NSRect(x: (bounds.width - size.width) / 2, y: 0, width: size.width, height: size.height)
        let side = (size.width - notch.notchWidth) / 2
        let handleWidth = notch.hasNotch ? side - 24 : size.width - 60
        handle.frame = NSRect(x: 16, y: 0, width: handleWidth, height: top)
        clearButton.frame = NSRect(x: size.width - 16 - 20, y: (top - 20) / 2, width: 20, height: 20)

        let body = NSRect(x: g.bodyPadding, y: top + 4, width: size.width - g.bodyPadding * 2, height: g.tileSize.height)
        scrollView.frame = body
        dropHint.frame = body
        let offsets = g.tileOffsets(count: tiles.count, available: body.width)
        tileContainer.frame = NSRect(
            x: 0, y: 0, width: max(body.width, g.contentWidth(count: tiles.count)), height: g.tileSize.height
        )
        for (tile, x) in zip(tiles, offsets) {
            tile.frame = NSRect(x: x, y: 0, width: g.tileSize.width, height: g.tileSize.height)
        }
    }

    @objc private func clearClicked() {
        store.clear()
    }

    private func setHighlighted(_ highlighted: Bool) {
        dropHint.isHighlighted = highlighted
        dropGlow.isHidden = !(highlighted && !tiles.isEmpty)
    }

    // MARK: Hover

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: shapeRect, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { onHoverChanged?(true) }
    override func mouseExited(with event: NSEvent) { onHoverChanged?(false) }

    // MARK: Drop destination

    private func accepts(_ sender: NSDraggingInfo) -> Bool {
        // Files dragged from the island itself are already here.
        !(sender.draggingSource is FileDragSourceView) && DragWatcher.holdsFiles(sender.draggingPasteboard)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard accepts(sender) else { return [] }
        onDragArrived?()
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
        // Real files win when a drag offers both.
        let urls = DragWatcher.fileURLs(from: sender.draggingPasteboard)
        if !urls.isEmpty {
            store.add(urls)
            return true
        }
        let promises = DragWatcher.promiseReceivers(from: sender.draggingPasteboard)
        guard !promises.isEmpty else { return false }
        inbox.receive(promises) { [weak store] url in store?.add([url]) }
        return true
    }
}
