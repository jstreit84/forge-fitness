import Foundation

/// The diets a person can follow. More than one can be on, since fasting or gluten-free often goes
/// along with another diet.
enum Diet: String, Codable, CaseIterable, Identifiable {
    case mediterranean, keto, fasting, paleo, vegan, glutenFree, whole30, lowFODMAP, carnivore, candida

    /// Where the selection is stored, as a comma-separated list so that views can observe it.
    static let storageKey = "diets"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mediterranean: return "Mediterranean"
        case .keto: return "Ketogenic (Keto)"
        case .fasting: return "Intermittent Fasting"
        case .paleo: return "Paleo"
        case .vegan: return "Vegan / Plant-Based"
        case .glutenFree: return "Gluten-Free"
        case .whole30: return "Whole30"
        case .lowFODMAP: return "Low-FODMAP"
        case .carnivore: return "Carnivore"
        case .candida: return "Candida Diet"
        }
    }

    var focus: String {
        switch self {
        case .mediterranean: return "Olive oil, produce, whole grains, legumes, and fish"
        case .keto: return "Very low carb (under about 50 g a day), high fat, moderate protein"
        case .fasting: return "Eating within set time windows, such as 16:8, rather than restricting specific foods"
        case .paleo: return "Whole foods resembling hunter-gatherer diets (meat, fish, veggies, nuts). Cuts grains, dairy, and legumes"
        case .vegan: return "Excludes all animal products (meat, dairy, eggs, honey)"
        case .glutenFree: return "Strictly eliminates wheat, barley, rye, and cross-contaminated oats"
        case .whole30: return "A strict 30-day reset cutting sugar, alcohol, grains, legumes, soy, and dairy"
        case .lowFODMAP: return "Temporarily restricts specific fermentable carbs that trigger gut fermentation"
        case .carnivore: return "Strictly animal products (meat, fish, eggs, some dairy). Zero plants or carbs"
        case .candida: return "Cuts added sugars, refined carbs, alcohol, yeast, and high-mold foods"
        }
    }

    var bestFor: String {
        switch self {
        case .mediterranean: return "Overall longevity, heart health, and sustainability"
        case .keto: return "Rapid initial weight loss and blood sugar control"
        case .fasting: return "Simplifying meal prep and creating a calorie deficit"
        case .paleo: return "Eliminating ultra-processed foods and refined sugars"
        case .vegan: return "Ethical or environmental goals and lowering cholesterol"
        case .glutenFree: return "Managing celiac disease or non-celiac gluten sensitivity"
        case .whole30: return "Identifying food sensitivities and breaking sugar habits"
        case .lowFODMAP: return "Pinpointing triggers for IBS, bloating, and digestive distress"
        case .carnivore: return "Extreme elimination experiments for autoimmune or gut symptoms"
        case .candida: return "Attempting to reduce yeast overgrowth and sugar cravings"
        }
    }

    var caveat: String {
        switch self {
        case .mediterranean: return "Requires home prep. Fewer strict rules can make portion control harder"
        case .keto: return "Tough to maintain. Often lacks fiber and micronutrients"
        case .fasting: return "Can trigger overeating during eating windows or low energy"
        case .paleo: return "Restrictive. Cuts out nutrient-dense whole grains and beans"
        case .vegan: return "Requires supplementing vitamin B12, iron, and omega-3s"
        case .glutenFree: return "No proven weight-loss benefit on its own. Packaged gluten-free foods can be high in sugar"
        case .whole30: return "Designed strictly as a short-term elimination trial, not a permanent diet"
        case .lowFODMAP: return "Very complex to follow. Meant to be phased out after reintroduction"
        case .carnivore: return "Lacks fiber, vitamin C, and plant antioxidants. High in saturated fat"
        case .candida: return "Limited clinical evidence supporting it over a standard low-sugar whole-food diet"
        }
    }

    /// Fasting is about when you eat, so there is nothing about the food itself to check.
    var restrictsFoods: Bool { self != .fasting }

    /// The daily carb limit in grams, for diets that set one.
    private var carbGoal: Double? {
        switch self {
        case .keto: return 45
        case .carnivore: return 0
        default: return nil
        }
    }

    static func decode(_ text: String) -> [Diet] {
        let ids = Set(text.split(separator: ",").map(String.init))
        return allCases.filter { ids.contains($0.rawValue) }
    }

    static func encode(_ diets: [Diet]) -> String { diets.map(\.rawValue).joined(separator: ",") }

    static var selected: [Diet] { decode(UserDefaults.standard.string(forKey: storageKey) ?? "") }

    /// Turns a diet on or off. Vegan and carnivore rule each other out.
    static func toggling(_ diet: Diet, in diets: [Diet]) -> [Diet] {
        var chosen = Set(diets)
        if chosen.remove(diet) == nil {
            chosen.insert(diet)
            if diet == .vegan { chosen.remove(.carnivore) }
            if diet == .carnivore { chosen.remove(.vegan) }
        }
        return allCases.filter(chosen.contains)
    }

    /// Lowers carbs to the diet's limit and makes up the calories with fat. Other diets leave the goal alone.
    static func adjust(_ goal: MacroGoal, for diets: [Diet]) -> MacroGoal {
        guard let limit = diets.compactMap(\.carbGoal).min(), goal.carbs > limit else { return goal }
        var goal = goal
        goal.carbs = limit
        goal.fat = max(goal.fat, ((goal.calories - goal.protein * 4 - limit * 4) / 9).rounded())
        return goal
    }
}

/// Why a food may not fit one of the person's diets.
struct DietFlag: Codable, Hashable {
    var diet: Diet
    var reason: String
}

/// A daily eating window for intermittent fasting. It can run past midnight.
struct EatingWindow: Equatable {
    /// Minutes after midnight.
    var startMinute: Int
    var hours: Int

    enum Status: Equatable {
        case eating(until: Date)
        case fasting(until: Date)
    }

    func status(at date: Date, calendar: Calendar = .current) -> Status {
        let today = calendar.startOfDay(for: date)
        // Yesterday's window may still be open, and tomorrow's may be the next one.
        for offset in -1...2 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let start = calendar.date(bySettingHour: startMinute / 60, minute: startMinute % 60, second: 0, of: day)
            else { continue }
            let end = start.addingTimeInterval(Double(hours) * 3600)
            if date < start { return .fasting(until: start) }
            if date < end { return .eating(until: end) }
        }
        return .fasting(until: date)
    }

    func isOpen(at date: Date, calendar: Calendar = .current) -> Bool {
        if case .eating = status(at: date, calendar: calendar) { return true }
        return false
    }
}
