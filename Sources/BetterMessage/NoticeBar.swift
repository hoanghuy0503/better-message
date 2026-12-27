import AppKit

/// One line of text below the title bar, with a button if there is something to do about it.
@MainActor
final class NoticeBar: NSTitlebarAccessoryViewController {
    private let label = NSTextField(labelWithString: "")
    private let button = NSButton(title: "", target: nil, action: nil)
    private var action: () -> Void = {}
    private var timer: Task<Void, Never>?

    init() {
        super.init(nibName: nil, bundle: nil)
        layoutAttribute = .bottom
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        label.lineBreakMode = .byTruncatingMiddle
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        button.controlSize = .small
        button.target = self
        button.action = #selector(performAction)

        let row = NSStackView(views: [label, button])
        row.spacing = 12
        row.edgeInsets = NSEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        row.frame.size.height = 32
        view = row
    }

    /// - Parameter duration: how long the notice stays, or nil if it stays until the next one.
    func show(
        _ text: String, for duration: Duration? = .seconds(10),
        button title: String? = nil, action: @escaping () -> Void = {}
    ) {
        loadViewIfNeeded()
        label.stringValue = text
        label.toolTip = text
        button.isHidden = title == nil
        button.title = title ?? ""
        self.action = action
        isHidden = false

        timer?.cancel()
        timer = duration.map { duration in
            Task { [weak self] in
                try? await Task.sleep(for: duration)
                if !Task.isCancelled { self?.isHidden = true }
            }
        }
        NSAccessibility.post(
            element: NSApp as Any, notification: .announcementRequested,
            userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue]
        )
    }

    @objc private func performAction() {
        isHidden = true
        action()
    }
}
