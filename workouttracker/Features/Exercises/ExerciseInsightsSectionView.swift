import SwiftUI
import SwiftData

struct ExerciseInsightsSectionView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var goalPrefill: GoalPrefillStore

    let exerciseId: UUID
    let exerciseName: String
    let exerciseCatalogKey: String?
    let trackingStyle: ExerciseTrackingStyle
    @Query private var sessions: [WorkoutSession]
    @AppStorage(UnitPreferences.Keys.distanceUnitRaw) private var distanceUnitRaw = DistanceUnit.km.rawValue

    /// Optional: if provided, “Start workout and apply” will be shown.
    let startWorkoutAction: (() -> Void)?

    @State private var records: PersonalRecordsService.PersonalRecords?
    @State private var trendPoints: [PersonalRecordsService.TrendPoint] = []
    @State private var nextTarget: PersonalRecordsService.NextTarget?
    @State private var loadError: String?
    @State private var showNextTargetActions = false

    private let prService = PersonalRecordsService()

    init(
        exerciseId: UUID,
        exerciseName: String,
        exerciseCatalogKey: String? = nil,
        trackingStyle: ExerciseTrackingStyle = .strength,
        startWorkoutAction: (() -> Void)? = nil
    ) {
        self.exerciseId = exerciseId
        self.exerciseName = exerciseName
        self.exerciseCatalogKey = exerciseCatalogKey
        self.trackingStyle = trackingStyle
        self.startWorkoutAction = startWorkoutAction
    }

    private var resolvedExerciseName: String {
        ExerciseLocalizationService.displayName(catalogKey: exerciseCatalogKey, storedName: exerciseName)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {

            if trackingStyle == .strength {
                if let records {
                    ExercisePRSummaryView(
                        records: records,
                        nextTargetText: nextTarget?.text,
                        onTapNextTarget: (nextTarget == nil) ? nil : { showNextTargetActions = true }
                    )
                } else if loadError == nil {
                    ProgressView().frame(maxWidth: .infinity)
                }

                ExerciseTrendChartView(points: trendPoints)
            } else {
                activityInsights
            }

            NavigationLink {
                WorkoutHistoryScreen(filter: .exercise(exerciseId: exerciseId, exerciseName: resolvedExerciseName))
            } label: {
                Label(AppFormatting.localized("View full history"), systemImage: "clock.arrow.circlepath")
                    .font(.subheadline.weight(.semibold))
            }

            if let loadError {
                Text(loadError)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .task(id: "\(exerciseId.uuidString)-\(trackingStyle.rawValue)") { await reload() }
        .confirmationDialog("Next target", isPresented: $showNextTargetActions, titleVisibility: .visible) {
            if startWorkoutAction != nil {
                Button(AppFormatting.localized("Start workout and apply target")) {
                    applyNextTargetPrefill()
                    startWorkoutAction?()
                }
            }
            Button(AppFormatting.localized("Apply target for next workout")) {
                applyNextTargetPrefill()
            }
            Button(AppFormatting.localized("Cancel"), role: .cancel) {}
        } message: {
            if let text = nextTarget?.text { Text(text) }
        }
    }

    private var completedLogs: [WorkoutSetLog] {
        sessions.filter { $0.status == .completed }
            .flatMap(\.exercises)
            .filter { $0.exerciseId == exerciseId }
            .flatMap(\.setLogs)
            .filter(\.completed)
    }

    @ViewBuilder
    private var activityInsights: some View {
        let summary = ActivityInsightSummary(logs: completedLogs)
        let unit = DistanceUnit(rawValue: distanceUnitRaw) ?? .km
        VStack(alignment: .leading, spacing: 8) {
            if trackingStyle.showsDuration, let seconds = summary.longestDuration {
                LabeledContent(AppFormatting.localized("Longest logged duration"), value: durationText(seconds))
            }
            if trackingStyle.showsDistance, let kilometers = summary.longestDistanceKilometers {
                let value = unit.fromKilometers(kilometers).formatted(.number.precision(.fractionLength(0...2)))
                LabeledContent(AppFormatting.localized("Longest logged distance"), value: "\(value) \(unit.symbol)")
            }
            if trackingStyle == .repsOnly, let reps = summary.mostReps {
                LabeledContent(AppFormatting.localized("Most reps in a set"), value: "\(reps)")
            }
            if !summary.hasValues(for: trackingStyle) {
                Text(AppFormatting.localized("No completed measurements yet."))
                    .foregroundStyle(.secondary)
            } else {
                Text(AppFormatting.localized("Based on completed sets in finished workouts."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func durationText(_ seconds: Int) -> String {
        String(format: "%02d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
    }

    @MainActor
    private func reload() async {
        guard trackingStyle == .strength else { return }
        do {
            loadError = nil
            let rec = try prService.records(for: exerciseId, context: modelContext)
            records = rec
            trendPoints = try prService.trend(for: exerciseId, limit: 24, context: modelContext)
            nextTarget = try prService.nextTarget(for: exerciseId, records: rec, context: modelContext)
        } catch {
            loadError = "Progress failed to load: \(error)"
            records = nil
            trendPoints = []
            nextTarget = nil
        }
    }

    @MainActor
    private func applyNextTargetPrefill() {
        guard let t = nextTarget else { return }
        goalPrefill.set(GoalPrefillStore.Prefill(
            exerciseId: exerciseId,
            weight: t.targetWeight,
            reps: t.targetReps
        ))
    }
}

/// Summarizes actual measurements only; planned values are never treated as results.
struct ActivityInsightSummary {
    let longestDuration: Int?
    let longestDistanceKilometers: Double?
    let mostReps: Int?

    init(logs: [WorkoutSetLog]) {
        let completed = logs.filter(\.completed)
        longestDuration = completed.compactMap(\.actualDurationSeconds).filter { $0 > 0 }.max()
        longestDistanceKilometers = completed.compactMap(\.actualDistance).filter { $0.isFinite && $0 > 0 }.max()
        mostReps = completed.compactMap(\.reps).filter { $0 > 0 }.max()
    }

    func hasValues(for style: ExerciseTrackingStyle) -> Bool {
        (style.showsDuration && longestDuration != nil)
            || (style.showsDistance && longestDistanceKilometers != nil)
            || (style == .repsOnly && mostReps != nil)
    }
}
