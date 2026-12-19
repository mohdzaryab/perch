import AppKit

/// A plain stand-in for the top of the desktop, used only when recording the README demo
/// (`--demo`), so the recording shows the island and nothing from the real screen.
final class DemoBackdrop {
    private let window: NSWindow

    init(screen: NSScreen, size: CGSize, below level: NSWindow.Level) {
        let frame = IslandGeometry.frame(size: size, screenFrame: screen.frame)
        window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.level = NSWindow.Level(rawValue: level.rawValue - 1)
        window.isOpaque = true
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.contentView = BackdropView(notch: screen.notchInfo)
        window.setFrame(frame, display: true)
        window.orderFrontRegardless()
    }

    func close() {
        window.orderOut(nil)
    }
}

private final class BackdropView: NSView {
    private let notch: NotchInfo

    init(notch: NotchInfo) {
        self.notch = notch
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let colors = [
            NSColor(srgbRed: 0.20, green: 0.13, blue: 0.42, alpha: 1),
            NSColor(srgbRed: 0.10, green: 0.33, blue: 0.56, alpha: 1),
            NSColor(srgbRed: 0.09, green: 0.50, blue: 0.55, alpha: 1),
        ]
        NSGradient(colors: colors)?.draw(in: bounds, angle: -25)

        // Menu bar strip.
        NSColor.white.withAlphaComponent(0.10).setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: notch.topHeight).fill()

        // The camera notch.
        guard notch.hasNotch else { return }
        let rect = NSRect(x: (bounds.width - notch.notchWidth) / 2, y: -12, width: notch.notchWidth, height: notch.topHeight + 12)
        NSColor.black.setFill()
        NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10).fill()
    }
}
