import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct Recipe: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var summary: String
    var servings: Int
    var minutes: Int
    var ingredients: [String]
    var steps: [String]
    var perServing: Macros
    /// Ingredients whose brand matters for the person's diets. Empty when there are none.
    var checkLabels: String
    var diets: [Diet] = []
}

enum MealKind: String, CaseIterable, Identifiable {
    case any = "Any meal", breakfast = "Breakfast", lunch = "Lunch", dinner = "Dinner", snack = "Snack"
    var id: String { rawValue }
}

extension FoodAI {
    /// Three new recipes that fit the person's diets and what is left of today's goal.
    func recipes(meal: MealKind, wish: String, remaining: Macros, avoid: [String]) async throws -> [Recipe] {
        guard !apiKey.isEmpty else { throw FoodAIError.noKey }
        let request = try Self.recipeRequest(apiKey: apiKey, model: model, diets: diets, meal: meal, wish: wish,
                                             remaining: remaining, avoid: avoid)
        let (data, response) = try await session.data(for: request)
        var recipes = try Self.parseRecipes(data, status: (response as? HTTPURLResponse)?.statusCode ?? 0)
        for i in recipes.indices { recipes[i].diets = diets.filter(\.restrictsFoods) }
        return recipes
    }

    private static let recipeInstructions = """
    You write recipes for a home cook who tracks macros. Give exactly three recipes that differ from each other in main \
    ingredient and style. Every ingredient must fit every diet listed, without exception; if the person asks for something \
    their diet rules out, use a substitute that fits. Give amounts in both everyday and metric units. Keep steps short and \
    include temperatures, times and safe cooking temperatures for meat. Macros are for one serving, worked out from the \
    ingredient amounts, and calories must roughly equal 4 x protein + 4 x carbs + 9 x fat. In check_labels, name the \
    packaged ingredients that only fit the diets in some brands, such as sauces or stock, or leave it empty. Make no \
    health claims.
    """

    static func recipeRequest(apiKey: String, model: FoodAIModel, diets: [Diet], meal: MealKind, wish: String,
                              remaining: Macros, avoid: [String]) throws -> URLRequest {
        let rules = diets.filter(\.restrictsFoods)
        var text = "Meal: \(meal.rawValue)."
        if rules.isEmpty {
            text += "\nDiet: no restrictions."
        } else {
            text += "\nDiets, all of which apply:\n" + rules.map { "- \($0.title): \($0.focus)." }.joined(separator: "\n")
        }
        if remaining.calories >= 150 {
            text += "\nLeft of today's goal: \(Int(remaining.calories)) kcal, \(Int(remaining.protein)) g protein, "
            text += "\(Int(remaining.carbs)) g carbs, \(Int(remaining.fat)) g fat. One serving should fit within this. "
            text += "It doesn't have to use all of it."
        } else {
            text += "\nToday's calorie goal is nearly used up, so keep each serving light."
        }
        if !wish.isEmpty { text += "\nThe person's request: \(wish)" }
        if !avoid.isEmpty { text += "\nSuggest something new. They have already seen: " + avoid.joined(separator: "; ") }

        let number: [String: Any] = ["type": "number"]
        let string: [String: Any] = ["type": "string"]
        let whole: [String: Any] = ["type": "integer"]
        let strings: [String: Any] = ["type": "array", "items": string]
        let recipe: [String: Any] = [
            "name": string, "summary": string, "servings": whole, "minutes": whole, "ingredients": strings, "steps": strings,
            "calories": number, "protein_g": number, "carbs_g": number, "fat_g": number, "fiber_g": number,
            "check_labels": string,
        ]
        let list: [String: Any] = ["type": "array", "items": object(recipe)]
        return try makeRequest(apiKey: apiKey, model: model, system: recipeInstructions,
                               content: [["type": "text", "text": text]], schema: object(["recipes": list]))
    }

    private struct RecipeReply: Decodable {
        struct Item: Decodable {
            var name, summary, check_labels: String
            var servings, minutes: Int
            var ingredients, steps: [String]
            var calories, protein_g, carbs_g, fat_g, fiber_g: Double
        }
        var recipes: [Item]
    }

    static func parseRecipes(_ data: Data, status: Int) throws -> [Recipe] {
        let json = try replyJSON(data, status: status)
        guard let reply = try? JSONDecoder().decode(RecipeReply.self, from: json) else { throw FoodAIError.unreadable }
        guard !reply.recipes.isEmpty else { throw FoodAIError.noRecipes }
        return reply.recipes.map { item in
            Recipe(name: item.name, summary: item.summary, servings: max(1, item.servings), minutes: max(0, item.minutes),
                   ingredients: item.ingredients, steps: item.steps,
                   perServing: Macros(calories: max(0, item.calories), protein: max(0, item.protein_g),
                                      carbs: max(0, item.carbs_g), fat: max(0, item.fat_g), fiber: max(0, item.fiber_g)),
                   checkLabels: item.check_labels)
        }
    }
}
