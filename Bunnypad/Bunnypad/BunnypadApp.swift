import AppIntents
#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif
import SwiftUI
import UniformTypeIdentifiers

let bunnyPadRepositoryURL = URL(string: "https://github.com/GSYT-Productions/BunnyPad-SRC") ?? URL(fileURLWithPath: "/")

struct CreateQuickNoteIntent: AppIntent {
    static var title: LocalizedStringResource = "Create Quick Note"
    static var description = IntentDescription("Creates a new quick note in BunnyPad.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppActionCoordinator.shared.requestNewQuickNote()
        return .result()
    }
}

struct BunnyPadShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CreateQuickNoteIntent(),
            phrases: [
                "Create a quick note in \(.applicationName)",
                "Take a quick note in \(.applicationName)",
                "New quick note in \(.applicationName)"
            ],
            shortTitle: "Create Quick Note",
            systemImageName: "bolt.fill"
        )
    }
}

#if os(macOS)
@MainActor
private var lastAppliedAppIconTheme: String?
#endif

@MainActor
func updatePlatformAppIcon(for theme: String) {
    #if os(macOS)
    guard lastAppliedAppIconTheme != theme else { return }
    lastAppliedAppIconTheme = theme
    #endif

    RecentFilesStore.shared.publishThemeToWidget(theme)
    #if os(macOS)
    let bundlePath = Bundle.main.bundlePath
    let bundleIconDefaultsKey = "lastAppliedMacBundleIconTheme"
    let needsBundleIconUpdate = UserDefaults.standard.string(forKey: bundleIconDefaultsKey) != theme
    if theme == "skeuomorphic" {
        let iconImage: NSImage? = NSImage(named: "MacLegacyLogo")
            ?? NSImage(named: "BunnyPadMacLegacyLogo")
            ?? (Bundle.main.path(forResource: "BunnyPadMacLegacyLogo", ofType: "png").flatMap { NSImage(contentsOfFile: $0) })
            ?? (Bundle.main.path(forResource: "BunnyPadLegacyLogo", ofType: "png").flatMap { NSImage(contentsOfFile: $0) })
        if let iconImage {
            NSApplication.shared.applicationIconImage = iconImage
            if needsBundleIconUpdate {
                _ = NSWorkspace.shared.setIcon(iconImage, forFile: bundlePath, options: [])
                UserDefaults.standard.set(theme, forKey: bundleIconDefaultsKey)
            }
        }
    } else {
        NSApplication.shared.applicationIconImage = nil
        if needsBundleIconUpdate {
            _ = NSWorkspace.shared.setIcon(nil, forFile: bundlePath, options: [])
            UserDefaults.standard.set(theme, forKey: bundleIconDefaultsKey)
        }
    }
    #elseif os(iOS)
    guard UIApplication.shared.supportsAlternateIcons else { return }
    let currentIcon = UIApplication.shared.alternateIconName
    if theme == "skeuomorphic" {
        if currentIcon != "LegacyIcon" {
            UIApplication.shared.setAlternateIconName("LegacyIcon") { error in
                if let error = error {
                    print("Error setting legacy alternate icon: \(error.localizedDescription)")
                }
            }
        }
    } else {
        if currentIcon != nil {
            UIApplication.shared.setAlternateIconName(nil) { error in
                if let error = error {
                    print("Error resetting alternate icon to default: \(error.localizedDescription)")
                }
            }
        }
    }
    #endif
}

@main
struct BunnypadApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(BunnyPadAppDelegate.self) private var appDelegate
    @AppStorage("showMenuBarItem") private var showMenuBarItem = true
    #endif
    @AppStorage("appTheme") private var appTheme = "gradient"

    init() {

        let defaults = UserDefaults.standard
        if let theme = defaults.string(forKey: "appTheme"),
           theme != "gradient" && theme != "skeuomorphic" {
            defaults.set("gradient", forKey: "appTheme")
        }
    }

    var body: some Scene {
        #if os(macOS)
        DocumentGroup(newDocument: {
            if let quickNote = AppActionCoordinator.consumeNextNewDocumentSnapshot() {
                return NoteDocument(initialContent: quickNote)
            }
            return NoteDocument()
        }) { configuration in
            ContentView(document: configuration.document, documentURL: configuration.fileURL)
                .modifier(UpdaterWindowBridgeModifier())
        }
        .defaultSize(width: 860, height: 620)
        .commands {
            EditorCommands()
        }
        .onChange(of: appTheme) { _, newTheme in
            updatePlatformAppIcon(for: newTheme)
        }

        Settings {
            SettingsView()
                .modifier(UpdaterWindowBridgeModifier())
                .onChange(of: appTheme) { _, newTheme in
                    updatePlatformAppIcon(for: newTheme)
                }
        }

        MenuBarExtra(isInserted: $showMenuBarItem) {
            BunnyPadMenuBarContent()
        } label: {
            Image(nsImage: BunnyPadMenuBarIcon.image)
                .accessibilityLabel("BunnyPad")
        }
        .menuBarExtraStyle(.menu)
        .onChange(of: showMenuBarItem) { _, isVisible in
            MenuBarLoginItem.configure(isVisible: isVisible, userChangedPreference: true)
        }

        Window("About BunnyPad", id: "about") {
            AboutView()
        }
        .windowResizability(.contentSize)

        Window("Software Update", id: "updater") {
            MacUpdaterView()
        }
        .windowResizability(.contentSize)
        #else
        WindowGroup {
            iOSHomeView()
                .onAppear {
                    updatePlatformAppIcon(for: appTheme)
                }
                .onChange(of: appTheme) { _, newTheme in
                    updatePlatformAppIcon(for: newTheme)
                }
        }
        #endif
    }
}

#if os(macOS)
private final class BunnyPadAppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let showMenuBarItem = UserDefaults.standard.object(forKey: "showMenuBarItem") as? Bool ?? true
        MenuBarLoginItem.configure(isVisible: showMenuBarItem)
        let theme = UserDefaults.standard.string(forKey: "appTheme") ?? "gradient"
        updatePlatformAppIcon(for: theme)
        AppActionCoordinator.shared.startObservingExtensionMailbox()
        AppActionCoordinator.shared.isAppFinishedLaunching = true
        MacUpdateManager.shared.checkForUpdatesInBackgroundIfNeeded()
        DispatchQueue.main.async {
            let handledPendingAction = AppActionCoordinator.shared.drainPendingRequests()
            let controller = NSDocumentController.shared
            guard !handledPendingAction, controller.documents.isEmpty else { return }
            controller.newDocument(nil)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        MenuBarLoginItem.refreshStatus()
        MacUpdateManager.shared.clearPendingRelaunchIfTerminationCancelled()
        _ = AppActionCoordinator.shared.drainPendingRequests()
    }

    func applicationWillTerminate(_ notification: Notification) {
        MacUpdateManager.shared.launchPendingRelaunchIfNeeded()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        let handledPendingAction = AppActionCoordinator.shared.drainPendingRequests()
        var didRestoreWindow = handledPendingAction
        for window in sender.windows {
            if window.isMiniaturized {
                window.deminiaturize(nil)
                window.makeKeyAndOrderFront(nil)
                didRestoreWindow = true
            } else if window.isVisible {
                window.makeKeyAndOrderFront(nil)
                didRestoreWindow = true
            }
        }
        let controller = NSDocumentController.shared
        for doc in controller.documents {
            doc.showWindows()
            for wc in doc.windowControllers {
                if let win = wc.window {
                    if win.isMiniaturized {
                        win.deminiaturize(nil)
                    }
                    win.makeKeyAndOrderFront(nil)
                    didRestoreWindow = true
                }
            }
        }
        if !didRestoreWindow && controller.documents.isEmpty {
            controller.newDocument(nil)
        }
        return false
    }
}

private enum BunnyPadMenuBarIcon {
    static let image: NSImage = {
        guard let source = NSImage(named: "MenuBarBunny") else {
            return NSImage(systemSymbolName: "hare.fill", accessibilityDescription: "BunnyPad") ?? NSImage()
        }

        let size = NSSize(width: 22, height: 22)
        let image = NSImage(size: size, flipped: false) { destination in
            let scale = min(destination.width / source.size.width, destination.height / source.size.height)
            let drawingSize = NSSize(width: source.size.width * scale, height: source.size.height * scale)
            let drawingRect = NSRect(
                x: destination.midX - drawingSize.width / 2,
                y: destination.midY - drawingSize.height / 2,
                width: drawingSize.width,
                height: drawingSize.height
            )
            source.draw(in: drawingRect, from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = "BunnyPad"
        return image
    }()
}

private struct UpdaterWindowBridgeModifier: ViewModifier {
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onAppear {
            guard MacUpdateManager.shared.isDMGDistribution else { return }
            MacUpdateManager.shared.onPresentUpdaterWindow = {
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "updater")
            }
        }
    }
}

private struct BunnyPadMenuBarContent: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("New Quick Note", systemImage: "square.and.pencil") {
            NSApp.activate(ignoringOtherApps: true)
            NSDocumentController.shared.newDocument(nil)
        }
        Divider()
        if MacUpdateManager.shared.isDMGDistribution {
            Button("Check for Updates…", systemImage: "arrow.triangle.2.circlepath") {
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "updater")
                MacUpdateManager.shared.checkForUpdates(userInitiated: true)
            }
        }
        SettingsLink {
            Text("Settings…")
        }
        Divider()
        Button("Quit BunnyPad") {
            NSApp.terminate(nil)
        }
    }
}

struct EditorCommands: Commands {
    @FocusedValue(\.editorSession) private var session
    @Environment(\.openWindow) private var openWindow
    @AppStorage("wordWrap") private var wordWrap = true
    @AppStorage("showStatusBar") private var showStatusBar = true

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About BunnyPad") { openWindow(id: "about") }
            if MacUpdateManager.shared.isDMGDistribution {
                Button("Check for Updates…") {
                    openWindow(id: "updater")
                    MacUpdateManager.shared.checkForUpdates(userInitiated: true)
                }
            }
        }
        CommandGroup(after: .saveItem) {
            Divider()
            Button("Print…") { session?.printDocument() }
                .keyboardShortcut("p")
                .disabled(session == nil)
        }
        CommandGroup(after: .textEditing) {
            Divider()
            Button("Find…") { session?.find() }.keyboardShortcut("f")
            Button("Find and Replace…") { session?.find(replacing: true) }
                .keyboardShortcut("f", modifiers: [.command, .option])
            Button("Go to Line…") { session?.showGoToLine = true }
                .keyboardShortcut("l")
            Divider()
            Button("Insert Date and Time") { session?.insertDate() }
                .keyboardShortcut("d", modifiers: [.command, .shift])
        }
        CommandMenu("Format") {
            Toggle("Word Wrap", isOn: $wordWrap)
            Button("Font…") {
                guard let textView = session?.textView else { return }
                textView.window?.makeFirstResponder(textView)
                NSFontManager.shared.orderFrontFontPanel(nil)
            }
            .keyboardShortcut("t")
            .disabled(session == nil)
            Button("Use UTF-8 Encoding") {
                (session?.textView as? BunnyTextView)?.useUTF8(nil)
            }
            .disabled(session == nil)
        }
        CommandGroup(after: .toolbar) {
            Toggle("Show Status Bar", isOn: $showStatusBar)
        }
        CommandGroup(replacing: .help) {
            Link("BunnyPad Source and Help", destination: bunnyPadRepositoryURL)
        }
    }
}
#endif

#if os(iOS)
private struct NoteDocumentWrapper: Identifiable, Hashable {
    let id = UUID()
    let document: NoteDocument

    static func == (lhs: NoteDocumentWrapper, rhs: NoteDocumentWrapper) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct iOSHomeView: View {
    @State private var activeWrapper: NoteDocumentWrapper? = nil
    @State private var savedDrafts: [DurableDraft] = []
    @State private var hasPerformedInitialRestore = false
    @State private var showSettings = false
    @State private var showAbout = false
    @State private var showFileImporter = false
    @State private var fileError: String?
    @State private var showFileError = false
    @AppStorage("appTheme") private var appTheme = "gradient"

    var body: some View {
        NavigationStack {
            ZStack {
                if appTheme == "skeuomorphic" {
                    IOS6LinenBackground()
                } else {
                    BunnyTheme.backgroundGradient(for: appTheme)
                        .ignoresSafeArea()
                }

                ScrollView {
                    VStack(spacing: 28) {
                        Spacer(minLength: 30)

                        VStack(spacing: 14) {
                            if appTheme == "skeuomorphic" {
                                IOS6GlossyAppIcon(size: 110)

                                Text("BunnyPad")
                                    .font(.system(size: 38, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .shadow(color: Color.black.opacity(0.85), radius: 0, x: 0, y: -1)

                                Text("The Newest and Cutest way to take notes")
                                    .font(.subheadline)
                                    .foregroundStyle(Color(white: 0.85))
                                    .shadow(color: Color.black.opacity(0.75), radius: 0, x: 0, y: -1)
                                    .multilineTextAlignment(.center)
                            } else {
                                Image("AboutLogo")
                                    .renderingMode(.original)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 110, height: 110)
                                    .shadow(color: .black.opacity(0.25), radius: 12, x: 0, y: 6)

                                Text("BunnyPad")
                                    .font(.system(size: 38, weight: .bold, design: .rounded))
                                    .foregroundStyle(BunnyTheme.textColor(for: appTheme))

                                Text("The Newest and Cutest way to take notes")
                                    .font(.subheadline)
                                    .foregroundStyle(BunnyTheme.textColor(for: appTheme).opacity(0.85))
                                    .multilineTextAlignment(.center)
                            }
                        }

                        VStack(spacing: 14) {
                            if appTheme == "skeuomorphic" {
                                HStack(spacing: 12) {
                                    IOS6GlossyActionTile(title: "New Note", icon: "square.and.pencil", isPrimary: true) {
                                        let newDoc = NoteDocument()
                                        activeWrapper = NoteDocumentWrapper(document: newDoc)
                                    }

                                    IOS6GlossyActionTile(title: "Open File", icon: "folder.fill", isPrimary: false) {
                                        showFileImporter = true
                                    }
                                }
                            } else {
                                HStack(spacing: 12) {
                                    Button {
                                        let newDoc = NoteDocument()
                                        activeWrapper = NoteDocumentWrapper(document: newDoc)
                                    } label: {
                                        VStack(spacing: 8) {
                                            Image(systemName: "square.and.pencil")
                                                .font(.title)
                                            Text("New Note")
                                                .font(.subheadline.bold())
                                        }
                                        .foregroundStyle(.black)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 16)
                                        .background(BunnyTheme.gold, in: RoundedRectangle(cornerRadius: 18))
                                        .shadow(color: .black.opacity(0.2), radius: 6, x: 0, y: 3)
                                    }

                                    Button {
                                        showFileImporter = true
                                    } label: {
                                        VStack(spacing: 8) {
                                            Image(systemName: "folder.fill")
                                                .font(.title)
                                            Text("Open File")
                                                .font(.subheadline.bold())
                                        }
                                        .foregroundStyle(.white)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 16)
                                        .background(
                                            Color.white.opacity(0.18),
                                            in: RoundedRectangle(cornerRadius: 18)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 18)
                                                .strokeBorder(.white.opacity(0.3), lineWidth: 1)
                                        )
                                        .shadow(color: .black.opacity(0.2), radius: 6, x: 0, y: 3)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 24)

                        if !savedDrafts.isEmpty {
                            savedDraftsSection
                                .padding(.horizontal, 24)
                        }

                        HStack(spacing: 20) {
                            Button {
                                showSettings = true
                            } label: {
                                Label("Settings", systemImage: "gearshape.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(BunnyTheme.gold)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 12)
                                    .background(
                                        appTheme == "skeuomorphic"
                                            ? AnyShapeStyle(
                                                LinearGradient(
                                                    colors: [Color(red: 0.32, green: 0.22, blue: 0.16), Color(red: 0.18, green: 0.10, blue: 0.06)],
                                                    startPoint: .top, endPoint: .bottom
                                                )
                                            )
                                            : AnyShapeStyle(Color.white.opacity(0.15)),
                                        in: Capsule()
                                    )
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(appTheme == "skeuomorphic" ? Color.black.opacity(0.7) : .clear, lineWidth: 1)
                                    )
                                    .shadow(color: Color.black.opacity(appTheme == "skeuomorphic" ? 0.35 : 0), radius: 2, x: 0, y: 1)
                            }

                            Button {
                                showAbout = true
                            } label: {
                                Label("About", systemImage: "info.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(BunnyTheme.gold)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 12)
                                    .background(
                                        appTheme == "skeuomorphic"
                                            ? AnyShapeStyle(
                                                LinearGradient(
                                                    colors: [Color(red: 0.32, green: 0.22, blue: 0.16), Color(red: 0.18, green: 0.10, blue: 0.06)],
                                                    startPoint: .top, endPoint: .bottom
                                                )
                                            )
                                            : AnyShapeStyle(Color.white.opacity(0.15)),
                                        in: Capsule()
                                    )
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(appTheme == "skeuomorphic" ? Color.black.opacity(0.7) : .clear, lineWidth: 1)
                                    )
                                    .shadow(color: Color.black.opacity(appTheme == "skeuomorphic" ? 0.35 : 0), radius: 2, x: 0, y: 1)
                            }
                        }
                        .padding(.top, 12)

                        Spacer(minLength: 30)
                    }
                }
            }
            .onAppear {
                updatePlatformAppIcon(for: appTheme)
                AppActionCoordinator.shared.onPendingActionsAvailable = {
                    drainPendingActions()
                }
                AppActionCoordinator.shared.startObservingExtensionMailbox()
                refreshSavedDrafts()
                let handledExternalAction = drainPendingActions()
                if !hasPerformedInitialRestore {
                    hasPerformedInitialRestore = true
                    if !handledExternalAction, activeWrapper == nil,
                       let interruptedDraft = savedDrafts.first(where: { $0.wasActiveOnExit }) {
                        openDurableDraft(interruptedDraft)
                    }
                }
                let args = ProcessInfo.processInfo.arguments
                if args.contains("-screenshotEditor") {
                    let sampleDoc = NoteDocument()
                    sampleDoc.content = TextSnapshot(text: """
                    # Welcome to BunnyPad for iPadOS! 🐰✨

                    BunnyPad is the newest and cutest way to capture notes, ideas, code snippets, and plain text documents seamlessly across all your Apple devices.

                    Features:
                    • Native iPadOS & macOS multiplatform experience
                    • Floating gold pill toolbar with instant text tools
                    • Dynamic theme gradients: Bunny Gradient, Dark & Light
                    • Custom window transparency and liquid glass modals
                    • Built-in Siri & Apple Shortcuts integration ("Create Quick Note")
                    • Plain text file import & export with zero lock-in

                    Enjoy taking notes with BunnyPad!
                    """)
                    activeWrapper = NoteDocumentWrapper(document: sampleDoc)
                } else if args.contains("-screenshotSettings") {
                    showSettings = true
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: NoteDocument.readableContentTypes,
                allowsMultipleSelection: false
            ) { result in
                do {
                    guard let url = try result.get().first else { return }
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let snapshot = try TextSnapshot.decode(Data(contentsOf: url))
                    RecentFilesStore.shared.recordOpenedFile(url: url, alreadyAccessingSecurityScope: true)
                    let doc = NoteDocument(
                        initialContent: snapshot,
                        suggestedFilename: url.lastPathComponent,
                        lastSavedText: snapshot.text
                    )
                    presentDocument(doc)
                } catch {
                    fileError = error.localizedDescription
                    showFileError = true
                }
            }
            .alert("Unable to Open File", isPresented: $showFileError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(fileError ?? "The file could not be opened.")
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                refreshSavedDrafts()
                _ = drainPendingActions()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                persistActiveDocumentIfNeeded(wasActiveOnExit: true)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                persistActiveDocumentIfNeeded(wasActiveOnExit: true)
            }
            .navigationDestination(item: $activeWrapper) { wrapper in
                ContentView(
                    document: wrapper.document,
                    onBack: {
                        handleBackFromEditor(wrapper.document)
                    },
                    onNewQuickNote: {
                        createNewQuickNote()
                    }
                )
                .id(wrapper.id)
                .navigationBarBackButtonHidden(true)
            }
            .sheet(isPresented: $showSettings) {
                if appTheme == "skeuomorphic" {
                    SettingsView(
                        onDismiss: { showSettings = false },
                        onQuickNote: {
                            showSettings = false
                            createNewQuickNote()
                        }
                    )
                } else {
                    NavigationStack {
                        SettingsView(onQuickNote: {
                            showSettings = false
                            createNewQuickNote()
                        })
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { showSettings = false }
                                    .foregroundStyle(BunnyTheme.gold)
                            }
                        }
                    }
                }
            }
            .sheet(isPresented: $showAbout) {
                if appTheme == "skeuomorphic" {
                    AboutView(theme: appTheme, onDismiss: { showAbout = false })
                } else {
                    NavigationStack {
                        AboutView(theme: appTheme)
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button("Done") { showAbout = false }
                                        .foregroundStyle(BunnyTheme.gold)
                                }
                            }
                    }
                }
            }
            .onChange(of: appTheme) { _, newTheme in
                updatePlatformAppIcon(for: newTheme)
            }
        }
    }

    private var savedDraftsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Saved Drafts", systemImage: "tray.full.fill")
                    .font(.caption.bold())
                    .foregroundStyle(BunnyTheme.gold)
                Spacer()
            }

            VStack(spacing: 8) {
                ForEach(savedDrafts) { draft in
                    HStack(spacing: 10) {
                        Button {
                            openDurableDraft(draft)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(draft.displayTitle)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    if draft.source == .appClip {
                                        Text("BunnyPad Mini")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(.black)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(BunnyTheme.gold, in: Capsule())
                                    }
                                }
                                Text(draft.previewText)
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.75))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)

                        Button(role: .destructive) {
                            LocalDraftStore.shared.deleteDraft(id: draft.id)
                            refreshSavedDrafts()
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.7))
                                .padding(8)
                        }
                        .accessibilityLabel("Discard Draft")
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        appTheme == "skeuomorphic"
                            ? AnyShapeStyle(Color(red: 0.22, green: 0.14, blue: 0.08).opacity(0.85))
                            : AnyShapeStyle(Color.white.opacity(0.14)),
                        in: RoundedRectangle(cornerRadius: 14)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(.white.opacity(0.2), lineWidth: 1)
                    )
                }
            }
        }
    }

    private func refreshSavedDrafts() {
        savedDrafts = LocalDraftStore.shared.loadAllDrafts()
    }

    private func persistActiveDocumentIfNeeded(wasActiveOnExit: Bool) {
        guard let current = activeWrapper?.document else { return }
        let hasText = !current.content.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if current.durableDraftID != nil || (current.hasUnsavedChanges && hasText) {
            if hasText {
                LocalDraftStore.shared.saveDocumentAsDraft(current, wasActiveOnExit: wasActiveOnExit)
            } else if let draftID = current.durableDraftID {
                LocalDraftStore.shared.deleteDraft(id: draftID)
                current.durableDraftID = nil
            }
            refreshSavedDrafts()
        }
    }

    private func handleBackFromEditor(_ document: NoteDocument) {
        let hasText = !document.content.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if let draftID = document.durableDraftID {
            if hasText {
                LocalDraftStore.shared.saveDocumentAsDraft(document, wasActiveOnExit: false)
            } else {
                LocalDraftStore.shared.deleteDraft(id: draftID)
                document.durableDraftID = nil
            }
        } else if document.hasUnsavedChanges && hasText {
            LocalDraftStore.shared.saveDocumentAsDraft(document, wasActiveOnExit: false)
        }
        refreshSavedDrafts()
        activeWrapper = nil
    }

    private func presentDocument(_ doc: NoteDocument) {
        persistActiveDocumentIfNeeded(wasActiveOnExit: false)
        activeWrapper = NoteDocumentWrapper(document: doc)
    }

    private func openDurableDraft(_ draft: DurableDraft) {
        persistActiveDocumentIfNeeded(wasActiveOnExit: false)
        LocalDraftStore.shared.markActiveState(id: draft.id, isActive: true)
        let doc = NoteDocument(
            initialContent: draft.textSnapshot,
            suggestedFilename: draft.title,
            durableDraftID: draft.id,
            lastSavedText: ""
        )
        refreshSavedDrafts()
        activeWrapper = NoteDocumentWrapper(document: doc)
    }

    private func createNewQuickNote() {
        let doc = NoteDocument(initialContent: AppActionCoordinator.makeQuickNoteSnapshot())
        presentDocument(doc)
    }

    private func openRecentFile(id: String) {
        switch RecentFilesStore.shared.openRecentFileOnIOS(id: id) {
        case .success(let opened):
            let doc = NoteDocument(
                initialContent: opened.snapshot,
                suggestedFilename: opened.filename,
                lastSavedText: opened.snapshot.text
            )
            presentDocument(doc)
        case .failure(let error):
            fileError = error.localizedDescription
            showFileError = true
        }
    }

    @discardableResult
    private func importPendingAppClipDraftIfNeeded() -> Bool {
        guard let clipDraft = AppClipHandoffStore.readPendingDraft() else {
            return false
        }

        let filename = clipDraft.title.hasSuffix(".txt") ? clipDraft.title : "\(clipDraft.title).txt"
        let durableDraft = DurableDraft(
            id: "appclip-\(clipDraft.revisionID)",
            title: filename,
            text: clipDraft.text,
            encodingRawValue: String.Encoding.utf8.rawValue,
            hasBOM: false,
            lineEnding: "\n",
            updatedAt: clipDraft.savedAt,
            source: .appClip,
            appClipRevisionID: clipDraft.revisionID,
            wasActiveOnExit: true
        )

        do {
            try LocalDraftStore.shared.saveDraft(durableDraft)
        } catch {
            fileError = "BunnyPad could not save the incoming BunnyPad Mini note locally: \(error.localizedDescription)"
            showFileError = true
            return false
        }

        AppClipHandoffStore.acknowledgeDraft(revisionID: clipDraft.revisionID)
        refreshSavedDrafts()
        openDurableDraft(durableDraft)
        return true
    }

    @discardableResult
    private func drainPendingActions() -> Bool {
        var handledAny = false

        if importPendingAppClipDraftIfNeeded() {
            handledAny = true
        }

        while let inProcessRequest = AppActionCoordinator.shared.peekNextInProcessRequest() {
            handleControlRequest(inProcessRequest)
            AppActionCoordinator.shared.acknowledgeInProcessRequest(id: inProcessRequest.id)
            handledAny = true
        }

        if let mailboxRequest = ControlMailboxStore.peekPendingRequest() {
            handleControlRequest(mailboxRequest)
            ControlMailboxStore.acknowledgeRequest(id: mailboxRequest.id)
            handledAny = true
        }

        return handledAny
    }

    private func handleControlRequest(_ request: ControlMailboxRequest) {
        guard AppActionCoordinator.shared.markProcessedIfNew(request.id) else {
            return
        }

        switch request.kind {
        case .newQuickNote:
            createNewQuickNote()
        case .openRecentFile:
            guard let recentFileID = request.recentFileID, !recentFileID.isEmpty else {
                fileError = RecentFileOpenError.notFound.localizedDescription
                showFileError = true
                return
            }
            openRecentFile(id: recentFileID)
        }
    }
}
#endif
