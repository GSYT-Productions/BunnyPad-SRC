#if os(macOS)
import AppKit
import PencilKit
import SwiftUI
import Vision

typealias PlatformImage = NSImage
#elseif os(iOS)
import PencilKit
import SwiftUI
import UIKit
import Vision

typealias PlatformImage = UIImage
#endif

@Observable
final class TouchDeviceManager {
    @MainActor static let shared = TouchDeviceManager()

    var isTouchScreenAvailable: Bool = false
    var touchScreenCount: Int = 0

    @MainActor
    private init() {
        updateCapabilities()
        #if os(macOS)
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                TouchDeviceManager.shared.updateCapabilities()
            }
        }
        #endif
    }

    @MainActor
    func updateCapabilities() {
        #if os(macOS)
        if #available(macOS 27.0, *) {
            let touchScreens = NSScreen.screens.filter { $0.touchCapabilities.contains(.multiTouch) }
            self.isTouchScreenAvailable = !touchScreens.isEmpty
            self.touchScreenCount = touchScreens.count
        } else {

            self.isTouchScreenAvailable = UserDefaults.standard.bool(forKey: "touchMacModeEnabled")
            self.touchScreenCount = self.isTouchScreenAvailable ? 1 : 0
        }
        #elseif os(iOS)
        self.isTouchScreenAvailable = true
        self.touchScreenCount = 1
        #endif
    }
}

@MainActor
final class HandwritingRecognizer {
    static func recognizeText(from drawing: PKDrawing) async -> String {
        guard !drawing.bounds.isEmpty else { return "" }

        #if os(iOS)

        if #available(iOS 27.0, *) {
            let strokeRecognizer = PKStrokeRecognizer()
            await strokeRecognizer.updateDrawing(drawing)
            if let recognized = await strokeRecognizer.recognizedText(),
               !recognized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return recognized.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        #endif

        let padding: CGFloat = 24
        let cropRect = drawing.bounds.insetBy(dx: -padding, dy: -padding)
        guard cropRect.width > 0, cropRect.height > 0 else { return "" }
        let drawingImage = drawing.image(from: cropRect, scale: 3.0)

        #if os(iOS)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 3.0
        let renderer = UIGraphicsImageRenderer(size: drawingImage.size, format: format)
        let renderedImage = renderer.image { _ in
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: drawingImage.size))
            drawingImage.draw(at: .zero)
        }
        guard let cgImage = renderedImage.cgImage else { return "" }
        #elseif os(macOS)
        let renderedImage = NSImage(size: drawingImage.size)
        renderedImage.lockFocus()
        NSColor.white.setFill()
        NSRect(origin: .zero, size: drawingImage.size).fill()
        drawingImage.draw(at: .zero, from: .zero, operation: .sourceOver, fraction: 1.0)
        renderedImage.unlockFocus()
        guard let cgImage = renderedImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return "" }
        #endif

        return await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            if #available(iOS 16.0, macOS 13.0, *) {
                request.automaticallyDetectsLanguage = true
            }
            request.recognitionLanguages = ["en-US", "en-GB", "es-ES", "fr-FR", "de-DE", "it-IT", "ja-JP", "zh-Hans"]

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
                guard let observations = request.results,
                      !observations.isEmpty else {
                    return ""
                }

                let sorted = observations.sorted { a, b in
                    let yA = a.boundingBox.origin.y
                    let yB = b.boundingBox.origin.y
                    if abs(yA - yB) > 0.035 {
                        return yA > yB
                    }
                    return a.boundingBox.origin.x < b.boundingBox.origin.x
                }

                var lines: [String] = []
                for obs in sorted {
                    if let candidate = obs.topCandidates(1).first?.string {
                        let trimmed = candidate.trimmingCharacters(in: .whitespaces)
                        if !trimmed.isEmpty {
                            lines.append(trimmed)
                        }
                    }
                }

                return lines.joined(separator: "\n")
            } catch {
                return ""
            }
        }.value
    }

    static func renderImage(from drawing: PKDrawing, transparent: Bool = false) -> PlatformImage? {
        guard !drawing.bounds.isEmpty else { return nil }
        let padding: CGFloat = 16
        let bounds = drawing.bounds.insetBy(dx: -padding, dy: -padding)
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let drawingImage = drawing.image(from: bounds, scale: 2.0)
        if transparent {
            return drawingImage
        } else {
            #if os(iOS)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2.0
            let renderer = UIGraphicsImageRenderer(size: drawingImage.size, format: format)
            return renderer.image { _ in
                UIColor.systemBackground.setFill()
                UIRectFill(CGRect(origin: .zero, size: drawingImage.size))
                drawingImage.draw(at: .zero)
            }
            #elseif os(macOS)
            let rendered = NSImage(size: drawingImage.size)
            rendered.lockFocus()
            NSColor.windowBackgroundColor.setFill()
            NSRect(origin: .zero, size: drawingImage.size).fill()
            drawingImage.draw(at: .zero, from: .zero, operation: .sourceOver, fraction: 1.0)
            rendered.unlockFocus()
            return rendered
            #endif
        }
    }
}

#if os(iOS)
struct HandwritingCanvasRepresentable: UIViewRepresentable {
    @Binding var drawing: PKDrawing
    let allowsFingerDrawing: Bool
    var onDrawingChanged: ((PKDrawing) -> Void)?
    var onPencilDoubleTap: (() -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvasView = PKCanvasView()
        canvasView.drawing = drawing
        canvasView.delegate = context.coordinator
        canvasView.backgroundColor = .clear
        canvasView.isOpaque = false
        canvasView.drawingPolicy = allowsFingerDrawing ? .anyInput : .pencilOnly
        canvasView.alwaysBounceVertical = true

        let toolPicker = PKToolPicker()
        toolPicker.setVisible(true, forFirstResponder: canvasView)
        toolPicker.addObserver(canvasView)
        toolPicker.addObserver(context.coordinator)
        context.coordinator.toolPicker = toolPicker
        context.coordinator.canvasView = canvasView

        let pencilInteraction = UIPencilInteraction()
        pencilInteraction.delegate = context.coordinator
        canvasView.addInteraction(pencilInteraction)

        DispatchQueue.main.async {
            canvasView.becomeFirstResponder()
        }

        return canvasView
    }

    func updateUIView(_ canvasView: PKCanvasView, context: Context) {
        context.coordinator.parent = self

        let desiredPolicy: PKCanvasViewDrawingPolicy = allowsFingerDrawing ? .anyInput : .pencilOnly
        if canvasView.drawingPolicy != desiredPolicy {
            canvasView.drawingPolicy = desiredPolicy
        }

        if !context.coordinator.isInternalUpdate && canvasView.drawing != drawing {
            canvasView.drawing = drawing
        }
    }

    static func dismantleUIView(_ canvasView: PKCanvasView, coordinator: Coordinator) {
        coordinator.toolPicker?.setVisible(false, forFirstResponder: canvasView)
        coordinator.toolPicker?.removeObserver(canvasView)
        if let toolPicker = coordinator.toolPicker {
            toolPicker.removeObserver(coordinator)
        }
        canvasView.resignFirstResponder()
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate, PKToolPickerObserver, UIPencilInteractionDelegate {
        var parent: HandwritingCanvasRepresentable
        weak var canvasView: PKCanvasView?
        var toolPicker: PKToolPicker?
        var isInternalUpdate = false

        init(_ parent: HandwritingCanvasRepresentable) {
            self.parent = parent
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            isInternalUpdate = true
            let newDrawing = canvasView.drawing
            parent.drawing = newDrawing
            parent.onDrawingChanged?(newDrawing)
            isInternalUpdate = false
        }

        func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
            if #unavailable(iOS 17.5) {
                Task { @MainActor in
                    self.parent.onPencilDoubleTap?()
                }
            }
        }

        @available(iOS 17.5, *)
        func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
            Task { @MainActor in
                self.parent.onPencilDoubleTap?()
            }
        }

        @available(iOS 17.5, *)
        func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
            Task { @MainActor in
                self.parent.onPencilDoubleTap?()
            }
        }
    }
}
#endif

#if os(macOS)
final class MacTouchCanvasView: NSView {
    var allowsFingerDrawing: Bool = true
    var onDrawingChanged: ((PKDrawing) -> Void)?
    private(set) var currentDrawing: PKDrawing = PKDrawing()

    struct DrawnStroke {
        var path: NSBezierPath
        var bounds: NSRect
        var color: NSColor
        var isSingleDot: Bool
    }

    private var strokes: [DrawnStroke] = []
    private var activeDirectStrokePoints: [NSPoint] = []
    private var activeMouseStrokePoints: [NSPoint] = []

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        allowedTouchTypes = [.direct]
        wantsRestingTouches = false
    }

    func loadDrawing(_ drawing: PKDrawing) {
        currentDrawing = drawing
        if drawing.strokes.isEmpty {
            strokes.removeAll()
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        for stroke in strokes where stroke.bounds.intersects(dirtyRect) {
            if stroke.isSingleDot {
                stroke.color.setFill()
                stroke.path.fill()
            } else {
                stroke.color.setStroke()
                stroke.path.stroke()
            }
        }

        if !activeDirectStrokePoints.isEmpty {
            drawPoints(activeDirectStrokePoints, color: .white, width: 3.5)
        }
        if !activeMouseStrokePoints.isEmpty {
            drawPoints(activeMouseStrokePoints, color: .white, width: 3.5)
        }
    }

    private func dirtyRect(for segmentStart: NSPoint, to segmentEnd: NSPoint, width: CGFloat) -> NSRect {
        let padding = width + 4
        let minX = min(segmentStart.x, segmentEnd.x) - padding
        let minY = min(segmentStart.y, segmentEnd.y) - padding
        let maxX = max(segmentStart.x, segmentEnd.x) + padding
        let maxY = max(segmentStart.y, segmentEnd.y) + padding
        return NSRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private func makeStroke(points: [NSPoint], color: NSColor, width: CGFloat) -> DrawnStroke {
        if points.count <= 1, let single = points.first {
            let dotRect = NSRect(x: single.x - width / 2, y: single.y - width / 2, width: width, height: width)
            return DrawnStroke(
                path: NSBezierPath(ovalIn: dotRect),
                bounds: dotRect.insetBy(dx: -2, dy: -2),
                color: color,
                isSingleDot: true
            )
        }

        let path = NSBezierPath()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.move(to: points[0])
        for pt in points.dropFirst() {
            path.line(to: pt)
        }
        let bounds = path.bounds.insetBy(dx: -(width + 2), dy: -(width + 2))
        return DrawnStroke(path: path, bounds: bounds, color: color, isSingleDot: false)
    }

    private func drawPoints(_ points: [NSPoint], color: NSColor, width: CGFloat) {
        guard points.count > 1 else {
            if let single = points.first {
                color.setFill()
                let dotRect = NSRect(x: single.x - width / 2, y: single.y - width / 2, width: width, height: width)
                NSBezierPath(ovalIn: dotRect).fill()
            }
            return
        }

        color.setStroke()
        let path = NSBezierPath()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.move(to: points[0])
        for pt in points.dropFirst() {
            path.line(to: pt)
        }
        path.stroke()
    }

    override func touchesBegan(with event: NSEvent) {
        let directTouches = event.touches(matching: .touching, in: self).filter { $0.type == .direct }
        guard let touch = directTouches.first else {
            super.touchesBegan(with: event)
            return
        }

        if !allowsFingerDrawing || touch.isResting {
            return
        }

        let pt = touch.location(in: self)
        activeDirectStrokePoints = [pt]
        setNeedsDisplay(dirtyRect(for: pt, to: pt, width: 3.5))
    }

    override func touchesMoved(with event: NSEvent) {
        let directTouches = event.touches(matching: .touching, in: self).filter { $0.type == .direct }
        guard let touch = directTouches.first else {
            super.touchesMoved(with: event)
            return
        }

        if !allowsFingerDrawing || touch.isResting {
            return
        }

        let pt = touch.location(in: self)
        let prev = activeDirectStrokePoints.last ?? pt
        activeDirectStrokePoints.append(pt)
        setNeedsDisplay(dirtyRect(for: prev, to: pt, width: 3.5))
    }

    override func touchesEnded(with event: NSEvent) {
        if !activeDirectStrokePoints.isEmpty {
            finishStroke(points: activeDirectStrokePoints)
            activeDirectStrokePoints.removeAll()
            needsDisplay = true
        }
        super.touchesEnded(with: event)
    }

    override func touchesCancelled(with event: NSEvent) {
        activeDirectStrokePoints.removeAll()
        needsDisplay = true
        super.touchesCancelled(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        activeMouseStrokePoints = [pt]
        setNeedsDisplay(dirtyRect(for: pt, to: pt, width: 3.5))
    }

    override func mouseDragged(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        let prev = activeMouseStrokePoints.last ?? pt
        activeMouseStrokePoints.append(pt)
        setNeedsDisplay(dirtyRect(for: prev, to: pt, width: 3.5))
    }

    override func mouseUp(with event: NSEvent) {
        if !activeMouseStrokePoints.isEmpty {
            finishStroke(points: activeMouseStrokePoints)
            activeMouseStrokePoints.removeAll()
            needsDisplay = true
        }
    }

    private func finishStroke(points: [NSPoint]) {
        guard !points.isEmpty else { return }
        strokes.append(makeStroke(points: points, color: .white, width: 3.5))

        var pkStrokePoints: [PKStrokePoint] = []
        for (i, pt) in points.enumerated() {
            let p = PKStrokePoint(
                location: CGPoint(x: pt.x, y: pt.y),
                timeOffset: TimeInterval(i) * 0.016,
                size: CGSize(width: 3.5, height: 3.5),
                opacity: 1.0,
                force: 1.0,
                azimuth: 0,
                altitude: .pi / 2
            )
            pkStrokePoints.append(p)
        }
        let strokePath = PKStrokePath(controlPoints: pkStrokePoints, creationDate: Date())
        let ink = PKInk(.pen, color: .white)
        let newStroke = PKStroke(ink: ink, path: strokePath)
        var allStrokes = currentDrawing.strokes
        allStrokes.append(newStroke)
        currentDrawing = PKDrawing(strokes: allStrokes)
        onDrawingChanged?(currentDrawing)
    }
}

struct HandwritingCanvasRepresentable: NSViewRepresentable {
    @Binding var drawing: PKDrawing
    let allowsFingerDrawing: Bool
    var onDrawingChanged: ((PKDrawing) -> Void)?
    var onPencilDoubleTap: (() -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> MacTouchCanvasView {
        let view = MacTouchCanvasView()
        view.allowsFingerDrawing = allowsFingerDrawing
        view.onDrawingChanged = { newDrawing in
            context.coordinator.parent.drawing = newDrawing
            context.coordinator.parent.onDrawingChanged?(newDrawing)
        }
        view.loadDrawing(drawing)
        return view
    }

    func updateNSView(_ nsView: MacTouchCanvasView, context: Context) {
        context.coordinator.parent = self
        nsView.allowsFingerDrawing = allowsFingerDrawing
        if nsView.currentDrawing != drawing {
            nsView.loadDrawing(drawing)
        }
    }

    final class Coordinator {
        var parent: HandwritingCanvasRepresentable
        init(_ parent: HandwritingCanvasRepresentable) {
            self.parent = parent
        }
    }
}
#endif

struct HandwritingPadView: View {
    @Binding var isPresented: Bool
    @Binding var drawing: PKDrawing
    let document: NoteDocument
    let session: EditorSession
    var theme: String = "gradient"

    @AppStorage("pencilOnlyDrawing") private var pencilOnlyDrawing = false
    @AppStorage("autoTranscribeHandwriting") private var autoTranscribeHandwriting = false

    @State private var isTranscribing = false
    @State private var transcribedPreview: String?
    @State private var showTranscribeResult = false
    @State private var toastMessage: String?

    var body: some View {
        ZStack {

            handwritingBackground
                .ignoresSafeArea()

            HandwritingCanvasRepresentable(
                drawing: $drawing,
                allowsFingerDrawing: !pencilOnlyDrawing,
                onDrawingChanged: { _ in },
                onPencilDoubleTap: {
                    showToast("Stylus Double-Tap")
                }
            )
            .ignoresSafeArea(edges: .bottom)

            VStack {
                floatingControls
                    .padding(.top, 8)
                Spacer()
            }

            if let toast = toastMessage {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .shadow(radius: 6)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .padding(.bottom, 36)
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: toastMessage)
            }

            if isTranscribing {
                ZStack {
                    Color.black.opacity(0.35).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView()
                            .scaleEffect(1.3)
                            .tint(.white)
                        Text("Transcribing Handwriting…")
                            .font(.headline)
                            .foregroundStyle(.white)
                    }
                    .padding(24)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
        .confirmationDialog(
            "Transcribed Handwriting",
            isPresented: $showTranscribeResult,
            titleVisibility: .visible
        ) {
            Button("Insert at End of Note") {
                if let text = transcribedPreview {
                    insertText(text, mode: .append)
                }
            }
            Button("Insert at Cursor Position") {
                if let text = transcribedPreview {
                    insertText(text, mode: .cursor)
                }
            }
            Button("Replace Whole Note", role: .destructive) {
                if let text = transcribedPreview {
                    insertText(text, mode: .replace)
                }
            }
            Button("Copy to Clipboard") {
                if let text = transcribedPreview {
                    copyTextToClipboard(text)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if let text = transcribedPreview {
                Text("\"\(text.prefix(120))\(text.count > 120 ? "…" : "")\"")
            }
        }
    }

    @ViewBuilder
    private var handwritingBackground: some View {
        if theme == "skeuomorphic" {
            #if os(iOS)
            IOS6PaperBackground()
            #else
            SkeuomorphicPaperBackground()
            #endif
        } else {

            ZStack {
                BunnyTheme.backgroundGradient(for: theme)
                Canvas { context, size in
                    let lineHeight: CGFloat = 32.0
                    var path = Path()
                    var y: CGFloat = 40.0
                    while y < size.height {
                        path.move(to: CGPoint(x: 20, y: y))
                        path.addLine(to: CGPoint(x: size.width - 20, y: y))
                        y += lineHeight
                    }
                    context.stroke(
                        path,
                        with: .color(Color.white.opacity(0.08)),
                        lineWidth: 1.0
                    )
                }
            }
            .drawingGroup()
        }
    }

    private var floatingControls: some View {
        HStack(spacing: 8) {

            Button {
                if autoTranscribeHandwriting && !drawing.bounds.isEmpty {
                    Task {
                        await transcribeAndInsert(mode: .append)
                        withAnimation { isPresented = false }
                    }
                } else {
                    withAnimation { isPresented = false }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "text.alignleft")
                    Text("Text Mode")
                }
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }

            Divider().frame(height: 18)

            Button {
                transcribeAction()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(BunnyTheme.gold)
                    Text("Transcribe")
                }
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }
            .disabled(drawing.bounds.isEmpty)

            Divider().frame(height: 18)

            Button {
                pencilOnlyDrawing.toggle()
                showToast(pencilOnlyDrawing ? "Direct Touch / Stylus Only (Palm Rejection Active)" : "All Touch & Finger Drawing")
            } label: {
                Image(systemName: pencilOnlyDrawing ? "applepencil" : "hand.draw.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(pencilOnlyDrawing ? BunnyTheme.gold : .white)
                    .frame(width: 30, height: 28)
            }
            .help("Toggle Palm Rejection mode")

            Button {
                copyDrawingImage()
            } label: {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 30, height: 28)
            }
            .disabled(drawing.bounds.isEmpty)

            Button {
                withAnimation {
                    drawing = PKDrawing()
                }
                showToast("Canvas Cleared")
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.red.opacity(0.85))
                    .frame(width: 30, height: 28)
            }
            .disabled(drawing.bounds.isEmpty)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(BunnyTheme.barGradient(for: theme))
                .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 4)
                .overlay(
                    Capsule()
                        .strokeBorder(
                            theme == "skeuomorphic"
                                ? AnyShapeStyle(LinearGradient(colors: [Color(red: 0.85, green: 0.72, blue: 0.42), Color(red: 0.50, green: 0.35, blue: 0.18)], startPoint: .top, endPoint: .bottom))
                                : AnyShapeStyle(.white.opacity(0.25)),
                            lineWidth: 1
                        )
                )
        )
        .foregroundStyle(BunnyTheme.textColor(for: theme))
    }

    private func transcribeAction() {
        guard !drawing.bounds.isEmpty else {
            showToast("Write something on the canvas first!")
            return
        }
        isTranscribing = true
        Task {
            let recognized = await HandwritingRecognizer.recognizeText(from: drawing)
            isTranscribing = false
            if recognized.isEmpty {
                showToast("No handwriting recognized")
            } else {
                transcribedPreview = recognized
                showTranscribeResult = true
            }
        }
    }

    private enum InsertMode {
        case append
        case cursor
        case replace
    }

    private func insertText(_ text: String, mode: InsertMode) {
        switch mode {
        case .append:
            var current = document.content.text
            if !current.isEmpty && !current.hasSuffix("\n") {
                current += "\n\n"
            } else if !current.isEmpty {
                current += "\n"
            }
            current += text
            document.content.text = current
            #if os(iOS)
            session.textView?.text = current
            #elseif os(macOS)
            session.textView?.string = current
            #endif
            showToast("Appended to Note")
        case .cursor:
            #if os(iOS)
            if let textView = session.textView {
                if let range = textView.selectedTextRange {
                    textView.replace(range, withText: text)
                } else {
                    textView.insertText(text)
                }
                document.content.text = textView.text
            } else {
                insertText(text, mode: .append)
            }
            #elseif os(macOS)
            if let textView = session.textView {
                textView.insertText(text, replacementRange: textView.selectedRange())
                document.content.text = textView.string
            } else {
                insertText(text, mode: .append)
            }
            #endif
            showToast("Inserted at Cursor")
        case .replace:
            document.content.text = text
            #if os(iOS)
            session.textView?.text = text
            #elseif os(macOS)
            session.textView?.string = text
            #endif
            showToast("Note Replaced with Handwriting")
        }
    }

    private func transcribeAndInsert(mode: InsertMode) async {
        let recognized = await HandwritingRecognizer.recognizeText(from: drawing)
        if !recognized.isEmpty {
            insertText(recognized, mode: mode)
        }
    }

    private func copyDrawingImage() {
        guard let img = HandwritingRecognizer.renderImage(from: drawing, transparent: false) else { return }
        #if os(iOS)
        UIPasteboard.general.image = img
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([img])
        #endif
        showToast("Drawing Copied to Clipboard")
    }

    private func copyTextToClipboard(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        showToast("Copied text to clipboard")
    }

    private func showToast(_ msg: String) {
        toastMessage = msg
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            if self.toastMessage == msg {
                self.toastMessage = nil
            }
        }
    }
}
