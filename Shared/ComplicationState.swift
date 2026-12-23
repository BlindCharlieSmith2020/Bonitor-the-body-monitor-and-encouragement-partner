import Foundation

/// Live state the Watch app publishes for the complication through an
/// App Group, so the watch face shows the latest recorded heart rate
/// (with its age), the next encouragement and heart times, and
/// paused/quiet state instead of a static label.
///
/// Honest fallback: if the App Group does not survive sideload
/// re-signing, `sharedDefaults` is nil, publishing does nothing, and
/// the complication falls back to its static text. Nothing crashes
/// and nothing stale is presented as live: every value carries the
/// time it was recorded/published.
public struct ComplicationState: Codable, Equatable {
    public var heartRateBPM: Double?
    public var heartRateRecordedAt: Date?
    public var stepsToday: Double?
    public var nextActivity: Date?
    public var nextHeart: Date?
    public var isPaused: Bool
    public var isQuietNow: Bool
    public var publishedAt: Date

    public init(heartRateBPM: Double? = nil, heartRateRecordedAt: Date? = nil,
                stepsToday: Double? = nil, nextActivity: Date? = nil,
                nextHeart: Date? = nil, isPaused: Bool = false,
                isQuietNow: Bool = false, publishedAt: Date = Date()) {
        self.heartRateBPM = heartRateBPM
        self.heartRateRecordedAt = heartRateRecordedAt
        self.stepsToday = stepsToday
        self.nextActivity = nextActivity
        self.nextHeart = nextHeart
        self.isPaused = isPaused
        self.isQuietNow = isQuietNow
        self.publishedAt = publishedAt
    }

    public static let appGroup = "group.nz.charlie.wristencourager"
    private static let key = "bonitor.complicationState.v1"

    public static var sharedDefaults: UserDefaults? {
        UserDefaults(suiteName: appGroup)
    }

    public func publish() {
        guard let defaults = ComplicationState.sharedDefaults,
              let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: ComplicationState.key)
    }

    public static func load() -> ComplicationState? {
        guard let data = sharedDefaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(ComplicationState.self, from: data)
    }

    public var heartText: String {
        guard let bpm = heartRateBPM else { return "No heart rate yet" }
        return "\(Int(bpm.rounded())) bpm"
    }

    public var heartAgeText: String {
        guard let recorded = heartRateRecordedAt else { return "" }
        let minutes = Int(Date().timeIntervalSince(recorded) / 60)
        if minutes <= 1 { return "recorded just now" }
        if minutes < 60 { return "recorded \(minutes) minutes ago" }
        return "recorded \(minutes / 60) hours ago"
    }

    public var nextText: String {
        if isPaused { return "Paused" }
        if isQuietNow { return "Quiet hours" }
        let activity = nextActivity.map {
            "Next encouragement \($0.formatted(date: .omitted, time: .shortened))"
        } ?? "Encouragement off"
        let heart = nextHeart.map {
            "heart \($0.formatted(date: .omitted, time: .shortened))"
        } ?? "heart off"
        return "\(activity), \(heart)"
    }

    public var spokenDescription: String {
        var parts = ["Bonitor", heartText]
        if !heartAgeText.isEmpty { parts.append(heartAgeText) }
        if let steps = stepsToday {
            parts.append("\(Int(steps.rounded())) steps today")
        }
        parts.append(nextText)
        parts.append("Double tap to open")
        return parts.joined(separator: ". ")
    }
}

