import Foundation

public struct ReminderPlan: Codable, Equatable, Sendable {
    public let id: String
    public let entryId: String
    public let courseCode: String
    public let courseTitle: String
    public let venue: String?
    public let startsAtEpochMillis: Int64
    public let remindAtEpochMillis: Int64
    public let localDate: String
    public let localStartTime: String
    public let timeZone: String

    public init(
        id: String,
        entryId: String,
        courseCode: String,
        courseTitle: String,
        venue: String?,
        startsAtEpochMillis: Int64,
        remindAtEpochMillis: Int64,
        localDate: String,
        localStartTime: String,
        timeZone: String
    ) {
        self.id = id
        self.entryId = entryId
        self.courseCode = courseCode
        self.courseTitle = courseTitle
        self.venue = venue
        self.startsAtEpochMillis = startsAtEpochMillis
        self.remindAtEpochMillis = remindAtEpochMillis
        self.localDate = localDate
        self.localStartTime = localStartTime
        self.timeZone = timeZone
    }
}

public enum ReminderPlanValidationError: Error, Equatable {
    case tooManyPlans
    case duplicateIdentifier
    case invalidEntryIdentifier
    case invalidReminderIdentifier
    case invalidCourse
    case invalidVenue
    case outsideAllowedWindow
    case invalidLeadTime
    case invalidTimeZone
    case invalidLocalDate
    case invalidLocalTime
}

public enum ReminderPlanValidator {
    public static let maximumPlans = 200
    public static let maximumHorizonMilliseconds: Int64 = 15 * 24 * 60 * 60 * 1_000
    public static let leadTimeMilliseconds: Int64 = 30 * 60 * 1_000

    public static func validate(_ plans: [ReminderPlan], nowMilliseconds: Int64) throws {
        guard plans.count <= maximumPlans else { throw ReminderPlanValidationError.tooManyPlans }
        let identifiers = plans.map(\.id)
        guard Set(identifiers).count == identifiers.count else {
            throw ReminderPlanValidationError.duplicateIdentifier
        }

        let maximumStart = nowMilliseconds + maximumHorizonMilliseconds
        let isoDate = ISO8601DateFormatter()
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "yyyy-MM-dd"
        dateFormatter.isLenient = false
        let timeFormatter = DateFormatter()
        timeFormatter.locale = Locale(identifier: "en_US_POSIX")
        timeFormatter.dateFormat = "HH:mm"
        timeFormatter.isLenient = false

        for plan in plans {
            guard UUID(uuidString: plan.entryId) != nil else {
                throw ReminderPlanValidationError.invalidEntryIdentifier
            }
            guard plan.id == "\(plan.entryId):\(plan.startsAtEpochMillis)" else {
                throw ReminderPlanValidationError.invalidReminderIdentifier
            }
            guard !plan.courseCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  plan.courseCode.count <= 32,
                  !plan.courseTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  plan.courseTitle.count <= 120 else {
                throw ReminderPlanValidationError.invalidCourse
            }
            guard plan.venue == nil || plan.venue!.count <= 120 else {
                throw ReminderPlanValidationError.invalidVenue
            }
            guard plan.remindAtEpochMillis > nowMilliseconds,
                  plan.startsAtEpochMillis <= maximumStart else {
                throw ReminderPlanValidationError.outsideAllowedWindow
            }
            guard plan.startsAtEpochMillis - plan.remindAtEpochMillis == leadTimeMilliseconds else {
                throw ReminderPlanValidationError.invalidLeadTime
            }
            guard let zone = TimeZone(identifier: plan.timeZone) else {
                throw ReminderPlanValidationError.invalidTimeZone
            }

            let start = Date(timeIntervalSince1970: TimeInterval(plan.startsAtEpochMillis) / 1_000)
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: start)
            guard let expectedDate = calendar.date(from: DateComponents(
                year: components.year, month: components.month, day: components.day
            )) else {
                throw ReminderPlanValidationError.invalidLocalDate
            }
            let dateText = dateFormatter.string(from: expectedDate)
            guard dateText == plan.localDate else {
                throw ReminderPlanValidationError.invalidLocalDate
            }
            let timeText = String(format: "%02d:%02d", components.hour ?? -1, components.minute ?? -1)
            guard timeText == plan.localStartTime else {
                throw ReminderPlanValidationError.invalidLocalTime
            }
        }
    }
}
