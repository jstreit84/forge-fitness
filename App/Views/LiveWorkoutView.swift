import SwiftUI

struct LiveWorkoutView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("unit") private var unit: WeightUnit = .regional
    @State private var isPicking = false
    @State private var confirmDiscard = false
    @State private var confirmFinish = false
    @State private var plateTarget: PlateTarget?
    @State private var guide: ExerciseInfo?

    struct PlateTarget: Identifiable {
        let id = UUID()
        var weight: Double
    }

    var body: some View {
        NavigationStack {
            if let live = store.live {
                List {
                    Section { header(live) }
                    ForEach(live.exercises) { exercise in
                        ExerciseSection(exercise: exercise, unit: unit, showPlates: { plateTarget = PlateTarget(weight: $0) },
                                        showGuide: { guide = exercise.info })
                    }
                    Section {
                        Button("Add exercises", systemImage: "plus") { isPicking = true }
                        TextField("Workout notes", text: text(\.notes), axis: .vertical)
                        Button("Discard workout", role: .destructive) { confirmDiscard = true }
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom) { RestBar() }
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Minimize", systemImage: "chevron.down") { dismiss() }
                    }
                    ToolbarItem(placement: .principal) {
                        Text(live.startedAt, style: .timer).monospacedDigit().font(.headline)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Finish") {
                            if live.nextSet == nil { store.finish() } else { confirmFinish = true }
                        }
                        .fontWeight(.semibold)
                        .disabled(live.doneSetCount == 0)
                    }
                }
                .confirmationDialog("Some sets aren't ticked off", isPresented: $confirmFinish, titleVisibility: .visible) {
                    Button("Finish anyway") { store.finish() }
                } message: { Text("Only ticked sets are saved.") }
                .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                    Button("Discard", role: .destructive) { store.discard() }
                }
                .sheet(isPresented: $isPicking) { ExercisePicker { store.add($0) } }
                .sheet(item: $plateTarget) { PlateCalculator(target: $0.weight, unit: unit) }
                .sheet(item: $guide) { ExerciseGuideSheet(info: $0) }
            }
        }
    }

    private func header(_ live: LiveWorkout) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Workout name", text: text(\.name)).font(.title2.weight(.bold))
            HStack {
                StatTile(label: "Volume", value: "\(Int(unit.fromKg(live.volumeKg)))", unit: unit.rawValue, symbol: "scalemass")
                StatTile(label: "Sets", value: "\(live.doneSetCount)", symbol: "checkmark")
                StatTile(label: "Heart rate", value: store.heartRate.map { "\(Int($0))" } ?? "-", unit: "bpm", symbol: "heart")
            }
        }
    }

    private func text(_ path: WritableKeyPath<LiveWorkout, String>) -> Binding<String> {
        Binding(get: { store.live?[keyPath: path] ?? "" }, set: { new in store.update { $0[keyPath: path] = new } })
    }
}

private struct ExerciseSection: View {
    let exercise: LiveExercise
    let unit: WeightUnit
    let showPlates: (Double) -> Void
    let showGuide: () -> Void
    @Environment(WorkoutStore.self) private var store

    var body: some View {
        Section {
            HStack {
                VStack(alignment: .leading) {
                    Text(exercise.info.name).font(.headline)
                    if let group = exercise.superset {
                        Text("Superset \(group)").font(.caption).foregroundStyle(Theme.accent)
                    }
                }
                Spacer()
                Button(action: showGuide) { Image(systemName: "info.circle").font(.title3).frame(width: 36, height: 36) }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("How to do \(exercise.info.name)")
                menu
            }
            if let note = exercise.coachNote {
                Label(note, systemImage: "target").font(.footnote).foregroundStyle(Theme.accent)
            }
            TextField("Notes", text: Binding(get: { exercise.notes }, set: { new in edit { $0.notes = new } }))
                .font(.footnote)
            HStack {
                Text("Set").frame(width: 34)
                Text("Previous").frame(maxWidth: .infinity, alignment: .leading)
                Text(exercise.info.mode == .weightReps ? unit.rawValue : "+\(unit.rawValue)").frame(width: 66)
                Text(exercise.info.mode.countLabel).frame(width: 52)
                Text("Done").frame(width: 40)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { index, set in
                SetRow(number: index + 1, set: set, mode: exercise.info.mode, unit: unit)
                    .swipeActions {
                        Button("Delete", role: .destructive) {
                            edit { $0.sets.removeAll { $0.id == set.id } }
                        }
                    }
            }
            Button("Add set", systemImage: "plus") {
                edit { exercise in
                    // Start from the set above, which is nearly always what comes next.
                    let last = exercise.sets.last
                    exercise.sets.append(LiveSet(previousWeightKg: last?.plannedWeightKg, previousReps: last?.plannedReps))
                }
            }
            .font(.subheadline)
        }
    }

    private var menu: some View {
        Menu {
            Menu("Rest: \(NumberText.clock(Double(exercise.restSeconds)))") {
                ForEach([0, 30, 45, 60, 75, 90, 120, 150, 180, 240, 300], id: \.self) { seconds in
                    Button(seconds == 0 ? "Off" : NumberText.clock(Double(seconds))) { edit { $0.restSeconds = seconds } }
                }
            }
            if exercise.info.mode == .weightReps {
                Button("Plate calculator", systemImage: "circle.circle") {
                    let set = exercise.sets.first { !$0.isDone } ?? exercise.sets.last
                    showPlates(unit.fromKg(set?.plannedWeightKg ?? 0))
                }
                Button("Add warm-up sets", systemImage: "thermometer.low", action: addWarmups)
            }
            Button(exercise.superset == nil ? "Superset with next" : "Remove from superset", systemImage: "link", action: toggleSuperset)
            Button("Move up", systemImage: "arrow.up") { move(-1) }
            Button("Move down", systemImage: "arrow.down") { move(1) }
            Button("Remove exercise", systemImage: "trash", role: .destructive) {
                store.update { $0.exercises.removeAll { $0.id == exercise.id } }
            }
        } label: {
            Image(systemName: "ellipsis.circle").font(.title3).accessibilityLabel("Options for \(exercise.info.name)")
        }
    }

    private func edit(_ change: (inout LiveExercise) -> Void) {
        store.update { live in
            guard let i = live.exercises.firstIndex(where: { $0.id == exercise.id }) else { return }
            change(&live.exercises[i])
        }
    }

    private func move(_ offset: Int) {
        store.update { live in
            guard let i = live.exercises.firstIndex(where: { $0.id == exercise.id }),
                  live.exercises.indices.contains(i + offset) else { return }
            live.exercises.swapAt(i, i + offset)
        }
    }

    private func toggleSuperset() {
        store.update { live in
            guard let i = live.exercises.firstIndex(where: { $0.id == exercise.id }) else { return }
            if live.exercises[i].superset != nil {
                live.exercises[i].superset = nil
            } else if i + 1 < live.exercises.count {
                let group = live.exercises[i + 1].superset ?? (live.exercises.compactMap(\.superset).max() ?? 0) + 1
                live.exercises[i].superset = group
                live.exercises[i + 1].superset = group
            }
        }
    }

    /// Three lighter sets at 40, 60 and 80 percent of the first working set.
    private func addWarmups() {
        guard let work = exercise.sets.first(where: { $0.kind != .warmup }),
              let kg = work.plannedWeightKg, kg > 0 else { return }
        let warmups = [(0.4, 10), (0.6, 6), (0.8, 3)].map { share, reps in
            let rounded = (unit.fromKg(kg * share) / unit.step).rounded() * unit.step
            return LiveSet(kind: .warmup, weightKg: unit.toKg(rounded), reps: reps)
        }
        edit { exercise in
            exercise.sets.removeAll { $0.kind == .warmup && !$0.isDone }
            exercise.sets.insert(contentsOf: warmups, at: 0)
        }
    }
}

private struct SetRow: View {
    let number: Int
    let set: LiveSet
    let mode: TrackingMode
    let unit: WeightUnit
    @Environment(WorkoutStore.self) private var store

    var body: some View {
        HStack {
            Menu {
                Picker("Type", selection: Binding(get: { set.kind }, set: { new in edit { $0.kind = new } })) {
                    ForEach(SetKind.allCases) { Text($0.label).tag($0) }
                }
                Picker("RPE", selection: Binding(get: { set.rpe }, set: { new in edit { $0.rpe = new } })) {
                    Text("No RPE").tag(Double?.none)
                    ForEach([6, 6.5, 7, 7.5, 8, 8.5, 9, 9.5, 10], id: \.self) { value in
                        Text(NumberText.short(value)).tag(Double?.some(value))
                    }
                }
                .pickerStyle(.menu)
            } label: {
                Text(set.kind.badge ?? "\(number)").fontWeight(.semibold).frame(width: 34, height: 32)
            }
            .accessibilityLabel("Set \(number), \(set.kind.label)")
            VStack(alignment: .leading, spacing: 0) {
                Text(previous).font(.subheadline)
                if let rpe = set.rpe { Text("RPE \(NumberText.short(rpe))").font(.caption2) }
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            NumberField(placeholder: set.plannedWeightKg.map { unit.text($0) } ?? "0", value: weight)
                .fieldBox(width: 66)
                .accessibilityLabel("Weight in \(unit.rawValue)")
            NumberField(placeholder: set.plannedReps.map(String.init) ?? "0", value: reps, decimal: false)
                .fieldBox(width: 52)
                .accessibilityLabel(mode.countLabel)
            Button {
                store.update { $0.toggleSet(set.id) }
            } label: {
                Image(systemName: set.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(set.isDone ? Color.green : Color.secondary)
                    .frame(width: 40, height: 36)
            }
            .buttonStyle(.plain)
            .disabled(!set.isDone && set.plannedReps == nil)
            .accessibilityLabel(set.isDone ? "Mark set not done" : "Mark set done")
            .sensoryFeedback(.success, trigger: set.isDone) { _, isDone in isDone }
        }
        .buttonStyle(.borderless)
        .listRowBackground(set.isDone ? Color.green.opacity(0.12) : nil)
    }

    private var previous: String {
        guard set.previousReps != nil else { return "-" }
        return LiveSet(weightKg: set.previousWeightKg, reps: set.previousReps).text(mode: mode, unit: unit)
    }

    private var weight: Binding<Double?> {
        Binding(get: { set.weightKg.map(unit.fromKg) }, set: { new in edit { $0.weightKg = new.map(unit.toKg) } })
    }

    private var reps: Binding<Double?> {
        // Capped so that a stray long number cannot overflow an integer.
        Binding(get: { set.reps.map(Double.init) }, set: { new in edit { $0.reps = new.map { Int(min($0, 99_999)) } } })
    }

    private func edit(_ change: (inout LiveSet) -> Void) {
        store.update { $0.updateSet(set.id, change) }
    }
}

private extension View {
    func fieldBox(width: CGFloat) -> some View {
        multilineTextAlignment(.center)
            .frame(width: width, height: 34)
            .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct RestBar: View {
    @Environment(WorkoutStore.self) private var store

    var body: some View {
        if let end = store.live?.restEndsAt {
            TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                let left = end.timeIntervalSince(timeline.date)
                if left > 0 {
                    HStack {
                        Button("-15") { shift(-15) }
                        Spacer()
                        Label(NumberText.clock(left), systemImage: "timer").font(.title3.weight(.semibold)).monospacedDigit()
                        Spacer()
                        Button("+15") { shift(15) }
                        Button("Skip") { store.update { $0.restEndsAt = nil } }
                    }
                    .buttonStyle(.bordered)
                    .padding(12)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal)
                }
            }
        }
    }

    private func shift(_ seconds: Double) {
        store.update { $0.restEndsAt = $0.restEndsAt?.addingTimeInterval(seconds) }
    }
}

private struct PlateCalculator: View {
    let unit: WeightUnit
    @State private var target: Double?
    @State private var bar: Double

    init(target: Double, unit: WeightUnit) {
        self.unit = unit
        _target = State(initialValue: target > 0 ? target : nil)
        _bar = State(initialValue: unit == .lb ? 45 : 20)
    }

    var body: some View {
        let available: [Double] = unit == .lb ? [45, 35, 25, 10, 5, 2.5] : [25, 20, 15, 10, 5, 2.5, 1.25]
        let result = WorkoutMath.plates(target: min(target ?? 0, 2000), bar: bar, available: available)
        NavigationStack {
            Form {
                LabeledContent("Target (\(unit.rawValue))") {
                    NumberField(placeholder: "0", value: $target).multilineTextAlignment(.trailing)
                }
                Picker("Bar", selection: $bar) {
                    ForEach(unit == .lb ? [45.0, 35, 15, 0] : [20.0, 15, 10, 0], id: \.self) {
                        Text($0 == 0 ? "No bar" : "\(NumberText.short($0)) \(unit.rawValue)").tag($0)
                    }
                }
                Section("Each side") {
                    if result.perSide.isEmpty {
                        Text("Just the bar").foregroundStyle(.secondary)
                    } else {
                        Text(result.perSide.map { NumberText.short($0) }.joined(separator: " + ")).font(.title2.weight(.semibold))
                    }
                    if result.missing > 0 {
                        Text("\(NumberText.short(result.missing)) \(unit.rawValue) short with standard plates").foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Plate calculator")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium])
    }
}

struct SummaryView: View {
    let summary: WorkoutStore.Summary
    @Environment(\.dismiss) private var dismiss
    @AppStorage("unit") private var unit: WeightUnit = .regional

    var body: some View {
        let workout = summary.workout
        NavigationStack {
            List {
                Section {
                    LabeledContent("Duration", value: (workout.endedAt ?? .now).timeIntervalSince(workout.startedAt).shortDuration)
                    LabeledContent("Volume", value: "\(Int(unit.fromKg(workout.volumeKg))) \(unit.rawValue)")
                    LabeledContent("Sets", value: "\(workout.doneSetCount)")
                }
                if !summary.records.isEmpty {
                    Section("Personal records") {
                        ForEach(summary.records) { record in
                            Label {
                                VStack(alignment: .leading) {
                                    Text(record.exercise)
                                    Text("\(record.kind.rawValue): \(format(record))").font(.subheadline).foregroundStyle(.secondary)
                                }
                            } icon: { Image(systemName: "trophy.fill").foregroundStyle(Theme.accent) }
                        }
                    }
                }
            }
            .navigationTitle("Workout saved")
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    private func format(_ record: WorkoutMath.Record) -> String {
        switch record.kind {
        case .weight, .oneRepMax: return "\(NumberText.short((unit.fromKg(record.value) * 10).rounded() / 10)) \(unit.rawValue)"
        case .volume: return "\(Int(unit.fromKg(record.value))) \(unit.rawValue)"
        case .reps: return "\(Int(record.value))"
        case .time: return NumberText.clock(record.value)
        }
    }
}
