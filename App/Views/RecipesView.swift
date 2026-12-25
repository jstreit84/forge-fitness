import SwiftData
import SwiftUI

struct RecipesView: View {
    @Query(sort: \SavedRecipe.savedAt, order: .reverse) private var saved: [SavedRecipe]
    @Query private var entries: [FoodEntry]
    @Environment(\.modelContext) private var context
    @AppStorage(Diet.storageKey) private var storedDiets = ""
    @AppStorage("foodModel") private var model: FoodAIModel = .opus
    @State private var meal: MealKind = .any
    @State private var wish = ""
    @State private var ideas: [Recipe] = []
    @State private var seen: [String] = []
    @State private var isWorking = false
    @State private var problem: String?

    init() {
        let today = Calendar.current.startOfDay(for: .now)
        _entries = Query(filter: #Predicate<FoodEntry> { $0.date >= today })
    }

    var body: some View {
        let left = remaining
        List {
            Section {
                Picker("Meal", selection: $meal) {
                    ForEach(MealKind.allCases) { Text($0.rawValue).tag($0) }
                }
                TextField("Ingredients you have, or a craving", text: $wish, axis: .vertical)
                Button(action: suggest) {
                    HStack {
                        Label(ideas.isEmpty ? "Suggest recipes" : "Suggest different ones", systemImage: "sparkles")
                        if isWorking { Spacer(); ProgressView() }
                    }
                }
                .disabled(isWorking)
                if let problem { Label(problem, systemImage: "exclamationmark.triangle") }
            } footer: {
                Text("\(dietText) Left today: \(Int(left.calories)) kcal, P \(Int(left.protein)) C \(Int(left.carbs)) F \(Int(left.fat)).")
            }
            if !ideas.isEmpty {
                Section("Ideas") {
                    ForEach(ideas) { recipe in link(recipe) }
                }
            }
            Section("Saved") {
                if saved.isEmpty { Text("Recipes you save show up here.").foregroundStyle(.secondary) }
                ForEach(saved) { item in
                    if let recipe = item.recipe { link(recipe) }
                }
                .onDelete { offsets in
                    for i in offsets { context.delete(saved[i]) }
                    try? context.save()
                }
            }
        }
        .navigationTitle("Recipe ideas")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func link(_ recipe: Recipe) -> some View {
        NavigationLink { RecipeDetailView(recipe: recipe) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(recipe.name).font(.headline)
                Text(recipe.summary).font(.subheadline).foregroundStyle(.secondary)
                Text("\(recipe.minutes) min, \(Int(recipe.perServing.calories)) kcal, \(Int(recipe.perServing.protein)) g protein")
                    .font(.caption)
            }
        }
    }

    private var diets: [Diet] { Diet.decode(storedDiets) }

    private var dietText: String {
        let names = diets.filter(\.restrictsFoods).map(\.title)
        return names.isEmpty ? "No diet chosen." : "For \(names.joined(separator: ", "))."
    }

    private var remaining: Macros {
        let goal = Preferences.goal
        let eaten = entries.filter { Calendar.current.isDateInToday($0.date) }.reduce(Macros()) { $0 + $1.macros }
        return Macros(calories: max(0, goal.calories - eaten.calories), protein: max(0, goal.protein - eaten.protein),
                      carbs: max(0, goal.carbs - eaten.carbs), fat: max(0, goal.fat - eaten.fat))
    }

    private func suggest() {
        let ai = FoodAI(apiKey: KeyStore.load(), model: model, diets: diets)
        let left = remaining
        let avoid = Array((saved.compactMap { $0.recipe?.name } + seen).suffix(40))
        isWorking = true
        problem = nil
        Task {
            defer { isWorking = false }
            do {
                ideas = try await ai.recipes(meal: meal, wish: wish, remaining: left, avoid: avoid)
                seen += ideas.map(\.name)
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}

struct RecipeDetailView: View {
    let recipe: Recipe
    @Query private var saved: [SavedRecipe]
    @Environment(\.modelContext) private var context
    @Environment(HealthService.self) private var health
    @State private var isLogged = false

    private var isSaved: Bool { saved.contains { $0.id == recipe.id } }

    var body: some View {
        let macros = recipe.perServing
        List {
            Section {
                Text(recipe.summary)
                LabeledContent("Time", value: "\(recipe.minutes) min")
                LabeledContent("Makes", value: recipe.servings == 1 ? "1 serving" : "\(recipe.servings) servings")
                HStack {
                    StatTile(label: "Calories", value: "\(Int(macros.calories))", symbol: "flame")
                    StatTile(label: "Protein", value: "\(Int(macros.protein))", unit: "g", symbol: "circle.fill")
                    StatTile(label: "Carbs", value: "\(Int(macros.carbs))", unit: "g", symbol: "circle.fill")
                    StatTile(label: "Fat", value: "\(Int(macros.fat))", unit: "g", symbol: "circle.fill")
                }
            } footer: {
                Text("Estimated, per serving.")
            }
            Section {
                Button(isLogged ? "Logged one serving" : "Log one serving", systemImage: isLogged ? "checkmark" : "plus", action: log)
                    .disabled(isLogged)
                Button(isSaved ? "Saved" : "Save recipe", systemImage: isSaved ? "bookmark.fill" : "bookmark") {
                    context.insert(SavedRecipe(recipe))
                    try? context.save()
                }
                .disabled(isSaved)
            }
            Section {
                ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { Text($0.element) }
            } header: {
                Text("Ingredients")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if !recipe.checkLabels.isEmpty { Text("Check the label: \(recipe.checkLabels)") }
                    if !recipe.diets.isEmpty {
                        Text("Written for \(recipe.diets.map(\.title).joined(separator: ", ")). AI can make mistakes, so check every ingredient yourself if you have celiac disease or an allergy.")
                    }
                }
            }
            Section("Steps") {
                ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(index + 1)").font(.headline).foregroundStyle(.secondary).frame(width: 24, alignment: .leading)
                        Text(step)
                    }
                }
            }
        }
        .navigationTitle(recipe.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func log() {
        let entry = FoodEntry(date: .now, name: recipe.name, note: "", photo: nil,
                              items: [FoodItem(name: recipe.name, portion: "1 serving", macros: recipe.perServing)])
        context.insert(entry)
        try? context.save()
        isLogged = true
        let (id, date, macros) = (entry.id, entry.date, recipe.perServing)
        Task { await health.saveMeal(id: id, date: date, macros: macros) }
    }
}
