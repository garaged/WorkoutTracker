import Foundation
import SwiftData

@MainActor
struct FreestyleWorkoutRecorder {
    enum RecordingError: Error, Equatable {
        case pendingChanges
        case activeSessionConflict([UUID])
        case invalidRecord
    }

    var save: (ModelContext) throws -> Void = { try $0.save() }

    func start(
        sessionName: String,
        genericExerciseName: String,
        catalogExercise: Exercise? = nil,
        at now: Date = Date(),
        context: ModelContext
    ) throws -> WorkoutSession {
        try requireClean(context)
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let tracked = try context.fetch(FetchDescriptor<TrackedActivitySession>())
        let activeIDs = (sessions.filter(\.isUnfinished).map(\.id) + tracked.filter(\.isActive).map(\.id))
            .sorted { $0.uuidString < $1.uuidString }
        guard activeIDs.isEmpty else { throw RecordingError.activeSessionConflict(activeIDs) }
        if let catalogExercise {
            guard catalogExercise.modelContext === context, !catalogExercise.isArchived else { throw RecordingError.invalidRecord }
        }

        let session = WorkoutSessionFactory.makeSession(
            startedAt: now, linkedActivityId: nil, sourceRoutineId: nil,
            sourceRoutineNameSnapshot: sessionName,
            exercises: [.init(order: 0, exerciseId: catalogExercise?.id ?? UUID(),
                              nameSnapshot: catalogExercise?.name ?? normalizedName(genericExerciseName),
                              notes: nil, trackingStyle: .timeOnly, sets: [])],
            prefillActualsFromTargets: false
        )
        guard let exercise = session.exercises.first else { throw RecordingError.invalidRecord }
        begin(exercise, in: session, at: now)
        context.insert(session)
        do { try save(context) }
        catch { context.rollback(); throw error }
        return session
    }

    func startNext(
        catalogExercise: Exercise?,
        genericExerciseName: String,
        in session: WorkoutSession,
        at now: Date = Date(),
        context: ModelContext
    ) throws -> WorkoutSessionExercise {
        try requireClean(context)
        guard session.modelContext === context, session.isUnfinished, !session.isPaused,
              !session.exercises.contains(where: { $0.freestyleEndedAt == nil })
        else { throw RecordingError.invalidRecord }

        let next = WorkoutSessionExercise(
            order: (session.exercises.map(\.order).max() ?? -1) + 1,
            exerciseId: catalogExercise?.id ?? UUID(),
            exerciseNameSnapshot: catalogExercise.map(\.name) ?? normalizedName(genericExerciseName),
            trackingStyle: .timeOnly,
            session: session
        )
        begin(next, in: session, at: now)
        let committedExercises = session.exercises
        context.insert(next)
        session.exercises.append(next)
        do { try save(context) }
        catch {
            session.exercises = committedExercises
            context.rollback()
            throw error
        }
        return next
    }

    func finish(
        _ exercise: WorkoutSessionExercise,
        in session: WorkoutSession,
        at now: Date = Date(),
        context: ModelContext
    ) throws {
        try requireClean(context)
        guard session.modelContext === context, exercise.modelContext === context,
              exercise.session?.id == session.id, session.isUnfinished
        else { throw RecordingError.invalidRecord }
        guard exercise.freestyleEndedAt == nil else { return }
        guard exercise.freestyleStartedAt != nil,
              exercise.freestyleStartedSessionElapsedSeconds != nil
        else { throw RecordingError.invalidRecord }

        let previousDuration = exercise.actualDurationSeconds
        exercise.actualDurationSeconds = Self.elapsedSeconds(for: exercise, in: session, at: now)
        exercise.freestyleEndedAt = now
        do { try save(context) }
        catch {
            exercise.actualDurationSeconds = previousDuration
            exercise.freestyleEndedAt = nil
            context.rollback()
            throw error
        }
    }

    // These operations are limited to the duration-only freestyle graph. Set/rest
    // ownership and coordinated cross-device commands need their own integration.
    func pauseWorkout(_ session: WorkoutSession, at now: Date = Date(), context: ModelContext) throws {
        try requireClean(context)
        try requireDurationOnlyFreestyle(session, at: now, context: context)
        guard session.isUnfinished else { throw RecordingError.invalidRecord }
        guard !session.isPaused else { return }
        let oldPausedAt = session.pausedAt
        session.pause(at: now)
        do { try save(context) }
        catch {
            session.isPaused = false
            session.pausedAt = oldPausedAt
            context.rollback()
            throw error
        }
    }

    func resumeWorkout(_ session: WorkoutSession, at now: Date = Date(), context: ModelContext) throws {
        try requireClean(context)
        try requireDurationOnlyFreestyle(session, at: now, context: context)
        guard session.isUnfinished else { throw RecordingError.invalidRecord }
        guard session.isPaused else { return }
        let oldPausedAt = session.pausedAt
        let oldAccumulated = session.accumulatedPausedSeconds
        let oldLastResumedAt = session.lastResumedAt
        let oldDismissed = session.dismissedStalePromptAt
        session.resume(at: now)
        do { try save(context) }
        catch {
            session.isPaused = true
            session.pausedAt = oldPausedAt
            session.accumulatedPausedSeconds = oldAccumulated
            session.lastResumedAt = oldLastResumedAt
            session.dismissedStalePromptAt = oldDismissed
            context.rollback()
            throw error
        }
    }

    func finishWorkout(_ session: WorkoutSession, at now: Date = Date(), context: ModelContext) throws {
        try requireClean(context)
        try requireDurationOnlyFreestyle(session, at: now, context: context)
        if session.status == .completed && session.endedAt != nil { return }
        guard session.isUnfinished else { throw RecordingError.invalidRecord }
        let open = session.exercises.filter { $0.freestyleEndedAt == nil }
        guard open.count <= 1 else { throw RecordingError.invalidRecord }
        let exercise = open.first
        if let exercise {
            guard exercise.freestyleStartedSessionElapsedSeconds != nil else { throw RecordingError.invalidRecord }
        }
        let previousDuration = exercise?.actualDurationSeconds
        let previousEnd = exercise?.freestyleEndedAt
        let oldStatus = session.statusRaw
        let oldEndedAt = session.endedAt
        let oldPaused = session.isPaused
        let oldPausedAt = session.pausedAt
        let oldAccumulated = session.accumulatedPausedSeconds
        let oldLastResumedAt = session.lastResumedAt
        let oldDismissed = session.dismissedStalePromptAt

        if let exercise {
            exercise.actualDurationSeconds = Self.elapsedSeconds(for: exercise, in: session, at: now)
            exercise.freestyleEndedAt = now
        }
        if session.isPaused { session.resume(at: now) }
        session.endedAt = now
        session.status = .completed
        session.dismissedStalePromptAt = nil
        do { try save(context) }
        catch {
            exercise?.actualDurationSeconds = previousDuration
            exercise?.freestyleEndedAt = previousEnd
            session.statusRaw = oldStatus
            session.endedAt = oldEndedAt
            session.isPaused = oldPaused
            session.pausedAt = oldPausedAt
            session.accumulatedPausedSeconds = oldAccumulated
            session.lastResumedAt = oldLastResumedAt
            session.dismissedStalePromptAt = oldDismissed
            context.rollback()
            throw error
        }
    }

    private func requireDurationOnlyFreestyle(
        _ session: WorkoutSession, at now: Date, context: ModelContext
    ) throws {
        guard session.modelContext === context, Self.isFreestyle(session),
              session.linkedActivityId == nil, session.programAssignmentId == nil,
              session.exercises.allSatisfy({ $0.trackingStyle == .timeOnly && $0.setLogs.isEmpty }),
              now >= session.startedAt,
              session.lastResumedAt.map({ now >= $0 }) ?? true,
              session.pausedAt.map({ now >= $0 }) ?? true,
              session.exercises.allSatisfy({ item in
                  (item.freestyleStartedAt.map { now >= $0 } ?? false) &&
                  (item.freestyleEndedAt.map { now >= $0 } ?? true)
              })
        else { throw RecordingError.invalidRecord }
        if session.isPaused && session.pausedAt == nil { throw RecordingError.invalidRecord }
    }

    static func isFreestyle(_ session: WorkoutSession) -> Bool {
        session.sourceRoutineId == nil && session.sourceProgramId == nil &&
        !session.exercises.isEmpty && session.exercises.allSatisfy { $0.freestyleStartedAt != nil }
    }

    static func elapsedSeconds(
        for exercise: WorkoutSessionExercise,
        in session: WorkoutSession,
        at now: Date = Date()
    ) -> Int {
        if let completed = exercise.actualDurationSeconds, exercise.freestyleEndedAt != nil {
            return max(0, completed)
        }
        guard let baseline = exercise.freestyleStartedSessionElapsedSeconds else { return 0 }
        return max(0, session.elapsedSeconds(at: now) - baseline)
    }

    private func begin(_ exercise: WorkoutSessionExercise, in session: WorkoutSession, at now: Date) {
        exercise.freestyleStartedAt = now
        exercise.freestyleStartedSessionElapsedSeconds = session.elapsedSeconds(at: now)
        exercise.freestyleEndedAt = nil
        exercise.actualDurationSeconds = nil
    }

    private func normalizedName(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Unnamed exercise" : trimmed
    }

    private func requireClean(_ context: ModelContext) throws {
        guard !context.hasChanges else { throw RecordingError.pendingChanges }
    }
}
