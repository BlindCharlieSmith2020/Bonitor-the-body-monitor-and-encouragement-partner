import Foundation

/// Settings shared by the iPhone companion and the Watch app.
/// Synced with WatchConnectivity (application context + queued user info).
/// No App Group is used, deliberately: sideloading re-signs apps and can
/// rename App Groups, and every extra App ID counts against a free
/// Apple ID's allowance.
public struct NotifierSettings: Codable, Equatable {
    public var heartEnabled: Bool
    public var heartIntervalMinutes: Int          // Charlie asked for 30
    public var activityEnabled: Bool
    public var activityIntervalMinutes: Int       // Charlie asked for 20
    public var encouragementMessages: [String]    // editable on iPhone
    public var quietHoursEnabled: Bool
    public var quietStartHour: Int                // 0...23 local time
    public var quietStartMinute: Int              // 0...59
    public var quietEndHour: Int                  // 0...23 local time
    public var quietEndMinute: Int                // 0...59
    public var heartHaptic: HapticPattern
    public var activityHaptic: HapticPattern
    public var guidedFirstRunDone: Bool
    public var pausedUntil: Date?
    public var delivery: Delivery
    // Voice selection. Watch and iPhone lists differ: third-party
    // speech-provider voices exist on iOS, not watchOS, so each device
    // keeps its own chosen identifier.
    public var speakMode: SpeakMode
    public var watchVoiceIdentifier: String?
    public var iPhoneVoiceIdentifier: String?
    public var voicePitch: Double      // 0.5 ... 2.0, 1.0 normal
    public var voiceRate: Double       // AVSpeechUtterance rate, 0.5 default
    public var voiceVolume: Double     // 0 ... 1
    public var updatedAt: Date

    public enum SpeakMode: String, Codable, CaseIterable {
        case off            // notification tap/haptic only; VoiceOver reads it
        case watchVoice     // speak with a voice installed on the Watch
        case iPhoneVoice    // ask the iPhone companion to speak (all 53 voices)
        case both
    }

    /// Watch haptic patterns (WKHapticType names, original labels).
    /// These play for immediate/test/background-wake taps. A scheduled
    /// notification's wrist tap is chosen by watchOS and cannot be
    /// customised by any app; the UI says so plainly.
    public enum HapticPattern: String, Codable, CaseIterable {
        case notification, success, failure, retry, start, stop
        case click, directionUp, directionDown
        public var label: String {
            switch self {
            case .notification: return "Notification (double tap)"
            case .success: return "Success (rising)"
            case .failure: return "Failure (falling)"
            case .retry: return "Retry (buzz)"
            case .start: return "Start"
            case .stop: return "Stop"
            case .click: return "Click (single tick)"
            case .directionUp: return "Direction up"
            case .directionDown: return "Direction down"
            }
        }
    }

    public enum Delivery: String, Codable {
        /// Notifications are scheduled by the Watch app itself.
        case watchApp
        /// Fallback if the Watch companion cannot be sideloaded:
        /// the iPhone schedules them and watchOS mirrors them to the wrist.
        case iPhoneMirrored
    }

    public static let defaultMessages: [String] = [
        "You're doing brilliantly, Charlie. One step, one smile at a time.",
        "Parallel Charlie believes in you — and so do I. Keep going, rockstar.",
        "Small steps count. You've already taken {steps} today.",
        "Time for a stretch and a sip of water, awesome one.",
        "Your love for life is showing. {activeMinutes} active minutes so far.",
        "No pressure, just pride: look how far you've come today.",
        "Breathe in, breathe out. You're stronger than you know.",
        "Eeffoc o'clock soon? You've earned a kind pause.",
        "Standing tall {standHours} hours today. Tcefrep effort.",
        "Someone out there needs encouraging — and you're just the person."
    ]

    public init(
        heartEnabled: Bool = true,
        heartIntervalMinutes: Int = 30,
        activityEnabled: Bool = true,
        activityIntervalMinutes: Int = 20,
        encouragementMessages: [String] = NotifierSettings.defaultMessages,
        quietHoursEnabled: Bool = false,
        quietStartHour: Int = 22,
        quietStartMinute: Int = 0,
        quietEndHour: Int = 7,
        quietEndMinute: Int = 0,
        heartHaptic: HapticPattern = .notification,
        activityHaptic: HapticPattern = .success,
        guidedFirstRunDone: Bool = false,
        pausedUntil: Date? = nil,
        delivery: Delivery = .watchApp,
        speakMode: SpeakMode = .watchVoice,
        watchVoiceIdentifier: String? = nil,
        iPhoneVoiceIdentifier: String? = nil,
        voicePitch: Double = 1.0,
        voiceRate: Double = 0.5,
        voiceVolume: Double = 1.0,
        updatedAt: Date = Date()
    ) {
        self.heartEnabled = heartEnabled
        self.heartIntervalMinutes = heartIntervalMinutes
        self.activityEnabled = activityEnabled
        self.activityIntervalMinutes = activityIntervalMinutes
        self.encouragementMessages = encouragementMessages
        self.quietHoursEnabled = quietHoursEnabled
        self.quietStartHour = quietStartHour
        self.quietStartMinute = quietStartMinute
        self.quietEndHour = quietEndHour
        self.quietEndMinute = quietEndMinute
        self.heartHaptic = heartHaptic
        self.activityHaptic = activityHaptic
        self.guidedFirstRunDone = guidedFirstRunDone
        self.pausedUntil = pausedUntil
        self.delivery = delivery
        self.speakMode = speakMode
        self.watchVoiceIdentifier = watchVoiceIdentifier
        self.iPhoneVoiceIdentifier = iPhoneVoiceIdentifier
        self.voicePitch = voicePitch
        self.voiceRate = voiceRate
        self.voiceVolume = voiceVolume
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case heartEnabled, heartIntervalMinutes, activityEnabled
        case activityIntervalMinutes, encouragementMessages
        case quietHoursEnabled, quietStartHour, quietStartMinute
        case quietEndHour, quietEndMinute, heartHaptic, activityHaptic
        case guidedFirstRunDone, pausedUntil, delivery, speakMode
        case watchVoiceIdentifier, iPhoneVoiceIdentifier
        case voicePitch, voiceRate, voiceVolume, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = NotifierSettings()
        heartEnabled = try c.decodeIfPresent(Bool.self, forKey: .heartEnabled) ?? d.heartEnabled
        heartIntervalMinutes = try c.decodeIfPresent(Int.self, forKey: .heartIntervalMinutes) ?? d.heartIntervalMinutes
        activityEnabled = try c.decodeIfPresent(Bool.self, forKey: .activityEnabled) ?? d.activityEnabled
        activityIntervalMinutes = try c.decodeIfPresent(Int.self, forKey: .activityIntervalMinutes) ?? d.activityIntervalMinutes
        encouragementMessages = try c.decodeIfPresent([String].self, forKey: .encouragementMessages) ?? d.encouragementMessages
        quietHoursEnabled = try c.decodeIfPresent(Bool.self, forKey: .quietHoursEnabled) ?? d.quietHoursEnabled
        quietStartHour = try c.decodeIfPresent(Int.self, forKey: .quietStartHour) ?? d.quietStartHour
        quietStartMinute = try c.decodeIfPresent(Int.self, forKey: .quietStartMinute) ?? d.quietStartMinute
        quietEndHour = try c.decodeIfPresent(Int.self, forKey: .quietEndHour) ?? d.quietEndHour
        quietEndMinute = try c.decodeIfPresent(Int.self, forKey: .quietEndMinute) ?? d.quietEndMinute
        heartHaptic = try c.decodeIfPresent(HapticPattern.self, forKey: .heartHaptic) ?? d.heartHaptic
        activityHaptic = try c.decodeIfPresent(HapticPattern.self, forKey: .activityHaptic) ?? d.activityHaptic
        guidedFirstRunDone = try c.decodeIfPresent(Bool.self, forKey: .guidedFirstRunDone) ?? d.guidedFirstRunDone
        pausedUntil = try c.decodeIfPresent(Date.self, forKey: .pausedUntil)
        delivery = try c.decodeIfPresent(Delivery.self, forKey: .delivery) ?? d.delivery
        speakMode = try c.decodeIfPresent(SpeakMode.self, forKey: .speakMode) ?? d.speakMode
        watchVoiceIdentifier = try c.decodeIfPresent(String.self, forKey: .watchVoiceIdentifier)
        iPhoneVoiceIdentifier = try c.decodeIfPresent(String.self, forKey: .iPhoneVoiceIdentifier)
        voicePitch = try c.decodeIfPresent(Double.self, forKey: .voicePitch) ?? d.voicePitch
        voiceRate = try c.decodeIfPresent(Double.self, forKey: .voiceRate) ?? d.voiceRate
        voiceVolume = try c.decodeIfPresent(Double.self, forKey: .voiceVolume) ?? d.voiceVolume
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? d.updatedAt
    }

    /// Clamp anything arriving over WatchConnectivity or from storage.
    public func sanitised() -> NotifierSettings {
        var copy = self
        copy.heartIntervalMinutes = min(240, max(5, heartIntervalMinutes))
        copy.activityIntervalMinutes = min(240, max(5, activityIntervalMinutes))
        copy.quietStartHour = min(23, max(0, quietStartHour))
        copy.quietStartMinute = min(59, max(0, quietStartMinute))
        copy.quietEndHour = min(23, max(0, quietEndHour))
        copy.quietEndMinute = min(59, max(0, quietEndMinute))
        let cleaned = encouragementMessages
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { String($0.prefix(240)) }
        copy.encouragementMessages = cleaned.isEmpty ? NotifierSettings.defaultMessages : Array(cleaned.prefix(50))
        copy.voicePitch = min(2.0, max(0.5, voicePitch))
        copy.voiceRate = min(0.85, max(0.25, voiceRate))
        copy.voiceVolume = min(1.0, max(0.0, voiceVolume))
        return copy
    }

    public func isPaused(at date: Date) -> Bool {
        guard let pausedUntil = pausedUntil else { return false }
        return date < pausedUntil
    }

    public func isQuiet(at date: Date, calendar: Calendar = .current) -> Bool {
        let start = quietStartHour * 60 + quietStartMinute
        let end = quietEndHour * 60 + quietEndMinute
        guard quietHoursEnabled, start != end else { return false }
        let minute = calendar.component(.hour, from: date) * 60
            + calendar.component(.minute, from: date)
        if start < end {
            return minute >= start && minute < end
        }
        return minute >= start || minute < end
    }

    public var quietDescription: String {
        String(format: "Quiet from %d:%02d until %d:%02d",
               quietStartHour, quietStartMinute, quietEndHour, quietEndMinute)
    }

    public func shouldNotify(at date: Date, calendar: Calendar = .current) -> Bool {
        !isPaused(at: date) && !isQuiet(at: date, calendar: calendar)
    }
}

/// Latest health snapshot, always shown with its recording time so a
/// stale reading is never presented as live.
public struct HealthSnapshot: Codable, Equatable {
    public var heartRateBPM: Double?
    public var heartRateRecordedAt: Date?
    public var stepsToday: Double?
    public var activeEnergyKcal: Double?
    public var exerciseMinutes: Double?
    public var standHours: Double?
    public var capturedAt: Date

    public init(heartRateBPM: Double? = nil, heartRateRecordedAt: Date? = nil,
                stepsToday: Double? = nil, activeEnergyKcal: Double? = nil,
                exerciseMinutes: Double? = nil, standHours: Double? = nil,
                capturedAt: Date = Date()) {
        self.heartRateBPM = heartRateBPM
        self.heartRateRecordedAt = heartRateRecordedAt
        self.stepsToday = stepsToday
        self.activeEnergyKcal = activeEnergyKcal
        self.exerciseMinutes = exerciseMinutes
        self.standHours = standHours
        self.capturedAt = capturedAt
    }

    public var heartRateText: String {
        guard let bpm = heartRateBPM else { return "No heart rate recorded yet" }
        return "Latest heart rate \(Int(bpm.rounded())) beats per minute"
    }

    public var activityText: String {
        var parts: [String] = []
        if let steps = stepsToday { parts.append("\(Int(steps.rounded())) steps") }
        if let minutes = exerciseMinutes { parts.append("\(Int(minutes.rounded())) active minutes") }
        if let stand = standHours { parts.append("\(Int(stand.rounded())) stand hours") }
        if let kcal = activeEnergyKcal { parts.append("\(Int(kcal.rounded())) active kilocalories") }
        return parts.isEmpty ? "No activity recorded yet today" : parts.joined(separator: ", ")
    }

    /// Fill {steps}, {activeMinutes}, {standHours}, {heartRate} in an
    /// encouragement message. Unknown values become gentle words, never
    /// a raw placeholder read aloud by VoiceOver.
    public func filling(_ message: String) -> String {
        var text = message
        text = text.replacingOccurrences(of: "{steps}",
            with: stepsToday.map { String(Int($0.rounded())) } ?? "plenty of")
        text = text.replacingOccurrences(of: "{activeMinutes}",
            with: exerciseMinutes.map { String(Int($0.rounded())) } ?? "some")
        text = text.replacingOccurrences(of: "{standHours}",
            with: standHours.map { String(Int($0.rounded())) } ?? "some")
        text = text.replacingOccurrences(of: "{heartRate}",
            with: heartRateBPM.map { String(Int($0.rounded())) } ?? "steady")
        return text
    }
}
