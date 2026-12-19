import AppKit

/// Where promised files land. Apps like Photos and Mail don't drag real files; they promise to write
/// one wherever the drop target asks. Perch asks for a folder in its caches, then shelves the result.
///
/// These are the only files Perch ever creates. The folder is emptied on every launch, which is safe
/// because the shelf itself starts empty.
final class PromiseInbox {
    let root: URL
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.qualityOfService = .userInitiated
        return queue
    }()

    init(root: URL? = nil) {
        self.root = root ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("com.zaryab.perch/Promised", isDirectory: true)
    }

    /// Deletes everything received in earlier sessions.
    func purge() {
        try? FileManager.default.removeItem(at: root)
    }

    /// A fresh, empty folder for one promise, so equal file names from different drops can't collide.
    func makeDestination() throws -> URL {
        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Asks each receiver to write its files, and reports every file that arrives, on the main queue.
    func receive(_ receivers: [NSFilePromiseReceiver], onFile: @escaping (URL) -> Void) {
        for receiver in receivers {
            guard let destination = try? makeDestination() else { continue }
            receiver.receivePromisedFiles(atDestination: destination, options: [:], operationQueue: queue) { url, error in
                guard error == nil else { return }
                DispatchQueue.main.async { onFile(url) }
            }
        }
    }
}
