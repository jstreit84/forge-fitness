import Foundation

struct Macros: Codable, Hashable {
    var calories: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var fiber: Double = 0

    static func + (a: Macros, b: Macros) -> Macros {
        Macros(calories: a.calories + b.calories, protein: a.protein + b.protein, carbs: a.carbs + b.carbs,
               fat: a.fat + b.fat, fiber: a.fiber + b.fiber)
    }

    static func * (a: Macros, factor: Double) -> Macros {
        Macros(calories: a.calories * factor, protein: a.protein * factor, carbs: a.carbs * factor,
               fat: a.fat * factor, fiber: a.fiber * factor)
    }
}

struct FoodItem: Codable, Hashable, Identifiable {
    var id = UUID()
    var name = ""
    var portion = ""
    /// Macros for the portion as described.
    var macros = Macros()
    /// Multiplier for eating more or less than that portion.
    var servings: Double = 1
    /// Diets this food may not fit, from the AI. Nil when it was not checked.
    var flags: [DietFlag]?
    var total: Macros { macros * servings }
}

struct MacroGoal: Codable, Hashable {
    var calories: Double = 2200
    var protein: Double = 160
    var carbs: Double = 220
    var fat: Double = 75
}

/// Works out a starting goal. Mifflin-St Jeor for resting energy, times an activity factor.
struct GoalCalculator {
    enum Sex: String, CaseIterable, Identifiable { case male = "Male", female = "Female"; var id: String { rawValue } }
    enum Activity: String, CaseIterable, Identifiable {
        case low = "Mostly sitting", light = "Train 1-3 days", moderate = "Train 3-5 days", high = "Train 6-7 days"
        var id: String { rawValue }
        var factor: Double {
            switch self {
            case .low: return 1.2
            case .light: return 1.375
            case .moderate: return 1.55
            case .high: return 1.725
            }
        }
    }
    enum Aim: String, CaseIterable, Identifiable {
        case lose = "Lose fat", maintain = "Maintain", gain = "Build muscle"
        var id: String { rawValue }
        var factor: Double {
            switch self {
            case .lose: return 0.8
            case .maintain: return 1
            case .gain: return 1.1
            }
        }
    }

    var sex: Sex = .male
    var age: Double = 30
    var heightCm: Double = 175
    var weightKg: Double = 80
    var activity: Activity = .moderate
    var aim: Aim = .maintain

    var goal: MacroGoal {
        let resting = 10 * weightKg + 6.25 * heightCm - 5 * age + (sex == .male ? 5 : -161)
        let calories = max(1200, resting * activity.factor * aim.factor)
        let protein = 1.8 * weightKg
        let fat = calories * 0.27 / 9
        let carbs = max(0, (calories - protein * 4 - fat * 9) / 4)
        return MacroGoal(calories: (calories / 10).rounded() * 10, protein: protein.rounded(),
                         carbs: carbs.rounded(), fat: fat.rounded())
    }
}
