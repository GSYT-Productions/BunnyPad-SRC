#if os(macOS)
import AppKit
typealias PlatformColor = NSColor
#elseif os(iOS)
import UIKit
typealias PlatformColor = UIColor
#endif
import SwiftUI

@Observable
final class EditorSession {
    #if os(macOS)
    weak var textView: NSTextView?
    #elseif os(iOS)
    weak var textView: UITextView?
    #endif

    var line = 1
    var column = 1
    var showGoToLine = false
    var onPencilDoubleTap: (() -> Void)? = nil
    #if os(macOS)
    var canUndo = false
    var canRedo = false
    #endif

    func find(replacing: Bool = false) {
        #if os(macOS)
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
        let item = NSMenuItem()
        item.tag = replacing ? NSTextFinder.Action.showReplaceInterface.rawValue : NSTextFinder.Action.showFindInterface.rawValue
        textView.performFindPanelAction(item)
        #elseif os(iOS)
        guard let textView else { return }
        textView.isFindInteractionEnabled = true
        textView.findInteraction?.presentFindNavigator(showingReplace: replacing)
        #endif
    }

    func insertDate() {
        let dateString = Date.now.formatted(date: .abbreviated, time: .shortened)
        #if os(macOS)
        guard let textView else { return }
        textView.insertText(dateString, replacementRange: textView.selectedRange())
        #elseif os(iOS)
        guard let textView else { return }
        if let range = textView.selectedTextRange {
            textView.replace(range, withText: dateString)
        } else {
            textView.insertText(dateString)
        }
        #endif
    }

    func go(to line: Int) -> Bool {
        guard line > 0 else { return false }
        #if os(macOS)
        guard let textView else { return false }
        let lines = textView.string.components(separatedBy: "\n")
        guard line <= lines.count else { return false }
        let position = lines.prefix(line - 1).reduce(0) { $0 + $1.utf16.count + 1 }
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(NSRange(location: position, length: 0))
        textView.scrollRangeToVisible(textView.selectedRange())
        return true
        #elseif os(iOS)
        guard let textView else { return false }
        let lines = textView.text.components(separatedBy: "\n")
        guard line <= lines.count else { return false }
        let position = lines.prefix(line - 1).reduce(0) { $0 + $1.utf16.count + 1 }
        textView.becomeFirstResponder()
        let nsRange = NSRange(location: position, length: 0)
        if let start = textView.position(from: textView.beginningOfDocument, offset: nsRange.location),
           let textRange = textView.textRange(from: start, to: start) {
            textView.selectedTextRange = textRange
            textView.scrollRangeToVisible(nsRange)
            return true
        }
        return false
        #endif
    }

    func printDocument() {
        #if os(macOS)
        guard let textView else { return }
        guard let info = NSPrintInfo.shared.copy() as? NSPrintInfo else { return }
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        let width = info.paperSize.width - info.leftMargin - info.rightMargin
        let printable = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 0))
        printable.isRichText = false
        printable.appearance = NSAppearance(named: .aqua)
        printable.textColor = .black
        printable.backgroundColor = .white
        printable.drawsBackground = true
        printable.font = textView.font
        printable.string = textView.string
        printable.textContainer?.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
        printable.textContainer?.widthTracksTextView = true
        guard let container = printable.textContainer else { return }
        printable.layoutManager?.ensureLayout(for: container)
        let height = printable.layoutManager?.usedRect(for: container).height ?? 0
        printable.setFrameSize(NSSize(width: width, height: max(height + 24, 24)))
        let operation = NSPrintOperation(view: printable, printInfo: info)
        operation.showsPrintPanel = true
        operation.showsProgressPanel = true
        if let window = textView.window {
            operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            operation.run()
        }
        #elseif os(iOS)
        guard let textView else { return }
        let printInfo = UIPrintInfo.printInfo()
        printInfo.outputType = .general
        printInfo.jobName = "BunnyPad Document"
        let controller = UIPrintInteractionController.shared
        controller.printInfo = printInfo
        let formatter = textView.viewPrintFormatter()
        controller.printFormatter = formatter
        controller.present(animated: true, completionHandler: nil)
        #endif
    }
}

struct EditorSessionKey: FocusedValueKey {
    typealias Value = EditorSession
}

extension FocusedValues {
    var editorSession: EditorSession? {
        get { self[EditorSessionKey.self] }
        set { self[EditorSessionKey.self] = newValue }
    }
}

struct CodeSyntaxTheme {
    let keywords: PlatformColor
    let strings: PlatformColor
    let comments: PlatformColor
    let numbers: PlatformColor
    let types: PlatformColor
    let directives: PlatformColor

    static func colors(for theme: String) -> CodeSyntaxTheme {
        if theme == "skeuomorphic" {
            return CodeSyntaxTheme(
                keywords: PlatformColor(red: 0.45, green: 0.15, blue: 0.60, alpha: 1.0),
                strings: PlatformColor(red: 0.65, green: 0.20, blue: 0.15, alpha: 1.0),
                comments: PlatformColor(red: 0.40, green: 0.45, blue: 0.35, alpha: 1.0),
                numbers: PlatformColor(red: 0.10, green: 0.35, blue: 0.65, alpha: 1.0),
                types: PlatformColor(red: 0.15, green: 0.50, blue: 0.50, alpha: 1.0),
                directives: PlatformColor(red: 0.60, green: 0.40, blue: 0.10, alpha: 1.0)
            )
        } else if theme == "light" {
            return CodeSyntaxTheme(
                keywords: PlatformColor(red: 0.60, green: 0.10, blue: 0.60, alpha: 1.0),
                strings: PlatformColor(red: 0.75, green: 0.15, blue: 0.15, alpha: 1.0),
                comments: PlatformColor(red: 0.40, green: 0.45, blue: 0.50, alpha: 1.0),
                numbers: PlatformColor(red: 0.10, green: 0.20, blue: 0.80, alpha: 1.0),
                types: PlatformColor(red: 0.10, green: 0.50, blue: 0.60, alpha: 1.0),
                directives: PlatformColor(red: 0.70, green: 0.45, blue: 0.05, alpha: 1.0)
            )
        } else {
            return CodeSyntaxTheme(
                keywords: PlatformColor(red: 0.98, green: 0.45, blue: 0.65, alpha: 1.0),
                strings: PlatformColor(red: 0.98, green: 0.55, blue: 0.45, alpha: 1.0),
                comments: PlatformColor(red: 0.50, green: 0.55, blue: 0.60, alpha: 1.0),
                numbers: PlatformColor(red: 0.50, green: 0.78, blue: 0.95, alpha: 1.0),
                types: PlatformColor(red: 0.55, green: 0.85, blue: 0.75, alpha: 1.0),
                directives: PlatformColor(red: 0.95, green: 0.75, blue: 0.40, alpha: 1.0)
            )
        }
    }
}

enum CodeSyntaxHighlighter {
    nonisolated enum TokenKind: Sendable {
        case comment
        case string
        case directive
        case number
        case keyword
        case type
    }

    nonisolated struct HighlightToken: Sendable {
        let range: NSRange
        let kind: TokenKind
    }

    private nonisolated static let multiLineCommentRegex = try? NSRegularExpression(pattern: "/\\*[\\s\\S]*?\\*/|<!--[\\s\\S]*?-->")
    private nonisolated static let singleLineCommentRegex = try? NSRegularExpression(pattern: "(?://|#|--).*$", options: .anchorsMatchLines)
    private nonisolated static let doubleQuotedStringRegex = try? NSRegularExpression(pattern: "\"[^\"\\\\\r\n]*(?:\\\\.[^\"\\\\\r\n]*)*\"")
    private nonisolated static let singleQuotedStringRegex = try? NSRegularExpression(pattern: "'[^'\\\\\r\n]*(?:\\\\.[^'\\\\\r\n]*)*'")
    private nonisolated static let backtickStringRegex = try? NSRegularExpression(pattern: "`[^`\\\\]*(?:\\\\.[^`\\\\]*)*`")
    private nonisolated static let directiveRegex = try? NSRegularExpression(pattern: "@[a-zA-Z_][a-zA-Z0-9_]*|^\\s*#[a-zA-Z_]+", options: .anchorsMatchLines)
    private nonisolated static let numberRegex = try? NSRegularExpression(pattern: "\\b0x[0-9a-fA-F]+\\b|\\b\\d+(?:\\.\\d+)?\\b")
    private nonisolated static let keywordRegex = try? NSRegularExpression(pattern: "\\b(?:func|function|def|fn|var|let|const|val|class|struct|enum|protocol|interface|type|extension|import|export|from|as|in|is|where|guard|defer|repeat|while|for|do|if|else|elif|switch|case|default|break|continue|fallthrough|return|throw|throws|try|catch|finally|async|await|actor|self|super|Self|this|public|private|fileprivate|internal|open|static|final|override|mutating|nonmutating|nil|null|None|true|false|True|False|void|new|delete|yield|package|namespace|use|select|insert|update|delete|join|group|order|limit|having|table|database|echo|print)\\b")
    private nonisolated static let typeRegex = try? NSRegularExpression(pattern: "\\b(?:Int|Double|Float|String|Bool|Array|Dictionary|Set|Optional|Character|Data|URL|View|Task|MainActor|Sendable|Any|AnyObject|int|float|double|char|bool|long|short|unsigned|signed|auto|str|list|dict|tuple|object|boolean|number)\\b")

    nonisolated static func computeTokens(in text: String) -> [HighlightToken] {
        let utf16Length = text.utf16.count
        guard utf16Length > 0 else { return [] }

        let maxHighlightLength = min(utf16Length, 200_000)
        let searchRange = NSRange(location: 0, length: maxHighlightLength)
        var consumed = IndexSet()
        var tokens: [HighlightToken] = []

        func collect(regex: NSRegularExpression?, kind: TokenKind) -> Bool {
            if Task.isCancelled { return false }
            guard let regex else { return true }
            let matches = regex.matches(in: text, options: [], range: searchRange)
            for match in matches {
                let range = match.range
                guard range.location != NSNotFound, range.length > 0 else { continue }
                let span = range.location..<(range.location + range.length)
                if !consumed.intersects(integersIn: span) {
                    consumed.insert(integersIn: span)
                    tokens.append(HighlightToken(range: range, kind: kind))
                }
            }
            return !Task.isCancelled
        }

        guard collect(regex: multiLineCommentRegex, kind: .comment),
              collect(regex: singleLineCommentRegex, kind: .comment),
              collect(regex: doubleQuotedStringRegex, kind: .string),
              collect(regex: singleQuotedStringRegex, kind: .string),
              collect(regex: backtickStringRegex, kind: .string),
              collect(regex: directiveRegex, kind: .directive),
              collect(regex: numberRegex, kind: .number),
              collect(regex: keywordRegex, kind: .keyword),
              collect(regex: typeRegex, kind: .type) else {
            return []
        }

        return tokens
    }

    #if os(macOS)
    @discardableResult
    static func apply(
        tokens: [HighlightToken],
        to textView: BunnyTextView,
        theme: String,
        hadPreviousTokens: Bool
    ) -> Bool {
        guard let layoutManager = textView.layoutManager else { return false }
        let fullLength = (textView.string as NSString).length
        guard fullLength > 0 else { return false }

        if tokens.isEmpty && !hadPreviousTokens {
            return false
        }

        let fullRange = NSRange(location: 0, length: fullLength)
        if hadPreviousTokens {
            layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: fullRange)
        }

        guard !tokens.isEmpty else { return false }

        let colors = CodeSyntaxTheme.colors(for: theme)
        let commentAttrs: [NSAttributedString.Key: Any] = [.foregroundColor: colors.comments]
        let stringAttrs: [NSAttributedString.Key: Any] = [.foregroundColor: colors.strings]
        let directiveAttrs: [NSAttributedString.Key: Any] = [.foregroundColor: colors.directives]
        let numberAttrs: [NSAttributedString.Key: Any] = [.foregroundColor: colors.numbers]
        let keywordAttrs: [NSAttributedString.Key: Any] = [.foregroundColor: colors.keywords]
        let typeAttrs: [NSAttributedString.Key: Any] = [.foregroundColor: colors.types]

        for token in tokens {
            let range = token.range
            guard range.location >= 0, range.location + range.length <= fullLength else { continue }
            let attrs: [NSAttributedString.Key: Any] = switch token.kind {
            case .comment: commentAttrs
            case .string: stringAttrs
            case .directive: directiveAttrs
            case .number: numberAttrs
            case .keyword: keywordAttrs
            case .type: typeAttrs
            }
            layoutManager.setTemporaryAttributes(attrs, forCharacterRange: range)
        }

        return true
    }

    static func highlight(textView: BunnyTextView, theme: String) {
        let tokens = computeTokens(in: textView.string)
        _ = apply(tokens: tokens, to: textView, theme: theme, hadPreviousTokens: true)
    }

    static func clear(textView: BunnyTextView) {
        guard let layoutManager = textView.layoutManager else { return }
        let fullLength = (textView.string as NSString).length
        guard fullLength > 0 else { return }
        layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: NSRange(location: 0, length: fullLength))
    }
    #elseif os(iOS)
    static func highlight(textView: BunnyTextView, theme: String) {
        let textStorage = textView.textStorage
        let fullLength = textStorage.length
        guard fullLength > 0 else { return }
        let fullRange = NSRange(location: 0, length: fullLength)

        let colors = CodeSyntaxTheme.colors(for: theme)
        let maxHighlightLength = min(fullLength, 200_000)
        let searchRange = NSRange(location: 0, length: maxHighlightLength)
        let text = textView.text ?? ""

        var consumed = IndexSet()

        textStorage.beginEditing()
        textStorage.removeAttribute(.foregroundColor, range: fullRange)

        func apply(regex: NSRegularExpression?, color: PlatformColor) {
            guard let regex else { return }
            let matches = regex.matches(in: text, options: [], range: searchRange)
            for match in matches {
                let range = match.range
                guard range.location != NSNotFound, range.length > 0 else { continue }
                if !consumed.intersects(integersIn: range.location..<(range.location + range.length)) {
                    consumed.insert(integersIn: range.location..<(range.location + range.length))
                    textStorage.addAttribute(.foregroundColor, value: color, range: range)
                }
            }
        }

        apply(regex: multiLineCommentRegex, color: colors.comments)
        apply(regex: singleLineCommentRegex, color: colors.comments)
        apply(regex: doubleQuotedStringRegex, color: colors.strings)
        apply(regex: singleQuotedStringRegex, color: colors.strings)
        apply(regex: backtickStringRegex, color: colors.strings)
        apply(regex: directiveRegex, color: colors.directives)
        apply(regex: numberRegex, color: colors.numbers)
        apply(regex: keywordRegex, color: colors.keywords)
        apply(regex: typeRegex, color: colors.types)

        textStorage.endEditing()
    }

    static func clear(textView: BunnyTextView) {
        let textStorage = textView.textStorage
        let fullLength = textStorage.length
        guard fullLength > 0 else { return }
        textStorage.beginEditing()
        textStorage.removeAttribute(.foregroundColor, range: NSRange(location: 0, length: fullLength))
        textStorage.endEditing()
    }
    #endif
}

struct EditorFontOption: Identifiable, Hashable {
    let id: String
    let displayName: String
    let fontName: String?
}

enum EditorFontHelper {
    static let defaultFontName = "System Monospaced"

    static let options: [EditorFontOption] = [
        EditorFontOption(id: "Monaco", displayName: "Monaco", fontName: "Monaco"),
        EditorFontOption(id: "Geneva", displayName: "Geneva", fontName: "Geneva"),
        EditorFontOption(id: "Courier", displayName: "Courier", fontName: "Courier"),
        EditorFontOption(id: "Courier New", displayName: "Courier New", fontName: "Courier New"),
        EditorFontOption(id: "Menlo", displayName: "Menlo", fontName: "Menlo"),
        EditorFontOption(id: "Helvetica", displayName: "Helvetica", fontName: "Helvetica"),
        EditorFontOption(id: "Times", displayName: "Times", fontName: "Times"),
        EditorFontOption(id: "Palatino", displayName: "Palatino", fontName: "Palatino"),
        EditorFontOption(id: "Georgia", displayName: "Georgia", fontName: "Georgia"),
        EditorFontOption(id: "Verdana", displayName: "Verdana", fontName: "Verdana"),
        EditorFontOption(id: "Comic Sans MS", displayName: "Comic Sans MS", fontName: "Comic Sans MS"),
        EditorFontOption(id: "System Monospaced", displayName: "System Monospaced", fontName: nil),
        EditorFontOption(id: "System", displayName: "System (SF Pro)", fontName: nil),
        EditorFontOption(id: "Noteworthy", displayName: "Noteworthy", fontName: "Noteworthy-Bold"),
        EditorFontOption(id: "Marker Felt", displayName: "Marker Felt", fontName: "MarkerFelt-Thin")
    ]

    #if os(macOS)
    static func font(name: String, size: Double, isSkeuomorphic: Bool) -> NSFont {
        let pt = CGFloat(size)
        if isSkeuomorphic && (name == "System Monospaced" || name == "Noteworthy") {
            return NSFont(name: "Noteworthy-Bold", size: pt)
                ?? NSFont(name: "MarkerFelt-Thin", size: pt)
                ?? .monospacedSystemFont(ofSize: pt, weight: .regular)
        }
        if name == "System" {
            return .systemFont(ofSize: pt, weight: .regular)
        }
        if name == "System Monospaced" {
            return .monospacedSystemFont(ofSize: pt, weight: .regular)
        }
        if let option = options.first(where: { $0.id == name }), let fn = option.fontName, let custom = NSFont(name: fn, size: pt) {
            return custom
        }
        if let custom = NSFont(name: name, size: pt) {
            return custom
        }
        return .monospacedSystemFont(ofSize: pt, weight: .regular)
    }
    #elseif os(iOS)
    static func font(name: String, size: Double, isSkeuomorphic: Bool) -> UIFont {
        let pt = CGFloat(size)
        if isSkeuomorphic && (name == "System Monospaced" || name == "Noteworthy") {
            return UIFont(name: "Noteworthy-Bold", size: pt)
                ?? UIFont(name: "MarkerFelt-Thin", size: pt)
                ?? .monospacedSystemFont(ofSize: pt, weight: .regular)
        }
        if name == "System" {
            return .systemFont(ofSize: pt, weight: .regular)
        }
        if name == "System Monospaced" {
            return .monospacedSystemFont(ofSize: pt, weight: .regular)
        }
        if let option = options.first(where: { $0.id == name }), let fn = option.fontName, let custom = UIFont(name: fn, size: pt) {
            return custom
        }
        if let custom = UIFont(name: name, size: pt) {
            return custom
        }
        return .monospacedSystemFont(ofSize: pt, weight: .regular)
    }
    #endif
}

#if os(macOS)
struct NativeTextEditor: NSViewRepresentable {
    @ObservedObject var document: NoteDocument
    let session: EditorSession
    let wrapsLines: Bool
    let fontSize: Double
    var fontName: String = "System Monospaced"
    var theme: String = "gradient"
    var spellCheckingEnabled: Bool = true
    var codeSyntaxHelpingEnabled: Bool = true
    @Environment(\.undoManager) private var undoManager

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.contentView.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.allowsMagnification = true
        scroll.minMagnification = 0.5
        scroll.maxMagnification = 4.0
        let text = BunnyTextView(frame: .zero)
        text.convertEncoding = { context.coordinator.useUTF8() }
        text.codeSyntaxHelpingEnabled = codeSyntaxHelpingEnabled
        text.drawsBackground = false
        text.textColor = BunnyTheme.nsTextColor(for: theme)
        text.isRichText = false
        text.allowsUndo = false
        text.usesFindBar = true
        text.isIncrementalSearchingEnabled = true
        text.isContinuousSpellCheckingEnabled = spellCheckingEnabled
        text.isGrammarCheckingEnabled = spellCheckingEnabled
        text.isAutomaticQuoteSubstitutionEnabled = false
        text.isAutomaticDashSubstitutionEnabled = false
        text.isAutomaticTextReplacementEnabled = false
        text.isVerticallyResizable = true
        text.minSize = .zero
        text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        text.textContainerInset = NSSize(width: 20, height: 20)

        text.font = EditorFontHelper.font(name: fontName, size: fontSize, isSkeuomorphic: theme == "skeuomorphic")
        if theme == "skeuomorphic" {
            text.insertionPointColor = NSColor(red: 0.15, green: 0.12, blue: 0.10, alpha: 1)
        } else {
            text.insertionPointColor = BunnyTheme.goldNSColor
        }

        text.setAccessibilityLabel("Document text")
        text.string = document.content.text
        text.delegate = context.coordinator
        scroll.documentView = text
        session.textView = text
        configure(text, in: scroll)

        let coordinator = context.coordinator
        coordinator.lastAppliedTheme = theme
        coordinator.lastAppliedFontName = fontName
        coordinator.lastAppliedFontSize = fontSize
        coordinator.lastAppliedWrapsLines = wrapsLines
        coordinator.lastSyncedContentRevision = document.contentRevision
        coordinator.lastSyntaxEnabled = codeSyntaxHelpingEnabled
        coordinator.syncUndoState(undoManager: undoManager)

        if codeSyntaxHelpingEnabled {
            coordinator.scheduleHighlight(
                for: text,
                theme: theme,
                contentRevision: document.contentRevision,
                debounceNanoseconds: 0
            )
        }

        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        guard let text = scroll.documentView as? BunnyTextView else { return }

        let themeChanged = coordinator.lastAppliedTheme != theme
        if themeChanged {
            text.textColor = BunnyTheme.nsTextColor(for: theme)
            if theme == "skeuomorphic" {
                text.insertionPointColor = NSColor(red: 0.15, green: 0.12, blue: 0.10, alpha: 1)
            } else {
                text.insertionPointColor = BunnyTheme.goldNSColor
            }
            coordinator.lastAppliedTheme = theme
        }

        if text.isContinuousSpellCheckingEnabled != spellCheckingEnabled {
            text.isContinuousSpellCheckingEnabled = spellCheckingEnabled
        }
        if text.isGrammarCheckingEnabled != spellCheckingEnabled {
            text.isGrammarCheckingEnabled = spellCheckingEnabled
        }
        if text.codeSyntaxHelpingEnabled != codeSyntaxHelpingEnabled {
            text.codeSyntaxHelpingEnabled = codeSyntaxHelpingEnabled
        }

        if coordinator.lastAppliedFontName != fontName || coordinator.lastAppliedFontSize != fontSize || themeChanged {
            let desired = EditorFontHelper.font(name: fontName, size: fontSize, isSkeuomorphic: theme == "skeuomorphic")
            if text.font != desired {
                text.font = desired
            }
            coordinator.lastAppliedFontName = fontName
            coordinator.lastAppliedFontSize = fontSize
        }

        let contentRevision = document.contentRevision
        var externalTextChanged = false
        if coordinator.lastSyncedContentRevision != contentRevision {
            coordinator.lastSyncedContentRevision = contentRevision
            if text.string != document.content.text {
                let selection = text.selectedRange()
                text.string = document.content.text
                coordinator.resetLineStarts()
                text.setSelectedRange(NSRange(location: min(selection.location, text.string.utf16.count), length: 0))
                externalTextChanged = true
            }
        }

        if codeSyntaxHelpingEnabled {
            let needsHighlight = externalTextChanged
                || coordinator.lastHighlightedTheme != theme
                || !coordinator.lastSyntaxEnabled
                || coordinator.lastHighlightedRevision != contentRevision
            if needsHighlight {
                coordinator.scheduleHighlight(
                    for: text,
                    theme: theme,
                    contentRevision: contentRevision,
                    debounceNanoseconds: 0
                )
            }
        } else if coordinator.lastSyntaxEnabled {
            coordinator.cancelHighlight()
            if coordinator.hasAppliedTemporaryAttributes {
                CodeSyntaxHighlighter.clear(textView: text)
                coordinator.hasAppliedTemporaryAttributes = false
            }
            coordinator.lastSyntaxEnabled = false
            coordinator.lastHighlightedRevision = nil
        }

        if coordinator.lastAppliedWrapsLines != wrapsLines {
            configure(text, in: scroll)
            coordinator.lastAppliedWrapsLines = wrapsLines
        }

        coordinator.syncUndoState(undoManager: undoManager)
    }

    static func dismantleNSView(_ nsView: NSScrollView, coordinator: Coordinator) {
        coordinator.cancelPendingTasks()
    }

    private func configure(_ text: NSTextView, in scroll: NSScrollView) {
        scroll.hasHorizontalScroller = !wrapsLines
        text.isHorizontallyResizable = !wrapsLines
        text.autoresizingMask = wrapsLines ? [.width] : []
        text.textContainer?.widthTracksTextView = wrapsLines
        text.textContainer?.containerSize = NSSize(
            width: wrapsLines ? max(scroll.contentSize.width - 40, 1) : CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        let width = wrapsLines ? scroll.contentSize.width : max(text.frame.width, scroll.contentSize.width)
        if abs(text.frame.width - width) > 0.5 {
            text.setFrameSize(NSSize(width: width, height: text.frame.height))
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        private static let wrapPairs: [String: (String, String)] = [
            "(": ("(", ")"),
            "[": ("[", "]"),
            "{": ("{", "}"),
            "\"": ("\"", "\""),
            "'": ("'", "'"),
            "`": ("`", "`")
        ]

        private static let autoClosePairs: [String: String] = [
            "(": "()",
            "[": "[]",
            "{": "{}",
            "\"": "\"\"",
            "'": "''",
            "`": "``"
        ]

        private static let typingHighlightDebounceNanoseconds: UInt64 = 120_000_000
        private static let largeDocumentPositionDebounceNanoseconds: UInt64 = 50_000_000
        private static let largeDocumentUTF16Threshold = 32_768

        var parent: NativeTextEditor
        private var lineStarts: [Int] = []
        private var lineStartsDirty = true
        var lastAppliedTheme: String?
        var lastAppliedFontName: String?
        var lastAppliedFontSize: Double?
        var lastAppliedWrapsLines: Bool?
        var lastSyncedContentRevision: UInt64 = 0
        var lastHighlightedRevision: UInt64?
        var lastHighlightedTheme: String?
        var lastSyntaxEnabled: Bool = false
        var hasAppliedTemporaryAttributes = false

        private var highlightTask: Task<Void, Never>?
        private var highlightGeneration: UInt64 = 0
        private var positionUpdateTask: Task<Void, Never>?
        private var lastReportedLine = 1
        private var lastReportedColumn = 1

        init(_ parent: NativeTextEditor) { self.parent = parent }

        func cancelHighlight() {
            highlightTask?.cancel()
            highlightTask = nil
            highlightGeneration &+= 1
        }

        func cancelPendingTasks() {
            cancelHighlight()
            positionUpdateTask?.cancel()
            positionUpdateTask = nil
        }

        func resetLineStarts() {
            lineStarts.removeAll(keepingCapacity: true)
            lineStartsDirty = true
            lastHighlightedRevision = nil
        }

        func syncUndoState(undoManager: UndoManager?) {
            let canUndo = undoManager?.canUndo ?? false
            let canRedo = undoManager?.canRedo ?? false
            let session = parent.session
            guard session.canUndo != canUndo || session.canRedo != canRedo else { return }
            Task { @MainActor [weak session] in
                guard let session else { return }
                if session.canUndo != canUndo { session.canUndo = canUndo }
                if session.canRedo != canRedo { session.canRedo = canRedo }
            }
        }

        func scheduleHighlight(
            for textView: BunnyTextView,
            theme: String,
            contentRevision: UInt64,
            debounceNanoseconds: UInt64
        ) {
            highlightTask?.cancel()
            highlightGeneration &+= 1
            let generation = highlightGeneration

            lastHighlightedRevision = contentRevision
            lastHighlightedTheme = theme
            lastSyntaxEnabled = true

            let textSnapshot = textView.string
            if textSnapshot.isEmpty {
                if hasAppliedTemporaryAttributes {
                    CodeSyntaxHighlighter.clear(textView: textView)
                    hasAppliedTemporaryAttributes = false
                }
                return
            }

            if debounceNanoseconds == 0 && textSnapshot.utf16.count <= 4_000 {
                let tokens = CodeSyntaxHighlighter.computeTokens(in: textSnapshot)
                hasAppliedTemporaryAttributes = CodeSyntaxHighlighter.apply(
                    tokens: tokens,
                    to: textView,
                    theme: theme,
                    hadPreviousTokens: hasAppliedTemporaryAttributes
                )
                return
            }

            highlightTask = Task { @MainActor [weak self, weak textView] in
                if debounceNanoseconds > 0 {
                    try? await Task.sleep(nanoseconds: debounceNanoseconds)
                    guard !Task.isCancelled else { return }
                }

                let tokens = await Task.detached(priority: .utility) {
                    CodeSyntaxHighlighter.computeTokens(in: textSnapshot)
                }.value

                guard !Task.isCancelled,
                      let self,
                      let textView,
                      self.highlightGeneration == generation else {
                    return
                }

                self.hasAppliedTemporaryAttributes = CodeSyntaxHighlighter.apply(
                    tokens: tokens,
                    to: textView,
                    theme: theme,
                    hadPreviousTokens: self.hasAppliedTemporaryAttributes
                )
            }
        }

        func useUTF8() {
            var snapshot = parent.document.content
            snapshot.encoding = .utf8
            snapshot.hasBOM = false
            parent.document.replace(with: snapshot, undoManager: parent.undoManager)
            lastSyncedContentRevision = parent.document.contentRevision
            syncUndoState(undoManager: parent.undoManager)
        }

        func textDidChange(_ notification: Notification) {
            guard let text = notification.object as? BunnyTextView else { return }
            lineStartsDirty = true

            var snapshot = parent.document.content
            snapshot.text = text.string
            parent.document.replace(with: snapshot, undoManager: parent.undoManager)
            lastSyncedContentRevision = parent.document.contentRevision
            syncUndoState(undoManager: parent.undoManager)

            let debouncePos = text.string.utf16.count >= Self.largeDocumentUTF16Threshold
                ? Self.largeDocumentPositionDebounceNanoseconds
                : 0
            schedulePositionUpdate(for: text, debounceNanoseconds: debouncePos)

            if parent.codeSyntaxHelpingEnabled {
                scheduleHighlight(
                    for: text,
                    theme: parent.theme,
                    contentRevision: parent.document.contentRevision,
                    debounceNanoseconds: Self.typingHighlightDebounceNanoseconds
                )
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let text = notification.object as? NSTextView else { return }
            schedulePositionUpdate(for: text, debounceNanoseconds: 0)
        }

        func textView(_ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange, replacementString: String?) -> Bool {
            guard parent.codeSyntaxHelpingEnabled, let replacement = replacementString else {
                return true
            }

            let nsString = textView.string as NSString
            let totalLength = nsString.length

            if affectedCharRange.length > 0 && affectedCharRange.location + affectedCharRange.length <= totalLength {
                if let (open, close) = Self.wrapPairs[replacement] {
                    let selected = nsString.substring(with: affectedCharRange)
                    let wrapped = open + selected + close
                    if textView.shouldChangeText(in: affectedCharRange, replacementString: wrapped) {
                        textView.replaceCharacters(in: affectedCharRange, with: wrapped)
                        textView.didChangeText()
                        textView.setSelectedRange(NSRange(location: affectedCharRange.location + 1, length: selected.utf16.count))
                        return false
                    }
                }
            }

            if affectedCharRange.length == 0 {
                let cursor = affectedCharRange.location
                if cursor < totalLength {
                    let nextChar = nsString.substring(with: NSRange(location: cursor, length: 1))
                    if (replacement == ")" && nextChar == ")") ||
                       (replacement == "]" && nextChar == "]") ||
                       (replacement == "}" && nextChar == "}") ||
                       (replacement == "\"" && nextChar == "\"") ||
                       (replacement == "'" && nextChar == "'") ||
                       (replacement == "`" && nextChar == "`") {
                        textView.setSelectedRange(NSRange(location: cursor + 1, length: 0))
                        return false
                    }
                }

                if let pair = Self.autoClosePairs[replacement] {
                    if textView.shouldChangeText(in: affectedCharRange, replacementString: pair) {
                        textView.replaceCharacters(in: affectedCharRange, with: pair)
                        textView.didChangeText()
                        textView.setSelectedRange(NSRange(location: cursor + 1, length: 0))
                        return false
                    }
                }

                if replacement == "\n" {
                    let lineStart = findLineStart(in: nsString, before: cursor)
                    let linePrefix = nsString.substring(with: NSRange(location: lineStart, length: cursor - lineStart))
                    let indent = String(linePrefix.prefix(while: { $0 == " " || $0 == "\t" }))
                    let trimmedLine = linePrefix.trimmingCharacters(in: .whitespaces)

                    let isBetweenBraces: Bool = {
                        guard cursor > 0 && cursor < totalLength else { return false }
                        let prevChar = nsString.substring(with: NSRange(location: cursor - 1, length: 1))
                        let nextChar = nsString.substring(with: NSRange(location: cursor, length: 1))
                        return prevChar == "{" && nextChar == "}"
                    }()

                    let insertString: String
                    let cursorOffset: Int

                    if isBetweenBraces {
                        insertString = "\n" + indent + "    \n" + indent
                        cursorOffset = 1 + indent.utf16.count + 4
                    } else if trimmedLine.hasSuffix("{") || trimmedLine.hasSuffix(":") || trimmedLine.hasSuffix("[") || trimmedLine.hasSuffix("(") {
                        insertString = "\n" + indent + "    "
                        cursorOffset = 1 + indent.utf16.count + 4
                    } else {
                        insertString = "\n" + indent
                        cursorOffset = 1 + indent.utf16.count
                    }

                    if textView.shouldChangeText(in: affectedCharRange, replacementString: insertString) {
                        textView.replaceCharacters(in: affectedCharRange, with: insertString)
                        textView.didChangeText()
                        textView.setSelectedRange(NSRange(location: cursor + cursorOffset, length: 0))
                        return false
                    }
                }

                if replacement == "\t" {
                    if textView.shouldChangeText(in: affectedCharRange, replacementString: "    ") {
                        textView.replaceCharacters(in: affectedCharRange, with: "    ")
                        textView.didChangeText()
                        textView.setSelectedRange(NSRange(location: cursor + 4, length: 0))
                        return false
                    }
                }
            }

            if affectedCharRange.length == 1 && replacement.isEmpty {
                let loc = affectedCharRange.location
                if loc + 1 < totalLength {
                    let char = nsString.substring(with: NSRange(location: loc, length: 1))
                    let nextChar = nsString.substring(with: NSRange(location: loc + 1, length: 1))
                    let isPair = (char == "(" && nextChar == ")") ||
                                 (char == "[" && nextChar == "]") ||
                                 (char == "{" && nextChar == "}") ||
                                 (char == "\"" && nextChar == "\"") ||
                                 (char == "'" && nextChar == "'") ||
                                 (char == "`" && nextChar == "`")
                    if isPair {
                        let pairRange = NSRange(location: loc, length: 2)
                        if textView.shouldChangeText(in: pairRange, replacementString: "") {
                            textView.replaceCharacters(in: pairRange, with: "")
                            textView.didChangeText()
                            textView.setSelectedRange(NSRange(location: loc, length: 0))
                            return false
                        }
                    }
                }
            }

            return true
        }

        private func findLineStart(in string: NSString, before location: Int) -> Int {
            guard location > 0 else { return 0 }
            var current = location - 1
            while current >= 0 {
                if string.character(at: current) == 0x0A {
                    return current + 1
                }
                current -= 1
            }
            return 0
        }

        private func updateLineStarts(for string: String) {
            var starts = [0]
            var idx = 0
            for unit in string.utf16 {
                idx += 1
                if unit == 0x0A {
                    starts.append(idx)
                }
            }
            self.lineStarts = starts
            self.lineStartsDirty = false
        }

        private func lineIndex(for offset: Int) -> Int {
            guard !lineStarts.isEmpty else { return 0 }
            var low = 0
            var high = lineStarts.count - 1
            var result = 0
            while low <= high {
                let mid = (low + high) / 2
                if lineStarts[mid] <= offset {
                    result = mid
                    low = mid + 1
                } else {
                    high = mid - 1
                }
            }
            return result
        }

        private func schedulePositionUpdate(for textView: NSTextView, debounceNanoseconds: UInt64) {
            positionUpdateTask?.cancel()
            positionUpdateTask = Task { @MainActor [weak self, weak textView] in
                if debounceNanoseconds > 0 {
                    try? await Task.sleep(nanoseconds: debounceNanoseconds)
                    guard !Task.isCancelled else { return }
                }
                guard let self, let textView else { return }
                self.updatePositionNow(textView)
            }
        }

        private func updatePositionNow(_ textView: NSTextView) {
            let text = textView.string
            let nsString = text as NSString
            let length = nsString.length
            let offset = min(textView.selectedRange().location, length)

            if lineStartsDirty || lineStarts.isEmpty {
                updateLineStarts(for: text)
            }

            let lineIdx = lineIndex(for: offset)
            let lineStart = lineStarts[lineIdx]
            let line = lineIdx + 1

            let linePrefixLength = min(max(0, offset - lineStart), max(0, length - lineStart))
            let column: Int
            if linePrefixLength > 0 {
                let linePrefix = nsString.substring(with: NSRange(location: lineStart, length: linePrefixLength))
                column = linePrefix.count + 1
            } else {
                column = 1
            }

            guard line != lastReportedLine || column != lastReportedColumn else { return }
            lastReportedLine = line
            lastReportedColumn = column

            let session = parent.session
            if session.line != line { session.line = line }
            if session.column != column { session.column = column }
        }
    }
}
#elseif os(iOS)
struct NativeTextEditor: UIViewRepresentable {
    let document: NoteDocument
    let session: EditorSession
    let wrapsLines: Bool
    let fontSize: Double
    var fontName: String = "System Monospaced"
    var theme: String = "gradient"
    var spellCheckingEnabled: Bool = true
    var codeSyntaxHelpingEnabled: Bool = true
    @Environment(\.undoManager) private var undoManager

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> BunnyTextView {
        let textView = BunnyTextView(usingTextLayoutManager: false)
        textView.convertEncoding = { context.coordinator.useUTF8() }
        textView.isOpaque = false
        textView.backgroundColor = .clear
        textView.textColor = BunnyTheme.uiTextColor(for: theme)

        textView.font = EditorFontHelper.font(name: fontName, size: fontSize, isSkeuomorphic: theme == "skeuomorphic")
        if theme == "skeuomorphic" {
            textView.tintColor = UIColor(red: 0.15, green: 0.12, blue: 0.10, alpha: 1)
        } else {
            textView.tintColor = BunnyTheme.goldUIColor
        }

        textView.isFindInteractionEnabled = true
        textView.spellCheckingType = spellCheckingEnabled ? .yes : .no
        textView.autocorrectionType = spellCheckingEnabled ? .yes : .no
        textView.autocapitalizationType = .none
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.smartInsertDeleteType = .no

        let scribble = UIScribbleInteraction(delegate: context.coordinator)
        textView.addInteraction(scribble)

        let pencil = UIPencilInteraction()
        pencil.delegate = context.coordinator
        textView.addInteraction(pencil)

        if theme == "skeuomorphic" {
            textView.textContainerInset = UIEdgeInsets(top: 12, left: 54, bottom: 24, right: 20)
        } else {
            textView.textContainerInset = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        }
        textView.text = document.content.text
        textView.delegate = context.coordinator

        textView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        textView.setContentHuggingPriority(.defaultLow, for: .vertical)
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)

        session.textView = textView
        configure(textView)

        if codeSyntaxHelpingEnabled {
            CodeSyntaxHighlighter.highlight(textView: textView, theme: theme)
            context.coordinator.lastHighlightedText = textView.text
            context.coordinator.lastHighlightedTheme = theme
            context.coordinator.lastSyntaxEnabled = true
        }

        return textView
    }

    func updateUIView(_ textView: BunnyTextView, context: Context) {
        context.coordinator.parent = self
        textView.textColor = BunnyTheme.uiTextColor(for: theme)

        let desiredSpellChecking: UITextSpellCheckingType = spellCheckingEnabled ? .yes : .no
        let desiredAutocorrection: UITextAutocorrectionType = spellCheckingEnabled ? .yes : .no
        if textView.spellCheckingType != desiredSpellChecking {
            textView.spellCheckingType = desiredSpellChecking
            textView.autocorrectionType = desiredAutocorrection
        }

        if theme == "skeuomorphic" {
            textView.tintColor = UIColor(red: 0.15, green: 0.12, blue: 0.10, alpha: 1)
        } else {
            textView.tintColor = BunnyTheme.goldUIColor
        }
        let desired = EditorFontHelper.font(name: fontName, size: fontSize, isSkeuomorphic: theme == "skeuomorphic")
        if textView.font != desired {
            textView.font = desired
        }

        if theme == "skeuomorphic" {
            textView.textContainerInset = UIEdgeInsets(top: 12, left: 54, bottom: 24, right: 20)
        } else {
            textView.textContainerInset = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        }

        if textView.text != document.content.text {
            let selectedRange = textView.selectedRange
            textView.text = document.content.text
            context.coordinator.resetLineStarts()
            textView.selectedRange = NSRange(location: min(selectedRange.location, textView.text.count), length: 0)
        }

        if codeSyntaxHelpingEnabled {
            if context.coordinator.lastHighlightedText != textView.text || context.coordinator.lastHighlightedTheme != theme || !context.coordinator.lastSyntaxEnabled {
                CodeSyntaxHighlighter.highlight(textView: textView, theme: theme)
                context.coordinator.lastHighlightedText = textView.text
                context.coordinator.lastHighlightedTheme = theme
                context.coordinator.lastSyntaxEnabled = true
            }
        } else if context.coordinator.lastSyntaxEnabled {
            CodeSyntaxHighlighter.clear(textView: textView)
            context.coordinator.lastSyntaxEnabled = false
            context.coordinator.lastHighlightedText = nil
        }

        configure(textView)
    }

    private func configure(_ textView: BunnyTextView) {
        if wrapsLines {
            textView.textContainer.lineBreakMode = .byWordWrapping
            textView.textContainer.widthTracksTextView = true
        } else {
            textView.textContainer.lineBreakMode = .byClipping
            textView.textContainer.widthTracksTextView = false
            textView.textContainer.size = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate, UIScribbleInteractionDelegate, UIPencilInteractionDelegate {
        var parent: NativeTextEditor
        private var lineStarts: [Int] = []
        var lastHighlightedText: String? = nil
        var lastHighlightedTheme: String? = nil
        var lastSyntaxEnabled: Bool = false

        init(_ parent: NativeTextEditor) { self.parent = parent }

        func scribbleInteractionWillBeginWriting(_ interaction: UIScribbleInteraction) {}

        func scribbleInteractionDidFinishWriting(_ interaction: UIScribbleInteraction) {
            if let tv = parent.session.textView {
                textViewDidChange(tv)
            }
        }

        func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
            Task { @MainActor in
                self.parent.session.onPencilDoubleTap?()
            }
        }

        @available(iOS 17.5, *)
        func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
            Task { @MainActor in
                self.parent.session.onPencilDoubleTap?()
            }
        }

        func resetLineStarts() {
            lineStarts.removeAll()
            lastHighlightedText = nil
        }

        func useUTF8() {
            var snapshot = parent.document.content
            snapshot.encoding = .utf8
            snapshot.hasBOM = false
            parent.document.replace(with: snapshot, undoManager: parent.undoManager)
        }

        func textViewDidChange(_ textView: UITextView) {
            guard let bunnyTV = textView as? BunnyTextView else { return }
            updateLineStarts(for: textView.text)
            var snapshot = parent.document.content
            snapshot.text = textView.text
            parent.document.replace(with: snapshot, undoManager: parent.undoManager)
            updatePosition(textView)

            if parent.codeSyntaxHelpingEnabled {
                CodeSyntaxHighlighter.highlight(textView: bunnyTV, theme: parent.theme)
                lastHighlightedText = textView.text
                lastHighlightedTheme = parent.theme
                lastSyntaxEnabled = true
            }
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            updatePosition(textView)
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            guard parent.codeSyntaxHelpingEnabled else { return true }

            let nsString = textView.text as NSString
            let totalLength = nsString.length

            if range.length > 0 && range.location + range.length <= totalLength {
                let pairs: [String: (String, String)] = [
                    "(": ("(", ")"),
                    "[": ("[", "]"),
                    "{": ("{", "}"),
                    "\"": ("\"", "\""),
                    "'": ("'", "'"),
                    "`": ("`", "`")
                ]
                if let (open, close) = pairs[text] {
                    let selected = nsString.substring(with: range)
                    let wrapped = open + selected + close
                    replace(in: textView, range: range, with: wrapped, cursorOffset: 1 + selected.utf16.count, selectionLength: selected.utf16.count)
                    return false
                }
            }

            if range.length == 0 {
                let cursor = range.location
                if cursor < totalLength {
                    let nextChar = nsString.substring(with: NSRange(location: cursor, length: 1))
                    if (text == ")" && nextChar == ")") ||
                       (text == "]" && nextChar == "]") ||
                       (text == "}" && nextChar == "}") ||
                       (text == "\"" && nextChar == "\"") ||
                       (text == "'" && nextChar == "'") ||
                       (text == "`" && nextChar == "`") {
                        if let pos = textView.position(from: textView.beginningOfDocument, offset: cursor + 1) {
                            textView.selectedTextRange = textView.textRange(from: pos, to: pos)
                        }
                        return false
                    }
                }

                let pairs: [String: String] = [
                    "(": "()",
                    "[": "[]",
                    "{": "{}",
                    "\"": "\"\"",
                    "'": "''",
                    "`": "``"
                ]
                if let pair = pairs[text] {
                    replace(in: textView, range: range, with: pair, cursorOffset: 1)
                    return false
                }

                if text == "\n" {
                    let lineStart = findLineStart(in: nsString, before: cursor)
                    let linePrefix = nsString.substring(with: NSRange(location: lineStart, length: cursor - lineStart))
                    let indent = String(linePrefix.prefix(while: { $0 == " " || $0 == "\t" }))
                    let trimmedLine = linePrefix.trimmingCharacters(in: .whitespaces)

                    let isBetweenBraces: Bool = {
                        guard cursor > 0 && cursor < totalLength else { return false }
                        let prevChar = nsString.substring(with: NSRange(location: cursor - 1, length: 1))
                        let nextChar = nsString.substring(with: NSRange(location: cursor, length: 1))
                        return prevChar == "{" && nextChar == "}"
                    }()

                    let insertString: String
                    let cursorOffset: Int

                    if isBetweenBraces {
                        insertString = "\n" + indent + "    \n" + indent
                        cursorOffset = 1 + indent.utf16.count + 4
                    } else if trimmedLine.hasSuffix("{") || trimmedLine.hasSuffix(":") || trimmedLine.hasSuffix("[") || trimmedLine.hasSuffix("(") {
                        insertString = "\n" + indent + "    "
                        cursorOffset = 1 + indent.utf16.count + 4
                    } else {
                        insertString = "\n" + indent
                        cursorOffset = 1 + indent.utf16.count
                    }

                    replace(in: textView, range: range, with: insertString, cursorOffset: cursorOffset)
                    return false
                }

                if text == "\t" {
                    replace(in: textView, range: range, with: "    ", cursorOffset: 4)
                    return false
                }
            }

            if range.length == 1 && text.isEmpty {
                let loc = range.location
                if loc + 1 < totalLength {
                    let char = nsString.substring(with: NSRange(location: loc, length: 1))
                    let nextChar = nsString.substring(with: NSRange(location: loc + 1, length: 1))
                    let isPair = (char == "(" && nextChar == ")") ||
                                 (char == "[" && nextChar == "]") ||
                                 (char == "{" && nextChar == "}") ||
                                 (char == "\"" && nextChar == "\"") ||
                                 (char == "'" && nextChar == "'") ||
                                 (char == "`" && nextChar == "`")
                    if isPair {
                        replace(in: textView, range: NSRange(location: loc, length: 2), with: "", cursorOffset: 0)
                        return false
                    }
                }
            }

            return true
        }

        private func replace(in textView: UITextView, range: NSRange, with text: String, cursorOffset: Int, selectionLength: Int = 0) {
            guard let start = textView.position(from: textView.beginningOfDocument, offset: range.location),
                  let end = textView.position(from: start, offset: range.length),
                  let textRange = textView.textRange(from: start, to: end) else { return }

            textView.replace(textRange, withText: text)
            if let newPos = textView.position(from: start, offset: cursorOffset) {
                if selectionLength > 0, let selEnd = textView.position(from: newPos, offset: selectionLength) {
                    textView.selectedTextRange = textView.textRange(from: newPos, to: selEnd)
                } else {
                    textView.selectedTextRange = textView.textRange(from: newPos, to: newPos)
                }
            }
            textViewDidChange(textView)
        }

        private func findLineStart(in string: NSString, before location: Int) -> Int {
            guard location > 0 else { return 0 }
            var current = location - 1
            while current >= 0 {
                if string.character(at: current) == 0x0A {
                    return current + 1
                }
                current -= 1
            }
            return 0
        }

        private func updateLineStarts(for string: String) {
            var starts = [0]
            var idx = 0
            for unit in string.utf16 {
                idx += 1
                if unit == 0x0A {
                    starts.append(idx)
                }
            }
            self.lineStarts = starts
        }

        private func lineIndex(for offset: Int) -> Int {
            guard !lineStarts.isEmpty else { return 0 }
            var low = 0
            var high = lineStarts.count - 1
            var result = 0
            while low <= high {
                let mid = (low + high) / 2
                if lineStarts[mid] <= offset {
                    result = mid
                    low = mid + 1
                } else {
                    high = mid - 1
                }
            }
            return result
        }

        private func updatePosition(_ textView: UITextView) {
            let nsString = textView.text as NSString
            let length = nsString.length
            let offset = min(textView.selectedRange.location, length)

            if lineStarts.isEmpty {
                updateLineStarts(for: textView.text)
            }

            let lineIdx = lineIndex(for: offset)
            let lineStart = lineStarts[lineIdx]
            let line = lineIdx + 1

            let linePrefixLength = min(max(0, offset - lineStart), max(0, length - lineStart))
            let column: Int
            if linePrefixLength > 0 {
                let linePrefix = nsString.substring(with: NSRange(location: lineStart, length: linePrefixLength))
                column = linePrefix.count + 1
            } else {
                column = 1
            }

            Task { @MainActor [session = parent.session] in
                session.line = line
                session.column = column
            }
        }
    }
}
#endif
