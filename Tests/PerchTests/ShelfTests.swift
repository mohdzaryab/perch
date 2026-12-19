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

@Suite struct PromiseInboxTests {
    private func makeInbox() -> PromiseInbox {
        PromiseInbox(root: FileManager.default.temporaryDirectory.appendingPathComponent("perch-tests-\(UUID().uuidString)/Promised"))
    }

    @Test func eachPromiseGetsItsOwnEmptyFolder() throws {
        let inbox = makeInbox()
        defer { inbox.purge() }
        let first = try inbox.makeDestination()
        let second = try inbox.makeDestination()
        #expect(first != second)
        #expect(first.deletingLastPathComponent().path == inbox.root.path)
        #expect(try FileManager.default.contentsOfDirectory(atPath: first.path).isEmpty)
    }

    @Test func purgeRemovesEverythingAndTheInboxStillWorksAfter() throws {
        let inbox = makeInbox()
        let folder = try inbox.makeDestination()
        try Data("x".utf8).write(to: folder.appendingPathComponent("photo.jpg"))
        inbox.purge()
        #expect(!FileManager.default.fileExists(atPath: inbox.root.path))
        inbox.purge()
        let again = try inbox.makeDestination()
        #expect(FileManager.default.fileExists(atPath: again.path))
        inbox.purge()
    }
}

@Suite struct IslandGeometryTests {
    private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private let notched = NotchInfo(notchWidth: 185, topHeight: 32)
    private let plain = NotchInfo(notchWidth: 0, topHeight: 24)

    @Test func hangsFromTheTopCentreOfTheScreen() {
        let frame = IslandGeometry.frame(size: CGSize(width: 400, height: 120), screenFrame: screen)
        #expect(frame.midX == screen.midX)
        #expect(frame.maxY == screen.maxY)
        #expect(frame.height == 120)
    }

    @Test func hangsFromTheTopOfASecondScreen() {
        let second = CGRect(x: 1512, y: -100, width: 1920, height: 1080)
        let frame = IslandGeometry.frame(size: CGSize(width: 400, height: 120), screenFrame: second)
        #expect(frame.midX == second.midX)
        #expect(frame.maxY == second.maxY)
    }

    @Test func restsAsTheNotchItself() {
        #expect(IslandGeometry.restingSize(notched) == CGSize(width: 185, height: 32))
    }

    @Test func compactShowsAWingEachSideOfTheNotch() {
        let size = IslandGeometry.compactSize(notched)
        #expect(size.width == 185 + IslandGeometry.wing * 2)
        #expect(size.height == 32)
        #expect(IslandGeometry.compactSize(plain).height == 24)
    }

    @Test func expandedIsWiderThanTheNotchAndFitsFiveTiles() {
        for notch in [notched, plain, NotchInfo(notchWidth: 400, topHeight: 38)] {
            let size = IslandGeometry.expandedSize(notch)
            #expect(size.width >= notch.notchWidth + 240)
            #expect(size.width >= IslandGeometry.contentWidth(count: 5) + IslandGeometry.bodyPadding * 2)
            #expect(size.height == notch.topHeight + IslandGeometry.bodyHeight)
        }
    }

    @Test func windowPadsTheExpandedIslandButStaysFlushWithTheTop() {
        let island = IslandGeometry.frame(size: IslandGeometry.expandedSize(notched), screenFrame: screen)
        let window = IslandGeometry.windowFrame(notched, screenFrame: screen)
        #expect(window.maxY == screen.maxY)
        #expect(window.minX == island.minX - IslandGeometry.windowPadding)
        #expect(window.minY == island.minY - IslandGeometry.windowPadding)
        #expect(window.midX == island.midX)
    }

    @Test func tilesAreCentredWhenTheyFitAndPackedWhenTheyDoNot() {
        let step = IslandGeometry.tileSize.width + IslandGeometry.tileGap
        let two = IslandGeometry.tileOffsets(count: 2, available: 400)
        #expect(two.count == 2)
        #expect(two[0] == (400 - IslandGeometry.contentWidth(count: 2)) / 2)
        #expect(two[1] - two[0] == step)
        let many = IslandGeometry.tileOffsets(count: 9, available: 400)
        #expect(many.first == 0)
        #expect(IslandGeometry.tileOffsets(count: 0, available: 400).isEmpty)
    }
}
