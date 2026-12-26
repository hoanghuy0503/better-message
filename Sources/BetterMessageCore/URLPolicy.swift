import Foundation

/// Which addresses the app trusts. Pure functions, no WebKit.
public enum URLPolicy {
    public static let messagesURL = URL(string: "https://www.facebook.com/messages/")!

    /// True for `facebook.com` and its real subdomains only.
    ///
    /// The match is anchored on a dot, so `notfacebook.com` and `facebook.com.evil.com` fail.
    public static func isFacebookHost(_ host: String) -> Bool {
        let host = host.lowercased()
        return host == "facebook.com" || host.hasSuffix(".facebook.com")
    }

    /// Whether a script message may be processed at all.
    ///
    /// WebKit reports port 0 when a URL uses its scheme's default port.
    public static func acceptsScriptMessage(
        isMainFrame: Bool, scheme: String, host: String, port: Int
    ) -> Bool {
        isMainFrame && scheme == "https" && (port == 0 || port == 443) && isFacebookHost(host)
    }
}
