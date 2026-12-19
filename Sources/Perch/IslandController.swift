import AppKit

extension NSScreen {
    /// The notch on this screen, or just the menu bar height if it has none.
    var notchInfo: NotchInfo {
        if safeAreaInsets.top > 0, let left = auxiliaryTopLeftArea, let right = auxiliaryTopRightArea {
            return NotchInfo(notchWidth: frame.width - left.width - right.width, topHeight: safeAreaInsets.top)
        }
        let menuBar = frame.maxY - visibleFrame.maxY
        return NotchInfo(notchWidth: 0, topHeight: menuBar > 0 ? menuBar : 24)
    }

    static var underCursor: NSScreen? {
        let cursor = NSEvent.mouseLocation
        return screens.first { $0.frame.contains(cursor) } ?? main
    }
}

/// A panel that may sit over the menu bar and the notch.
private final class IslandPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Owns the island window and moves it between its three states:
/// hidden (nothing held), compact (files waiting, shown beside the notch) and expanded (open for dropping and taking).
final class IslandController {
    enum State { case hidden, compact, expanded }

    private(set) var state: State = .hidden

    /// True while a file drag is in progress anywhere; the island stays open during one.
    var isDragInProgress: () -> Bool = { false }

    private let store: ShelfStore
    private let panel: IslandPanel
    private let container = NSView()
    private let island: IslandView
    private var screen: NSScreen?
    private var settleWork: DispatchWorkItem?
    private var draggingOut = false

    init(store: ShelfStore) {
        self.store = store
        island = IslandView(store: store)
        panel = IslandPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 2)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.contentView = container
        container.addSubview(island)

        island.onHoverChanged = { [weak self] inside in
            guard let self else { return }
            if inside {
                if self.state == .compact { self.expand(on: self.screen) }
            } else {
                self.scheduleSettle(after: 0.35)
            }
        }
        island.onDragArrived = { [weak self] in
            guard let self, self.state == .compact else { return }
            self.expand(on: self.screen)
        }
        FileDragSourceView.onSessionBegan = { [weak self] in self?.draggingOut = true }
        FileDragSourceView.onSessionEnded = { [weak self] in
            self?.draggingOut = false
            self?.scheduleSettle(after: 0.5)
        }
    }

    // MARK: Transitions

    /// Opens the island on `target` (default: the screen under the cursor), growing out of the notch.
    func expand(on target: NSScreen? = nil) {
        settleWork?.cancel()
        guard let target = target ?? NSScreen.underCursor else { return }
        if state == .expanded, target == screen { return }

        let notch = target.notchInfo
        let startSize = state == .compact && target == screen
            ? IslandGeometry.compactSize(notch) : IslandGeometry.restingSize(notch)
        screen = target
        state = .expanded
        island.notch = notch

        panel.setFrame(IslandGeometry.windowFrame(notch, screenFrame: target.frame), display: false)
        island.frame = islandRect(startSize)
        island.layoutSubtreeIfNeeded()
        panel.orderFrontRegardless()
        animateIsland(to: IslandGeometry.expandedSize(notch), expanded: true)
    }

    /// Closes the island to its resting state: compact if it holds files, gone if it doesn't.
    func settle() {
        settleWork?.cancel()
        guard state == .expanded, let screen else { return }
        let notch = island.notch
        let target: State = store.items.isEmpty ? .hidden : .compact
        let size = target == .compact ? IslandGeometry.compactSize(notch) : IslandGeometry.restingSize(notch)
        state = target
        animateIsland(to: size, expanded: false) { [weak self] in
            guard let self, self.state == target else { return }
            if target == .hidden {
                self.panel.orderOut(nil)
            } else {
                // Shrink the window to the island so the rest of the menu bar stays clickable.
                self.panel.setFrame(IslandGeometry.frame(size: size, screenFrame: screen.frame), display: true)
                self.island.frame = self.container.bounds
            }
        }
    }

    func toggle() {
        state == .expanded ? settle() : expand()
    }

    /// Settles shortly, unless by then a drag is under way or the pointer is back over the island.
    func scheduleSettle(after delay: TimeInterval) {
        settleWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.state == .expanded,
                  !self.isDragInProgress(), !self.draggingOut, !self.pointerIsOverIsland else { return }
            self.settle()
        }
        settleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Call after the store changed.
    func storeDidChange() {
        island.reload()
        switch state {
        case .expanded:
            if store.items.isEmpty { scheduleSettle(after: 0.6) }
        case .compact:
            if store.items.isEmpty {
                state = .hidden
                panel.orderOut(nil)
            }
        case .hidden:
            break
        }
    }

    // MARK: Helpers

    private var pointerIsOverIsland: Bool {
        panel.convertToScreen(island.frame).contains(NSEvent.mouseLocation)
    }

    /// A rect of `size` hanging from the top centre of the window.
    private func islandRect(_ size: CGSize) -> NSRect {
        let bounds = container.bounds
        return NSRect(x: (bounds.width - size.width) / 2, y: bounds.height - size.height, width: size.width, height: size.height)
    }

    private func animateIsland(to size: CGSize, expanded: Bool, completion: (() -> Void)? = nil) {
        let target = islandRect(size)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = expanded ? 0.38 : 0.26
            // Opening overshoots slightly for a soft bounce; closing just eases.
            context.timingFunction = expanded
                ? CAMediaTimingFunction(controlPoints: 0.3, 1.3, 0.5, 1)
                : CAMediaTimingFunction(name: .easeInEaseOut)
            context.allowsImplicitAnimation = true
            island.animator().frame = target
            island.setExpanded(expanded, animated: true)
            island.layoutSubtreeIfNeeded()
        }, completionHandler: completion)
    }
}
