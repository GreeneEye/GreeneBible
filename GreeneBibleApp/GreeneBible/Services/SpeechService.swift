import Foundation
import AVFoundation

/// Text-to-speech service over AVSpeechSynthesizer (built into iOS, offline, free).
/// Speaks a chapter verse-by-verse so the UI can highlight the active verse.
@MainActor
final class SpeechService: NSObject, ObservableObject {
    @Published var isSpeaking = false
    @Published var isPaused = false
    @Published var currentVerseIndex: Int? = nil
    @Published var rate: Float = 0.5          // AVSpeechUtteranceDefaultSpeechRate ≈ 0.5
    /// Slight pitch offset for warmth; 1.0 = neutral. Persisted with the others.
    @Published var pitchMultiplier: Float = UserDefaults.standard.object(forKey: "gb.speechPitch") as? Float ?? 1.02 {
        didSet { UserDefaults.standard.set(pitchMultiplier, forKey: "gb.speechPitch") }
    }
    @Published var voiceIdentifier: String? = UserDefaults.standard.string(forKey: "gb.voiceID")

    private let synthesizer = AVSpeechSynthesizer()
    private var verses: [Verse] = []
    private var startIndex = 0

    /// Whether a chapter is loaded and ready for playback controls.
    var hasLoadedVerses: Bool { !verses.isEmpty }

    /// Called whenever the active verse changes (for reader highlighting + auto-scroll).
    var onActiveVerseChanged: ((Int?) -> Void)?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    // MARK: - Voice selection

    /// English voices sorted by naturalness: Premium (Siri-class) first, then
    /// Enhanced, then Standard. The picker shows a tier tag so users can tell
    /// the good ones from the old robotic defaults.
    static var englishVoices: [AVSpeechSynthesisVoice] {
        let qualityRank: (AVSpeechSynthesisVoiceQuality) -> Int = { q in
            switch q {
            case .premium: return 2   // Siri / neural-class voices
            case .enhanced: return 1  // modern enhanced voices
            default: return 0         // legacy compact voices — last resort
            }
        }
        let all = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") }
        return all.sorted { a, b in
            let qa = qualityRank(a.quality), qb = qualityRank(b.quality)
            if qa != qb { return qa > qb }
            // Prefer Siri voices within the same tier (they sound most natural).
            let asiri = a.identifier.lowercased().contains("siri")
            let bsiri = b.identifier.lowercased().contains("siri")
            if asiri != bsiri { return asiri }
            return a.name < b.name
        }
    }

    /// Human-readable tier suffix for the voice menu, e.g. "Siri (Premium)".
    static func tierLabel(for voice: AVSpeechSynthesisVoice) -> String {
        switch voice.quality {
        case .premium:  return voice.identifier.lowercased().contains("siri") ? "Siri · Premium" : "Premium"
        case .enhanced: return "Enhanced"
        default:        return "Standard"
        }
    }

    func setVoice(identifier: String?) {
        voiceIdentifier = identifier
        UserDefaults.standard.set(identifier, forKey: "gb.voiceID")
    }

    private var resolvedVoice: AVSpeechSynthesisVoice? {
        if let id = voiceIdentifier,
           let v = AVSpeechSynthesisVoice(identifier: id) { return v }
        // Default: best available Siri/Premium English voice.
        return Self.englishVoices.first ?? AVSpeechSynthesisVoice.speechVoices().first
    }

    func setRate(_ value: Float) {
        rate = max(0.1, min(0.75, value))
        UserDefaults.standard.set(rate, forKey: "gb.speechRate")
    }

    // MARK: - Playback control

    /// Speak the given verses starting at `startIndex` (verse-by-verse queue).
    func playChapter(_ vv: [Verse], fromIndex start: Int = 0) {
        guard !vv.isEmpty else { return }
        stop()
        verses = vv
        startIndex = max(0, min(start, vv.count - 1))
        isSpeaking = true
        isPaused = false
        speakNext(from: startIndex)
    }

    private func makeUtterance(for verse: Verse) -> AVSpeechUtterance {
        // Phrasing pass: re-punctuate at clause boundaries so the synthesizer
        // breathes naturally (commas = short pauses, periods = full stops)
        // instead of delivering one flat run-on.
        let text = Self.splitIntoPhrases(verse.text).joined(separator: " ")
        let u = AVSpeechUtterance(string: text.isEmpty ? verse.text : text)
        u.voice = resolvedVoice
        u.rate = rate
        u.pitchMultiplier = pitchMultiplier
        // Gentle gap before the next verse starts.
        u.postUtteranceDelay = 0.30
        return u
    }

    /// Splits text into speech phrases at sentence/phrase punctuation, keeping
    /// conjunctions attached to what follows them ("but he said," stays with next).
    static func splitIntoPhrases(_ text: String) -> [String] {
        let parts = text.components(separatedBy: CharacterSet(charactersIn: ";:.!?"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        // Reattach trailing punctuation so the synthesizer's phrase cadence
        // matches written rhythm (comma = short breath, period = full stop).
        return parts.enumerated().map { idx, part in
            idx < parts.count - 1 ? part + "," : part + "."
        }
    }

    private func speakNext(from index: Int) {
        guard isSpeaking, index < verses.count else { finish(); return }
        currentVerseIndex = index
        onActiveVerseChanged?(index)
        synthesizer.speak(makeUtterance(for: verses[index]))
    }

    func pause() {
        guard synthesizer.isSpeaking else { return }
        synthesizer.pauseSpeaking(at: .immediate)
        isPaused = true
    }

    func resume() {
        guard synthesizer.isPaused else { return }
        synthesizer.continueSpeaking()
        isPaused = false
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
        isPaused = false
        currentVerseIndex = nil
        verses = []
        onActiveVerseChanged?(nil)
    }

    /// Jump playback to a specific verse (e.g. tap-to-listen-from-here).
    func jumpTo(_ index: Int) {
        guard isSpeaking || !verses.isEmpty else { return }
        stop()
        isSpeaking = true
        speakNext(from: index)
    }

    private func finish() {
        isSpeaking = false
        isPaused = false
        currentVerseIndex = nil
        onActiveVerseChanged?(nil)
    }
}

extension SpeechService: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            guard self.isSpeaking else { return }
            let next = (self.currentVerseIndex ?? -1) + 1
            self.speakNext(from: next)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        // Cancellation handled via stop(); nothing to do here.
    }
}