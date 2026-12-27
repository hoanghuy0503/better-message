import Foundation
import Network

/// Tells when it is worth trying to reach Facebook again: whenever the network comes back or changes,
/// and once a minute in case that was not enough. Sends nothing itself.
@MainActor
final class ConnectionWatcher {
    private let monitor = NWPathMonitor()
    private let timer: Timer

    init(onChance: @escaping @MainActor () -> Void) {
        timer = .scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            MainActor.assumeIsolated { onChance() }
        }
        monitor.pathUpdateHandler = { path in
            guard path.status == .satisfied else { return }
            MainActor.assumeIsolated { onChance() }
        }
        monitor.start(queue: .main)
    }

    func stop() {
        monitor.cancel()
        timer.invalidate()
    }
}
