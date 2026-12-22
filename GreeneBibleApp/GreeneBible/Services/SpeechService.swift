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

    /// Which engine renders speech: on-device neural Kokoro via sherpa-onnx is the
    /// program default ("Greene Voice"); built-in AVSpeechSynthesizer is the fallback.
    /// Defaults to ON for fresh installs (never persisted as false unless user chose it).
    @Published var useNeuralVoice: Bool = UserDefaults.standard.object(forKey: "gb.useNeuralVoice") == nil
        ? true
        : UserDefaults.standard.bool(forKey: "gb.useNeuralVoice") {
        didSet { UserDefaults.standard.set(useNeuralVoice, forKey: "gb.useNeuralVoice") }
    }

    // MARK: - Voice preview clips

    /// Short phrase spoken as an audible sample whenever the user picks a voice,
    /// so they can hear it before committing to it.
    static let previewPhrase = "This is how I will read the Scriptures aloud to you."

    /// Plays a device (AVSpeechSynthesizer) sample in the given voice. Cancels any
    /// clip currently playing so previews don't overlap. Used by the Device-voice picker.
    func previewVoice(identifier: String?) {
        synthesizer.stopSpeaking(at: .immediate)   // never stack two clips
        guard let voice = identifier.flatMap({ AVSpeechSynthesisVoice(identifier: $0) })
                ?? Self.englishVoices.first else { return }
        // Ensure an active playback session so the sample is audible on-device
        // (mirrors what the neural engine does in ensurePlaybackReady).
        try? AVAudioSession.sharedInstance().setActive(true, options: [.notifyOthersOnDeactivation])
        let u = AVSpeechUtterance(string: Self.previewPhrase)
        u.voice = voice
        u.rate = rate > 0 ? rate : 0.45
        u.pitchMultiplier = pitchMultiplier
        synthesizer.speak(u)
    }

    /// Plays a neural (Greene Voice) sample for the chosen speaker. Falls back to the
    /// device-voice preview if the engine isn't ready yet. Used by the Greene-Voice picker.
    func previewNeuralSpeaker(_ index: Int) {
        guard NeuralVoiceService.shared.isEngineReady else {
            previewVoice(identifier: voiceIdentifier)
            return
        }
        NeuralVoiceService.shared.speak(text: Self.previewPhrase, sid: index, speed: 1.0,
                                         onFinished: {}, onFailed: { [weak self] in
                                            self?.previewVoice(identifier: nil)
                                        })
    }

    private var neuralEngine: NeuralVoiceService { .shared }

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

        if useNeuralVoice && neuralEngine.isEngineReady {
            let text = Self.splitIntoPhrases(verses[index].text).joined(separator: " ")
            let speed = rateToNeuralSpeed(rate)
            let sid = neuralSpeakerId

            // 1) CONSUME FIRST: if the previous verse's playback warmed this verse's
            //    audio (prepareNext ran while it played), start instantly — no wait.
            if let clip = neuralEngine.takePrepared(matchingText: text, sid: sid, speed: speed) {
                neuralEngine.play(clip, onFinished: advanceCallback(index), onFailed: deviceFallbackCallback(index))
                prepareAheadIfNeeded(from: index, speed: speed, sid: sid)
                return
            }

            // 2) Cold buffer (first verse, jump, stale clip): synthesize now.
            neuralEngine.speak(text: text, sid: sid, speed: speed,
                               onFinished: advanceCallback(index), onFailed: deviceFallbackCallback(index))
            prepareAheadIfNeeded(from: index, speed: speed, sid: sid)
        } else {
            synthesizer.speak(makeUtterance(for: verses[index]))
        }
    }

    /// Warm the NEXT verse's audio while THIS one plays. Called AFTER consuming any
    /// warmed clip for the current verse — ordering matters: prepping too early would
    /// overwrite the very buffer we're about to use.
    private func prepareAheadIfNeeded(from index: Int, speed: Float, sid: Int) {
        guard index + 1 < verses.count else { return }
        let nextText = Self.splitIntoPhrases(verses[index + 1].text).joined(separator: " ")
        neuralEngine.prepareNext(text: nextText, sid: sid, speed: speed)
    }

    /// Shared "verse finished → continue chapter" callback.
    private func advanceCallback(_ index: Int) -> () -> Void {
        { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.isSpeaking else { return }
                self.speakNext(from: index + 1)
            }
        }
    }

    /// Shared failure callback: read just THIS verse with the device voice and keep
    /// Greene Voice enabled — a transient glitch must never disable it for good.
    private func deviceFallbackCallback(_ index: Int) -> (() -> Void)? {
        { [weak self] in
            guard let self, self.isSpeaking else { return }
            NSLog("GreeneBible: neural synthesis failed for verse \(index) — using device voice for this verse only")
            self.speakVerseWithDeviceVoice(at: index)
        }
    }

    /// Speaks a single verse with the device voice, then continues the chapter on
    /// completion via the synthesizer's didFinish delegate. Used as the non-destructive
    /// fallback when Greene Voice can't render one verse — keeps the user's preference intact.
    private func speakVerseWithDeviceVoice(at index: Int) {
        guard verses.indices.contains(index) else { finish(); return }
        let utterance = makeUtterance(for: verses[index])
        synthesizer.speak(utterance)
    }

    /// Neural models prefer rates near 1.0; map the 0.2...0.7 UI range onto it.
    private func rateToNeuralSpeed(_ uiRate: Float) -> Float {
        max(0.6, min(1.6, uiRate * 2.4))
    }

    /// Selected neural speaker (persisted), defaulting to the first voice.
    @Published var neuralSpeakerIndex: Int = UserDefaults.standard.integer(forKey: "gb.neuralSpeaker") {
        didSet { UserDefaults.standard.set(neuralSpeakerIndex, forKey: "gb.neuralSpeaker") }
    }
    private var neuralSpeakerId: Int { max(0, min(neuralSpeakerIndex, NeuralVoiceService.voiceNames.count - 1)) }

    func pause() {
        guard synthesizer.isSpeaking else { return }
        synthesizer.pauseSpeaking(at: .immediate)
        isPaused = true
    }

    /// Speak exactly one verse and then stop (used by the long-press menu's
    /// "Read this verse"). Routes through whichever engine is active.
    func readVerseOnly(_ text: String) {
        stop()
        isSpeaking = true
        let phrase = Self.splitIntoPhrases(text).joined(separator: " ")
        if useNeuralVoice && neuralEngine.isEngineReady {
            neuralEngine.speak(text: phrase.isEmpty ? text : phrase,
                               sid: neuralSpeakerId, speed: rateToNeuralSpeed(rate),
                               onFinished: {})
        } else {
            let u = AVSpeechUtterance(string: phrase.isEmpty ? text : phrase)
            u.voice = resolvedVoice
            u.rate = rate
            synthesizer.speak(u)
        }
    }

    func resume() {
        guard synthesizer.isPaused else { return }
        synthesizer.continueSpeaking()
        isPaused = false
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        NeuralVoiceService.shared.stopSpeaking()
        NeuralVoiceService.shared.clearPrepared()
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