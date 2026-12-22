import SwiftUI
import SwiftData

/// Central settings screen: reading preferences shortcut, translation manager,
/// notifications, about & attributions. Reached from any tab's toolbar.
struct SettingsView: View {
    @EnvironmentObject private var library: TranslationLibrary
    @ObservedObject private var prefs = ReadingPrefs.shared
    @ObservedObject private var strings = AppStrings.shared
    @State private var showTypography = false
    @State private var showTranslations = false
    @State private var managedSelection = "KJV"

    var body: some View {
        NavigationStack {
            List {
                Section(strings.t("Reading")) {
                    Button {
                        showTypography = true
                    } label: {
                        Label(strings.t("Font, size & spacing"), systemImage: "textformat.size")
                    }
                }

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
            .sheet(isPresented: $showTypography) { TypographySheet(prefs: prefs) }
            .sheet(isPresented: $showTranslations) { TranslationsSheet(selectedCode: $managedSelection) }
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