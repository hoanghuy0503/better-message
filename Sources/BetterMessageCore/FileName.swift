import Foundation

/// Names for files saved from the page.
public enum FileName {
    /// macOS allows 255 bytes. The rest is room for a number and an ending.
    private static let maxBytes = 200

    /// The name itself, or the next free one: "photo.jpg", "photo 2.jpg", "photo 3.jpg"…
    public static func available(for name: String, isTaken: (String) -> Bool) -> String {
        guard isTaken(name) else { return name }
        let stem = (name as NSString).deletingPathExtension
        let ending = String(name.dropFirst(stem.count))
        var number = 2
        while isTaken("\(stem) \(number)\(ending)") { number += 1 }
        return "\(stem) \(number)\(ending)"
    }

    /// A name the page suggests, without folders, and without a leading dot, which would hide the file.
    public static func clean(_ suggestion: String) -> String {
        let text = PlainText.clean(suggestion, limit: 1000)
            .replacing(/[\/:]/, with: "-")
            .replacing(/^[.\s]+/, with: "")
        guard !text.isEmpty else { return "download" }
        var stem = (text as NSString).deletingPathExtension
        let ending = text.dropFirst(stem.count)
        guard ending.utf8.count < maxBytes else { return "download" }
        while stem.utf8.count + ending.utf8.count > maxBytes { stem.removeLast() }
        return stem + ending
    }
}
