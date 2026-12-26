import Foundation

enum TrainingGoal: String, Codable, CaseIterable, Identifiable {
    case muscle, strength, fatLoss, off
    var id: String { rawValue }
    var label: String {
        switch self {
        case .muscle: return "Build muscle"
        case .strength: return "Get stronger"
        case .fatLoss: return "Lose fat, keep muscle"
        case .off: return "No targets"
        }
    }

    /// Reps to work within. Weight goes up once every hard set reaches the top.
    func repRange(for info: ExerciseInfo) -> ClosedRange<Int> {
        switch self {
        case .strength: return info.isIsolation ? 8...12 : 3...6
        case .fatLoss: return info.isIsolation ? 10...15 : 8...12
        case .muscle, .off: return info.isIsolation ? 10...15 : 6...10
        }
    }
}

extension ExerciseInfo {
    /// Single-joint lifts, which suit higher reps and smaller jumps.
    var isIsolation: Bool {
        if [.biceps, .calves, .core].contains(muscle) { return true }
        let words = ["Curl", "Raise", "Fly", "Extension", "Pushdown", "Face Pull", "Abduction", "Shrug",
                     "Skullcrusher", "Pull Through", "Straight Arm"]
        return words.contains { name.contains($0) }
    }

    /// Big lower-body lifts can usually take a double jump.
    fileprivate var takesBigJumps: Bool {
        !isIsolation && ([.quads, .hamstrings, .glutes].contains(muscle) || name.contains("Deadlift"))
            && (name.contains("Barbell") || name.contains("Machine"))
    }
}

struct PastSession {
    var date: Date
    var sets: [LiveSet]
}

/// Turns recent sessions into a target for today.
enum Coach {
    /// How many sessions of an exercise are needed to spot a stall.
    static let sessionsNeeded = 3

    /// Fills in last time's numbers and today's targets. `sessions` is newest first.
    static func prepare(_ exercise: LiveExercise, sessions: [PastSession], goal: TrainingGoal, unit: WeightUnit,
                        now: Date = .now) -> LiveExercise {
        var exercise = exercise
        exercise.coachNote = nil
        guard let last = sessions.first else {
            if goal != .off, exercise.info.mode == .weightReps {
                let range = goal.repRange(for: exercise.info)
                exercise.coachNote = "First time: pick a weight you could lift 2 more times after \(range.lowerBound) to \(range.upperBound) reps."
            }
            return exercise
        }
        // A newly added exercise starts with as many sets as last time.
        if exercise.sets.count == 1, exercise.sets[0].weightKg == nil, exercise.sets[0].reps == nil {
            exercise.sets = last.sets.map { LiveSet(kind: $0.kind) }
        }
        // Warm-ups line up with warm-ups, so adding one never shifts the working sets.
        let warmups = last.sets.filter { $0.kind == .warmup }
        let work = last.sets.filter { $0.kind != .warmup }
        var (w, n) = (0, 0)
        for i in exercise.sets.indices {
            let previous: LiveSet?
            if exercise.sets[i].kind == .warmup {
                previous = w < warmups.count ? warmups[w] : nil
                w += 1
            } else {
                previous = n < work.count ? work[n] : nil
                n += 1
            }
            exercise.sets[i].previousWeightKg = previous?.weightKg
            exercise.sets[i].previousReps = previous?.reps
            exercise.sets[i].targetWeightKg = nil
            exercise.sets[i].targetReps = nil
        }

        guard let plan = plan(exercise.info, sessions: sessions, goal: goal, unit: unit, now: now) else { return exercise }
        exercise.coachNote = plan.note
        n = 0
        for i in exercise.sets.indices where isHard(exercise.sets[i].kind) {
            // Sets beyond last time's count follow the last one.
            let target = plan.sets[min(n, plan.sets.count - 1)]
            exercise.sets[i].targetWeightKg = target.weightKg
            exercise.sets[i].targetReps = target.reps
            n += 1
        }
        return exercise
    }

    struct Plan: Equatable {
        struct Target: Equatable {
            var weightKg: Double?
            var reps: Int
        }
        /// One per hard set last time.
        var sets: [Target]
        var note: String
    }

    /// Nil when there is nothing sensible to suggest.
    static func plan(_ info: ExerciseInfo, sessions: [PastSession], goal: TrainingGoal, unit: WeightUnit,
                     now: Date = .now) -> Plan? {
        guard goal != .off, let last = sessions.first else { return nil }
        let days = Int(now.timeIntervalSince(last.date) / 86_400)
        switch info.mode {
        case .weightReps:
            return weighted(info, sessions: sessions, range: goal.repRange(for: info), unit: unit, days: days)
        case .bodyweight:
            return counted(last, days: days, step: 1, ceiling: 15, more: "one more rep",
                           full: "You're at 15 reps or more. Add a little weight, or try a harder version.")
        case .timed:
            guard info.muscle == .core else { return nil }
            return counted(last, days: days, step: 5, ceiling: 120, more: "5 more seconds",
                           full: "Two minutes is plenty. Try a harder version.")
        }
    }

    // MARK: Rules

    private static let layoffDays = 21

    private static func isHard(_ kind: SetKind) -> Bool { kind == .normal || kind == .failure }

    private static func hardSets(_ session: PastSession) -> [LiveSet] {
        session.sets.filter { isHard($0.kind) && ($0.reps ?? 0) > 0 }
    }

    /// The sets done at the heaviest weight. Lighter back-off sets don't decide what happens next.
    private static func topSets(_ sets: [LiveSet]) -> (kg: Double, sets: [LiveSet])? {
        guard let kg = sets.compactMap(\.weightKg).max(), kg > 0 else { return nil }
        return (kg, sets.filter { abs(($0.weightKg ?? 0) - kg) < 0.1 })
    }

    private static func averageReps(_ sets: [LiveSet]) -> Double {
        Double(sets.reduce(0) { $0 + ($1.reps ?? 0) }) / Double(max(1, sets.count))
    }

    private static func weighted(_ info: ExerciseInfo, sessions: [PastSession], range: ClosedRange<Int>,
                                 unit: WeightUnit, days: Int) -> Plan? {
        let sets = hardSets(sessions[0])
        guard let top = topSets(sets) else { return nil }
        let lowest = top.sets.compactMap(\.reps).min() ?? 0
        let weight = unit.fromKg(top.kg)

        func isTop(_ set: LiveSet) -> Bool { abs((set.weightKg ?? 0) - top.kg) < 0.1 }
        func repeated(adding extra: Int = 0, upTo ceiling: Int = .max) -> [Plan.Target] {
            sets.map { set in
                let reps = set.reps ?? 0
                return .init(weightKg: set.weightKg, reps: max(reps, min(reps + extra, ceiling)))
            }
        }
        /// What last time's effort should allow at a different weight.
        func expectedReps(at new: Double) -> Int {
            Int((30 * (weight * (1 + Double(lowest) / 30) / new - 1)).rounded(.down))
        }
        func lighter(_ reason: String) -> Plan? {
            let new = (weight * 0.9 / unit.step + 1e-6).rounded(.down) * unit.step // The nudge absorbs lb/kg rounding.
            guard new > 0 else { return nil }
            let share = new / weight
            return Plan(sets: sets.map { set in
                .init(weightKg: set.weightKg.map { isTop(set) ? unit.toKg(new) : roundedKg($0 * share, unit) },
                      reps: min(max(set.reps ?? 0, range.lowerBound), range.upperBound))
            }, note: reason)
        }
        func heavier(by jump: Double, _ reason: String) -> Plan {
            let new = weight + jump
            let reps = min(max(expectedReps(at: new), range.lowerBound), range.upperBound)
            return Plan(sets: sets.map { set in
                isTop(set) ? .init(weightKg: unit.toKg(new), reps: reps) : .init(weightKg: set.weightKg, reps: set.reps ?? 0)
            }, note: "Add \(NumberText.short(jump)) \(unit.rawValue). \(reason)")
        }

        if days >= layoffDays, let plan = lighter("It's been \(days / 7) weeks. Ease back in a little lighter.") { return plan }

        let rpes = top.sets.compactMap(\.rpe)
        // One unrated set is enough to doubt that all of them were easy.
        let wasEasy = rpes.count == top.sets.count && (rpes.max() ?? 10) <= 7
        let wasMaximal = (rpes.max() ?? 0) >= 9.5 || top.sets.contains { $0.kind == .failure }

        if lowest >= range.upperBound {
            for jump in info.takesBigJumps ? [unit.step * 2, unit.step] : [unit.step]
            where expectedReps(at: weight + jump) >= range.lowerBound {
                return heavier(by: jump, "You hit \(lowest) or more reps on every top set.")
            }
            // On light lifts the next weight up is a big jump, so earn it with extra reps first.
            let extended = range.upperBound + 5
            if lowest >= extended { return heavier(by: unit.step, "You've built up the reps for it.") }
            return Plan(sets: repeated(adding: 1, upTo: extended), note: "Same weight, one more rep. The next weight up is a big jump.")
        }
        if wasEasy, lowest >= range.lowerBound, unit.step <= weight * 0.1 {
            return heavier(by: unit.step, "Last time felt easy.")
        }
        if hasStalled(sessions, kg: top.kg, floor: range.lowerBound),
           let plan = lighter("You've been stuck at \(NumberText.short(weight)) \(unit.rawValue). Go lighter today, then build back up.") {
            return plan
        }
        if wasMaximal { return Plan(sets: repeated(), note: "Match last time. It was close to your limit.") }
        return Plan(sets: repeated(adding: 1, upTo: range.upperBound), note: "Same weight. Aim for one more rep per set, up to \(range.upperBound).")
    }

    /// Three sessions at one weight without more reps, or two when the reps are below the range.
    private static func hasStalled(_ sessions: [PastSession], kg: Double, floor: Int) -> Bool {
        var reps: [Double] = []
        for session in sessions.prefix(sessionsNeeded) {
            guard let top = topSets(hardSets(session)), abs(top.kg - kg) < 0.1 else { break }
            reps.append(averageReps(top.sets))
        }
        if reps.count >= 2, reps[0] < Double(floor), reps[0] <= reps[1] { return true }
        return reps.count >= 3 && max(reps[0], reps[1]) <= reps[2]
    }

    /// Bodyweight reps and timed holds.
    private static func counted(_ last: PastSession, days: Int, step: Int, ceiling: Int, more: String, full: String) -> Plan? {
        let sets = hardSets(last)
        guard !sets.isEmpty else { return nil }
        func targets(_ change: (Int) -> Int) -> [Plan.Target] {
            sets.map { .init(weightKg: $0.weightKg, reps: max(1, change($0.reps ?? 0))) }
        }
        if days >= layoffDays {
            return Plan(sets: targets { Int(Double($0) * 0.8) }, note: "It's been \(days / 7) weeks. Ease back in with a bit less.")
        }
        if sets.allSatisfy({ ($0.reps ?? 0) >= ceiling }) { return Plan(sets: targets { $0 }, note: full) }
        if (sets.compactMap(\.rpe).max() ?? 0) >= 9.5 || sets.contains(where: { $0.kind == .failure }) {
            return Plan(sets: targets { $0 }, note: "Match last time. It was close to your limit.")
        }
        return Plan(sets: targets { max($0, min($0 + step, ceiling)) }, note: "Aim for \(more) per set.")
    }

    private static func roundedKg(_ kg: Double, _ unit: WeightUnit) -> Double {
        unit.toKg(max(1, (unit.fromKg(kg) / unit.step).rounded()) * unit.step)
    }
}
