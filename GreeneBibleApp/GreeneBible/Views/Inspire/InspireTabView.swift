import SwiftUI
import SwiftData

/// Inspire tab: Verse of the Day card + daily reminder scheduling UI.
struct InspireTabView: View {
    @EnvironmentObject private var library: TranslationLibrary
    @EnvironmentObject private var readNavigation: ReadNavigation
    @ObservedObject private var notifications = NotificationService.shared
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ReminderSchedule.timesCSV) private var schedules: [ReminderSchedule]

    @State private var todayVerse: DailyVerse?

    var body: some View {
        NavigationStack {
            List {
                verseSection
                remindersSection
            }
            .navigationTitle("Inspire")
            .task {
                loadTodayVerse()
                notifications.requestAuthorizationIfNeeded { _ in reschedule() }
            }
        }
    }

    // MARK: - Verse of the Day

    private var verseSection: some View {
        Section("Verse of the Day") {
            if let v = todayVerse {
                VStack(alignment: .leading, spacing: 6) {
                    Text(v.refText).font(.headline).foregroundStyle(.indigo)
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
                    .foregroundStyle(.indigo)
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
            Image(systemName: "alarm.fill").foregroundStyle(.indigo)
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