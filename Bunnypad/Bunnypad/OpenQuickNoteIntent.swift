import AppIntents
import Foundation

enum QuickNoteDestination: String, AppEnum {
    case newNote

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Quick Note")
    static let caseDisplayRepresentations: [QuickNoteDestination: DisplayRepresentation] = [
        .newNote: "New Quick Note"
    ]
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
            AppActionCoordinator.shared.performAppIntent(recentFileID: recentFileID)
        }
        return .result()
    }
}
