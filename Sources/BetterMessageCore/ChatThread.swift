import Foundation

/// A conversation, identified by the id in its `/messages/t/<id>/` address.
///
/// The only way to make one is through validation, and `url` is rebuilt from constants. Text that
/// came from the page can therefore never send the app to an address of the page's choosing.
public struct ChatThread: Hashable, Sendable {
    public let id: String
    /// End-to-end encrypted chats live under `/messages/e2ee/t/<id>/`.
    public let isEncrypted: Bool
    /// Chats that are not in the main list have their folder in the address: `/messages/marketplace/t/<id>/`.
    public let folder: String?

    private static let folders: Set = [
        "archived", "filtered", "groups", "marketplace", "people", "requests", "restricted", "search",
    ]

    public var path: String { "/messages/\(isEncrypted ? "e2ee/" : "")\(folder.map { $0 + "/" } ?? "")t/\(id)/" }
    public var url: URL { URL(string: "https://www.facebook.com\(path)")! }

    /// Parses an exact chat path. Anything before, after or between the expected parts is rejected.
    public init?(path: String) {
        var parts = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.first == "" else { return nil }
        parts.removeFirst()
        if parts.last == "" { parts.removeLast() }

        guard parts.first == "messages" else { return nil }
        parts.removeFirst()
        let isEncrypted = parts.first == "e2ee"
        if isEncrypted { parts.removeFirst() }
        let folder = parts.first.flatMap { Self.folders.contains($0) ? $0 : nil }
        if folder != nil { parts.removeFirst() }

        guard parts.count == 2, parts[0] == "t", Self.isValidID(parts[1]) else { return nil }
        self.id = parts[1]
        self.isEncrypted = isEncrypted
        self.folder = folder
    }

    public init?(url: URL) {
        guard url.scheme?.lowercased() == "https",
              let host = url.host(percentEncoded: true), URLPolicy.isFacebookHost(host)
        else { return nil }
        self.init(path: url.path(percentEncoded: true))
    }

    /// Two addresses for the same conversation are the same conversation.
    public static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    public func hash(into hasher: inout Hasher) { hasher.combine(id) }

    /// Numeric ids and usernames: ASCII letters, digits, `.`, `_` and `-`.
    private static func isValidID(_ id: String) -> Bool {
        (1...128).contains(id.utf8.count) && id != "." && id != ".." && id.utf8.allSatisfy {
            switch $0 {
            case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
                 UInt8(ascii: "0")...UInt8(ascii: "9"),
                 UInt8(ascii: "."), UInt8(ascii: "_"), UInt8(ascii: "-"):
                true
            default: false
            }
        }
    }
}
