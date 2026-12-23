import Foundation
import UserNotifications
#if os(watchOS)
import WatchKit
#endif

/// Rolling local-notification scheduler (see SchedulePlanner for why).
/// Activity notifications carry Charlie's editable encouragement,
/// rotated. Heart notifications are honest fallback prompts; when a
/// background wake is granted the Watch replaces the nearest fallback
/// with the real latest BPM (see Watch app delegate).
public final class NotificationScheduler: ObservableObject {
    @Published public private(set) var status: String = "Notifications not scheduled yet"
    @Published public private(set) var pendingCount: Int = 0
    @Published public private(set) var nextActivity: Date?
    @Published public private(set) var nextHeart: Date?

    public func requestAuthorisation() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound])
            status = granted ? "Notification permission granted"
                             : "Notification permission denied. Turn it on in Settings, Notifications."
            return granted
        } catch {
            status = "Notification authorisation failed: \(error.localizedDescription)"
            return false
        }
    }

    public func reschedule(settings: NotifierSettings, anchor: Date,
                           snapshot: HealthSnapshot) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let ours = pending.map { $0.identifier }
            .filter { $0.hasPrefix("activity-") || $0.hasPrefix("heart-") }
        center.removePendingNotificationRequests(withIdentifiers: ours)

        let plan = SchedulePlanner.plan(now: Date(), anchor: anchor, settings: settings)
        var added = 0
        for item in plan {
            let content = UNMutableNotificationContent()
            content.sound = .default
            switch item.kind {
            case .activity:
                content.title = "Encouragement"
                let messages = settings.encouragementMessages
                let message = messages.isEmpty ? "You've got this, Charlie."
                    : messages[item.messageIndex % messages.count]
                content.body = snapshot.filling(message)
                content.categoryIdentifier = "ACTIVITY"
            case .heartFallback:
                content.title = "Heart rate check"
                content.body = "Tap to hear your latest recorded heart rate."
                content.categoryIdentifier = "HEART"
            }
            let components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second], from: item.fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(identifier: item.identifier,
                                                content: content, trigger: trigger)
            do {
                try await center.add(request)
                added += 1
            } catch {
                status = "Could not schedule \(item.identifier): \(error.localizedDescription)"
            }
        }
        nextActivity = plan.first { $0.kind == .activity }?.fireDate
        nextHeart = plan.first { $0.kind == .heartFallback }?.fireDate
        pendingCount = added
        if added > 0 {
            status = "Scheduled \(added) notifications. " +
                "Next encouragement \(timeText(nextActivity)), next heart check \(timeText(nextHeart))."
        } else if !settings.activityEnabled && !settings.heartEnabled {
            status = "Both notifiers are off, so nothing is scheduled."
        } else if settings.isPaused(at: Date()) {
            status = "Paused. Notifications resume after the pause."
        } else {
            status = "Nothing scheduled right now (quiet hours may be covering this stretch)."
        }
    }

    /// Immediate notification with a real value, used after a granted
    /// background wake and by the Test buttons.
    public func postNow(title: String, body: String, category: String,
                        haptic: NotifierSettings.HapticPattern? = nil) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = category
        let request = UNNotificationRequest(
            identifier: "immediate-\(category)-\(Int(Date().timeIntervalSince1970))",
            content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
        #if os(watchOS)
        (haptic ?? (category == "HEART" ? .notification : .success)).play()
        #endif
    }

    public func cancelNearestHeartFallback(before date: Date) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let heartIDs = pending.map { $0.identifier }.filter { $0.hasPrefix("heart-") }
        // Identifier encodes the fire epoch; cancel the soonest one the
        // real-BPM notification is replacing.
        let sorted = heartIDs.sorted()
        if let first = sorted.first {
            center.removePendingNotificationRequests(withIdentifiers: [first])
        }
        _ = date
    }

    private func timeText(_ date: Date?) -> String {
        guard let date = date else { return "not scheduled" }
        return date.formatted(date: .omitted, time: .shortened)
    }
}

#if os(watchOS)
public extension NotifierSettings.HapticPattern {
    var watchHaptic: WKHapticType {
        switch self {
        case .notification: return .notification
        case .success: return .success
        case .failure: return .failure
        case .retry: return .retry
        case .start: return .start
        case .stop: return .stop
        case .click: return .click
        case .directionUp: return .directionUp
        case .directionDown: return .directionDown
        }
    }

    func play() {
        WKInterfaceDevice.current().play(watchHaptic)
    }
}
#endif
