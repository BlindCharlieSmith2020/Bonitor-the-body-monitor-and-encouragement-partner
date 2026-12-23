import SwiftUI
import WatchKit

struct WatchContentView: View {
    @EnvironmentObject private var state: WatchState
    @EnvironmentObject private var store: SettingsStore
    @EnvironmentObject private var health: HealthManager
    @EnvironmentObject private var scheduler: NotificationScheduler
    @EnvironmentObject private var speaker: VoiceSpeaker
    @EnvironmentObject private var connectivity: Connectivity

    private var settings: NotifierSettings { store.settings }

    var body: some View {
        NavigationStack {
            List {
                Section("Right now") {
                    Text(health.snapshot.heartRateText)
                        .accessibilityLabel(health.snapshot.heartRateText +
                            state.recordedSuffix(health.snapshot.heartRateRecordedAt))
                    Text(health.snapshot.activityText)
                    Button("Refresh and speak") {
                        Task {
                            await health.refresh()
                            state.speak(health.snapshot.heartRateText + ". " +
                                        health.snapshot.activityText,
                                        settings: settings)
                            WKInterfaceDevice.current().play(.click)
                        }
                    }
                    .accessibilityHint("Reads your latest heart rate and activity aloud")
                }

                Section("Next") {
                    Text(nextText)
                    Text(scheduler.status).font(.footnote)
                    Button("Test encouragement") {
                        let message = settings.encouragementMessages.first
                            ?? "You've got this, Charlie."
                        let filled = health.snapshot.filling(message)
                        Task {
                            await scheduler.postNow(title: "Encouragement",
                                                    body: filled, category: "ACTIVITY",
                                                    haptic: settings.activityHaptic)
                        }
                        state.speak(filled, settings: settings)
                    }
                    Button("Test heart rate") {
                        Task {
                            await health.refresh()
                            let text = health.snapshot.heartRateText +
                                state.recordedSuffix(health.snapshot.heartRateRecordedAt)
                            await scheduler.postNow(title: "Heart rate", body: text, category: "HEART",
                                                    haptic: settings.heartHaptic)
                            state.speak(text, settings: settings)
                        }
                    }
                    if settings.isPaused(at: Date()) {
                        Button("Resume notifiers") {
                            store.update({ $0.pausedUntil = nil }, source: "editor")
                        }
                    } else {
                        Button("Pause one hour") {
                            store.update({ $0.pausedUntil = Date().addingTimeInterval(3600) },
                                         source: "editor")
                            WKInterfaceDevice.current().play(.stop)
                        }
                    }
                }

                Section("Voices") {
                    NavigationLink("Watch voice") {
                        VoicePickerView(title: "Watch voice",
                                        selectedIdentifier: binding(\.watchVoiceIdentifier)) { _ in
                            speaker.speak("Hello Charlie, this is your Watch encouragement voice.",
                                          settings: settings)
                        }
                    }
                    .accessibilityHint("Apple voices installed on this Watch. Download more in Watch Settings, Accessibility, VoiceOver, Speech, Voice")
                    Picker("Speak with", selection: binding(\.speakMode)) {
                        Text("Off").tag(NotifierSettings.SpeakMode.off)
                        Text("Watch").tag(NotifierSettings.SpeakMode.watchVoice)
                        Text("iPhone").tag(NotifierSettings.SpeakMode.iPhoneVoice)
                        Text("Both").tag(NotifierSettings.SpeakMode.both)
                    }
                    Slider(value: binding(\.voicePitch), in: 0.5...2.0, step: 0.05) {
                        Text("Pitch")
                    }
                    .accessibilityLabel("Voice pitch")
                    Slider(value: binding(\.voiceRate), in: 0.25...0.85, step: 0.01) {
                        Text("Rate")
                    }
                    .accessibilityLabel("Voice rate")
                    Text(VoiceCatalogue.countDescription()).font(.footnote)
                    Text("Milktoast, ToBe Said and your other iPhone voices cannot run on the Watch. Choose iPhone above and the Watch asks your iPhone to speak instead.")
                        .font(.footnote)
                }

                Section("Haptic patterns") {
                    Picker("Heart haptic", selection: binding(\.heartHaptic)) {
                        ForEach(NotifierSettings.HapticPattern.allCases, id: \.self) {
                            Text($0.label).tag($0)
                        }
                    }
                    Button("Test heart haptic") { settings.heartHaptic.play() }
                        .accessibilityHint("Plays the chosen heart rate haptic pattern on your wrist")
                    Picker("Encouragement haptic", selection: binding(\.activityHaptic)) {
                        ForEach(NotifierSettings.HapticPattern.allCases, id: \.self) {
                            Text($0.label).tag($0)
                        }
                    }
                    Button("Test encouragement haptic") { settings.activityHaptic.play() }
                        .accessibilityHint("Plays the chosen encouragement haptic pattern on your wrist")
                    Text("Scheduled notification taps are chosen by watchOS; these patterns play for tests and background-wake readings.")
                        .font(.footnote)
                }

                Section("Settings") {
                    Toggle("Heart rate", isOn: binding(\.heartEnabled))
                    Stepper("Every \(settings.heartIntervalMinutes) min",
                            value: binding(\.heartIntervalMinutes), in: 5...240, step: 5)
                    Toggle("Encouragement", isOn: binding(\.activityEnabled))
                    Stepper("Every \(settings.activityIntervalMinutes) min",
                            value: binding(\.activityIntervalMinutes), in: 5...240, step: 5)
                    Toggle("Quiet hours", isOn: binding(\.quietHoursEnabled))
                    if settings.quietHoursEnabled {
                        Text(settings.quietDescription).font(.footnote)
                        Text("Set quiet hours to the minute on your iPhone; they sync here.")
                            .font(.footnote)
                    }
                    Text("Edit encouragement messages on your iPhone; they sync here.")
                        .font(.footnote)
                }

                if !settings.guidedFirstRunDone {
                    Section("First run") {
                        Text("Open Bonitor on your iPhone for guided setup: notifications, Health, voices, haptics and a test. Allow notifications and Health on this Watch too, then add the Bonitor complication to your watch face.")
                            .font(.footnote)
                        Button("Mark first run done") {
                            store.update({ $0.guidedFirstRunDone = true },
                                         source: "editor")
                        }
                    }
                }

                Section("Diagnostics") {
                    Text(state.lastEvent).font(.footnote)
                    Text(connectivity.status).font(.footnote)
                    Text(store.lastSyncDescription).font(.footnote)
                    Text(health.status).font(.footnote)
                    Text("Pending: \(scheduler.pendingCount)").font(.footnote)
                }
            }
            .navigationTitle("Bonitor")
        }
    }

    private var nextText: String {
        let heart = scheduler.nextHeart.map {
            "Heart \($0.formatted(date: .omitted, time: .shortened))"
        } ?? "Heart off"
        let activity = scheduler.nextActivity.map {
            "Encouragement \($0.formatted(date: .omitted, time: .shortened))"
        } ?? "Encouragement off"
        return "\(activity). \(heart)."
    }

    private func binding<T>(_ keyPath: WritableKeyPath<NotifierSettings, T>) -> Binding<T> {
        Binding(
            get: { store.settings[keyPath: keyPath] },
            set: { newValue in store.update({ $0[keyPath: keyPath] = newValue }, source: "editor") }
        )
    }
}
