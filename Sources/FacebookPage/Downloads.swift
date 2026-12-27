import BetterMessageCore
import WebKit

public enum DownloadEvent {
    case started(name: String)
    case saved(URL)
    case failed(name: String, any Error)
}

/// Saves files from the page to the Downloads folder.
///
/// A file is written to a private folder first and moved once it is complete. Nothing unfinished
/// ends up in the Downloads folder, and no file there is ever replaced.
@MainActor
final class Downloads: NSObject {
    var onEvent: (DownloadEvent) -> Void = { _ in }

    private let folder: URL
    private let unfinished: URL
    private var files: [ObjectIdentifier: URL] = [:]

    /// - Parameter unfinished: a folder only used by this object. It is emptied right away, because
    ///   files remain there if the app is quit during a download.
    init(folder: URL, unfinished: URL) {
        self.folder = folder
        self.unfinished = unfinished
        super.init()
        try? FileManager.default.removeItem(at: unfinished)
    }

    func add(_ download: WKDownload) { download.delegate = self }

    /// Moves a complete file to the Downloads folder and returns its new address.
    private func save(_ file: URL) throws -> URL {
        // macOS checks files from the internet before it opens them for the first time.
        var file = file, values = URLResourceValues()
        values.quarantineProperties = [
            kLSQuarantineTypeKey as String: kLSQuarantineTypeWebDownload as String,
            kLSQuarantineAgentNameKey as String: "Better Message",
        ]
        try file.setResourceValues(values)

        let name = FileName.available(for: file.lastPathComponent) {
            FileManager.default.fileExists(atPath: folder.appending(path: $0).path(percentEncoded: false))
        }
        let target = folder.appending(path: name)
        try FileManager.default.moveItem(at: file, to: target)
        return target
    }

    private func name(of download: WKDownload) -> String {
        FileName.clean(download.originalRequest?.url?.lastPathComponent ?? "")
    }
}

extension Downloads: WKDownloadDelegate {
    func download(
        _ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String
    ) async -> URL? {
        let name = FileName.clean(suggestedFilename)
        let folder = unfinished.appending(path: UUID().uuidString)
        do {
            // Addresses of files expire. What comes back then is not the file.
            if let status = (response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(status) {
                throw URLError(.badServerResponse)
            }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            onEvent(.failed(name: name, error))
            return nil
        }
        let file = folder.appending(path: name)
        files[ObjectIdentifier(download)] = file
        onEvent(.started(name: name))
        return file
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let file = files.removeValue(forKey: ObjectIdentifier(download)) else { return }
        do {
            onEvent(.saved(try save(file)))
        } catch {
            onEvent(.failed(name: file.lastPathComponent, error))
        }
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }

    func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) {
        let file = files.removeValue(forKey: ObjectIdentifier(download))
        onEvent(.failed(name: file?.lastPathComponent ?? name(of: download), error))
        if let file { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    }
}
