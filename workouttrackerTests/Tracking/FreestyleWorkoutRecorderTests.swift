import XCTest
import SwiftData
@testable import workouttracker

@MainActor
final class FreestyleWorkoutRecorderTests: XCTestCase {
    private func container() throws -> ModelContainer {
        let schema = Schema([TrackedActivitySession.self, WorkoutSession.self,
                             WorkoutSessionExercise.self, WorkoutSetLog.self, Exercise.self])
        return try ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
    }

    func testStartFinishAndNextPersistIndependentDurationOnlyIntervals() throws {
        let store = try container(), context = ModelContext(store)
        let startedAt = Date(timeIntervalSince1970: 1_000)
        let session = try FreestyleWorkoutRecorder().start(
            sessionName: "Freestyle workout", genericExerciseName: "   ", at: startedAt, context: context)
        let first = try XCTUnwrap(session.exercises.first)
        try FreestyleWorkoutRecorder().finish(first, in: session, at: startedAt.addingTimeInterval(45), context: context)

        let catalog = Exercise(name: "Lat pulldown")
        context.insert(catalog)
        try context.save()
        let second = try FreestyleWorkoutRecorder().startNext(
            catalogExercise: catalog, genericExerciseName: "ignored", in: session,
            at: startedAt.addingTimeInterval(60), context: context)
        try FreestyleWorkoutRecorder().finish(second, in: session, at: startedAt.addingTimeInterval(90), context: context)

        let reopened = ModelContext(store)
        let saved = try XCTUnwrap(try reopened.fetch(FetchDescriptor<WorkoutSession>()).first)
        let exercises = saved.exercises.sorted { $0.order < $1.order }
        XCTAssertEqual(exercises.count, 2)
        XCTAssertEqual(exercises.map(\.order), [0, 1])
        XCTAssertNotEqual(exercises[0].id, exercises[1].id)
        XCTAssertEqual(exercises[0].exerciseNameSnapshot, "Unnamed exercise")
        XCTAssertEqual(exercises[0].actualDurationSeconds, 45)
        XCTAssertEqual(exercises[1].exerciseId, catalog.id)
        XCTAssertEqual(exercises[1].exerciseNameSnapshot, "Lat pulldown")
        XCTAssertEqual(exercises[1].actualDurationSeconds, 30)
        XCTAssertNotNil(exercises[0].freestyleStartedAt)
        XCTAssertNotNil(exercises[0].freestyleEndedAt)
        XCTAssertNotNil(exercises[1].freestyleStartedAt)
        XCTAssertNotNil(exercises[1].freestyleEndedAt)
        XCTAssertTrue(exercises.allSatisfy { $0.trackingStyle == .timeOnly && $0.setLogs.isEmpty })
    }

    func testCatalogStartPersistsIdentityAndResumeClassification() throws {
        let store = try container(), context = ModelContext(store)
        let exercise = Exercise(name: "Lat pulldown")
        context.insert(exercise)
        try context.save()
        let now = Date(timeIntervalSince1970: 1_000)
        let session = try FreestyleWorkoutRecorder().start(
            sessionName: "Freestyle", genericExerciseName: "Unnamed",
            catalogExercise: exercise, at: now, context: context)
        let savedID = session.id
        let reopened = ModelContext(store)
        let saved = try XCTUnwrap(try reopened.fetch(FetchDescriptor<WorkoutSession>()).first { $0.id == savedID })
        let first = try XCTUnwrap(saved.exercises.first)
        XCTAssertTrue(FreestyleWorkoutRecorder.isFreestyle(saved))
        XCTAssertEqual(first.exerciseId, exercise.id)
        XCTAssertEqual(first.exerciseNameSnapshot, "Lat pulldown")
        XCTAssertEqual(first.freestyleStartedAt, now)
        XCTAssertTrue(first.setLogs.isEmpty)
        XCTAssertEqual(FreestyleWorkoutRecorder.elapsedSeconds(for: first, in: saved, at: now.addingTimeInterval(30)), 30)

        let legacy = WorkoutSession()
        legacy.exercises = [WorkoutSessionExercise(order: 0, exerciseId: UUID(), exerciseNameSnapshot: "Guided")]
        XCTAssertFalse(FreestyleWorkoutRecorder.isFreestyle(legacy))
    }

    func testFinishIsIdempotentAndNextRequiresFinishedExercise() throws {
        let store = try container(), context = ModelContext(store)
        let start = Date(timeIntervalSince1970: 1_000)
        let session = try FreestyleWorkoutRecorder().start(sessionName: "Freestyle", genericExerciseName: "Exercise", at: start, context: context)
        let exercise = try XCTUnwrap(session.exercises.first)
        XCTAssertThrowsError(try FreestyleWorkoutRecorder().startNext(catalogExercise: nil, genericExerciseName: "Next", in: session, context: context))
        try FreestyleWorkoutRecorder().finish(exercise, in: session, at: start.addingTimeInterval(45), context: context)
        try FreestyleWorkoutRecorder().finish(exercise, in: session, at: start.addingTimeInterval(75), context: context)
        XCTAssertEqual(exercise.actualDurationSeconds, 45)
        XCTAssertEqual(session.exercises.count, 1)
    }

    func testWorkoutPauseResumeAndFinishPreserveExerciseAndWorkoutTime() throws {
        let store = try container(), context = ModelContext(store)
        let start = Date(timeIntervalSince1970: 1_000)
        let recorder = FreestyleWorkoutRecorder()
        let session = try recorder.start(sessionName: "Freestyle", genericExerciseName: "First", at: start, context: context)
        let first = try XCTUnwrap(session.exercises.first)
        try recorder.finish(first, in: session, at: start.addingTimeInterval(45), context: context)
        let second = try recorder.startNext(catalogExercise: nil, genericExerciseName: "Second",
                                             in: session, at: start.addingTimeInterval(60), context: context)
        try recorder.pauseWorkout(session, at: start.addingTimeInterval(80), context: context)
        XCTAssertEqual(FreestyleWorkoutRecorder.elapsedSeconds(for: second, in: session, at: start.addingTimeInterval(100)), 20)
        try recorder.resumeWorkout(session, at: start.addingTimeInterval(110), context: context)
        try recorder.finishWorkout(session, at: start.addingTimeInterval(130), context: context)
        try recorder.finishWorkout(session, at: start.addingTimeInterval(150), context: context)

        let reopened = ModelContext(store)
        let saved = try XCTUnwrap(try reopened.fetch(FetchDescriptor<WorkoutSession>()).first)
        let entries = saved.exercises.sorted { $0.order < $1.order }
        XCTAssertEqual(saved.status, .completed)
        XCTAssertEqual(saved.elapsedSeconds(), 100)
        XCTAssertEqual(saved.endedAt, start.addingTimeInterval(130))
        XCTAssertEqual(entries.map(\\.exerciseNameSnapshot), ["First", "Second"])
        XCTAssertEqual(entries.map(\\.actualDurationSeconds), [45, 40])
        XCTAssertEqual(entries[1].freestyleEndedAt, start.addingTimeInterval(130))
        XCTAssertTrue(entries.allSatisfy { $0.setLogs.isEmpty && $0.actualDistance == nil })
    }

    func testFinishWhilePausedDoesNotCountTimeAfterPause() throws {
        let store = try container(), context = ModelContext(store)
        let start = Date(timeIntervalSince1970: 2_000)
        let recorder = FreestyleWorkoutRecorder()
        let session = try recorder.start(sessionName: "Freestyle", genericExerciseName: "Exercise", at: start, context: context)
        try recorder.pauseWorkout(session, at: start.addingTimeInterval(20), context: context)
        try recorder.finishWorkout(session, at: start.addingTimeInterval(80), context: context)
        let saved = try XCTUnwrap(try ModelContext(store).fetch(FetchDescriptor<WorkoutSession>()).first)
        XCTAssertEqual(saved.elapsedSeconds(), 20)
        XCTAssertEqual(saved.exercises.first?.actualDurationSeconds, 20)
        XCTAssertEqual(saved.status, .completed)
    }

    func testFinishBetweenExercisesDoesNotCreateAnExtraEntry() throws {
        let store = try container(), context = ModelContext(store)
        let start = Date(timeIntervalSince1970: 3_000)
        let recorder = FreestyleWorkoutRecorder()
        let session = try recorder.start(sessionName: "Freestyle", genericExerciseName: "Exercise", at: start, context: context)
        let exercise = try XCTUnwrap(session.exercises.first)
        try recorder.finish(exercise, in: session, at: start.addingTimeInterval(20), context: context)
        try recorder.finishWorkout(session, at: start.addingTimeInterval(50), context: context)
        XCTAssertEqual(session.exercises.count, 1)
        XCTAssertEqual(exercise.actualDurationSeconds, 20)
        XCTAssertEqual(session.elapsedSeconds(), 50)
        XCTAssertEqual(session.status, .completed)
    }

    func testFailedWorkoutFinishLeavesCommittedSessionAndIntervalRetryable() throws {
        enum Fault: Error { case disk }
        let store = try container(), context = ModelContext(store)
        let start = Date(timeIntervalSince1970: 4_000)
        let recorder = FreestyleWorkoutRecorder()
        let session = try recorder.start(sessionName: "Freestyle", genericExerciseName: "Exercise", at: start, context: context)
        let exercise = try XCTUnwrap(session.exercises.first)
        let failing = FreestyleWorkoutRecorder(save: { _ in throw Fault.disk })
        XCTAssertThrowsError(try failing.finishWorkout(session, at: start.addingTimeInterval(30), context: context))
        XCTAssertTrue(session.isUnfinished)
        XCTAssertNil(session.endedAt)
        XCTAssertNil(exercise.freestyleEndedAt)
        XCTAssertNil(exercise.actualDurationSeconds)
        XCTAssertFalse(context.hasChanges)
        let reopened = try XCTUnwrap(try ModelContext(store).fetch(FetchDescriptor<WorkoutSession>()).first)
        XCTAssertTrue(reopened.isUnfinished)
        XCTAssertNil(reopened.exercises.first?.freestyleEndedAt)
        try recorder.finishWorkout(session, at: start.addingTimeInterval(45), context: context)
        XCTAssertEqual(exercise.actualDurationSeconds, 45)
    }

    func testStartRejectsAnotherActiveWorkoutWithoutCreatingAnything() throws {
        let store = try container(), context = ModelContext(store), active = WorkoutSession()
        context.insert(active); try context.save()
        XCTAssertThrowsError(try FreestyleWorkoutRecorder().start(sessionName: "Freestyle", genericExerciseName: "Unnamed", context: context)) {
            XCTAssertEqual($0 as? FreestyleWorkoutRecorder.RecordingError, .activeSessionConflict([active.id]))
        }
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 1)
    }

    func testFailedStartRollsBackTheNewSession() throws {
        enum Fault: Error { case disk }
        let store = try container(), context = ModelContext(store)
        XCTAssertThrowsError(try FreestyleWorkoutRecorder(save: { _ in throw Fault.disk }).start(
            sessionName: "Freestyle", genericExerciseName: "Unnamed", context: context))
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 0)
    }
}
