import SwiftData
import SwiftUI

struct TodayView: View {
    let openWorkout: () -> Void
    @Environment(HealthService.self) private var health
    @Environment(WorkoutStore.self) private var store
    @Environment(\.modelContext) private var context
    @Query private var meals: [FoodEntry]
    @Query(sort: \Routine.order) private var routines: [Routine]
    @Query(sort: \WeighIn.date, order: .reverse) private var weighIns: [WeighIn]
    @AppStorage("unit") private var unit: WeightUnit = .regional
    @State private var goal = Preferences.goal
    @State private var showSettings = false
    @State private var showWeighIn = false
    @State private var newWeight = ""
    @State private var healthError: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if health.isAvailable && !health.hasAsked { connectCard }
                    Card("Food today") {
                        MacroSummary(macros: todaysMacros, goal: goal)
                    }
                    if store.live == nil && !routines.isEmpty { startCard }
                    if health.hasAsked { watchCard }
                    weightCard
                    if !health.watchWorkouts.isEmpty { otherWorkouts }
                }
                .padding()
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Today")
            .toolbar {
                Button("Settings", systemImage: "gearshape") { showSettings = true }
            }
            .refreshable { await health.refresh() }
            .sheet(isPresented: $showSettings, onDismiss: { goal = Preferences.goal }) { SettingsView() }
            .onAppear { goal = Preferences.goal }
            .alert("Log body weight", isPresented: $showWeighIn) {
                TextField(unit.rawValue, text: $newWeight).keyboardType(.decimalPad)
                Button("Save", action: saveWeight)
                Button("Cancel", role: .cancel) {}
            }
            .alert("Couldn't connect to Apple Health", isPresented: Binding(get: { healthError != nil }, set: { if !$0 { healthError = nil } })) {
                Button("OK") {}
            } message: { Text(healthError ?? "") }
        }
    }

    private var todaysMacros: Macros {
        meals.filter { Calendar.current.isDateInToday($0.date) }.reduce(Macros()) { $0 + $1.macros }
    }

    private var connectCard: some View {
        Card("Connect your Apple Watch") {
            Text("Forge reads steps, calories, sleep and heart rate through Apple Health, and saves your workouts and meals back.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("Connect Apple Health") {
                Task {
                    do { try await health.requestAccess() } catch { healthError = error.localizedDescription }
                }
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var startCard: some View {
        Card("Start a workout") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(routines) { routine in
                        Button(routine.name) {
                            store.start(routine)
                            openWorkout()
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
    }

    private var watchCard: some View {
        let day = health.today
        func whole(_ value: Double?) -> String { value.map { Int($0.rounded()).formatted() } ?? "-" }
        return Card("From your Apple Watch") {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                StatTile(label: "Steps", value: whole(day.steps), symbol: "figure.walk")
                StatTile(label: "Active energy", value: whole(day.activeKilocalories), unit: "kcal", symbol: "flame")
                StatTile(label: "Exercise", value: whole(day.exerciseMinutes), unit: "min", symbol: "timer")
                StatTile(label: "Sleep", value: day.sleepHours.map { ($0 * 3600).shortDuration } ?? "-", symbol: "bed.double")
                StatTile(label: "Resting heart rate", value: whole(day.restingHeartRate), unit: "bpm", symbol: "heart")
                StatTile(label: "HRV", value: whole(day.hrv), unit: "ms", symbol: "waveform.path.ecg")
            }
        }
    }

    private var weightCard: some View {
        Card("Body weight") {
            HStack(alignment: .firstTextBaseline) {
                Text(unit.text(health.latestBodyMassKg ?? weighIns.first?.kg)).font(.title2.weight(.semibold))
                Text(unit.rawValue).foregroundStyle(.secondary)
                Spacer()
                Button("Log weight") { newWeight = ""; showWeighIn = true }.buttonStyle(.bordered)
            }
        }
    }

    private var otherWorkouts: some View {
        Card("Other recent workouts") {
            ForEach(health.watchWorkouts.prefix(5)) { workout in
                HStack {
                    VStack(alignment: .leading) {
                        Text(workout.name)
                        Text(workout.start.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text(workout.duration.shortDuration)
                        if let kcal = workout.kilocalories {
                            Text("\(Int(kcal)) kcal").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func saveWeight() {
        guard let value = NumberText.parse(newWeight), value > 0 else { return }
        let kg = unit.toKg(value)
        context.insert(WeighIn(kg: kg))
        try? context.save()
        Task { await health.saveBodyMass(kg: kg) }
    }
}
