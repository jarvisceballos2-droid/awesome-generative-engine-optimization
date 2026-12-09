import Foundation

enum AIDeadline {
    /// Runs `operation`, cancelling it and throwing `AIFailure.timedOut` after `seconds`. Cancelling the calling task
    /// cancels the operation (it then throws `CancellationError` or `AIFailure.cancelled`).
    static func run<T: Sendable>(seconds: Double, _ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        let limit = nanoseconds(seconds)
        return try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }
            group.addTask {
                try await Task.sleep(nanoseconds: limit)
                throw AIFailure.timedOut
            }
            // Whichever finishes first decides; the other one is cancelled (URLSession stops with its task).
            defer { group.cancelAll() }
            guard let first = try await group.next() else {
                throw AIFailure.timedOut
            }
            return first
        }
    }

    private static func nanoseconds(_ seconds: Double) -> UInt64 {
        guard seconds.isFinite, seconds > 0 else { return 0 }
        return UInt64(min(seconds, 86_400) * 1_000_000_000)
    }
}
