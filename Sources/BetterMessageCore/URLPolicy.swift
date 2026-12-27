import Foundation

/// Which addresses the app trusts, and which of them belong in its window. Pure functions, no WebKit.
public enum URLPolicy {
    public static let messagesURL = URL(string: "https://www.facebook.com/messages/")!

    // MARK: Trust

    /// True for `facebook.com` and its real subdomains only.
    ///
    /// The match is anchored on a dot, so `notfacebook.com` and `facebook.com.evil.com` fail.
    public static func isFacebookHost(_ host: String) -> Bool { isHost(host, in: ["facebook.com"]) }

    /// Whether an address is on the servers where Facebook keeps its pages and the files in chats.
    public static func isFacebookFile(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https"
            && isHost(url.host(percentEncoded: true) ?? "", in: ["facebook.com", "fbcdn.net", "fbsbx.com"])
    }

    /// Whether a script message may be processed at all.
    ///
    /// WebKit reports port 0 when a URL uses its scheme's default port.
    public static func acceptsScriptMessage(
        isMainFrame: Bool, scheme: String, host: String, port: Int
    ) -> Bool {
        isMainFrame && scheme == "https" && (port == 0 || port == 443) && isFacebookHost(host)
    }

    // MARK: Kinds of Facebook pages

    // Each path stands for itself and everything below it. The injected scripts are given these
    // lists too, so the app and the page always agree.

    /// Chats, message folders, and the viewer for photos and videos in a chat.
    public static let messagePaths = ["/messages"] + viewerPaths
    private static let viewerPaths = ["/messenger_media"]

    /// The news feed. When nobody is logged in, Facebook shows its login form at these addresses.
    public static let feedPaths = ["/", "/home.php"]

    /// Login, two-factor codes, checkpoints, account recovery and consent questions. Only needed for
    /// links on a message page, for example "Log in" after a session has expired.
    public static let accountPaths = [
        "/login", "/login.php", "/logout.php", "/checkpoint", "/two_step_verification", "/two_factor",
        "/auth_platform", "/recover", "/privacy/consent", "/cookie/consent",
    ]

    public static func isMessagesPage(_ url: URL) -> Bool {
        isFacebookPage(url) && isPath(of: url, in: messagePaths)
    }

    /// The viewer for photos and videos opens above a chat. Loaded as a page of its own, for example
    /// when the user reloads, it has no button to close it.
    public static func isMediaViewer(_ url: URL) -> Bool {
        isFacebookPage(url) && isPath(of: url, in: viewerPaths)
    }

    // MARK: Where an address opens

    public enum Destination: Equatable, Sendable {
        /// In the app's window.
        case app(URL)
        /// In the default browser, or the default mail app.
        case browser(URL)
        case nowhere
    }

    /// Decides where an address opens.
    ///
    /// - Parameter isLink: whether the user chose a link on a message page, or the address asks for
    ///   a new window. If not, Facebook is moving its own page, perhaps through the steps of a
    ///   login. The app does not know every step, so it lets Facebook go to any of its own pages.
    public static func destination(of url: URL, isLink: Bool) -> Destination {
        let url = unwrapped(url)
        if isFacebookPage(url) {
            let staysInApp = !isLink || isPath(of: url, in: messagePaths) || isPath(of: url, in: accountPaths)
            return staysInApp ? .app(url) : .browser(url)
        }
        // Nothing else may leave the app: other schemes can start other programs.
        return ["https", "http", "mailto"].contains(url.scheme?.lowercased()) ? .browser(url) : .nowhere
    }

    /// The real target of a link through Facebook's redirect page, `l.facebook.com/l.php?u=…`.
    static func unwrapped(_ url: URL) -> URL {
        guard isFacebookPage(url), url.path() == "/l.php",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let target = items.first(where: { $0.name == "u" })?.value.flatMap(URL.init(string:)),
              ["https", "http"].contains(target.scheme?.lowercased()), target.host()?.isEmpty == false
        else { return url }
        // The target can be a wrapped link again. It is always shorter, so this ends.
        return unwrapped(target)
    }

    private static func isHost(_ host: String, in domains: [String]) -> Bool {
        let host = host.lowercased()
        return domains.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private static func isFacebookPage(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && isFacebookHost(url.host(percentEncoded: true) ?? "")
    }

    private static func isPath(of url: URL, in paths: [String]) -> Bool {
        let path = url.path(percentEncoded: true)
        return paths.contains { path == $0 || path.hasPrefix($0 + "/") }
    }
}
