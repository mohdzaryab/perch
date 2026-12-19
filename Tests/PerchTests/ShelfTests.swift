import CoreGraphics
import Foundation
import Testing
@testable import Perch

@Suite struct ShelfStoreTests {
    private func file(_ name: String) -> URL { URL(fileURLWithPath: "/tmp/perch-tests/\(name)") }

    @Test func addsInOrderAndSkipsDuplicates() {
        let store = ShelfStore()
        #expect(store.add([file("a.txt"), file("b.txt")]) == 2)
        #expect(store.add([file("b.txt"), file("c.txt")]) == 1)
        #expect(store.items.map(\.lastPathComponent) == ["a.txt", "b.txt", "c.txt"])
    }

    @Test func treatsEquivalentPathsAsTheSameFile() {
        let store = ShelfStore()
        store.add([file("a.txt")])
        #expect(store.add([URL(fileURLWithPath: "/tmp/perch-tests/sub/../a.txt")]) == 0)
        #expect(store.items.count == 1)
    }

    @Test func ignoresNonFileURLs() {
        let store = ShelfStore()
        #expect(store.add([URL(string: "https://example.com/a.txt")!]) == 0)
        #expect(store.items.isEmpty)
    }

    @Test func removeAndClearNotifyOnlyOnRealChanges() {
        let store = ShelfStore()
        store.add([file("a.txt"), file("b.txt")])
        var changes = 0
        store.onChange = { changes += 1 }

        store.remove([file("missing.txt")])
        #expect(changes == 0)
        store.remove([file("a.txt")])
        #expect(store.items.map(\.lastPathComponent) == ["b.txt"])
        #expect(changes == 1)
        store.clear()
        #expect(store.items.isEmpty)
        #expect(changes == 2)
        store.clear()
        #expect(changes == 2)
    }
}

@Suite struct ShelfPlacementTests {
    private let visible = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let size = CGSize(width: 124, height: 200)

    @Test func picksTheNearerEdge() {
        #expect(ShelfPlacement.edge(cursorX: 200, visible: visible) == .left)
        #expect(ShelfPlacement.edge(cursorX: 1300, visible: visible) == .right)
    }

    @Test func picksTheNearerEdgeOnASecondScreen() {
        let second = CGRect(x: 1440, y: 0, width: 1920, height: 1080)
        #expect(ShelfPlacement.edge(cursorX: 1500, visible: second) == .left)
        #expect(ShelfPlacement.edge(cursorX: 3300, visible: second) == .right)
    }

    @Test func sitsAgainstTheEdgeLevelWithTheCursor() {
        let right = ShelfPlacement.frame(size: size, edge: .right, centerY: 450, visible: visible)
        #expect(right.maxX == 1440 - ShelfPlacement.inset)
        #expect(right.midY == 450)
        let left = ShelfPlacement.frame(size: size, edge: .left, centerY: 450, visible: visible)
        #expect(left.minX == ShelfPlacement.inset)
    }

    @Test func staysOnScreenNearTheTopAndBottom() {
        let top = ShelfPlacement.frame(size: size, edge: .right, centerY: 890, visible: visible)
        #expect(top.maxY == 900 - ShelfPlacement.inset)
        let bottom = ShelfPlacement.frame(size: size, edge: .right, centerY: 5, visible: visible)
        #expect(bottom.minY == ShelfPlacement.inset)
    }

    @Test func heightGrowsWithFilesUpToTheCap() {
        let one = ShelfMetrics.height(itemCount: 1)
        let two = ShelfMetrics.height(itemCount: 2)
        #expect(two - one == ShelfMetrics.tileHeight + ShelfMetrics.gap)
        #expect(ShelfMetrics.height(itemCount: 50) == ShelfMetrics.height(itemCount: ShelfMetrics.maxVisibleTiles))
        #expect(ShelfMetrics.height(itemCount: 0) == ShelfMetrics.headerHeight + ShelfMetrics.emptyBodyHeight)
    }
}
