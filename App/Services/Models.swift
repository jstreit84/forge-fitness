import Foundation
import SwiftData

/// A finished workout. Exercises are stored as one encoded value because they are always read together.
@Model
final class Workout {
    @Attribute(.unique) var id: UUID
    var name: String
    var startedAt: Date
    var endedAt: Date
    var notes: String
    var averageHeartRate: Double?
    var maxHeartRate: Double?
    var activeKilocalories: Double?
    private var exerciseData: Data

    init(_ live: LiveWorkout) {
        id = live.id
        name = live.name
        startedAt = live.startedAt
        endedAt = live.endedAt ?? .now
        notes = live.notes
        exerciseData = (try? JSONEncoder().encode(live.exercises)) ?? Data()
        apply(live.health)
    }

    var exercises: [LiveExercise] {
        get { (try? JSONDecoder().decode([LiveExercise].self, from: exerciseData)) ?? [] }
        set { exerciseData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var duration: TimeInterval { endedAt.timeIntervalSince(startedAt) }

    func apply(_ stats: HealthStats?) {
        guard let stats else { return }
        averageHeartRate = stats.averageHeartRate
        maxHeartRate = stats.maxHeartRate
        activeKilocalories = stats.activeKilocalories
    }
}

@Model
final class Routine {
    @Attribute(.unique) var id: UUID
    var name: String
    var order: Int
    private var exerciseData: Data

    init(id: UUID = UUID(), name: String, order: Int, exercises: [LiveExercise]) {
        self.id = id
        self.name = name
        self.order = order
        exerciseData = (try? JSONEncoder().encode(exercises)) ?? Data()
    }

    var exercises: [LiveExercise] {
        get { (try? JSONDecoder().decode([LiveExercise].self, from: exerciseData)) ?? [] }
        set { exerciseData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }
}

@Model
final class CustomExercise {
    @Attribute(.unique) var name: String
    var muscleRaw: String
    var modeRaw: String

    init(_ info: ExerciseInfo) {
        name = info.name
        muscleRaw = info.muscle.rawValue
        modeRaw = info.mode.rawValue
    }

    var info: ExerciseInfo {
        ExerciseInfo(name: name, muscle: MuscleGroup(rawValue: muscleRaw) ?? .other,
                     mode: TrackingMode(rawValue: modeRaw) ?? .weightReps)
    }
}

@Model
final class WeighIn {
    var date: Date
    var kg: Double
    init(date: Date = .now, kg: Double) {
        self.date = date
        self.kg = kg
    }
}

@Model
final class SavedRecipe {
    @Attribute(.unique) var id: UUID
    var savedAt: Date
    private var recipeData: Data

    init(_ recipe: Recipe) {
        id = recipe.id
        savedAt = .now
        recipeData = (try? JSONEncoder().encode(recipe)) ?? Data()
    }

    var recipe: Recipe? { try? JSONDecoder().decode(Recipe.self, from: recipeData) }
}

@Model
final class FoodEntry {
    @Attribute(.unique) var id: UUID
    var date: Date
    var name: String
    var note: String
    @Attribute(.externalStorage) var photo: Data?
    private var itemData: Data

    init(id: UUID = UUID(), date: Date, name: String, note: String, photo: Data?, items: [FoodItem]) {
        self.id = id
        self.date = date
        self.name = name
        self.note = note
        self.photo = photo
        itemData = (try? JSONEncoder().encode(items)) ?? Data()
    }

    var items: [FoodItem] {
        get { (try? JSONDecoder().decode([FoodItem].self, from: itemData)) ?? [] }
        set { itemData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var macros: Macros { items.reduce(Macros()) { $0 + $1.total } }
}
