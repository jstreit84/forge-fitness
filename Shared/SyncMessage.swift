import Foundation

/// Everything that travels between the phone and the watch.
enum SyncMessage: Codable {
    case live(LiveWorkout)
    case finished(LiveWorkout)
    case discarded(UUID)
    case stats(UUID, HealthStats)
    case heartRate(Double)
}

/// Latest-wins state, delivered even when the other app is closed.
struct SyncContext: Codable {
    var routines: [RoutineTemplate] = []
    var live: LiveWorkout?
    var unit: WeightUnit = .lb
}
