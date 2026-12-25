import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Every AI error in plain words (KB-22). Raw server text is never shown.
enum AIFailure: Error, Equatable, Sendable {
    /// No key for any provider (also `DemoAIError.needsKey`, `GeminiError.missingAPIKey`, `ClaudeError.missingAPIKey`).
    case noKey
    /// 401, 403, or a 400 whose message says the key is invalid.
    case keyRejected
    /// 429 for today's quota: the message mentions "per day", "PerDay" or "daily", or (Gemini) an
    /// `error.details[].violations[].quotaId` contains "PerDay".
    case quotaUsedUp
    /// Any other 429.
    case rateLimited
    /// URLError notConnectedToInternet, networkConnectionLost, cannotFindHost, cannotConnectToHost, dnsLookupFailed,
    /// dataNotAllowed, internationalRoamingOff, secureConnectionFailed.
    case offline
    /// URLError.timedOut, or an `AIDeadline` that ran out.
    case timedOut
    /// 500–599 and 529.
    case busy
    /// truncated, empty or undecodable answers, DecodingError.
    case unreadable
    /// The provider declined (GeminiError.blocked, ClaudeError.refused).
    case declined
    /// CancellationError, URLError.cancelled.
    case cancelled
    /// Anything else; the text is already a plain sentence written by the app.
    case other(String)

    /// The sentence for an error the app cannot name.
    private static let fallbackText = "Something went wrong talking to the AI. Try again."

    /// Maps any error into a case, matching in this order: `AIFailure` (itself), `CancellationError`, `DemoAIError`,
    /// `GeminiError`, `ClaudeError`, `URLError`, `DecodingError`; anything else →
    /// `.other("Something went wrong talking to the AI. Try again.")`. Never uses `localizedDescription`.
    init(_ error: Error) {
        if let failure = error as? AIFailure {
            self = failure
        } else if error is CancellationError {
            self = .cancelled
        } else if let demo = error as? DemoAIError {
            switch demo {
            case .needsKey:
                self = .noKey
            }
        } else if let gemini = error as? GeminiError {
            self = Self.failure(gemini)
        } else if let claude = error as? ClaudeError {
            self = Self.failure(claude)
        } else if let url = error as? URLError {
            self = Self.failure(url)
        } else if error is DecodingError {
            self = .unreadable
        } else {
            self = .other(Self.fallbackText)
        }
    }

    /// One plain sentence for the cook, naming the provider ("Gemini" or "Claude"). Spec (e) KB-22 lists the texts.
    func message(provider named: String) -> String {
        if KitchenServer.isOn, let words = testerMessage { return words }
        let provider = KitchenServer.isActive ? "Sous" : named      // a tester's AI is picked on the server
        switch self {
        case .noKey:
            return "Add an AI key in Settings → Advanced to use this."
        case .keyRejected:
            return "\(provider) didn’t accept your key. Check it in Settings → Advanced."
        case .quotaUsedUp:
            return "You’ve used today’s free \(provider) requests. Cookbook ideas still work; try again tomorrow."
        case .rateLimited:
            return "\(provider) is getting too many requests. Try again in a minute."
        case .offline:
            return "You’re offline. Check your connection and try again."
        case .timedOut:
            return "\(provider) took too long to answer. Try again."
        case .busy:
            return "\(provider) is busy right now. Try again shortly."
        case .unreadable:
            return "Kitchen Brain couldn’t read \(provider)’s answer. Try again."
        case .declined:
            return "\(provider) declined this request. Try rephrasing it."
        case .cancelled:
            return "Stopped."
        case .other(let text):
            return text
        }
    }

    /// The sentences that differ in a build for testers: there are no keys and no free quota there.
    private var testerMessage: String? {
        switch self {
        case .noKey:
            return "Add your tester code in Settings to use this."
        case .keyRejected where KitchenServer.isActive:
            return "Your tester code isn’t active any more. Check it in Settings."
        case .quotaUsedUp where KitchenServer.isActive:
            return "That’s all the AI for today on your code. The cookbook still works, and Sous is back tomorrow."
        default:
            return nil
        }
    }

    /// True when the same request could work later: rateLimited, busy, timedOut, offline, unreadable.
    var isTemporary: Bool {
        switch self {
        case .rateLimited, .busy, .timedOut, .offline, .unreadable:
            return true
        case .noKey, .keyRejected, .quotaUsedUp, .declined, .cancelled, .other:
            return false
        }
    }

    // MARK: Mapping

    private static func failure(_ error: GeminiError) -> AIFailure {
        switch error {
        case .missingAPIKey:
            return .noKey
        case .http(let status, let message):
            return failure(status: status, message: message, provider: "Gemini")
        case .blocked:
            return .declined
        case .truncated, .emptyResponse, .invalidJSON:
            return .unreadable
        }
    }

    private static func failure(_ error: ClaudeError) -> AIFailure {
        switch error {
        case .missingAPIKey:
            return .noKey
        case .http(let status, let message):
            return failure(status: status, message: message, provider: "Claude")
        case .refused:
            return .declined
        case .truncated, .emptyResponse, .invalidJSON:
            return .unreadable
        }
    }

    /// An HTTP status from either provider. `message` is the server's text (Gemini appends the quota ids it was
    /// given); it is only searched here, never shown.
    private static func failure(status: Int, message: String, provider: String) -> AIFailure {
        let lower = message.lowercased()
        switch status {
        case 401, 403:
            return .keyRejected
        case 400 where saysKeyIsInvalid(lower):
            return .keyRejected
        case 429:
            // The app's own server, when a tester's share or the whole test's money is gone.
            if lower.contains("your share") {
                return .other("You’ve used your share of the AI in this test. The cookbook, kitchen, plan and lists still work.")
            }
            if lower.contains("your scans") {
                return .other("You’ve used all your scans in this test. You can still type food in, and Sous still answers.")
            }
            if lower.contains("price checks") {
                return .other("You’ve used your price checks in this test. Everything else still works.")
            }
            if lower.contains("test budget") {
                return .other("The AI budget for this test is used up. The cookbook, kitchen, plan and lists still work.")
            }
            let daily = lower.contains("per day") || lower.contains("perday") || lower.contains("daily")
            return daily ? .quotaUsedUp : .rateLimited
        case 404:
            return .other("This \(provider) model isn’t available for your key. Pick another model in Settings → Advanced.")
        case 500...599:
            return .busy
        default:
            return .other("Kitchen Brain couldn’t reach \(provider) (code \(status)).")
        }
    }

    /// Phrases both providers use when a key itself is wrong ("API key not valid. Please pass a valid API key.").
    private static func saysKeyIsInvalid(_ lowercasedMessage: String) -> Bool {
        let phrases = ["api key not valid", "api_key_invalid", "invalid api key", "invalid x-api-key", "api key expired", "api_key_expired"]
        return phrases.contains { lowercasedMessage.contains($0) }
    }

    private static func failure(_ error: URLError) -> AIFailure {
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
             .dataNotAllowed, .internationalRoamingOff, .secureConnectionFailed:
            return .offline
        case .timedOut:
            return .timedOut
        case .cancelled:
            return .cancelled
        default:
            return .other(fallbackText)
        }
    }
}

/// After a failed AI request, when the next one may be sent (PERF-01, KB-09). Stored in UserDefaults.
enum AIPause {
    static let untilKey = "ai.pausedUntil"
    static let quotaKey = "ai.pausedForQuota"

    /// quotaUsedUp → until the next 00:00 in `quotaTimeZone` (the providers reset daily quotas at midnight Pacific
    /// time); rateLimited → 60 s; busy → 30 s; anything else → no change.
    /// A 60 s or 30 s pause never cuts short a longer pause that is still running (such as a used-up quota).
    static func note(_ failure: AIFailure, now: Date = Date(), defaults: UserDefaults = .standard, quotaTimeZone: TimeZone = TimeZone(identifier: "America/Los_Angeles")!) {
        let end: Date
        let forQuota: Bool
        switch failure {
        case .quotaUsedUp:
            end = nextMidnight(after: now, in: quotaTimeZone)
            forQuota = true
        case .rateLimited:
            end = now.addingTimeInterval(60)
            forQuota = false
        case .busy:
            end = now.addingTimeInterval(30)
            forQuota = false
        default:
            return
        }
        if !forQuota, let running = until(now: now, defaults: defaults), running > end {
            return
        }
        defaults.set(end.timeIntervalSince1970, forKey: untilKey)
        defaults.set(forQuota, forKey: quotaKey)
    }

    /// When AI may be asked again; nil when it may be asked now (an expired pause reads as nil).
    static func until(now: Date = Date(), defaults: UserDefaults = .standard) -> Date? {
        let seconds = defaults.double(forKey: untilKey)
        guard seconds > 0 else { return nil }
        let end = Date(timeIntervalSince1970: seconds)
        return end > now ? end : nil
    }

    /// True while the current pause is a used-up daily quota.
    static func isQuota(now: Date = Date(), defaults: UserDefaults = .standard) -> Bool {
        until(now: now, defaults: defaults) != nil && defaults.bool(forKey: quotaKey)
    }

    /// Called after a successful request and when a key or provider changes.
    static func clear(_ defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: untilKey)
        defaults.removeObject(forKey: quotaKey)
    }

    /// The first 00:00 after `now` in `timeZone` (a day may have 23 or 25 hours around daylight saving changes).
    private static func nextMidnight(after now: Date, in timeZone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let sameTimeTomorrow = calendar.date(byAdding: .day, value: 1, to: now) else {
            return now.addingTimeInterval(24 * 60 * 60)
        }
        return calendar.startOfDay(for: sameTimeTomorrow)
    }
}
