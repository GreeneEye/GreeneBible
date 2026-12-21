import Foundation
import SwiftData

/// Progress for one reading plan (keyed by catalog id from plans.json).
@Model
final class PlanProgress {
    var planId: String              // e.g. "gospels30"
    var startedOn: Date             // first day of the plan (inclusive)
    var completedDays: Int          // consecutive completed days from the start

    init(planId: String, startedOn: Date = .now, completedDays: Int = 0) {
        self.planId = planId
        self.startedOn = Calendar.current.startOfDay(for: startedOn)
        self.completedDays = completedDays
    }

    /// Day index (0-based) for today given the start date; nil if beyond the end.
    func dayIndexForToday(totalDays: Int, calendar: Calendar = .current) -> Int? {
        let days = calendar.dateComponents([.day], from: startedOn, to: Date()).day ?? 0
        guard days >= 0 else { return nil }
        let idx = min(days, totalDays - 1)
        return idx
    }

    var isFinished: Bool { completedDays > 0 } // catalog supplies totals; UI compares
}

/// One or more daily reminder times ("HH:mm" comma-separated), plus an enable flag.
@Model
final class ReminderSchedule {
    var timesCSV: String            // e.g. "08:30,21:45"
    var isEnabled: Bool

    init(timesCSV: String = "08:30", isEnabled: Bool = true) {
        self.timesCSV = timesCSV
        self.isEnabled = isEnabled
    }

    var times: [String] {
        timesCSV.split(separator: ",").map(String.init).filter { !$0.isEmpty }
    }

    func setTimes(_ list: [String]) {
        timesCSV = list.joined(separator: ",")
    }

    /// Parsed (hour, minute) pairs; invalid entries are skipped.
    var parsedTimes: [(hour: Int, minute: Int)] {
        times.compactMap { raw -> (Int, Int)? in
            let parts = raw.split(separator: ":").map(String.init)
            guard parts.count == 2,
                  let h = Int(parts[0]), h >= 0 && h <= 23,
                  let m = Int(parts[1]), m >= 0 && m <= 59 else { return nil }
            return (h, m)
        }
    }
}