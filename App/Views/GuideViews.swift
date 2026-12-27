import SwiftData
import SwiftUI

/// Pick muscles and equipment, get a workout, and see how to do each exercise.
struct BuildWorkoutView: View {
    let openWorkout: () -> Void
    @Environment(WorkoutStore.self) private var store
    @Environment(\.modelContext) private var context
    @Query private var routines: [Routine]
    @AppStorage(Gear.storageKey) private var storedGear = Gear.everything
    @AppStorage("trainingGoal") private var goal: TrainingGoal = .muscle
    @State private var muscles: [MuscleGroup] = []
    @State private var workout: [ExerciseInfo] = []
    @State private var isSaved = false

    init(muscles: [MuscleGroup] = [], openWorkout: @escaping () -> Void) {
        self.openWorkout = openWorkout
        _muscles = State(initialValue: muscles)
    }

    private var gear: Set<Gear> { Gear.decode(storedGear) }
    private var name: String { muscles.map(\.rawValue).joined(separator: ", ") }

    var body: some View {
        List {
            Section("What do you want to train?") {
                ChipGrid(items: MuscleGroup.allCases.filter { $0 != .other }, label: \.rawValue, isOn: { muscles.contains($0) }) { muscle in
                    if let i = muscles.firstIndex(of: muscle) { muscles.remove(at: i) } else { muscles.append(muscle) }
                }
            }
            Section {
                ChipGrid(items: Gear.allCases, label: \.label, isOn: { gear.contains($0) }) { item in
                    storedGear = Gear.encode(gear.symmetricDifference([item]))
                }
                HStack {
                    Button("Full gym") { storedGear = Gear.everything }
                    Spacer()
                    Button("No equipment") { storedGear = "" }
                }
                .buttonStyle(.borderless)
                .font(.subheadline)
            } header: {
                Text("What do you have?")
            } footer: {
                Text("Forge remembers this. Exercises that need no equipment are always included.")
            }
            if !muscles.isEmpty { suggestions }
        }
        .navigationTitle("Build a workout")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if workout.isEmpty { rebuild() } }
        .onChange(of: muscles) { rebuild() }
        .onChange(of: storedGear) { rebuild() }
    }

    @ViewBuilder private var suggestions: some View {
        Section {
            if workout.isEmpty { Text("Nothing matches. Try adding equipment.").foregroundStyle(.secondary) }
            ForEach(workout) { info in
                NavigationLink { ExerciseGuideView(info: info) } label: {
                    HStack {
                        ExerciseThumbnail(info: info)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(info.name).font(.headline)
                            Text(info.muscle.rawValue).font(.caption).foregroundStyle(.secondary)
                            Text(WorkoutBuilder.summary(info, goal: goal)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let other = WorkoutBuilder.swap(info, in: workout, gear: gear) {
                            Button {
                                if let i = workout.firstIndex(of: info) { workout[i] = other }
                                isSaved = false
                            } label: {
                                Image(systemName: "arrow.triangle.2.circlepath").frame(width: 40, height: 40)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Swap \(info.name)")
                        }
                    }
                }
            }
            .onDelete { workout.remove(atOffsets: $0) }
        } header: {
            Text("Your workout")
        } footer: {
            Text("Tap an exercise to see how to do it. Tap the arrows to swap it for another.")
        }
        let missing = muscles.filter { muscle in !workout.contains { $0.muscle == muscle } }
        if !workout.isEmpty, !missing.isEmpty {
            Text("Nothing here for \(missing.map(\.rawValue).joined(separator: ", ")).").font(.footnote).foregroundStyle(.secondary)
        }
        Section {
            Button {
                let exercises = workout.map(WorkoutBuilder.plan)
                if store.live == nil { store.start(name: name, exercises: exercises) } else { store.add(workout) }
                openWorkout()
            } label: {
                Label(store.live == nil ? "Start workout" : "Add to current workout", systemImage: "play.fill").font(.headline)
            }
            Button(isSaved ? "Saved to routines" : "Save as a routine", systemImage: isSaved ? "checkmark" : "square.and.arrow.down") {
                context.insert(Routine(name: name, order: (routines.map(\.order).max() ?? -1) + 1, exercises: workout.map(WorkoutBuilder.plan)))
                try? context.save()
                store.pushContext()
                isSaved = true
            }
            .disabled(isSaved)
        }
        .disabled(workout.isEmpty)
    }

    private func rebuild() {
        workout = WorkoutBuilder.build(muscles: muscles, gear: gear)
        isSaved = false
    }
}

private struct ChipGrid<Item: Hashable>: View {
    let items: [Item]
    let label: (Item) -> String
    let isOn: (Item) -> Bool
    let toggle: (Item) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
            ForEach(items, id: \.self) { item in
                let on = isOn(item)
                Button { toggle(item) } label: {
                    Text(label(item))
                        .font(.subheadline.weight(on ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .foregroundStyle(on ? Color.white : Color.primary)
                        .background(on ? Theme.accent : Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}

struct ExerciseGuideView: View {
    let info: ExerciseInfo

    var body: some View {
        List {
            if ExerciseMotion.of(info.name) != nil { Section { ExerciseAnimation(info: info) } }
            if let guide = ExerciseGuide.of(info.name) {
                Section("How to do it") {
                    ForEach(Array(guide.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text("\(index + 1)").font(.headline).foregroundStyle(Theme.accent)
                            Text(step)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                Section("Watch out for") { Text(guide.watchFor) }
                Section("Details") {
                    LabeledContent("Muscle", value: info.muscle.rawValue)
                    LabeledContent("Equipment", value: guide.gear.isEmpty ? "None" : Gear.allCases.filter(guide.gear.contains).map(\.label).joined(separator: ", "))
                }
            } else {
                Text("You added this exercise, so Forge has no instructions for it.").foregroundStyle(.secondary)
            }
            if let url = ExerciseGuide.videoSearch(info.name) {
                Section {
                    Link(destination: url) { Label("Find a video on YouTube", systemImage: "play.rectangle") }
                } footer: {
                    Text("Start light while you learn. Stop if you feel sharp pain, and check with a doctor first if you have an injury or a health condition.")
                }
            }
        }
        .navigationTitle(info.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The guide on its own, for showing over another screen.
struct ExerciseGuideSheet: View {
    let info: ExerciseInfo
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ExerciseGuideView(info: info).toolbar { Button("Done") { dismiss() } }
        }
    }
}

/// Opens the instructions. Shows the exercise's picture, or an info symbol for exercises someone added.
struct GuideButton: View {
    let info: ExerciseInfo
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            if ExerciseMotion.of(info.name) != nil { ExerciseThumbnail(info: info) } else {
                Image(systemName: "info.circle").font(.title3).frame(width: 56, height: 56)
            }
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("How to do \(info.name)")
    }
}
