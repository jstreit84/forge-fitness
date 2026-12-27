import SwiftUI

/// One frame of an exercise animation.
private struct FigureCanvas: View {
    let motion: ExerciseMotion
    let shapes: [ExerciseMotion.Shape]

    var body: some View {
        Canvas { context, size in
            let box = motion.bounds
            let scale = min(size.width / max(box.width + 12, 120), size.height / max(box.height + 12, 120))
            func place(_ p: CGPoint) -> CGPoint {
                CGPoint(x: size.width / 2 + (p.x - box.midX) * scale, y: size.height / 2 - (p.y - box.midY) * scale)
            }
            if motion.showsFloor {
                let y = place(CGPoint(x: 0, y: -1.5)).y
                context.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) },
                               with: .color(.secondary.opacity(0.4)), lineWidth: 1)
            }
            for shape in shapes {
                switch shape {
                case .line(let ink, let width, let points):
                    let path = Path { $0.addLines(points.map(place)) }
                    context.stroke(path, with: .color(color(ink)), style: StrokeStyle(lineWidth: width * scale, lineCap: .round, lineJoin: .round))
                case .disc(let ink, let radius, let center):
                    context.fill(circle(place(center), radius * scale), with: .color(color(ink)))
                case .ring(let ink, let radius, let center):
                    context.stroke(circle(place(center), radius * scale), with: .color(color(ink)), lineWidth: max(1.5, 4 * scale))
                case .curve(let ink, let width, let start, let control, let end):
                    let path = Path { $0.move(to: place(start)); $0.addQuadCurve(to: place(end), control: place(control)) }
                    context.stroke(path, with: .color(color(ink)), style: StrokeStyle(lineWidth: width * scale, lineCap: .round))
                }
            }
        }
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
    }

    private func color(_ ink: ExerciseMotion.Ink) -> Color {
        switch ink {
        case .near: return Color(uiColor: .label)
        case .far: return Color(uiColor: .systemGray)
        case .gear, .band: return Theme.accent
        case .cable, .frame: return Color(uiColor: .systemGray2)
        case .pad: return Color(uiColor: .systemGray3)
        }
    }
}

/// Plays the exercise on repeat. Tap to pause. With Reduce Motion on, it shows the start and the end side by side.
struct ExerciseAnimation: View {
    let info: ExerciseInfo
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPaused = false
    /// Seconds played before the last pause.
    @State private var played = 0.0
    @State private var startedAt = Date.now

    var body: some View {
        if let motion = ExerciseMotion.of(info.name) {
            VStack(spacing: 8) {
                Group {
                    if motion.isStill {
                        FigureCanvas(motion: motion, shapes: motion.shapes(fraction: 0))
                    } else if reduceMotion {
                        HStack {
                            ForEach([0.0, 1.0], id: \.self) { end in
                                VStack {
                                    FigureCanvas(motion: motion, shapes: motion.shapes(fraction: end))
                                    Text(end == 0 ? "Start" : "End").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    } else {
                        TimelineView(.animation(minimumInterval: 1 / 30, paused: isPaused)) { timeline in
                            let time = isPaused ? played : played + max(0, timeline.date.timeIntervalSince(startedAt))
                            FigureCanvas(motion: motion, shapes: motion.shapes(at: time))
                        }
                        .contentShape(Rectangle())
                        .onTapGesture(perform: togglePause)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint(isPaused ? "Plays the animation" : "Pauses the animation")
                    }
                }
                .frame(height: 230)
                Text(caption(motion)).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Animation of \(info.name). The steps are written below.")
        }
    }

    private func caption(_ motion: ExerciseMotion) -> String {
        if motion.isStill { return "\(motion.viewLabel). Hold this position." }
        if reduceMotion { return motion.viewLabel }
        return "\(motion.viewLabel). Tap to \(isPaused ? "play" : "pause")."
    }

    private func togglePause() {
        if isPaused { startedAt = .now } else { played += Date.now.timeIntervalSince(startedAt) }
        isPaused.toggle()
    }
}

/// A small still picture for lists.
struct ExerciseThumbnail: View {
    let info: ExerciseInfo

    var body: some View {
        if let motion = ExerciseMotion.of(info.name) {
            FigureCanvas(motion: motion, shapes: motion.shapes(fraction: 0.75))
                .frame(width: 56, height: 56)
                .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
        }
    }
}
