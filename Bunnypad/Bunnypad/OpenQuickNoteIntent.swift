import AppIntents
import Foundation
#if os(macOS)
import AppKit
#endif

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

    @Parameter(title: "File Path")
    var filePath: String?

    init() {
        target = .newNote
        filePath = nil
    }

    init(filePath: String?) {
        target = .newNote
        self.filePath = filePath
    }

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            #if os(macOS)
            NSApp.activate(ignoringOtherApps: true)
            if let filePath, !filePath.isEmpty {
                let url = URL(fileURLWithPath: filePath)
                NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, _ in }
            } else {
                NSDocumentController.shared.newDocument(nil)
            }
            #else
            let suite = UserDefaults(suiteName: "group.com.charasoft.bunnypad") ?? UserDefaults.standard
            if let filePath, !filePath.isEmpty {
                suite.set(filePath, forKey: "controlOpenDocumentPath")
                UserDefaults.standard.set(filePath, forKey: "controlOpenDocumentPath")
                NotificationCenter.default.post(name: .openDocumentRequested, object: filePath)
            } else {
                suite.set(UUID().uuidString, forKey: "controlQuickNoteRequest")
                UserDefaults.standard.set(UUID().uuidString, forKey: "controlQuickNoteRequest")
                NotificationCenter.default.post(name: .createQuickNoteRequested, object: nil)
            }
            #endif
        }
        return .result()
    }
}
