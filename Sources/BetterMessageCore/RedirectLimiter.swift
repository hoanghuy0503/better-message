import Foundation

/// Keeps the app from chasing Facebook in circles when it insists on showing another page.
public struct RedirectLimiter: Sendable {
    static let limit = 3
    static let period: TimeInterval = 60

    private var redirects: [Date] = []

    public init() {}

    /// Returns whether to redirect now. After `limit` redirects within `period` the answer is no.
    public mutating func allowsRedirect(now: Date) -> Bool {
        redirects.removeAll { now.timeIntervalSince($0) >= Self.period }
        guard redirects.count < Self.limit else { return false }
        redirects.append(now)
        return true
    }
}
