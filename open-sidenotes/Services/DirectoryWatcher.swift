import Foundation

/// Watches a local notes directory for external file additions, deletions, and modifications.
final class DirectoryWatcher {
    private var fileDescriptor: CInt = -1
    private var source: DispatchSourceFileSystemObject?
    private let queue = DispatchQueue(label: "com.mlhiter.open-sidenotes.directory-watcher", qos: .utility)
    private var debounceWorkItem: DispatchWorkItem?
    private(set) var watchedURL: URL?

    deinit {
        stop()
    }

    func watch(directory: URL, debounceInterval: TimeInterval = 0.25, onChange: @escaping @Sendable () -> Void) {
        stop()

        let path = directory.standardizedFileURL.path
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return }

        watchedURL = directory.standardizedFileURL
        fileDescriptor = fd

        let dispatchSource = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename, .extend, .attrib],
            queue: queue
        )

        dispatchSource.setEventHandler { [weak self] in
            guard let self else { return }
            self.debounceWorkItem?.cancel()
            let work = DispatchWorkItem {
                onChange()
            }
            self.debounceWorkItem = work
            self.queue.asyncAfter(deadline: .now() + debounceInterval, execute: work)
        }

        dispatchSource.setCancelHandler { [fd] in
            close(fd)
        }

        source = dispatchSource
        dispatchSource.resume()
    }

    func stop() {
        debounceWorkItem?.cancel()
        debounceWorkItem = nil
        if let source {
            source.cancel()
            self.source = nil
            self.fileDescriptor = -1
        } else if fileDescriptor >= 0 {
            close(fileDescriptor)
            fileDescriptor = -1
        }
        watchedURL = nil
    }
}
