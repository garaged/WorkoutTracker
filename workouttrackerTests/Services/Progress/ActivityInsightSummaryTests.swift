import XCTest
@testable import workouttracker

final class ActivityInsightSummaryTests: XCTestCase {
    func testUsesOnlyPositiveActualValuesFromCompletedLogs() {
        let complete = WorkoutSetLog(order: 0, reps: 8, completed: true)
        complete.actualDurationSeconds = 300
        complete.actualDistance = 2.5
        complete.targetDurationSeconds = 900
        complete.targetDistance = 10

        let incomplete = WorkoutSetLog(order: 0, reps: 99, completed: false)
        incomplete.actualDurationSeconds = 800
        incomplete.actualDistance = 8

        let invalid = WorkoutSetLog(order: 0, reps: 0, completed: true)
        invalid.actualDurationSeconds = 0
        invalid.actualDistance = .nan

        let summary = ActivityInsightSummary(logs: [complete, incomplete, invalid])
        XCTAssertEqual(summary.longestDuration, 300)
        XCTAssertEqual(summary.longestDistanceKilometers, 2.5)
        XCTAssertEqual(summary.mostReps, 8)
        XCTAssertTrue(summary.hasValues(for: .timeDistance))
        XCTAssertTrue(summary.hasValues(for: .repsOnly))
        XCTAssertFalse(summary.hasValues(for: .notesOnly))
    }

    func testMissingActualsDoNotUseTargets() {
        let log = WorkoutSetLog(order: 0, completed: true)
        log.targetDurationSeconds = 600
        log.targetDistance = 5
        let summary = ActivityInsightSummary(logs: [log])
        XCTAssertNil(summary.longestDuration)
        XCTAssertNil(summary.longestDistanceKilometers)
        XCTAssertFalse(summary.hasValues(for: .timeDistance))
    }
}
