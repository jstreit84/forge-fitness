import Foundation

/// Reads and writes the CSV layout that Hevy exports, so history can move in either direction.
enum HevyCSV {
    enum ImportError: LocalizedError {
        case notHevy
        case unreadableDate(String)
        var errorDescription: String? {
            switch self {
            case .notHevy: return "This doesn't look like a Hevy workout export. In Hevy, use Settings, Export & Import Data, Export Workouts."
            case .unreadableDate(let text): return "Couldn't read the date \"\(text)\" in this file."
            }
        }
    }

    static func parseRows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        // "\r\n" is a single Character in Swift, so line endings are normalized first.
        let characters = Array(text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n"))
        var i = 0
        while i < characters.count {
            let c = characters[i]
            if quoted {
                if c == "\"" {
                    if i + 1 < characters.count, characters[i + 1] == "\"" { field.append("\""); i += 1 } else { quoted = false }
                } else { field.append(c) }
            } else if c == "\"" {
                quoted = true
            } else if c == "," {
                row.append(field); field = ""
            } else if c == "\n" {
                row.append(field); field = ""
                if row != [""] { rows.append(row) }
                row = []
            } else { field.append(c) }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows
    }

    private static let formatters: [DateFormatter] = [
        "d MMM yyyy, HH:mm", "MMM d, yyyy, h:mm a", "d MMM yyyy, h:mm a", "MMM d, yyyy, HH:mm",
        "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ssXXXXX",
    ].map { format in
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }

    static func date(_ text: String) -> Date? {
        let text = text.replacingOccurrences(of: "\u{202F}", with: " ")
        for formatter in formatters { if let date = formatter.date(from: text) { return date } }
        return nil
    }

    static func importWorkouts(_ text: String, known: [String: ExerciseInfo]) throws -> [LiveWorkout] {
        let rows = parseRows(text.replacingOccurrences(of: "\u{FEFF}", with: ""))
        guard let header = rows.first else { throw ImportError.notHevy }
        let columns = Dictionary(header.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        guard columns["title"] != nil, columns["start_time"] != nil, columns["exercise_title"] != nil else { throw ImportError.notHevy }

        var workouts: [LiveWorkout] = []
        var positions: [String: Int] = [:]
        for row in rows.dropFirst() {
            func value(_ name: String) -> String {
                guard let i = columns[name], i < row.count else { return "" }
                return row[i]
            }
            let exerciseName = value("exercise_title")
            guard !exerciseName.isEmpty else { continue }
            let startText = value("start_time")
            guard let start = date(startText) else { throw ImportError.unreadableDate(startText) }
            let key = startText + "|" + value("title")
            let w: Int
            if let known = positions[key] { w = known } else {
                w = workouts.count
                positions[key] = w
                var workout = LiveWorkout(name: value("title"), startedAt: start)
                workout.endedAt = date(value("end_time")) ?? start
                workout.notes = value("description")
                workouts.append(workout)
            }

            let kg = Double(value("weight_kg")) ?? Double(value("weight_lbs")).map { WeightUnit.lb.toKg($0) }
            let reps = Double(value("reps")).map { Int($0) }
            let seconds = Double(value("duration_seconds")).map { Int($0) }
            let info = known[exerciseName] ?? ExerciseInfo(
                name: exerciseName, muscle: .other,
                mode: reps == nil && seconds != nil ? .timed : (kg == nil ? .bodyweight : .weightReps))

            var set = LiveSet()
            switch value("set_type") {
            case "warmup": set.kind = .warmup
            case "dropset", "drop": set.kind = .drop
            case "failure": set.kind = .failure
            default: set.kind = .normal
            }
            set.weightKg = kg
            set.reps = info.mode == .timed ? seconds : reps
            set.rpe = Double(value("rpe"))
            set.complete(at: start)

            // Set numbering restarts when the same exercise appears twice in a row.
            let index = Int(value("set_index")) ?? 0
            if let last = workouts[w].exercises.last, last.info.name == exerciseName, index != 0 {
                workouts[w].exercises[workouts[w].exercises.count - 1].sets.append(set)
            } else {
                workouts[w].exercises.append(LiveExercise(
                    info: info, notes: value("exercise_notes"), superset: Int(value("superset_id")), sets: [set]))
            }
        }
        return workouts
    }

    #if canImport(SwiftData)
    static func export(_ workouts: [Workout]) -> String {
        func quote(_ text: String) -> String { "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        func number(_ value: Double?) -> String { value.map { NumberText.short($0) } ?? "" }
        var lines = ["title,start_time,end_time,description,exercise_title,superset_id,exercise_notes,set_index,set_type,weight_kg,reps,distance_km,duration_seconds,rpe"]
        for workout in workouts {
            let start = formatters[0].string(from: workout.startedAt)
            let end = formatters[0].string(from: workout.endedAt)
            for exercise in workout.exercises {
                for (index, set) in exercise.sets.enumerated() {
                    let count = set.reps.map(String.init) ?? ""
                    let timed = exercise.info.mode == .timed
                    let type = set.kind == .drop ? "dropset" : set.kind.rawValue
                    let fields: [String] = [
                        quote(workout.name), quote(start), quote(end), quote(workout.notes), quote(exercise.info.name),
                        exercise.superset.map(String.init) ?? "", quote(exercise.notes), String(index), type,
                        number(set.weightKg), timed ? "" : count, "", timed ? count : "", number(set.rpe),
                    ]
                    lines.append(fields.joined(separator: ","))
                }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }
    #endif
}
