#if os(macOS)
import AppKit
import SwiftUI

struct MacUpdaterView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appTheme") private var appTheme = "gradient"

    private var updater: MacUpdateManager { MacUpdateManager.shared }
    private var isLegacyTheme: Bool { appTheme == "skeuomorphic" }

    var body: some View {
        @Bindable var bindableUpdater = updater

        ZStack {
            if isLegacyTheme {
                OSXAquaWindowBackground()
            } else {
                BunnyTheme.backgroundGradient(for: appTheme)
                    .ignoresSafeArea()
            }

            VStack(spacing: 16) {
                headerSection
                contentSection
                footerSection
            }
            .padding(22)
        }
        .frame(width: 540, height: 470)
        .onAppear {
            if updater.isDMGDistribution, case .idle = updater.state {
                updater.checkForUpdates(userInitiated: true)
            }
        }
        .alert("Relaunch BunnyPad?", isPresented: $bindableUpdater.showRelaunchPrompt) {
            Button("Relaunch Now") {
                updater.relaunchInstalledApp()
            }
            Button("Later", role: .cancel) {}
        } message: {
            if case .readyToRelaunch(let release, _) = updater.state {
                Text("BunnyPad \(release.displayVersion) has been installed. Relaunch now to start using the updated version. Any unsaved documents will prompt you to save before closing.")
            } else {
                Text("The update has been installed. Relaunch BunnyPad now to finish updating.")
            }
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 14) {
            Image(isLegacyTheme ? "MacLegacyLogo" : "AboutLogo")
                .renderingMode(.original)
                .resizable()
                .scaledToFit()
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .shadow(color: .black.opacity(0.25), radius: 5, x: 0, y: 2)

            VStack(alignment: .leading, spacing: 3) {
                Text(headerTitle)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(primaryTextColor)

                Text(headerSubtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(secondaryTextColor)

                HStack(spacing: 8) {
                    Text("Installed: \(updater.currentVersionDisplay)")
                    Text("•")
                    Text(updater.distributionChannel.displayName)
                }
                .font(.system(size: 11))
                .foregroundStyle(tertiaryTextColor)
            }

            Spacer()
        }
    }

    private var headerTitle: String {
        switch updater.state {
        case .idle, .checking:
            return "Checking for Updates…"
        case .upToDate:
            return "BunnyPad Is Up to Date"
        case .updateAvailable(let release):
            return "BunnyPad \(release.displayVersion) Is Available"
        case .downloading(let release, _, _):
            return "Downloading BunnyPad \(release.displayVersion)…"
        case .installing(let release, _):
            return "Installing BunnyPad \(release.displayVersion)…"
        case .readyToRelaunch(let release, _):
            return "BunnyPad \(release.displayVersion) Installed"
        case .openedDMGForManualInstall(let release, _, _):
            return "Finish Installing \(release.displayVersion)"
        case .failed:
            return "Software Update"
        }
    }

    private var headerSubtitle: String {
        switch updater.state {
        case .idle, .checking:
            return "Contacting GitHub Releases for macOS DMG updates."
        case .upToDate:
            return "You already have the latest macOS DMG release."
        case .updateAvailable:
            return "Review the version info and release notes below before updating."
        case .downloading:
            return "Downloading the macOS disk image from GitHub Releases."
        case .installing(_, let step):
            return step
        case .readyToRelaunch:
            return "Relaunch BunnyPad to switch to the newly installed version."
        case .openedDMGForManualInstall:
            return "Drag BunnyPad from the opened disk image into your Applications folder."
        case .failed:
            return "Unable to complete the update right now."
        }
    }

    // MARK: - Main Content

    @ViewBuilder
    private var contentSection: some View {
        switch updater.state {
        case .idle, .checking:
            statusCard {
                VStack(spacing: 14) {
                    ProgressView()
                        .controlSize(.regular)
                    Text("Checking GitHub for the latest macOS DMG release…")
                        .font(.system(size: 13))
                        .foregroundStyle(secondaryTextColor)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

        case .upToDate(let currentVersion, let checkedAt):
            statusCard {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(isLegacyTheme ? Color(red: 0.14, green: 0.56, blue: 0.25) : BunnyTheme.gold)

                    Text("BunnyPad \(currentVersion) is currently the newest macOS DMG release available.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(primaryTextColor)
                        .multilineTextAlignment(.center)

                    Text("Last checked \(checkedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.system(size: 11))
                        .foregroundStyle(tertiaryTextColor)
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

        case .updateAvailable(let release):
            releaseDetailsSection(release: release)

        case .downloading(let release, let bytesWritten, let totalBytes):
            VStack(spacing: 12) {
                releaseDetailsSection(release: release)
                downloadProgressBar(bytesWritten: bytesWritten, totalBytes: totalBytes)
            }

        case .installing(let release, let step):
            VStack(spacing: 12) {
                releaseDetailsSection(release: release)
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text(step)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(primaryTextColor)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(progressBannerBackground)
            }

        case .readyToRelaunch(let release, let installedAppURL):
            VStack(spacing: 12) {
                releaseDetailsSection(release: release)
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Update installed successfully")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(primaryTextColor)
                        Text("Installed to \(installedAppURL.path)")
                            .font(.system(size: 11))
                            .foregroundStyle(tertiaryTextColor)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(progressBannerBackground)
            }

        case .openedDMGForManualInstall(let release, let dmgURL, let reason):
            VStack(spacing: 12) {
                releaseDetailsSection(release: release)
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "externaldrive.badge.checkmark")
                        .font(.system(size: 18))
                        .foregroundStyle(isLegacyTheme ? Color(red: 0.16, green: 0.44, blue: 0.85) : BunnyTheme.gold)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(reason)
                            .font(.system(size: 11.5))
                            .foregroundStyle(primaryTextColor)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(dmgURL.lastPathComponent)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(tertiaryTextColor)
                    }
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(progressBannerBackground)
            }

        case .failed(let message, _):
            statusCard {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(.orange)

                    Text("Update Check Failed")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(primaryTextColor)

                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(secondaryTextColor)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func releaseDetailsSection(release: MacReleaseInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            // Version info metadata row
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(release.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(primaryTextColor)
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        Label(release.displayVersion, systemImage: "tag.fill")
                        if let publishedAt = release.publishedAt {
                            Text("•")
                            Text(publishedAt.formatted(date: .abbreviated, time: .omitted))
                        }
                        if release.dmgSizeBytes > 0 {
                            Text("•")
                            Text(release.formattedFileSize)
                        }
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(secondaryTextColor)
                }

                Spacer()

                Link(destination: release.releasePageURL) {
                    Label("GitHub", systemImage: "arrow.up.right.square")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(isLegacyTheme ? Color(red: 0.12, green: 0.38, blue: 0.78) : BunnyTheme.gold)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(metadataCardBackground)

            // Release notes header + scrollable Markdown body
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("RELEASE NOTES")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(isLegacyTheme ? Color(red: 0.25, green: 0.25, blue: 0.28) : BunnyTheme.gold)
                    Spacer()
                    Text(release.dmgAssetName)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(tertiaryTextColor)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                ScrollView {
                    ReleaseNotesMarkdownView(
                        markdown: release.releaseNotes,
                        primaryColor: releaseNotesTextColor,
                        secondaryColor: releaseNotesSecondaryColor
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                }
                .background(releaseNotesBackground)
                .clipShape(RoundedRectangle(cornerRadius: isLegacyTheme ? 5 : 10))
                .overlay(
                    RoundedRectangle(cornerRadius: isLegacyTheme ? 5 : 10)
                        .strokeBorder(releaseNotesBorderColor, lineWidth: 1)
                )
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func downloadProgressBar(bytesWritten: Int64, totalBytes: Int64) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Downloading disk image…")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(primaryTextColor)
                Spacer()
                Text(formattedDownloadProgress(written: bytesWritten, total: totalBytes))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(secondaryTextColor)
            }

            if totalBytes > 0 {
                ProgressView(value: min(max(Double(bytesWritten) / Double(totalBytes), 0), 1))
                    .tint(isLegacyTheme ? Color(red: 0.20, green: 0.55, blue: 0.95) : BunnyTheme.gold)
            } else {
                ProgressView()
                    .progressViewStyle(.linear)
                    .tint(isLegacyTheme ? Color(red: 0.20, green: 0.55, blue: 0.95) : BunnyTheme.gold)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(progressBannerBackground)
    }

    private func formattedDownloadProgress(written: Int64, total: Int64) -> String {
        let writtenText = ByteCountFormatter.string(fromByteCount: written, countStyle: .file)
        if total > 0 {
            let totalText = ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
            let percent = Int((Double(written) / Double(total) * 100).rounded())
            return "\(writtenText) / \(totalText) (\(min(max(percent, 0), 100))%)"
        }
        return writtenText
    }

    // MARK: - Footer Buttons

    private var footerSection: some View {
        HStack(spacing: 10) {
            switch updater.state {
            case .idle, .checking:
                Spacer()
                secondaryButton("Close") { dismiss() }

            case .upToDate:
                secondaryButton("Check Again") {
                    updater.checkForUpdates(userInitiated: true)
                }
                Spacer()
                primaryButton("Done") { dismiss() }

            case .updateAvailable(let release):
                secondaryButton("Skip This Version") {
                    updater.skipVersion(release)
                    dismiss()
                }
                Spacer()
                secondaryButton("Later") { dismiss() }
                primaryButton("Download and Install") {
                    updater.downloadAndInstall(release)
                }

            case .downloading:
                Spacer()
                secondaryButton("Cancel Download") {
                    updater.cancelActiveDownload()
                }

            case .installing:
                Text("Please wait while BunnyPad installs the update…")
                    .font(.system(size: 11))
                    .foregroundStyle(tertiaryTextColor)
                Spacer()

            case .readyToRelaunch:
                Spacer()
                secondaryButton("Later") { dismiss() }
                primaryButton("Relaunch Now") {
                    updater.relaunchInstalledApp()
                }

            case .openedDMGForManualInstall(_, let dmgURL, _):
                secondaryButton("Reveal in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([dmgURL])
                }
                secondaryButton("Open DMG") {
                    NSWorkspace.shared.open(dmgURL)
                }
                Spacer()
                primaryButton("Done") { dismiss() }

            case .failed(_, let release):
                Link("Open GitHub Releases", destination: bunnyPadRepositoryURL.appendingPathComponent("releases"))
                    .font(.system(size: 12))
                    .foregroundStyle(isLegacyTheme ? Color(red: 0.12, green: 0.38, blue: 0.78) : BunnyTheme.gold)
                Spacer()
                secondaryButton("Close") { dismiss() }
                primaryButton("Try Again") {
                    if let release {
                        updater.downloadAndInstall(release)
                    } else {
                        updater.checkForUpdates(userInitiated: true)
                    }
                }
            }
        }
    }

    // MARK: - Styling Helpers

    @ViewBuilder
    private func statusCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(16)
            .background(metadataCardBackground)
    }

    @ViewBuilder
    private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        if isLegacyTheme {
            OSXAquaButton(title: LocalizedStringKey(title), isDefault: true, action: action)
        } else {
            Button(action: action) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .background(BunnyTheme.gold, in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
        }
    }

    @ViewBuilder
    private func secondaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        if isLegacyTheme {
            OSXAquaButton(title: LocalizedStringKey(title), isDefault: false, action: action)
        } else {
            Button(action: action) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
        }
    }

    private var primaryTextColor: Color {
        isLegacyTheme ? Color(red: 0.12, green: 0.12, blue: 0.14) : .white
    }

    private var secondaryTextColor: Color {
        isLegacyTheme ? Color(red: 0.30, green: 0.30, blue: 0.34) : .white.opacity(0.82)
    }

    private var tertiaryTextColor: Color {
        isLegacyTheme ? Color(red: 0.42, green: 0.42, blue: 0.46) : .white.opacity(0.62)
    }

    private var releaseNotesTextColor: Color {
        isLegacyTheme ? Color(red: 0.12, green: 0.12, blue: 0.14) : .white.opacity(0.94)
    }

    private var releaseNotesSecondaryColor: Color {
        isLegacyTheme ? Color(red: 0.32, green: 0.32, blue: 0.36) : .white.opacity(0.75)
    }

    private var metadataCardBackground: some View {
        RoundedRectangle(cornerRadius: isLegacyTheme ? 6 : 12)
            .fill(isLegacyTheme ? Color.white.opacity(0.6) : Color.black.opacity(0.32))
            .overlay(
                RoundedRectangle(cornerRadius: isLegacyTheme ? 6 : 12)
                    .strokeBorder(isLegacyTheme ? Color.black.opacity(0.2) : Color.white.opacity(0.22), lineWidth: 1)
            )
    }

    private var progressBannerBackground: some View {
        RoundedRectangle(cornerRadius: isLegacyTheme ? 6 : 10)
            .fill(isLegacyTheme ? Color.white.opacity(0.72) : Color.black.opacity(0.4))
            .overlay(
                RoundedRectangle(cornerRadius: isLegacyTheme ? 6 : 10)
                    .strokeBorder(isLegacyTheme ? Color.black.opacity(0.18) : Color.white.opacity(0.22), lineWidth: 1)
            )
    }

    private var releaseNotesBackground: Color {
        isLegacyTheme ? Color.white.opacity(0.92) : Color.black.opacity(0.38)
    }

    private var releaseNotesBorderColor: Color {
        isLegacyTheme ? Color.black.opacity(0.24) : Color.white.opacity(0.2)
    }
}

private struct ReleaseNotesMarkdownView: View {
    let markdown: String
    let primaryColor: Color
    let secondaryColor: Color

    private enum Block: Identifiable {
        case heading(id: Int, level: Int, text: String)
        case bullet(id: Int, text: String)
        case paragraph(id: Int, text: String)
        case spacer(id: Int)

        var id: Int {
            switch self {
            case .heading(let id, _, _),
                 .bullet(let id, _),
                 .paragraph(let id, _),
                 .spacer(let id):
                return id
            }
        }
    }

    private var blocks: [Block] {
        let lines = markdown.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var result: [Block] = []
        var nextID = 0

        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                if let last = result.last, case .spacer = last {
                    continue
                }
                result.append(.spacer(id: nextID))
                nextID += 1
            } else if trimmed.hasPrefix("### ") {
                result.append(.heading(id: nextID, level: 3, text: String(trimmed.dropFirst(4))))
                nextID += 1
            } else if trimmed.hasPrefix("## ") {
                result.append(.heading(id: nextID, level: 2, text: String(trimmed.dropFirst(3))))
                nextID += 1
            } else if trimmed.hasPrefix("# ") {
                result.append(.heading(id: nextID, level: 1, text: String(trimmed.dropFirst(2))))
                nextID += 1
            } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("• ") {
                result.append(.bullet(id: nextID, text: String(trimmed.dropFirst(2))))
                nextID += 1
            } else {
                result.append(.paragraph(id: nextID, text: trimmed))
                nextID += 1
            }
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(blocks) { block in
                switch block {
                case .heading(_, let level, let text):
                    inlineText(text)
                        .font(.system(size: level == 1 ? 15 : (level == 2 ? 13.5 : 12.5), weight: .bold))
                        .foregroundStyle(primaryColor)
                        .padding(.top, level == 1 ? 4 : 2)

                case .bullet(_, let text):
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text("•")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(secondaryColor)
                        inlineText(text)
                            .font(.system(size: 12))
                            .foregroundStyle(primaryColor)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, 4)

                case .paragraph(_, let text):
                    inlineText(text)
                        .font(.system(size: 12))
                        .foregroundStyle(primaryColor)
                        .fixedSize(horizontal: false, vertical: true)

                case .spacer:
                    Spacer().frame(height: 4)
                }
            }
        }
        .textSelection(.enabled)
    }

    private func inlineText(_ raw: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: raw,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }
        return Text(raw)
    }
}
#endif
