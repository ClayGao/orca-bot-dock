import AppKit
import SwiftUI

final class ComposerText: NSTextView {
    var focused: (Bool) -> Void = { _ in }
    var steer: () -> Void = {}
    var takes: ((Pasted) -> Bool)?

    override func updateDragTypeRegistration() { unregisterDraggedTypes() }

    func paste(from board: NSPasteboard) {
        guard let takes, takes(Pasted.read(board)) else { return pasteAsPlainText(nil) }
    }

    override var needsPanelToBecomeKey: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func becomeFirstResponder() -> Bool {
        let took = super.becomeFirstResponder()
        if took { focused(true) }
        return took
    }

    override func resignFirstResponder() -> Bool {
        let gave = super.resignFirstResponder()
        if gave { focused(false) }
        return gave
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard window?.firstResponder === self, flags.contains(.command), !flags.contains(.option), !flags.contains(.control) else {
            return super.performKeyEquivalent(with: event)
        }
        switch (event.charactersIgnoringModifiers?.lowercased(), flags.contains(.shift)) {
        case ("c", false): copy(nil)
        case ("\r", false) where !hasMarkedText(): steer()
        case ("v", _): paste(from: .general)
        case ("x", false): cut(nil)
        case ("a", false): selectAll(nil)
        case ("z", false): undoManager?.undo()
        case ("z", true): undoManager?.redo()
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }
}

struct Composer: NSViewRepresentable {
    @Binding var text: String
    @Binding var height: Double
    var label: String
    var onSend: () -> Void
    var onEscape: () -> Void
    var onFocus: (Bool) -> Void
    var onSteer: (() -> Void)?
    var onPaste: ((Pasted) -> Bool)?

    static let tallest = 118.0

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let view = ComposerText(usingTextLayoutManager: false)
        view.delegate = context.coordinator
        view.focused = { [weak coordinator = context.coordinator] on in coordinator?.parent.onFocus(on) }
        view.steer = { [weak coordinator = context.coordinator] in coordinator.map { ($0.parent.onSteer ?? $0.parent.onSend)() } }
        if onPaste != nil { view.takes = { [weak coordinator = context.coordinator] in coordinator?.parent.onPaste?($0) ?? false } }
        view.isRichText = false
        view.allowsUndo = true
        view.drawsBackground = false
        view.font = .systemFont(ofSize: 13)
        view.textColor = NSColor.white.withAlphaComponent(0.92)
        view.insertionPointColor = .white
        view.textContainerInset = NSSize(width: 0, height: 2)
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        view.defaultParagraphStyle = style
        view.typingAttributes = [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.white.withAlphaComponent(0.92), .paragraphStyle: style]
        view.setAccessibilityLabel(label)
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false
        scroll.verticalScrollElasticity = .none
        scroll.documentView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let view = scroll.documentView as? ComposerText else { return }
        if view.string != text, !view.hasMarkedText() {
            view.string = text
            view.undoManager?.removeAllActions(withTarget: view)
        }
        DispatchQueue.main.async { context.coordinator.measure(view) }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: Composer
        init(_ parent: Composer) { self.parent = parent }

        func textDidChange(_ note: Notification) {
            guard let view = note.object as? ComposerText else { return }
            parent.text = view.string
            measure(view)
        }

        func measure(_ view: ComposerText) {
            guard let layout = view.layoutManager, let container = view.textContainer else { return }
            layout.ensureLayout(for: container)
            let used = max(layout.usedRect(for: container).height, 16) + 4
            let next = min(Composer.tallest, ceil(used))
            if abs(next - parent.height) > 0.5 { parent.height = next }
        }

        func textView(_ view: NSTextView, doCommandBy selector: Selector) -> Bool {
            if view.hasMarkedText() { return false }
            switch selector {
            case #selector(NSResponder.insertNewline(_:)) where NSApp.currentEvent?.modifierFlags.contains(.shift) != true:
                parent.onSend()
                return true
            case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertLineBreak(_:)), #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
                view.insertText("\n", replacementRange: view.selectedRange())
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                parent.onEscape()
                return true
            default:
                return false
            }
        }
    }
}
