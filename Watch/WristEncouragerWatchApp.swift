import SwiftUI
import WatchKit
import UserNotifications
import WidgetKit

/// Shared state so the app delegate (background wakes) and SwiftUI
/// screens use the same store, scheduler, health and speaker.
final class WatchState: ObservableObject {
    static let shared = WatchState()
    let store = SettingsStore()
    let connectivity = Connectivity()
    let health = HealthManager()
    let scheduler = NotificationScheduler()
    let speaker = VoiceSpeaker()
    @Published var lastEvent: String = "Watch app started"

    private init() {}

    func start() async {
        connectivity.onSettings = { [weak self] incoming in
            guard let self = self else { return }
            self.store.apply(incoming, source: "iPhone")
            self.lastEvent = "Settings received from iPhone"
        }
        store.onChange = { [weak self] settings, source in
            guard let self = self else { return }
            if source == "editor" { self.connectivity.send(settings: settings) }
            Task { await self.reschedule(settings: settings) }
        }
        connectivity.activate()
        _ = await scheduler.requestAuthorisation()
        await health.requestAuthorisation()
        health.enableBackgroundDelivery { [weak self] in
            Task { await self?.backgroundWake(reason: "heart-rate update") }
        }
        await reschedule(settings: store.settings)
        connectivity.send(snapshot: health.snapshot)
    }

    func reschedule(settings: NotifierSettings) async {
        await health.refresh()
        if settings.delivery == .watchApp {
            await scheduler.reschedule(settings: settings, anchor: store.anchor,
                                       snapshot: health.snapshot)
        } else {
            lastEvent = "iPhone is scheduling notifications; Watch app is standing by"
        }
        scheduleNextBackgroundRefresh(settings: settings)
        publishComplication(settings: settings)
    }

    /// Publish live state for the complication and ask WidgetKit to
    /// redraw it. If the App Group did not survive re-signing this
    /// quietly does nothing and the complication stays static.
    func publishComplication(settings: NotifierSettings) {
        ComplicationState(
            heartRateBPM: health.snapshot.heartRateBPM,
            heartRateRecordedAt: health.snapshot.heartRateRecordedAt,
            stepsToday: health.snapshot.stepsToday,
            nextActivity: scheduler.nextActivity,
            nextHeart: scheduler.nextHeart,
            isPaused: settings.isPaused(at: Date()),
            isQuietNow: settings.isQuiet(at: Date())
        ).publish()
        WidgetCenter.shared.reloadAllTimelines()
    }

    func scheduleNextBackgroundRefresh(settings: NotifierSettings) {
        guard let date = SchedulePlanner.nextBackgroundRefresh(
            now: Date(), anchor: store.anchor, settings: settings) else { return }
        WKExtension.shared().scheduleBackgroundRefresh(
            withPreferredDate: date, userInfo: nil) { [weak self] error in
            DispatchQueue.main.async {
                self?.lastEvent = error == nil
                    ? "Background refresh requested for \(date.formatted(date: .omitted, time: .shortened))"
                    : "Background refresh refused: \(error!.localizedDescription)"
            }
        }
    }

    /// A granted background wake: read the latest recording, replace
    /// the nearest heart fallback prompt with the real number, speak
    /// if Charlie asked for speech, replenish the rolling window.
    func backgroundWake(reason: String) async {
        await health.refresh()
        let settings = store.settings
        lastEvent = "Background wake (\(reason)): \(health.snapshot.heartRateText)"
        if settings.heartEnabled && settings.shouldNotify(at: Date()) {
            await scheduler.cancelNearestHeartFallback(before: Date())
            let body = health.snapshot.heartRateText +
                recordedSuffix(health.snapshot.heartRateRecordedAt)
            await scheduler.postNow(title: "Heart rate", body: body, category: "HEART",
                                    haptic: settings.heartHaptic)
            speak(body, settings: settings)
        }
        await reschedule(settings: settings)
        connectivity.send(snapshot: health.snapshot)
    }

    func speak(_ text: String, settings: NotifierSettings) {
        switch settings.speakMode {
        case .off:
            break
        case .watchVoice:
            speaker.speak(text, settings: settings)
        case .iPhoneVoice:
            connectivity.requestSpeak(text)
        case .both:
            speaker.speak(text, settings: settings)
            connectivity.requestSpeak(text)
        }
    }

    func recordedSuffix(_ date: Date?) -> String {
        guard let date = date else { return "" }
        let minutes = Int(Date().timeIntervalSince(date) / 60)
        if minutes <= 1 { return ", recorded just now" }
        return ", recorded \(minutes) minutes ago"
    }
}

final class WatchAppDelegate: NSObject, WKApplicationDelegate,
                              UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching() {
        UNUserNotificationCenter.current().delegate = self
        Task { await WatchState.shared.start() }
    }

    func applicationDidBecomeActive() {
        Task { await WatchState.shared.reschedule(settings: WatchState.shared.store.settings) }
    }

    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        for task in backgroundTasks {
            switch task {
            case let refresh as WKApplicationRefreshBackgroundTask:
                Task {
                    await WatchState.shared.backgroundWake(reason: "scheduled refresh")
                    refresh.setTaskCompletedWithSnapshot(false)
                }
            case let snapshot as WKSnapshotRefreshBackgroundTask:
                snapshot.setTaskCompleted(restoredDefaultState: true,
                                          estimatedSnapshotExpiration: Date().addingTimeInterval(3600),
                                          userInfo: nil)
            default:
                task.setTaskCompletedWithSnapshot(false)
            }
        }
    }

    // Tapping a notification opens the app and speaks the message in
    // the chosen voice. A scheduled notification cannot speak by
    // itself; this tap-to-speak path is the honest version.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        let content = response.notification.request.content
        let state = WatchState.shared
        await state.health.refresh()
        let text: String
        if content.categoryIdentifier == "HEART" {
            text = state.health.snapshot.heartRateText +
                state.recordedSuffix(state.health.snapshot.heartRateRecordedAt)
        } else {
            text = content.body
        }
        state.lastEvent = text
        state.speak(text, settings: state.store.settings)
        await state.reschedule(settings: state.store.settings)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

@main
struct WristEncouragerWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var delegate
    @StateObject private var state = WatchState.shared

    var body: some Scene {
        WindowGroup {
            WatchContentView()
                .environmentObject(state)
                .environmentObject(state.store)
                .environmentObject(state.health)
                .environmentObject(state.scheduler)
                .environmentObject(state.speaker)
                .environmentObject(state.connectivity)
        }
    }
}
