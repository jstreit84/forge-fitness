import Foundation

enum MuscleGroup: String, Codable, CaseIterable, Identifiable {
    case chest = "Chest", back = "Back", shoulders = "Shoulders", biceps = "Biceps", triceps = "Triceps"
    case quads = "Quads", hamstrings = "Hamstrings", glutes = "Glutes", calves = "Calves", core = "Core"
    case cardio = "Cardio", other = "Other"
    var id: String { rawValue }
}

enum TrackingMode: String, Codable, CaseIterable, Identifiable {
    /// Weight and reps, e.g. bench press.
    case weightReps
    /// Reps with optional added weight, e.g. pull ups.
    case bodyweight
    /// Seconds with optional weight, e.g. plank. Seconds are stored in the `reps` field.
    case timed
    var id: String { rawValue }
    var label: String {
        switch self {
        case .weightReps: return "Weight and reps"
        case .bodyweight: return "Bodyweight reps"
        case .timed: return "Time"
        }
    }
    var countLabel: String { self == .timed ? "sec" : "reps" }
}

/// An exercise is identified by its name, which is what lets history imported from Hevy line up.
struct ExerciseInfo: Codable, Hashable, Identifiable {
    var name: String
    var muscle: MuscleGroup
    var mode: TrackingMode = .weightReps
    var id: String { name }
}

enum ExerciseLibrary {
    static let all: [ExerciseInfo] = {
        func make(_ muscle: MuscleGroup, _ mode: TrackingMode, _ names: [String]) -> [ExerciseInfo] {
            names.map { ExerciseInfo(name: $0, muscle: muscle, mode: mode) }
        }
        var list: [ExerciseInfo] = []
        list += make(.chest, .weightReps, [
            "Bench Press (Barbell)", "Bench Press (Dumbbell)", "Incline Bench Press (Barbell)",
            "Incline Bench Press (Dumbbell)", "Decline Bench Press (Barbell)", "Chest Press (Machine)",
            "Chest Fly (Dumbbell)", "Chest Fly (Machine)", "Cable Fly Crossovers",
        ])
        list += make(.chest, .bodyweight, ["Push Up", "Incline Push Up", "Decline Push Up", "Chest Dip"])
        list += make(.back, .weightReps, [
            "Deadlift (Barbell)", "Bent Over Row (Barbell)", "Dumbbell Row", "Lat Pulldown (Cable)",
            "Seated Cable Row", "T Bar Row", "Iso-Lateral Row (Machine)", "Straight Arm Lat Pulldown (Cable)",
            "Shrug (Dumbbell)", "Shrug (Barbell)", "Rack Pull",
        ])
        list += make(.back, .bodyweight, ["Pull Up", "Chin Up", "Inverted Row", "Back Extension", "Superman",
                                     "Seated Row (Band)", "Lat Pulldown (Band)"])
        list += make(.shoulders, .weightReps, [
            "Overhead Press (Barbell)", "Overhead Press (Dumbbell)", "Shoulder Press (Machine)",
            "Arnold Press (Dumbbell)", "Lateral Raise (Dumbbell)", "Lateral Raise (Cable)",
            "Front Raise (Dumbbell)", "Rear Delt Reverse Fly (Dumbbell)", "Rear Delt Reverse Fly (Machine)",
            "Face Pull", "Upright Row (Barbell)",
        ])
        list += make(.shoulders, .bodyweight, ["Pike Push Up", "Lateral Raise (Band)", "Band Pull Apart"])
        list += make(.biceps, .weightReps, [
            "Bicep Curl (Barbell)", "Bicep Curl (Dumbbell)", "Bicep Curl (Cable)", "Hammer Curl (Dumbbell)",
            "Preacher Curl (Barbell)", "Incline Curl (Dumbbell)", "EZ Bar Biceps Curl", "Concentration Curl",
        ])
        list += make(.biceps, .bodyweight, ["Bicep Curl (Band)"])
        list += make(.triceps, .weightReps, [
            "Triceps Pushdown", "Triceps Rope Pushdown", "Skullcrusher (Barbell)",
            "Triceps Extension (Dumbbell)", "Overhead Triceps Extension (Cable)", "Bench Press - Close Grip (Barbell)",
        ])
        list += make(.triceps, .bodyweight, ["Triceps Dip", "Bench Dip", "Diamond Push Up", "Triceps Extension (Band)"])
        list += make(.quads, .weightReps, [
            "Squat (Barbell)", "Front Squat (Barbell)", "Goblet Squat", "Hack Squat (Machine)",
            "Leg Press (Machine)", "Leg Extension (Machine)", "Bulgarian Split Squat", "Lunge (Dumbbell)",
            "Step Up (Dumbbell)",
        ])
        list += make(.quads, .bodyweight, ["Squat (Bodyweight)", "Reverse Lunge"])
        list += make(.quads, .timed, ["Wall Sit"])
        list += make(.hamstrings, .weightReps, [
            "Romanian Deadlift (Barbell)", "Romanian Deadlift (Dumbbell)", "Lying Leg Curl (Machine)",
            "Seated Leg Curl (Machine)", "Good Morning (Barbell)",
        ])
        list += make(.hamstrings, .bodyweight, ["Hamstring Walkout", "Single Leg Romanian Deadlift"])
        list += make(.glutes, .weightReps, [
            "Hip Thrust (Barbell)", "Hip Thrust (Machine)", "Sumo Deadlift (Barbell)", "Kettlebell Swing",
            "Hip Abduction (Machine)", "Cable Pull Through",
        ])
        list += make(.glutes, .bodyweight, ["Glute Bridge", "Single Leg Glute Bridge"])
        list += make(.calves, .weightReps, ["Standing Calf Raise (Machine)", "Seated Calf Raise", "Calf Press (Machine)"])
        list += make(.calves, .bodyweight, ["Standing Calf Raise"])
        list += make(.core, .weightReps, ["Cable Crunch", "Russian Twist (Weighted)"])
        list += make(.core, .bodyweight, ["Crunch", "Sit Up", "Hanging Leg Raise", "Ab Wheel", "Dead Bug", "Bird Dog"])
        list += make(.core, .timed, ["Plank", "Side Plank"])
        list += make(.cardio, .timed, ["Treadmill", "Cycling", "Rowing Machine", "Elliptical Trainer", "Stair Machine", "Jump Rope",
                                    "Jumping Jack", "Mountain Climber"])
        list += make(.other, .timed, ["Farmers Walk", "Stretching"])
        return list.sorted { $0.name < $1.name }
    }()

    static let byName: [String: ExerciseInfo] = Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0) })
}
