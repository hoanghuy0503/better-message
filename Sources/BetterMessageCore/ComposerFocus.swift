/// Where typing on Facebook's page goes.
public enum TextFocus: String, Sendable {
    /// No text field has the focus.
    case nothing
    /// Into Facebook's message box, but the user did not choose it. Facebook moves the focus there by itself, for
    /// example when a chat opens.
    case unasked
    /// Into Facebook's message box, because the user clicked it.
    case messageBox
    /// Into another text field, or a dialog.
    case elsewhere
}

/// Decides whether the keyboard focus belongs to Facebook's page or to the private composer.
///
/// It belongs to the composer, so that nobody types in Facebook's own box by accident. There are two exceptions:
/// the user chose a text field on the page, or there are unread messages in the open chat. Facebook marks them as
/// read only while the page has the focus, so the page gets it for that long.
public struct ComposerFocus: Sendable {
    public enum Move: Sendable { case toComposer, toPage }

    /// What a key does in a text field.
    public enum Key: Sendable {
        /// Adds text. Without a text field it does nothing.
        case text
        /// Space, Enter or a deletion. Without a text field it can scroll the page or press a button.
        case editing
        /// Moves around, or is a command.
        case other
    }

    public private(set) var place = TextFocus.nothing
    /// The composer gets the focus as soon as the open chat is read.
    private var isOwed = false
    /// The page has already had the focus for the unread messages in the open chat.
    private var hasTried = false

    public init() {}

    public mutating func pageFocusChanged(to place: TextFocus) {
        self.place = place
        isOwed = place == .unasked
    }

    /// The composer has the focus now. A field that the user chose on the page before is no longer their choice.
    public mutating func composerGotFocus() {
        if place != .nothing { place = .unasked }
    }

    public mutating func chatChanged() {
        if place != .nothing { place = .unasked }
        hasTried = false
    }

    /// The page gets another chance to mark the open chat as read. Call when the user has come back to the window, or
    /// has sent a message.
    public mutating func allowReading() { hasTried = false }

    /// Whether a key press that arrives at the page belongs to the composer.
    public func takes(_ key: Key) -> Bool {
        switch place {
        case .nothing: key == .text
        case .unasked: key != .other
        case .messageBox, .elsewhere: false
        }
    }

    /// - Parameters:
    ///   - isUnread: whether the open chat has unread messages.
    ///   - isIdle: whether the composer has the focus, but the user is not writing.
    ///   - isWatching: whether the user is looking at the window right now.
    public mutating func nextMove(isUnread: Bool, isIdle: Bool, isWatching: Bool) -> Move? {
        if isUnread {
            guard isIdle, isWatching, !hasTried else { return nil }
            hasTried = true
            isOwed = true
            return .toPage
        }
        hasTried = false
        guard isOwed else { return nil }
        isOwed = false
        return .toComposer
    }
}
