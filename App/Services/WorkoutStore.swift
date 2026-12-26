import Foundation
import Observation
import SwiftData
import UserNotifications

/// Owns the workout in progress on the phone and keeps it in step with the watch.
@MainActor
@Observable
final class WorkoutStore {
    private(set) var live: LiveWorkout?
    private(set) var heartRate: Double?
    /// Set when a workout has just been saved, so the UI can show the summary.
    var summary: Summary?

    struct Summary: Identifiable {
        var workout: LiveWorkout
        var records: [WorkoutMath.Record]
        var id: UUID { workout.id }
    }

    private let context: ModelContext
    private let health: HealthService
    private var syncTask: Task<Void, Never>?
    @ObservationIgnored private var sessionCache: (workoutCount: Int, sessions: [String: [PastSession]])?
    private static let restNotification = "rest-timer"

    private static var draftURL: URL {
        URL.applicationSupportDirectory.appending(path: "live-workout.json")
    }

    init(context: ModelContext, health: HealthService) {
        self.context = context
        self.health = health
        if let data = try? Data(contentsOf: Self.draftURL),
           let draft = try? JSONDecoder().decode(LiveWorkout.self, from: data), !ClosedWorkouts.contains(draft.id) {
            live = draft
        }
        let link = DeviceLink.shared
        link.onMessage = { [weak self] message in MainActor.assumeIsolated { self?.receive(message) } }
        link.onContext = { [weak self] value in
            MainActor.assumeIsolated { if let live = value.live { self?.receive(.live(live)) } }
        }
        link.onReady = { [weak self] in MainActor.assumeIsolated { self?.pushContext() } }
        link.activate()
    }

    // MARK: Actions

    func startEmpty() { start(LiveWorkout(name: Self.defaultName())) }

    func start(name: String, exercises: [LiveExercise]) {
        start(RoutineTemplate(name: name, exercises: withPrevious(exercises)).start())
    }

    func start(_ routine: Routine) {
        start(RoutineTemplate(id: routine.id, name: routine.name, exercises: withPrevious(routine.exercises)).start())
    }

    func repeatWorkout(_ workout: Workout) {
        start(RoutineTemplate(name: workout.name, exercises: withPrevious(clearedForReuse(workout.exercises))).start())
    }

    private func start(_ workout: LiveWorkout) {
        guard live == nil else { return }
        live = workout
        changed()
        health.startWatchApp()
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func update(_ change: (inout LiveWorkout) -> Void) {
        guard var workout = live else { return }
        let rest = workout.restEndsAt
        change(&workout)
        guard workout != live else { return }
        workout.updatedAt = .now
        live = workout
        if workout.restEndsAt != rest { scheduleRestNotification() }
        changed()
    }

    func add(_ exercises: [ExerciseInfo]) {
        let new = withPrevious(exercises.map { LiveExercise(info: $0) })
        update { $0.exercises += new }
    }

    func finish() {
        guard let workout = live else { return }
        let done = workout.finished(at: .now)
        close(workout.id)
        save(done)
        DeviceLink.shared.sendReliably(.finished(done))
        if !workout.isTrackedByWatch {
            Task { await health.saveWorkout(start: done.startedAt, end: done.endedAt ?? .now) }
        }
        pushContext()
    }

    func discard() {
        guard let id = live?.id else { return }
        close(id)
        DeviceLink.shared.sendReliably(.discarded(id))
        pushContext()
    }

    private func close(_ id: UUID) {
        ClosedWorkouts.insert(id)
        syncTask?.cancel()
        live = nil
        heartRate = nil
        try? FileManager.default.removeItem(at: Self.draftURL)
        scheduleRestNotification()
    }

    private func save(_ workout: LiveWorkout) {
        let id = workout.id
        let existing = try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.id == id }))
        if let saved = existing?.first {
            saved.apply(workout.health)
            try? context.save()
            return
        }
        guard !workout.exercises.isEmpty else { return }
        let history = (try? context.fetch(FetchDescriptor<Workout>())) ?? []
        let records = WorkoutMath.records(in: workout.exercises, history: history.flatMap(\.exercises))
        context.insert(Workout(workout))
        try? context.save()
        summary = Summary(workout: workout, records: records)
    }

    // MARK: Sync

    private func receive(_ message: SyncMessage) {
        switch message {
        case .live(let incoming):
            guard !ClosedWorkouts.contains(incoming.id) else { return }
            if let live {
                // A different workout started on the watch while one is open here: keep the open one.
                guard live.id == incoming.id else { return }
                // This flag only ever turns on, even if the rest of the message is out of date.
                if incoming.isTrackedByWatch { self.live?.isTrackedByWatch = true }
                guard incoming.updatedAt > live.updatedAt else { return }
            }
            let rest = live?.restEndsAt
            let tracked = live?.isTrackedByWatch ?? false
            live = incoming
            if tracked { live?.isTrackedByWatch = true }
            if incoming.restEndsAt != rest { scheduleRestNotification() }
            persist()
        case .finished(let workout):
            if live?.id == workout.id { close(workout.id) } else { ClosedWorkouts.insert(workout.id) }
            save(workout)
            pushContext()
        case .discarded(let id):
            if live?.id == id { close(id) } else { ClosedWorkouts.insert(id) }
        case .stats(let id, let stats):
            let match = try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.id == id }))
            match?.first?.apply(stats)
            try? context.save()
        case .heartRate(let value):
            if live != nil { heartRate = value }
        }
    }

    /// Saves now, and sends to the watch once typing pauses.
    private func changed() {
        persist()
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, let self, let live = self.live else { return }
            DeviceLink.shared.sendNow(.live(live))
            self.pushContext()
        }
    }

    private func persist() {
        guard let live, let data = try? JSONEncoder().encode(live) else { return }
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? data.write(to: Self.draftURL, options: .atomic)
    }

    /// Gives the watch the routines, with last time's numbers, plus the workout in progress.
    func pushContext() {
        let routines = (try? context.fetch(FetchDescriptor<Routine>(sortBy: [SortDescriptor(\.order)]))) ?? []
        let templates = routines.map { RoutineTemplate(id: $0.id, name: $0.name, exercises: withPrevious($0.exercises)) }
        DeviceLink.shared.setContext(SyncContext(routines: templates, live: live, unit: Preferences.unit))
    }

    // MARK: Previous performance

    /// Last time's numbers and today's targets for each exercise.
    private func withPrevious(_ exercises: [LiveExercise]) -> [LiveExercise] {
        guard !exercises.isEmpty else { return [] }
        let sessions = recentSessions()
        return exercises.map {
            Coach.prepare($0, sessions: sessions[$0.info.name] ?? [], goal: Preferences.trainingGoal, unit: Preferences.unit)
        }
    }

    /// The last few sessions of every exercise, newest first. Kept until the history changes, because
    /// the watch is sent fresh routines after every edit.
    private func recentSessions() -> [String: [PastSession]] {
        let count = (try? context.fetchCount(FetchDescriptor<Workout>())) ?? 0
        if let cached = sessionCache, cached.workoutCount == count { return cached.sessions }
        var fetch = FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        fetch.fetchLimit = 200
        var sessions: [String: [PastSession]] = [:]
        for workout in (try? context.fetch(fetch)) ?? [] {
            for (name, entries) in Dictionary(grouping: workout.exercises, by: \.info.name)
            where sessions[name, default: []].count < Coach.sessionsNeeded {
                sessions[name, default: []].append(PastSession(date: workout.startedAt, sets: entries.flatMap(\.sets)))
            }
        }
        sessionCache = (count, sessions)
        return sessions
    }

    // MARK: Rest timer

    private func scheduleRestNotification() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.restNotification])
        guard let end = live?.restEndsAt, end.timeIntervalSinceNow > 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Rest is over"
        if let next = live?.nextSet { content.body = "Next: \(next.exercise.info.name)" }
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: end.timeIntervalSinceNow, repeats: false)
        center.add(UNNotificationRequest(identifier: Self.restNotification, content: content, trigger: trigger))
    }

    private static func defaultName() -> String {
        switch Calendar.current.component(.hour, from: .now) {
        case 4..<12: return "Morning workout"
        case 12..<17: return "Afternoon workout"
        default: return "Evening workout"
        }
    }
}

/// Keeps the shape of a workout (exercises, set count, set types) and drops the numbers, which come
/// back as "previous" values.
func clearedForReuse(_ exercises: [LiveExercise]) -> [LiveExercise] {
    exercises.map { exercise in
        var exercise = exercise
        exercise.sets = exercise.sets.map { LiveSet(kind: $0.kind) }
        return exercise
    }
}

enum Preferences {
    static var unit: WeightUnit {
        WeightUnit(rawValue: UserDefaults.standard.string(forKey: "unit") ?? "") ?? .regional
    }

    static var trainingGoal: TrainingGoal {
        TrainingGoal(rawValue: UserDefaults.standard.string(forKey: "trainingGoal") ?? "") ?? .muscle
    }

    static var goal: MacroGoal {
        get {
            guard let data = UserDefaults.standard.data(forKey: "goal"),
                  let goal = try? JSONDecoder().decode(MacroGoal.self, from: data) else { return MacroGoal() }
            return goal
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "goal") }
    }
}
