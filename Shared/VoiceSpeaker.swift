import Foundation
import AVFoundation

/// Voice catalogue + speaker used on both devices.
///
/// Honest platform limits (researched 2026-12-20):
/// - AVSpeechSynthesizer itself is available on watchOS (2.0+), and
///   AVSpeechSynthesisVoice.speechVoices() lists the Apple voices
///   actually installed on that device.
/// - Third-party speech-provider voices (AVSpeechSynthesisProviderAudioUnit,
///   iOS 16 / macOS 13) have no watchOS equivalent. Milktoast, Choirboy,
///   ToBe Said and Charlie's other iPhone voices cannot run on the Watch
///   or appear in its VoiceOver rotor. They CAN speak from the iPhone
///   companion when the Watch asks it to.
/// - Enhanced/Premium Apple voices downloaded for Watch VoiceOver may
///   not all be exposed to third-party apps (reported since watchOS 11),
///   so the picker shows exactly what speechVoices() returns here, with
///   a spoken count in Diagnostics. Download more via Watch Settings >
///   Accessibility > VoiceOver > Speech > Voice, on the charger.
/// - A scheduled local notification cannot run code, so it cannot
///   auto-speak by itself: it taps/haptics and VoiceOver can read it.
///   Speech happens on tap/open, on Test, and when a background wake
///   is granted. That is stated in the app, not hidden.
public enum VoiceCatalogue {
    public struct Entry: Identifiable, Hashable {
        public let identifier: String
        public let name: String
        public let language: String
        public let quality: String
        public var id: String { identifier }
        public var spokenLabel: String { "\(name), \(language), \(quality)" }
    }

    private static func languageRank(_ language: String) -> Int {
        switch language {
        case "en-NZ": return 0
        case "en-AU": return 1
        case "en-GB": return 2
        case "en-IE": return 3
        case "en-US": return 4
        default: return language.hasPrefix("en") ? 5 : 6
        }
    }

    public static func entries() -> [Entry] {
        AVSpeechSynthesisVoice.speechVoices().map { voice in
            Entry(identifier: voice.identifier,
                  name: voice.name,
                  language: voice.language,
                  quality: voice.quality == .premium ? "Premium"
                         : voice.quality == .enhanced ? "Enhanced" : "Standard")
        }.sorted {
            let a = languageRank($0.language), b = languageRank($1.language)
            if a != b { return a < b }
            if $0.language != $1.language { return $0.language < $1.language }
            return $0.name < $1.name
        }
    }

    public static func countDescription() -> String {
        let all = entries()
        let english = all.filter { $0.language.hasPrefix("en") }.count
        return "\(all.count) voices available to this app on this device, \(english) English"
    }
}

public final class VoiceSpeaker: NSObject, ObservableObject {
    private let synthesizer = AVSpeechSynthesizer()
    @Published public private(set) var lastSpoken: String = ""

    public override init() {
        super.init()
        synthesizer.delegate = self
    }

    public func speak(_ text: String, settings: NotifierSettings) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        #if os(iOS)
        // Duck other audio briefly; background-audio mode lets the
        // companion answer a Watch speak request while locked.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio,
                                 options: [.duckOthers, .mixWithOthers])
        try? session.setActive(true)
        #endif
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: clean)
        #if os(watchOS)
        let identifier = settings.watchVoiceIdentifier
        #else
        let identifier = settings.iPhoneVoiceIdentifier
        #endif
        if let identifier = identifier,
           let voice = AVSpeechSynthesisVoice(identifier: identifier) {
            utterance.voice = voice
        } else {
            utterance.voice = AVSpeechSynthesisVoice(language: "en-NZ")
                ?? AVSpeechSynthesisVoice(language: "en-AU")
                ?? AVSpeechSynthesisVoice(language: "en-GB")
        }
        utterance.pitchMultiplier = Float(settings.voicePitch)
        utterance.rate = Float(settings.voiceRate)
        utterance.volume = Float(settings.voiceVolume)
        lastSpoken = clean
        synthesizer.speak(utterance)
    }

    public func stop() { synthesizer.stopSpeaking(at: .immediate) }
}

extension VoiceSpeaker: AVSpeechSynthesizerDelegate {
    public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                  didFinish utterance: AVSpeechUtterance) {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(
            false, options: [.notifyOthersOnDeactivation])
        #endif
    }
}
