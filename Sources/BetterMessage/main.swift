import AppKit

guard Bundle.main.bundleIdentifier != nil else {
    // Notifications and the saved login need a real app bundle.
    print("Run ./build.sh and open \"build/Better Message.app\" instead.")
    exit(1)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
