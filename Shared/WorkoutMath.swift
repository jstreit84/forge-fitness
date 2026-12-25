import Foundation

enum WeightUnit: String, Codable, CaseIterable, Identifiable {
    case lb, kg
    var id: String { rawValue }
    static let kgPerLb = 0.45359237

    static var regional: WeightUnit { Locale.current.measurementSystem == .us ? .lb : .kg }

    func fromKg(_ kg: Double) -> Double { self == .kg ? kg : kg / Self.kgPerLb }
    func toKg(_ value: Double) -> Double { self == .kg ? value : value * Self.kgPerLb }
    /// The usual jump between two loads on a bar.
    var step: Double { self == .kg ? 2.5 : 5 }

    func text(_ kg: Double?) -> String {
        guard let kg else { return "-" }
        return NumberText.short(fromKg(kg))
    }
}

enum NumberText {
    /// Up to two decimals, no trailing zeros, no thousands separator: "135", "62.5".
    static func short(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded() { return String(format: "%.0f", rounded) }
        var text = String(format: "%.2f", rounded)
        while text.hasSuffix("0") { text.removeLast() }
        return text
    }

    /// Rejects anything over 999,999, so later conversions to Int are always safe.
    static func parse(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(cleaned), (0...999_999).contains(value) else { return nil }
        return value
    }

    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.up)))
        let (h, m, s) = (total / 3600, total / 60 % 60, total % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

enum WorkoutMath {
    /// Epley estimate. Sets above 12 reps are too far from a single to be worth estimating.
    static func oneRepMax(weightKg: Double, reps: Int) -> Double? {
        guard weightKg > 0, (1...12).contains(reps) else { return nil }
        return reps == 1 ? weightKg : weightKg * (1 + Double(reps) / 30)
    }

    struct Plates: Equatable {
        /// Plates for one side of the bar, heaviest first.
        var perSide: [Double]
        /// Total weight that could not be made with these plates.
        var missing: Double
    }

    static func plates(target: Double, bar: Double, available: [Double]) -> Plates {
        guard target > bar else { return Plates(perSide: [], missing: 0) }
        var side = (target - bar) / 2
        var result: [Double] = []
        for plate in available.sorted(by: >) where plate > 0 {
            while side + 1e-6 >= plate {
                result.append(plate)
                side -= plate
            }
        }
        return Plates(perSide: result, missing: side < 1e-6 ? 0 : side * 2)
    }

    struct Best: Equatable {
        var weightKg: Double = 0
        var oneRepMaxKg: Double = 0
        var setVolumeKg: Double = 0
        var reps: Int = 0
    }

    static func best(of exercises: [LiveExercise]) -> Best {
        var best = Best()
        for exercise in exercises {
            for set in exercise.sets where set.countsTowardStats {
                let weight = set.weightKg ?? 0
                let reps = set.reps ?? 0
                best.reps = max(best.reps, reps)
                guard exercise.info.mode != .timed, reps > 0 else { continue }
                best.weightKg = max(best.weightKg, weight)
                best.setVolumeKg = max(best.setVolumeKg, weight * Double(reps))
                best.oneRepMaxKg = max(best.oneRepMaxKg, oneRepMax(weightKg: weight, reps: reps) ?? 0)
            }
        }
        return best
    }

    struct Record: Identifiable, Hashable {
        enum Kind: String { case weight = "Heaviest weight", oneRepMax = "Best est. 1RM", volume = "Best set volume", reps = "Most reps", time = "Longest time" }
        var exercise: String
        var kind: Kind
        var value: Double
        var id: String { exercise + kind.rawValue }
    }

    /// Records set by `workout` against everything before it. A first attempt at an exercise sets no records.
    static func records(in workout: [LiveExercise], history: [LiveExercise]) -> [Record] {
        let past = Dictionary(grouping: history, by: \.info.name)
        let current = Dictionary(grouping: workout, by: \.info.name)
        var records: [Record] = []
        for name in current.keys.sorted() {
            guard let now = current[name], let before = past[name] else { continue }
            let mode = now[0].info.mode
            let (new, old) = (best(of: now), best(of: before))
            func add(_ kind: Record.Kind, _ a: Double, _ b: Double) {
                if a > b + 0.01 { records.append(Record(exercise: name, kind: kind, value: a)) }
            }
            if mode != .timed {
                add(.weight, new.weightKg, old.weightKg)
                add(.oneRepMax, new.oneRepMaxKg, old.oneRepMaxKg)
                add(.volume, new.setVolumeKg, old.setVolumeKg)
            }
            if mode == .bodyweight { add(.reps, Double(new.reps), Double(old.reps)) }
            if mode == .timed { add(.time, Double(new.reps), Double(old.reps)) }
        }
        return records
    }

    /// Total time covered by the intervals, counting overlaps once. The watch and the phone can
    /// both record the same night of sleep.
    static func coveredTime(_ intervals: [DateInterval]) -> TimeInterval {
        var total: TimeInterval = 0
        var end = Date.distantPast
        for interval in intervals.sorted(by: { $0.start < $1.start }) {
            let start = max(interval.start, end)
            if interval.end > start {
                total += interval.end.timeIntervalSince(start)
                end = interval.end
            }
        }
        return total
    }
}
