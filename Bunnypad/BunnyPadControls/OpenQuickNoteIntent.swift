import AppIntents
import Foundation

enum QuickNoteDestination: String, AppEnum {
    case newNote

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Quick Note")
    static let caseDisplayRepresentations: [QuickNoteDestination: DisplayRepresentation] = [
        .newNote: "New Quick Note"
    ]
}

private struct ExtensionControlMailboxRequest: Codable {
    enum Kind: String, Codable {
        case newQuickNote
        case openRecentFile
    }

    let id: String
    let kind: Kind
    let recentFileID: String?
    let createdAt: Date
}

struct OpenQuickNoteIntent: OpenIntent {
    static let title: LocalizedStringResource = "New Quick Note"
    static let description = IntentDescription("Opens BunnyPad with a new quick note or opens a recent note.")
    static let openAppWhenRun = true

    @Parameter(title: "Destination")
    var target: QuickNoteDestination

    @Parameter(title: "Recent File ID")
    var recentFileID: String?

    init() {
        target = .newNote
        recentFileID = nil
    }

    init(recentFileID: String?) {
        target = .newNote
        self.recentFileID = recentFileID
    }

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            let appGroupID = "group.com.charasoft.bunnypad"
            let suite = UserDefaults(suiteName: appGroupID) ?? UserDefaults.standard
            let request: ExtensionControlMailboxRequest
            if let recentFileID, !recentFileID.isEmpty {
                request = ExtensionControlMailboxRequest(
                    id: UUID().uuidString,
                    kind: .openRecentFile,
                    recentFileID: recentFileID,
                    createdAt: Date.now
                )
            } else {
                request = ExtensionControlMailboxRequest(
                    id: UUID().uuidString,
                    kind: .newQuickNote,
                    recentFileID: nil,
                    createdAt: Date.now
                )
            }

            if let encoded = try? JSONEncoder().encode(request) {
                if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
                    let mailboxURL = containerURL.appendingPathComponent("control_mailbox.json")
                    let coordinator = NSFileCoordinator(filePresenter: nil)
                    var coordinatorError: NSError?
                    coordinator.coordinate(writingItemAt: mailboxURL, options: .forReplacing, error: &coordinatorError) { coordinatedURL in
                        try? encoded.write(to: coordinatedURL, options: .atomic)
                        suite.set(encoded, forKey: "controlMailboxRequest")
                    }
                    if coordinatorError != nil {
                        try? encoded.write(to: mailboxURL, options: .atomic)
                        suite.set(encoded, forKey: "controlMailboxRequest")
                    }
                } else {
                    suite.set(encoded, forKey: "controlMailboxRequest")
                }
            }

            CFNotificationCenterPostNotification(
                CFNotificationCenterGetDarwinNotifyCenter(),
                CFNotificationName("com.charasoft.bunnypad.controlMailboxUpdated" as CFString),
                nil,
                nil,
                true
            )
        }
        return .result()
    }
}
