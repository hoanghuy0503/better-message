import AppKit

/// Covers the page while there is none, and says why.
@MainActor
final class ProblemView: NSView {
    var onRetry: () -> Void = {}

    private let title = NSTextField(labelWithString: "")
    private let text = NSTextField(wrappingLabelWithString: "")
    private let button = NSButton(title: localized("Try Again"), target: nil, action: nil)
    private let progress = NSProgressIndicator()

    init() {
        super.init(frame: .zero)
        isHidden = true

        title.font = .systemFont(ofSize: 20, weight: .semibold)
        text.alignment = .center
        text.textColor = .secondaryLabelColor
        text.widthAnchor.constraint(lessThanOrEqualToConstant: 440).isActive = true
        button.target = self
        button.action = #selector(retry)
        button.controlSize = .large
        button.keyEquivalent = "\r"
        progress.style = .spinning
        progress.controlSize = .small
        progress.isDisplayedWhenStopped = false

        let column = NSStackView(views: [title, text, button, progress])
        column.orientation = .vertical
        column.spacing = 12
        column.setCustomSpacing(20, after: text)
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.centerXAnchor.constraint(equalTo: centerXAnchor),
            column.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        dirtyRect.fill()
    }

    func show(_ title: String, _ text: String) {
        self.title.stringValue = title
        self.text.stringValue = text
        button.isEnabled = true
        progress.stopAnimation(nil)
        isHidden = false
    }

    @objc private func retry() {
        button.isEnabled = false
        progress.startAnimation(nil)
        onRetry()
    }
}
