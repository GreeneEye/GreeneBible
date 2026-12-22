import SwiftUI
import SwiftData

/// Inspire tab: Verse of the Day card + daily reminder scheduling UI.
struct InspireTabView: View {
    @EnvironmentObject private var library: TranslationLibrary
    @EnvironmentObject private var readNavigation: ReadNavigation
    @ObservedObject private var notifications = NotificationService.shared
    @ObservedObject private var strings = AppStrings.shared
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ReminderSchedule.timesCSV) private var schedules: [ReminderSchedule]

    @State private var todayVerse: DailyVerse?
    @State private var todayHope: (text: String, refText: String)?

    var body: some View {
        NavigationStack {
            List {
                hopeSection
                verseSection
                remindersSection
            }
            .greeneScrollTheme()
            .navigationTitle(strings.t("Inspire"))
            .task {
                loadHopeQuote()
                loadTodayVerse()
                notifications.requestAuthorizationIfNeeded { _ in reschedule() }
            }
        }
    }

    // MARK: - Today's hope (curated quote, top card)

    private var hopeSection: some View {
        Section(header: Text("A word of hope")) {
            if let q = todayHope {
                VStack(alignment: .leading, spacing: 6) {
                    Text("“\(q.text)”")
                        .font(.system(.body, design: .serif).italic())
                        .foregroundStyle(ReadingPrefs.shared.theme.swiftUIAccent)
                    HStack {
                        Text(q.refText).font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        ShareLink(item: "“\(q.text)”\n— \(q.refText)") {
                            Image(systemName: "square.and.arrow.up").font(.caption)
                        }
                    }
                }
                .padding(.vertical, 4)
            } else {
                Text("Open Read → Translations and make sure a Bible is available.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Verse of the Day

    private var verseSection: some View {
        Section("Verse of the Day") {
            if let v = todayVerse {
                VStack(alignment: .leading, spacing: 6) {
                    Text(v.refText).font(.headline).foregroundStyle(ReadingPrefs.shared.theme.swiftUIAccent)
                    Text("“\(v.text)”").font(.body)
                    HStack(spacing: 18) {
                        Button {
                            readNavigation.pendingRoute = .chapter(bookOrdinal: v.bookOrdinal,
                                                                    chapter: v.chapter,
                                                                    verse: v.verse)
                        } label: {
                            Label("Read in reader", systemImage: "book.fill")
                        }
                        ShareLink(item: "\"\(v.text)\"\n— \(v.refText)") {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(ReadingPrefs.shared.theme.swiftUIAccent)
                }
                .padding(.vertical, 4)
            } else {
                Text("Verse unavailable — open Read → Translations and make sure KJV is available.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Reminders

    private var remindersSection: some View {
        Section(header: Text("Daily reminders"),
                footer: Text("Today's verse arrives as a notification at each time you choose, every day.")) {
            ForEach(schedules) { sched in
                ReminderRow(schedule: sched, onToggle: { reschedule() })
            }
            NavigationLink {
                ReminderTimesView(existingSchedules: schedules, onSaved: { reschedule() })
            } label: {
                Label("Set reminder times", systemImage: "alarm")
            }
        }
    }

    private func loadTodayVerse() {
        let db = library.database(for: "KJV")
            ?? library.items.first(where: { $0.isDownloaded }).flatMap { library.database(for: $0.code) }
        todayVerse = VerseOfDayService.shared.verseOfTheDay(from: db)
    }

    private func loadHopeQuote() {
        let db = library.database(for: "KJV")
            ?? library.items.first(where: { $0.isDownloaded }).flatMap { library.database(for: $0.code) }
        todayHope = HopeQuoteService.shared.todaysQuote(from: db)
    }

    /// Persist current schedule state + rebuild notifications (called after edits,
    /// on authorization, and when the app returns to the foreground elsewhere).
    private func reschedule() {
        let db = library.database(for: "KJV")
        let verse = todayVerse ?? VerseOfDayService.shared.verseOfTheDay(from: db)
        NotificationService.shared.rescheduleAll(schedules: schedules, todayVerse: verse)
    }
}

/// One reminder row with an enable toggle; delete via swipe handled by parent list.
struct ReminderRow: View {
    let schedule: ReminderSchedule
    var onToggle: () -> Void
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        HStack {
            Image(systemName: "alarm.fill").foregroundStyle(ReadingPrefs.shared.theme.swiftUIAccent)
            Text(schedule.times.joined(separator: ", "))
                .font(.body.monospacedDigit())
            Spacer()
            Toggle("", isOn: Binding(
                get: { schedule.isEnabled },
                set: { newValue in
                    schedule.isEnabled = newValue
                    try? modelContext.save()
                    onToggle()
                }
            ))
            .labelsHidden()
        }
    }
}