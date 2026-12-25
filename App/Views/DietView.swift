import SwiftUI

struct DietView: View {
    @AppStorage(Diet.storageKey) private var stored = ""
    @AppStorage("fastingStart") private var startMinute = 12 * 60
    @AppStorage("fastingHours") private var hours = 8
    @State private var goal = Preferences.goal

    var body: some View {
        let diets = Diet.decode(stored)
        let suggested = Diet.adjust(goal, for: diets)
        List {
            if suggested != goal {
                Section("Suggested goals") {
                    Text("Your carb goal of \(Int(goal.carbs)) g is above what this diet allows.")
                    Button("Change to \(Int(suggested.carbs)) g carbs and \(Int(suggested.fat)) g fat") {
                        Preferences.goal = suggested
                        goal = suggested
                    }
                }
            }
            if diets.contains(.fasting) {
                Section("Eating window") {
                    DatePicker("Starts", selection: start, displayedComponents: .hourAndMinute)
                    Picker("Length", selection: $hours) {
                        ForEach([4, 6, 8, 10, 12], id: \.self) { Text("\($0) hours (\(24 - $0):\($0))").tag($0) }
                    }
                }
            }
            Section {
                ForEach(Diet.allCases) { diet in
                    row(diet, isOn: diets.contains(diet))
                }
            } header: {
                Text("Choose one or more")
            } footer: {
                Text("Forge flags foods in AI estimates that may not fit. These are best guesses: a photo can't show hidden ingredients or cross-contamination, so never rely on them for celiac disease or an allergy. Talk to a doctor before a restrictive diet or fasting if you are pregnant, take diabetes medication, have a health condition, or have had an eating disorder.")
            }
        }
        .navigationTitle("Diet")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { goal = Preferences.goal }
    }

    private func row(_ diet: Diet, isOn: Bool) -> some View {
        Button {
            stored = Diet.encode(Diet.toggling(diet, in: Diet.decode(stored)))
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isOn ? Theme.accent : Color.secondary)
                VStack(alignment: .leading, spacing: 6) {
                    Text(diet.title).font(.headline)
                    detail("Focus", diet.focus)
                    detail("Best for", diet.bestFor)
                    detail("Keep in mind", diet.caveat)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }

    private func detail(_ label: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(text).font(.subheadline)
        }
    }

    private var start: Binding<Date> {
        Binding(get: {
            Calendar.current.date(bySettingHour: startMinute / 60, minute: startMinute % 60, second: 0, of: .now) ?? .now
        }, set: { date in
            let time = Calendar.current.dateComponents([.hour, .minute], from: date)
            startMinute = (time.hour ?? 12) * 60 + (time.minute ?? 0)
        })
    }
}

/// Shows whether the eating window is open and how long is left.
struct FastingStatus: View {
    let window: EatingWindow

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            switch window.status(at: timeline.date) {
            case .eating(let end): line("Eating window open", "Closes", end, timeline.date, "fork.knife")
            case .fasting(let end): line("Fasting", "Eat", end, timeline.date, "moon.zzz")
            }
        }
    }

    private func line(_ title: String, _ verb: String, _ end: Date, _ now: Date, _ symbol: String) -> some View {
        Label {
            VStack(alignment: .leading) {
                Text(title).font(.headline)
                Text("\(verb) at \(end.formatted(date: .omitted, time: .shortened)), \(end.timeIntervalSince(now).shortDuration) left")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } icon: { Image(systemName: symbol).foregroundStyle(Theme.accent) }
    }
}
