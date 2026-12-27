import AppKit

/// The text field of the private composer. Enter submits the text, Shift+Enter starts a new line.
@MainActor
final class MessageField: NSTextView {
    var onSubmit: () -> Void = {}
    var onFocus: () -> Void = {}
    /// The user pastes a picture or a file.
    var onPasteFile: () -> Void = {}
    /// Whether a key press came from the app itself.
    var isOwnKeyPress: (NSEvent) -> Bool = { _ in false }
    var placeholder = ""
    /// A variable for the sake of the tests, which leave the user's clipboard alone.
    var clipboard = NSPasteboard.general

    /// Set while Enter confirms a word that an input method is putting together, such as a Vietnamese one.
    private var isConfirmingWord = false

    override func keyDown(with event: NSEvent) {
        guard !isOwnKeyPress(event) else { return }
        let submits = event.isEnter && event.modifierFlags.isDisjoint(with: [.shift, .option, .control, .command])
        if hasMarkedText() || !event.isEnter {
            isConfirmingWord = submits
            super.keyDown(with: event)
            isConfirmingWord = false
        } else if submits {
            onSubmit()
        } else {
            insertText("\n", replacementRange: selectedRange())
        }
    }

    /// Input methods pass Enter on after they have used it. It must not have a second effect.
    override func insertNewline(_ sender: Any?) {
        if !isConfirmingWord { super.insertNewline(sender) }
    }

    // Tab leaves the field, as it does on the page.
    override func insertTab(_ sender: Any?) { window?.selectNextKeyView(sender) }
    override func insertBacktab(_ sender: Any?) { window?.selectPreviousKeyView(sender) }

    override func becomeFirstResponder() -> Bool {
        let hasFocus = super.becomeFirstResponder()
        if hasFocus { onFocus() }
        return hasFocus
    }

    // MARK: Contents

    /// A dropped file would leave its path in the message.
    override var acceptableDragTypes: [NSPasteboard.PasteboardType] { [.string] }

    override func paste(_ sender: Any?) {
        clipboard.holdsFile ? onPasteFile() : super.paste(sender)
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        item.action == #selector(paste) && clipboard.holdsFile || super.validateUserInterfaceItem(item)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty else { return }
        let start = NSPoint(x: textContainerOrigin.x + textContainer!.lineFragmentPadding, y: textContainerOrigin.y)
        placeholder.draw(at: start, withAttributes: [.font: font!, .foregroundColor: NSColor.placeholderTextColor])
    }
}

extension NSPasteboard {
    /// Whether this is a file or a picture, and not text. Programs often offer both: a file comes with its name, a
    /// picture from a web page with its address. Cells from a table are text, although they come with a picture.
    var holdsFile: Bool {
        let types = types ?? []
        let hasPicture = types.contains(.png) || types.contains(.tiff)
        return types.contains(.fileURL) || hasPicture && (!types.contains(.string) || types.contains(.URL))
    }
}

extension NSEvent {
    /// Enter, on the letters or on the number pad.
    var isEnter: Bool { ["\r", "\u{3}"].contains(charactersIgnoringModifiers) }
}
