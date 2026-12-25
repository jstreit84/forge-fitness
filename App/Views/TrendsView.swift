import Charts
import SwiftData
import SwiftUI

struct TrendsView: View {
    @Query(sort: \Workout.startedAt) private var workouts: [Workout]
    @Query(sort: \WeighIn.date) private var weighIns: [WeighIn]
    @AppStorage("unit") private var unit: WeightUnit = .regional
    @State private var data = TrendData()
    @State private var exercise = ""
    @State private var selectedDate: Date?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if workouts.isEmpty && weighIns.count < 2 {
                        ContentUnavailableView("No progress yet", systemImage: "chart.line.uptrend.xyaxis",
                                               description: Text("Finish a workout, or import your Hevy history in Settings."))
                    }
                    if !data.exercises.isEmpty { strengthCard }
                    if !workouts.isEmpty {
                        volumeCard
                        muscleCard
                    }
                    if weighIns.count > 1 { weightCard }
                }
                .padding()
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Progress")
            .onAppear(perform: reload)
            .onChange(of: workouts.count) { reload() }
        }
    }

    private func reload() {
        data = TrendData(workouts)
        if data.strength[exercise] == nil { exercise = data.exercises.first ?? "" }
    }

    private var strengthCard: some View {
        let points = data.strength[exercise] ?? []
        let selected = selectedDate.flatMap { date in
            points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
        }
        let shown = selected ?? points.last
        return Card("Estimated one-rep max") {
            Picker("Exercise", selection: $exercise) {
                ForEach(data.exercises, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden()
            if let shown {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(Int(unit.fromKg(shown.kg).rounded())) \(unit.rawValue)").font(.title2.weight(.semibold))
                    Text(shown.date.formatted(date: .abbreviated, time: .omitted)).foregroundStyle(.secondary)
                }
            }
            Chart {
                ForEach(points) { point in
                    LineMark(x: .value("Date", point.date), y: .value("1RM", unit.fromKg(point.kg)))
                        .lineStyle(StrokeStyle(lineWidth: 2))
                        .foregroundStyle(Theme.accent)
                    if points.count == 1 {
                        PointMark(x: .value("Date", point.date), y: .value("1RM", unit.fromKg(point.kg)))
                            .foregroundStyle(Theme.accent)
                    }
                }
                if let selected {
                    RuleMark(x: .value("Date", selected.date)).foregroundStyle(.secondary.opacity(0.4))
                    PointMark(x: .value("Date", selected.date), y: .value("1RM", unit.fromKg(selected.kg))).symbolSize(80).foregroundStyle(Theme.accent)
                }
            }
            .chartXSelection(value: $selectedDate)
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 200)
        }
    }

    private var volumeCard: some View {
        Card("Weekly volume (\(unit.rawValue))") {
            Chart(data.weeks) { week in
                BarMark(x: .value("Week", week.start, unit: .weekOfYear), y: .value("Volume", unit.fromKg(week.kg)), width: .ratio(0.7))
                    .cornerRadius(4)
                    .foregroundStyle(Theme.accent)
            }
            .frame(height: 180)
        }
    }

    private var muscleCard: some View {
        Card("Sets per muscle, last 7 days") {
            if data.muscles.isEmpty {
                Text("No sets in the last week.").foregroundStyle(.secondary)
            } else {
                Chart(data.muscles, id: \.name) { muscle in
                    BarMark(x: .value("Sets", muscle.sets), y: .value("Muscle", muscle.name), height: .fixed(14))
                        .cornerRadius(4)
                        .foregroundStyle(Theme.accent)
                        .annotation(position: .trailing) { Text("\(muscle.sets)").font(.caption).foregroundStyle(.secondary) }
                }
                .chartXAxis(.hidden)
                .frame(height: CGFloat(data.muscles.count) * 30)
            }
        }
    }

    private var weightCard: some View {
        Card("Body weight (\(unit.rawValue))") {
            Chart(weighIns) { entry in
                LineMark(x: .value("Date", entry.date), y: .value("Weight", unit.fromKg(entry.kg)))
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .foregroundStyle(Theme.accent)
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 180)
        }
    }
}

/// Everything the charts need, worked out once per visit rather than on every redraw.
private struct TrendData {
    struct Point: Identifiable { var date: Date; var kg: Double; var id: Date { date } }
    struct Week: Identifiable { var start: Date; var kg: Double; var id: Date { start } }

    var strength: [String: [Point]] = [:]
    /// Most trained first.
    var exercises: [String] = []
    var weeks: [Week] = []
    var muscles: [(name: String, sets: Int)] = []

    init() {}

    init(_ workouts: [Workout]) {
        let calendar = Calendar.current
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: .now) ?? .now
        var volume: [Date: Double] = [:]
        var sets: [String: Int] = [:]
        for workout in workouts {
            let exercises = workout.exercises
            for (name, group) in Dictionary(grouping: exercises, by: \.info.name) {
                let best = WorkoutMath.best(of: group).oneRepMaxKg
                if best > 0 { strength[name, default: []].append(Point(date: workout.startedAt, kg: best)) }
            }
            if let week = calendar.dateInterval(of: .weekOfYear, for: workout.startedAt)?.start {
                volume[week, default: 0] += exercises.reduce(0) { $0 + $1.volumeKg }
            }
            if workout.startedAt >= weekAgo {
                for exercise in exercises {
                    sets[exercise.info.muscle.rawValue, default: 0] += exercise.sets.filter(\.countsTowardStats).count
                }
            }
        }
        let counts = strength.mapValues(\.count)
        exercises = counts.keys.sorted { (counts[$0]!, $1) > (counts[$1]!, $0) }
        // Twelve calendar weeks, including the ones with no training.
        if let thisWeek = calendar.dateInterval(of: .weekOfYear, for: .now)?.start {
            weeks = (0..<12).reversed().compactMap { back in
                calendar.date(byAdding: .weekOfYear, value: -back, to: thisWeek).map { Week(start: $0, kg: volume[$0] ?? 0) }
            }
        }
        muscles = sets.filter { $0.value > 0 }.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map { (name: $0.key, sets: $0.value) }
    }
}
