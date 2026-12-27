import AppKit

@MainActor
enum MainMenu {
    static func make(for app: AppDelegate) -> NSMenu {
        let services = NSMenu()
        NSApp.servicesMenu = services

        let window = menu("Window", [
            item("Minimize", #selector(NSWindow.performMiniaturize), "m"),
            item("Zoom", #selector(NSWindow.performZoom)),
            .separator(),
            item("Bring All to Front", #selector(NSApplication.arrangeInFront)),
        ])
        NSApp.windowsMenu = window.submenu

        // On many keyboards "+" needs the Shift key. Browsers accept Cmd+= as well.
        let zoomInWithoutShift = item("Zoom In", #selector(AppDelegate.zoomIn), "=", target: app)
        zoomInWithoutShift.isHidden = true
        zoomInWithoutShift.allowsKeyEquivalentWhenHidden = true

        let main = NSMenu()
        main.items = [
            menu("Better Message", [
                item("About Better Message", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
                .separator(),
                item("Hide Message Previews", #selector(AppDelegate.toggleMessagePreviews), target: app),
                item("Hide Typing Indicator", #selector(AppDelegate.toggleTypingIndicator), target: app),
                item("Active Status…", #selector(AppDelegate.explainActiveStatus), target: app),
                item("Send Test Notification", #selector(AppDelegate.sendTestNotification), target: app),
                item("Open at Login", #selector(AppDelegate.toggleOpenAtLogin), target: app),
                .separator(),
                menu("Services", services),
                .separator(),
                item("Hide Better Message", #selector(NSApplication.hide), "h"),
                item("Hide Others", #selector(NSApplication.hideOtherApplications), "h", [.command, .option]),
                item("Show All", #selector(NSApplication.unhideAllApplications)),
                .separator(),
                item("Quit Better Message", #selector(NSApplication.terminate), "q"),
            ]),
            menu("File", [
                item("Call in Browser", #selector(AppDelegate.callInBrowser), "c", [.command, .shift], target: app),
                .separator(),
                item("Close Window", #selector(NSWindow.performClose), "w"),
            ]),
            menu("Edit", [
                item("Undo", Selector(("undo:")), "z"),
                item("Redo", Selector(("redo:")), "z", [.command, .shift]),
                .separator(),
                item("Cut", #selector(NSText.cut), "x"),
                item("Copy", #selector(NSText.copy(_:)), "c"),
                item("Paste", #selector(NSText.paste), "v"),
                item("Paste and Match Style", #selector(NSTextView.pasteAsPlainText), "v", [.command, .option, .shift]),
                item("Delete", #selector(NSText.delete)),
                item("Select All", #selector(NSText.selectAll), "a"),
            ]),
            menu("View", [
                item("Reload", #selector(AppDelegate.reload), "r", target: app),
                item("Go to Messages", #selector(AppDelegate.goToMessages), target: app),
                .separator(),
                item("Actual Size", #selector(AppDelegate.resetZoom), "0", target: app),
                item("Zoom In", #selector(AppDelegate.zoomIn), "+", target: app),
                zoomInWithoutShift,
                item("Zoom Out", #selector(AppDelegate.zoomOut), "-", target: app),
                .separator(),
                item("Show Facebook's Top Bar", #selector(AppDelegate.toggleTopBar), target: app),
                item("Allow Web Inspector Until Quit", #selector(AppDelegate.toggleWebInspector), target: app),
                .separator(),
                item("Enter Full Screen", #selector(NSWindow.toggleFullScreen), "f", [.command, .control]),
            ]),
            window,
        ]
        return main
    }

    private static func item(
        _ title: String, _ action: Selector, _ key: String = "",
        _ modifiers: NSEvent.ModifierFlags = .command, target: AnyObject? = nil
    ) -> NSMenuItem {
        let item = NSMenuItem(title: localized(title), action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = target
        return item
    }

    private static func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let submenu = NSMenu()
        submenu.items = items
        return menu(title, submenu)
    }

    private static func menu(_ title: String, _ submenu: NSMenu) -> NSMenuItem {
        submenu.title = localized(title)
        let item = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }
}
