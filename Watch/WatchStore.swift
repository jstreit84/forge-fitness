import Foundation
import HealthKit
import Observation
import WatchKit

/// Owns the workout on the watch: the sets, synced with the phone, and the HealthKit session that
/// records heart rate and calories.
@MainActor
@Observable
final class WatchStore: NSObject {
    static let shared = WatchStore()

    private(set) var live: LiveWorkout?
    private(set) var routines: [RoutineTemplate] = []
    private(set) var unit: WeightUnit = .regional
    private(set) var heartRate: Double?
    private(set) var activeKilocalories: Double?
    private(set) var isFinishing = false
    private(set) var problem: String?

    @ObservationIgnored private let healthStore = HKHealthStore()
    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?
    @ObservationIgnored private var isStarting = false
    @ObservationIgnored private var restTask: Task<Void, Never>?

    private static let bpm = HKUnit.count().unitDivided(by: .minute())
    private static let routinesKey = "routines"

    func activate() {
        if let data = UserDefaults.standard.data(forKey: Self.routinesKey),
           let saved = try? JSONDecoder().decode(SyncContext.self, from: data) {
            routines = saved.routines
            unit = saved.unit
        }
        let link = DeviceLink.shared
        link.onMessage = { [weak self] message in MainActor.assumeIsolated { self?.receive(message) } }
        link.onContext = { [weak self] value in MainActor.assumeIsolated { self?.receive(value) } }
        link.onReady = { [weak self] in MainActor.assumeIsolated { self?.push() } }
        link.activate()
    }

    func requestAccess() async {
        let share: Set<HKSampleType> = [HKObjectType.workoutType()]
        let read: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned), HKObjectType.workoutType()]
        try? await healthStore.requestAuthorization(toShare: share, read: read)
    }

    // MARK: Actions

    func start(_ routine: RoutineTemplate) async {
        guard live == nil else { return }
        live = routine.start()
        push()
        await startSession()
    }

    /// Joins a workout that began on the phone.
    func resumeIfNeeded() async {
        if live != nil { await startSession() }
    }

    func phoneStartedWorkout() async {
        await startSession()
        // If the workout itself never arrives, don't leave a session draining the battery.
        try? await Task.sleep(for: .seconds(60))
        if live == nil, session != nil, !isFinishing { stopSessionWithoutSaving() }
    }

    func update(_ change: (inout LiveWorkout) -> Void) {
        guard var workout = live else { return }
        change(&workout)
        guard workout != live else { return }
        workout.updatedAt = .now
        live = workout
        scheduleRestHaptic()
        push()
    }

    func toggleSet(_ id: UUID) {
        update { $0.toggleSet(id) }
        WKInterfaceDevice.current().play(.success)
    }

    func finish() async {
        guard let workout = live, !isFinishing else { return }
        isFinishing = true
        defer { isFinishing = false }
        var done = workout.finished(at: .now)
        done.health = await endSession(at: done.endedAt ?? .now)
        ClosedWorkouts.insert(done.id)
        DeviceLink.shared.sendReliably(.finished(done))
        clear()
    }

    func discard() {
        guard let id = live?.id else { return }
        ClosedWorkouts.insert(id)
        DeviceLink.shared.sendReliably(.discarded(id))
        stopSessionWithoutSaving()
        clear()
    }

    private func clear() {
        live = nil
        heartRate = nil
        activeKilocalories = nil
        restTask?.cancel()
        push()
    }

    // MARK: Sync

    private func push() {
        DeviceLink.shared.setContext(SyncContext(live: live, unit: unit))
        if let live { DeviceLink.shared.sendNow(.live(live)) }
    }

    private func receive(_ context: SyncContext) {
        routines = context.routines
        unit = context.unit
        let saved = SyncContext(routines: context.routines, live: nil, unit: context.unit)
        UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: Self.routinesKey)
        if let workout = context.live { receive(.live(workout)) }
    }

    private func receive(_ message: SyncMessage) {
        switch message {
        case .live(let incoming):
            guard !ClosedWorkouts.contains(incoming.id), !isFinishing else { return }
            if let live { guard live.id == incoming.id, incoming.updatedAt > live.updatedAt else { return } }
            live = incoming
            scheduleRestHaptic()
            if session != nil { markTracked() }
        case .finished(let workout):
            guard !ClosedWorkouts.contains(workout.id) else { return }
            ClosedWorkouts.insert(workout.id)
            guard live?.id == workout.id || live == nil else { return }
            Task {
                isFinishing = true
                let stats = await endSession(at: workout.endedAt ?? .now)
                if let stats { DeviceLink.shared.sendReliably(.stats(workout.id, stats)) }
                clear()
                isFinishing = false
            }
        case .discarded(let id):
            ClosedWorkouts.insert(id)
            if live?.id == id {
                stopSessionWithoutSaving()
                clear()
            }
        case .stats, .heartRate:
            break
        }
    }

    /// Tells the phone that the watch will save this workout to Apple Health.
    private func markTracked() {
        if live?.isTrackedByWatch == false { update { $0.isTrackedByWatch = true } }
    }

    // MARK: Rest timer

    private func scheduleRestHaptic() {
        restTask?.cancel()
        guard let end = live?.restEndsAt, end > .now else { return }
        restTask = Task {
            try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow))
            if !Task.isCancelled { WKInterfaceDevice.current().play(.notification) }
        }
    }

    // MARK: Workout session

    private func startSession() async {
        guard session == nil, !isStarting, HKHealthStore.isHealthDataAvailable() else { return }
        isStarting = true
        defer { isStarting = false }
        await requestAccess()
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        do {
            let session = try HKWorkoutSession(healthStore: healthStore, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: configuration)
            builder.delegate = self
            self.session = session
            self.builder = builder
            let start = Date.now
            session.startActivity(with: start)
            try await builder.beginCollection(at: start)
            problem = nil
            markTracked()
        } catch {
            session?.end()
            session = nil
            builder = nil
            problem = "Heart rate isn't being recorded. Check Health permissions for Forge."
        }
    }

    private func endSession(at end: Date) async -> HealthStats? {
        guard let session, let builder else { return nil }
        self.session = nil
        self.builder = nil
        session.end()
        do {
            try await builder.endCollection(at: end)
            _ = try await builder.finishWorkout()
        } catch {
            problem = "This workout couldn't be saved to Apple Health."
        }
        let heart = builder.statistics(for: HKQuantityType(.heartRate))
        let energy = builder.statistics(for: HKQuantityType(.activeEnergyBurned))
        return HealthStats(
            averageHeartRate: heart?.averageQuantity()?.doubleValue(for: Self.bpm),
            maxHeartRate: heart?.maximumQuantity()?.doubleValue(for: Self.bpm),
            activeKilocalories: energy?.sumQuantity()?.doubleValue(for: .kilocalorie()))
    }

    private func stopSessionWithoutSaving() {
        session?.end()
        builder?.discardWorkout()
        session = nil
        builder = nil
    }

    fileprivate func readStatistics() {
        guard let builder else { return }
        if let bpm = builder.statistics(for: HKQuantityType(.heartRate))?.mostRecentQuantity()?.doubleValue(for: Self.bpm) {
            heartRate = bpm
            DeviceLink.shared.sendNow(.heartRate(bpm))
        }
        activeKilocalories = builder.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie())
    }
}

extension WatchStore: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        Task { @MainActor in self.readStatistics() }
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}
