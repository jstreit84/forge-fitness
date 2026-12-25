import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(HealthService.self) private var health
    @Environment(WorkoutStore.self) private var store
    @Query(sort: \Workout.startedAt) private var workouts: [Workout]
    @Query private var custom: [CustomExercise]
    @AppStorage("unit") private var unit: WeightUnit = .regional
    @AppStorage("trainingGoal") private var trainingGoal: TrainingGoal = .muscle
    @AppStorage("foodModel") private var model: FoodAIModel = .opus
    @State private var goal = Preferences.goal
    @State private var key = KeyStore.load()
    @State private var isImporting = false
    @State private var message: String?
    @State private var export: CSVFile?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Training goal", selection: $trainingGoal) {
                        ForEach(TrainingGoal.allCases) { Text($0.label).tag($0) }
                    }
                } footer: {
                    Text("Sets the weight and reps Forge suggests, based on your last sessions. For better suggestions, tap a set's number to rate how hard it was (RPE). Go lighter or stop if something hurts.")
                }
                Section("Daily goals") {
                    goalField("Calories", $goal.calories)
                    goalField("Protein (g)", $goal.protein)
                    goalField("Carbs (g)", $goal.carbs)
                    goalField("Fat (g)", $goal.fat)
                    NavigationLink("Work out my goals") { GoalCalculatorView(goal: $goal, startKg: health.latestBodyMassKg) }
                }
                Section {
                    SecureField("Anthropic API key", text: $key)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Picker("Model", selection: $model) {
                        ForEach(FoodAIModel.allCases) { Text($0.label).tag($0) }
                    }
                } header: {
                    Text("Photo food logging")
                } footer: {
                    Text("Create a key at platform.claude.com. It stays in this phone's Keychain. Meal photos and descriptions are sent to Anthropic to make the estimate, and you pay Anthropic per use.")
                }
                Section("Units") {
                    Picker("Weight", selection: $unit) {
                        ForEach(WeightUnit.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section("Your data") {
                    Button("Import from Hevy (CSV)", systemImage: "square.and.arrow.down") { isImporting = true }
                    if let export {
                        ShareLink("Export workouts (CSV)", item: export,
                                  preview: SharePreview("Forge workouts"))
                    }
                }
                if health.isAvailable {
                    Section {
                        Button("Ask for Apple Health access again") {
                            Task {
                                do { try await health.requestAccess() } catch { message = error.localizedDescription }
                            }
                        }
                    } footer: {
                        Text("To change what Forge can see, open the Health app, tap your picture, then Apps, then Forge.")
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onAppear(perform: prepareExport)
            .onChange(of: workouts.count) { prepareExport() }
            .onChange(of: goal) { Preferences.goal = goal }
            .onDisappear {
                KeyStore.save(key)
                store.pushContext()
            }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
                do { message = try importFile(result.get()) } catch { message = error.localizedDescription }
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") {}
            }
        }
    }

    private func prepareExport() {
        export = workouts.isEmpty ? nil : CSVFile(text: HevyCSV.export(workouts))
    }

    private func goalField(_ label: String, _ value: Binding<Double>) -> some View {
        LabeledContent(label) {
            NumberField(placeholder: "0", value: value.optional, decimal: false).multilineTextAlignment(.trailing)
        }
    }

    private func importFile(_ url: URL) throws -> String {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let text = try String(contentsOf: url, encoding: .utf8)
        var known = ExerciseLibrary.byName
        for exercise in custom { known[exercise.name] = exercise.info }
        let imported = try HevyCSV.importWorkouts(text, known: known)

        // Importing the same file twice must not duplicate anything.
        var existing = Set(workouts.map { Int($0.startedAt.timeIntervalSince1970 / 60) })
        var added = 0
        for workout in imported where existing.insert(Int(workout.startedAt.timeIntervalSince1970 / 60)).inserted {
            context.insert(Workout(workout))
            added += 1
            for exercise in workout.exercises where known[exercise.info.name] == nil {
                known[exercise.info.name] = exercise.info
                context.insert(CustomExercise(exercise.info))
            }
        }
        try context.save()
        let skipped = imported.count - added
        return "Imported \(added) workouts." + (skipped > 0 ? " \(skipped) were already here." : "")
    }
}

private struct CSVFile: Transferable {
    let text: String
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { Data($0.text.utf8) }
            .suggestedFileName("forge-workouts.csv")
    }
}

private struct GoalCalculatorView: View {
    @Binding var goal: MacroGoal
    let startKg: Double?
    @Environment(\.dismiss) private var dismiss
    @AppStorage("unit") private var unit: WeightUnit = .regional
    @State private var calculator = GoalCalculator()

    var body: some View {
        let result = Diet.adjust(calculator.goal, for: Diet.selected)
        Form {
            Picker("Sex", selection: $calculator.sex) { ForEach(GoalCalculator.Sex.allCases) { Text($0.rawValue).tag($0) } }
            Stepper("Age: \(Int(calculator.age))", value: $calculator.age, in: 18...90)
            Stepper("Height: \(height)", value: $calculator.heightCm, in: 120...220, step: unit == .lb ? 2.54 : 1)
            LabeledContent("Weight (\(unit.rawValue))") {
                NumberField(placeholder: "0", value: Binding(
                    get: { unit.fromKg(calculator.weightKg) },
                    set: { calculator.weightKg = unit.toKg($0 ?? 0) }))
                    .multilineTextAlignment(.trailing)
            }
            Picker("Activity", selection: $calculator.activity) {
                ForEach(GoalCalculator.Activity.allCases) { Text($0.rawValue).tag($0) }
            }
            Picker("Aim", selection: $calculator.aim) {
                ForEach(GoalCalculator.Aim.allCases) { Text($0.rawValue).tag($0) }
            }
            Section {
                LabeledContent("Calories", value: "\(Int(result.calories))")
                LabeledContent("Protein", value: "\(Int(result.protein)) g")
                LabeledContent("Carbs", value: "\(Int(result.carbs)) g")
                LabeledContent("Fat", value: "\(Int(result.fat)) g")
                Button("Use these goals") {
                    goal = result
                    dismiss()
                }
                .disabled(calculator.weightKg < 30)
            } footer: {
                Text("A starting estimate for healthy adults, not medical advice. Adjust it as your weight changes.")
            }
        }
        .navigationTitle("Goal calculator")
        .onAppear { if let startKg { calculator.weightKg = startKg } }
    }

    private var height: String {
        guard unit == .lb else { return "\(Int(calculator.heightCm.rounded())) cm" }
        let inches = Int((calculator.heightCm / 2.54).rounded())
        return "\(inches / 12) ft \(inches % 12) in"
    }
}
