import SwiftUI
import SwiftData

struct RoutineItemEditorScreen: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var item: WorkoutRoutineItem

    private var exerciseDisplayName: String {
        item.exercise.map { ExerciseLocalizationService.displayName(for: $0) } ?? AppFormatting.localized("Unknown")
    }

    var body: some View {
        List {
            Section(AppFormatting.localized("Exercise")) {
                Text(exerciseDisplayName)
                    .font(.headline)

                TextField(AppFormatting.localized("Notes"), text: Binding(
                    get: { item.notes ?? "" },
                    set: { item.notes = $0.isEmpty ? nil : $0 }
                ), axis: .vertical)
                .lineLimit(2...6)
            }

            Section(AppFormatting.localized("Tracking")) {
                Picker(AppFormatting.localized("Segment"), selection: Binding(
                    get: { item.segment },
                    set: {
                        item.segment = $0
                        try? modelContext.save()
                    }
                )) {
                    ForEach(WorkoutExerciseSegment.allCases, id: \.self) { segment in
                        Text(segment.displayName).tag(segment)
                    }
                }
                .pickerStyle(.segmented)

                Picker(AppFormatting.localized("Style"), selection: Binding(
                    get: { item.trackingStyle },
                    set: {
                        item.trackingStyle = $0
                        applyStyleToPlans($0)
                        try? modelContext.save()
                    }
                )) {
                    ForEach(ExerciseTrackingStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
            }

            Section(AppFormatting.localized("Insights")) {
                if let ex = item.exercise {
                    ExerciseInsightsSectionView(exerciseId: ex.id, exerciseName: ExerciseLocalizationService.displayName(for: ex), trackingStyle: item.trackingStyle)
                } else {
                    ContentUnavailableView(AppFormatting.localized("No exercise selected"),
                        systemImage: "dumbbell",
                        description: Text(AppFormatting.localized("Pick an exercise to see PRs, trends, and history."))
                    )
                    .listRowSeparator(.hidden)
                }
            }

            Section(AppFormatting.localized("Set plans")) {
                if setPlansSorted.isEmpty {
                    ContentUnavailableView(AppFormatting.localized("No planned rows"),
                        systemImage: "plus.circle",
                        description: Text(item.trackingStyle == .notesOnly
                                          ? "This exercise is notes-only."
                                          : "Add planned rows for this exercise.")
                    )
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(setPlansSorted) { plan in
                        SetPlanRow(plan: plan, style: item.trackingStyle)
                    }
                    .onMove(perform: movePlans)
                    .onDelete(perform: deletePlans)
                }

                if item.trackingStyle != .notesOnly {
                    Button { addPlan() } label: {
                        Label(AppFormatting.localized("Add set"), systemImage: "plus")
                    }
                }

                if !setPlansSorted.isEmpty {
                    Button(role: .destructive) { clearAllPlans() } label: {
                        Label(AppFormatting.localized("Clear all"), systemImage: "trash")
                    }
                }
            }
        }
        .navigationTitle(item.exercise != nil ? exerciseDisplayName : AppFormatting.localized("Exercise"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { EditButton() } }
        .onChange(of: item.setPlans.count) { _, _ in normalizePlanOrders() }
    }

    private var setPlansSorted: [WorkoutSetPlan] {
        item.setPlans.sorted { $0.order < $1.order }
    }

    private func applyStyleToPlans(_ style: ExerciseTrackingStyle) {
        if style == .notesOnly {
            clearAllPlans()
            return
        }

        // Ensure at least 1 row for styles that use rows
        if item.setPlans.isEmpty {
            addPlan()
        }

        // Scrub irrelevant targets (avoid stale data)
        for p in item.setPlans {
            if !style.showsReps { p.targetReps = nil }
            if !style.showsWeight { p.targetWeight = nil }
            if !style.showsRPE { p.targetRPE = nil }
            if !style.showsDuration { p.targetDurationSeconds = nil }
            if !style.showsDistance { p.targetDistance = nil }
        }

        normalizePlanOrders()
    }

    private func clearAllPlans() {
        let sorted = setPlansSorted
        for p in sorted { modelContext.delete(p) }
        item.setPlans.removeAll()
        try? modelContext.save()
    }

    private func addPlan() {
        let nextOrder = (item.setPlans.map(\.order).max() ?? -1) + 1
        let last = setPlansSorted.last

        let p = WorkoutSetPlan(
            order: nextOrder,
            targetReps: last?.targetReps,
            targetWeight: last?.targetWeight,
            weightUnit: last?.weightUnit ?? .kg,
            targetRPE: last?.targetRPE,
            restSeconds: last?.restSeconds ?? 90,
            routineItem: item
        )

        // Copy cardio/timed targets too (if you add them to the model — see next section)
        p.targetDurationSeconds = last?.targetDurationSeconds
        p.targetDistance = last?.targetDistance

        item.setPlans.append(p)
        normalizePlanOrders()
        try? modelContext.save()
    }

    private func movePlans(from: IndexSet, to: Int) {
        var sorted = setPlansSorted
        sorted.move(fromOffsets: from, toOffset: to)
        for (idx, p) in sorted.enumerated() { p.order = idx }
        try? modelContext.save()
    }

    private func deletePlans(_ indexSet: IndexSet) {
        let sorted = setPlansSorted
        for i in indexSet { modelContext.delete(sorted[i]) }
        normalizePlanOrders()
        try? modelContext.save()
    }

    private func normalizePlanOrders() {
        let sorted = setPlansSorted
        for (idx, p) in sorted.enumerated() { p.order = idx }
    }
}

private struct SetPlanRow: View {
    @Bindable var plan: WorkoutSetPlan

    @AppStorage(UnitPreferences.Keys.distanceUnitRaw)
    private var preferredDistanceUnitRaw: String = DistanceUnit.km.rawValue

    let style: ExerciseTrackingStyle

    private var preferredDistanceUnit: DistanceUnit {
        DistanceUnit(rawValue: preferredDistanceUnitRaw) ?? .km
    }

    private var repsBinding: Binding<String> {
        Binding(
            get: { plan.targetReps.map(String.init) ?? "" },
            set: { plan.targetReps = Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        )
    }

    private var weightBinding: Binding<String> {
        Binding(
            get: {
                guard let w = plan.targetWeight else { return "" }
                return w.rounded() == w ? String(Int(w)) : String(w)
            },
            set: {
                let t = $0.trimmingCharacters(in: .whitespacesAndNewlines)
                if t.isEmpty { plan.targetWeight = nil; return }
                plan.targetWeight = Double(t.replacingOccurrences(of: ",", with: "."))
            }
        )
    }

    private var rpeBinding: Binding<String> {
        Binding(
            get: {
                guard let r = plan.targetRPE else { return "" }
                return r.rounded() == r ? String(Int(r)) : String(r)
            },
            set: {
                let t = $0.trimmingCharacters(in: .whitespacesAndNewlines)
                if t.isEmpty { plan.targetRPE = nil; return }
                plan.targetRPE = Double(t.replacingOccurrences(of: ",", with: "."))
            }
        )
    }

    private var durationMinutesBinding: Binding<String> {
        Binding(
            get: {
                guard let s = plan.targetDurationSeconds else { return "" }
                let mins = Double(s) / 60.0
                return mins.rounded() == mins ? String(Int(mins)) : String(mins)
            },
            set: {
                let t = $0.trimmingCharacters(in: .whitespacesAndNewlines)
                if t.isEmpty { plan.targetDurationSeconds = nil; return }
                let v = Double(t.replacingOccurrences(of: ",", with: ".")) ?? 0
                plan.targetDurationSeconds = Int((v * 60.0).rounded())
            }
        )
    }

    private var distanceBinding: Binding<String> {
        Binding(
            get: {
                guard let d = plan.targetDistance(in: preferredDistanceUnit) else { return "" }
                let rounded = (d * 10).rounded() / 10
                return rounded.rounded() == rounded ? String(Int(rounded)) : String(format: "%.1f", rounded)
            },
            set: {
                let t = $0.trimmingCharacters(in: .whitespacesAndNewlines)
                if t.isEmpty {
                    plan.setTargetDistance(nil, preferredUnit: preferredDistanceUnit)
                    return
                }
                let parsed = Double(t.replacingOccurrences(of: ",", with: ".")) ?? 0
                plan.setTargetDistance(parsed == 0 ? nil : parsed, preferredUnit: preferredDistanceUnit)
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(style == .notesOnly ? AppFormatting.localized("Row") : AppFormatting.localizedFormat("Set %lld", Int64(plan.order + 1)))
                    .font(.headline)
                Spacer()
            }

            if style.showsReps || style.showsWeight {
                HStack(spacing: 10) {
                    if style.showsReps {
                        LabeledContent(String(localized: "common.reps", defaultValue: "Reps")) {
                            TextField(AppFormatting.localized("—"), text: repsBinding)
                                .multilineTextAlignment(.trailing)
                                .keyboardType(.numberPad)
                                .frame(width: 70)
                                .textFieldStyle(.roundedBorder)
                        }
                    }
                    if style.showsWeight {
                        LabeledContent(String(localized: "common.weight", defaultValue: "Weight")) {
                            HStack(spacing: 6) {
                                TextField(AppFormatting.localized("—"), text: weightBinding)
                                    .multilineTextAlignment(.trailing)
                                    .keyboardType(.decimalPad)
                                    .frame(width: 90)
                                    .textFieldStyle(.roundedBorder)

                                Picker("", selection: Binding(
                                    get: { plan.weightUnit },
                                    set: { plan.weightUnit = $0 }
                                )) {
                                    ForEach(WeightUnit.allCases, id: \.self) { u in
                                        Text(u.rawValue).tag(u)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                            }
                        }
                    }
                }
            }

            if style.showsDuration || style.showsDistance {
                HStack(spacing: 10) {
                    if style.showsDuration {
                        LabeledContent(String(localized: "routines.plan.duration_minutes", defaultValue: "Duration (min)")) {
                            TextField(AppFormatting.localized("—"), text: durationMinutesBinding)
                                .multilineTextAlignment(.trailing)
                                .keyboardType(.decimalPad)
                                .frame(width: 90)
                                .textFieldStyle(.roundedBorder)
                        }
                    }
                    if style.showsDistance {
                        LabeledContent(String(localized: "common.distance", defaultValue: "Distance")) {
                            HStack(spacing: 6) {
                                TextField(AppFormatting.localized("—"), text: distanceBinding)
                                    .multilineTextAlignment(.trailing)
                                    .keyboardType(.decimalPad)
                                    .frame(width: 90)
                                    .textFieldStyle(.roundedBorder)

                                Text(preferredDistanceUnit.symbol)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            if style.showsRPE || style.showsRest {
                HStack(spacing: 10) {
                    if style.showsRPE {
                        LabeledContent(String(localized: "common.rpe", defaultValue: "RPE")) {
                            TextField(AppFormatting.localized("—"), text: rpeBinding)
                                .multilineTextAlignment(.trailing)
                                .keyboardType(.decimalPad)
                                .frame(width: 70)
                                .textFieldStyle(.roundedBorder)
                        }
                    }
                    if style.showsRest {
                        LabeledContent(String(localized: "common.rest", defaultValue: "Rest")) {
                            Stepper(value: Binding(
                                get: { plan.restSeconds ?? 90 },
                                set: { plan.restSeconds = $0 }
                            ), in: 0...600, step: 15) {
                                Text(String(format: String(localized: "routines.plan.rest_seconds.compact", defaultValue: "%llds"), Int64(plan.restSeconds ?? 90)))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }
}
