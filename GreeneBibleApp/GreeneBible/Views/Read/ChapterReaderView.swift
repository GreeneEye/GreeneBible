import SwiftUI
import AVFoundation

/// Full-screen chapter reader: scripture text + typography toolbar + audio player bar.
struct ChapterReaderView: View {
    let bookOrdinal: Int
    let chapter: Int
    let translationCode: String
    /// When set, the view scrolls to and highlights this verse on load (search results).
    var targetVerse: Int? = nil

    @EnvironmentObject private var library: TranslationLibrary
    @EnvironmentObject private var speech: SpeechService
    @ObservedObject private var prefs = ReadingPrefs.shared

    @State private var verses: [Verse] = []
    @State private var bookName = ""
    @State private var showTypography = false
    @State private var isLoading = true
    /// Verse index currently highlighted by speech (bound into ReaderTextView).
    @State private var highlightedIndex: Int?

    var body: some View {
        VStack(spacing: 0) {
            if isLoading {
                ProgressView("Loading chapter…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if verses.isEmpty {
                ContentUnavailableView("Chapter not found", systemImage: "book.closed")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ReaderTextView(verses: verses, prefs: prefs, highlightedVerseIndex: $highlightedIndex) { idx in
                    // Tap a verse -> listen from here (or jump if already playing).
                    if speech.hasLoadedVerses || speech.isSpeaking {
                        speech.jumpTo(idx)
                    } else {
                        speech.playChapter(verses, fromIndex: idx)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            AudioPlayerBar(verses: verses, highlightedIndex: $highlightedIndex)
        }
        .greeneScrollTheme()
        .navigationTitle("\(bookName) \(chapter)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showTypography = true
                } label: {
                    Image(systemName: "textformat")
                }
                .accessibilityLabel("Reading settings")
            }
        }
        .sheet(isPresented: $showTypography) {
            TypographySheet(prefs: prefs)
        }
        .task { await loadChapter() }
        .onDisappear { speech.stop() }
        // Keep the reader highlight in sync with the active spoken verse.
        .onChange(of: speech.currentVerseIndex) { newValue in
            highlightedIndex = newValue
        }
    }

    private func loadChapter() async {
        guard let db = library.database(for: translationCode) else { isLoading = false; return }
        let result: ([Verse], String) = await Task.detached(priority: .userInitiated) {
            (db.verses(bookOrdinal: bookOrdinal, chapter: chapter),
             BibleBooks.table.first(where: { $0.0 == bookOrdinal })?.1 ?? "")
        }.value
        verses = result.0
        bookName = result.1
        isLoading = false

        // If we were routed here with a target verse (e.g. from search), highlight it.
        if let tv = targetVerse {
            highlightedIndex = verses.firstIndex(where: { $0.verse == tv })
        }
    }
}

/// Bottom bar with play/pause, stop, rate + voice controls for read-aloud.
struct AudioPlayerBar: View {
    let verses: [Verse]
    @Binding var highlightedIndex: Int?
    @EnvironmentObject private var speech: SpeechService

    /// True when a Premium/Siri-class voice is active (badge + default tint).
    private var selectedVoiceIsPremium: Bool {
        guard let v = AVSpeechSynthesisVoice(identifier: speech.voiceIdentifier ?? "") else { return false }
        return v.quality == .premium || v.identifier.lowercased().contains("siri")
    }

    /// Icon tint: olive when the AI (or premium) voice is active, neutral otherwise.
    private var voiceIconTint: Color {
        if speech.useNeuralVoice && NeuralVoiceService.shared.isEngineReady {
            return ReadingPrefs.shared.theme.swiftUIAccent
        }
        return selectedVoiceIsPremium ? ReadingPrefs.shared.theme.swiftUIAccent : Color.primary
    }

    /// Kicks off the one-time neural model download (~146 MB), then flips the engine on.
    private func downloadGreeneVoice() async {
        await withCheckedContinuation { continuation in
            speech.downloadNeuralVoice { ok in
                if !ok {
                    // Surface failure via the player bar's error text path; caller can retry.
                }
                continuation.resume()
            }
        }
    }

    /// Human-friendly label for a Kokoro speaker id (e.g., "af_heart" → "Female · Heart").
    private func speakerLabel(_ id: String) -> String {
        let map: [String: String] = [
            "af_heart": "Heart", "af_bella": "Bella", "af_nicole": "Nicole", "af_sky": "Sky",
            "am_adam": "Adam", "am_michael": "Michael", "bf_emma": "Emma", "bf_isabella": "Isabella",
            "bm_george": "George", "bm_lewis": "Lewis",
        ]
        let friendly = map[id.lowercased()] ?? id
        let prefix = id.hasPrefix("a") ? "Female · " : "Male · "
        return prefix + friendly
    }

    var body: some View {
        VStack(spacing: 6) {
            if let idx = speech.currentVerseIndex, verses.indices.contains(idx) {
                Text("Reading verse \(idx + 1) of \(verses.count)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 20) {
                Button {
                    speech.stop()
                } label: {
                    Image(systemName: "stop.fill")
                }
                .accessibilityLabel("Stop reading aloud")
                .disabled(!speech.isSpeaking)

                Button {
                    if speech.isSpeaking && !speech.isPaused {
                        speech.pause()
                    } else if speech.isPaused {
                        speech.resume()
                    } else {
                        speech.playChapter(verses, fromIndex: highlightedIndex ?? 0)
                    }
                } label: {
                    Image(systemName: speech.isSpeaking && !speech.isPaused ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 38))
                }
                .accessibilityLabel(speech.isSpeaking && !speech.isPaused ? "Pause reading aloud" : "Play chapter aloud")
                .disabled(verses.isEmpty)

                Button {
                    // Skip to next verse while playing.
                    if let cur = speech.currentVerseIndex, cur + 1 < verses.count {
                        speech.playChapter(verses, fromIndex: cur + 1)
                    }
                } label: {
                    Image(systemName: "forward.fill")
                }
                .accessibilityLabel("Skip to next verse")
                .disabled(!speech.isSpeaking || (speech.currentVerseIndex ?? -1) >= verses.count - 1)
            }

            HStack {
                Text("Speed").font(.caption).foregroundStyle(.secondary)
                Slider(value: Binding(get: { Double(speech.rate) }, set: { speech.setRate(Float($0)) }), in: 0.2...0.7)
                    .frame(width: 140)
                    .accessibilityLabel("Reading speed")
                    .accessibilityValue(String(format: "%.1f times normal", Double(speech.rate)))
                Menu {
                    Section(header: Text("Greene Voice (AI)")) {
                        if !NeuralVoiceService.shared.isEngineReady {
                            Button {
                                Task { await downloadGreeneVoice() }
                            } label: {
                                HStack {
                                    Text(speech.neuralDownloadProgress != nil ? "Downloading model…" : "Download Greene Voice")
                                    Spacer()
                                    Image(systemName: "arrow.down.circle")
                                        .font(.caption2)
                                }
                            }
                            .disabled(speech.neuralDownloadProgress != nil)
                        } else {
                            Button {
                                speech.useNeuralVoice.toggle()
                            } label: {
                                HStack {
                                    Text("Greene Voice (AI)")
                                    Spacer()
                                    Image(systemName: speech.useNeuralVoice ? "checkmark.circle.fill" : "circle")
                                        .font(.caption2)
                                }
                            }
                            // 11 Kokoro speakers (af_heart, af_bella, …) — pick the voice.
                            Section(header: Text("Greene Voice speaker")) {
                                ForEach(Array(NeuralVoiceService.voiceNames.enumerated()), id: \.offset) { idx, name in
                                    Button {
                                        speech.neuralSpeakerIndex = idx
                                        speech.useNeuralVoice = true
                                    } label: {
                                        HStack {
                                            Text(speakerLabel(name))
                                            Spacer()
                                            if speech.neuralSpeakerIndex == idx && speech.useNeuralVoice {
                                                Image(systemName: "checkmark").font(.caption2)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Section(header: Text("Device voices")) {
                        ForEach(SpeechService.englishVoices, id: \.identifier) { v in
                            Button {
                                speech.useNeuralVoice = false
                                speech.setVoice(identifier: v.identifier)
                            } label: {
                                HStack {
                                    Text(v.name)
                                    Spacer()
                                    // Quality tier tag: Siri/Premium voices sound far
                                    // more natural than the old compact defaults.
                                    Text(SpeechService.tierLabel(for: v))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "person.wave.2")
                        .foregroundStyle(voiceIconTint)
                }
                .accessibilityLabel("Choose voice — Greene Voice AI or device voices")
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }
}