import SwiftUI

enum Theme {
    static let accent = dynamic(light: 0xD9480F, dark: 0xF0631E)
    static let protein = dynamic(light: 0x2A78D6, dark: 0x3987E5)
    static let carbs = dynamic(light: 0x1BAF7A, dark: 0x199E70)
    static let fat = dynamic(light: 0xEDA100, dark: 0xC98500)

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? color(dark) : color(light) })
    }

    private static func color(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

/// A number field that updates its value as you type.
struct NumberField: View {
    let placeholder: String
    @Binding var value: Double?
    var decimal = true
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(decimal ? .decimalPad : .numberPad)
            .focused($focused)
            .monospacedDigit()
            .onAppear { text = value.map(NumberText.short) ?? "" }
            .onChange(of: text) { _, new in
                if focused { value = NumberText.parse(new) }
            }
            .onChange(of: value) { _, new in
                // While typing, "62." must not be rewritten to "62". Outside changes still show.
                if focused, abs((NumberText.parse(text) ?? 0) - (new ?? 0)) < 0.01 { return }
                text = new.map(NumberText.short) ?? ""
            }
            .onChange(of: focused) { _, isFocused in
                if !isFocused { text = value.map(NumberText.short) ?? "" }
            }
    }
}

extension Binding where Value == Double {
    /// For fields where empty means zero.
    var optional: Binding<Double?> {
        Binding<Double?>(get: { wrappedValue == 0 ? nil : wrappedValue }, set: { wrappedValue = $0 ?? 0 })
    }
}

struct Card<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title { Text(title).font(.headline) }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct StatTile: View {
    let label: String
    let value: String
    var unit = ""
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(label, systemImage: symbol)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.title3.weight(.semibold))
                Text(unit).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// One macro against its goal. The number is always written out, so color is never the only cue.
struct MacroMeter: View {
    let label: String
    let value: Double
    let goal: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(.subheadline)
                Spacer()
                Text("\(Int(value.rounded())) / \(Int(goal)) g")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            GeometryReader { space in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.18))
                    Capsule().fill(color).frame(width: space.size.width * min(1, goal > 0 ? value / goal : 0))
                }
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .combine)
    }
}

struct MacroSummary: View {
    let macros: Macros
    let goal: MacroGoal

    var body: some View {
        let left = goal.calories - macros.calories
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(Int(macros.calories.rounded()))").font(.system(size: 40, weight: .bold))
                Text("of \(Int(goal.calories)) kcal").foregroundStyle(.secondary)
                Spacer()
                Text(left >= 0 ? "\(Int(left.rounded())) left" : "\(Int(-left.rounded())) over")
                    .font(.subheadline.weight(.medium))
            }
            MacroMeter(label: "Protein", value: macros.protein, goal: goal.protein, color: Theme.protein)
            MacroMeter(label: "Carbs", value: macros.carbs, goal: goal.carbs, color: Theme.carbs)
            MacroMeter(label: "Fat", value: macros.fat, goal: goal.fat, color: Theme.fat)
        }
    }
}

/// The strip above the tab bar while a workout is running.
struct WorkoutBar: ViewModifier {
    @Environment(WorkoutStore.self) private var store
    let open: () -> Void

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom) {
            if let live = store.live {
                Button(action: open) {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(live.name).font(.subheadline.weight(.semibold))
                            Text(live.startedAt, style: .timer).font(.caption).monospacedDigit()
                        }
                        Spacer()
                        if let bpm = store.heartRate { Label("\(Int(bpm))", systemImage: "heart.fill").font(.subheadline) }
                        Image(systemName: "chevron.up")
                    }
                    .padding(12)
                    .foregroundStyle(.white)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal)
                    .padding(.bottom, 6)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

extension View {
    func workoutBar(open: @escaping () -> Void) -> some View { modifier(WorkoutBar(open: open)) }
}

extension TimeInterval {
    var shortDuration: String {
        let minutes = Int((self / 60).rounded())
        return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
    }
}

extension LiveSet {
    func text(mode: TrackingMode, unit: WeightUnit) -> String {
        let count = reps ?? 0
        let load = (weightKg ?? 0) > 0 ? "\(unit.text(weightKg)) \(unit.rawValue)" : nil
        switch mode {
        case .weightReps: return "\(unit.text(weightKg ?? 0)) \(unit.rawValue) x \(count)"
        case .bodyweight: return load.map { "+\($0) x \(count)" } ?? "\(count) reps"
        case .timed: return [NumberText.clock(Double(count)), load].compactMap { $0 }.joined(separator: ", ")
        }
    }
}
