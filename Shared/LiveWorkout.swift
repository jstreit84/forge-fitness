import Foundation

enum SetKind: String, Codable, CaseIterable, Identifiable {
    case normal, warmup, drop, failure
    var id: String { rawValue }
    var label: String {
        switch self {
        case .normal: return "Normal set"
        case .warmup: return "Warm-up set"
        case .drop: return "Drop set"
        case .failure: return "Failure set"
        }
    }
    /// Badge shown instead of the set number.
    var badge: String? {
        switch self {
        case .normal: return nil
        case .warmup: return "W"
        case .drop: return "D"
        case .failure: return "F"
        }
    }
}

struct LiveSet: Codable, Hashable, Identifiable {
    var id = UUID()
    var kind: SetKind = .normal
    /// Always kilograms. Conversion happens only at the edge of the UI.
    var weightKg: Double?
    /// Reps, or seconds for timed exercises.
    var reps: Int?
    var rpe: Double?
    var isDone = false
    var completedAt: Date?
    var previousWeightKg: Double?
    var previousReps: Int?
    /// What `Coach` suggests for today.
    var targetWeightKg: Double?
    var targetReps: Int?

    /// What will be logged if the set is ticked now: what was typed, else the target, else last time.
    var plannedWeightKg: Double? { weightKg ?? targetWeightKg ?? previousWeightKg }
    var plannedReps: Int? { reps ?? targetReps ?? previousReps }

    /// Marks the set done, filling in anything left blank.
    mutating func complete(at date: Date = .now) {
        weightKg = plannedWeightKg
        reps = plannedReps
        isDone = true
        completedAt = date
    }

    mutating func reopen() {
        isDone = false
        completedAt = nil
    }

    var countsTowardStats: Bool { isDone && kind != .warmup }
}

struct LiveExercise: Codable, Hashable, Identifiable {
    var id = UUID()
    var info: ExerciseInfo
    var restSeconds = 120
    var notes = ""
    /// Why today's targets are what they are.
    var coachNote: String?
    /// Exercises sharing a number are performed as a superset.
    var superset: Int?
    var sets: [LiveSet] = [LiveSet()]

    var volumeKg: Double {
        guard info.mode != .timed else { return 0 }
        return sets.filter(\.countsTowardStats).reduce(0) { $0 + ($1.weightKg ?? 0) * Double($1.reps ?? 0) }
    }
}

struct HealthStats: Codable, Hashable {
    var averageHeartRate: Double?
    var maxHeartRate: Double?
    var activeKilocalories: Double?
}

/// The workout in progress. The same value lives on the phone and the watch, and the copy with
/// the newest `updatedAt` wins.
struct LiveWorkout: Codable, Hashable, Identifiable {
    var id = UUID()
    var name = "Workout"
    var startedAt = Date.now
    var endedAt: Date?
    var updatedAt = Date.now
    var notes = ""
    var exercises: [LiveExercise] = []
    var restEndsAt: Date?
    /// True once the watch has a workout session running, which means the watch saves to Apple Health.
    var isTrackedByWatch = false
    var health: HealthStats?

    var volumeKg: Double { exercises.reduce(0) { $0 + $1.volumeKg } }
    var doneSetCount: Int { exercises.reduce(0) { $0 + $1.sets.filter(\.isDone).count } }

    /// The first set that has not been done, in order.
    var nextSet: (exercise: LiveExercise, set: LiveSet)? {
        for exercise in exercises {
            if let set = exercise.sets.first(where: { !$0.isDone }) { return (exercise, set) }
        }
        return nil
    }

    mutating func updateSet(_ setID: UUID, _ change: (inout LiveSet) -> Void) {
        for e in exercises.indices {
            if let s = exercises[e].sets.firstIndex(where: { $0.id == setID }) {
                change(&exercises[e].sets[s])
                return
            }
        }
    }

    /// Ticks or unticks a set. Ticking starts the rest timer, except between the exercises of a superset.
    mutating func toggleSet(_ setID: UUID, at date: Date = .now) {
        for e in exercises.indices {
            guard let s = exercises[e].sets.firstIndex(where: { $0.id == setID }) else { continue }
            if exercises[e].sets[s].isDone {
                exercises[e].sets[s].reopen()
                return
            }
            exercises[e].sets[s].complete(at: date)
            let next = e + 1
            let moreInSuperset = exercises[e].superset != nil && next < exercises.count
                && exercises[next].superset == exercises[e].superset
            let rest = exercises[e].restSeconds
            restEndsAt = (rest > 0 && !moreInSuperset) ? date.addingTimeInterval(Double(rest)) : nil
            return
        }
    }

    /// The version that goes into history: only what was actually done.
    func finished(at date: Date) -> LiveWorkout {
        var copy = self
        copy.endedAt = date
        copy.updatedAt = date
        copy.restEndsAt = nil
        copy.exercises = exercises.compactMap { exercise in
            var exercise = exercise
            exercise.sets.removeAll { !$0.isDone }
            return exercise.sets.isEmpty ? nil : exercise
        }
        return copy
    }
}

struct RoutineTemplate: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var exercises: [LiveExercise]

    /// Starts a workout with new identifiers, so running a routine twice never collides.
    func start(at date: Date = .now) -> LiveWorkout {
        let fresh = exercises.map { exercise in
            var exercise = exercise
            exercise.id = UUID()
            exercise.sets = exercise.sets.map { set in
                var set = set
                set.id = UUID()
                set.reopen()
                return set
            }
            return exercise
        }
        return LiveWorkout(name: name, startedAt: date, updatedAt: date, exercises: fresh)
    }
}
