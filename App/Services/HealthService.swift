import Foundation
import HealthKit
import Observation

/// Reads Apple Watch and iPhone data out of Apple Health, and writes workouts, meals and body weight back.
@MainActor
@Observable
final class HealthService {
    struct Day: Equatable {
        var steps: Double?
        var activeKilocalories: Double?
        var exerciseMinutes: Double?
        var restingHeartRate: Double?
        var hrv: Double?
        var sleepHours: Double?
    }

    struct WatchWorkout: Identifiable {
        var id: UUID
        var name: String
        var start: Date
        var duration: TimeInterval
        var kilocalories: Double?
    }

    private(set) var today = Day()
    private(set) var watchWorkouts: [WatchWorkout] = []
    private(set) var latestBodyMassKg: Double?
    private(set) var hasAsked = UserDefaults.standard.bool(forKey: "healthAsked")

    private let store = HKHealthStore()
    private static let bpm = HKUnit.count().unitDivided(by: .minute())

    private static let foodTypes: [(HKQuantityTypeIdentifier, HKUnit, (Macros) -> Double)] = [
        (.dietaryEnergyConsumed, .kilocalorie(), { $0.calories }),
        (.dietaryProtein, .gram(), { $0.protein }),
        (.dietaryCarbohydrates, .gram(), { $0.carbs }),
        (.dietaryFatTotal, .gram(), { $0.fat }),
        (.dietaryFiber, .gram(), { $0.fiber }),
    ]

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAccess() async throws {
        guard isAvailable else { return }
        let read: Set<HKObjectType> = [
            HKQuantityType(.stepCount), HKQuantityType(.activeEnergyBurned), HKQuantityType(.appleExerciseTime),
            HKQuantityType(.restingHeartRate), HKQuantityType(.heartRateVariabilitySDNN), HKQuantityType(.heartRate),
            HKQuantityType(.bodyMass), HKCategoryType(.sleepAnalysis), HKObjectType.workoutType(),
        ]
        var share: Set<HKSampleType> = [HKQuantityType(.bodyMass), HKObjectType.workoutType()]
        for (type, _, _) in Self.foodTypes { share.insert(HKQuantityType(type)) }
        try await store.requestAuthorization(toShare: share, read: read)
        UserDefaults.standard.set(true, forKey: "healthAsked")
        hasAsked = true
        await refresh()
    }

    func refresh() async {
        guard isAvailable, hasAsked else { return }
        let start = Calendar.current.startOfDay(for: .now)
        async let steps = sum(.stepCount, .count(), since: start)
        async let energy = sum(.activeEnergyBurned, .kilocalorie(), since: start)
        async let exercise = sum(.appleExerciseTime, .minute(), since: start)
        async let resting = latest(.restingHeartRate, Self.bpm, days: 3)
        async let hrv = latest(.heartRateVariabilitySDNN, .secondUnit(with: .milli), days: 3)
        async let sleep = sleepHours(endingOn: start)
        async let mass = latest(.bodyMass, .gramUnit(with: .kilo), days: 365)
        today = await Day(steps: steps, activeKilocalories: energy, exerciseMinutes: exercise,
                          restingHeartRate: resting, hrv: hrv, sleepHours: sleep)
        latestBodyMassKg = await mass
        watchWorkouts = await recentWorkouts()
    }

    // MARK: Reading

    private func sum(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, since start: Date) async -> Double? {
        let window = HKQuery.predicateForSamples(withStart: start, end: nil, options: .strictStartDate)
        let query = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(id), predicate: window), options: .cumulativeSum)
        return try? await query.result(for: store)?.sumQuantity()?.doubleValue(for: unit)
    }

    private func latest(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, days: Int) async -> Double? {
        let start = Calendar.current.date(byAdding: .day, value: -days, to: .now)
        let window = HKQuery.predicateForSamples(withStart: start, end: nil, options: [])
        let query = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(id), predicate: window)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
        return try? await query.result(for: store).first?.quantity.doubleValue(for: unit)
    }

    /// Sleep between 6 pm yesterday and noon today.
    private func sleepHours(endingOn day: Date) async -> Double? {
        let window = HKQuery.predicateForSamples(
            withStart: day.addingTimeInterval(-6 * 3600), end: day.addingTimeInterval(12 * 3600), options: [])
        let query = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: window)],
            sortDescriptors: [SortDescriptor(\.startDate)])
        guard let samples = try? await query.result(for: store) else { return nil }
        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        let intervals = samples.filter { asleep.contains($0.value) }.map { DateInterval(start: $0.startDate, end: $0.endDate) }
        let seconds = WorkoutMath.coveredTime(intervals)
        return seconds > 0 ? seconds / 3600 : nil
    }

    /// Workouts recorded by other apps in the last two weeks, such as runs from the Watch's Workout app.
    private func recentWorkouts() async -> [WatchWorkout] {
        let start = Calendar.current.date(byAdding: .day, value: -14, to: .now)
        let window = HKQuery.predicateForSamples(withStart: start, end: nil, options: [])
        let query = HKSampleQueryDescriptor(
            predicates: [.workout(window)], sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)], limit: 30)
        guard let workouts = try? await query.result(for: store) else { return [] }
        let ownPrefix = Bundle.main.bundleIdentifier ?? ""
        return workouts
            .filter { !$0.sourceRevision.source.bundleIdentifier.hasPrefix(ownPrefix) }
            .map { workout in
                WatchWorkout(
                    id: workout.uuid, name: workout.workoutActivityType.displayName, start: workout.startDate,
                    duration: workout.duration,
                    kilocalories: workout.statistics(for: HKQuantityType(.activeEnergyBurned))?
                        .sumQuantity()?.doubleValue(for: .kilocalorie()))
            }
    }

    // MARK: Writing

    /// Used when the watch did not record the workout. No calories are written, since without a heart
    /// rate they would be a guess.
    func saveWorkout(start: Date, end: Date) async {
        guard isAvailable, hasAsked, end > start else { return }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        do {
            try await builder.beginCollection(at: start)
            try await builder.endCollection(at: end)
            _ = try await builder.finishWorkout()
        } catch {
            builder.discardWorkout()
        }
    }

    func saveMeal(id: UUID, date: Date, macros: Macros) async {
        guard isAvailable, hasAsked else { return }
        await deleteMeal(id: id)
        let samples: [HKQuantitySample] = Self.foodTypes.compactMap { type, unit, value in
            let amount = value(macros)
            guard amount > 0, store.authorizationStatus(for: HKQuantityType(type)) == .sharingAuthorized else { return nil }
            return HKQuantitySample(type: HKQuantityType(type), quantity: HKQuantity(unit: unit, doubleValue: amount),
                                    start: date, end: date, metadata: [HKMetadataKeyExternalUUID: id.uuidString])
        }
        if !samples.isEmpty { try? await store.save(samples) }
    }

    func deleteMeal(id: UUID) async {
        guard isAvailable, hasAsked else { return }
        let mine = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID, allowedValues: [id.uuidString])
        for (type, _, _) in Self.foodTypes {
            _ = try? await store.deleteObjects(of: HKQuantityType(type), predicate: mine)
        }
    }

    func saveBodyMass(kg: Double) async {
        guard isAvailable, hasAsked else { return }
        let sample = HKQuantitySample(type: HKQuantityType(.bodyMass), quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kg),
                                      start: .now, end: .now)
        try? await store.save(sample)
        latestBodyMassKg = kg
    }

    /// Opens Forge on the watch and starts its workout session, so heart rate is recorded from the first set.
    func startWatchApp() {
        guard isAvailable, hasAsked else { return }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        store.startWatchApp(with: configuration) { _, _ in }
    }
}

extension HKWorkoutActivityType {
    var displayName: String {
        switch self {
        case .running: return "Run"
        case .walking: return "Walk"
        case .cycling: return "Ride"
        case .swimming: return "Swim"
        case .hiking: return "Hike"
        case .rowing: return "Row"
        case .yoga: return "Yoga"
        case .pilates: return "Pilates"
        case .elliptical: return "Elliptical"
        case .stairClimbing, .stairs: return "Stairs"
        case .highIntensityIntervalTraining: return "HIIT"
        case .coreTraining: return "Core training"
        case .functionalStrengthTraining, .traditionalStrengthTraining: return "Strength training"
        case .basketball: return "Basketball"
        case .soccer: return "Soccer"
        case .tennis: return "Tennis"
        case .golf: return "Golf"
        default: return "Workout"
        }
    }
}
