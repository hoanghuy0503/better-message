import AppKit
@testable import BetterMessage

/// The app's window. It behaves as if the user was working in it, without taking the keyboard from anyone.
final class TestWindow: MainWindow {
    var isInFront = false {
        didSet {
            let change = isInFront ? NSWindow.didBecomeKeyNotification : NSWindow.didResignKeyNotification
            NotificationCenter.default.post(name: change, object: self)
        }
    }
    var isVisibleToUser = true {
        didSet { NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: self) }
    }
    override var isKeyWindow: Bool { isInFront }
    override var isMainWindow: Bool { isInFront }
    override var isInUse: Bool { isInFront && isVisibleToUser }
    override var occlusionState: NSWindow.OcclusionState { isVisibleToUser ? .visible : [] }
    /// The frame of this window does not belong in anyone's settings.
    override func setFrameAutosaveName(_ name: NSWindow.FrameAutosaveName) -> Bool { false }
    /// Nothing appears in front of what the user is doing.
    override func makeKeyAndOrderFront(_ sender: Any?) { orderBack(sender) }
}
