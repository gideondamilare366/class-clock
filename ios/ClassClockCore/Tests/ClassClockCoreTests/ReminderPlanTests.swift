import XCTest
@testable import ClassClockCore

final class ReminderPlanTests: XCTestCase {
    private func plan(
        now: Int64 = 1_800_000_000_000,
        overrides: [String: Any] = [:]
    ) -> ReminderPlan {
        let start = now + 3_600_000
        let values: [String: Any] = [
            "id": "11111111-1111-4111-8111-111111111111:\(start)",
            "entryId": "11111111-1111-4111-8111-111111111111",
            "courseCode": "COS 201",
            "courseTitle": "Computer Science",
            "venue": "LT 1",
            "startsAtEpochMillis": start,
            "remindAtEpochMillis": start - 1_800_000,
            "localDate": "2027-01-15",
            "localStartTime": "10:00",
            "timeZone": "Africa/Lagos"
        ].merging(overrides) { _, new in new }

        return ReminderPlan(
            id: values["id"] as! String,
            entryId: values["entryId"] as! String,
            courseCode: values["courseCode"] as! String,
            courseTitle: values["courseTitle"] as! String,
            venue: values["venue"] as? String,
            startsAtEpochMillis: values["startsAtEpochMillis"] as! Int64,
            remindAtEpochMillis: values["remindAtEpochMillis"] as! Int64,
            localDate: values["localDate"] as! String,
            localStartTime: values["localStartTime"] as! String,
            timeZone: values["timeZone"] as! String
        )
    }

    func testAcceptsValidThirtyMinuteReminder() throws {
        let now: Int64 = 1_800_000_000_000
        let start = now + 3_600_000
        let valid = ReminderPlan(
            id: "11111111-1111-4111-8111-111111111111:\(start)",
            entryId: "11111111-1111-4111-8111-111111111111",
            courseCode: "COS 201",
            courseTitle: "Computer Science",
            venue: "LT 1",
            startsAtEpochMillis: start,
            remindAtEpochMillis: start - 1_800_000,
            localDate: "2027-01-15",
            localStartTime: "10:00",
            timeZone: "Africa/Lagos"
        )
        try ReminderPlanValidator.validate([valid], nowMilliseconds: now)
    }

    func testRejectsDuplicateIdentifiers() {
        let now: Int64 = 1_800_000_000_000
        let valid = plan(now: now)
        XCTAssertThrowsError(try ReminderPlanValidator.validate([valid, valid], nowMilliseconds: now)) {
            XCTAssertEqual($0 as? ReminderPlanValidationError, .duplicateIdentifier)
        }
    }

    func testRejectsInvalidTimeZone() {
        let now: Int64 = 1_800_000_000_000
        let valid = plan(now: now, overrides: ["timeZone": "Mars/Olympus"])
        XCTAssertThrowsError(try ReminderPlanValidator.validate([valid], nowMilliseconds: now)) {
            XCTAssertEqual($0 as? ReminderPlanValidationError, .invalidTimeZone)
        }
    }

    func testRejectsNonThirtyMinuteLeadTime() {
        let now: Int64 = 1_800_000_000_000
        let valid = plan(now: now, overrides: ["remindAtEpochMillis": Int64(1_799_999_000_000)])
        XCTAssertThrowsError(try ReminderPlanValidator.validate([valid], nowMilliseconds: now)) {
            XCTAssertEqual($0 as? ReminderPlanValidationError, .invalidLeadTime)
        }
    }

    func testRejectsInvalidEntryIdentifier() {
        let now: Int64 = 1_800_000_000_000
        let valid = plan(now: now, overrides: ["entryId": "not-a-uuid"])
        XCTAssertThrowsError(try ReminderPlanValidator.validate([valid], nowMilliseconds: now)) {
            XCTAssertEqual($0 as? ReminderPlanValidationError, .invalidEntryIdentifier)
        }
    }
}
