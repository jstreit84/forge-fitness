import SwiftData
import SwiftUI

struct TrainView: View {
    let openWorkout: () -> Void
    @Environment(WorkoutStore.self) private var store
    @Environment(\.modelContext) private var context
    @Query(sort: \Routine.order) private var routines: [Routine]
    @Query(sort: \Workout.startedAt, order: .reverse) private var workouts: [Workout]
    @AppStorage("unit") private var unit: WeightUnit = .regional
    @State private var editing: Routine?
    @State private var isAdding = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        if store.live == nil { store.startEmpty() }
                        openWorkout()
                    } label: {
                        Label(store.live == nil ? "Start empty workout" : "Return to workout", systemImage: "play.fill")
                            .font(.headline)
                    }
                    NavigationLink { BuildWorkoutView(openWorkout: openWorkout) } label: {
                        Label("Build a workout", systemImage: "wand.and.stars").font(.headline)
                    }
                }
                Section("Routines") {
                    ForEach(routines) { routine in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(routine.name).font(.headline)
                                Text(routine.exercises.map(\.info.name).joined(separator: ", "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                            Spacer()
                            Button("Start") {
                                store.start(routine)
                                openWorkout()
                            }
                            .buttonStyle(.bordered)
                            .disabled(store.live != nil)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { editing = routine }
                        .accessibilityAction(named: "Edit routine") { editing = routine }
                    }
                    .onDelete { offsets in
                        for i in offsets { context.delete(routines[i]) }
                        saveAndSync()
                    }
                    .onMove { source, destination in
                        var ordered = routines
                        ordered.move(fromOffsets: source, toOffset: destination)
                        for (i, routine) in ordered.enumerated() { routine.order = i }
                        saveAndSync()
                    }
                    Button("New routine", systemImage: "plus") { isAdding = true }
                }
                Section("History") {
                    if workouts.isEmpty { Text("Finished workouts show up here.").foregroundStyle(.secondary) }
                    ForEach(workouts) { workout in
                        NavigationLink { WorkoutDetailView(workout: workout, openWorkout: openWorkout) } label: {
                            WorkoutRow(workout: workout, unit: unit)
                        }
                    }
                }
            }
            .navigationTitle("Train")
            .toolbar { EditButton() }
            .sheet(item: $editing) { RoutineEditor(routine: $0) }
            .sheet(isPresented: $isAdding) { RoutineEditor(routine: nil) }
        }
    }

    private func saveAndSync() {
        try? context.save()
        store.pushContext()
    }
}

struct WorkoutRow: View {
    let workout: Workout
    let unit: WeightUnit

    var body: some View {
        let exercises = workout.exercises
        VStack(alignment: .leading, spacing: 4) {
            Text(workout.name).font(.headline)
            Text(workout.startedAt.formatted(date: .abbreviated, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 14) {
                Label(workout.duration.shortDuration, systemImage: "clock")
                Label("\(Int(unit.fromKg(exercises.reduce(0) { $0 + $1.volumeKg }))) \(unit.rawValue)", systemImage: "scalemass")
                if let bpm = workout.averageHeartRate { Label("\(Int(bpm))", systemImage: "heart") }
            }
            .font(.caption)
        }
    }
}

struct WorkoutDetailView: View {
    let workout: Workout
    let openWorkout: () -> Void
    @Environment(WorkoutStore.self) private var store
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage("unit") private var unit: WeightUnit = .regional
    @Query private var routines: [Routine]
    @State private var confirmDelete = false
    @State private var savedRoutine = false

    var body: some View {
        List {
            Section {
                LabeledContent("Date", value: workout.startedAt.formatted(date: .long, time: .shortened))
                LabeledContent("Duration", value: workout.duration.shortDuration)
                if let bpm = workout.averageHeartRate { LabeledContent("Average heart rate", value: "\(Int(bpm)) bpm") }
                if let bpm = workout.maxHeartRate { LabeledContent("Peak heart rate", value: "\(Int(bpm)) bpm") }
                if let kcal = workout.activeKilocalories { LabeledContent("Active energy", value: "\(Int(kcal)) kcal") }
                if !workout.notes.isEmpty { Text(workout.notes) }
            }
            ForEach(workout.exercises) { exercise in
                Section(exercise.info.name) {
                    ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { index, set in
                        HStack {
                            Text(set.kind.badge ?? "\(index + 1)").foregroundStyle(.secondary).frame(width: 28, alignment: .leading)
                            Text(set.text(mode: exercise.info.mode, unit: unit))
                            Spacer()
                            if let rpe = set.rpe { Text("RPE \(NumberText.short(rpe))").foregroundStyle(.secondary) }
                        }
                    }
                    if !exercise.notes.isEmpty { Text(exercise.notes).font(.footnote).foregroundStyle(.secondary) }
                }
            }
            Section {
                Button("Do this workout again") {
                    store.repeatWorkout(workout)
                    openWorkout()
                }
                .disabled(store.live != nil)
                Button(savedRoutine ? "Saved to routines" : "Save as routine") {
                    context.insert(Routine(name: workout.name, order: (routines.map(\.order).max() ?? -1) + 1,
                                           exercises: clearedForReuse(workout.exercises)))
                    try? context.save()
                    store.pushContext()
                    savedRoutine = true
                }
                .disabled(savedRoutine)
                Button("Delete workout", role: .destructive) { confirmDelete = true }
            }
        }
        .navigationTitle(workout.name)
        .confirmationDialog("Delete this workout?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                dismiss()
                context.delete(workout)
                try? context.save()
            }
        } message: { Text("It stays in Apple Health unless you delete it there too.") }
    }
}

struct RoutineEditor: View {
    let routine: Routine?
    @Environment(WorkoutStore.self) private var store
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var routines: [Routine]
    @State private var name: String
    @State private var exercises: [LiveExercise]
    @State private var isPicking = false

    init(routine: Routine?) {
        self.routine = routine
        _name = State(initialValue: routine?.name ?? "")
        _exercises = State(initialValue: routine?.exercises ?? [])
    }

    var body: some View {
        NavigationStack {
            List {
                TextField("Routine name", text: $name)
                Section("Exercises") {
                    ForEach($exercises) { $exercise in
                        VStack(alignment: .leading) {
                            Text(exercise.info.name).font(.headline)
                            Stepper("\(exercise.sets.count) sets", value: setCount($exercise), in: 1...20)
                            Stepper("Rest \(NumberText.clock(Double(exercise.restSeconds)))", value: $exercise.restSeconds, in: 0...600, step: 15)
                        }
                    }
                    .onDelete { exercises.remove(atOffsets: $0) }
                    .onMove { exercises.move(fromOffsets: $0, toOffset: $1) }
                    Button("Add exercises", systemImage: "plus") { isPicking = true }
                }
            }
            .navigationTitle(routine == nil ? "New routine" : "Edit routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { EditButton() }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(trimmedName.isEmpty || exercises.isEmpty)
                }
            }
            .sheet(isPresented: $isPicking) {
                ExercisePicker { exercises += $0.map { LiveExercise(info: $0, sets: [LiveSet(), LiveSet(), LiveSet()]) } }
            }
        }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    private func setCount(_ exercise: Binding<LiveExercise>) -> Binding<Int> {
        Binding(get: { exercise.wrappedValue.sets.count }, set: { count in
            var sets = exercise.wrappedValue.sets
            while sets.count < count { sets.append(LiveSet()) }
            while sets.count > max(1, count) { sets.removeLast() }
            exercise.wrappedValue.sets = sets
        })
    }

    private func save() {
        if let routine {
            routine.name = trimmedName
            routine.exercises = exercises
        } else {
            context.insert(Routine(name: trimmedName, order: (routines.map(\.order).max() ?? -1) + 1, exercises: exercises))
        }
        try? context.save()
        store.pushContext()
        dismiss()
    }
}

struct ExercisePicker: View {
    let onPick: ([ExerciseInfo]) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var custom: [CustomExercise]
    @State private var search = ""
    @State private var muscle: MuscleGroup?
    @State private var picked: [ExerciseInfo] = []
    @State private var isCreating = false
    @State private var guide: ExerciseInfo?
    @State private var draft = ExerciseInfo(name: "", muscle: .chest)

    private var matches: [ExerciseInfo] {
        let words = search.lowercased().split(separator: " ")
        return (ExerciseLibrary.all + custom.map(\.info))
            .filter { muscle == nil || $0.muscle == muscle }
            .filter { info in words.allSatisfy { info.name.lowercased().contains($0) } }
            .sorted { $0.name < $1.name }
    }

    var body: some View {
        NavigationStack {
            List {
                Picker("Muscle", selection: $muscle) {
                    Text("All").tag(MuscleGroup?.none)
                    ForEach(MuscleGroup.allCases) { Text($0.rawValue).tag(MuscleGroup?.some($0)) }
                }
                ForEach(matches) { info in
                    HStack {
                        Button {
                            if let i = picked.firstIndex(of: info) { picked.remove(at: i) } else { picked.append(info) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(info.name)
                                    Text(info.muscle.rawValue).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if picked.contains(info) { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent) }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(picked.contains(info) ? .isSelected : [])
                        Button { guide = info } label: { Image(systemName: "info.circle").frame(width: 36, height: 36) }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("How to do \(info.name)")
                    }
                }
                Button("Create \(search.isEmpty ? "an exercise" : "\"\(search)\"")", systemImage: "plus") {
                    draft = ExerciseInfo(name: search, muscle: muscle ?? .chest)
                    isCreating = true
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
            .navigationTitle("Exercises")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(picked.isEmpty ? "Add" : "Add \(picked.count)") {
                        onPick(picked)
                        dismiss()
                    }
                    .disabled(picked.isEmpty)
                }
            }
            .sheet(isPresented: $isCreating) { creator }
            .sheet(item: $guide) { ExerciseGuideSheet(info: $0) }
        }
    }

    private var creator: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $draft.name)
                Picker("Muscle", selection: $draft.muscle) {
                    ForEach(MuscleGroup.allCases) { Text($0.rawValue).tag($0) }
                }
                Picker("Track", selection: $draft.mode) {
                    ForEach(TrackingMode.allCases) { Text($0.label).tag($0) }
                }
            }
            .navigationTitle("New exercise")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { isCreating = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        draft.name = draft.name.trimmingCharacters(in: .whitespaces)
                        context.insert(CustomExercise(draft))
                        try? context.save()
                        picked.append(draft)
                        search = ""
                        isCreating = false
                    }
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty || isTaken(draft.name))
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func isTaken(_ name: String) -> Bool {
        let name = name.trimmingCharacters(in: .whitespaces)
        return ExerciseLibrary.byName[name] != nil || custom.contains { $0.name == name }
    }
}
