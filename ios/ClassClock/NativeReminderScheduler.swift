import Foundation
import UserNotifications
import ClassClockCore

@MainActor
final class NativeReminderScheduler {
    static let shared = NativeReminderScheduler()
    static let categoryIdentifier = "CLASS_CLOCK_CLASS_REMINDER"
    static let snoozeActionIdentifier = "CLASS_CLOCK_SNOOZE"
    static let dismissActionIdentifier = "CLASS_CLOCK_DISMISS"

    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard
    private let storageKey = "class-clock.native-reminders.v1"
    private let maximumPendingNotifications = 64

    enum SchedulerError: LocalizedError {
        case permissionDenied
        case invalidStoredSchedule
        case exactAlarmNotAvailable

        var errorDescription: String? {
            switch self {
            case .permissionDenied:
                return "Allow notifications for Class Clock in iPhone Settings before enabling class reminders."
            case .invalidStoredSchedule:
                return "The saved reminder schedule is invalid. Refresh your timetable and try again."
            case .exactAlarmNotAvailable:
                return "iOS does not provide Android-style exact-alarm access. Scheduled notifications follow iOS notification settings."
            }
        }
    }

    func replaceSchedule(_ plans: [ReminderPlan]) async throws -> Int {
        let now = Int64(Date().timeIntervalSince1970 * 1_000)
        try ReminderPlanValidator.validate(plans, nowMilliseconds: now)

        let granted = try await center.requestAuthorization(options: [.alert, .badge, .sound])
        guard granted else { throw SchedulerError.permissionDenied }

        try await persistAndSchedule(plans)
        return min(plans.count, maximumPendingNotifications)
    }

    func disable() {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        defaults.removeObject(forKey: storageKey)
    }

    func refreshStoredSchedule() async {
        guard let data = defaults.data(forKey: storageKey),
              let plans = try? JSONDecoder().decode([ReminderPlan].self, from: data) else {
            return
        }
        let now = Int64(Date().timeIntervalSince1970 * 1_000)
        let upcoming = plans.filter { $0.remindAtEpochMillis > now }
        try? await persistAndSchedule(upcoming)
    }

    func snooze(from notification: UNNotification) async {
        guard let json = notification.request.content.userInfo["planJSON"] as? String,
              let data = json.data(using: .utf8),
              let plan = try? JSONDecoder().decode(ReminderPlan.self, from: data) else {
            return
        }

        let content = UNMutableNotificationContent()
        content.title = "Class reminder snoozed: \(plan.courseCode)"
        content.body = "\(plan.courseTitle) starts soon\(plan.venue.map { " · \($0)" } ?? "")."
        content.sound = .default
        content.categoryIdentifier = Self.categoryIdentifier
        content.userInfo = ["planJSON": json]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 10 * 60, repeats: false)
        let request = UNNotificationRequest(
            identifier: "class-clock-snooze-\(UUID().uuidString)",
            content: content,
            trigger: trigger
        )
        try? await center.add(request)
    }

    private func persistAndSchedule(_ plans: [ReminderPlan]) async throws {
        let now = Int64(Date().timeIntervalSince1970 * 1_000)
        let upcoming = plans
            .filter { $0.remindAtEpochMillis > now }
            .sorted { $0.remindAtEpochMillis < $1.remindAtEpochMillis }

        let data = try JSONEncoder().encode(upcoming)
        defaults.set(data, forKey: storageKey)
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()

        for plan in upcoming.prefix(maximumPendingNotifications) {
            let planData = try JSONEncoder().encode(plan)
            guard let planJSON = String(data: planData, encoding: .utf8) else {
                throw SchedulerError.invalidStoredSchedule
            }

            let content = UNMutableNotificationContent()
            content.title = "Class in 30 minutes: \(plan.courseCode)"
            content.body = "\(plan.courseTitle) starts at \(plan.localStartTime)\(plan.venue.map { " · \($0)" } ?? "")."
            content.sound = .default
            content.categoryIdentifier = Self.categoryIdentifier
            content.userInfo = ["planJSON": planJSON]

            let seconds = max(1, TimeInterval(plan.remindAtEpochMillis - now) / 1_000)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
            let request = UNNotificationRequest(
                identifier: notificationIdentifier(for: plan),
                content: content,
                trigger: trigger
            )
            try await center.add(request)
        }
    }

    private func notificationIdentifier(for plan: ReminderPlan) -> String {
        "class-clock-\(plan.id)"
    }
}
