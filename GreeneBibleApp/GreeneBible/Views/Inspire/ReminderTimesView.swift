import SwiftUI
import SwiftData

/// Editor for daily reminder times. The user manages one shared schedule row:
/// add/remove times, then save — the parent (InspireTabView) reschedules notifications.
struct ReminderTimesView: View {
    var existingSchedules: [ReminderSchedule]
    /// Called after saving so the parent can reschedule notifications with fresh data.
    var onSaved: () -> Void = {}
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var times: [String] = []
    @State private var newTime = "09:00"

    var body: some View {
        List {
            Section {
                ForEach(Array(times.enumerated()), id: \.offset) { idx, t in
                    HStack {
                        Text(t).font(.title3.monospacedDigit())
                        Spacer()
                        Button { times.remove(at: idx) } label: {
                            Image(systemName: "minus.circle.fill").foregroundStyle(.red)
                        }
                    }
                }
                HStack {
                    TextField("HH:mm", text: $newTime)
                        .keyboardType(.numbersAndPunctuation)
                        .font(.title3.monospacedDigit())
                    Button("Add") {
                        if validate(newTime), !times.contains(newTime) { times.append(newTime) }
                        newTime = "09:00"
                    }
                    .disabled(!validate(newTime))
                }
            } footer: {
                Text("Times are local to this device and repeat every day. Today's verse is sent at each time.")
            }
        }
        .greeneScrollTheme()
        .navigationTitle("Reminder times")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
                    .disabled(times.isEmpty)
            }
        }
        .onAppear { seedFromExisting() }
    }

    private func seedFromExisting() {
        if times.isEmpty {
            // Merge every existing schedule's times into one editable list.
            times = Array(Set(existingSchedules.flatMap(\.times))).sorted()
            if times.isEmpty { times = ["08:30"] }
        }
    }

    private func save() {
        // Replace all schedules with a single normalized row, then let the parent reschedule.
        for s in existingSchedules { modelContext.delete(s) }
        let cleaned = Array(Set(times)).sorted()
        if !cleaned.isEmpty {
            modelContext.insert(ReminderSchedule(timesCSV: cleaned.joined(separator: ",")))
        }
        try? modelContext.save()
        onSaved()
        dismiss()
    }

    private func validate(_ s: String) -> Bool {
        let parts = s.split(separator: ":").map(String.init)
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return false }
        return (0...23).contains(h) && (0...59).contains(m)
    }
}