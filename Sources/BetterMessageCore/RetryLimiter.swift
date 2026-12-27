import Foundation

/// Keeps the app from doing the same thing over and over: chasing Facebook in circles when it insists on
/// another page, or reloading a page that crashes every time.
public struct RetryLimiter: Sendable {
    static let limit = 3
    static let period: TimeInterval = 60

    private var attempts: [Date] = []

    public init() {}

    /// Returns whether to try now. After `limit` attempts within `period` the answer is no.
    public mutating func allowsAttempt(now: Date) -> Bool {
        attempts.removeAll { now.timeIntervalSince($0) >= Self.period }
        guard attempts.count < Self.limit else { return false }
        attempts.append(now)
        return true
    }
}
