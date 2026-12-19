import CoreGraphics

/// Fixed sizes of the shelf, and how tall it is for a given number of files.
enum ShelfMetrics {
    static let width: CGFloat = 124
    static let headerHeight: CGFloat = 30
    static let tileHeight: CGFloat = 92
    static let gap: CGFloat = 4
    static let emptyBodyHeight: CGFloat = 96
    static let maxVisibleTiles = 5

    static func height(itemCount: Int) -> CGFloat {
        guard itemCount > 0 else { return headerHeight + emptyBodyHeight }
        let visible = CGFloat(min(itemCount, maxVisibleTiles))
        return headerHeight + visible * (tileHeight + gap) + gap
    }

    static func size(itemCount: Int) -> CGSize {
        CGSize(width: width, height: height(itemCount: itemCount))
    }
}

/// Where the shelf sits: against the left or right screen edge, level with the cursor.
enum ShelfPlacement {
    enum Edge: Equatable { case left, right }

    static let inset: CGFloat = 10

    /// The horizontal edge of `visible` nearest to the cursor.
    static func edge(cursorX: CGFloat, visible: CGRect) -> Edge {
        cursorX < visible.midX ? .left : .right
    }

    /// A frame of `size` on `edge`, vertically centred on `centerY` and kept inside `visible`.
    static func frame(size: CGSize, edge: Edge, centerY: CGFloat, visible: CGRect) -> CGRect {
        let x = edge == .left ? visible.minX + inset : visible.maxX - inset - size.width
        let lowest = visible.minY + inset
        let highest = max(lowest, visible.maxY - inset - size.height)
        let y = min(max(centerY - size.height / 2, lowest), highest)
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }

    /// The same frame nudged towards its edge, used as the start and end of the slide.
    static func tuckedFrame(_ frame: CGRect, edge: Edge, distance: CGFloat = 24) -> CGRect {
        frame.offsetBy(dx: edge == .left ? -distance : distance, dy: 0)
    }
}
