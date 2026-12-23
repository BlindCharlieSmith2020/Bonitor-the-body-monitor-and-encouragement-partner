import Foundation

/// Pure scheduling logic, host-tested in CI (Tests/main.swift).
///
/// Why a rolling window? The system keeps at most 64 pending local
/// notifications per app and silently discards the rest. So we schedule
/// only the next slice and replenish whenever the app runs: foreground,
/// background refresh, HealthKit observer wake, settings sync, or a
/// notification tap.
///
/// Why fallback heart-rate prompts? A scheduled notification's text is
/// fixed when scheduled, so it cannot contain a future BPM. The Watch
/// app also schedules a background refresh shortly before each heart
/// slot; if watchOS grants the wake, it reads the latest recorded heart
/// rate, cancels the fallback prompt and posts the real number instead.
/// If no wake is granted, the fallback still taps the wrist on time and
/// opens the app to the latest reading. Nothing is faked.
public enum SchedulePlanner {
    /// Pending-notification budget. System limit is 64; stay well under.
    public static let maxPending = 56
    public static let activitySlots = 32   // 32 x 20 min = 10 h 40 m
    public static let heartSlots = 20      // 20 x 30 min = 10 h

    public struct PlannedNotification: Equatable {
        public let identifier: String
        public let fireDate: Date
        public let kind: Kind
        public let messageIndex: Int
        public enum Kind: String { case activity, heartFallback }
    }

    /// Next `count` fire dates strictly after `now`, aligned to the
    /// interval from `anchor` so 20/30-minute rhythms stay steady
    /// instead of drifting every time the app is opened.
    public static func nextDates(after now: Date, anchor: Date,
                                 intervalMinutes: Int, count: Int,
                                 settings: NotifierSettings,
                                 calendar: Calendar = .current) -> [Date] {
        let interval = TimeInterval(max(5, intervalMinutes) * 60)
        var dates: [Date] = []
        // First slot strictly after now.
        let elapsed = now.timeIntervalSince(anchor)
        var slot = elapsed < 0 ? 0 : Int(elapsed / interval) + 1
        // Bounded scan: quiet hours / pause can skip many slots.
        var scanned = 0
        while dates.count < count && scanned < count * 40 + 200 {
            let date = anchor.addingTimeInterval(TimeInterval(slot) * interval)
            if date > now && settings.shouldNotify(at: date, calendar: calendar) {
                dates.append(date)
            }
            slot += 1
            scanned += 1
        }
        return dates
    }

    public static func plan(now: Date, anchor: Date, settings: NotifierSettings,
                            calendar: Calendar = .current) -> [PlannedNotification] {
        let s = settings.sanitised()
        var planned: [PlannedNotification] = []
        if s.activityEnabled {
            let dates = nextDates(after: now, anchor: anchor,
                                  intervalMinutes: s.activityIntervalMinutes,
                                  count: activitySlots, settings: s, calendar: calendar)
            for (offset, date) in dates.enumerated() {
                planned.append(PlannedNotification(
                    identifier: "activity-\(Int(date.timeIntervalSince1970))",
                    fireDate: date, kind: .activity,
                    messageIndex: offset % max(1, s.encouragementMessages.count)))
            }
        }
        if s.heartEnabled {
            let dates = nextDates(after: now, anchor: anchor,
                                  intervalMinutes: s.heartIntervalMinutes,
                                  count: heartSlots, settings: s, calendar: calendar)
            for date in dates {
                planned.append(PlannedNotification(
                    identifier: "heart-\(Int(date.timeIntervalSince1970))",
                    fireDate: date, kind: .heartFallback, messageIndex: 0))
            }
        }
        return planned.sorted { $0.fireDate < $1.fireDate }
            .prefix(maxPending).map { $0 }
    }

    /// When to ask watchOS for a background refresh: shortly before the
    /// next heart slot, so a granted wake can replace the fallback
    /// prompt with the real latest BPM. watchOS budgets these wakes
    /// (four an hour with an active complication), so this is a
    /// request, never a guarantee.
    public static func nextBackgroundRefresh(now: Date, anchor: Date,
                                             settings: NotifierSettings,
                                             calendar: Calendar = .current) -> Date? {
        guard settings.heartEnabled || settings.activityEnabled else { return nil }
        let interval = settings.heartEnabled
            ? settings.heartIntervalMinutes : settings.activityIntervalMinutes
        let next = nextDates(after: now, anchor: anchor, intervalMinutes: interval,
                             count: 1, settings: settings, calendar: calendar).first
        guard let next = next else { return nil }
        return max(now.addingTimeInterval(60), next.addingTimeInterval(-120))
    }
}
