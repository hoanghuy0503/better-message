import Foundation

/// Text from the page, made safe to show outside of it.
public enum PlainText {
    /// One line, no control or text-direction characters that could disguise a sender or a file.
    public static func clean(_ text: String, limit: Int) -> String {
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
