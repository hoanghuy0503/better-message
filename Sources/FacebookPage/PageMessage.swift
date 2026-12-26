import BetterMessageCore
import Foundation

/// A message from the injected scripts, checked field by field.
///
/// The page is not trusted. Anything malformed is dropped, text is cleaned and shortened, and chat
/// addresses only survive as a validated `ChatThread`.
enum PageMessage: Equatable {
    /// `isAtTop` is false if the most recent chats may be missing.
    case chatList([ChatRow], isAtTop: Bool)
    case notification(PageNotification)
    /// The news feed is showing.
    case feed
    /// The user clicked a link that leads away from the messages page.
    case link(URL)

    private static let maxRows = 200
    private static let maxName = 100
    private static let maxText = 300
    private static let maxAddress = 8192

    init?(body: Any) {
        guard let body = body as? [String: Any] else { return nil }
        switch body["kind"] as? String {
        case "chatList":
            guard let rows = body["rows"] as? [[String: Any]], rows.count <= Self.maxRows,
                  let isAtTop = body["isAtTop"] as? Bool else { return nil }
            self = .chatList(rows.compactMap(Self.row), isAtTop: isAtTop)
        case "notification":
            guard let id = body["id"] as? Int, let title = body["title"] as? String else { return nil }
            self = .notification(PageNotification(
                id: id,
                title: Self.clean(title, limit: Self.maxName),
                body: Self.clean(body["body"] as? String ?? "", limit: Self.maxText),
                thread: (body["path"] as? String).flatMap(ChatThread.init(path:))
            ))
        case "feed":
            self = .feed
        case "link":
            guard let address = body["url"] as? String, address.utf8.count <= Self.maxAddress,
                  let url = URL(string: address) else { return nil }
            self = .link(url)
        default:
            return nil
        }
    }

    private static func row(_ fields: [String: Any]) -> ChatRow? {
        guard let thread = (fields["path"] as? String).flatMap(ChatThread.init(path:)),
              let isUnread = fields["unread"] as? Bool,
              let key = fields["key"] as? String, key.utf8.count <= 32
        else { return nil }
        return ChatRow(
            thread: thread,
            isUnread: isUnread,
            isMuted: fields["muted"] as? Bool ?? false,
            isOwnMessage: fields["own"] as? Bool ?? false,
            textKey: key,
            name: clean(fields["name"] as? String ?? "", limit: maxName),
            preview: clean(fields["preview"] as? String ?? "", limit: maxText),
            ageInMinutes: (fields["age"] as? Int).flatMap { $0 >= 0 ? $0 : nil }
        )
    }

    /// One line, no control or text-direction characters that could disguise a notification.
    private static func clean(_ text: String, limit: Int) -> String {
        let disguising = CharacterSet(charactersIn: "\u{202A}"..."\u{202E}")
            .union(CharacterSet(charactersIn: "\u{2066}"..."\u{2069}"))
        let words = text
            .components(separatedBy: .whitespacesAndNewlines.union(.controlCharacters.subtracting(.formatCharacters)))
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return String(String.UnicodeScalarView(words.unicodeScalars.filter { !disguising.contains($0) }).prefix(limit))
    }
}

private extension CharacterSet {
    /// Joiners that emoji and some scripts need. They are "control characters" to Foundation.
    static let formatCharacters = CharacterSet(charactersIn: "\u{200B}"..."\u{200F}")
        .union(CharacterSet(charactersIn: "\u{202A}"..."\u{202E}"))
        .union(CharacterSet(charactersIn: "\u{2060}"..."\u{2069}"))
        .union(CharacterSet(charactersIn: "\u{E0020}"..."\u{E007F}"))
}
