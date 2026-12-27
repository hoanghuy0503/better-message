import AppKit
import BetterMessageCore
import FacebookPage

/// A field below the page that keeps a message to itself until the user presses Enter. Only then does Facebook learn
/// that something was written. It shows when there is no other way to hide typing, see `ChatPage.revealsTyping`.
@MainActor
final class PrivateComposer: NSView, NSTextViewDelegate {
    let field = MessageField(usingTextLayoutManager: false)
    private let page: ChatPage
    private var drafts = Drafts()
    private var focus = ComposerFocus()
    private var openedAt = ContinuousClock.now
    /// The app cannot see whether a chat outside of the main list is unread. Facebook gets this long to mark it as read.
    private static let readingTime: Duration = .seconds(2)
    private var problem: SendProblem?
    private var isSending = false
    private var isOn = false
    /// Whether the user has changed the text since it was put into the field.
    private var hasWritten = false
    /// Facebook's page has undo steps too. They must not mix.
    private let undo = UndoManager()

    let hint = NSTextField(labelWithString: "")
    private let scroll = NSScrollView()
    private lazy var fieldHeight = scroll.heightAnchor.constraint(equalToConstant: 0)
    private static let maxFieldHeight: CGFloat = 160

    init(page: ChatPage) {
        self.page = page
        super.init(frame: .zero)
        isHidden = true
        setUpField()
        addViews()
        updateHint()

        page.onKeyDown = { [weak self] in self?.takeOver($0) ?? false }
        page.onTextFocus = { [weak self] in self?.pageFocusChanged(to: $0) }
        page.onReadingChange = { [weak self] in self?.moveFocus() }
        page.onLeavingMessages = { [weak self] in
            self?.drafts.removeAll()
            self?.showDraft()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Shows the draft of the open chat. Call when another chat may have opened, or with a new value for `isOn`.
    func update(isOn: Bool) {
        if drafts.thread?.path != page.openThread?.path {
            saveDraft()
            drafts.open(page.openThread)
            focus.chatChanged()
            problem = nil
            showDraft()
            openedAt = .now
            Task { [weak self] in
                try? await Task.sleep(for: Self.readingTime)
                self?.moveFocus()
            }
        }
        let isNew = isOn && !self.isOn
        self.isOn = isOn
        let isShown = isOn && drafts.thread != nil
        if !isShown, window?.firstResponder === field { (window as? MainWindow)?.giveFocusToPage() }
        isHidden = !isShown
        if isShown, isNew { window?.makeFirstResponder(field) }
    }

    // MARK: Writing

    private func showDraft() {
        if field.string != drafts.text {
            field.inputContext?.discardMarkedText()
            field.string = drafts.text
        }
        // Undo must not bring back what was written to someone else.
        undo.removeAllActions()
        hasWritten = false
        contentsChanged()
    }

    /// The field says nothing about a word that an input method is still putting together.
    private func saveDraft() { drafts.text = field.string }

    func textDidChange(_ notification: Notification) {
        saveDraft()
        hasWritten = true
        if field.string.isEmpty { problem = nil }
        contentsChanged()
    }

    private func contentsChanged() {
        updateHint()
        field.needsDisplay = true
        needsLayout = true
    }

    func undoManager(for view: NSTextView) -> UndoManager? { undo }

    // MARK: Sending

    private func submit() {
        problem = nil
        saveDraft()
        drafts.submit()
        showDraft()
        guard !isSending else { return }
        isSending = true
        Task {
            while let message = drafts.nextMessage {
                let problem = await page.send(message)
                saveDraft()
                drafts.finish(message, isSent: problem == nil)
                if let problem { report(problem, with: message) }
            }
            isSending = false
            letFacebookRead()
        }
    }

    private func report(_ problem: SendProblem, with message: OutgoingMessage) {
        // Whatever it was, the user now has to go back to the other chat to find the text.
        let isElsewhere = message.thread.path != drafts.thread?.path
        self.problem = isElsewhere && problem != .unknown ? .chatChanged : problem
        // The text is a draft again.
        showDraft()
        NSAccessibility.post(
            element: NSApp as Any, notification: .announcementRequested,
            userInfo: [.announcement: hint.stringValue, .priority: NSAccessibilityPriorityLevel.high.rawValue]
        )
    }

    /// The field only takes text. Facebook's own box keeps the picture or file until the next message is sent.
    private func pasteFile() {
        guard let thread = drafts.thread else { return }
        Task {
            problem = await page.pasteFile(into: thread)
            updateHint()
        }
    }

    // MARK: Keyboard focus

    private func pageFocusChanged(to place: TextFocus) {
        focus.pageFocusChanged(to: place)
        updateHint()
        moveFocus()
    }

    /// Call when the user has come back to the window. There may be new messages in the open chat.
    func letFacebookRead() {
        focus.allowReading()
        moveFocus()
    }

    /// See `ComposerFocus`.
    private func moveFocus() {
        guard !isHidden, let window = window as? MainWindow else { return }
        let isIdle = window.firstResponder === field && (field.string.isEmpty || !hasWritten)
        let isUnread = page.isOpenChatUnread ?? (.now < openedAt + Self.readingTime)
        switch focus.nextMove(isUnread: isUnread, isIdle: isIdle, isWatching: window.isInUse) {
        case .toComposer: window.makeFirstResponder(field)
        case .toPage: window.giveFocusToPage()
        case nil: break
        }
    }

    /// Someone who types while the page has the focus wants to write a message.
    private func takeOver(_ event: NSEvent) -> Bool {
        guard !isHidden, focus.takes(event.key) else { return false }
        window?.makeFirstResponder(field)
        // The others would have done something else on the page, so they only move the focus. Pasting is up to the menu.
        if event.key == .text, !event.isPaste { field.keyDown(with: event) }
        return true
    }

    // MARK: Look

    private func updateHint() {
        let isInFacebooksBox = focus.place == .messageBox
        hint.stringValue = switch problem {
        case .chatChanged: localized("Not sent, because another chat opened. Your text is still in the chat you wrote it for.")
        case .noMessageBox: localized("Not sent. The message box of this chat could not be found. Try again in a moment.")
        case .occupied: localized("Not sent. There is already something in Facebook's own box. Send or delete that first.")
        case .refused: localized("Not sent. Facebook's own box did not take the text. Try again.")
        case .unknown: localized("The page went away while sending. Check the chat before you send this again.")
        case nil where isInFacebooksBox: localized("You are in Facebook's own box. Others can see when you type there.")
        case nil: localized("Facebook has changed its page. Others can see when you type in its own box above, but not here.")
        }
        hint.textColor = problem != nil ? .systemRed : isInFacebooksBox ? .systemOrange : .secondaryLabelColor
        hint.toolTip = hint.stringValue
    }

    private func setUpField() {
        field.delegate = self
        field.onSubmit = { [weak self] in self?.submit() }
        field.onPasteFile = { [weak self] in self?.pasteFile() }
        field.onFocus = { [weak self] in
            self?.focus.composerGotFocus()
            self?.page.userLeftMessageBox()
            self?.updateHint()
        }
        field.isOwnKeyPress = { [page] in page.isOwnKeyPress($0) }
        field.placeholder = localized("Private message")
        field.setAccessibilityLabel(field.placeholder)

        // The message is sent the way it was written.
        field.isRichText = false
        field.isAutomaticQuoteSubstitutionEnabled = false
        field.isAutomaticDashSubstitutionEnabled = false
        field.inlinePredictionType = .no

        field.allowsUndo = true
        field.font = .systemFont(ofSize: 14)
        field.drawsBackground = false
        field.textContainerInset = NSSize(width: 8, height: 7)
        field.autoresizingMask = .width
        field.isVerticallyResizable = true
        field.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
    }

    private func addViews() {
        scroll.documentView = field
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        // Stay clear of the round corners.
        scroll.scrollerInsets = NSEdgeInsets(top: 9, left: 0, bottom: 9, right: 3)
        scroll.drawsBackground = false
        let frame = NSBox()
        frame.boxType = .custom
        frame.cornerRadius = 16
        frame.borderColor = .separatorColor
        frame.fillColor = .textBackgroundColor
        frame.contentViewMargins = .zero
        frame.contentView = scroll
        let line = NSBox()
        line.boxType = .separator
        hint.font = .systemFont(ofSize: 11)
        hint.lineBreakMode = .byTruncatingTail
        hint.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        for view in [line, frame, hint] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            line.topAnchor.constraint(equalTo: topAnchor),
            line.leadingAnchor.constraint(equalTo: leadingAnchor),
            line.trailingAnchor.constraint(equalTo: trailingAnchor),
            frame.topAnchor.constraint(equalTo: topAnchor, constant: 9),
            frame.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            frame.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            fieldHeight,
            hint.topAnchor.constraint(equalTo: frame.bottomAnchor, constant: 5),
            hint.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 28),
            hint.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -28),
            hint.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
        ])
    }

    /// The field grows with its text.
    override func layout() {
        super.layout()
        guard let manager = field.layoutManager, let container = field.textContainer else { return }
        manager.ensureLayout(for: container)
        let height = manager.usedRect(for: container).height + 2 * field.textContainerInset.height
        fieldHeight.constant = min(height.rounded(.up), Self.maxFieldHeight)
    }
}

private extension NSEvent {
    var isPaste: Bool { modifierFlags.contains(.command) && characters?.lowercased() == "v" }

    var key: ComposerFocus.Key {
        if isPaste { return .text }
        guard modifierFlags.isDisjoint(with: [.command, .control]) else { return .other }
        // An accent that waits for its letter has no characters yet.
        guard let character = characters?.unicodeScalars.first else { return .text }
        // Backspace is "delete" in Unicode. The other deletion key has only a code of Apple's own.
        if isEnter || ["\u{7f}", "\u{f728}"].contains(character) { return .editing }
        return switch character.properties.generalCategory {
        case .spaceSeparator: .editing
        // Escape and Tab, then arrows and other function keys.
        case .control, .privateUse: .other
        default: .text
        }
    }
}
