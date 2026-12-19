import AppKit

/// Owns the floating shelf window: where it sits, and when it shows and hides.
final class ShelfPanelController {
    private let store: ShelfStore
    private let panel: NSPanel
    private let shelfView: ShelfView
    private var edge: ShelfPlacement.Edge = .right
    private var hideWorkItem: DispatchWorkItem?

    /// True while a file drag is in progress somewhere; the shelf never hides during one.
    var isDragInProgress: () -> Bool = { false }

    private(set) var isVisible = false

    init(store: ShelfStore) {
        self.store = store
        shelfView = ShelfView(store: store)
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: ShelfMetrics.size(itemCount: 0)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.contentView = shelfView
    }

    /// Call after the store changed: redraws, resizes, and hides the shelf once it is empty.
    func storeDidChange() {
        shelfView.reload()
        if isVisible {
            let frame = targetFrame(centerY: panel.frame.midY, screen: panel.screen)
            panel.setFrame(frame, display: true, animate: true)
        }
        if store.items.isEmpty { hideIfIdle(after: 0.5) }
    }

    /// Slides the shelf in beside the cursor. Leaves it alone if it is already up on this screen.
    func showNearCursor() {
        hideWorkItem?.cancel()
        let cursor = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(cursor) } ?? NSScreen.main
        if isVisible, panel.screen == screen { return }
        guard let screen else { return }

        edge = ShelfPlacement.edge(cursorX: cursor.x, visible: screen.visibleFrame)
        let frame = targetFrame(centerY: cursor.y, screen: screen)
        panel.setFrame(ShelfPlacement.tuckedFrame(frame, edge: edge), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        isVisible = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(frame, display: true)
            panel.animator().alphaValue = 1
        }
    }

    func hide() {
        hideWorkItem?.cancel()
        guard isVisible else { return }
        isVisible = false
        let tucked = ShelfPlacement.tuckedFrame(panel.frame, edge: edge)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.15
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(tucked, display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, !self.isVisible else { return }
            self.panel.orderOut(nil)
        })
    }

    func toggle() {
        isVisible ? hide() : showNearCursor()
    }

    /// Hides the shelf shortly, unless it holds files or a drag is still going by then.
    func hideIfIdle(after delay: TimeInterval) {
        hideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.store.items.isEmpty, !self.isDragInProgress() else { return }
            self.hide()
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func targetFrame(centerY: CGFloat, screen: NSScreen?) -> NSRect {
        let visible = (screen ?? NSScreen.main)?.visibleFrame ?? .zero
        return ShelfPlacement.frame(
            size: ShelfMetrics.size(itemCount: store.items.count), edge: edge, centerY: centerY, visible: visible
        )
    }
}
