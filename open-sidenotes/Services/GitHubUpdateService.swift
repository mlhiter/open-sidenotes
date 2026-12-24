import AppKit
import Foundation

struct GitHubRelease: Codable {
    let tagName: String
    let name: String
    let body: String
    let htmlUrl: String?
    let assets: [Asset]
    let publishedAt: String

    struct Asset: Codable {
        let name: String
        let browserDownloadUrl: String
        let size: Int

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadUrl = "browser_download_url"
            case size
        }
    }

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlUrl = "html_url"
        case assets
        case publishedAt = "published_at"
    }
}

@MainActor
class GitHubUpdateService: ObservableObject {
    static let shared = GitHubUpdateService()

    @Published var latestVersion: String?
    @Published var currentVersion: String
    @Published var downloadURL: URL?
    @Published var releasePageURL: URL?
    @Published var releaseNotes: String?
    @Published var releaseDate: Date?
    @Published var fileSize: Int64?
    @Published var isChecking = false
    @Published var checkError: String?
    @Published var showUpdateAlert = false

    @Published var isDownloading = false
    @Published var downloadProgress: Double = 0
    @Published var downloadedFileURL: URL?
    @Published var downloadError: String?

    private let repoOwner = "mlhiter"
    private let repoName = "open-sidenotes"
    private let lastCheckKey = "LastUpdateCheckDate"
    private var downloadDelegate: DownloadProgressDelegate?
    private var downloadSession: URLSession?
    private var activeDownloadTask: URLSessionDownloadTask?

    private init() {
        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            currentVersion = version
        } else {
            currentVersion = "1.0.0"
        }
    }

    func checkForUpdates(silent: Bool = false) async {
        guard !isChecking else { return }

        isChecking = true
        checkError = nil

        defer {
            isChecking = false
            UserDefaults.standard.set(Date(), forKey: lastCheckKey)
        }

        let urlString = "https://api.github.com/repos/\(repoOwner)/\(repoName)/releases/latest"
        guard let url = URL(string: urlString) else {
            checkError = "Invalid URL"
            return
        }

        do {
            var request = URLRequest(url: url)
            request.setValue("application/vnd.github.v3+json", forHTTPHeaderField: "Accept")
            request.setValue("open-sidenotes/\(currentVersion)", forHTTPHeaderField: "User-Agent")
            request.timeoutInterval = 12

            let (data, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                checkError = "Invalid response"
                return
            }

            guard httpResponse.statusCode == 200 else {
                checkError = "Server returned error: \(httpResponse.statusCode)"
                return
            }

            let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
            applyReleaseMetadata(release)

            if hasNewVersion() && !silent {
                showUpdateAlert = true
            }
        } catch {
            checkError = "Check update failed: \(error.localizedDescription)"
        }
    }

    func applyReleaseMetadata(_ release: GitHubRelease) {
        latestVersion = Self.normalizedVersionString(release.tagName)
        releaseNotes = release.body

        let fallbackReleasePage = "https://github.com/\(repoOwner)/\(repoName)/releases/tag/\(release.tagName)"
        releasePageURL = URL(string: release.htmlUrl ?? fallbackReleasePage)

        let dateFormatter = ISO8601DateFormatter()
        releaseDate = dateFormatter.date(from: release.publishedAt)

        if let asset = Self.preferredAsset(from: release.assets) {
            downloadURL = URL(string: asset.browserDownloadUrl)
            fileSize = Int64(asset.size)
        } else {
            downloadURL = nil
            fileSize = nil
        }
    }

    nonisolated static func preferredAsset(from assets: [GitHubRelease.Asset], isArm64: Bool = {
        #if arch(arm64)
        return true
        #else
        return false
        #endif
    }()) -> GitHubRelease.Asset? {
        let preferredName = isArm64 ? "open-sidenotes-arm64.dmg" : "open-sidenotes-x86_64.dmg"
        if let exact = assets.first(where: { $0.name.lowercased() == preferredName }) {
            return exact
        }
        let archToken = isArm64 ? "arm64" : "x86_64"
        if let archMatch = assets.first(where: { $0.name.lowercased().contains(archToken) && $0.name.lowercased().hasSuffix(".dmg") }) {
            return archMatch
        }
        if let universal = assets.first(where: { $0.name.lowercased().contains("universal") && $0.name.lowercased().hasSuffix(".dmg") }) {
            return universal
        }
        return assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") })
    }

    func hasNewVersion() -> Bool {
        guard let latest = latestVersion else { return false }
        return Self.compareVersions(latest, currentVersion) == .orderedDescending
    }

    nonisolated static func normalizedVersionString(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            trimmed.removeFirst()
        }
        return trimmed
    }

    nonisolated static func compareVersions(_ v1: String, _ v2: String) -> ComparisonResult {
        let parsed1 = parseSemver(v1)
        let parsed2 = parseSemver(v2)

        let maxLength = max(parsed1.core.count, parsed2.core.count)
        for index in 0..<maxLength {
            let num1 = index < parsed1.core.count ? parsed1.core[index] : 0
            let num2 = index < parsed2.core.count ? parsed2.core[index] : 0
            if num1 != num2 {
                return num1 > num2 ? .orderedDescending : .orderedAscending
            }
        }

        // Stable release > pre-release with the same numeric core (e.g., 1.0.0 > 1.0.0-beta.1).
        switch (parsed1.prerelease, parsed2.prerelease) {
        case (nil, nil):
            return .orderedSame
        case (nil, .some):
            return .orderedDescending
        case (.some, nil):
            return .orderedAscending
        case let (.some(pre1), .some(pre2)):
            return pre1.compare(pre2, options: .numeric)
        }
    }

    nonisolated private static func parseSemver(_ raw: String) -> (core: [Int], prerelease: String?) {
        let normalized = normalizedVersionString(raw)
        let parts = normalized.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let core = parts[0].split(separator: ".").compactMap { Int($0) }
        let prerelease = parts.count > 1 && !parts[1].isEmpty ? String(parts[1]) : nil
        return (core, prerelease)
    }

    func startInAppDownload() {
        guard !isDownloading else { return }
        guard let url = downloadURL else {
            openReleasePage()
            return
        }

        downloadError = nil
        downloadedFileURL = nil
        downloadProgress = 0
        isDownloading = true

        let targetName = url.lastPathComponent.isEmpty ? "open-sidenotes-update.dmg" : url.lastPathComponent
        let delegate = DownloadProgressDelegate(
            onProgress: { [weak self] progress in
                Task { @MainActor [weak self] in
                    self?.downloadProgress = progress
                }
            },
            onComplete: { [weak self] result in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isDownloading = false
                    self.activeDownloadTask = nil
                    self.downloadSession?.invalidateAndCancel()
                    self.downloadSession = nil
                    self.downloadDelegate = nil

                    switch result {
                    case .success(let fileURL):
                        self.downloadProgress = 1.0
                        self.downloadedFileURL = fileURL
                    case .failure(let error):
                        if (error as NSError).code != NSURLErrorCancelled {
                            self.downloadError = error.localizedDescription
                        }
                    }
                }
            },
            destinationFilename: targetName
        )

        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
        self.downloadDelegate = delegate
        self.downloadSession = session
        let task = session.downloadTask(with: url)
        self.activeDownloadTask = task
        task.resume()
    }

    func cancelDownload() {
        activeDownloadTask?.cancel()
        activeDownloadTask = nil
        downloadSession?.invalidateAndCancel()
        downloadSession = nil
        downloadDelegate = nil
        isDownloading = false
        downloadProgress = 0
    }

    func openDownloadedInstaller() {
        guard let fileURL = downloadedFileURL else { return }
        NSWorkspace.shared.open(fileURL)
    }

    func revealDownloadedInstaller() {
        guard let fileURL = downloadedFileURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
    }

    func downloadUpdate() {
        if let url = downloadURL {
            NSWorkspace.shared.open(url)
        } else {
            openReleasePage()
        }
    }

    func openReleasePage() {
        let fallback = URL(string: "https://github.com/\(repoOwner)/\(repoName)/releases")
        guard let url = releasePageURL ?? fallback else { return }
        NSWorkspace.shared.open(url)
    }

    func formattedFileSize() -> String? {
        guard let size = fileSize else { return nil }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useKB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: size)
    }

    func formattedReleaseDate() -> String? {
        guard let date = releaseDate else { return nil }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        formatter.locale = Locale.current
        return formatter.string(from: date)
    }

    func shouldAutoCheck() -> Bool {
        guard let lastCheck = UserDefaults.standard.object(forKey: lastCheckKey) as? Date else {
            return true
        }
        let daysSinceLastCheck = Calendar.current.dateComponents([.day], from: lastCheck, to: Date()).day ?? 0
        return daysSinceLastCheck >= 1
    }
}

private final class DownloadProgressDelegate: NSObject, URLSessionDownloadDelegate {
    private let onProgress: @Sendable (Double) -> Void
    private let onComplete: @Sendable (Result<URL, Error>) -> Void
    private let destinationFilename: String

    init(
        onProgress: @escaping @Sendable (Double) -> Void,
        onComplete: @escaping @Sendable (Result<URL, Error>) -> Void,
        destinationFilename: String
    ) {
        self.onProgress = onProgress
        self.onComplete = onComplete
        self.destinationFilename = destinationFilename
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let ratio = min(1.0, max(0.0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
        onProgress(ratio)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        do {
            let fileManager = FileManager.default
            let downloadsDir = fileManager.urls(for: .downloadsDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            try fileManager.createDirectory(at: downloadsDir, withIntermediateDirectories: true)

            let destination = uniqueDestinationURL(in: downloadsDir, filename: destinationFilename)
            try fileManager.moveItem(at: location, to: destination)
            onComplete(.success(destination))
        } catch {
            onComplete(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            onComplete(.failure(error))
        }
    }

    private func uniqueDestinationURL(in directory: URL, filename: String) -> URL {
        let baseURL = directory.appendingPathComponent(filename)
        if !FileManager.default.fileExists(atPath: baseURL.path) {
            return baseURL
        }
        let stem = baseURL.deletingPathExtension().lastPathComponent
        let ext = baseURL.pathExtension
        var counter = 1
        while true {
            let candidateName = ext.isEmpty ? "\(stem)-\(counter)" : "\(stem)-\(counter).\(ext)"
            let candidate = directory.appendingPathComponent(candidateName)
            if !FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
            counter += 1
        }
    }
}
