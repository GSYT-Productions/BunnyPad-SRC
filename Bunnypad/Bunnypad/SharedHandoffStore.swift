import Foundation
import WidgetKit
#if os(macOS)
import AppKit
import os
#endif

enum SharedStorageConstants {
    static let appGroupIdentifier = "group.com.charasoft.bunnypad"
    static let widgetKind = "com.charasoft.bunnypad.quick-note-widget"
    static let darwinMailboxNotificationName = "com.charasoft.bunnypad.controlMailboxUpdated"

    static let appClipDraftJSONFilename = "AppClipPreservedDraft.json"
    static let appClipCompanionTextFilename = "AppClipPreservedNote.txt"
    static let controlMailboxFilename = "control_mailbox.json"
    static let widgetStateFilename = "widget_state.json"

    static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupIdentifier) ?? UserDefaults.standard
    }

    static var sharedContainerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)
    }

    static func appSupportSubdirectory(_ name: String) -> URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = base
            .appendingPathComponent("BunnyPad", isDirectory: true)
            .appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func postDarwinMailboxNotification() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(darwinMailboxNotificationName as CFString),
            nil,
            nil,
            true
        )
    }
}

struct AppClipPreservedDraft: Codable, Equatable {
    let revisionID: String
    let title: String
    let text: String
    let savedAt: Date
}

enum AppClipHandoffStore {
    static func readPendingDraft() -> AppClipPreservedDraft? {
        let suite = SharedStorageConstants.sharedDefaults

        let readFallback: (URL?) -> AppClipPreservedDraft? = { containerURL in
            if suite.bool(forKey: "appClipHasPreservedWork"),
               let savedText = suite.string(forKey: "appClipPreservedNoteText"),
               !savedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let savedTitle = suite.string(forKey: "appClipPreservedNoteTitle") ?? "Preserved App Clip Note"
                let savedDate = suite.object(forKey: "appClipPreservedNoteDate") as? Date ?? Date.now
                let revision = suite.string(forKey: "appClipPreservedNoteRevision")
                    ?? "legacy-defaults-\(Int(savedDate.timeIntervalSince1970))-\(savedText.utf8.count)"
                return AppClipPreservedDraft(
                    revisionID: revision,
                    title: savedTitle,
                    text: savedText,
                    savedAt: savedDate
                )
            }

            if let containerURL {
                let companionURL = containerURL.appendingPathComponent(SharedStorageConstants.appClipCompanionTextFilename)
                if let fileText = try? String(contentsOf: companionURL, encoding: .utf8),
                   !fileText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let modDate = (try? companionURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date.now
                    let savedTitle = suite.string(forKey: "appClipPreservedNoteTitle") ?? "Preserved App Clip Note"
                    let revision = suite.string(forKey: "appClipPreservedNoteRevision")
                        ?? "legacy-txt-\(Int(modDate.timeIntervalSince1970))-\(fileText.utf8.count)"
                    return AppClipPreservedDraft(
                        revisionID: revision,
                        title: savedTitle,
                        text: fileText,
                        savedAt: modDate
                    )
                }
            }

            return nil
        }

        guard let containerURL = SharedStorageConstants.sharedContainerURL else {
            return readFallback(nil)
        }

        let jsonURL = containerURL.appendingPathComponent(SharedStorageConstants.appClipDraftJSONFilename)
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinatorError: NSError?
        var draft: AppClipPreservedDraft?

        coordinator.coordinate(readingItemAt: jsonURL, options: [], error: &coordinatorError) { coordinatedURL in
            if let data = try? Data(contentsOf: coordinatedURL),
               let decoded = try? JSONDecoder().decode(AppClipPreservedDraft.self, from: data),
               !decoded.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                draft = decoded
            } else {
                draft = readFallback(containerURL)
            }
        }

        if coordinatorError != nil {
            if let data = try? Data(contentsOf: jsonURL),
               let decoded = try? JSONDecoder().decode(AppClipPreservedDraft.self, from: data),
               !decoded.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return decoded
            }
            return readFallback(containerURL)
        }

        return draft
    }

    static func acknowledgeDraft(revisionID: String) {
        let suite = SharedStorageConstants.sharedDefaults

        let currentRevisionInDefaults: () -> String? = {
            if let explicit = suite.string(forKey: "appClipPreservedNoteRevision") {
                return explicit
            }
            if suite.bool(forKey: "appClipHasPreservedWork"),
               let savedText = suite.string(forKey: "appClipPreservedNoteText") {
                let savedDate = suite.object(forKey: "appClipPreservedNoteDate") as? Date ?? Date.now
                return "legacy-defaults-\(Int(savedDate.timeIntervalSince1970))-\(savedText.utf8.count)"
            }
            return nil
        }

        let clearDefaults = {
            suite.removeObject(forKey: "appClipHasPreservedWork")
            suite.removeObject(forKey: "appClipPreservedNoteRevision")
            suite.removeObject(forKey: "appClipPreservedNoteTitle")
            suite.removeObject(forKey: "appClipPreservedNoteText")
            suite.removeObject(forKey: "appClipPreservedNoteDate")
        }

        guard let containerURL = SharedStorageConstants.sharedContainerURL else {
            if currentRevisionInDefaults() == revisionID {
                clearDefaults()
            }
            return
        }

        let jsonURL = containerURL.appendingPathComponent(SharedStorageConstants.appClipDraftJSONFilename)
        let companionURL = containerURL.appendingPathComponent(SharedStorageConstants.appClipCompanionTextFilename)
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinatorError: NSError?

        let performRevisionCheckedClear: (URL) -> Void = { coordinatedJSONURL in
            var currentRevision: String?

            if let data = try? Data(contentsOf: coordinatedJSONURL),
               let decoded = try? JSONDecoder().decode(AppClipPreservedDraft.self, from: data) {
                currentRevision = decoded.revisionID
            } else if let defaultsRev = currentRevisionInDefaults() {
                currentRevision = defaultsRev
            } else if let fileText = try? String(contentsOf: companionURL, encoding: .utf8),
                      !fileText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let modDate = (try? companionURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date.now
                currentRevision = "legacy-txt-\(Int(modDate.timeIntervalSince1970))-\(fileText.utf8.count)"
            }

            guard currentRevision == revisionID else {
                return
            }

            try? FileManager.default.removeItem(at: coordinatedJSONURL)
            try? FileManager.default.removeItem(at: companionURL)
            clearDefaults()
        }

        coordinator.coordinate(writingItemAt: jsonURL, options: .forReplacing, error: &coordinatorError) { coordinatedURL in
            performRevisionCheckedClear(coordinatedURL)
        }

        if coordinatorError != nil {
            performRevisionCheckedClear(jsonURL)
        }
    }
}

struct DurableDraft: Codable, Identifiable, Equatable {
    enum Source: String, Codable, Equatable {
        case appClip
        case unsavedEditor
    }

    let id: String
    var title: String
    var text: String
    var encodingRawValue: UInt
    var hasBOM: Bool
    var lineEnding: String
    var updatedAt: Date
    var source: Source
    var appClipRevisionID: String?
    var wasActiveOnExit: Bool

    var textSnapshot: TextSnapshot {
        TextSnapshot(
            text: text,
            encoding: String.Encoding(rawValue: encodingRawValue),
            hasBOM: hasBOM,
            lineEnding: lineEnding
        )
    }

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled Draft" : trimmed
    }

    var previewText: String {
        let singleLine = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\n", with: " ")
        return singleLine.isEmpty ? "Empty draft" : String(singleLine.prefix(80))
    }
}

@MainActor
final class LocalDraftStore {
    static let shared = LocalDraftStore()

    private init() {}

    private var draftsDirectory: URL? {
        SharedStorageConstants.appSupportSubdirectory("RecoveredDrafts")
    }

    private func fileURL(for id: String) -> URL? {
        let sanitized = id.replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "..", with: "_")
        return draftsDirectory?.appendingPathComponent("\(sanitized).json")
    }

    func saveDraft(_ draft: DurableDraft) throws {
        guard let url = fileURL(for: draft.id) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let data = try JSONEncoder().encode(draft)
        try data.write(to: url, options: .atomic)
    }

    @discardableResult
    func saveDocumentAsDraft(
        _ document: NoteDocument,
        source: DurableDraft.Source = .unsavedEditor,
        wasActiveOnExit: Bool
    ) -> DurableDraft? {
        let trimmed = document.content.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let draftID = document.durableDraftID ?? UUID().uuidString
        let existing = loadDraft(id: draftID)
        let draft = DurableDraft(
            id: draftID,
            title: document.suggestedFilename,
            text: document.content.text,
            encodingRawValue: document.content.encoding.rawValue,
            hasBOM: document.content.hasBOM,
            lineEnding: document.content.lineEnding,
            updatedAt: Date.now,
            source: existing?.source ?? source,
            appClipRevisionID: existing?.appClipRevisionID,
            wasActiveOnExit: wasActiveOnExit
        )
        do {
            try saveDraft(draft)
            document.durableDraftID = draftID
            return draft
        } catch {
            return nil
        }
    }

    func loadDraft(id: String) -> DurableDraft? {
        guard let url = fileURL(for: id),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? JSONDecoder().decode(DurableDraft.self, from: data)
    }

    func loadAllDrafts() -> [DurableDraft] {
        guard let dir = draftsDirectory,
              let urls = try? FileManager.default.contentsOfDirectory(
                  at: dir,
                  includingPropertiesForKeys: nil,
                  options: [.skipsHiddenFiles]
              ) else {
            return []
        }

        return urls
            .filter { $0.pathExtension == "json" }
            .compactMap { url -> DurableDraft? in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return try? JSONDecoder().decode(DurableDraft.self, from: data)
            }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    func markActiveState(id: String, isActive: Bool) {
        guard var draft = loadDraft(id: id) else { return }
        draft.wasActiveOnExit = isActive
        try? saveDraft(draft)
    }

    func deleteDraft(id: String) {
        guard let url = fileURL(for: id) else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

struct RecentFileRecord: Codable, Identifiable, Equatable {
    let id: String
    var name: String
    var bookmarkData: Data
    var fileIdentifierData: Data?
    var lastOpened: Date
}

struct WidgetRecentFile: Codable, Identifiable, Equatable {
    let id: String
    let name: String
}

private struct WidgetStatePayload: Codable, Equatable {
    let theme: String
    let recentFiles: [WidgetRecentFile]
}

enum RecentFileOpenError: LocalizedError {
    case notFound
    case inaccessible(name: String)
    case replacedOrChanged(name: String)
    case unreadable(name: String, reason: String)

    var errorDescription: String? {
        switch self {
        case .notFound:
            return "This recent file is no longer available in BunnyPad’s recent files list."
        case .inaccessible(let name):
            return "“\(name)” could not be opened because it was moved, deleted, or BunnyPad no longer has permission to access it."
        case .replacedOrChanged(let name):
            return "“\(name)” could not be verified because a different file now occupies that location. Open the file directly using the file picker."
        case .unreadable(let name, let reason):
            return "“\(name)” could not be opened: \(reason)"
        }
    }
}

@MainActor
final class RecentFilesStore {
    static let shared = RecentFilesStore()

    private let maxRecentFiles = 10
    private var records: [RecentFileRecord] = []
    private var lastPublishedWidgetPayload: WidgetStatePayload?

    private init() {
        records = loadRecords()
        lastPublishedWidgetPayload = loadExistingWidgetStatePayload()
    }

    private var recordsFileURL: URL? {
        SharedStorageConstants.appSupportSubdirectory("State")?.appendingPathComponent("recent_files.json")
    }

    func recordOpenedFile(url: URL, alreadyAccessingSecurityScope: Bool = false) {
        let didStartScope = alreadyAccessingSecurityScope ? false : url.startAccessingSecurityScopedResource()
        defer {
            if didStartScope {
                url.stopAccessingSecurityScopedResource()
            }
        }

        guard let bookmarkData = createBookmarkData(for: url) else {
            return
        }

        let fileIdentifierData = Self.captureFileIdentifierData(for: url)
        let filename = url.lastPathComponent
        let standardizedPath = url.standardizedFileURL.path

        records = loadRecords()

        if let existingIndex = records.firstIndex(where: { existing in
            if let fileIdentifierData, let existingID = existing.fileIdentifierData {
                return existingID == fileIdentifierData
            }
            if let resolved = resolveBookmarkURLWithoutAccess(existing.bookmarkData) {
                return resolved.standardizedFileURL.path == standardizedPath
            }
            return false
        }) {
            var updated = records.remove(at: existingIndex)
            updated.name = filename
            updated.bookmarkData = bookmarkData
            updated.fileIdentifierData = fileIdentifierData ?? updated.fileIdentifierData
            updated.lastOpened = Date.now
            records.insert(updated, at: 0)
        } else {
            let record = RecentFileRecord(
                id: UUID().uuidString,
                name: filename,
                bookmarkData: bookmarkData,
                fileIdentifierData: fileIdentifierData,
                lastOpened: Date.now
            )
            records.insert(record, at: 0)
        }

        if records.count > maxRecentFiles {
            records = Array(records.prefix(maxRecentFiles))
        }

        saveRecords()
        publishWidgetState(theme: currentTheme())
    }

    func publishThemeToWidget(_ theme: String) {
        publishWidgetState(theme: theme)
    }

    func openRecentFileOnIOS(id: String) -> Result<(snapshot: TextSnapshot, filename: String), RecentFileOpenError> {
        records = loadRecords()
        guard let index = records.firstIndex(where: { $0.id == id }) else {
            return .failure(.notFound)
        }
        let record = records[index]

        var isStale = false
        guard let resolvedURL = try? URL(
            resolvingBookmarkData: record.bookmarkData,
            options: [.withoutUI],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            return .failure(.inaccessible(name: record.name))
        }

        let didStartScope = resolvedURL.startAccessingSecurityScopedResource()
        defer {
            if didStartScope {
                resolvedURL.stopAccessingSecurityScopedResource()
            }
        }

        guard (try? resolvedURL.checkResourceIsReachable()) == true else {
            return .failure(.inaccessible(name: record.name))
        }

        if let expectedID = record.fileIdentifierData {
            guard let currentID = Self.captureFileIdentifierData(for: resolvedURL),
                  currentID == expectedID else {
                return .failure(.replacedOrChanged(name: record.name))
            }
        }

        do {
            let data = try Data(contentsOf: resolvedURL)
            let snapshot = try TextSnapshot.decode(data)
            refreshRecordAfterOpen(index: index, resolvedURL: resolvedURL, isStale: isStale)
            return .success((snapshot: snapshot, filename: resolvedURL.lastPathComponent))
        } catch {
            return .failure(.unreadable(name: record.name, reason: error.localizedDescription))
        }
    }

    #if os(macOS)
    func resolveRecentFileForMacOS(id: String) -> Result<(url: URL, didStartSecurityScope: Bool), RecentFileOpenError> {
        records = loadRecords()
        guard let index = records.firstIndex(where: { $0.id == id }) else {
            return .failure(.notFound)
        }
        let record = records[index]

        var isStale = false
        let resolvedURL: URL?
        if let scopedURL = try? URL(
            resolvingBookmarkData: record.bookmarkData,
            options: [.withSecurityScope, .withoutUI],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) {
            resolvedURL = scopedURL
        } else if let plainURL = try? URL(
            resolvingBookmarkData: record.bookmarkData,
            options: [.withoutUI],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) {
            resolvedURL = plainURL
        } else {
            resolvedURL = nil
        }

        guard let resolvedURL else {
            return .failure(.inaccessible(name: record.name))
        }

        let didStartScope = resolvedURL.startAccessingSecurityScopedResource()

        guard (try? resolvedURL.checkResourceIsReachable()) == true else {
            if didStartScope {
                resolvedURL.stopAccessingSecurityScopedResource()
            }
            return .failure(.inaccessible(name: record.name))
        }

        if let expectedID = record.fileIdentifierData {
            guard let currentID = Self.captureFileIdentifierData(for: resolvedURL),
                  currentID == expectedID else {
                if didStartScope {
                    resolvedURL.stopAccessingSecurityScopedResource()
                }
                return .failure(.replacedOrChanged(name: record.name))
            }
        }

        refreshRecordAfterOpen(index: index, resolvedURL: resolvedURL, isStale: isStale)
        return .success((url: resolvedURL, didStartSecurityScope: didStartScope))
    }
    #endif

    private func refreshRecordAfterOpen(index: Int, resolvedURL: URL, isStale: Bool) {
        guard records.indices.contains(index) else { return }
        var updated = records.remove(at: index)
        updated.name = resolvedURL.lastPathComponent
        updated.lastOpened = Date.now
        if isStale, let freshBookmark = createBookmarkData(for: resolvedURL) {
            updated.bookmarkData = freshBookmark
        }
        if let freshID = Self.captureFileIdentifierData(for: resolvedURL) {
            updated.fileIdentifierData = freshID
        }
        records.insert(updated, at: 0)
        saveRecords()
        publishWidgetState(theme: currentTheme())
    }

    private func createBookmarkData(for url: URL) -> Data? {
        #if os(macOS)
        if let scoped = try? url.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            return scoped
        }
        return try? url.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        #else
        return try? url.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        #endif
    }

    private func resolveBookmarkURLWithoutAccess(_ bookmarkData: Data) -> URL? {
        var isStale = false
        #if os(macOS)
        return (try? URL(
            resolvingBookmarkData: bookmarkData,
            options: [.withSecurityScope, .withoutUI, .withoutMounting],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )) ?? (try? URL(
            resolvingBookmarkData: bookmarkData,
            options: [.withoutUI, .withoutMounting],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ))
        #else
        return try? URL(
            resolvingBookmarkData: bookmarkData,
            options: [.withoutUI, .withoutMounting],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
        #endif
    }

    private static func captureFileIdentifierData(for url: URL) -> Data? {
        guard let values = try? url.resourceValues(forKeys: [.fileResourceIdentifierKey]),
              let identifier = values.fileResourceIdentifier else {
            return nil
        }
        if let data = identifier as? Data {
            return data
        }
        if let nsData = identifier as? NSData {
            return nsData as Data
        }
        return try? NSKeyedArchiver.archivedData(withRootObject: identifier, requiringSecureCoding: true)
    }

    private func currentTheme() -> String {
        let theme = UserDefaults.standard.string(forKey: "appTheme")
            ?? SharedStorageConstants.sharedDefaults.string(forKey: "appTheme")
            ?? "gradient"
        return theme.isEmpty ? "gradient" : theme
    }

    private func loadRecords() -> [RecentFileRecord] {
        guard let url = recordsFileURL,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([RecentFileRecord].self, from: data) else {
            return []
        }
        return decoded
    }

    private func saveRecords() {
        guard let url = recordsFileURL,
              let data = try? JSONEncoder().encode(records) else {
            return
        }
        try? data.write(to: url, options: .atomic)
    }

    private func loadExistingWidgetStatePayload() -> WidgetStatePayload? {
        guard let containerURL = SharedStorageConstants.sharedContainerURL else { return nil }
        let stateURL = containerURL.appendingPathComponent(SharedStorageConstants.widgetStateFilename)
        guard FileManager.default.fileExists(atPath: stateURL.path),
              let data = try? Data(contentsOf: stateURL),
              let payload = try? JSONDecoder().decode(WidgetStatePayload.self, from: data) else {
            return nil
        }
        return payload
    }

    private func publishWidgetState(theme: String) {
        let widgetItems = records.prefix(5).map { WidgetRecentFile(id: $0.id, name: $0.name) }
        let payload = WidgetStatePayload(theme: theme, recentFiles: widgetItems)
        guard payload != lastPublishedWidgetPayload else { return }
        lastPublishedWidgetPayload = payload

        let suite = SharedStorageConstants.sharedDefaults
        suite.set(theme, forKey: "appTheme")
        if let encodedItems = try? JSONEncoder().encode(widgetItems) {
            suite.set(encodedItems, forKey: "recentFiles")
        }

        if let containerURL = SharedStorageConstants.sharedContainerURL,
           let encodedPayload = try? JSONEncoder().encode(payload) {
            let stateURL = containerURL.appendingPathComponent(SharedStorageConstants.widgetStateFilename)
            let coordinator = NSFileCoordinator(filePresenter: nil)
            var coordinatorError: NSError?
            coordinator.coordinate(writingItemAt: stateURL, options: .forReplacing, error: &coordinatorError) { coordinatedURL in
                try? encodedPayload.write(to: coordinatedURL, options: .atomic)
            }
            if coordinatorError != nil {
                try? encodedPayload.write(to: stateURL, options: .atomic)
            }
        }

        WidgetCenter.shared.reloadTimelines(ofKind: SharedStorageConstants.widgetKind)
    }
}

struct ControlMailboxRequest: Codable, Equatable {
    enum Kind: String, Codable, Equatable {
        case newQuickNote
        case openRecentFile
    }

    let id: String
    let kind: Kind
    let recentFileID: String?
    let createdAt: Date

    static func newQuickNote(id: String = UUID().uuidString, createdAt: Date = Date.now) -> ControlMailboxRequest {
        ControlMailboxRequest(id: id, kind: .newQuickNote, recentFileID: nil, createdAt: createdAt)
    }

    static func openRecentFile(id: String = UUID().uuidString, recentFileID: String, createdAt: Date = Date.now) -> ControlMailboxRequest {
        ControlMailboxRequest(id: id, kind: .openRecentFile, recentFileID: recentFileID, createdAt: createdAt)
    }
}

enum ControlMailboxStore {
    private static let defaultsKey = "controlMailboxRequest"

    static func writeRequest(_ request: ControlMailboxRequest) {
        guard let encoded = try? JSONEncoder().encode(request) else { return }
        let suite = SharedStorageConstants.sharedDefaults

        if let containerURL = SharedStorageConstants.sharedContainerURL {
            let mailboxURL = containerURL.appendingPathComponent(SharedStorageConstants.controlMailboxFilename)
            let coordinator = NSFileCoordinator(filePresenter: nil)
            var coordinatorError: NSError?
            coordinator.coordinate(writingItemAt: mailboxURL, options: .forReplacing, error: &coordinatorError) { coordinatedURL in
                try? encoded.write(to: coordinatedURL, options: .atomic)
                suite.set(encoded, forKey: defaultsKey)
            }
            if coordinatorError != nil {
                try? encoded.write(to: mailboxURL, options: .atomic)
                suite.set(encoded, forKey: defaultsKey)
            }
        } else {
            suite.set(encoded, forKey: defaultsKey)
        }

        SharedStorageConstants.postDarwinMailboxNotification()
    }

    static func peekPendingRequest() -> ControlMailboxRequest? {
        let suite = SharedStorageConstants.sharedDefaults

        let readDefaultsFallback: () -> ControlMailboxRequest? = {
            if let data = suite.data(forKey: defaultsKey),
               let decoded = try? JSONDecoder().decode(ControlMailboxRequest.self, from: data) {
                return decoded
            }
            if let legacyID = suite.string(forKey: "controlQuickNoteRequest") ?? UserDefaults.standard.string(forKey: "controlQuickNoteRequest"),
               !legacyID.isEmpty {
                return ControlMailboxRequest.newQuickNote(id: "legacy-\(legacyID)")
            }
            return nil
        }

        guard let containerURL = SharedStorageConstants.sharedContainerURL else {
            return readDefaultsFallback()
        }

        let mailboxURL = containerURL.appendingPathComponent(SharedStorageConstants.controlMailboxFilename)
        guard FileManager.default.fileExists(atPath: mailboxURL.path) else {
            return readDefaultsFallback()
        }

        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinatorError: NSError?
        var pending: ControlMailboxRequest?

        coordinator.coordinate(readingItemAt: mailboxURL, options: [], error: &coordinatorError) { coordinatedURL in
            if let data = try? Data(contentsOf: coordinatedURL),
               let decoded = try? JSONDecoder().decode(ControlMailboxRequest.self, from: data) {
                pending = decoded
            } else {
                pending = readDefaultsFallback()
            }
        }

        if coordinatorError != nil {
            if let data = try? Data(contentsOf: mailboxURL),
               let decoded = try? JSONDecoder().decode(ControlMailboxRequest.self, from: data) {
                return decoded
            }
            return readDefaultsFallback()
        }

        return pending
    }

    static func acknowledgeRequest(id requestID: String) {
        let suite = SharedStorageConstants.sharedDefaults

        let clearLegacyIfMatching = {
            if requestID.hasPrefix("legacy-") {
                let rawID = String(requestID.dropFirst("legacy-".count))
                if suite.string(forKey: "controlQuickNoteRequest") == rawID {
                    suite.removeObject(forKey: "controlQuickNoteRequest")
                }
                if UserDefaults.standard.string(forKey: "controlQuickNoteRequest") == rawID {
                    UserDefaults.standard.removeObject(forKey: "controlQuickNoteRequest")
                }
            }
        }

        guard let containerURL = SharedStorageConstants.sharedContainerURL else {
            if let data = suite.data(forKey: defaultsKey),
               let decoded = try? JSONDecoder().decode(ControlMailboxRequest.self, from: data),
               decoded.id == requestID {
                suite.removeObject(forKey: defaultsKey)
            }
            clearLegacyIfMatching()
            return
        }

        let mailboxURL = containerURL.appendingPathComponent(SharedStorageConstants.controlMailboxFilename)
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinatorError: NSError?

        let performCheckedClear: (URL) -> Void = { coordinatedURL in
            var currentID: String?
            if let data = try? Data(contentsOf: coordinatedURL),
               let decoded = try? JSONDecoder().decode(ControlMailboxRequest.self, from: data) {
                currentID = decoded.id
            } else if let data = suite.data(forKey: defaultsKey),
                      let decoded = try? JSONDecoder().decode(ControlMailboxRequest.self, from: data) {
                currentID = decoded.id
            }

            if currentID == requestID {
                try? FileManager.default.removeItem(at: coordinatedURL)
                suite.removeObject(forKey: defaultsKey)
            }
            clearLegacyIfMatching()
        }

        coordinator.coordinate(writingItemAt: mailboxURL, options: .forReplacing, error: &coordinatorError) { coordinatedURL in
            performCheckedClear(coordinatedURL)
        }

        if coordinatorError != nil {
            performCheckedClear(mailboxURL)
        }
    }
}

@MainActor
final class AppActionCoordinator {
    static let shared = AppActionCoordinator()

    private var processedRequestIDs: Set<String> = []
    private var isDarwinObserverRegistered = false

    #if os(macOS)
    private nonisolated struct PendingQuickNoteTemplate: Sendable {
        let token: UUID
        let snapshot: TextSnapshot
    }

    var isAppFinishedLaunching = false
    private var pendingMacRequests: [ControlMailboxRequest] = []
    private nonisolated static let pendingQuickNoteTemplate = OSAllocatedUnfairLock<PendingQuickNoteTemplate?>(initialState: nil)
    #else
    private var inProcessQueue: [ControlMailboxRequest] = []
    var onPendingActionsAvailable: (() -> Void)?
    #endif

    private init() {}

    static func makeQuickNoteSnapshot() -> TextSnapshot {
        let timestamp = Date.now.formatted(date: .abbreviated, time: .shortened)
        return TextSnapshot(text: "--- Quick Note (\(timestamp)) ---\n\n")
    }

    func startObservingExtensionMailbox() {
        guard !isDarwinObserverRegistered else { return }
        isDarwinObserverRegistered = true

        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque(),
            { _, _, _, _, _ in
                Task { @MainActor in
                    AppActionCoordinator.shared.handleDarwinMailboxWakeup()
                }
            },
            SharedStorageConstants.darwinMailboxNotificationName as CFString,
            nil,
            .deliverImmediately
        )
    }

    func handleDarwinMailboxWakeup() {
        #if os(macOS)
        _ = drainPendingRequests()
        #else
        onPendingActionsAvailable?()
        #endif
    }

    func markProcessedIfNew(_ requestID: String) -> Bool {
        if processedRequestIDs.contains(requestID) {
            return false
        }
        processedRequestIDs.insert(requestID)
        if processedRequestIDs.count > 128 {
            processedRequestIDs.removeFirst()
        }
        return true
    }

    func requestNewQuickNote() {
        enqueueInProcessRequest(.newQuickNote())
    }

    func performAppIntent(recentFileID: String?) {
        let request: ControlMailboxRequest = if let recentFileID, !recentFileID.isEmpty {
            .openRecentFile(recentFileID: recentFileID)
        } else {
            .newQuickNote()
        }

        #if os(macOS)
        _ = drainPendingRequests()
        enqueueInProcessRequest(request)
        #else
        enqueueInProcessRequest(request)
        #endif
    }

    private func enqueueInProcessRequest(_ request: ControlMailboxRequest) {
        #if os(macOS)
        if isAppFinishedLaunching {
            executeMacRequest(request)
        } else {
            pendingMacRequests.append(request)
        }
        #else
        inProcessQueue.append(request)
        onPendingActionsAvailable?()
        #endif
    }

    #if os(macOS)
    nonisolated static func consumeNextNewDocumentSnapshot() -> TextSnapshot? {
        pendingQuickNoteTemplate.withLock { pending in
            guard let snapshot = pending?.snapshot else { return nil }
            pending = nil
            return snapshot
        }
    }

    @discardableResult
    func drainPendingRequests() -> Bool {
        var handledAny = false

        if !pendingMacRequests.isEmpty {
            let queued = pendingMacRequests
            pendingMacRequests.removeAll()
            for request in queued {
                if executeMacRequest(request) {
                    handledAny = true
                }
            }
        }

        if let mailboxRequest = ControlMailboxStore.peekPendingRequest() {
            let didExecute = executeMacRequest(mailboxRequest)
            ControlMailboxStore.acknowledgeRequest(id: mailboxRequest.id)
            if didExecute {
                handledAny = true
            }
        }

        return handledAny
    }

    @discardableResult
    private func executeMacRequest(_ request: ControlMailboxRequest) -> Bool {
        guard markProcessedIfNew(request.id) else {
            return false
        }

        NSApp.activate(ignoringOtherApps: true)

        switch request.kind {
        case .newQuickNote:
            let token = UUID()
            let snapshot = Self.makeQuickNoteSnapshot()
            Self.pendingQuickNoteTemplate.withLock { pending in
                pending = PendingQuickNoteTemplate(token: token, snapshot: snapshot)
            }
            NSDocumentController.shared.newDocument(nil)
            DispatchQueue.main.async {
                Self.pendingQuickNoteTemplate.withLock { pending in
                    if pending?.token == token {
                        pending = nil
                    }
                }
            }
            return true

        case .openRecentFile:
            guard let fileID = request.recentFileID, !fileID.isEmpty else {
                presentMacErrorAlert(
                    title: "Unable to Open Recent File",
                    message: RecentFileOpenError.notFound.localizedDescription
                )
                return false
            }
            switch RecentFilesStore.shared.resolveRecentFileForMacOS(id: fileID) {
            case .success(let resolved):
                NSDocumentController.shared.openDocument(withContentsOf: resolved.url, display: true) { _, _, error in
                    if resolved.didStartSecurityScope {
                        resolved.url.stopAccessingSecurityScopedResource()
                    }
                    if let error {
                        Task { @MainActor in
                            self.presentMacErrorAlert(
                                title: "Unable to Open Recent File",
                                message: error.localizedDescription
                            )
                        }
                    }
                }
                return true

            case .failure(let error):
                presentMacErrorAlert(
                    title: "Unable to Open Recent File",
                    message: error.localizedDescription
                )
                return false
            }
        }
    }

    private func presentMacErrorAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
    #else
    func peekNextInProcessRequest() -> ControlMailboxRequest? {
        inProcessQueue.first
    }

    func acknowledgeInProcessRequest(id: String) {
        inProcessQueue.removeAll { $0.id == id }
    }
    #endif
}
