import CoreGraphics

/// The top of a screen: how wide its camera notch is (0 if it has none) and how tall the menu bar strip is.
struct NotchInfo: Equatable {
    var notchWidth: CGFloat
    var topHeight: CGFloat

    var hasNotch: Bool { notchWidth > 0 }
}

/// Sizes and positions of the island in each of its states. All frames hang from the top centre of a screen.
enum IslandGeometry {
    /// Width of the strip shown on each side of the notch while the island is holding files.
    static let wing: CGFloat = 44
    static let tileSize = CGSize(width: 80, height: 88)
    static let tileGap: CGFloat = 4
    static let bodyPadding: CGFloat = 12
    /// Clear space kept around the expanded island inside its window, so the bounce isn't clipped.
    static let windowPadding: CGFloat = 20

    static var bodyHeight: CGFloat { tileSize.height + 16 }

    /// What the island shrinks to when it disappears: the notch itself, or a sliver on screens without one.
    static func restingSize(_ notch: NotchInfo) -> CGSize {
        notch.hasNotch ? CGSize(width: notch.notchWidth, height: notch.topHeight) : CGSize(width: 64, height: 2)
    }

    /// The small island shown while files are waiting: the notch plus a wing on each side.
    static func compactSize(_ notch: NotchInfo) -> CGSize {
        CGSize(width: notch.hasNotch ? notch.notchWidth + wing * 2 : 104, height: notch.topHeight)
    }

    /// The open island: room for five tiles, and always wider than the notch.
    static func expandedSize(_ notch: NotchInfo) -> CGSize {
        let tiles = 5 * tileSize.width + 4 * tileGap + bodyPadding * 2
        return CGSize(width: max(tiles, notch.notchWidth + 240), height: notch.topHeight + bodyHeight)
    }

    /// A frame of `size` hanging from the top centre of `screenFrame` (AppKit coordinates, origin bottom-left).
    static func frame(size: CGSize, screenFrame: CGRect) -> CGRect {
        CGRect(x: screenFrame.midX - size.width / 2, y: screenFrame.maxY - size.height, width: size.width, height: size.height)
    }

    /// The window that hosts the expanded island: its frame plus padding at the sides and bottom.
    static func windowFrame(_ notch: NotchInfo, screenFrame: CGRect) -> CGRect {
        let island = frame(size: expandedSize(notch), screenFrame: screenFrame)
        return CGRect(
            x: island.minX - windowPadding, y: island.minY - windowPadding,
            width: island.width + windowPadding * 2, height: island.height + windowPadding
        )
    }

    /// Left edges of `count` tiles in a row `available` wide: centred when they fit, packed from the left when not.
    static func tileOffsets(count: Int, available: CGFloat) -> [CGFloat] {
        guard count > 0 else { return [] }
        let step = tileSize.width + tileGap
        let total = CGFloat(count) * step - tileGap
        let start = max(0, (available - total) / 2)
        return (0..<count).map { start + CGFloat($0) * step }
    }

    static func contentWidth(count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        return CGFloat(count) * (tileSize.width + tileGap) - tileGap
    }
}
