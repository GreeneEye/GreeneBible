import Foundation
import UserNotifications

/// Schedules daily verse-reminder notifications at user-chosen times.
/// Trigger content is generated ahead of time (VerseOfDayService is date-seeded,
/// so today's verse is known); rescheduled automatically on each foreground visit
/// so the notification body stays fresh without a Notification Service Extension.
final class NotificationService: NSObject, ObservableObject {
    static let shared = NotificationService()

    @Published var authorizationState: UNAuthorizationStatus = .notDetermined

    private override init() { super.init() }

    // MARK: - Authorization

    func requestAuthorizationIfNeeded(completion: @escaping (Bool) -> Void) {
        // Test hook: automated checks pass --gb-no-notifications to keep the
        // system permission dialog from blocking screenshots (sim-only).
        if ProcessInfo.processInfo.arguments.contains("--gb-no-notifications") {
            completion(false)
            return
        }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                self.authorizationState = settings.authorizationStatus
                if settings.authorizationStatus == .notDetermined {
                    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
                        DispatchQueue.main.async { completion(granted) }
                    }
                } else {
                    completion(settings.authorizationStatus == .authorized)
                }
            }
        }
    }

    // MARK: - Scheduling

    /// Rebuild all daily reminders to match the current schedules.
    /// Each enabled time gets one notification per day containing that day's verse.
    func rescheduleAll(schedules: [ReminderSchedule], todayVerse: DailyVerse?) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        guard let verse = todayVerse, !verse.text.isEmpty else { return }

        for schedule in schedules where schedule.isEnabled {
            for (hour, minute) in schedule.parsedTimes {
                var comps = DateComponents()
                comps.hour = hour
                comps.minute = minute
                // Repeats every day at the same local time.
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)

                let content = UNMutableNotificationContent()
                content.title = "Today's Scripture"
                content.body = "\"\(verse.text)\"\n— \(verse.refText)"
                content.sound = .default
                // Tapping opens the app at this verse via deep link handling.
                content.userInfo = ["greenebibleChapter": verse.refText]

                let request = UNNotificationRequest(
                    identifier: "gb-reminder-\(hour)-\(minute)",
                    content: content, trigger: trigger)
                center.add(request, withCompletionHandler: nil)
            }
        }
    }

    func removeAllReminders() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}