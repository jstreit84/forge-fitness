import SwiftData
import SwiftUI

@main
@MainActor
struct ForgeApp: App {
    private let container: ModelContainer
    @State private var health: HealthService
    @State private var store: WorkoutStore

    init() {
        let container = try! ModelContainer(for: Workout.self, Routine.self, CustomExercise.self, WeighIn.self, FoodEntry.self,
                                            SavedRecipe.self)
        let health = HealthService()
        self.container = container
        _health = State(initialValue: health)
        _store = State(initialValue: WorkoutStore(context: container.mainContext, health: health))
        if !UserDefaults.standard.bool(forKey: "seeded") {
            StarterRoutines.insert(into: container.mainContext)
            UserDefaults.standard.set(true, forKey: "seeded")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(health)
                .environment(store)
                .tint(Theme.accent)
        }
        .modelContainer(container)
    }
}

struct RootView: View {
    @Environment(HealthService.self) private var health
    @Environment(WorkoutStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var showWorkout = false
    /// Stays true until the workout screen has fully closed, because a sheet can't open before then.
    @State private var workoutIsOnScreen = false
    @State private var summary: WorkoutStore.Summary?

    var body: some View {
        TabView {
            TodayView(openWorkout: { showWorkout = true })
                .workoutBar { showWorkout = true }
                .tabItem { Label("Today", systemImage: "sun.max") }
            TrainView(openWorkout: { showWorkout = true })
                .workoutBar { showWorkout = true }
                .tabItem { Label("Train", systemImage: "dumbbell") }
            FoodView()
                .workoutBar { showWorkout = true }
                .tabItem { Label("Food", systemImage: "fork.knife") }
            TrendsView()
                .workoutBar { showWorkout = true }
                .tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }
        }
        .fullScreenCover(isPresented: $showWorkout, onDismiss: {
            workoutIsOnScreen = false
            showSummary()
        }) {
            LiveWorkoutView().onAppear { workoutIsOnScreen = true }
        }
        .onChange(of: store.live == nil) { _, isOver in
            if isOver { showWorkout = false }
        }
        .onChange(of: store.summary?.id) { if !workoutIsOnScreen { showSummary() } }
        .sheet(item: $summary) { SummaryView(summary: $0) }
        .onChange(of: scenePhase, initial: true) { _, phase in
            guard phase == .active else { return }
            store.pushContext()
            Task { await health.refresh() }
        }
    }

    private func showSummary() {
        guard let finished = store.summary else { return }
        summary = finished
        store.summary = nil
    }
}

enum StarterRoutines {
    @MainActor
    static func insert(into context: ModelContext) {
        func plan(_ name: String, sets: Int, rest: Int) -> LiveExercise {
            LiveExercise(info: ExerciseLibrary.byName[name]!, restSeconds: rest, sets: (0..<sets).map { _ in LiveSet() })
        }
        let routines: [(String, [LiveExercise])] = [
            ("Push", [
                plan("Bench Press (Barbell)", sets: 4, rest: 180), plan("Overhead Press (Dumbbell)", sets: 3, rest: 120),
                plan("Incline Bench Press (Dumbbell)", sets: 3, rest: 120), plan("Lateral Raise (Dumbbell)", sets: 3, rest: 75),
                plan("Triceps Rope Pushdown", sets: 3, rest: 75),
            ]),
            ("Pull", [
                plan("Deadlift (Barbell)", sets: 3, rest: 180), plan("Pull Up", sets: 3, rest: 120),
                plan("Seated Cable Row", sets: 3, rest: 120), plan("Face Pull", sets: 3, rest: 75),
                plan("Bicep Curl (Dumbbell)", sets: 3, rest: 75),
            ]),
            ("Legs", [
                plan("Squat (Barbell)", sets: 4, rest: 180), plan("Romanian Deadlift (Barbell)", sets: 3, rest: 150),
                plan("Leg Press (Machine)", sets: 3, rest: 120), plan("Lying Leg Curl (Machine)", sets: 3, rest: 90),
                plan("Standing Calf Raise (Machine)", sets: 4, rest: 60),
            ]),
        ]
        for (order, routine) in routines.enumerated() {
            context.insert(Routine(name: routine.0, order: order, exercises: routine.1))
        }
        try? context.save()
    }
}
