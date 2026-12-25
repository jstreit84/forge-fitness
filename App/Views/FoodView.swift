import PhotosUI
import SwiftData
import SwiftUI

struct FoodView: View {
    @State private var day = Calendar.current.startOfDay(for: .now)

    var body: some View {
        NavigationStack {
            FoodDayView(day: day)
                .id(day)
                .navigationTitle(title)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button("Previous day", systemImage: "chevron.left") { shift(-1) }
                        Button("Next day", systemImage: "chevron.right") { shift(1) }
                            .disabled(Calendar.current.isDateInToday(day))
                    }
                }
        }
    }

    private var title: String {
        if Calendar.current.isDateInToday(day) { return "Food" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.abbreviated).month().day())
    }

    private func shift(_ days: Int) {
        day = Calendar.current.date(byAdding: .day, value: days, to: day) ?? day
    }
}

private struct FoodDayView: View {
    let day: Date
    @Query private var entries: [FoodEntry]
    @Environment(\.modelContext) private var context
    @Environment(HealthService.self) private var health
    @State private var draft: MealDraft?
    @AppStorage(Diet.storageKey) private var storedDiets = ""
    @AppStorage("fastingStart") private var fastingStart = 12 * 60
    @AppStorage("fastingHours") private var fastingHours = 8
    @State private var showCamera = false
    @State private var showLibrary = false
    @State private var photo: PhotosPickerItem?
    @State private var captured: UIImage?
    @State private var goal = Preferences.goal

    init(day: Date) {
        self.day = day
        let end = Calendar.current.date(byAdding: .day, value: 1, to: day) ?? day
        _entries = Query(filter: #Predicate<FoodEntry> { $0.date >= day && $0.date < end }, sort: \FoodEntry.date)
    }

    var body: some View {
        List {
            Section {
                MacroSummary(macros: entries.reduce(Macros()) { $0 + $1.macros }, goal: goal).padding(.vertical, 6)
            }
            Section {
                if let window, Calendar.current.isDateInToday(day) { FastingStatus(window: window) }
                NavigationLink { DietView() } label: {
                    LabeledContent("Diet", value: diets.isEmpty ? "None" : diets.map(\.title).joined(separator: ", "))
                }
                NavigationLink { RecipesView() } label: { Label("Recipe ideas", systemImage: "book") }
            }
            Section {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { showCamera = true } label: {
                        Label("Snap your meal", systemImage: "camera.fill").font(.headline)
                    }
                }
                Button("Choose a photo", systemImage: "photo") { showLibrary = true }
                Button("Describe it", systemImage: "text.bubble") { draft = MealDraft(date: entryDate, mode: .describe) }
                Button("Enter by hand", systemImage: "square.and.pencil") {
                    draft = MealDraft(date: entryDate, mode: .edit, items: [FoodItem()])
                }
            }
            Section("Meals") {
                if entries.isEmpty { Text("Nothing logged yet.").foregroundStyle(.secondary) }
                ForEach(entries) { entry in
                    Button { draft = MealDraft(entry: entry) } label: { MealRow(entry: entry, isOutsideWindow: window.map { !$0.isOpen(at: entry.date) } ?? false) }
                        .buttonStyle(.plain)
                }
                .onDelete { offsets in
                    for entry in offsets.map({ entries[$0] }) {
                        let id = entry.id
                        Task { await health.deleteMeal(id: id) }
                        context.delete(entry)
                    }
                    try? context.save()
                }
            }
        }
        .onAppear { goal = Preferences.goal }
        .photosPicker(isPresented: $showLibrary, selection: $photo, matching: .images)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { analyze(image) }
                photo = nil
            }
        }
        .fullScreenCover(isPresented: $showCamera, onDismiss: {
            // Wait for the camera to close, since only one sheet can be shown at a time.
            if let captured { analyze(captured) }
            captured = nil
        }) {
            CameraView { captured = $0 }.ignoresSafeArea()
        }
        .sheet(item: $draft) { MealEditor(draft: $0) }
    }

    private var diets: [Diet] { Diet.decode(storedDiets) }

    private var window: EatingWindow? {
        diets.contains(.fasting) ? EatingWindow(startMinute: fastingStart, hours: fastingHours) : nil
    }

    /// Now, or the same time of day on an earlier date.
    private var entryDate: Date {
        if Calendar.current.isDateInToday(day) { return .now }
        let time = Calendar.current.dateComponents([.hour, .minute], from: .now)
        return Calendar.current.date(bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: 0, of: day) ?? day
    }

    private func analyze(_ image: UIImage) {
        draft = MealDraft(date: entryDate, mode: .photo, photo: image.mealJPEG())
    }
}

private struct MealRow: View {
    let entry: FoodEntry
    let isOutsideWindow: Bool

    var body: some View {
        let macros = entry.macros
        let broken = Set(entry.items.flatMap { $0.flags ?? [] }.map(\.diet))
        let names = Diet.allCases.filter(broken.contains).map(\.title).joined(separator: ", ")
        HStack(spacing: 12) {
            if let photo = entry.photo, let image = UIImage(data: photo) {
                Image(uiImage: image).resizable().scaledToFill().frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name).font(.headline)
                Text("P \(Int(macros.protein.rounded()))  C \(Int(macros.carbs.rounded()))  F \(Int(macros.fat.rounded()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !names.isEmpty { Label("May not fit \(names)", systemImage: "exclamationmark.triangle").font(.caption) }
                if isOutsideWindow { Label("Outside your eating window", systemImage: "clock").font(.caption) }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(Int(macros.calories.rounded())) kcal")
                Text(entry.date.formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}

/// A meal being added or edited.
struct MealDraft: Identifiable {
    enum Mode { case photo, describe, edit }
    let id = UUID()
    var entry: FoodEntry?
    var date: Date
    var mode: Mode
    var photo: Data?
    var name = ""
    var note = ""
    var items: [FoodItem] = []

    init(date: Date, mode: Mode, photo: Data? = nil, items: [FoodItem] = []) {
        self.date = date
        self.mode = mode
        self.photo = photo
        self.items = items
    }

    init(entry: FoodEntry) {
        self.entry = entry
        date = entry.date
        mode = .edit
        photo = entry.photo
        name = entry.name
        note = entry.note
        items = entry.items
    }
}

struct MealEditor: View {
    @State var draft: MealDraft
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(HealthService.self) private var health
    @AppStorage("foodModel") private var model: FoodAIModel = .opus
    @State private var estimate: MealEstimate?
    @State private var request = ""
    @State private var task: Task<Void, Never>?
    @State private var isWorking = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                if let photo = draft.photo, let image = UIImage(data: photo) {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220).frame(maxWidth: .infinity)
                        .listRowInsets(EdgeInsets())
                        .accessibilityLabel("Photo of the meal")
                }
                if isWorking {
                    HStack { ProgressView(); Text("Estimating macros...") }
                }
                if let problem { Label(problem, systemImage: "exclamationmark.triangle") }
                if !draft.items.isEmpty { itemSections }
                aiSection
            }
            .navigationTitle(draft.entry == nil ? "Add meal" : "Edit meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(draft.items.isEmpty || isWorking)
                }
            }
            .task { if draft.mode == .photo && draft.items.isEmpty && !isWorking { run() } }
            .onDisappear { task?.cancel() }
        }
    }

    private var total: Macros { draft.items.reduce(Macros()) { $0 + $1.total } }

    @ViewBuilder private var itemSections: some View {
        Section {
            TextField("Meal name", text: $draft.name).font(.headline)
            DatePicker("Time", selection: $draft.date)
            HStack {
                StatTile(label: "Calories", value: "\(Int(total.calories.rounded()))", symbol: "flame")
                StatTile(label: "Protein", value: "\(Int(total.protein.rounded()))", unit: "g", symbol: "circle.fill")
                StatTile(label: "Carbs", value: "\(Int(total.carbs.rounded()))", unit: "g", symbol: "circle.fill")
                StatTile(label: "Fat", value: "\(Int(total.fat.rounded()))", unit: "g", symbol: "circle.fill")
            }
        } footer: {
            if let estimate {
                Text("\(estimate.confidence.rawValue.capitalized) confidence. \(estimate.assumptions)")
            }
        }
        ForEach($draft.items) { $item in
            Section {
                TextField("Food", text: $item.name).font(.headline)
                ForEach(item.flags ?? [], id: \.self) { flag in
                    Label("May not fit \(flag.diet.title): \(flag.reason)", systemImage: "exclamationmark.triangle").font(.subheadline)
                }
                TextField("Portion", text: $item.portion).foregroundStyle(.secondary)
                Stepper("Amount: \(NumberText.short(item.servings))x", value: $item.servings, in: 0.25...10, step: 0.25)
                macroField("Calories", $item.macros.calories)
                macroField("Protein (g)", $item.macros.protein)
                macroField("Carbs (g)", $item.macros.carbs)
                macroField("Fat (g)", $item.macros.fat)
                Button("Remove", role: .destructive) { draft.items.removeAll { $0.id == item.id } }
            }
        }
        Button("Add an item", systemImage: "plus") { draft.items.append(FoodItem()) }
    }

    private func macroField(_ label: String, _ value: Binding<Double>) -> some View {
        LabeledContent(label) {
            NumberField(placeholder: "0", value: value.optional).multilineTextAlignment(.trailing)
        }
    }

    private var aiSection: some View {
        Section {
            TextField(draft.items.isEmpty ? "What did you eat?" : "Tell the AI what to fix", text: $request, axis: .vertical)
            Button(draft.items.isEmpty ? "Estimate" : "Update the estimate", systemImage: "sparkles", action: run)
                .disabled(isWorking || (request.isEmpty && draft.photo == nil))
        } footer: {
            Text(draft.items.isEmpty
                 ? "For example: two scrambled eggs, a slice of sourdough with butter, black coffee."
                 : "For example: it was 2% milk, and I left half the rice.")
        }
    }

    private func run() {
        let ai = FoodAI(apiKey: KeyStore.load(), model: model, diets: Diet.selected)
        let named = draft.items.filter { !$0.name.isEmpty }
        let previous = named.isEmpty ? nil : MealEstimate(name: draft.name, items: named, confidence: .medium, assumptions: "")
        let note = [draft.note, request].filter { !$0.isEmpty }.joined(separator: ". ")
        isWorking = true
        problem = nil
        task = Task {
            defer { isWorking = false }
            do {
                let result = try await ai.estimate(photo: draft.photo, note: note, correcting: previous)
                guard !Task.isCancelled else { return }
                estimate = result
                draft.name = result.name
                draft.items = result.items
                draft.note = note
                request = ""
            } catch {
                if !Task.isCancelled { problem = error.localizedDescription }
            }
        }
    }

    private func save() {
        let name = draft.name.isEmpty ? (draft.items.first?.name ?? "") : draft.name
        let finalName = name.isEmpty ? "Meal" : name
        let id: UUID
        if let entry = draft.entry {
            id = entry.id
            entry.name = finalName
            entry.date = draft.date
            entry.note = draft.note
            entry.items = draft.items
        } else {
            id = UUID()
            context.insert(FoodEntry(id: id, date: draft.date, name: finalName, note: draft.note, photo: draft.photo, items: draft.items))
        }
        try? context.save()
        let (date, macros) = (draft.date, total)
        Task { await health.saveMeal(id: id, date: date, macros: macros) }
        dismiss()
    }
}

struct CameraView: UIViewControllerRepresentable {
    let onCapture: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraView
        init(_ parent: CameraView) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onCapture(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
