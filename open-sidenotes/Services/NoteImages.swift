import AppKit
import ImageIO
import UniformTypeIdentifiers

struct NoteImages {
    let directory: URL

    private var assets: URL { directory.appendingPathComponent("assets", isDirectory: true) }

    // Keep Markdown portable and never follow links outside the note's asset directory.
    // Consume inline code first so Markdown examples stay literal.
    private static let reference = try! NSRegularExpression(
        pattern: #"`[^`\r\n]+`|(?<!\\)!\[[^\]\r\n]*\]\(assets/([^/\\()\r\n]+)\)"#
    )

    static func references(in text: String) -> [String] {
        matches(in: text).map(\.name)
    }

    static func matches(in text: String) -> [(name: String, end: Int)] {
        guard text.contains("![") else { return [] }
        let source = text as NSString
        return reference.matches(in: text, range: NSRange(location: 0, length: source.length)).compactMap {
            let filename = $0.range(at: 1)
            guard filename.location != NSNotFound else { return nil }
            return (source.substring(with: filename), NSMaxRange($0.range) - 1)
        }
    }

    func fileURL(for name: String) -> URL? {
        guard !name.contains("/"), name != ".", name != "..",
              !isSymlink(assets) else { return nil }
        let url = assets.appendingPathComponent(name)
        guard !isSymlink(url),
              (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else {
            return nil
        }
        return url
    }

    func thumbnail(for name: String) -> CGImage? {
        guard let url = fileURL(for: name),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return Self.thumbnail(source, limit: 1200)
    }

    private func isSymlink(_ url: URL) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil
    }

    private static func thumbnail(_ source: CGImageSource, limit: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: limit
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    static func fileURLs(on board: NSPasteboard) -> [URL] {
        board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    static func imageFiles(on board: NSPasteboard) -> [URL] {
        fileURLs(on: board).filter(isImageFile)
    }

    static func hasImportableImages(on board: NSPasteboard) -> Bool {
        let urls = fileURLs(on: board)
        if !urls.isEmpty {
            return urls.contains(where: isImageFile)
        }
        return board.availableType(from: [.png, .tiff]) != nil
    }

    static func isImageFile(_ url: URL) -> Bool {
        url.isFileURL && UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true
    }

    func importImages(from board: NSPasteboard) throws -> String? {
        let urls = Self.fileURLs(on: board)
        if !urls.isEmpty {
            let files = urls.filter(Self.isImageFile)
            guard !files.isEmpty else { return nil }
            return try importFiles(files)
        }
        if let png = board.data(forType: .png) { return Self.markdown(for: try save(png)) }
        if let data = board.data(forType: .tiff),
           let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) {
            return Self.markdown(for: try save(png))
        }
        return nil
    }

    func importFiles(_ files: [URL]) throws -> String {
        var imported: [URL] = []
        do {
            for url in files {
                guard url.isFileURL, try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                    throw CocoaError(.fileReadUnsupportedScheme)
                }
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                imported.append(try save(data))
            }
        } catch {
            for url in imported { try? FileManager.default.removeItem(at: url) }
            throw error
        }
        return imported.map(Self.markdown).joined(separator: "\n")
    }

    private static func markdown(for url: URL) -> String {
        "![Image](assets/\(url.lastPathComponent))"
    }

    private func save(_ data: Data) throws -> URL {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) as String?,
              let format = UTType(type), format.conforms(to: .image),
              let ext = format.preferredFilenameExtension,
              Self.thumbnail(source, limit: 32) != nil else { throw CocoaError(.fileReadCorruptFile) }

        guard !isSymlink(assets) else { throw CocoaError(.fileWriteNoPermission) }
        try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
        let name = "\(UUID().uuidString).\(ext)"
        let destination = assets.appendingPathComponent(name)
        try data.write(to: destination, options: .atomic)
        return destination
    }
}
