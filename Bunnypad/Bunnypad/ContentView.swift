#if os(macOS)
import AppKit
#endif
import PencilKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    #if os(macOS)
    let document: NoteDocument
    #else
    @ObservedObject var document: NoteDocument
    #endif
    var documentURL: URL? = nil
    var onBack: (() -> Void)? = nil
    var onNewQuickNote: (() -> Void)? = nil
    @State private var session = EditorSession()
    @AppStorage("wordWrap") private var wordWrap = true
    @AppStorage("fontSize") private var fontSize = 16.0
    @AppStorage("editorFontName") private var editorFontName = "System Monospaced"
    @AppStorage("showStatusBar") private var showStatusBar = true
    @AppStorage("appTheme") private var appTheme = "gradient"
    @AppStorage("pencilOnlyDrawing") private var pencilOnlyDrawing = false
    @AppStorage("autoTranscribeHandwriting") private var autoTranscribeHandwriting = false
    #if os(macOS)
    @AppStorage("windowOpacity") private var windowOpacity = 0.95
    @AppStorage("touchMacModeEnabled") private var touchMacModeEnabled = true
    #endif
    @AppStorage("spellCheckingEnabled") private var spellCheckingEnabled = true
    @AppStorage("codeSyntaxHelpingEnabled") private var codeSyntaxHelpingEnabled = true

    @State private var showSettings = false
    @State private var showAbout = false
    @State private var showExportSheet = false
    @State private var fileToExport: ExportFileDocument?
    @State private var showSaveError = false
    @State private var saveError = ""
    @State private var isHandwritingMode = false
    @State private var handwritingDrawing = PKDrawing()

    private var exportContentType: UTType {
        let ext = (document.suggestedFilename as NSString).pathExtension
        if !ext.isEmpty, let utType = UTType(filenameExtension: ext) {
            return utType
        }
        return .plainText
    }

    var body: some View {
        ZStack {
            BunnyTheme.backgroundGradient(for: appTheme)
                .ignoresSafeArea()

            if appTheme == "skeuomorphic" {
                #if os(iOS)
                IOS6PaperBackground()
                    .ignoresSafeArea()
                #else
                SkeuomorphicPaperBackground()
                    .ignoresSafeArea()
                #endif
            }

            VStack(spacing: 0) {
                BunnyToolbar(
                    session: session,
                    showSettings: $showSettings,
                    showAbout: $showAbout,
                    onBack: onBack,
                    onSave: {
                        fileToExport = ExportFileDocument(snapshot: document.content, defaultFilename: document.suggestedFilename)
                        showExportSheet = true
                    },
                    theme: appTheme,
                    isHandwritingMode: $isHandwritingMode
                )
                if isHandwritingMode {
                    HandwritingPadView(
                        isPresented: $isHandwritingMode,
                        drawing: $handwritingDrawing,
                        document: document,
                        session: session,
                        theme: appTheme
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)
                } else {
                    NativeTextEditor(document: document, session: session, wrapsLines: wordWrap, fontSize: fontSize, fontName: editorFontName, theme: appTheme, spellCheckingEnabled: spellCheckingEnabled, codeSyntaxHelpingEnabled: codeSyntaxHelpingEnabled)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                if showStatusBar {
                    EditorStatusBar(session: session, document: document, theme: appTheme, isHandwritingMode: isHandwritingMode)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 340)
        .background(WindowConfigurator(opacity: windowOpacity, theme: appTheme))
        .ignoresSafeArea()
        #endif
        .preferredColorScheme(appTheme == "light" || appTheme == "skeuomorphic" ? .light : .dark)
        .focusedSceneValue(\.editorSession, session)
        .onChange(of: appTheme) { _, newTheme in
            updatePlatformAppIcon(for: newTheme)
        }
        .overlay {
            Rectangle().strokeBorder(.white.opacity(0.3), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .fileExporter(
            isPresented: $showExportSheet,
            document: fileToExport,
            contentType: exportContentType,
            defaultFilename: document.suggestedFilename
        ) { result in
            fileToExport = nil
            switch result {
            case .success(let url):
                document.suggestedFilename = url.lastPathComponent
                document.lastSavedText = document.content.text
                if let draftID = document.durableDraftID {
                    LocalDraftStore.shared.deleteDraft(id: draftID)
                    document.durableDraftID = nil
                }
                RecentFilesStore.shared.recordOpenedFile(url: url)
            case .failure(let error):
                saveError = error.localizedDescription
                showSaveError = true
            }
        }
        .alert("Unable to Save File", isPresented: $showSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError)
        }
        #if os(macOS)
        .onChange(of: documentURL) { _, newURL in
            if let newURL {
                RecentFilesStore.shared.recordOpenedFile(url: newURL)
            }
        }
        #else
        .onChange(of: document.content.text) { _, _ in
            if document.durableDraftID != nil {
                LocalDraftStore.shared.saveDocumentAsDraft(document, wasActiveOnExit: true)
            }
        }
        #endif
        .sheet(isPresented: $session.showGoToLine) {
            GoToLineView(session: session)
        }
        .sheet(isPresented: $showSettings) {
            #if os(iOS)
            if appTheme == "skeuomorphic" {
                SettingsView(
                    onDismiss: { showSettings = false },
                    onQuickNote: {
                        showSettings = false
                        onNewQuickNote?()
                    }
                )
            } else {
                NavigationStack {
                    SettingsView(onQuickNote: {
                        showSettings = false
                        onNewQuickNote?()
                    })
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { showSettings = false }
                                .foregroundStyle(BunnyTheme.gold)
                        }
                    }
                }
            }
            #else
            if appTheme == "skeuomorphic" {
                SettingsView(
                    onDismiss: { showSettings = false },
                    onQuickNote: {
                        showSettings = false
                        AppActionCoordinator.shared.requestNewQuickNote()
                    }
                )
            } else {
                NavigationStack {
                    SettingsView(onQuickNote: {
                        showSettings = false
                        AppActionCoordinator.shared.requestNewQuickNote()
                    })
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { showSettings = false }
                                .foregroundStyle(BunnyTheme.gold)
                        }
                    }
                }
            }
            #endif
        }
        .sheet(isPresented: $showAbout) {
            #if os(iOS)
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
            #else
            if appTheme == "skeuomorphic" {
                SettingsView(
                    initialTab: .about,
                    onDismiss: { showAbout = false }
                )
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
            #endif
        }
        .onAppear {
            #if os(macOS)
            if let documentURL {
                RecentFilesStore.shared.recordOpenedFile(url: documentURL)
            }
            #endif
            #if os(iOS)
            session.onPencilDoubleTap = {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    isHandwritingMode.toggle()
                }
            }
            #endif
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-screenshotEditor") {
                if document.content.text.isEmpty {
                    #if os(iOS)
                    document.content = TextSnapshot(text: """
# Welcome to BunnyPad! 🐰✨

BunnyPad is the cutest, fastest, and most delightful way to capture notes, thoughts, and ideas across all your Apple devices.

Features:
• Floating gold toolbar with one-tap text formatting
• Beautiful Bunny Gradient, Dark, and Light modern themes
• Nostalgic Apple skeuomorphic themes (Snow Leopard & iOS 6)
• Live word count, character count, and reading time stats
• Full iCloud syncing with instant background autosave
• Sandboxed plain text editing with markdown support

Enjoy writing with BunnyPad!
""")
                    #else
                    document.content = TextSnapshot(text: """
# Welcome to BunnyPad for Mac OS X! 🐰✨

BunnyPad brings the beloved nostalgic Mac OS X Snow Leopard Aqua aesthetic together with a lightning-fast, sandboxed plain text editor.

Features:
• Authentic Snow Leopard Aqua unified toolbar & brushed metal styling
• Specular glass Aqua buttons with custom active states
• Lucida Grande typography and classic pinstripe window background
• Live word and character counting status bar
• Seamless iCloud Drive syncing across macOS, iOS, and iPadOS
• Native find & replace with regex search support

Enjoy writing with BunnyPad!
""")
                    #endif
                }
                #if os(iOS)
                session.textView?.text = document.content.text
                #endif
            } else if args.contains("-screenshotSettings") {
                showSettings = true
            } else if args.contains("-screenshotAbout") {
                showAbout = true
            }
        }
    }
}

#if os(macOS)
private struct WindowConfigurator: NSViewRepresentable {
    let opacity: Double
    let theme: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            configureWindow(for: view, coordinator: context.coordinator)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if nsView.window != nil {
            configureWindow(for: nsView, coordinator: context.coordinator)
        } else {
            DispatchQueue.main.async {
                configureWindow(for: nsView, coordinator: context.coordinator)
            }
        }
    }

    private func configureWindow(for view: NSView, coordinator: Coordinator) {
        guard let window = view.window else { return }
        let windowID = ObjectIdentifier(window)
        let needsInitialSetup = coordinator.configuredWindowID != windowID
        let needsOpacityUpdate = coordinator.appliedOpacity != opacity
        let needsThemeUpdate = coordinator.appliedTheme != theme

        guard needsInitialSetup || needsOpacityUpdate || needsThemeUpdate else { return }

        if needsInitialSetup {
            if !window.titlebarAppearsTransparent {
                window.titlebarAppearsTransparent = true
            }
            if window.titleVisibility != .hidden {
                window.titleVisibility = .hidden
            }
            if !window.styleMask.contains(.fullSizeContentView) {
                window.styleMask.insert(.fullSizeContentView)
            }
            if !window.isOpaque {
                window.isOpaque = true
            }
            coordinator.configuredWindowID = windowID
        }

        if needsInitialSetup || needsThemeUpdate {
            window.backgroundColor = BunnyTheme.nsWindowBackgroundColor(for: theme)
            coordinator.appliedTheme = theme
        }

        if needsInitialSetup || needsOpacityUpdate {
            let clampedOpacity = CGFloat(min(max(opacity, 0.2), 1.0))
            if abs(window.alphaValue - clampedOpacity) > 0.001 {
                window.alphaValue = clampedOpacity
            }
            coordinator.appliedOpacity = opacity
        }
    }

    final class Coordinator {
        var configuredWindowID: ObjectIdentifier?
        var appliedOpacity: Double?
        var appliedTheme: String?
    }
}
#endif

private struct EditorStatusBar: View {
    let session: EditorSession
    @ObservedObject var document: NoteDocument
    var theme: String = "gradient"
    var isHandwritingMode: Bool = false

    private var content: TextSnapshot {
        document.content
    }

    var body: some View {
        if isHandwritingMode {
            handwritingStatusBar
        } else {
            #if os(iOS)
            if theme == "skeuomorphic" {
                ios6StatusBar
            } else {
                defaultStatusBar
            }
            #else
            defaultStatusBar
            #endif
        }
    }

    private var handwritingStatusBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "applepencil")
                .font(.caption.bold())
                .foregroundStyle(BunnyTheme.gold)
            Text("Apple Pencil & Handwriting Mode")
                .font(.caption.bold())
            Spacer()
            Text("Tap Transcribe to convert into note")
                .font(.caption)
                .opacity(0.85)
        }
        .font(.caption)
        .foregroundStyle(theme == "skeuomorphic" ? Color(red: 0.95, green: 0.90, blue: 0.80) : .white)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(
            theme == "skeuomorphic"
                ? LinearGradient(
                    colors: [
                        Color(red: 0.32, green: 0.18, blue: 0.09),
                        Color(red: 0.18, green: 0.10, blue: 0.05)
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                : BunnyTheme.barGradient(for: theme)
        )
        .overlay(alignment: .top) {
            Rectangle()
                .fill(theme == "skeuomorphic" ? Color(red: 0.85, green: 0.72, blue: 0.45).opacity(0.4) : .white.opacity(0.25))
                .frame(height: 1)
        }
    }

    #if os(iOS)
    private var ios6StatusBar: some View {
        HStack {
            Text("Ln \(session.line), Col \(session.column)")
            Spacer()
            Text("\(content.characterCount) characters")
            Divider().frame(height: 12)
            Text(content.encoding == .utf8 ? "UTF-8" : content.encoding == .isoLatin1 ? "Latin-1" : "UTF-16")
            Text(content.lineEnding == "\r\n" ? "CRLF" : content.lineEnding == "\r" ? "CR" : "LF")
        }
        .font(.caption.bold())
        .foregroundStyle(Color(red: 0.95, green: 0.90, blue: 0.80))
        .shadow(color: Color.black.opacity(0.85), radius: 0, x: 0, y: -1)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.32, green: 0.18, blue: 0.09),
                    Color(red: 0.18, green: 0.10, blue: 0.05)
                ],
                startPoint: .top, endPoint: .bottom
            )
        )
        .overlay(alignment: .top) {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(Color.white.opacity(0.2))
                    .frame(height: 1)
            }
        }
    }
    #endif

    private var defaultStatusBar: some View {
        HStack {
            Text("Ln \(session.line), Col \(session.column)")
            Spacer()
            Text("\(content.characterCount) characters")
            Divider().frame(height: 12)
            Text(content.encoding == .utf8 ? "UTF-8" : content.encoding == .isoLatin1 ? "Latin-1" : "UTF-16")
            Text(content.lineEnding == "\r\n" ? "CRLF" : content.lineEnding == "\r" ? "CR" : "LF")
        }
        .font(.caption)
        .foregroundStyle(theme == "skeuomorphic" ? Color(red: 0.95, green: 0.90, blue: 0.80) : .white)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(BunnyTheme.barGradient(for: theme))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(theme == "skeuomorphic" ? Color(red: 0.85, green: 0.72, blue: 0.45).opacity(0.4) : .white.opacity(0.25))
                .frame(height: 1)
        }
    }
}

private struct GoToLineView: View {
    let session: EditorSession
    @Environment(\.dismiss) private var dismiss
    @State private var line = ""
    @State private var invalidLine = false
    @AppStorage("appTheme") private var appTheme = "gradient"

    var body: some View {
        ZStack {
            BunnyTheme.backgroundGradient(for: appTheme).ignoresSafeArea()

            VStack(spacing: 16) {
                Text("Go to Line").font(.headline).foregroundStyle(BunnyTheme.textColor(for: appTheme))
                TextField("Line number", text: $line)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 120)
                if invalidLine {
                    Text("Invalid line number").font(.caption).foregroundStyle(.red)
                }
                HStack {
                    Button("Cancel") { dismiss() }
                    Button("Go") {
                        guard let number = Int(line), session.go(to: number) else {
                            invalidLine = true
                            return
                        }
                        dismiss()
                    }
                    .foregroundStyle(BunnyTheme.textColor(for: appTheme))
                    .keyboardShortcut(.defaultAction)
                }
            }
            .tint(BunnyTheme.gold)
            .padding(24)
        }
    }
}

struct SettingsView: View {
    #if os(macOS)
    var initialTab: OSXPreferencesTab = .general
    #endif
    var onDismiss: (() -> Void)? = nil
    var onQuickNote: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @AppStorage("wordWrap") private var wordWrap = true
    @AppStorage("fontSize") private var fontSize = 16.0
    @AppStorage("editorFontName") private var editorFontName = "System Monospaced"
    @AppStorage("showStatusBar") private var showStatusBar = true
    @AppStorage("appTheme") private var appTheme = "gradient"
    @AppStorage("pencilOnlyDrawing") private var pencilOnlyDrawing = false
    @AppStorage("autoTranscribeHandwriting") private var autoTranscribeHandwriting = false
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    @AppStorage("windowOpacity") private var windowOpacity = 0.95
    @AppStorage("showMenuBarItem") private var showMenuBarItem = true
    @AppStorage("menuBarLoginStatus") private var menuBarLoginStatus = ""
    @AppStorage("touchMacModeEnabled") private var touchMacModeEnabled = true
    @AppStorage("autoCheckForDMGUpdates") private var autoCheckForDMGUpdates = true
    @State private var osxTab: OSXPreferencesTab = .general
    @State private var legacyEntranceTriggered: Bool = false
    @State private var isFontMenuOpen: Bool = false
    @State private var fontButtonFrame: CGRect = .zero
    #endif
    #if os(iOS)
    @State private var ios6EntranceTriggered: Bool = false
    #endif
    @AppStorage("spellCheckingEnabled") private var spellCheckingEnabled = true
    @AppStorage("codeSyntaxHelpingEnabled") private var codeSyntaxHelpingEnabled = true

    var body: some View {
        Group {
            #if os(iOS)
            if appTheme == "skeuomorphic" {
                ios6SettingsContent
            } else {
                defaultSettingsContent
            }
            #elseif os(macOS)
            if appTheme == "skeuomorphic" {
                osxLegacySettingsContent
            } else {
                defaultSettingsContent
            }
            #else
            defaultSettingsContent
            #endif
        }
        .onChange(of: appTheme) { _, newTheme in
            updatePlatformAppIcon(for: newTheme)
        }
    }

    #if os(iOS)
    private var ios6SettingsContent: some View {
        ZStack {
            IOS6LinenBackground()

            VStack(spacing: 0) {

                IOS6ModalNavBar(title: "Settings") {
                    if let onDismiss {
                        onDismiss()
                    } else {
                        dismiss()
                    }
                }

                ScrollView {
                    VStack(spacing: 18) {

                        VStack(alignment: .leading, spacing: 6) {
                            IOS6SectionHeader(title: "Theme Options")
                            IOS6SegmentedControl(
                                selected: $appTheme,
                                options: [
                                    IOS6SegmentedOption(title: "Default", icon: "AboutLogo", value: "gradient"),
                                    IOS6SegmentedOption(title: "Legacy", icon: "LegacyLogo", value: "skeuomorphic")
                                ]
                            )
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            IOS6SectionHeader(title: "Font Family")
                            IOS6WheelRollerCard {
                                Picker("Font Family", selection: $editorFontName) {
                                    ForEach(EditorFontHelper.options) { option in
                                        Text(option.displayName).tag(option.id)
                                    }
                                }
                                .pickerStyle(.wheel)
                                .labelsHidden()
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            IOS6SectionHeader(title: "Editor Preferences")
                            IOS6GroupedCard {
                                HStack {
                                    Text("Wrap Lines")
                                        .font(.system(size: 16, weight: .regular))
                                        .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))
                                    Spacer()
                                    IOS6Switch(isOn: $wordWrap)
                                }
                                .frame(height: 34)

                                Divider()

                                HStack {
                                    Text("Show Status Bar")
                                        .font(.system(size: 16, weight: .regular))
                                        .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))
                                    Spacer()
                                    IOS6Switch(isOn: $showStatusBar)
                                }
                                .frame(height: 34)

                                Divider()

                                HStack {
                                    Text("Spell Checking")
                                        .font(.system(size: 16, weight: .regular))
                                        .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))
                                    Spacer()
                                    IOS6Switch(isOn: $spellCheckingEnabled)
                                }
                                .frame(height: 34)

                                Divider()

                                HStack {
                                    Text("Code Syntax Helping")
                                        .font(.system(size: 16, weight: .regular))
                                        .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))
                                    Spacer()
                                    IOS6Switch(isOn: $codeSyntaxHelpingEnabled)
                                }
                                .frame(height: 34)



                                Divider()

                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text("Font Size")
                                            .font(.system(size: 16, weight: .regular))
                                            .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))
                                        Spacer()
                                        Text("\(Int(fontSize)) pt")
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(Color(red: 0.25, green: 0.35, blue: 0.55))
                                    }

                                    HStack(spacing: 12) {
                                        Text("A")
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundStyle(Color(red: 0.48, green: 0.48, blue: 0.52))

                                        IOS6Slider(value: $fontSize, in: 10...32, step: 1)

                                        Text("A")
                                            .font(.system(size: 20, weight: .bold))
                                            .foregroundStyle(Color(red: 0.48, green: 0.48, blue: 0.52))
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }

                        #if os(iOS)

                        VStack(alignment: .leading, spacing: 6) {
                            IOS6SectionHeader(title: "Apple Pencil & Handwriting")
                            IOS6GroupedCard {
                                HStack {
                                    Text("Pencil Only (Palm Rejection)")
                                        .font(.system(size: 16, weight: .regular))
                                        .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))
                                    Spacer()
                                    IOS6Switch(isOn: $pencilOnlyDrawing)
                                }
                                .frame(height: 34)

                                Divider()

                                HStack {
                                    Text("Auto-Transcribe on Exit")
                                        .font(.system(size: 16, weight: .regular))
                                        .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))
                                    Spacer()
                                    IOS6Switch(isOn: $autoTranscribeHandwriting)
                                }
                                .frame(height: 34)
                            }
                        }
                        #endif
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 16)
                }
            }
        }
        .offset(y: ios6EntranceTriggered ? 0 : 70)
        .opacity(ios6EntranceTriggered ? 1.0 : 0.0)
        .animation(.easeOut(duration: 0.28), value: ios6EntranceTriggered)
        .onAppear {
            ios6EntranceTriggered = true
        }
    }
    #endif

    private var defaultSettingsContent: some View {
        ZStack {
            BunnyTheme.backgroundGradient(for: appTheme)
                .ignoresSafeArea()

            if appTheme == "skeuomorphic" {
                SkeuomorphicPaperBackground()
                    .ignoresSafeArea()
            }

            ScrollView {
                VStack(spacing: 20) {

                    HStack {
                        Image(systemName: "gearshape.fill")
                            .font(.title2)
                            .foregroundStyle(BunnyTheme.gold)
                        Text("Settings")
                            .font(.title2.bold())
                            .foregroundStyle(BunnyTheme.textColor(for: appTheme))
                        Spacer()
                    }
                    .padding(.bottom, 4)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("QUICK SETTINGS")
                            .font(.caption.bold())
                            .foregroundStyle(BunnyTheme.gold)

                        #if os(macOS)
                        Toggle("Show BunnyPad in Menu Bar", isOn: $showMenuBarItem)
                            .tint(BunnyTheme.gold)
                        if showMenuBarItem {
                            Text(menuBarLoginStatus)
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.8))
                                .fixedSize(horizontal: false, vertical: true)
                            HStack {
                                Button("Enable Launch at Login") {
                                    MenuBarLoginItem.configure(isVisible: true, userChangedPreference: true)
                                }
                                Button("Login Items Settings…") {
                                    MenuBarLoginItem.openSettings()
                                }
                            }
                            .font(.caption)
                        }
                        if #available(macOS 15.0, *) {
                            Text("To add Quick Note to Control Center or the Menu Bar, open Control Center, click Edit Controls, then choose BunnyPad → Quick Note.")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.8))
                        } else {
                            Text("Create a quick note from the BunnyPad menu bar item.")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        #else
                        Button {
                            onQuickNote?()
                        } label: {
                            HStack {
                                Image(systemName: "bolt.fill")
                                    .foregroundStyle(BunnyTheme.gold)
                                Text("New Quick Note Now")
                                    .fontWeight(.medium)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.5))
                            }
                            .foregroundStyle(.white)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 12)
                            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        if #available(iOS 18.0, *) {
                            Text("To add Quick Note to Control Centre, open Control Centre, touch and hold the background, tap Add a Control, then choose BunnyPad → Quick Note.")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        #endif
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 18)
                            .fill(appTheme == "skeuomorphic" ? AnyShapeStyle(Color(red: 0.22, green: 0.14, blue: 0.08).opacity(0.85)) : AnyShapeStyle(Color.black.opacity(0.35)))
                            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(appTheme == "skeuomorphic" ? Color(red: 0.85, green: 0.72, blue: 0.45).opacity(0.5) : .white.opacity(0.25), lineWidth: 1))
                    )

                    #if os(iOS)

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "applepencil")
                                .foregroundStyle(BunnyTheme.gold)
                            Text("APPLE PENCIL & HANDWRITING")
                                .font(.caption.bold())
                                .foregroundStyle(BunnyTheme.gold)
                        }

                        Toggle("Apple Pencil Only (Palm Rejection)", isOn: $pencilOnlyDrawing)
                            .tint(BunnyTheme.gold)

                        Text("Ignores finger touches when drawing on the handwriting canvas so you can comfortably rest your palm.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.75))

                        Divider().background(Color.white.opacity(0.15))

                        Toggle("Auto-Transcribe on Exit", isOn: $autoTranscribeHandwriting)
                            .tint(BunnyTheme.gold)

                        Text("Automatically transcribes handwritten notes into typed text when switching back to Text Mode.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 18)
                            .fill(appTheme == "skeuomorphic" ? AnyShapeStyle(Color(red: 0.22, green: 0.14, blue: 0.08).opacity(0.85)) : AnyShapeStyle(Color.black.opacity(0.35)))
                            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(appTheme == "skeuomorphic" ? Color(red: 0.85, green: 0.72, blue: 0.45).opacity(0.5) : .white.opacity(0.25), lineWidth: 1))
                    )
                    #elseif os(macOS)

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "hand.draw.fill")
                                .foregroundStyle(BunnyTheme.gold)
                            Text("TOUCH MAC & HANDWRITING")
                                .font(.caption.bold())
                                .foregroundStyle(BunnyTheme.gold)
                        }

                        HStack {
                            Image(systemName: TouchDeviceManager.shared.isTouchScreenAvailable ? "checkmark.circle.fill" : "display")
                                .foregroundStyle(TouchDeviceManager.shared.isTouchScreenAvailable ? .green : .white.opacity(0.6))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(TouchDeviceManager.shared.isTouchScreenAvailable ? "Multi-Touch Display Detected" : "Direct Touch Enabled")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.white)
                                Text(TouchDeviceManager.shared.isTouchScreenAvailable ? "Native touch gestures, direct finger selection, and canvas drawing active." : "Direct touch, trackpad drawing, and pinch magnification active.")
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.7))
                            }
                            Spacer()
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))

                        Divider().background(Color.white.opacity(0.15))

                        Toggle("Palm Rejection (Direct Touch Only)", isOn: $pencilOnlyDrawing)
                            .tint(BunnyTheme.gold)

                        Text("Filters out resting palm touches when drawing on the canvas or writing on the touchscreen.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.75))

                        Divider().background(Color.white.opacity(0.15))

                        Toggle("Auto-Transcribe on Exit", isOn: $autoTranscribeHandwriting)
                            .tint(BunnyTheme.gold)

                        Text("Automatically transcribes handwritten notes into typed text when switching back to Text Mode.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 18)
                            .fill(appTheme == "skeuomorphic" ? AnyShapeStyle(Color(red: 0.22, green: 0.14, blue: 0.08).opacity(0.85)) : AnyShapeStyle(Color.black.opacity(0.35)))
                            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(appTheme == "skeuomorphic" ? Color(red: 0.85, green: 0.72, blue: 0.45).opacity(0.5) : .white.opacity(0.25), lineWidth: 1))
                    )
                    #endif

                    VStack(alignment: .leading, spacing: 12) {
                        Text("THEME OPTIONS")
                            .font(.caption.bold())
                            .foregroundStyle(BunnyTheme.gold)

                        HStack(spacing: 12) {
                            #if os(macOS)
                            themeOption(title: "Default", icon: "AboutLogo", value: "gradient")
                            themeOption(title: "Legacy", icon: "MacLegacyLogo", value: "skeuomorphic")
                            #else
                            themeOption(title: "Default", icon: "AboutLogo", value: "gradient")
                            themeOption(title: "Legacy", icon: "LegacyLogo", value: "skeuomorphic")
                            #endif
                        }
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 18)
                            .fill(appTheme == "skeuomorphic" ? AnyShapeStyle(Color(red: 0.22, green: 0.14, blue: 0.08).opacity(0.85)) : AnyShapeStyle(Color.black.opacity(0.35)))
                            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(appTheme == "skeuomorphic" ? Color(red: 0.85, green: 0.72, blue: 0.45).opacity(0.5) : .white.opacity(0.25), lineWidth: 1))
                    )



                    VStack(alignment: .leading, spacing: 12) {
                        Text("EDITOR PREFERENCES")
                            .font(.caption.bold())
                            .foregroundStyle(BunnyTheme.gold)

                        Toggle("Wrap Lines", isOn: $wordWrap)
                            .tint(BunnyTheme.gold)
                        Toggle("Show Status Bar", isOn: $showStatusBar)
                            .tint(BunnyTheme.gold)
                        Toggle("Spell Checking", isOn: $spellCheckingEnabled)
                            .tint(BunnyTheme.gold)
                        Toggle("Code Syntax Helping", isOn: $codeSyntaxHelpingEnabled)
                            .tint(BunnyTheme.gold)

                        HStack {
                            Text("Font Family")
                                .foregroundStyle(.white)
                            Spacer()
                            Picker("", selection: $editorFontName) {
                                ForEach(EditorFontHelper.options) { option in
                                    Text(option.displayName).tag(option.id)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(BunnyTheme.gold)
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Font Size")
                                    .foregroundStyle(.white)
                                Spacer()
                                Text("\(Int(fontSize)) pt").bold().foregroundStyle(BunnyTheme.gold)
                            }
                            Slider(value: $fontSize, in: 10...32, step: 1)
                                .tint(BunnyTheme.gold)
                        }
                        .padding(.top, 4)
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 18)
                            .fill(appTheme == "skeuomorphic" ? AnyShapeStyle(Color(red: 0.22, green: 0.14, blue: 0.08).opacity(0.85)) : AnyShapeStyle(Color.black.opacity(0.35)))
                            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(appTheme == "skeuomorphic" ? Color(red: 0.85, green: 0.72, blue: 0.45).opacity(0.5) : .white.opacity(0.25), lineWidth: 1))
                    )

                    #if os(macOS)
                    if MacUpdateManager.shared.isDMGDistribution {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .foregroundStyle(BunnyTheme.gold)
                                Text("SOFTWARE UPDATES")
                                    .font(.caption.bold())
                                    .foregroundStyle(BunnyTheme.gold)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text("Installed: \(MacUpdateManager.shared.currentVersionDisplay)")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.white)
                                Text("Channel: \(MacUpdateManager.shared.distributionChannel.displayName)")
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.75))
                                if let lastChecked = MacUpdateManager.shared.lastCheckedDate {
                                    Text("Last checked \(lastChecked.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                            }

                            Toggle("Automatically check for updates", isOn: $autoCheckForDMGUpdates)
                                .tint(BunnyTheme.gold)

                            Button {
                                openWindow(id: "updater")
                                MacUpdateManager.shared.checkForUpdates(userInitiated: true)
                            } label: {
                                Label("Check for Updates…", systemImage: "arrow.down.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(BunnyTheme.gold, in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(16)
                        .background(
                            RoundedRectangle(cornerRadius: 18)
                                .fill(appTheme == "skeuomorphic" ? AnyShapeStyle(Color(red: 0.22, green: 0.14, blue: 0.08).opacity(0.85)) : AnyShapeStyle(Color.black.opacity(0.35)))
                                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(appTheme == "skeuomorphic" ? Color(red: 0.85, green: 0.72, blue: 0.45).opacity(0.5) : .white.opacity(0.25), lineWidth: 1))
                        )
                    }
                    #endif
                }
                .foregroundStyle(.white)
                .padding(20)
                #if os(macOS)
                .frame(width: 440)
                #endif
            }
        }
    }

    private func themeOption(title: LocalizedStringKey, icon: String, value: String) -> some View {
        Button {
            appTheme = value
        } label: {
            HStack(spacing: 8) {
                Image(icon)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .clipShape(RoundedRectangle(cornerRadius: 5))

                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appTheme == value ? Color.black : Color.white)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                appTheme == value ? BunnyTheme.gold : Color.white.opacity(0.12),
                in: RoundedRectangle(cornerRadius: 10)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(appTheme == value ? BunnyTheme.gold : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(appTheme == value ? .isSelected : [])
    }

    #if os(macOS)
    private var osxLegacySettingsContent: some View {
        ZStack(alignment: .topLeading) {
            OSXAquaWindowBackground()

            VStack(spacing: 0) {
                OSXPreferencesToolbar(selectedTab: $osxTab, onDismiss: onDismiss)

                ScrollView {
                    VStack(spacing: 16) {
                        switch osxTab {
                        case .general:
                            osxGeneralPane
                        case .editor:
                            osxEditorPane
                        case .theme:
                            osxThemePane
                        case .about:
                            osxAboutPane
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: 520)
                    .animation(.easeInOut(duration: 0.22), value: osxTab)
                }
            }

            if isFontMenuOpen {
                Color.black.opacity(0.001)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        isFontMenuOpen = false
                    }

                OSXLegacyAquaFontDropdown(
                    selectedFontName: $editorFontName,
                    fonts: EditorFontHelper.options,
                    isOpen: $isFontMenuOpen
                )
                .offset(
                    x: fontButtonFrame.minX,
                    y: fontButtonFrame.maxY + 2
                )
                .zIndex(9999)
            }
        }
        .coordinateSpace(name: "SettingsRoot")
        .onPreferenceChange(FontButtonFramePreferenceKey.self) { frame in
            fontButtonFrame = frame
        }
        .onChange(of: osxTab) { _, _ in
            isFontMenuOpen = false
        }
        .frame(minWidth: 500, idealWidth: 540, maxWidth: 580, minHeight: 440, idealHeight: 480)
        .offset(y: legacyEntranceTriggered ? 0 : -35)
        .scaleEffect(legacyEntranceTriggered ? 1.0 : 0.95, anchor: .top)
        .opacity(legacyEntranceTriggered ? 1.0 : 0.0)
        .animation(.easeOut(duration: 0.28), value: legacyEntranceTriggered)
        .onAppear {
            osxTab = initialTab
            legacyEntranceTriggered = true
        }
    }

    private var osxGeneralPane: some View {
        VStack(spacing: 14) {
            OSXGroupBox(title: "Menu Bar") {
                VStack(alignment: .leading, spacing: 10) {
                    OSXAquaCheckbox(title: "Show BunnyPad in menu bar", isOn: $showMenuBarItem)

                    if showMenuBarItem {
                        Text(menuBarLoginStatus)
                            .font(.system(size: 11))
                            .foregroundStyle(Color(red: 0.35, green: 0.35, blue: 0.38))
                            .shadow(color: Color.white.opacity(0.8), radius: 0, x: 0, y: 1)
                            .padding(.leading, 24)

                        HStack(spacing: 10) {
                            OSXAquaButton(title: "Enable Launch at Login") {
                                MenuBarLoginItem.configure(isVisible: true, userChangedPreference: true)
                            }
                            OSXAquaButton(title: "Login Items Settings…") {
                                MenuBarLoginItem.openSettings()
                            }
                        }
                        .padding(.leading, 24)
                    }
                }
            }

            if MacUpdateManager.shared.isDMGDistribution {
                OSXGroupBox(title: "Software Updates") {
                    VStack(alignment: .leading, spacing: 10) {
                        OSXAquaCheckbox(title: "Automatically check for updates", isOn: $autoCheckForDMGUpdates)

                        Text("Installed: \(MacUpdateManager.shared.currentVersionDisplay) • \(MacUpdateManager.shared.distributionChannel.displayName)")
                            .font(.system(size: 11))
                            .foregroundStyle(Color(red: 0.35, green: 0.35, blue: 0.38))
                            .shadow(color: Color.white.opacity(0.8), radius: 0, x: 0, y: 1)
                            .padding(.leading, 24)

                        if let lastChecked = MacUpdateManager.shared.lastCheckedDate {
                            Text("Last checked: \(lastChecked.formatted(date: .abbreviated, time: .shortened))")
                                .font(.system(size: 11))
                                .foregroundStyle(Color(red: 0.42, green: 0.42, blue: 0.46))
                                .shadow(color: Color.white.opacity(0.8), radius: 0, x: 0, y: 1)
                                .padding(.leading, 24)
                        }

                        OSXAquaButton(title: "Check for Updates…") {
                            openWindow(id: "updater")
                            MacUpdateManager.shared.checkForUpdates(userInitiated: true)
                        }
                        .padding(.leading, 24)
                    }
                }
            }
        }
    }

    private var osxEditorPane: some View {
        VStack(spacing: 14) {
            OSXGroupBox(title: "Plain Text Font") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text("Font:")
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 50, alignment: .trailing)
                            .fixedSize(horizontal: true, vertical: false)
                            .lineLimit(1)
                            .foregroundStyle(Color(red: 0.20, green: 0.20, blue: 0.22))
                            .shadow(color: Color.white.opacity(0.8), radius: 0, x: 0, y: 1)

                        OSXLegacyAquaFontSelector(
                            selectedFontName: editorFontName,
                            fonts: EditorFontHelper.options,
                            isOpen: $isFontMenuOpen
                        )

                        OSXAquaButton(title: "Select…") {
                            let f = EditorFontHelper.font(name: editorFontName, size: fontSize, isSkeuomorphic: true)
                            NSFontManager.shared.setSelectedFont(f, isMultiple: false)
                            NSFontManager.shared.orderFrontFontPanel(nil)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .zIndex(100)

                    HStack(spacing: 8) {
                        Text("Size:")
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 50, alignment: .trailing)
                            .fixedSize(horizontal: true, vertical: false)
                            .lineLimit(1)
                            .foregroundStyle(Color(red: 0.20, green: 0.20, blue: 0.22))
                            .shadow(color: Color.white.opacity(0.8), radius: 0, x: 0, y: 1)

                        OSXAquaSlider(value: $fontSize, range: 9...36, step: 1)

                        Text("\(Int(fontSize)) pt")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 44, alignment: .leading)
                            .fixedSize(horizontal: true, vertical: false)
                            .lineLimit(1)
                            .foregroundStyle(Color(red: 0.20, green: 0.20, blue: 0.22))
                            .shadow(color: Color.white.opacity(0.8), radius: 0, x: 0, y: 1)
                    }

                    HStack(spacing: 4) {
                        Text("Preset:")
                            .font(.system(size: 11, weight: .medium))
                            .frame(width: 50, alignment: .trailing)
                            .fixedSize(horizontal: true, vertical: false)
                            .lineLimit(1)
                            .foregroundStyle(Color(red: 0.35, green: 0.35, blue: 0.38))

                        ForEach([9, 10, 11, 12, 14, 18, 24], id: \.self) { pt in
                            Button {
                                fontSize = Double(pt)
                            } label: {
                                Text("\(pt)")
                                    .font(.system(size: 11, weight: Int(fontSize) == pt ? .bold : .regular))
                                    .fixedSize(horizontal: true, vertical: false)
                                    .lineLimit(1)
                                    .foregroundStyle(Int(fontSize) == pt ? Color(red: 0.08, green: 0.35, blue: 0.85) : Color(red: 0.20, green: 0.20, blue: 0.22))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        RoundedRectangle(cornerRadius: 3)
                                            .fill(Int(fontSize) == pt ? Color.black.opacity(0.12) : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Sample:")
                            .font(.system(size: 10, weight: .semibold))
                            .fixedSize(horizontal: true, vertical: false)
                            .lineLimit(1)
                            .foregroundStyle(Color(red: 0.38, green: 0.38, blue: 0.40))

                        Text("1234567890 The quick brown fox jumps over the lazy dog.")
                            .font(Font(EditorFontHelper.font(name: editorFontName, size: min(fontSize, 16), isSkeuomorphic: true)))
                            .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.15))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color.white)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 4)
                                            .strokeBorder(Color.black.opacity(0.30), lineWidth: 1)
                                    )
                            )
                            .shadow(color: Color.black.opacity(0.06), radius: 1, x: 0, y: 1)
                    }
                }
            }
            .zIndex(100)

            OSXGroupBox(title: "Editor Preferences") {
                VStack(alignment: .leading, spacing: 10) {
                    OSXAquaCheckbox(title: "Wrap lines automatically to window width", isOn: $wordWrap)
                    OSXAquaCheckbox(title: "Show document status bar (lines, columns, character count)", isOn: $showStatusBar)
                    OSXAquaCheckbox(title: "Check spelling while typing", isOn: $spellCheckingEnabled)
                    OSXAquaCheckbox(title: "Enable code syntax helping", isOn: $codeSyntaxHelpingEnabled)
                }
            }
            .zIndex(1)
        }
    }

    private var osxAboutPane: some View {
        VStack(spacing: 16) {
            Image("MacLegacyLogo")
                .renderingMode(.original)
                .resizable()
                .scaledToFit()
                .frame(width: 88, height: 88)
                .shadow(color: Color.black.opacity(0.35), radius: 4, x: 0, y: 2)
                .padding(.top, 4)

            VStack(spacing: 3) {
                Text("BunnyPad")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Color(red: 0.15, green: 0.15, blue: 0.18))
                    .shadow(color: Color.white.opacity(0.9), radius: 0, x: 0, y: 1)

                Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "7")")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(red: 0.45, green: 0.45, blue: 0.48))
                    .shadow(color: Color.white.opacity(0.8), radius: 0, x: 0, y: 1)

                Text("The Newest and Cutest way to take notes")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(red: 0.30, green: 0.30, blue: 0.33))
                    .shadow(color: Color.white.opacity(0.8), radius: 0, x: 0, y: 1)
            }

            OSXGroupBox(title: "About BunnyPad") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("BunnyPad by GSYT Productions")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(red: 0.16, green: 0.16, blue: 0.18))

                    Text("An open-source notepad, dedicated to PBbunnypower. This native macOS and iOS app is developed by Aoterno Technologies, based on the original BunnyPad app.")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(red: 0.35, green: 0.35, blue: 0.38))
                        .fixedSize(horizontal: false, vertical: true)

                    Divider()

                    Text("Original app by GarryStraitYT. Dedicated to PBbunnypower, creator of the BunnyPad icon. Thanks to the BunnyPad contributors.")
                        .font(.system(size: 10))
                        .foregroundStyle(Color(red: 0.50, green: 0.50, blue: 0.55))
                        .fixedSize(horizontal: false, vertical: true)

                    Divider()

                    Link("BunnyPad source and contributors", destination: bunnyPadRepositoryURL)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color(red: 0.08, green: 0.44, blue: 0.85))

                    Text("Licensed under Apache License 2.0")
                        .font(.system(size: 10))
                        .foregroundStyle(Color(red: 0.50, green: 0.50, blue: 0.55))
                }
            }
        }
    }

    private var osxThemePane: some View {
        VStack(spacing: 14) {
            OSXGroupBox(title: "Appearance & Themes") {
                VStack(spacing: 12) {
                    themeCard(
                        themeId: "gradient",
                        title: "Modern Gradient",
                        subtitle: "Sleek glowing dark gradients, neon accents, and contemporary styling.",
                        iconName: "AboutLogo"
                    )

                    themeCard(
                        themeId: "skeuomorphic",
                        title: "Classic Mac OS X (Snow Leopard)",
                        subtitle: "Authentic Aqua pinstripes, classic brushed metal headers, and glossy buttons.",
                        iconName: "MacLegacyLogo"
                    )
                }
            }

            OSXGroupBox(title: "Display & Controls") {
                VStack(alignment: .leading, spacing: 10) {
                    OSXAquaCheckbox(title: "Touch Mac mode (enlarged hit targets and touch controls)", isOn: $touchMacModeEnabled)
                }
            }
        }
    }

    private func themeCard(themeId: String, title: String, subtitle: String, iconName: String) -> some View {
        let isSelected = appTheme == themeId
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                appTheme = themeId
            }
        } label: {
            HStack(spacing: 14) {
                Image(iconName)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .shadow(color: Color.black.opacity(0.2), radius: 2, x: 0, y: 1)

                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(title)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color(red: 0.15, green: 0.15, blue: 0.18))
                            .shadow(color: Color.white.opacity(0.8), radius: 0, x: 0, y: 1)
                        Spacer()
                        if isSelected {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(Color(red: 0.12, green: 0.45, blue: 0.90))
                                Text("Active")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Color(red: 0.12, green: 0.45, blue: 0.90))
                            }
                        }
                    }

                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(Color(red: 0.38, green: 0.38, blue: 0.42))
                        .shadow(color: Color.white.opacity(0.8), radius: 0, x: 0, y: 1)
                        .lineLimit(2)
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(
                        isSelected
                            ? LinearGradient(
                                colors: [Color.white, Color(red: 0.93, green: 0.96, blue: 1.0)],
                                startPoint: .top, endPoint: .bottom
                            )
                            : LinearGradient(
                                colors: [Color.white.opacity(0.6), Color(white: 0.94).opacity(0.6)],
                                startPoint: .top, endPoint: .bottom
                            )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(
                        isSelected ? Color(white: 0.38) : Color.black.opacity(0.18),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            )
            .shadow(color: Color.black.opacity(isSelected ? 0.10 : 0.04), radius: 2, x: 0, y: 1)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }
    #endif
}

#Preview("About BunnyPad") {
    AboutView()
}

struct AboutView: View {
    var theme: String? = nil
    var onDismiss: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appTheme") private var storedTheme = "gradient"
    #if os(macOS)
    @State private var legacyAboutEntranceTriggered: Bool = false
    #endif
    #if os(iOS)
    @State private var ios6AboutEntranceTriggered: Bool = false
    #endif

    private var appTheme: String {
        theme ?? storedTheme
    }

    var body: some View {
        #if os(iOS)
        if appTheme == "skeuomorphic" {
            ios6AboutContent
        } else {
            defaultAboutContent
        }
        #elseif os(macOS)
        if appTheme == "skeuomorphic" {
            osxLegacyAboutContent
        } else {
            defaultAboutContent
        }
        #else
        defaultAboutContent
        #endif
    }

    #if os(iOS)
    private var ios6AboutContent: some View {
        ZStack {
            IOS6LinenBackground()

            VStack(spacing: 0) {
                IOS6ModalNavBar(title: "About") {
                    if let onDismiss {
                        onDismiss()
                    } else {
                        dismiss()
                    }
                }

                ScrollView {
                    VStack(spacing: 20) {
                        IOS6GlossyAppIcon(size: 96)

                        Text("BunnyPad")
                            .font(.largeTitle.bold())
                            .foregroundStyle(.white)
                            .shadow(color: Color.black.opacity(0.85), radius: 0, x: 0, y: -1)

                        Text("The Newest and Cutest way to take notes")
                            .font(.headline)
                            .foregroundStyle(Color(white: 0.85))
                            .shadow(color: Color.black.opacity(0.75), radius: 0, x: 0, y: -1)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)

                        IOS6GroupedCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("BunnyPad by GSYT Productions")
                                    .font(.headline)
                                    .foregroundStyle(Color(red: 0.16, green: 0.16, blue: 0.18))

                                Text("An open-source notepad, dedicated to PBbunnypower. This native macOS and iOS app is developed by Aoterno Technologies, based on the original BunnyPad app.")
                                    .font(.subheadline)
                                    .foregroundStyle(Color(red: 0.35, green: 0.35, blue: 0.38))
                                    .fixedSize(horizontal: false, vertical: true)

                                Divider()

                                Text("Original app by GarryStraitYT. Dedicated to PBbunnypower, creator of the BunnyPad icon. Thanks to the BunnyPad contributors.")
                                    .font(.caption)
                                    .foregroundStyle(Color(red: 0.50, green: 0.50, blue: 0.55))
                                    .fixedSize(horizontal: false, vertical: true)

                                Divider()

                                Link("BunnyPad source and contributors", destination: bunnyPadRepositoryURL)
                                    .font(.subheadline.bold())
                                    .foregroundStyle(Color(red: 0.08, green: 0.44, blue: 0.85))

                                Text("Licensed under Apache License 2.0")
                                    .font(.caption)
                                    .foregroundStyle(Color(red: 0.50, green: 0.50, blue: 0.55))
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 20)
                }
            }
        }
        .offset(y: ios6AboutEntranceTriggered ? 0 : 70)
        .opacity(ios6AboutEntranceTriggered ? 1.0 : 0.0)
        .animation(.easeOut(duration: 0.28), value: ios6AboutEntranceTriggered)
        .onAppear {
            ios6AboutEntranceTriggered = true
        }
    }
    #endif

    private var defaultAboutContent: some View {
        ZStack {
            BunnyTheme.backgroundGradient(for: appTheme).ignoresSafeArea()

            if appTheme == "skeuomorphic" {
                SkeuomorphicPaperBackground()
                    .ignoresSafeArea()
            }

            ScrollView {
                VStack(spacing: 16) {
                    if appTheme == "skeuomorphic" {
                        #if os(iOS)
                        IOS6GlossyAppIcon(size: 96)
                        #else
                        Image("MacLegacyLogo")
                            .renderingMode(.original)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 104, height: 104)
                            .shadow(color: Color.black.opacity(0.35), radius: 6, x: 0, y: 3)
                        #endif
                    } else {
                        Image("AboutLogo")
                            .renderingMode(.original)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 96, height: 96)
                            .accessibilityHidden(true)
                    }
                    Text("BunnyPad").font(.largeTitle.bold())
                    Text("The Newest and Cutest way to take notes")
                        .foregroundStyle(BunnyTheme.textColor(for: appTheme).opacity(0.9))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("BunnyPad by GSYT Productions")
                        .multilineTextAlignment(.center)
                    Text("An open-source notepad, dedicated to PBbunnypower. This native macOS and iOS app is developed by Aoterno Technologies, based on the original BunnyPad app.")
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Original app by GarryStraitYT. Dedicated to PBbunnypower, creator of the BunnyPad icon. Thanks to the BunnyPad contributors.")
                        .font(.caption)
                        .foregroundStyle(BunnyTheme.textColor(for: appTheme).opacity(0.8))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Link("BunnyPad source and contributors", destination: bunnyPadRepositoryURL)
                        .foregroundStyle(BunnyTheme.gold)
                    Text("Licensed under Apache License 2.0")
                        .font(.caption)
                        .foregroundStyle(BunnyTheme.textColor(for: appTheme).opacity(0.7))
                }
                .foregroundStyle(BunnyTheme.textColor(for: appTheme))
                .padding(32)
                #if os(macOS)
                .frame(width: 420)
                #endif
            }
        }
    }

    #if os(macOS)
    private var osxLegacyAboutContent: some View {
        ZStack {
            OSXAquaWindowBackground()

            VStack(spacing: 0) {
                if let onDismiss {
                    HStack {
                        Spacer()
                        OSXAquaButton(title: "Done") {
                            onDismiss()
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                }

                ScrollView {
                    VStack(spacing: 16) {
                        Image("MacLegacyLogo")
                            .renderingMode(.original)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 96, height: 96)
                            .shadow(color: Color.black.opacity(0.35), radius: 4, x: 0, y: 2)
                            .padding(.top, onDismiss == nil ? 18 : 6)

                        VStack(spacing: 3) {
                            Text("BunnyPad")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(Color(red: 0.15, green: 0.15, blue: 0.18))
                                .shadow(color: Color.white.opacity(0.9), radius: 0, x: 0, y: 1)

                            Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "7")")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color(red: 0.45, green: 0.45, blue: 0.48))
                                .shadow(color: Color.white.opacity(0.8), radius: 0, x: 0, y: 1)

                            Text("The Newest and Cutest way to take notes")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color(red: 0.30, green: 0.30, blue: 0.33))
                                .shadow(color: Color.white.opacity(0.8), radius: 0, x: 0, y: 1)
                        }

                        OSXGroupBox(title: "About BunnyPad") {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("BunnyPad by GSYT Productions")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(Color(red: 0.16, green: 0.16, blue: 0.18))

                                Text("An open-source notepad, dedicated to PBbunnypower. This native macOS and iOS app is developed by Aoterno Technologies, based on the original BunnyPad app.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color(red: 0.35, green: 0.35, blue: 0.38))
                                    .fixedSize(horizontal: false, vertical: true)

                                Divider()

                                Text("Original app by GarryStraitYT. Dedicated to PBbunnypower, creator of the BunnyPad icon. Thanks to the BunnyPad contributors.")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color(red: 0.50, green: 0.50, blue: 0.55))
                                    .fixedSize(horizontal: false, vertical: true)

                                Divider()

                                Link("BunnyPad source and contributors", destination: bunnyPadRepositoryURL)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Color(red: 0.08, green: 0.44, blue: 0.85))

                                Text("Licensed under Apache License 2.0")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color(red: 0.50, green: 0.50, blue: 0.55))
                            }
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: 420)
                }
            }
        }
        .frame(minWidth: 420, idealWidth: 450, maxWidth: 480, minHeight: 380, idealHeight: 440)
        .offset(y: legacyAboutEntranceTriggered ? 0 : -35)
        .scaleEffect(legacyAboutEntranceTriggered ? 1.0 : 0.95, anchor: .top)
        .opacity(legacyAboutEntranceTriggered ? 1.0 : 0.0)
        .animation(.easeOut(duration: 0.28), value: legacyAboutEntranceTriggered)
        .onAppear {
            legacyAboutEntranceTriggered = true
        }
        .tint(Color(red: 0.20, green: 0.55, blue: 0.95))
    }
    #endif
}
