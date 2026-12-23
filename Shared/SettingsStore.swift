import Foundation
import Combine

/// Persists settings in each app's own container and publishes changes.
/// The iPhone is the editor; the Watch receives via WatchConnectivity.
public final class SettingsStore: ObservableObject {
    @Published public private(set) var settings: NotifierSettings
    @Published public private(set) var lastSyncDescription: String = "Not synced yet"
    public var onChange: ((NotifierSettings, String) -> Void)?

    private let defaultsKey = "wristEncourager.settings.v1"
    private let anchorKey = "wristEncourager.anchor.v1"

    public init() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let decoded = try? JSONDecoder().decode(NotifierSettings.self, from: data) {
            settings = decoded.sanitised()
        } else {
            settings = NotifierSettings()
        }
    }

    /// Stable rhythm anchor so 20/30-minute slots do not drift.
    public var anchor: Date {
        if let stored = UserDefaults.standard.object(forKey: anchorKey) as? Date {
            return stored
        }
        let start = Calendar.current.startOfDay(for: Date())
        UserDefaults.standard.set(start, forKey: anchorKey)
        return start
    }

    public func update(_ mutate: (inout NotifierSettings) -> Void, source: String) {
        var next = settings
        mutate(&next)
        next.updatedAt = Date()
        apply(next, source: source)
    }

    /// Apply settings from storage, the editor, or the paired device.
    /// Newer updatedAt wins, so a stale queued sync cannot undo an edit.
    public func apply(_ incoming: NotifierSettings, source: String) {
        let clean = incoming.sanitised()
        guard clean.updatedAt >= settings.updatedAt || source == "editor" else {
            lastSyncDescription = "Ignored an older sync from \(source)"
            return
        }
        settings = clean
        if let data = try? JSONEncoder().encode(clean) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
        lastSyncDescription = "Settings updated from \(source) at " +
            clean.updatedAt.formatted(date: .omitted, time: .shortened)
        onChange?(clean, source)
    }
}
