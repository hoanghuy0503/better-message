import Foundation

/// Notices when other programs use all processors, so that macOS gives no time to anything in the background.
@MainActor
final class BusyWatcher {
    private let watching: Task<Void, Never>

    /// Calls `onBusy` every few seconds for as long as this lasts.
    init(onBusy: @escaping @MainActor () -> Void) {
        watching = Task {
            while (try? await Task.sleep(for: .seconds(3))) != nil {
                if await Self.isBackgroundWaiting(), !Task.isCancelled { onBusy() }
            }
        }
    }

    deinit { watching.cancel() }

    /// Asks for a moment of time in the background, and tells whether it takes unusually long.
    private static func isBackgroundWaiting() async -> Bool {
        let request = Request()
        DispatchQueue.global(qos: .background).async { Task { @MainActor in request.isDone = true } }
        try? await Task.sleep(for: .milliseconds(250))
        return !request.isDone
    }

    @MainActor
    private final class Request { var isDone = false }
}
