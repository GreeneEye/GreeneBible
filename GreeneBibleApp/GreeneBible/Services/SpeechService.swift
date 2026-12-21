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

    static var englishVoices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") }
            .sorted { ($0.quality.rawValue > $1.quality.rawValue) ? true :
                      ($0.name == $1.name ? false : $0.name < $1.name) }
    }

    func setVoice(identifier: String?) {
        voiceIdentifier = identifier
        UserDefaults.standard.set(identifier, forKey: "gb.voiceID")
    }

    private var resolvedVoice: AVSpeechSynthesisVoice? {
        if let id = voiceIdentifier,
           let v = AVSpeechSynthesisVoice(identifier: id) { return v }
        return Self.englishVoices.first(where: { $0.quality == .premium }) ?? Self.englishVoices.first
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
        let u = AVSpeechUtterance(string: verse.text)
        u.voice = resolvedVoice
        u.rate = rate
        u.pitchMultiplier = 1.0
        // Small pause at verse boundaries for natural rhythm.
        u.postUtteranceDelay = 0.15
        return u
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