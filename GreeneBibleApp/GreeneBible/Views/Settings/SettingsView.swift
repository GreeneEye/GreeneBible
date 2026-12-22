import SwiftUI
import SwiftData

/// Central settings screen: reading preferences shortcut, translation manager,
/// notifications, about & attributions. Reached from any tab's toolbar.
struct SettingsView: View {
    @EnvironmentObject private var library: TranslationLibrary
    @EnvironmentObject private var speech: SpeechService
    @ObservedObject private var prefs = ReadingPrefs.shared
    @ObservedObject private var strings = AppStrings.shared
    /// Observe the neural engine so the Audio section updates the instant it finishes
    /// loading (or fails) — previously the UI was frozen on stale state.
    @ObservedObject private var neural = NeuralVoiceService.shared
    @State private var showTranslations = false
    @State private var managedSelection = "KJV"

    var body: some View {
        NavigationStack {
            List {
                appearanceSection
                readingSection
                audioSection

                Section(strings.t("Language")) {
                    Picker(strings.t("Language"), selection: $strings.language) {
                        ForEach(UILanguage.allCases) { lang in
                            Text(lang.nativeName).tag(lang)
                        }
                    }
                    .pickerStyle(.menu)
                }

                Section(strings.t("Translations")) {
                    Button {
                        showTranslations = true
                    } label: {
                        HStack {
                            Label("Manage translations", systemImage: "character.book.closed")
                            Spacer()
                            Text("\(library.items.filter { $0.isDownloaded }.count) of \(library.items.count)")
                                .foregroundStyle(.secondary)
                                .font(.caption)
                        }
                    }
                }

                Section("Reminders") {
                    NavigationLink {
                        // Reuse the Inspire tab's reminder editor by pointing at it.
                        ReminderTimesSettingsHost()
                    } label: {
                        Label("Daily verse reminders", systemImage: "alarm")
                    }
                }

                Section("About") {
                    HStack {
                        Text("Version").foregroundStyle(.secondary)
                        Spacer()
                        Text(appVersion)
                    }
                    Text("Scripture texts are public domain. Lexicon data adapted from open sources with attribution.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .greeneScrollTheme()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showTranslations) { TranslationsSheet(selectedCode: $managedSelection) }
        }
    }

    // MARK: - Appearance (theme picker lives here now, not in a sheet)

    private var appearanceSection: some View {
        Section(header: Text("Theme")) {
            Picker("Appearance", selection: $prefs.theme) {
                ForEach(ThemeKind.pickerOrder) { kind in
                    Text(kind.label).tag(kind)
                }
            }
            .pickerStyle(.segmented)

            ThemePreviewStrip(prefs: prefs)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
    }

    // MARK: - Reading (typography with live preview; fonts open a browser push)

    private var readingSection: some View {
        Section(header: Text("Reading")) {
            TypographyPreview(prefs: prefs)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .padding(.vertical, 2)

            NavigationLink {
                FontBrowserView(prefs: prefs)
            } label: {
                HStack {
                    Label("Font", systemImage: "textformat")
                    Spacer()
                    Text(prefs.fontFamily.isEmpty ? "Default" : prefs.fontFamily)
                        .foregroundStyle(.secondary)
                        .font(.caption)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
            }

            VStack(alignment: .leading) {
                HStack { Text("Font size"); Spacer(); Text("\(Int(prefs.fontSize)) pt").foregroundStyle(.secondary) }
                Slider(value: $prefs.fontSize, in: 12...40, step: 1)
            }
            VStack(alignment: .leading) {
                HStack { Text("Line height"); Spacer(); Text(String(format: "%.2f×", prefs.lineSpacingMultiplier)).foregroundStyle(.secondary) }
                Slider(value: $prefs.lineSpacingMultiplier, in: 0.9...2.5, step: 0.05)
            }
            VStack(alignment: .leading) {
                HStack { Text("Letter spacing"); Spacer(); Text(String(format: "%.1f pt", prefs.kerning)).foregroundStyle(.secondary) }
                Slider(value: $prefs.kerning, in: -2...5, step: 0.5)
            }
            VStack(alignment: .leading) {
                HStack { Text("Verse spacing"); Spacer(); Text("\(Int(prefs.verseGap)) pt").foregroundStyle(.secondary) }
                Slider(value: $prefs.verseGap, in: 0...40, step: 2)
            }

            Toggle("Show verse numbers", isOn: $prefs.showVerseNumbers)
            Toggle("One verse per line", isOn: $prefs.splitVerses)
        }
    }

    // MARK: - Audio (voice/speed moved out of the reader bar)

    private var audioSection: some View {
        Section(header: Text("Audio")) {
            VStack(alignment: .leading) {
                HStack { Text("Reading speed"); Spacer(); Text(String(format: "%.1f×", Double(speech.rate))).foregroundStyle(.secondary) }
                Slider(value: Binding(get: { Double(speech.rate) }, set: { speech.setRate(Float($0)) }), in: 0.2...0.7)
                    .accessibilityLabel("Reading speed")
            }

            // Greene Voice is the program default and headline option. A toggle turns it
            // on/off; turning it off falls back to the device voice (never silence).
            Toggle(isOn: $speech.useNeuralVoice) {
                Label("Greene Voice (AI)", systemImage: "person.wave.2")
            }

            // Engine state machine, driven by observed `neural` so the UI refreshes
            // when loading finishes or fails:
            //   not downloaded  → Download button
            //   building        → spinner
            //   ready           → speaker picker (each tap plays a preview)
            //   failed          → Retry / Re-download button
            if neural.isBuildingEngine {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Preparing Greene Voice…").foregroundStyle(.secondary).font(.caption)
                }
            } else if !neural.isEngineReady {
                Button {
                    Task { await downloadGreeneVoice() }
                } label: {
                    HStack {
                        Label(neural.engineFailed ? "Retry / Re-download Greene Voice" : "Download Greene Voice",
                              systemImage: neural.engineFailed ? "arrow.triangle.2.circlepath" : "arrow.down.circle")
                        if speech.neuralDownloadProgress != nil { Spacer(); ProgressView().scaleEffect(0.7) }
                    }
                }
                .disabled(speech.neuralDownloadProgress != nil)
            } else if speech.useNeuralVoice {
                // Speaker picker for the active Greene Voice — tapping plays a preview clip.
                Picker("Speaker", selection: Binding(
                    get: { speech.neuralSpeakerIndex },
                    set: { idx in speech.neuralSpeakerIndex = idx; speech.previewNeuralSpeaker(idx) })) {
                    ForEach(Array(NeuralVoiceService.voiceNames.enumerated()), id: \.offset) { idx, name in
                        Text(AudioSettingsHelpers.speakerLabel(name)).tag(idx)
                    }
                }
                .pickerStyle(.menu)
            }

            // Device voices remain selectable as a fallback; each choice plays a sample.
            Picker("Device voice", selection: Binding(
                get: { speech.voiceIdentifier ?? "" },
                set: { id in if !id.isEmpty { speech.setVoice(identifier: id); speech.previewVoice(identifier: id) } })) {
                ForEach(SpeechService.englishVoices, id: \.identifier) { v in
                    Text("\(v.name) · \(SpeechService.tierLabel(for: v))").tag(v.identifier)
                }
            }
            .pickerStyle(.menu)
        }
    }

    private func downloadGreeneVoice() async {
        await withCheckedContinuation { cont in
            speech.downloadNeuralVoice { _ in cont.resume() }
        }
    }

    private var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        return "v\(v)"
    }
}

/// Small host so Settings can present the reminder time editor without duplicating logic.
struct ReminderTimesSettingsHost: View {
    @Query(sort: \ReminderSchedule.timesCSV) private var schedules: [ReminderSchedule]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ReminderTimesView(existingSchedules: schedules, onSaved: { })
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Close") { dismiss() }
                    }
                }
        }
    }
}