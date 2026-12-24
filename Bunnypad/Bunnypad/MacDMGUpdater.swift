#if os(macOS)
import AppKit
import CryptoKit
import Foundation
import Observation
import Security

enum MacDistributionChannel: Equatable, Sendable {
    case appStore
    case dmg

    var displayName: String {
        switch self {
        case .appStore:
            return "Mac App Store"
        case .dmg:
            return "Direct Download (DMG)"
        }
    }
}

enum MacDistributionDetector {
    /// Detects whether BunnyPad is installed from the Mac App Store / TestFlight
    /// or distributed directly (e.g., via GitHub DMG).
    static func detect(bundle: Bundle = .main) -> MacDistributionChannel {
        if hasAppStoreReceipt(in: bundle) || hasAppStoreCodeSignature(for: bundle) {
            return .appStore
        }
        return .dmg
    }

    static var isSandboxed: Bool {
        ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
    }

    private static func hasAppStoreReceipt(in bundle: Bundle) -> Bool {
        let fm = FileManager.default
        if let receiptURL = bundle.appStoreReceiptURL, fm.fileExists(atPath: receiptURL.path) {
            return true
        }
        let masReceiptDir = bundle.bundleURL
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("_MASReceipt", isDirectory: true)
        let standardReceipt = masReceiptDir.appendingPathComponent("receipt")
        let sandboxReceipt = masReceiptDir.appendingPathComponent("sandboxReceipt")
        return fm.fileExists(atPath: standardReceipt.path) || fm.fileExists(atPath: sandboxReceipt.path)
    }

    private static func hasAppStoreCodeSignature(for bundle: Bundle) -> Bool {
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(bundle.bundleURL as CFURL, [], &staticCode) == errSecSuccess,
              let code = staticCode else {
            return false
        }

        // Mac App Store leaf OID (1.2.840.113635.100.6.1.9) and macOS TestFlight leaf OID (1.2.840.113635.100.6.1.25.1).
        let requirements = [
            "anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.9] exists",
            "anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.25.1] exists"
        ]

        for requirementString in requirements {
            var requirement: SecRequirement?
            if SecRequirementCreateWithString(requirementString as CFString, [], &requirement) == errSecSuccess,
               let req = requirement,
               SecStaticCodeCheckValidity(code, SecCSFlags(), req) == errSecSuccess {
                return true
            }
        }
        return false
    }
}

struct SemanticVersion: Comparable, Equatable, Sendable {
    let components: [Int]
    let buildNumber: Int?
    let rawDisplay: String

    nonisolated init?(parsing raw: String, fallbackBuild: Int? = nil) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Extract optional build number from formats like "8.1 (15)", "8.1+15", or "v8.1-build.15".
        var parsedBuild = fallbackBuild
        var versionCandidate = trimmed

        if let parenStart = versionCandidate.firstIndex(of: "("),
           let parenEnd = versionCandidate.firstIndex(of: ")"),
           parenStart < parenEnd {
            let inside = versionCandidate[versionCandidate.index(after: parenStart)..<parenEnd]
            let digits = inside.filter(\.isNumber)
            if let build = Int(digits) {
                parsedBuild = build
            }
            versionCandidate = String(versionCandidate[..<parenStart]).trimmingCharacters(in: .whitespaces)
        } else if let plusIdx = versionCandidate.firstIndex(of: "+") {
            let afterPlus = versionCandidate[versionCandidate.index(after: plusIdx)...]
            let digits = afterPlus.prefix(while: \.isNumber)
            if let build = Int(digits) {
                parsedBuild = build
            }
            versionCandidate = String(versionCandidate[..<plusIdx])
        }

        // Find the first numeric version sequence (e.g. "8", "8.1", "11.1.27935.0209").
        guard let regex = try? NSRegularExpression(pattern: #"\d+(?:\.\d+)*"#),
              let match = regex.firstMatch(
                in: versionCandidate,
                range: NSRange(versionCandidate.startIndex..<versionCandidate.endIndex, in: versionCandidate)
              ),
              let range = Range(match.range, in: versionCandidate) else {
            return nil
        }

        let matchedText = String(versionCandidate[range])
        let parts = matchedText.split(separator: ".").compactMap { Int($0) }
        guard !parts.isEmpty else { return nil }

        self.components = parts
        self.buildNumber = parsedBuild
        self.rawDisplay = matchedText
    }

    nonisolated static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        let maxCount = max(lhs.components.count, rhs.components.count)
        for index in 0..<maxCount {
            let left = index < lhs.components.count ? lhs.components[index] : 0
            let right = index < rhs.components.count ? rhs.components[index] : 0
            if left != right {
                return left < right
            }
        }
        if let leftBuild = lhs.buildNumber, let rightBuild = rhs.buildNumber, leftBuild != rightBuild {
            return leftBuild < rightBuild
        }
        return false
    }

    nonisolated static func == (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        let maxCount = max(lhs.components.count, rhs.components.count)
        for index in 0..<maxCount {
            let left = index < lhs.components.count ? lhs.components[index] : 0
            let right = index < rhs.components.count ? rhs.components[index] : 0
            if left != right {
                return false
            }
        }
        if let leftBuild = lhs.buildNumber, let rightBuild = rhs.buildNumber {
            return leftBuild == rightBuild
        }
        return true
    }
}

struct MacReleaseInfo: Equatable, Sendable {
    let tagName: String
    let version: SemanticVersion
    let title: String
    let releaseNotes: String
    let publishedAt: Date?
    let releasePageURL: URL
    let dmgAssetName: String
    let dmgDownloadURL: URL
    let dmgSizeBytes: Int64
    let sha256Digest: String?

    var displayVersion: String {
        if let build = version.buildNumber {
            return "v\(version.rawDisplay) (Build \(build))"
        }
        return "v\(version.rawDisplay)"
    }

    var formattedFileSize: String {
        ByteCountFormatter.string(fromByteCount: dmgSizeBytes, countStyle: .file)
    }
}

enum MacUpdateState: Equatable {
    case idle
    case checking
    case upToDate(currentVersion: String, checkedAt: Date)
    case updateAvailable(MacReleaseInfo)
    case downloading(release: MacReleaseInfo, bytesWritten: Int64, totalBytes: Int64)
    case installing(release: MacReleaseInfo, step: String)
    case readyToRelaunch(release: MacReleaseInfo, installedAppURL: URL)
    case openedDMGForManualInstall(release: MacReleaseInfo, dmgURL: URL, reason: String)
    case failed(message: String, release: MacReleaseInfo?)
}

private nonisolated struct GitHubReleaseDTO: Decodable, Sendable {
    let tagName: String
    let name: String?
    let body: String?
    let draft: Bool
    let prerelease: Bool
    let htmlURL: String
    let publishedAt: String?
    let assets: [GitHubAssetDTO]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case draft
        case prerelease
        case htmlURL = "html_url"
        case publishedAt = "published_at"
        case assets
    }
}

private nonisolated struct GitHubAssetDTO: Decodable, Sendable {
    let name: String
    let size: Int64
    let browserDownloadURL: String
    let digest: String?

    enum CodingKeys: String, CodingKey {
        case name
        case size
        case browserDownloadURL = "browser_download_url"
        case digest
    }
}

private nonisolated enum MacUpdateError: LocalizedError {
    case appStoreManaged
    case invalidResponse
    case rateLimited
    case invalidDownloadURL
    case downloadCancelled
    case checksumMismatch
    case mountFailed(String)
    case appBundleNotFoundInDMG
    case bundleIdentifierMismatch(expected: String, found: String)
    case installFailed(String)
    case sandboxRestricted(dmgURL: URL)

    var errorDescription: String? {
        switch self {
        case .appStoreManaged:
            return "BunnyPad is installed from the Mac App Store. Updates are managed through the App Store."
        case .invalidResponse:
            return "GitHub returned an unexpected response while checking for updates."
        case .rateLimited:
            return "GitHub’s API rate limit was reached. Please try again in a few minutes."
        case .invalidDownloadURL:
            return "The release DMG download URL is not a valid HTTPS GitHub link."
        case .downloadCancelled:
            return "The update download was cancelled."
        case .checksumMismatch:
            return "The downloaded disk image failed SHA-256 verification and was discarded for safety."
        case .mountFailed(let detail):
            return "Could not mount the update disk image: \(detail)"
        case .appBundleNotFoundInDMG:
            return "No BunnyPad application bundle was found inside the downloaded disk image."
        case .bundleIdentifierMismatch(let expected, let found):
            return "The downloaded app bundle identifier (\(found)) does not match BunnyPad (\(expected))."
        case .installFailed(let detail):
            return "Could not install the update: \(detail)"
        case .sandboxRestricted:
            return "Automatic replacement is restricted in this sandboxed build. The downloaded DMG has been opened so you can drag BunnyPad into Applications."
        }
    }
}

private nonisolated final class DMGDownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Int64, Int64) -> Void
    private let lock = NSLock()
    private var continuation: CheckedContinuation<URL, Error>?
    private var finished = false

    init(onProgress: @escaping @Sendable (Int64, Int64) -> Void) {
        self.onProgress = onProgress
    }

    func setContinuation(_ continuation: CheckedContinuation<URL, Error>) {
        lock.lock()
        self.continuation = continuation
        lock.unlock()
    }

    private func resume(with result: Result<URL, Error>) {
        lock.lock()
        guard !finished, let cont = continuation else {
            lock.unlock()
            return
        }
        finished = true
        continuation = nil
        lock.unlock()
        cont.resume(with: result)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        onProgress(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            resume(with: .failure(MacUpdateError.invalidResponse))
            return
        }

        let stagingDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("BunnyPadUpdater", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)
            let destination = stagingDir.appendingPathComponent("BunnyPad-Update-\(UUID().uuidString).dmg")
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: location, to: destination)
            resume(with: .success(destination))
        } catch {
            resume(with: .failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            let nsError = error as NSError
            if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
                resume(with: .failure(MacUpdateError.downloadCancelled))
            } else {
                resume(with: .failure(error))
            }
        }
    }
}

@MainActor
@Observable
final class MacUpdateManager {
    static let shared = MacUpdateManager()

    private nonisolated static let releasesAPIURL = URL(string: "https://api.github.com/repos/GSYT-Productions/BunnyPad-SRC/releases?per_page=30")!
    private static let lastCheckDefaultsKey = "lastDMGUpdateCheckDate"
    private static let skippedVersionDefaultsKey = "skippedDMGUpdateTag"
    private static let autoCheckDefaultsKey = "autoCheckForDMGUpdates"
    private static let minimumBackgroundCheckInterval: TimeInterval = 24 * 60 * 60

    let distributionChannel: MacDistributionChannel
    var isDMGDistribution: Bool { distributionChannel == .dmg }

    var state: MacUpdateState = .idle
    var lastCheckedDate: Date?
    var showRelaunchPrompt: Bool = false

    /// Set by `BunnypadApp` to present the Software Update window when a background check finds an update.
    var onPresentUpdaterWindow: (() -> Void)?

    private var activeCheckTask: Task<Void, Never>?
    private var activeInstallTask: Task<Void, Never>?
    private var activeDownloadSession: URLSession?
    private var activeDownloadTask: URLSessionDownloadTask?
    private var pendingRelaunchAppURL: URL?
    private var pendingRelaunchRequestedAt: Date?

    private init() {
        self.distributionChannel = MacDistributionDetector.detect()
        self.lastCheckedDate = UserDefaults.standard.object(forKey: Self.lastCheckDefaultsKey) as? Date
    }

    var currentMarketingVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    var currentBuildVersion: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
    }

    var currentVersionDisplay: String {
        "v\(currentMarketingVersion) (Build \(currentBuildVersion))"
    }

    var currentSemanticVersion: SemanticVersion {
        SemanticVersion(parsing: currentMarketingVersion, fallbackBuild: Int(currentBuildVersion))
            ?? SemanticVersion(parsing: "0")!
    }

    func checkForUpdatesInBackgroundIfNeeded() {
        guard isDMGDistribution else { return }
        let defaults = UserDefaults.standard
        let autoCheckEnabled = defaults.object(forKey: Self.autoCheckDefaultsKey) as? Bool ?? true
        guard autoCheckEnabled else { return }

        if let lastChecked = defaults.object(forKey: Self.lastCheckDefaultsKey) as? Date,
           Date.now.timeIntervalSince(lastChecked) < Self.minimumBackgroundCheckInterval {
            return
        }

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            self.checkForUpdates(userInitiated: false)
        }
    }

    func checkForUpdates(userInitiated: Bool) {
        guard isDMGDistribution else {
            if userInitiated {
                state = .failed(message: MacUpdateError.appStoreManaged.localizedDescription, release: nil)
            }
            return
        }

        switch state {
        case .checking, .downloading, .installing, .readyToRelaunch:
            return
        default:
            break
        }

        activeCheckTask?.cancel()
        if userInitiated {
            state = .checking
        }

        let currentVersion = currentSemanticVersion
        let currentDisplay = currentVersionDisplay
        let skippedTag = UserDefaults.standard.string(forKey: Self.skippedVersionDefaultsKey)

        activeCheckTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let latestDMGRelease = try await Self.fetchLatestDMGRelease()
                guard !Task.isCancelled else { return }

                let now = Date.now
                self.lastCheckedDate = now
                UserDefaults.standard.set(now, forKey: Self.lastCheckDefaultsKey)

                if let release = latestDMGRelease, release.version > currentVersion {
                    if !userInitiated && skippedTag == release.tagName {
                        self.state = .upToDate(currentVersion: currentDisplay, checkedAt: now)
                        return
                    }
                    self.state = .updateAvailable(release)
                    if !userInitiated {
                        self.onPresentUpdaterWindow?()
                    }
                } else if userInitiated {
                    self.state = .upToDate(currentVersion: currentDisplay, checkedAt: now)
                }
            } catch {
                guard !Task.isCancelled else { return }
                if userInitiated {
                    self.state = .failed(message: error.localizedDescription, release: nil)
                }
            }
        }
    }

    func skipVersion(_ release: MacReleaseInfo) {
        UserDefaults.standard.set(release.tagName, forKey: Self.skippedVersionDefaultsKey)
        state = .upToDate(currentVersion: currentVersionDisplay, checkedAt: Date.now)
    }

    func downloadAndInstall(_ release: MacReleaseInfo) {
        guard isDMGDistribution else { return }
        switch state {
        case .downloading, .installing:
            return
        default:
            break
        }

        UserDefaults.standard.removeObject(forKey: Self.skippedVersionDefaultsKey)
        showRelaunchPrompt = false
        state = .downloading(release: release, bytesWritten: 0, totalBytes: release.dmgSizeBytes)

        let expectedBundleID = Bundle.main.bundleIdentifier
        let runningAppURL = Bundle.main.bundleURL

        activeInstallTask?.cancel()
        activeInstallTask = Task { @MainActor [weak self] in
            guard let self else { return }
            var downloadedDMGURL: URL?
            var keepDMGForManualInstall = false

            defer {
                self.activeDownloadTask = nil
                self.activeDownloadSession?.invalidateAndCancel()
                self.activeDownloadSession = nil
                if !keepDMGForManualInstall, let dmgURL = downloadedDMGURL {
                    try? FileManager.default.removeItem(at: dmgURL)
                }
            }

            do {
                guard Self.isAllowedDownloadURL(release.dmgDownloadURL) else {
                    throw MacUpdateError.invalidDownloadURL
                }

                let dmgURL = try await self.downloadDMG(for: release)
                downloadedDMGURL = dmgURL

                try Task.checkCancellation()

                if let expectedDigest = release.sha256Digest {
                    self.state = .installing(release: release, step: "Verifying download integrity…")
                    let valid = try await Task.detached(priority: .userInitiated) {
                        try Self.verifySHA256(fileURL: dmgURL, expectedDigest: expectedDigest)
                    }.value
                    guard valid else {
                        throw MacUpdateError.checksumMismatch
                    }
                }

                if MacDistributionDetector.isSandboxed {
                    keepDMGForManualInstall = true
                    NSWorkspace.shared.open(dmgURL)
                    self.state = .openedDMGForManualInstall(
                        release: release,
                        dmgURL: dmgURL,
                        reason: MacUpdateError.sandboxRestricted(dmgURL: dmgURL).localizedDescription
                    )
                    return
                }

                self.state = .installing(release: release, step: "Mounting \(release.dmgAssetName)…")
                let reportStep: @Sendable (String) -> Void = { [weak self] step in
                    let manager = self
                    Task { @MainActor in
                        manager?.state = .installing(release: release, step: step)
                    }
                }
                let installedURL = try await Task.detached(priority: .userInitiated) {
                    try Self.mountExtractAndInstall(
                        dmgURL: dmgURL,
                        runningAppURL: runningAppURL,
                        expectedBundleIdentifier: expectedBundleID,
                        reportStep: reportStep
                    )
                }.value

                self.state = .readyToRelaunch(release: release, installedAppURL: installedURL)
                self.showRelaunchPrompt = true
            } catch is CancellationError {
                self.state = .updateAvailable(release)
            } catch MacUpdateError.downloadCancelled {
                self.state = .updateAvailable(release)
            } catch MacUpdateError.sandboxRestricted(let dmgURL) {
                keepDMGForManualInstall = true
                NSWorkspace.shared.open(dmgURL)
                self.state = .openedDMGForManualInstall(
                    release: release,
                    dmgURL: dmgURL,
                    reason: MacUpdateError.sandboxRestricted(dmgURL: dmgURL).localizedDescription
                )
            } catch {
                self.state = .failed(message: error.localizedDescription, release: release)
            }
        }
    }

    func cancelActiveDownload() {
        activeDownloadTask?.cancel()
        activeInstallTask?.cancel()
        if case .downloading(let release, _, _) = state {
            state = .updateAvailable(release)
        }
    }

    func relaunchInstalledApp() {
        guard case .readyToRelaunch(_, let installedAppURL) = state else { return }
        showRelaunchPrompt = false
        pendingRelaunchAppURL = installedAppURL
        pendingRelaunchRequestedAt = Date.now
        NSApp.terminate(nil)
    }

    func clearPendingRelaunchIfTerminationCancelled() {
        pendingRelaunchAppURL = nil
        pendingRelaunchRequestedAt = nil
    }

    /// Invoked from `NSApplicationDelegate.applicationWillTerminate(_:)` so unsaved-document
    /// prompts complete cleanly before relaunching into the updated bundle.
    func launchPendingRelaunchIfNeeded() {
        guard let targetAppURL = pendingRelaunchAppURL,
              let requestedAt = pendingRelaunchRequestedAt,
              Date.now.timeIntervalSince(requestedAt) < 300 else {
            pendingRelaunchAppURL = nil
            pendingRelaunchRequestedAt = nil
            return
        }
        pendingRelaunchAppURL = nil
        pendingRelaunchRequestedAt = nil

        let pid = ProcessInfo.processInfo.processIdentifier
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c",
            "while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; open -n \"$2\"",
            "_",
            String(pid),
            targetAppURL.path
        ]
        process.standardInput = nil
        process.standardOutput = nil
        process.standardError = nil
        try? process.run()
    }

    // MARK: - Networking & Release Selection

    private func downloadDMG(for release: MacReleaseInfo) async throws -> URL {
        let delegate = DMGDownloadDelegate { [weak self] written, expected in
            let total = expected > 0 ? expected : release.dmgSizeBytes
            Task { @MainActor [weak self] in
                guard let self else { return }
                if case .downloading = self.state {
                    self.state = .downloading(release: release, bytesWritten: written, totalBytes: total)
                }
            }
        }

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 600
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        self.activeDownloadSession = session

        var request = URLRequest(url: release.dmgDownloadURL)
        request.setValue("BunnyPad/\(currentMarketingVersion) (macOS)", forHTTPHeaderField: "User-Agent")

        return try await withCheckedThrowingContinuation { continuation in
            delegate.setContinuation(continuation)
            let task = session.downloadTask(with: request)
            self.activeDownloadTask = task
            task.resume()
        }
    }

    private nonisolated static func isAllowedDownloadURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else {
            return false
        }
        return host == "github.com"
            || host.hasSuffix(".github.com")
            || host.hasSuffix(".githubusercontent.com")
    }

    private nonisolated static func fetchLatestDMGRelease() async throws -> MacReleaseInfo? {
        var request = URLRequest(url: releasesAPIURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("BunnyPad-macOS-Updater", forHTTPHeaderField: "User-Agent")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 20

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw MacUpdateError.invalidResponse
        }
        if http.statusCode == 403 || http.statusCode == 429 {
            throw MacUpdateError.rateLimited
        }
        guard (200...299).contains(http.statusCode) else {
            throw MacUpdateError.invalidResponse
        }

        let releases = try JSONDecoder().decode([GitHubReleaseDTO].self, from: data)
        let isoFormatter = ISO8601DateFormatter()

        var bestRelease: MacReleaseInfo?

        for dto in releases {
            guard !dto.draft, !dto.prerelease else { continue }
            guard let dmgAsset = selectBestDMGAsset(from: dto.assets),
                  let downloadURL = URL(string: dmgAsset.browserDownloadURL),
                  isAllowedDownloadURL(downloadURL),
                  let pageURL = URL(string: dto.htmlURL) else {
                continue
            }

            let version = SemanticVersion(parsing: dto.tagName)
                ?? dto.name.flatMap { SemanticVersion(parsing: $0) }
                ?? SemanticVersion(parsing: dmgAsset.name)
            guard let version else { continue }

            let title = (dto.name?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
                ?? "BunnyPad \(dto.tagName)"
            let notes = dto.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let publishedAt = dto.publishedAt.flatMap { isoFormatter.date(from: $0) }

            let candidate = MacReleaseInfo(
                tagName: dto.tagName,
                version: version,
                title: title,
                releaseNotes: notes.isEmpty ? "No release notes were provided for this release." : notes,
                publishedAt: publishedAt,
                releasePageURL: pageURL,
                dmgAssetName: dmgAsset.name,
                dmgDownloadURL: downloadURL,
                dmgSizeBytes: dmgAsset.size,
                sha256Digest: parseSHA256Digest(dmgAsset.digest)
            )

            if let existing = bestRelease {
                if candidate.version > existing.version {
                    bestRelease = candidate
                }
            } else {
                bestRelease = candidate
            }
        }

        return bestRelease
    }

    private nonisolated static func selectBestDMGAsset(from assets: [GitHubAssetDTO]) -> GitHubAssetDTO? {
        let dmgAssets = assets.filter { $0.name.lowercased().hasSuffix(".dmg") }
        guard !dmgAssets.isEmpty else { return nil }
        if dmgAssets.count == 1 { return dmgAssets[0] }

        func score(_ asset: GitHubAssetDTO) -> Int {
            let name = asset.name.lowercased()
            var points = 0
            if name.contains("bunnypad") { points += 2 }
            if name.contains("universal") { points += 5 }
            #if arch(arm64)
            if name.contains("arm64") || name.contains("apple-silicon") || name.contains("applesilicon") {
                points += 10
            }
            if name.contains("x86_64") || name.contains("intel") || name.contains("amd64") {
                points -= 10
            }
            #elseif arch(x86_64)
            if name.contains("x86_64") || name.contains("intel") || name.contains("amd64") {
                points += 10
            }
            if name.contains("arm64") || name.contains("apple-silicon") || name.contains("applesilicon") {
                points -= 10
            }
            #endif
            return points
        }

        return dmgAssets.max { score($0) < score($1) }
    }

    private nonisolated static func parseSHA256Digest(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.hasPrefix("sha256:") {
            let hex = String(trimmed.dropFirst("sha256:".count))
            return hex.count == 64 ? hex : nil
        }
        return nil
    }

    private nonisolated static func verifySHA256(fileURL: URL, expectedDigest: String) throws -> Bool {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 1024 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        let digestHex = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        return digestHex == expectedDigest.lowercased()
    }

    // MARK: - DMG Mounting & Installation

    private nonisolated static func mountExtractAndInstall(
        dmgURL: URL,
        runningAppURL: URL,
        expectedBundleIdentifier: String?,
        reportStep: @escaping @Sendable (String) -> Void
    ) throws -> URL {
        let fm = FileManager.default
        let workDir = fm.temporaryDirectory
            .appendingPathComponent("BunnyPadUpdater-Work-\(UUID().uuidString)", isDirectory: true)
        let mountRoot = workDir.appendingPathComponent("Mount", isDirectory: true)
        let stagedDir = workDir.appendingPathComponent("Staged", isDirectory: true)
        try fm.createDirectory(at: mountRoot, withIntermediateDirectories: true)
        try fm.createDirectory(at: stagedDir, withIntermediateDirectories: true)

        var mountedVolumeURL: URL?

        defer {
            if let volume = mountedVolumeURL {
                _ = try? runProcess(
                    executable: "/usr/bin/hdiutil",
                    arguments: ["detach", volume.path, "-force"]
                )
            }
            try? fm.removeItem(at: workDir)
        }

        // 1. Mount DMG silently.
        let attachResult: (status: Int32, stdout: Data, stderr: String)
        do {
            attachResult = try runProcess(
                executable: "/usr/bin/hdiutil",
                arguments: [
                    "attach", dmgURL.path,
                    "-nobrowse",
                    "-readonly",
                    "-noverify",
                    "-noautoopen",
                    "-plist",
                    "-mountrandom", mountRoot.path
                ]
            )
        } catch {
            throw MacUpdateError.sandboxRestricted(dmgURL: dmgURL)
        }

        guard attachResult.status == 0,
              let mountPoint = extractMountPoint(fromHdiutilPlist: attachResult.stdout) else {
            let message = attachResult.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw MacUpdateError.mountFailed(message.isEmpty ? "hdiutil exited with code \(attachResult.status)" : message)
        }

        let volumeURL = URL(fileURLWithPath: mountPoint, isDirectory: true)
        mountedVolumeURL = volumeURL

        // 2. Locate and validate the .app bundle inside the DMG.
        reportStep("Extracting BunnyPad from disk image…")
        guard let sourceAppURL = findAppBundle(in: volumeURL, expectedBundleIdentifier: expectedBundleIdentifier) else {
            throw MacUpdateError.appBundleNotFoundInDMG
        }

        try validateAppBundle(at: sourceAppURL, expectedBundleIdentifier: expectedBundleIdentifier)

        // 3. Copy the .app out of the mounted DMG into a local staging folder.
        let stagedAppURL = stagedDir.appendingPathComponent(sourceAppURL.lastPathComponent, isDirectory: true)
        let dittoResult = try runProcess(
            executable: "/usr/bin/ditto",
            arguments: [sourceAppURL.path, stagedAppURL.path]
        )
        guard dittoResult.status == 0 else {
            let msg = dittoResult.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw MacUpdateError.installFailed(msg.isEmpty ? "Failed to extract app bundle." : msg)
        }

        // Clear quarantine flag on the staged bundle before moving it into place.
        _ = try? runProcess(
            executable: "/usr/bin/xattr",
            arguments: ["-dr", "com.apple.quarantine", stagedAppURL.path]
        )

        // 4. Determine destination path and replace the installed app.
        let destinationURL = resolveDestinationAppURL(
            runningAppURL: runningAppURL,
            newAppName: sourceAppURL.lastPathComponent
        )
        let destinationParent = destinationURL.deletingLastPathComponent()

        reportStep("Installing to \(destinationURL.path)…")
        if fm.isWritableFile(atPath: destinationParent.path) &&
            (!fm.fileExists(atPath: destinationURL.path) || fm.isWritableFile(atPath: destinationURL.path)) {
            if fm.fileExists(atPath: destinationURL.path) {
                _ = try fm.replaceItemAt(
                    destinationURL,
                    withItemAt: stagedAppURL,
                    backupItemName: nil,
                    options: [.usingNewMetadataOnly]
                )
            } else {
                try fm.moveItem(at: stagedAppURL, to: destinationURL)
            }
        } else {
            try installWithAdministratorPrivileges(stagedAppURL: stagedAppURL, destinationURL: destinationURL)
        }

        return destinationURL
    }

    private nonisolated static func resolveDestinationAppURL(runningAppURL: URL, newAppName: String) -> URL {
        let path = runningAppURL.path
        let isTranslocated = path.contains("/AppTranslocation/")
        let isOnMountedVolume = path.hasPrefix("/Volumes/")
        let isInsideDerivedData = path.contains("/DerivedData/")

        if isTranslocated || isOnMountedVolume {
            return URL(fileURLWithPath: "/Applications", isDirectory: true)
                .appendingPathComponent(newAppName, isDirectory: true)
        }
        if isInsideDerivedData {
            return runningAppURL
        }
        return runningAppURL
    }

    private nonisolated static func findAppBundle(in volumeURL: URL, expectedBundleIdentifier: String?) -> URL? {
        let fm = FileManager.default
        guard let topLevel = try? fm.contentsOfDirectory(
            at: volumeURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }

        let appBundles = topLevel.filter { $0.pathExtension.lowercased() == "app" }
        if let expectedID = expectedBundleIdentifier {
            if let matchingID = appBundles.first(where: { bundleIdentifier(at: $0) == expectedID }) {
                return matchingID
            }
        }
        if let namedBunnyPad = appBundles.first(where: { $0.lastPathComponent.lowercased().contains("bunnypad") }) {
            return namedBunnyPad
        }
        return appBundles.first
    }

    private nonisolated static func bundleIdentifier(at appURL: URL) -> String? {
        let plistURL = appURL
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }
        return dict["CFBundleIdentifier"] as? String
    }

    private nonisolated static func validateAppBundle(at appURL: URL, expectedBundleIdentifier: String?) throws {
        let plistURL = appURL
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let executable = dict["CFBundleExecutable"] as? String,
              !executable.isEmpty else {
            throw MacUpdateError.appBundleNotFoundInDMG
        }

        if let expected = expectedBundleIdentifier,
           let found = dict["CFBundleIdentifier"] as? String,
           !found.isEmpty,
           found != expected {
            throw MacUpdateError.bundleIdentifierMismatch(expected: expected, found: found)
        }
    }

    private nonisolated static func extractMountPoint(fromHdiutilPlist data: Data) -> String? {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]] else {
            return nil
        }
        for entity in entities {
            if let mountPoint = entity["mount-point"] as? String, !mountPoint.isEmpty {
                return mountPoint
            }
        }
        return nil
    }

    private nonisolated static func installWithAdministratorPrivileges(stagedAppURL: URL, destinationURL: URL) throws {
        func shellQuote(_ str: String) -> String {
            "'" + str.replacingOccurrences(of: "'", with: "'\\''") + "'"
        }

        let staged = shellQuote(stagedAppURL.path)
        let dest = shellQuote(destinationURL.path)
        let backup = shellQuote(destinationURL.path + ".bunnypad-backup-\(UUID().uuidString)")
        let shellScript = """
        if [ -e \(dest) ]; then mv \(dest) \(backup); fi && \
        /usr/bin/ditto \(staged) \(dest) && \
        rm -rf \(backup) || \
        (if [ -e \(backup) ]; then rm -rf \(dest); mv \(backup) \(dest); fi; exit 1)
        """
        let escapedForAppleScript = shellScript
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let appleScript = "do shell script \"\(escapedForAppleScript)\" with administrator privileges"

        let result = try runProcess(
            executable: "/usr/bin/osascript",
            arguments: ["-e", appleScript]
        )
        guard result.status == 0 else {
            let err = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw MacUpdateError.installFailed(err.isEmpty ? "Administrator installation was cancelled or failed." : err)
        }
    }

    private nonisolated static func runProcess(
        executable: String,
        arguments: [String]
    ) throws -> (status: Int32, stdout: Data, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        // Auto-accept any DMG license prompt if encountered.
        let stdinPipe = Pipe()
        process.standardInput = stdinPipe

        try process.run()
        if executable == "/usr/bin/hdiutil" {
            stdinPipe.fileHandleForWriting.write(Data("Y\n".utf8))
        }
        try? stdinPipe.fileHandleForWriting.close()

        let outData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        let errString = String(data: errData, encoding: .utf8) ?? ""
        return (process.terminationStatus, outData, errString)
    }
}
#endif
