import SwiftUI

/// Voice picker listing exactly what this device offers the app.
/// On iPhone that includes Charlie's third-party provider voices;
/// on the Watch it is Apple voices installed on the Watch only.
public struct VoicePickerView: View {
    public let title: String
    @Binding public var selectedIdentifier: String?
    public let onTest: (String?) -> Void

    public init(title: String, selectedIdentifier: Binding<String?>,
                onTest: @escaping (String?) -> Void) {
        self.title = title
        self._selectedIdentifier = selectedIdentifier
        self.onTest = onTest
    }

    public var body: some View {
        let entries = VoiceCatalogue.entries()
        List {
            Section {
                Button {
                    selectedIdentifier = nil
                    onTest(nil)
                } label: {
                    HStack {
                        Text("Automatic (en-NZ, then en-AU, then en-GB)")
                        Spacer()
                        if selectedIdentifier == nil { Image(systemName: "checkmark") }
                    }
                }
                .accessibilityLabel("Automatic voice, New Zealand English first")
                .accessibilityHint("Double tap to select and hear a test")
            } header: {
                Text(VoiceCatalogue.countDescription())
            }
            Section("Voices on this device") {
                ForEach(entries) { entry in
                    Button {
                        selectedIdentifier = entry.identifier
                        onTest(entry.identifier)
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(entry.name)
                                Text("\(entry.language) · \(entry.quality)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if selectedIdentifier == entry.identifier {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                    .accessibilityLabel(entry.spokenLabel)
                    .accessibilityHint("Double tap to select \(entry.name) and hear a test")
                    .accessibilityAddTraits(selectedIdentifier == entry.identifier ? [.isSelected] : [])
                }
            }
        }
        .navigationTitle(title)
    }
}
