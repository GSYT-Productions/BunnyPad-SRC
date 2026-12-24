#if os(macOS)
import AppKit

final class BunnyTextView: NSTextView {
    var convertEncoding: (() -> Void)?
    var codeSyntaxHelpingEnabled: Bool = false

    private var initialTouchLocation: NSPoint?
    private var initialTouchIndex: Int = 0
    private var lastDirectTapTime: TimeInterval = 0
    private var lastDirectTapLocation: NSPoint = .zero

    override init(frame frameRect: NSRect, textContainer: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: textContainer)
        setupTouchSupport()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupTouchSupport()
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupTouchSupport()
    }

    private func setupTouchSupport() {
        // Only opt into direct touchscreen events; trackpad scrolling/magnification is handled by NSScrollView.
        allowedTouchTypes = [.direct]
        wantsRestingTouches = false
    }

    @objc func useUTF8(_ sender: Any?) {
        convertEncoding?()
    }

    override func changeFont(_ sender: Any?) {
        guard let manager = sender as? NSFontManager else { return }
        let currentFont = font ?? .monospacedSystemFont(ofSize: 14, weight: .regular)
        let selectedFont = manager.convert(currentFont)
        font = selectedFont
        UserDefaults.standard.set(Double(selectedFont.pointSize), forKey: "fontSize")
        UserDefaults.standard.set(selectedFont.displayName ?? selectedFont.fontName, forKey: "editorFontName")
    }

    override func insertTab(_ sender: Any?) {
        if codeSyntaxHelpingEnabled {
            insertText("    ", replacementRange: selectedRange())
        } else {
            super.insertTab(sender)
        }
    }

    override func insertBacktab(_ sender: Any?) {
        if codeSyntaxHelpingEnabled {
            let range = selectedRange()
            let nsString = string as NSString
            if range.length == 0 && range.location >= 4 {
                let prev4 = nsString.substring(with: NSRange(location: range.location - 4, length: 4))
                if prev4 == "    " {
                    replaceCharacters(in: NSRange(location: range.location - 4, length: 4), with: "")
                    didChangeText()
                    return
                }
            }
        }
        super.insertBacktab(sender)
    }

    override func touchesBegan(with event: NSEvent) {
        let directTouches = event.touches(matching: .touching, in: self).filter { $0.type == .direct }
        guard let touch = directTouches.first else {
            super.touchesBegan(with: event)
            return
        }

        if touch.isResting {
            return
        }

        let loc = touch.location(in: self)
        initialTouchLocation = loc
        let charIndex = characterIndexForInsertion(at: loc)
        initialTouchIndex = charIndex

        let now = event.timestamp
        if now - lastDirectTapTime < 0.35 && hypot(loc.x - lastDirectTapLocation.x, loc.y - lastDirectTapLocation.y) < 25 {
            setSelectedRange(selectionRange(forProposedRange: NSRange(location: charIndex, length: 0), granularity: .selectByWord))
        } else {
            setSelectedRange(NSRange(location: charIndex, length: 0))
        }

        lastDirectTapTime = now
        lastDirectTapLocation = loc
    }

    override func touchesMoved(with event: NSEvent) {
        let directTouches = event.touches(matching: .touching, in: self).filter { $0.type == .direct }
        guard let touch = directTouches.first else {
            super.touchesMoved(with: event)
            return
        }

        if touch.isResting {
            return
        }

        let currentLoc = touch.location(in: self)
        let currentIndex = characterIndexForInsertion(at: currentLoc)
        let start = min(initialTouchIndex, currentIndex)
        let end = max(initialTouchIndex, currentIndex)
        setSelectedRange(NSRange(location: start, length: end - start))
    }

    override func touchesEnded(with event: NSEvent) {
        initialTouchLocation = nil
        super.touchesEnded(with: event)
    }

    override func touchesCancelled(with event: NSEvent) {
        initialTouchLocation = nil
        super.touchesCancelled(with: event)
    }
}
#elseif os(iOS)
import UIKit

final class BunnyTextView: UITextView {
    var convertEncoding: (() -> Void)?

    @objc func useUTF8(_ sender: Any?) {
        convertEncoding?()
    }
}
#endif
