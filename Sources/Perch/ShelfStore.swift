import Foundation

/// The files currently resting on the shelf. Holds references only; nothing is copied or moved.
final class ShelfStore {
    private(set) var items: [URL] = []
    var onChange: (() -> Void)?

    /// Appends files that aren't already on the shelf. Returns how many were added.
    @discardableResult
    func add(_ urls: [URL]) -> Int {
        var added = 0
        for url in urls where url.isFileURL {
            let key = Self.key(url)
            guard !items.contains(where: { Self.key($0) == key }) else { continue }
            items.append(url)
            added += 1
        }
        if added > 0 { onChange?() }
        return added
    }

    func remove(_ urls: [URL]) {
        let keys = Set(urls.map(Self.key))
        let before = items.count
        items.removeAll { keys.contains(Self.key($0)) }
        if items.count != before { onChange?() }
    }

    func clear() {
        guard !items.isEmpty else { return }
        items.removeAll()
        onChange?()
    }

    private static func key(_ url: URL) -> String {
        url.standardizedFileURL.path
    }
}
