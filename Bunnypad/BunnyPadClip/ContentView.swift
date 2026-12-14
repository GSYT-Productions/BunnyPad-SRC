//
//  ContentView.swift
//  BunnyPadClip
//
//  Created by Daniel Mcvittie on 17/11/2026.
//

import Combine
import Foundation
import StoreKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Navigation State

enum AppClipScreen {
    case landing
    case editor
    case saved
}

enum LandingOption {
    case newNote
    case openNote
}

// MARK: - App Theming Matching BunnyPad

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

// MARK: - App Clip Note Model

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

    private let appGroupIdentifier = "group.com.charasoft.bunnypad"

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

    func refreshTheme() {
        let suite = UserDefaults(suiteName: appGroupIdentifier) ?? UserDefaults.standard
        if let savedTheme = suite.string(forKey: "appTheme"), !savedTheme.isEmpty {
            self.appTheme = savedTheme
        }
    }

    /// Handles incoming BunnyPad Universal Links, QR codes, or custom scheme URLs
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
                       let decoded = String(data: data, encoding: .utf8) {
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

        // Support path-based URL payload: /note/<encoded-content>
        if incomingText == nil && components.path.count > 1 {
            let path = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if path.hasPrefix("note/") {
                let encodedPayload = String(path.dropFirst(5))
                if let decoded = encodedPayload.removingPercentEncoding, !decoded.isEmpty {
                    incomingText = decoded
                }
            }
        }

        if let incomingText {
            self.text = incomingText
            self.title = incomingTitle ?? "Linked Note"
            self.currentScreen = .editor
            preserveWork()
        } else if let incomingTitle {
            self.title = incomingTitle
            self.currentScreen = .editor
        }
    }

    /// Preserves work in the shared App Group container
    func preserveWork() {
        let suite = UserDefaults(suiteName: appGroupIdentifier) ?? UserDefaults.standard
        suite.set(true, forKey: "appClipHasPreservedWork")
        suite.set(text, forKey: "appClipPreservedNoteText")
        suite.set(title, forKey: "appClipPreservedNoteTitle")
        let now = Date.now
        suite.set(now, forKey: "appClipPreservedNoteDate")
        suite.synchronize()

        // Also write to App Group shared container directory if available
        if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) {
            let fileURL = containerURL.appendingPathComponent("AppClipPreservedNote.txt")
            try? text.write(to: fileURL, atomically: true, encoding: .utf8)
        }

        lastSavedDate = now
    }

    /// Saves note, updates preservation status, and navigates to the Note Saved screen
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
        let suite = UserDefaults(suiteName: appGroupIdentifier) ?? UserDefaults.standard
        if suite.bool(forKey: "appClipHasPreservedWork"),
           let savedText = suite.string(forKey: "appClipPreservedNoteText"), !savedText.isEmpty {
            self.text = savedText
            self.title = suite.string(forKey: "appClipPreservedNoteTitle") ?? "Quick Note"
            self.lastSavedDate = suite.object(forKey: "appClipPreservedNoteDate") as? Date
        }
    }
}

// MARK: - Reusable Visual Elements

struct BunnyAppIconView: View {
    var size: CGFloat = 88
    var cornerRadius: CGFloat = 20
    var isInstallIcon: Bool = false
    var isSkeuomorphic: Bool = false

    var body: some View {
        ZStack {
            if isInstallIcon {
                // Official Install BunnyPad Icon (with download arrow badge)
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
                // Legacy / Skeuomorphic BunnyPad logo
                Image("BunnyPadLegacyLogo")
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
            } else {
                // Official Modern BunnyPad Logo (clean without download arrow)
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

// MARK: - Main Content View

struct ContentView: View {
    @ObservedObject var model: AppClipNoteModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var isEditorFocused: Bool
    @State private var showFileImporter = false

    // Theme Background: Iridescent pastel wash matching mockup and BunnyPad styling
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
                // Drag handle indicator
                Capsule()
                    .fill(Color.black.opacity(0.18))
                    .frame(width: 36, height: 5)
                    .padding(.top, 8)
                    .padding(.bottom, 12)

                // Screen Views with smooth transition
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
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.plainText, .text, .utf8PlainText],
            allowsMultipleSelection: false
        ) { result in
            handleFileImport(result)
        }
        // Native StoreKit App Clip overlay
        .appStoreOverlay(isPresented: $model.showAppStoreOverlay) {
            SKOverlay.AppClipConfiguration(position: .bottom)
        }
    }

    // MARK: - 1. Landing View (Screen 1)

    private var landingView: some View {
        VStack(spacing: 20) {
            // Header Bar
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

            // Center App Icon & Title (Uses official BunnyPad logo)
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

            // Choice Cards (New Note / Open Note)
            HStack(spacing: 14) {
                // New Note Card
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

                // Open Note Card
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

            // Signature Gradient "Open" Button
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

            // Bottom Full App Recommendation Card (Uses InstallBunnyPadIcon with download arrow)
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

    // MARK: - 2. Editor View (Screen 2)

    private var editorView: some View {
        VStack(spacing: 16) {
            // Header Bar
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

            // Note Editor Card
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(model.isSkeuomorphic ? Color(red: 0.99, green: 0.97, blue: 0.89) : Color.white)
                    .shadow(color: Color.black.opacity(0.06), radius: 10, y: 4)

                // Placeholder Prompt
                if model.text.isEmpty {
                    Text("A quick note in BunnyPad...")
                        .font(.system(size: model.fontSize, weight: .regular))
                        .foregroundStyle(Color.black.opacity(0.35))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 16)
                        .allowsHitTesting(false)
                }

                // Text Editor
                TextEditor(text: $model.text)
                    .focused($isEditorFocused)
                    .font(.system(size: model.fontSize, weight: .regular, design: .default))
                    .foregroundStyle(activeTextColor)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .tint(BunnyTheme.gold)
                    .onChange(of: model.text) { _, _ in
                        model.preserveWork()
                    }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Formatting & Quick Action Bar
            HStack(spacing: 12) {
                // Typography Button (Aa)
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

                // Bullet List Button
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

                // Share Button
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

            // Save Note Button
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

    // MARK: - 3. Saved View (Screen 3)

    private var savedView: some View {
        VStack(spacing: 24) {
            // Header Bar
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

            // Centered Hero Checkmark & Confirmation Text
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

            // "Get BunnyPad" Recommendation Card (Triggers SKOverlay, uses Install icon)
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

            // "Continue in BunnyPad Mini" Button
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

    // MARK: - File Import Handling

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let selectedURL = urls.first else { return }
            if selectedURL.startAccessingSecurityScopedResource() {
                defer { selectedURL.stopAccessingSecurityScopedResource() }
                if let content = try? String(contentsOf: selectedURL, encoding: .utf8) {
                    model.text = content
                    model.title = selectedURL.deletingPathExtension().lastPathComponent
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        model.currentScreen = .editor
                    }
                    model.preserveWork()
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
