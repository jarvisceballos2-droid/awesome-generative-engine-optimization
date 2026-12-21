import Foundation
import UserNotifications

// Local notifications: the cooking timer, the poll deadline and the daily use-it-up reminder (KB-14, (f5), KB-29).
// Everything here is nonisolated; the async calls run off the main actor.

/// The cooking-step timer that rings when the app is in the background or the phone is locked (KB-14).
enum CookTimer {
    static let identifier = "kitchenbrain.cookTimer"

    /// Asks for permission the first time (alert, sound); returns false when notifications are off. Replaces any
    /// running timer. Sound: default.
    static func schedule(after seconds: TimeInterval, title: String, body: String) async -> Bool {
        let calledAt = Date()
        let center = UNUserNotificationCenter.current()
        // A new timer replaces the old one, even when this one cannot be scheduled.
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard await NotificationPermission.granted(center) else { return false }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        // Counted from this call, so the time the cook spent on the first permission prompt is not added on.
        let secondsLeft = seconds - Date().timeIntervalSince(calledAt)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(secondsLeft, 1), repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    static func cancel() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }
}

/// Poll deadline reminder (spec (f) "Poll").
enum PollReminder {
    /// At `poll.closesAt`: "Time to decide dinner" / "<n> of <m> have answered." Identifier "kitchenbrain.poll.<id>".
    static func schedule(for poll: DinnerPoll) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let requestID = Self.identifier(for: poll.id)
        center.removePendingNotificationRequests(withIdentifiers: [requestID])
        // Only an open poll whose deadline is still ahead gets a reminder.
        guard poll.status == .open, poll.closesAt.timeIntervalSinceNow >= 1 else { return false }
        guard await NotificationPermission.granted(center) else { return false }
        // Measured after the first permission prompt, which may have been up for a while: it rings at the deadline.
        let secondsLeft = poll.closesAt.timeIntervalSinceNow
        guard secondsLeft >= 1 else { return false }

        // Each member asked counts once, as in DinnerPoll's own tally (waitingIDs lists each voter once).
        let asked = Set(poll.voterIDs).count
        let answered = max(asked - poll.waitingIDs.count, 0)
        let content = UNMutableNotificationContent()
        content.title = "Time to decide dinner"
        content.body = "\(answered) of \(asked) have answered."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: secondsLeft, repeats: false)
        let request = UNNotificationRequest(identifier: requestID, content: content, trigger: trigger)
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    static func cancel(pollID: UUID) {
        let center = UNUserNotificationCenter.current()
        let requestID = Self.identifier(for: pollID)
        center.removePendingNotificationRequests(withIdentifiers: [requestID])
        center.removeDeliveredNotifications(withIdentifiers: [requestID])
    }

    private static func identifier(for pollID: UUID) -> String {
        "\(identifierPrefix)\(pollID.uuidString)"
    }

    /// The poll a reminder's request identifier names ("kitchenbrain.poll.<uuid>"); nil for any other request.
    static func pollID(fromIdentifier identifier: String) -> UUID? {
        guard identifier.hasPrefix(identifierPrefix) else { return nil }
        return UUID(uuidString: String(identifier.dropFirst(identifierPrefix.count)))
    }

    private static let identifierPrefix = "kitchenbrain.poll."
}

/// The daily use-it-up reminder, retired with expiry dates. `reschedule` only removes a pending one (an install that
/// had the reminder on stops getting it); nothing is scheduled any more. ContentView calls `cancel()` at launch.
enum UseItReminder {
    static let identifier = "kitchenbrain.useIt"

    static func reschedule(expiring: [ExpiringItem], now: Date = .now) async {
        cancel()
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}

/// Shows banners and plays the sound while the app is open, and opens the poll when its reminder is tapped (screens
/// spec 5.7). `install()` once at launch.
final class TimerNotifications: NSObject, UNUserNotificationCenterDelegate {
    static let shared = TimerNotifications()

    /// Posted on the main actor when a poll reminder is tapped, after `pendingPollID` is set. ContentView moves the id
    /// into its router (`openPollID`) and shows Plan, which opens the poll.
    static let openPoll = Notification.Name("kitchenbrain.openPoll")

    /// The poll whose reminder was tapped, until ContentView takes it (on appear, or on `openPoll`).
    @MainActor static var pendingPollID: UUID?

    /// Sets `UNUserNotificationCenter.current().delegate = shared`.
    static func install() {
        UNUserNotificationCenter.current().delegate = shared
    }

    /// Calls `completionHandler([.banner, .sound, .list])`.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    /// A tapped poll reminder ("kitchenbrain.poll.<uuid>") stores its poll in `pendingPollID` on the main actor and
    /// posts `openPoll`. Any other notification only opens the app. The completion handler is always called.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        if let pollID = PollReminder.pollID(fromIdentifier: response.notification.request.identifier) {
            Task { @MainActor in
                TimerNotifications.pendingPollID = pollID
                NotificationCenter.default.post(name: TimerNotifications.openPoll, object: nil)
            }
        }
        completionHandler()
    }
}

/// Permission for alerts and sounds, asked the first time something is scheduled.
private enum NotificationPermission {
    /// True when notifications may be shown: already allowed, or allowed just now when asked for the first time.
    static func granted(_ center: UNUserNotificationCenter) async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        case .denied:
            return false
        @unknown default:
            return false
        }
    }
}
