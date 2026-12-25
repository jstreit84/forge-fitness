import SwiftUI

struct WatchRootView: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        if store.isFinishing {
            ProgressView("Saving")
        } else if store.live != nil {
            WatchWorkoutView()
                .task(id: store.live?.id) { await store.resumeIfNeeded() }
        } else {
            RoutineListView()
        }
    }
}

private struct RoutineListView: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        NavigationStack {
            List {
                if let problem = store.problem { Text(problem).font(.footnote).foregroundStyle(.secondary) }
                if store.routines.isEmpty {
                    Text("Open Forge on your iPhone to send your routines here.").font(.footnote)
                }
                ForEach(store.routines) { routine in
                    Button {
                        Task { await store.start(routine) }
                    } label: {
                        VStack(alignment: .leading) {
                            Text(routine.name).font(.headline)
                            Text("\(routine.exercises.count) exercises").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Forge")
        }
    }
}

private struct WatchWorkoutView: View {
    @Environment(WatchStore.self) private var store
    @State private var page = 1
    /// A set picked from the list. Otherwise the next unfinished set is shown.
    @State private var picked: UUID?
    @State private var confirmDiscard = false

    var body: some View {
        TabView(selection: $page) {
            controls.tag(0)
            current.tag(1)
            list.tag(2)
        }
        .tabViewStyle(.page)
    }

    private var controls: some View {
        ScrollView {
            VStack(spacing: 8) {
                if let live = store.live {
                    Text(live.startedAt, style: .timer).font(.title2).monospacedDigit()
                }
                HStack {
                    Label(store.heartRate.map { "\(Int($0))" } ?? "-", systemImage: "heart.fill")
                    Label(store.activeKilocalories.map { "\(Int($0))" } ?? "-", systemImage: "flame.fill")
                }
                .font(.footnote)
                Button("Finish") { Task { await store.finish() } }
                    .tint(.green)
                    .disabled((store.live?.doneSetCount ?? 0) == 0)
                Button("Discard", role: .destructive) { confirmDiscard = true }
                if let problem = store.problem { Text(problem).font(.caption2).foregroundStyle(.secondary) }
            }
        }
        .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard) {
            Button("Discard", role: .destructive) { store.discard() }
        }
    }

    @ViewBuilder private var current: some View {
        if let (exercise, set) = shown {
            WatchSetView(exercise: exercise, set: set) { picked = nil }.id(set.id)
        } else {
            VStack(spacing: 8) {
                Text("All sets done").font(.headline)
                Button("Finish") { Task { await store.finish() } }
                    .tint(.green)
                    .disabled((store.live?.doneSetCount ?? 0) == 0)
            }
        }
    }

    private var shown: (LiveExercise, LiveSet)? {
        guard let live = store.live else { return nil }
        if let picked {
            for exercise in live.exercises {
                if let set = exercise.sets.first(where: { $0.id == picked }) { return (exercise, set) }
            }
        }
        return live.nextSet.map { ($0.exercise, $0.set) }
    }

    private var list: some View {
        List {
            ForEach(store.live?.exercises ?? []) { exercise in
                Section(exercise.info.name) {
                    ForEach(exercise.sets) { set in
                        Button {
                            picked = set.id
                            page = 1
                        } label: {
                            HStack {
                                Text(WatchSetView.summary(set, exercise.info.mode, store.unit))
                                Spacer()
                                Image(systemName: set.isDone ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(set.isDone ? Color.green : Color.secondary)
                                    .accessibilityLabel(set.isDone ? "Done" : "Not done")
                            }
                        }
                    }
                }
            }
        }
    }
}

/// One set. Tap weight or reps, then turn the Digital Crown.
private struct WatchSetView: View {
    enum Field { case weight, count }

    let exercise: LiveExercise
    let set: LiveSet
    let onDone: () -> Void
    @Environment(WatchStore.self) private var store
    @FocusState private var field: Field?
    @State private var weight: Double = 0
    @State private var count: Double = 0

    var body: some View {
        let number = (exercise.sets.firstIndex { $0.id == set.id } ?? 0) + 1
        VStack(spacing: 4) {
            Text(exercise.info.name).font(.headline).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
            HStack {
                Text(set.kind == .warmup ? "Warm-up" : "Set \(number) of \(exercise.sets.count)")
                if let bpm = store.heartRate { Label("\(Int(bpm))", systemImage: "heart.fill") }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                dial(.weight, value: $weight, label: store.unit.rawValue, step: store.unit == .lb ? 2.5 : 1.25, limit: 1500)
                dial(.count, value: $count, label: exercise.info.mode.countLabel, step: exercise.info.mode == .timed ? 5 : 1,
                     limit: exercise.info.mode == .timed ? 7200 : 200)
            }
            RestLabel()
            Button(set.isDone ? "Undo" : "Done") {
                store.update { $0.updateSet(set.id) { $0.weightKg = store.unit.toKg(weight); $0.reps = Int(count) } }
                store.toggleSet(set.id)
                onDone()
            }
            .tint(set.isDone ? .gray : .green)
            .disabled(!set.isDone && count < 1)
        }
        .onAppear {
            weight = store.unit.fromKg(set.weightKg ?? set.previousWeightKg ?? 0)
            count = Double(set.reps ?? set.previousReps ?? 0)
            field = exercise.info.mode == .weightReps ? .weight : .count
        }
        // The phone changed this set.
        .onChange(of: set.weightKg) { _, new in if let new { weight = store.unit.fromKg(new) } }
        .onChange(of: set.reps) { _, new in if let new { count = Double(new) } }
    }

    private func dial(_ which: Field, value: Binding<Double>, label: String, step: Double, limit: Double) -> some View {
        VStack(spacing: 0) {
            Text(NumberText.short(value.wrappedValue)).font(.title2.weight(.semibold)).monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 8).stroke(field == which ? Color.orange : Color.gray.opacity(0.4), lineWidth: 2))
        .focusable()
        .focused($field, equals: which)
        .digitalCrownRotation(value, from: 0, through: limit, by: step, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
        .onTapGesture { field = which }
        .accessibilityElement(children: .combine)
        .accessibilityAdjustableAction { direction in
            value.wrappedValue = max(0, value.wrappedValue + (direction == .increment ? step : -step))
        }
    }

    static func summary(_ set: LiveSet, _ mode: TrackingMode, _ unit: WeightUnit) -> String {
        let count = set.reps ?? set.previousReps ?? 0
        let kg = set.weightKg ?? set.previousWeightKg ?? 0
        if mode != .weightReps && kg == 0 { return "\(count) \(mode.countLabel)" }
        return "\(unit.text(kg)) x \(count)"
    }
}

private struct RestLabel: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        if let end = store.live?.restEndsAt {
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                let left = end.timeIntervalSince(timeline.date)
                if left > 0 {
                    Label("Rest \(NumberText.clock(left))", systemImage: "timer").font(.caption).monospacedDigit().foregroundStyle(.orange)
                }
            }
        }
    }
}
