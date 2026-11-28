import SwiftUI
import SwiftData

struct EasyHomeScreen: View {
    @Query(sort: [SortDescriptor(\WorkoutSession.startedAt, order: .reverse)])
    private var workoutSessions: [WorkoutSession]

    @Query(sort: [SortDescriptor(\TrackedActivitySession.updatedAt, order: .reverse)])
    private var trackedSessions: [TrackedActivitySession]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(localized: "easy.home.title", defaultValue: "Ready to move?"))
                        .font(.largeTitle.bold())
                    Text(String(localized: "easy.home.subtitle", defaultValue: "Choose the simplest way to start. You can add details later."))
                        .foregroundStyle(.secondary)
                }

                if let workout = workoutSessions.first(where: \.isUnfinished) {
                    NavigationLink {
                        if FreestyleWorkoutRecorder.isFreestyle(workout) {
                            GymFreestyleSessionScreen(session: workout)
                        } else {
                            WorkoutSessionScreen(session: workout)
                        }
                    } label: {
                        resumeCard(title: workout.sourceRoutineNameSnapshot ?? String(localized: "easy.home.workout", defaultValue: "Workout"))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("Easy.Home.Resume")
                } else if let tracked = trackedSessions.first(where: \.isActive) {
                    NavigationLink {
                        TrackedActivityDestinationView(sessionID: tracked.id)
                    } label: {
                        resumeCard(title: String(localized: "easy.home.active_timer", defaultValue: "Active timer"))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("Easy.Home.Resume")
                }

                Text(String(localized: "easy.home.start_section", defaultValue: "Start something"))
                    .font(.headline)

                entryCard(
                    title: String(localized: "easy.home.follow.title", defaultValue: "Follow a workout"),
                    subtitle: String(localized: "easy.home.follow.subtitle", defaultValue: "Use a routine with exercises in order"),
                    systemImage: "list.bullet.clipboard",
                    tint: .indigo,
                    identifier: "Easy.Home.FollowWorkout"
                ) {
                    WorkoutSessionsScreen()
                }

                entryCard(
                    title: String(localized: "easy.home.freestyle.title", defaultValue: "Gym freestyle"),
                    subtitle: String(localized: "easy.home.freestyle.subtitle", defaultValue: "Choose a machine or exercise as you go"),
                    systemImage: "dumbbell.fill",
                    tint: .orange,
                    identifier: "Easy.Home.GymFreestyle"
                ) {
                    GymFreestyleLauncherScreen()
                }

                entryCard(
                    title: String(localized: "easy.home.timer.title", defaultValue: "Just start a timer"),
                    subtitle: String(localized: "easy.home.timer.subtitle", defaultValue: "Pick a style and start immediately"),
                    systemImage: "timer",
                    tint: .teal,
                    identifier: "Easy.Home.JustStartTimer"
                ) {
                    QuickStartLauncherScreen()
                }

                NavigationLink {
                    SettingsScreen()
                } label: {
                    Label(String(localized: "easy.home.settings", defaultValue: "Settings and Pro mode"), systemImage: "gearshape")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 10)
                }
                .accessibilityIdentifier("Easy.Home.Settings")
            }
            .padding(18)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(String(localized: "easy.home.navigation_title", defaultValue: "Today"))
        .accessibilityIdentifier("Easy.Home.Screen")
    }

    private func resumeCard(title: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(String(localized: "easy.home.resume", defaultValue: "Resume"), systemImage: "play.fill")
                .font(.headline)
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func entryCard<Destination: View>(
        title: String,
        subtitle: String,
        systemImage: String,
        tint: Color,
        identifier: String,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 16) {
                Image(systemName: systemImage)
                    .font(.title2)
                    .foregroundStyle(tint)
                    .frame(width: 42, height: 42)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.bold())
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

struct GymFreestyleLauncherScreen: View {
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\WorkoutSession.startedAt, order: .reverse)])
    private var workouts: [WorkoutSession]
    @Query(sort: [SortDescriptor(\TrackedActivitySession.updatedAt, order: .reverse)])
    private var activities: [TrackedActivitySession]
    @State private var launchedSession: WorkoutSession?
    @State private var selectedExercise: Exercise?
    @State private var showExercisePicker = false
    @State private var errorMessage: String?

    private var activeWorkouts: [WorkoutSession] { workouts.filter(\.isUnfinished) }
    private var activeActivities: [TrackedActivitySession] { activities.filter(\.isActive) }
    private var hasActiveSession: Bool { !activeWorkouts.isEmpty || !activeActivities.isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(String(localized: "easy.freestyle.intro", defaultValue: "Start with the machine in front of you. You can add details later."))
                    .foregroundStyle(.secondary)

                if hasActiveSession {
                    Text(String(localized: "easy.freestyle.active.title", defaultValue: "Active workouts"))
                        .font(.headline)
                    ForEach(activeWorkouts) { session in
                        NavigationLink {
                            if FreestyleWorkoutRecorder.isFreestyle(session) {
                                GymFreestyleSessionScreen(session: session)
                            } else {
                                WorkoutSessionScreen(session: session)
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Label(String(localized: "easy.freestyle.resume", defaultValue: "Resume workout"), systemImage: "play.circle")
                                Text(activeExerciseName(for: session))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .accessibilityIdentifier("GymFreestyle.Resume")
                    }
                    ForEach(activeActivities) { activity in
                        NavigationLink {
                            TrackedActivityDestinationView(sessionID: activity.id)
                        } label: {
                            Label(activity.activityKind.displayName, systemImage: "play.circle")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding()
                                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    Text(String(localized: "easy.freestyle.active.help", defaultValue: "Resume or finish an active workout before starting another."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Button {
                        showExercisePicker = true
                    } label: {
                        Label(String(localized: "easy.freestyle.choose_first", defaultValue: "Choose an exercise"), systemImage: "magnifyingglass")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("GymFreestyle.ChooseFirst")

                    if let selectedExercise {
                        Text(ExerciseLocalizationService.displayName(for: selectedExercise))
                            .font(.headline)
                        Button {
                            start(catalogExercise: selectedExercise)
                        } label: {
                            Label(String(localized: "easy.freestyle.start_selected", defaultValue: "Start selected exercise"), systemImage: "play.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("GymFreestyle.StartSelected")
                    }

                    Button { start(catalogExercise: nil) } label: {
                        Label(String(localized: "easy.freestyle.start_unnamed", defaultValue: "Start unnamed exercise"), systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("GymFreestyle.StartUnnamed")

                    Text(String(localized: "easy.freestyle.start_unnamed.help", defaultValue: "This starts a duration-only exercise. It does not add sets, weight, reps, or a personal record."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle(String(localized: "easy.home.freestyle.title", defaultValue: "Gym freestyle"))
        .navigationDestination(item: $launchedSession) { GymFreestyleSessionScreen(session: $0) }
        .sheet(isPresented: $showExercisePicker) {
            ExercisePickerSheet(title: String(localized: "easy.freestyle.choose_first", defaultValue: "Choose an exercise")) { selected in
                if let selected { selectedExercise = selected }
            }
        }
        .alert(String(localized: "easy.freestyle.unavailable", defaultValue: "Cannot start exercise"), isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) { Button(String(localized: "common.ok", defaultValue: "OK"), role: .cancel) {} } message: {
            Text(errorMessage ?? "")
        }
    }

    private func activeExerciseName(for session: WorkoutSession) -> String {
        let ordered = session.exercises.sorted { $0.order < $1.order }
        return ordered.last(where: { $0.freestyleStartedAt != nil && $0.freestyleEndedAt == nil })?.exerciseNameSnapshot
            ?? session.sourceRoutineNameSnapshot
            ?? String(localized: "easy.home.workout", defaultValue: "Workout")
    }

    private func start(catalogExercise: Exercise?) {
        do {
            launchedSession = try FreestyleWorkoutRecorder().start(
                sessionName: String(localized: "easy.freestyle.session_name", defaultValue: "Freestyle workout"),
                genericExerciseName: String(localized: "easy.freestyle.generic_name", defaultValue: "Unnamed exercise"),
                catalogExercise: catalogExercise,
                context: context
            )
        } catch FreestyleWorkoutRecorder.RecordingError.activeSessionConflict {
            errorMessage = String(localized: "easy.freestyle.active_conflict", defaultValue: "An active workout was found. Return here to resume it.")
        } catch {
            errorMessage = String(localized: "easy.freestyle.save_failed", defaultValue: "The exercise was not saved. Please try again.")
        }
    }
}

struct GymFreestyleSessionScreen: View {
    let session: WorkoutSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showNextExercisePicker = false
    @State private var selectedNextExercise: Exercise?
    @State private var showFinishWorkout = false
    @State private var errorMessage: String?

    private var orderedExercises: [WorkoutSessionExercise] {
        session.exercises.sorted {
            if $0.order != $1.order { return $0.order < $1.order }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    private var completedExercises: [WorkoutSessionExercise] {
        orderedExercises.filter { $0.freestyleEndedAt != nil }
    }

    private var activeExercise: WorkoutSessionExercise? {
        orderedExercises.last(where: { $0.freestyleEndedAt == nil })
    }

    var body: some View {
        Group {
            if session.status == .completed {
                summary
            } else if let exercise = activeExercise ?? orderedExercises.last {
                sessionContent(exercise: exercise)
            } else {
                ContentUnavailableView(
                    String(localized: "easy.freestyle.recovery.title", defaultValue: "Exercise unavailable"),
                    systemImage: "exclamationmark.triangle",
                    description: Text(String(localized: "easy.freestyle.recovery.message", defaultValue: "Return to Today and try starting the exercise again."))
                )
            }
        }
        .navigationTitle(String(localized: "easy.home.freestyle.title", defaultValue: "Gym freestyle"))
        .sheet(isPresented: $showNextExercisePicker) {
            ExercisePickerSheet(title: String(localized: "easy.freestyle.next.title", defaultValue: "Choose next exercise")) { selected in
                if let selected { selectedNextExercise = selected }
            }
        }
        .confirmationDialog(
            String(localized: "easy.freestyle.finish_workout.confirm_title", defaultValue: "Finish this workout?"),
            isPresented: $showFinishWorkout,
            titleVisibility: .visible
        ) {
            Button(String(localized: "easy.freestyle.finish_workout.action", defaultValue: "Finish workout")) {
                finishWorkout()
            }
            .accessibilityIdentifier("GymFreestyle.ConfirmFinishWorkout")
            Button(String(localized: "common.cancel", defaultValue: "Cancel"), role: .cancel) {}
        } message: {
            if activeExercise != nil {
                Text(String(localized: "easy.freestyle.finish_workout.active_message", defaultValue: "This also finishes the current exercise and saves the workout."))
            } else {
                Text(String(localized: "easy.freestyle.finish_workout.between_message", defaultValue: "Your completed exercises will be saved."))
            }
        }
        .alert(String(localized: "easy.freestyle.save_failed", defaultValue: "The exercise was not saved. Please try again."), isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) { Button(String(localized: "common.ok", defaultValue: "OK"), role: .cancel) {} } message: {
            Text(errorMessage ?? "")
        }
    }

    @ViewBuilder
    private func sessionContent(exercise: WorkoutSessionExercise) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(exercise.exerciseNameSnapshot)
                    .font(.title.bold())
                    .accessibilityIdentifier("GymFreestyle.Session.Screen")

                TimelineView(.periodic(from: .now, by: 1)) { now in
                    VStack(alignment: .leading, spacing: 8) {
                        LabeledContent(String(localized: "easy.freestyle.workout_time", defaultValue: "Workout time")) {
                            Text(duration(session.elapsedSeconds(at: now.date)))
                                .monospacedDigit()
                        }
                        LabeledContent(String(localized: "easy.freestyle.elapsed", defaultValue: "Exercise time")) {
                            Text(duration(FreestyleWorkoutRecorder.elapsedSeconds(for: exercise, in: session, at: now.date)))
                                .monospacedDigit()
                        }
                    }
                }

                if session.isPaused {
                    Label(String(localized: "easy.freestyle.paused", defaultValue: "Workout paused"), systemImage: "pause.circle")
                        .foregroundStyle(.secondary)
                }

                if exercise.freestyleEndedAt != nil {
                    Label(String(localized: "easy.freestyle.exercise_finished", defaultValue: "Exercise finished"), systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(String(localized: "easy.freestyle.finished.detail", defaultValue: "No sets or metrics were added. Choose what to do next when you are ready."))
                        .foregroundStyle(.secondary)
                    Button(String(localized: "easy.freestyle.choose_next", defaultValue: "Choose next exercise")) {
                        showNextExercisePicker = true
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("GymFreestyle.ChooseNext")
                    .disabled(session.isPaused)
                    if let selectedNextExercise {
                        Text(ExerciseLocalizationService.displayName(for: selectedNextExercise))
                            .font(.headline)
                        Button(String(localized: "easy.freestyle.start_selected_next", defaultValue: "Start selected exercise")) {
                            startNextExercise(catalogExercise: selectedNextExercise)
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("GymFreestyle.StartSelectedNext")
                        .disabled(session.isPaused)
                    }
                    Button(String(localized: "easy.freestyle.start_another_unnamed", defaultValue: "Start another unnamed exercise")) {
                        startNextExercise(catalogExercise: nil)
                    }
                    .accessibilityIdentifier("GymFreestyle.StartAnotherUnnamed")
                    .disabled(session.isPaused)
                } else {
                    Text(String(localized: "easy.freestyle.duration_only", defaultValue: "Duration only — no sets, reps, weight, or rest are being recorded."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button(String(localized: "easy.freestyle.finish_exercise", defaultValue: "Finish exercise")) {
                        do {
                            try FreestyleWorkoutRecorder().finish(exercise, in: session, context: context)
                            selectedNextExercise = nil
                            showNextExercisePicker = true
                        } catch {
                            errorMessage = String(localized: "easy.freestyle.operation_failed", defaultValue: "Your workout could not be updated. Please try again.")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("GymFreestyle.FinishExercise")
                    .disabled(session.isPaused)
                }

                if !completedExercises.isEmpty {
                    completedList(exercises: completedExercises, identifier: "GymFreestyle.CompletedExercise")
                        .accessibilityIdentifier("GymFreestyle.CompletedList")
                }

                HStack {
                    if session.isPaused {
                        Button(String(localized: "easy.freestyle.resume_workout", defaultValue: "Resume workout")) {
                            updatePause(resume: true)
                        }
                        .accessibilityIdentifier("GymFreestyle.ResumeWorkout")
                    } else {
                        Button(String(localized: "easy.freestyle.pause_workout", defaultValue: "Pause workout")) {
                            updatePause(resume: false)
                        }
                        .accessibilityIdentifier("GymFreestyle.PauseWorkout")
                    }
                    Spacer()
                    Button(String(localized: "easy.freestyle.finish_workout.action", defaultValue: "Finish workout")) {
                        showFinishWorkout = true
                    }
                    .accessibilityIdentifier("GymFreestyle.FinishWorkout")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
    }

    private var summary: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Label(String(localized: "easy.freestyle.summary.title", defaultValue: "Workout completed"), systemImage: "checkmark.circle.fill")
                    .font(.title2.bold())
                    .foregroundStyle(.green)
                LabeledContent(String(localized: "easy.freestyle.workout_time", defaultValue: "Workout time"), value: duration(session.elapsedSeconds()))
                completedList(exercises: completedExercises, identifier: "GymFreestyle.SummaryExercise")
                Text(String(localized: "easy.freestyle.summary.timing_help", defaultValue: "Workout time includes time between exercises."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button(String(localized: "common.done", defaultValue: "Done")) { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("GymFreestyle.SummaryDone")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("GymFreestyle.WorkoutSummary")
        }
    }

    private func completedList(exercises: [WorkoutSessionExercise], identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "easy.freestyle.completed_exercises", defaultValue: "Completed exercises"))
                .font(.headline)
            ForEach(exercises) { exercise in
                HStack {
                    Text(exercise.exerciseNameSnapshot)
                        .accessibilityIdentifier(identifier)
                    Spacer()
                    if let seconds = exercise.actualDurationSeconds {
                        Text(duration(seconds)).monospacedDigit()
                    } else {
                        Text(String(localized: "easy.freestyle.duration_unknown", defaultValue: "Duration unavailable"))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func duration(_ seconds: Int) -> String {
        TrackedActivitySummaryBuilder.formatDuration(TimeInterval(seconds))
    }

    private func updatePause(resume: Bool) {
        do {
            if resume {
                try FreestyleWorkoutRecorder().resumeWorkout(session, context: context)
            } else {
                try FreestyleWorkoutRecorder().pauseWorkout(session, context: context)
            }
        } catch {
            errorMessage = String(localized: "easy.freestyle.operation_failed", defaultValue: "Your workout could not be updated. Please try again.")
        }
    }

    private func finishWorkout() {
        do {
            try FreestyleWorkoutRecorder().finishWorkout(session, context: context)
        } catch {
            errorMessage = String(localized: "easy.freestyle.operation_failed", defaultValue: "Your workout could not be updated. Please try again.")
        }
    }

    private func startNextExercise(catalogExercise: Exercise?) {
        do {
            _ = try FreestyleWorkoutRecorder().startNext(
                catalogExercise: catalogExercise,
                genericExerciseName: String(localized: "easy.freestyle.generic_name", defaultValue: "Unnamed exercise"),
                in: session,
                context: context
            )
            selectedNextExercise = nil
        } catch {
            errorMessage = String(localized: "easy.freestyle.operation_failed", defaultValue: "Your workout could not be updated. Please try again.")
        }
    }
}
