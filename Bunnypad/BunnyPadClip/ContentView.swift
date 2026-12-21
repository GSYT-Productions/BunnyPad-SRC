import Combine
import Foundation
import StoreKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum AppClipScreen {
    case landing
    case editor
    case saved
}

enum LandingOption {
    case newNote
    case openNote
}

enum BunnyTheme {
    static let gold = Color(red: 1, green: 0.77, blue: 0.23)
    static let goldUIColor = UIColor(red: 1, green: 0.77, blue: 0.23, alpha: 1)

    static func barGradient(for theme: String) -> LinearGradient {
        switch theme {
        case "skeuomorphic":
            return LinearGradient(
                colors: [
                    Color(red: 0.38, green: 0.22, blue: 0.12),
                    Color(red: 0.26, green: 0.15, blue: 0.08),
                    Color(red: 0.18, green: 0.10, blue: 0.05)
                ],
                startPoint: .top, endPoint: .bottom
            )
        default:
            return LinearGradient(
                colors: [
                    Color(red: 0.12, green: 0.40, blue: 0.82),
                    Color(red: 0.52, green: 0.24, blue: 0.91),
                    Color(red: 0.84, green: 0.42, blue: 0.71)
                ],
                startPoint: .leading, endPoint: .trailing
            )
        }
    }

    static var barGradient: LinearGradient {
        barGradient(for: "gradient")
    }

    static func textColor(for theme: String) -> Color {
        switch theme {
        case "skeuomorphic":
            return Color(red: 0.15, green: 0.12, blue: 0.10)
        default:
            return Color(red: 0.12, green: 0.10, blue: 0.28)
        }
    }
}

struct AppClipPreservedDraft: Codable, Equatable {
    let revisionID: String
    let title: String
    let text: String
    let savedAt: Date
}

struct IncomingLinkedNote: Equatable {
    let title: String?
    let text: String?
}

@MainActor
final class AppClipNoteModel: ObservableObject {
    @Published var title: String = "Quick Note"
    @Published var text: String = ""
    @Published var appTheme: String = "gradient"
    @Published var currentScreen: AppClipScreen = .landing
    @Published var selectedLandingOption: LandingOption = .newNote
    @Published var showAppStoreOverlay: Bool = false
    @Published var fontSize: CGFloat = 17
    @Published var lastSavedDate: Date?
    @Published var pendingIncomingNote: IncomingLinkedNote?

    private let appGroupIdentifier = "group.com.charasoft.bunnypad"
    private let draftJSONFilename = "AppClipPreservedDraft.json"
    private let companionTextFilename = "AppClipPreservedNote.txt"
    private var currentDraftRevisionID: String?
    private var suppressNextAutoPreserve = false

    init() {
        loadExistingDraft()
        refreshTheme()
    }

    var isSkeuomorphic: Bool {
        appTheme == "skeuomorphic"
    }

    var appLogoName: String {
        isSkeuomorphic ? "BunnyPadLegacyLogo" : "BunnyPadLogo"
    }

    var wordCount: Int {
        let components = text.components(separatedBy: .whitespacesAndNewlines)
        return components.filter { !$0.isEmpty }.count
    }

    var characterCount: Int {
        text.count
    }

    private var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupIdentifier) ?? UserDefaults.standard
    }

    private var sharedContainerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)
    }

    func refreshTheme() {
        if let savedTheme = sharedDefaults.string(forKey: "appTheme"), !savedTheme.isEmpty {
            self.appTheme = savedTheme
        }
    }

    func reloadDraftIfIdle() {
        guard pendingIncomingNote == nil, currentScreen == .landing, text.isEmpty else { return }
        loadExistingDraft()
    }

    func handleIncomingURL(_ url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true) else {
            return
        }

        var incomingTitle: String?
        var incomingText: String?

        if let queryItems = components.queryItems {
            for item in queryItems {
                switch item.name.lowercased() {
                case "text", "content", "note":
                    if let value = item.value, !value.isEmpty {
                        incomingText = value
                    }
                case "b64", "base64":
                    if let value = item.value,
                       let data = Data(base64Encoded: value),
                       let decoded = String(data: data, encoding: .utf8),
                       !decoded.isEmpty {
                        incomingText = decoded
                    }
                case "title", "name":
                    if let value = item.value, !value.isEmpty {
                        incomingTitle = value
                    }
                default:
                    break
                }
            }
        }

        if incomingText == nil && components.path.count > 1 {
            let path = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if path.hasPrefix("note/") {
                let encodedPayload = String(path.dropFirst(5))
                if let decoded = encodedPayload.removingPercentEncoding, !decoded.isEmpty {
                    incomingText = decoded
                }
            }
        }

        guard incomingText != nil || incomingTitle != nil else { return }
        presentOrApplyIncomingNote(IncomingLinkedNote(title: incomingTitle, text: incomingText))
    }

    func handleImportedDocument(title importedTitle: String, text importedText: String) {
        presentOrApplyIncomingNote(IncomingLinkedNote(title: importedTitle, text: importedText))
    }

    private func presentOrApplyIncomingNote(_ incoming: IncomingLinkedNote) {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let storedDraft = readPreservedDraftFromStorage() {
            applyLoadedDraft(storedDraft)
        }

        let hasExistingDraft = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hasExistingDraft {
            let isSameText = (incoming.text == nil || incoming.text == text)
            let isSameTitle = (incoming.title == nil || incoming.title == title)
            if isSameText && isSameTitle {
                currentScreen = .editor
                return
            }
            pendingIncomingNote = incoming
            return
        }

        applyIncomingNoteWithoutPersisting(incoming)
    }

    private func applyIncomingNoteWithoutPersisting(_ incoming: IncomingLinkedNote) {
        if let incomingText = incoming.text {
            if text != incomingText {
                suppressNextAutoPreserve = true
                text = incomingText
            }
            title = incoming.title ?? "Linked Note"
        } else if let incomingTitle = incoming.title {
            title = incomingTitle
        }
        currentScreen = .editor
    }

    func discardPendingIncomingNote() {
        pendingIncomingNote = nil
    }

    func appendPendingIncomingNote() {
        guard let incoming = pendingIncomingNote else { return }
        pendingIncomingNote = nil

        if let incomingText = incoming.text, !incomingText.isEmpty {
            let separator = text.hasSuffix("\n") ? "\n" : "\n\n"
            suppressNextAutoPreserve = true
            text += separator + incomingText
        }
        if let incomingTitle = incoming.title, !incomingTitle.isEmpty, title == "Quick Note" {
            title = incomingTitle
        }
        currentScreen = .editor
        preserveWork()
    }

    func replaceWithPendingIncomingNote() {
        guard let incoming = pendingIncomingNote else { return }
        pendingIncomingNote = nil
        applyIncomingNoteWithoutPersisting(incoming)
    }

    func handleEditorTextChange() {
        if suppressNextAutoPreserve {
            suppressNextAutoPreserve = false
            return
        }
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            preserveWork()
        }
    }

    func preserveWork() {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        let now = Date.now
        let revisionID = UUID().uuidString
        let draft = AppClipPreservedDraft(
            revisionID: revisionID,
            title: title,
            text: text,
            savedAt: now
        )

        writePreservedDraftToStorage(draft)
        currentDraftRevisionID = revisionID
        lastSavedDate = now
    }

    func saveNote() {
        preserveWork()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            currentScreen = .saved
        }
    }

    func cycleFontSize() {
        if fontSize == 15 {
            fontSize = 18
        } else if fontSize == 18 {
            fontSize = 22
        } else {
            fontSize = 15
        }
    }

    func insertBullet() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if text.isEmpty {
            text = "• "
        } else if text.hasSuffix("\n") {
            text += "• "
        } else {
            text += "\n• "
        }
        preserveWork()
    }

    private func loadExistingDraft() {
        guard let draft = readPreservedDraftFromStorage() else { return }
        applyLoadedDraft(draft)
    }

    private func applyLoadedDraft(_ draft: AppClipPreservedDraft) {
        if text != draft.text {
            suppressNextAutoPreserve = true
            text = draft.text
        }
        title = draft.title
        lastSavedDate = draft.savedAt
        currentDraftRevisionID = draft.revisionID
    }

    private func writePreservedDraftToStorage(_ draft: AppClipPreservedDraft) {
        let suite = sharedDefaults
        let persistDefaults = {
            suite.set(draft.revisionID, forKey: "appClipPreservedNoteRevision")
            suite.set(draft.text, forKey: "appClipPreservedNoteText")
            suite.set(draft.title, forKey: "appClipPreservedNoteTitle")
            suite.set(draft.savedAt, forKey: "appClipPreservedNoteDate")
            suite.set(true, forKey: "appClipHasPreservedWork")
        }

        if let containerURL = sharedContainerURL {
            let jsonURL = containerURL.appendingPathComponent(draftJSONFilename)
            let companionURL = containerURL.appendingPathComponent(companionTextFilename)
            let coordinator = NSFileCoordinator(filePresenter: nil)
            var coordinatorError: NSError?
            coordinator.coordinate(writingItemAt: jsonURL, options: .forReplacing, error: &coordinatorError) { coordinatedURL in
                if let encoded = try? JSONEncoder().encode(draft) {
                    try? encoded.write(to: coordinatedURL, options: .atomic)
                }
                try? draft.text.write(to: companionURL, atomically: true, encoding: .utf8)
                persistDefaults()
            }
            if coordinatorError != nil {
                if let encoded = try? JSONEncoder().encode(draft) {
                    try? encoded.write(to: jsonURL, options: .atomic)
                }
                try? draft.text.write(to: companionURL, atomically: true, encoding: .utf8)
                persistDefaults()
            }
        } else {
            persistDefaults()
        }
    }

    private func readPreservedDraftFromStorage() -> AppClipPreservedDraft? {
        let suite = sharedDefaults

        let readFallbackFromDefaultsAndCompanion: (URL?) -> AppClipPreservedDraft? = { containerURL in
            if suite.bool(forKey: "appClipHasPreservedWork"),
               let savedText = suite.string(forKey: "appClipPreservedNoteText"),
               !savedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let savedTitle = suite.string(forKey: "appClipPreservedNoteTitle") ?? "Quick Note"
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
                let companionURL = containerURL.appendingPathComponent(self.companionTextFilename)
                if let fileText = try? String(contentsOf: companionURL, encoding: .utf8),
                   !fileText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let modDate = (try? companionURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date.now
                    let savedTitle = suite.string(forKey: "appClipPreservedNoteTitle") ?? "Quick Note"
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

        guard let containerURL = sharedContainerURL else {
            return readFallbackFromDefaultsAndCompanion(nil)
        }

        let jsonURL = containerURL.appendingPathComponent(draftJSONFilename)
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinatorError: NSError?
        var loadedDraft: AppClipPreservedDraft?
        coordinator.coordinate(readingItemAt: jsonURL, options: [], error: &coordinatorError) { coordinatedURL in
            if let data = try? Data(contentsOf: coordinatedURL),
               let decoded = try? JSONDecoder().decode(AppClipPreservedDraft.self, from: data),
               !decoded.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                loadedDraft = decoded
            } else {
                loadedDraft = readFallbackFromDefaultsAndCompanion(containerURL)
            }
        }
        if coordinatorError != nil {
            if let data = try? Data(contentsOf: jsonURL),
               let decoded = try? JSONDecoder().decode(AppClipPreservedDraft.self, from: data),
               !decoded.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return decoded
            }
            return readFallbackFromDefaultsAndCompanion(containerURL)
        }
        return loadedDraft
    }
}

struct BunnyAppIconView: View {
    var size: CGFloat = 88
    var cornerRadius: CGFloat = 20
    var isInstallIcon: Bool = false
    var isSkeuomorphic: Bool = false

    var body: some View {
        ZStack {
            if isInstallIcon {
                LinearGradient(
                    colors: [
                        Color(red: 1.0, green: 0.64, blue: 0.84),
                        Color(red: 0.76, green: 0.60, blue: 0.98)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image("InstallBunnyPadIcon")
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
                    .padding(size * 0.12)
            } else if isSkeuomorphic {
                Image("BunnyPadLegacyLogo")
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 1.0, green: 0.64, blue: 0.84),
                        Color(red: 0.76, green: 0.60, blue: 0.98)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image("BunnyPadLogo")
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
                    .padding(size * 0.12)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .shadow(
            color: isSkeuomorphic ? Color.black.opacity(0.3) : Color(red: 0.76, green: 0.60, blue: 0.98).opacity(0.35),
            radius: isSkeuomorphic ? 6 : 8,
            y: isSkeuomorphic ? 3 : 4
        )
    }
}

struct AppClipBadge: View {
    var body: some View {
        Text("App Clip")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Color(red: 0.28, green: 0.30, blue: 0.92))
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Color(red: 0.88, green: 0.90, blue: 1.0), in: Capsule())
    }
}

struct ContentView: View {
    @ObservedObject var model: AppClipNoteModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var isEditorFocused: Bool
    @State private var showFileImporter = false

    private var backgroundView: some View {
        Group {
            if model.isSkeuomorphic {
                LinearGradient(
                    colors: [
                        Color(red: 0.99, green: 0.97, blue: 0.89),
                        Color(red: 0.94, green: 0.91, blue: 0.81)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                LinearGradient(
                    stops: [
                        .init(color: Color(red: 0.91, green: 0.94, blue: 1.00), location: 0.0),
                        .init(color: Color(red: 0.96, green: 0.91, blue: 0.98), location: 0.5),
                        .init(color: Color(red: 0.99, green: 0.93, blue: 0.96), location: 1.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .ignoresSafeArea()
    }

    private var activeTextColor: Color {
        BunnyTheme.textColor(for: model.appTheme)
    }

    var body: some View {
        ZStack {
            backgroundView

            VStack(spacing: 0) {
                Capsule()
                    .fill(Color.black.opacity(0.18))
                    .frame(width: 36, height: 5)
                    .padding(.top, 8)
                    .padding(.bottom, 12)

                Group {
                    switch model.currentScreen {
                    case .landing:
                        landingView
                    case .editor:
                        editorView
                    case .saved:
                        savedView
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .preferredColorScheme(model.isSkeuomorphic ? nil : .light)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                model.refreshTheme()
                model.reloadDraftIfIdle()
            }
        }
        .alert(
            "Replace Current Draft?",
            isPresented: Binding(
                get: { model.pendingIncomingNote != nil },
                set: { isPresented in
                    if !isPresented {
                        model.discardPendingIncomingNote()
                    }
                }
            )
        ) {
            Button("Keep Current Draft", role: .cancel) {
                model.discardPendingIncomingNote()
            }
            Button("Append to Current Draft") {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    model.appendPendingIncomingNote()
                }
            }
            Button("Replace Draft", role: .destructive) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    model.replaceWithPendingIncomingNote()
                }
            }
        } message: {
            Text("You already have a draft in BunnyPad Mini. Choose whether to keep it, append the incoming note, or open the incoming note in its place.")
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.plainText, .text, .utf8PlainText],
            allowsMultipleSelection: false
        ) { result in
            handleFileImport(result)
        }
        .appStoreOverlay(isPresented: $model.showAppStoreOverlay) {
            SKOverlay.AppClipConfiguration(position: .bottom)
        }
    }

    private var landingView: some View {
        VStack(spacing: 20) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "applelogo")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(activeTextColor)
                    Text("App Clip")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(activeTextColor)
                }

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.6))
                        .frame(width: 30, height: 30)
                        .background(Color.black.opacity(0.06), in: Circle())
                }
                .accessibilityLabel("Close")
            }

            Spacer().frame(height: 4)

            VStack(spacing: 12) {
                BunnyAppIconView(
                    size: 88,
                    cornerRadius: 22,
                    isInstallIcon: false,
                    isSkeuomorphic: model.isSkeuomorphic
                )

                Text("BunnyPad Mini")
                    .font(.system(size: 26, weight: .heavy, design: .default))
                    .foregroundStyle(activeTextColor)

                Text("A simple text editor and notes app.")
                    .font(.subheadline)
                    .foregroundStyle(Color.black.opacity(0.55))
            }

            HStack(spacing: 14) {
                Button {
                    model.selectedLandingOption = .newNote
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        model.currentScreen = .editor
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: "pencil")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(Color(red: 0.23, green: 0.51, blue: 0.96))

                        Text("New Note")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(activeTextColor)

                        Text("Start writing\nright away")
                            .font(.caption)
                            .foregroundStyle(Color.black.opacity(0.5))
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(
                                model.selectedLandingOption == .newNote
                                    ? AnyShapeStyle(BunnyTheme.barGradient(for: model.appTheme))
                                    : AnyShapeStyle(Color.black.opacity(0.04)),
                                lineWidth: model.selectedLandingOption == .newNote ? 2 : 1
                            )
                    )
                    .shadow(color: Color.black.opacity(0.05), radius: 8, y: 3)
                }

                Button {
                    model.selectedLandingOption = .openNote
                    showFileImporter = true
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(Color(red: 0.23, green: 0.51, blue: 0.96))

                        Text("Open Note")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(activeTextColor)

                        Text("View or edit\na text file")
                            .font(.caption)
                            .foregroundStyle(Color.black.opacity(0.5))
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(
                                model.selectedLandingOption == .openNote
                                    ? AnyShapeStyle(BunnyTheme.barGradient(for: model.appTheme))
                                    : AnyShapeStyle(Color.black.opacity(0.04)),
                                lineWidth: model.selectedLandingOption == .openNote ? 2 : 1
                            )
                    )
                    .shadow(color: Color.black.opacity(0.05), radius: 8, y: 3)
                }
            }

            Button {
                if model.selectedLandingOption == .openNote {
                    showFileImporter = true
                } else {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        model.currentScreen = .editor
                    }
                }
            } label: {
                Text("Open")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(BunnyTheme.barGradient(for: model.appTheme), in: Capsule())
                    .shadow(color: Color(red: 0.45, green: 0.35, blue: 0.95).opacity(0.35), radius: 10, y: 4)
            }
            .padding(.top, 4)

            Spacer()

            HStack(spacing: 12) {
                BunnyAppIconView(
                    size: 46,
                    cornerRadius: 12,
                    isInstallIcon: true,
                    isSkeuomorphic: false
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text("Get BunnyPad")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(activeTextColor)

                    Text("The full notes app for your device.\nA simple text editor and notes app.")
                        .font(.caption2)
                        .foregroundStyle(Color.black.opacity(0.55))
                        .lineLimit(2)
                }

                Spacer()

                Button {
                    model.showAppStoreOverlay = true
                } label: {
                    Text("Get")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color(red: 0.23, green: 0.51, blue: 0.96))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 7)
                        .background(Color(red: 0.91, green: 0.93, blue: 0.99), in: Capsule())
                }
            }
            .padding(12)
            .background(Color.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Color.black.opacity(0.04), radius: 6, y: 2)
        }
    }

    private var editorView: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                BunnyAppIconView(
                    size: 32,
                    cornerRadius: 8,
                    isInstallIcon: false,
                    isSkeuomorphic: model.isSkeuomorphic
                )

                Text("BunnyPad Mini")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(activeTextColor)

                AppClipBadge()

                Spacer()

                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        model.currentScreen = .landing
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.6))
                        .frame(width: 30, height: 30)
                        .background(Color.black.opacity(0.06), in: Circle())
                }
                .accessibilityLabel("Close")
            }

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(model.isSkeuomorphic ? Color(red: 0.99, green: 0.97, blue: 0.89) : Color.white)
                    .shadow(color: Color.black.opacity(0.06), radius: 10, y: 4)

                if model.text.isEmpty {
                    Text("A quick note in BunnyPad...")
                        .font(.system(size: model.fontSize, weight: .regular))
                        .foregroundStyle(Color.black.opacity(0.35))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 16)
                        .allowsHitTesting(false)
                }

                TextEditor(text: $model.text)
                    .focused($isEditorFocused)
                    .font(.system(size: model.fontSize, weight: .regular, design: .default))
                    .foregroundStyle(activeTextColor)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .tint(BunnyTheme.gold)
                    .onChange(of: model.text) { _, _ in
                        model.handleEditorTextChange()
                    }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 12) {
                Button {
                    model.cycleFontSize()
                } label: {
                    Text("Aa")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(activeTextColor)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .shadow(color: Color.black.opacity(0.04), radius: 6, y: 2)
                }
                .accessibilityLabel("Change Font Size")

                Button {
                    model.insertBullet()
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(activeTextColor)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .shadow(color: Color.black.opacity(0.04), radius: 6, y: 2)
                }
                .accessibilityLabel("Insert Bullet Point")

                ShareLink(item: model.text.isEmpty ? "A quick note from BunnyPad Mini" : model.text, subject: Text(model.title)) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(activeTextColor)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .shadow(color: Color.black.opacity(0.04), radius: 6, y: 2)
                }
                .accessibilityLabel("Share Note")
            }

            Button {
                isEditorFocused = false
                model.saveNote()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .bold))
                    Text("Save Note")
                        .font(.headline.weight(.bold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(BunnyTheme.barGradient(for: model.appTheme), in: Capsule())
                .shadow(color: Color(red: 0.45, green: 0.35, blue: 0.95).opacity(0.35), radius: 10, y: 4)
            }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                isEditorFocused = true
            }
        }
    }

    private var savedView: some View {
        VStack(spacing: 24) {
            HStack(spacing: 8) {
                BunnyAppIconView(
                    size: 32,
                    cornerRadius: 8,
                    isInstallIcon: false,
                    isSkeuomorphic: model.isSkeuomorphic
                )

                Text("BunnyPad Mini")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(activeTextColor)

                AppClipBadge()

                Spacer()

                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        model.currentScreen = .landing
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.6))
                        .frame(width: 30, height: 30)
                        .background(Color.black.opacity(0.06), in: Circle())
                }
                .accessibilityLabel("Close")
            }

            Spacer().frame(height: 10)

            VStack(spacing: 14) {
                ZStack {
                    BunnyTheme.barGradient(for: model.appTheme)
                    Image(systemName: "checkmark")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 68, height: 68)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: Color(red: 0.45, green: 0.45, blue: 0.98).opacity(0.35), radius: 12, y: 6)

                Text("Note Saved")
                    .font(.system(size: 26, weight: .heavy, design: .default))
                    .foregroundStyle(activeTextColor)

                Text("Your note is ready.")
                    .font(.subheadline)
                    .foregroundStyle(Color.black.opacity(0.55))
            }

            Spacer().frame(height: 8)

            Button {
                model.showAppStoreOverlay = true
            } label: {
                HStack(spacing: 14) {
                    BunnyAppIconView(
                        size: 52,
                        cornerRadius: 14,
                        isInstallIcon: true,
                        isSkeuomorphic: false
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Get BunnyPad")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(activeTextColor)

                        Text("A simple text editor\nand notes app.")
                            .font(.caption)
                            .foregroundStyle(Color.black.opacity(0.55))
                            .multilineTextAlignment(.leading)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.black.opacity(0.35))
                }
                .padding(14)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(Color.black.opacity(0.04), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.05), radius: 8, y: 3)
            }

            Spacer()

            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    model.currentScreen = .editor
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.up.forward.app")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Continue in BunnyPad Mini")
                        .font(.headline.weight(.bold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(BunnyTheme.barGradient(for: model.appTheme), in: Capsule())
                .shadow(color: Color(red: 0.45, green: 0.35, blue: 0.95).opacity(0.35), radius: 10, y: 4)
            }
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let selectedURL = urls.first else { return }
            if selectedURL.startAccessingSecurityScopedResource() {
                defer { selectedURL.stopAccessingSecurityScopedResource() }
                if let content = try? String(contentsOf: selectedURL, encoding: .utf8) {
                    let importedTitle = selectedURL.deletingPathExtension().lastPathComponent
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        model.handleImportedDocument(title: importedTitle, text: content)
                    }
                }
            }
        case .failure(let error):
            print("File import failed: \(error.localizedDescription)")
        }
    }
}

#Preview {
    ContentView(model: AppClipNoteModel())
}
