import Foundation
import UserNotifications

/// Daily review reminder (gaston-gui's reminders): one local notification a day at the chosen time,
/// skipped on days the review is already done. Scheduled a week ahead and renewed at launch.
enum Reminders {
    static var isOn: Bool {
        get { UserDefaults.standard.bool(forKey: "reminderOn") }
        set { UserDefaults.standard.set(newValue, forKey: "reminderOn") }
    }
    /// Minutes after midnight (20:00 by default).
    static var time: Int {
        get { UserDefaults.standard.object(forKey: "reminderTime") as? Int ?? 20 * 60 }
        set { UserDefaults.standard.set(newValue, forKey: "reminderTime") }
    }
    /// The end-of-review prompt is shown once.
    static var prompted: Bool {
        get { UserDefaults.standard.bool(forKey: "reminderPrompted") }
        set { UserDefaults.standard.set(newValue, forKey: "reminderPrompted") }
    }

    static func turnOn() async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        isOn = granted
        if granted { schedule() }
        return granted
    }

    static func schedule(skippingToday: Bool = false) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard isOn else { return }
        let cal = Calendar.current
        for offset in 0..<7 {
            if offset == 0 && skippingToday { continue }
            guard let day = cal.date(byAdding: .day, value: offset, to: .now),
                  let fire = cal.date(bySettingHour: time / 60, minute: time % 60, second: 0, of: day), fire > .now else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Time for your review"
            content.body = "Your cards are waiting. It only takes a few minutes."
            content.sound = .default
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            center.add(UNNotificationRequest(identifier: "review-\(DayLog.key(fire))", content: content,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }
    }

    static func doneToday() { schedule(skippingToday: true) }
}
