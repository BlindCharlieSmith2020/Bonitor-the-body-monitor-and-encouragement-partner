import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: SettingsStore
    @EnvironmentObject private var connectivity: Connectivity
    @EnvironmentObject private var health: HealthManager
    @EnvironmentObject private var scheduler: NotificationScheduler
    @EnvironmentObject private var speaker: VoiceSpeaker
    @State private var newMessage = ""
    @State private var editingIndex: Int?
    @State private var showingGuidedSetup = false

    private var settings: NotifierSettings { store.settings }

    var body: some View {
        NavigationStack {
            Form {
                statusSection
                heartSection
                activitySection
                messagesSection
                voiceSection
                hapticsSection
                quietSection
                deliverySection
                diagnosticsSection
            }
            .navigationTitle("Bonitor")
            .toolbar { EditButton() }
            .sheet(isPresented: $showingGuidedSetup) {
                GuidedSetupView()
                    .environmentObject(store)
                    .environmentObject(health)
                    .environmentObject(scheduler)
                    .environmentObject(speaker)
            }
            .onAppear {
                if !settings.guidedFirstRunDone { showingGuidedSetup = true }
            }
        }
    }

    private var statusSection: some View {
        Section("Right now") {
            Text((connectivity.snapshotFromWatch ?? health.snapshot).heartRateText)
                .accessibilityLabel((connectivity.snapshotFromWatch ?? health.snapshot).heartRateText)
            Text((connectivity.snapshotFromWatch ?? health.snapshot).activityText)
            Text(connectivity.status).font(.footnote)
            Text(store.lastSyncDescription).font(.footnote)
            Button("Refresh health and resync") {
                Task {
                    await health.refresh()
                    connectivity.send(settings: settings)
                }
            }
            .accessibilityHint("Reads the latest heart rate and activity, then sends settings to your Watch")
        }
    }

    private var heartSection: some View {
        Section("Heart rate notifier") {
            Toggle("Notify my heart rate", isOn: binding(\.heartEnabled))
            Stepper("Every \(settings.heartIntervalMinutes) minutes",
                    value: binding(\.heartIntervalMinutes), in: 5...240, step: 5)
                .accessibilityLabel("Heart rate interval, \(settings.heartIntervalMinutes) minutes")
            Text("The Watch taps your wrist on schedule. When watchOS grants a background wake, the notification carries your latest recorded beats per minute; otherwise it prompts you to tap and hear it. Readings are the latest recorded, not a live medical monitor.")
                .font(.footnote)
        }
    }

    private var activitySection: some View {
        Section("Activity encouragement") {
            Toggle("Encourage me", isOn: binding(\.activityEnabled))
            Stepper("Every \(settings.activityIntervalMinutes) minutes",
                    value: binding(\.activityIntervalMinutes), in: 5...240, step: 5)
                .accessibilityLabel("Encouragement interval, \(settings.activityIntervalMinutes) minutes")
            Button("Test encouragement now") {
                let message = settings.encouragementMessages.first ?? "You've got this, Charlie."
                let filled = health.snapshot.filling(message)
                Task { await scheduler.postNow(title: "Encouragement", body: filled, category: "ACTIVITY") }
                speakIfWanted(filled)
            }
        }
    }

    private var messagesSection: some View {
        Section {
            ForEach(Array(settings.encouragementMessages.enumerated()), id: \.offset) { index, message in
                Button {
                    editingIndex = index
                    newMessage = message
                } label: {
                    Text(message)
                        .multilineTextAlignment(.leading)
                }
                .accessibilityLabel("Message \(index + 1): \(message)")
                .accessibilityHint("Double tap to edit this message")
            }
            .onDelete { offsets in
                store.update({ $0.encouragementMessages.remove(atOffsets: offsets) }, source: "editor")
            }
            .onMove { source, destination in
                store.update({ $0.encouragementMessages.move(fromOffsets: source, toOffset: destination) },
                             source: "editor")
            }
            TextField(editingIndex == nil ? "New encouragement message" : "Edit message",
                      text: $newMessage, axis: .vertical)
                .accessibilityLabel(editingIndex == nil ? "New encouragement message" : "Edit encouragement message")
            Button(editingIndex == nil ? "Add message" : "Save message") {
                let text = newMessage.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { return }
                if let index = editingIndex {
                    store.update({ $0.encouragementMessages[index] = text }, source: "editor")
                } else {
                    store.update({ $0.encouragementMessages.append(text) }, source: "editor")
                }
                newMessage = ""
                editingIndex = nil
            }
            if editingIndex != nil {
                Button("Cancel editing", role: .cancel) {
                    newMessage = ""
                    editingIndex = nil
                }
            }
            Button("Restore starter messages") {
                store.update({ $0.encouragementMessages = NotifierSettings.defaultMessages }, source: "editor")
            }
        } header: {
            Text("Your encouragement messages")
        } footer: {
            Text("Messages rotate in order. Use {steps}, {activeMinutes}, {standHours} or {heartRate} and the app fills in today's numbers when it can. Swipe to delete, use Edit to reorder.")
        }
    }

    private var voiceSection: some View {
        Section {
            Picker("Speak notifications with", selection: binding(\.speakMode)) {
                Text("Off (tap only)").tag(NotifierSettings.SpeakMode.off)
                Text("Watch voice").tag(NotifierSettings.SpeakMode.watchVoice)
                Text("iPhone voice (all 53)").tag(NotifierSettings.SpeakMode.iPhoneVoice)
                Text("Both").tag(NotifierSettings.SpeakMode.both)
            }
            NavigationLink("iPhone voice") {
                VoicePickerView(title: "iPhone voice",
                                selectedIdentifier: binding(\.iPhoneVoiceIdentifier)) { _ in
                    speaker.speak("Hello Charlie, this is your iPhone encouragement voice.",
                                  settings: settings)
                }
            }
            .accessibilityHint("Choose from every voice on this iPhone, including Milktoast and ToBe Said")
            Slider(value: binding(\.voicePitch), in: 0.5...2.0, step: 0.05) {
                Text("Pitch")
            }
            .accessibilityLabel("Voice pitch")
            .accessibilityValue(String(format: "%.2f", settings.voicePitch))
            Slider(value: binding(\.voiceRate), in: 0.25...0.85, step: 0.01) {
                Text("Rate")
            }
            .accessibilityLabel("Voice rate")
            .accessibilityValue(String(format: "%.2f", settings.voiceRate))
            Slider(value: binding(\.voiceVolume), in: 0...1, step: 0.05) {
                Text("Volume")
            }
            .accessibilityLabel("Voice volume")
            Button("Test iPhone voice") {
                speaker.speak("You're doing brilliantly, Charlie. One step, one smile at a time.",
                              settings: settings)
            }
        } header: {
            Text("Voices")
        } footer: {
            Text("Third-party voices like Milktoast and ToBe Said live on iOS and cannot run on Apple Watch. Choose iPhone voice and your Watch asks this iPhone to speak. The Watch voice picker is in the Watch app and lists Apple voices installed on the Watch.")
        }
    }

    private var hapticsSection: some View {
        Section {
            Picker("Heart rate haptic", selection: binding(\.heartHaptic)) {
                ForEach(NotifierSettings.HapticPattern.allCases, id: \.self) {
                    Text($0.label).tag($0)
                }
            }
            Picker("Encouragement haptic", selection: binding(\.activityHaptic)) {
                ForEach(NotifierSettings.HapticPattern.allCases, id: \.self) {
                    Text($0.label).tag($0)
                }
            }
        } header: {
            Text("Haptic patterns")
        } footer: {
            Text("Feel each pattern with the Test haptic buttons in the Watch app. These patterns play for test taps and background-wake heart readings. A scheduled notification's wrist tap is chosen by watchOS and cannot be changed by any app.")
        }
    }

    private var quietSection: some View {
        Section("Quiet and pause") {
            Toggle("Quiet hours", isOn: binding(\.quietHoursEnabled))
            if settings.quietHoursEnabled {
                Picker("Quiet from hour", selection: binding(\.quietStartHour)) {
                    ForEach(0...23, id: \.self) { Text("\($0)").tag($0) }
                }
                Picker("Quiet from minute", selection: binding(\.quietStartMinute)) {
                    ForEach(Array(stride(from: 0, to: 60, by: 5)), id: \.self) {
                        Text(String(format: ":%02d", $0)).tag($0)
                    }
                }
                Picker("Quiet until hour", selection: binding(\.quietEndHour)) {
                    ForEach(0...23, id: \.self) { Text("\($0)").tag($0) }
                }
                Picker("Quiet until minute", selection: binding(\.quietEndMinute)) {
                    ForEach(Array(stride(from: 0, to: 60, by: 5)), id: \.self) {
                        Text(String(format: ":%02d", $0)).tag($0)
                    }
                }
                Text(settings.quietDescription).font(.footnote)
            }
            if settings.isPaused(at: Date()) {
                Button("Resume now") {
                    store.update({ $0.pausedUntil = nil }, source: "editor")
                }
            } else {
                Button("Pause for one hour") {
                    store.update({ $0.pausedUntil = Date().addingTimeInterval(3600) }, source: "editor")
                }
            }
        }
    }

    private var deliverySection: some View {
        Section {
            Picker("Notifications scheduled by", selection: binding(\.delivery)) {
                Text("Watch app").tag(NotifierSettings.Delivery.watchApp)
                Text("iPhone, mirrored to Watch").tag(NotifierSettings.Delivery.iPhoneMirrored)
            }
            Text(scheduler.status).font(.footnote)
        } header: {
            Text("Delivery")
        } footer: {
            Text("Watch app is best. iPhone mirrored is the fallback if the Watch companion cannot be sideloaded with your Apple ID.")
        }
    }

    private var diagnosticsSection: some View {
        Section("Diagnostics") {
            Text(VoiceCatalogue.countDescription())
            Text(health.status).font(.footnote)
            Text("Pending notifications on this iPhone: \(scheduler.pendingCount)")
            Text("Privacy: health data is read on your devices only, never uploaded, never written. No account, no tracking.")
                .font(.footnote)
            Button("Run guided setup again") { showingGuidedSetup = true }
                .accessibilityHint("Step by step: permissions, voices, haptics and a test encouragement")
        }
    }

    private func speakIfWanted(_ text: String) {
        if settings.speakMode == .iPhoneVoice || settings.speakMode == .both {
            speaker.speak(text, settings: settings)
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<NotifierSettings, T>) -> Binding<T> {
        Binding(
            get: { store.settings[keyPath: keyPath] },
            set: { newValue in store.update({ $0[keyPath: keyPath] = newValue }, source: "editor") }
        )
    }
}


/// Guided first run: one plain step at a time, VoiceOver-first.
/// Shown automatically until finished; can be re-run from Diagnostics.
/// Every step can be skipped and changed later in the main form.
struct GuidedSetupView: View {
    @EnvironmentObject private var store: SettingsStore
    @EnvironmentObject private var health: HealthManager
    @EnvironmentObject private var scheduler: NotificationScheduler
    @EnvironmentObject private var speaker: VoiceSpeaker
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var status = "Welcome to Bonitor, Charlie."

    private var settings: NotifierSettings { store.settings }
    private let stepTitles = ["Welcome", "Notifications", "Health",
                              "Voices and haptics", "Test", "Finish"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Step \(step + 1) of \(stepTitles.count): \(stepTitles[step])") {
                    Text(status)
                        .accessibilityLabel(status)
                    stepContent
                }
                Section {
                    if step > 0 {
                        Button("Back") { step -= 1 }
                    }
                    if step < stepTitles.count - 1 {
                        Button("Next step") { step += 1 }
                    } else {
                        Button("Finish guided setup") {
                            store.update({ $0.guidedFirstRunDone = true },
                                         source: "editor")
                            dismiss()
                        }
                    }
                    Button("Skip guided setup", role: .cancel) {
                        store.update({ $0.guidedFirstRunDone = true },
                                     source: "editor")
                        dismiss()
                    }
                }
            }
            .navigationTitle("Guided setup")
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case 0:
            Text("Bonitor taps your wrist with your latest recorded heart rate every \(settings.heartIntervalMinutes) minutes, and encouragement every \(settings.activityIntervalMinutes) minutes. It is a notifier, not a medical monitor.")
        case 1:
            Text("Allow notifications so Bonitor can tap your wrist on schedule. Allow them on the Watch too when it asks.")
            Button("Allow notifications") {
                Task {
                    let granted = await scheduler.requestAuthorisation()
                    status = granted ? "Notifications allowed. Tap Next step."
                        : "Notifications not allowed yet. You can turn them on in Settings, Notifications, Bonitor."
                }
            }
        case 2:
            Text("Allow Health reading so Bonitor can report your latest recorded heart rate, steps, active minutes and stand hours. Read-only, never uploaded.")
            Button("Allow Health reading") {
                Task {
                    await health.requestAuthorisation()
                    status = health.status
                }
            }
            Text(health.snapshot.heartRateText).font(.footnote)
        case 3:
            Text("Choose voices and haptic patterns in the main Bonitor screen: iPhone voice lists all your voices, the Watch app lists Watch voices and has Test haptic buttons. Speak mode is currently \(settings.speakMode.rawValue).")
            Button("Test iPhone voice") {
                speaker.speak("Hello Charlie, this is Bonitor, your body monitor and encourager.",
                              settings: settings)
            }
        case 4:
            Text("Send yourself a test encouragement now. It should appear here and tap your Watch if it is nearby.")
            Button("Send test encouragement") {
                let message = settings.encouragementMessages.first
                    ?? "You've got this, Charlie."
                let filled = health.snapshot.filling(message)
                Task {
                    await scheduler.postNow(title: "Encouragement",
                                            body: filled, category: "ACTIVITY",
                                            haptic: settings.activityHaptic)
                }
                speaker.speak(filled, settings: settings)
                status = "Test sent: \(filled)"
            }
        default:
            Text("All set. Add the Bonitor complication to your watch face for heart rate and next times at a glance. Quiet hours, pause, messages and intervals live in the main screen, and guided setup can be re-run from Diagnostics.")
        }
    }
}
