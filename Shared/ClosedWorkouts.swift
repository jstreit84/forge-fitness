import Foundation

/// Remembers workouts that were finished or discarded, so a late sync message cannot bring one back.
enum ClosedWorkouts {
    private static let key = "closedWorkouts"

    static func contains(_ id: UUID) -> Bool {
        (UserDefaults.standard.stringArray(forKey: key) ?? []).contains(id.uuidString)
    }

    static func insert(_ id: UUID) {
        guard !contains(id) else { return }
        let ids = (UserDefaults.standard.stringArray(forKey: key) ?? []) + [id.uuidString]
        UserDefaults.standard.set(Array(ids.suffix(100)), forKey: key)
    }
}
