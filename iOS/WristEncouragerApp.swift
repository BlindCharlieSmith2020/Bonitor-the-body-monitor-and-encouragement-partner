import SwiftUI
import UserNotifications

@main
struct WristEncouragerApp: App {
    @StateObject private var store = SettingsStore()
    @StateObject private var connectivity = Connectivity()
    @StateObject private var health = HealthManager()
    @StateObject private var scheduler = NotificationScheduler()
    @StateObject private var speaker = VoiceSpeaker()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(connectivity)
                .environmentObject(health)
                .environmentObject(scheduler)
                .environmentObject(speaker)
                .task { await start() }
        }
    }

    private func start() async {
        connectivity.onSettings = { [weak store] incoming in
            store?.apply(incoming, source: "Watch")
        }
        connectivity.onSpeakRequest = { [weak speaker, weak store] text in
            // The Watch asking the iPhone to speak is how Charlie's 53
            // iPhone voices, including provider voices that cannot run
            // on watchOS, voice an encouragement.
            guard let speaker = speaker, let store = store else { return }
            speaker.speak(text, settings: store.settings)
        }
        store.onChange = { [weak connectivity, weak scheduler, weak store, weak health] settings, source in
            if source == "editor" { connectivity?.send(settings: settings) }
            if settings.delivery == .iPhoneMirrored, let scheduler = scheduler, let store = store {
                Task {
                    await scheduler.reschedule(settings: settings, anchor: store.anchor,
                                               snapshot: health?.snapshot ?? HealthSnapshot())
                }
            }
        }
        connectivity.activate()
        _ = await scheduler.requestAuthorisation()
        await health.requestAuthorisation()
        if store.settings.delivery == .iPhoneMirrored {
            await scheduler.reschedule(settings: store.settings, anchor: store.anchor,
                                       snapshot: health.snapshot)
        }
    }
}
