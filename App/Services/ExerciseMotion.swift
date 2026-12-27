import Foundation

/// An animated figure doing one exercise. Turns the poses in `ExerciseMotionData` into shapes to draw.
///
/// Each line of the data is `name | view | poses | props`. Poses are separated by `;`, and a pose only lists what changed
/// from the one before. Lines starting with `@` are shared movements: an exercise that names one can change its values
/// and add props. Units are roughly centimeters, y is up, the floor is at 0, and the figure faces right in side views.
///
/// Pose values: `p` hip, `t` lean from upright in degrees, `c` extra bend in the upper back, `g` shoulder lift.
/// Arms use `h` (hand position, with `e` pointing where the elbow goes) or `u` and `r` (upper arm and forearm angles from
/// straight down). Legs use `f` and `k`, or `q` and `s`, the same way. `o` is the foot's angle. A `2` means the far limb, or
/// the figure's right side in front views. `m`, `w`, `z` and `y` shorten arms, thighs, shins and torso that point at the viewer.
struct ExerciseMotion {
    enum Ink { case near, far, gear, band, cable, frame, pad }

    enum Shape {
        case line(Ink, width: Double, [CGPoint])
        case disc(Ink, radius: Double, CGPoint)
        case ring(Ink, radius: Double, CGPoint)
        /// A curve through a control point.
        case curve(Ink, width: Double, CGPoint, CGPoint, CGPoint)
    }

    typealias Pose = [String: [Double]]

    let view: String
    let poses: [Pose]
    fileprivate let props: [(kind: String, at: [Double])]
    /// Everything the animation ever covers, so it never jumps or gets cut off.
    private(set) var bounds = CGRect.zero

    static func of(_ name: String) -> ExerciseMotion? { all[name] }

    var isStill: Bool { poses.count == 1 }
    var showsFloor: Bool { view != "above" }
    var viewLabel: String {
        switch view {
        case "front", "front2": return "Seen from the front"
        case "above": return "Seen from above"
        default: return "Seen from the side"
        }
    }

    // MARK: Timing

    /// The pose at a moment, in seconds. Reps pause briefly at each end; pedaling keeps going round.
    func shapes(at time: Double) -> [Shape] {
        guard poses.count > 1 else { return shapes(poses[0]) }
        if view == "loop" {
            let position = time / 0.4
            let i = Int(position.rounded(.down))
            return shapes(Self.mix(poses[i % poses.count], poses[(i + 1) % poses.count], position - Double(i)))
        }
        let move = 1.2, hold = 0.35
        let phase = time.truncatingRemainder(dividingBy: 2 * (move + hold))
        let x: Double
        if phase < hold { x = 0 } else if phase < hold + move { x = (phase - hold) / move } else if phase < 2 * hold + move { x = 1 } else {
            x = 1 - (phase - 2 * hold - move) / move
        }
        return shapes(fraction: x * x * (3 - 2 * x))
    }

    /// 0 is the start of the movement and 1 is the end.
    func shapes(fraction: Double) -> [Shape] {
        shapes(poses.count == 1 ? poses[0] : Self.mix(poses[0], poses[1], fraction))
    }

    private static func mix(_ a: Pose, _ b: Pose, _ x: Double) -> Pose {
        var result = Pose()
        for key in Set(a.keys).union(b.keys) {
            // A far limb that isn't listed follows the near one.
            let near = key.hasSuffix("2") ? String(key.dropLast()) : key
            guard let from = a[key] ?? a[near] ?? b[key], let to = b[key] ?? b[near] ?? a[key], from.count == to.count else { continue }
            result[key] = zip(from, to).map { $0 + ($1 - $0) * x }
        }
        return result
    }

    // MARK: Body

    private struct Limb {
        var start = CGPoint.zero, middle = CGPoint.zero, end = CGPoint.zero
    }

    private struct Body {
        var hip = CGPoint.zero, middle = CGPoint.zero, neck = CGPoint.zero, head = CGPoint.zero
        var arms = [Limb(), Limb()], legs = [Limb(), Limb()], toes = [CGPoint.zero, CGPoint.zero]
        var lean = 0.0, ropeHeight = 0.0
    }

    private var isFront: Bool { view == "front" || view == "above" }

    private func body(_ pose: Pose) -> Body {
        func value(_ key: String, _ fallback: Double) -> Double { pose[key]?.first ?? fallback }
        func up(_ degrees: Double) -> CGPoint { CGPoint(x: sin(degrees * .pi / 180), y: cos(degrees * .pi / 180)) }
        func down(_ degrees: Double) -> CGPoint { CGPoint(x: sin(degrees * .pi / 180), y: -cos(degrees * .pi / 180)) }

        var body = Body()
        let lean = value("t", 0), upper = lean + value("c", 0), short = value("y", 1)
        body.lean = lean
        body.ropeHeight = value("j", 0)
        body.hip = Self.point(pose["p"] ?? [0, 88])
        body.middle = body.hip + up(lean) * (25 * short)
        body.neck = body.middle + up(upper) * (25 * short)
        body.head = body.neck + up(upper) * (short < 1 ? 17 * short + 5 : 17)
        let shoulder = CGPoint(x: body.neck.x, y: body.neck.y + value("g", 0))
        let armScale = value("m", 1)

        for side in 0...1 {
            let out: Double = side == 0 ? 1 : -1
            /// The value for this side, and whether it is a mirror image of the other one.
            func get(_ key: String) -> (value: [Double], mirrored: Bool)? {
                if side == 1, let own = pose[key + "2"] { return (own, false) }
                return pose[key].map { ($0, isFront && side == 1) }
            }
            func spot(_ key: String, _ fallback: [Double]) -> CGPoint {
                let (v, mirrored) = get(key) ?? (fallback, isFront && side == 1)
                return CGPoint(x: mirrored ? -v[0] : v[0], y: v[1])
            }
            func swing(_ key: String, _ length: Double) -> CGPoint {
                let v = down(get(key)?.value[0] ?? 0) * length
                return CGPoint(x: isFront ? v.x * out : v.x, y: v.y)
            }

            let joint = CGPoint(x: shoulder.x + (isFront ? 18 * out : 0), y: shoulder.y)
            if get("h") != nil {
                body.arms[side] = Self.reach(from: joint, to: spot("h", [0, 0]), 29 * armScale, 27 * armScale,
                                             toward: spot("e", isFront ? [1, -0.5] : [-1, -1]))
            } else {
                let elbow = joint + swing("u", 29 * armScale)
                body.arms[side] = Limb(start: joint, middle: elbow, end: elbow + swing("r", 27 * armScale))
            }

            let hip = CGPoint(x: body.hip.x + (isFront ? 10 * out : 0), y: body.hip.y)
            let thigh = value("w", 42), shin = value("z", 42)
            if get("q") != nil {
                let knee = hip + swing("q", thigh)
                body.legs[side] = Limb(start: hip, middle: knee, end: knee + swing("s", shin))
            } else {
                body.legs[side] = Self.reach(from: hip, to: spot("f", [0, 4]), thigh, shin, toward: spot("k", isFront ? [1, 0.3] : [1, 1]))
            }
            let ankle = body.legs[side].end
            let foot = (get("o")?.value[0] ?? 0) * .pi / 180
            body.toes[side] = isFront ? CGPoint(x: ankle.x + 4 * out, y: ankle.y - 5)
                : CGPoint(x: ankle.x + 14 * cos(foot), y: ankle.y + 14 * sin(foot))
        }
        return body
    }

    /// Bends a two-part limb so its end lands on `target`, or as near as it can get.
    private static func reach(from start: CGPoint, to target: CGPoint, _ first: Double, _ second: Double, toward hint: CGPoint) -> Limb {
        let gap = target - start
        let distance = max(0.01, hypot(gap.x, gap.y))
        let direction = gap * (1 / distance)
        let length = max(abs(first - second) + 0.01, min(distance, first + second - 0.01))
        let along = (first * first - second * second + length * length) / (2 * length)
        let across = max(0, first * first - along * along).squareRoot()
        let normal = CGPoint(x: -direction.y, y: direction.x)
        let side: Double = normal.x * hint.x + normal.y * hint.y >= 0 ? 1 : -1
        return Limb(start: start, middle: start + direction * along + normal * (across * side), end: start + direction * length)
    }

    private static func point(_ v: [Double]) -> CGPoint { CGPoint(x: v[0], y: v[1]) }

    // MARK: Drawing

    private func shapes(_ pose: Pose) -> [Shape] {
        let body = self.body(pose)
        let hands = body.arms.map(\.end), ankles = body.legs.map(\.end), knees = body.legs.map(\.middle)
        let armsDiffer = isFront || abs(hands[0].x - hands[1].x) + abs(hands[0].y - hands[1].y) > 0.5
        let betweenHands = (hands[0] + hands[1]) * 0.5
        var shapes: [Shape] = [], onTop: [Shape] = []
        func line(_ ink: Ink, _ width: Double, _ points: CGPoint...) { shapes.append(.line(ink, width: width, points)) }
        func disc(_ ink: Ink, _ radius: Double, _ center: CGPoint) { shapes.append(.disc(ink, radius: radius, center)) }
        func mirrored(_ p: CGPoint) -> CGPoint { isFront ? CGPoint(x: -p.x, y: p.y) : p }

        // Things the figure stands on, leans on or pulls against go behind it.
        for (kind, at) in props {
            let a = at.count >= 2 ? CGPoint(x: at[0], y: at[1]) : .zero
            let b = at.count >= 4 ? CGPoint(x: at[2], y: at[3]) : .zero
            switch kind {
            case "pad": line(.pad, 9, a, b)
            case "behind": line(.pad, 24, a, b)
            case "post": line(.frame, 4, a, b)
            case "bench":
                for x in [at[0] + 8, at[1] - 8] { line(.frame, 4, CGPoint(x: x, y: at[2]), CGPoint(x: x, y: 0)) }
                line(.pad, 9, CGPoint(x: at[0], y: at[2]), CGPoint(x: at[1], y: at[2]))
            case "step": line(.pad, at[2], CGPoint(x: at[0] + at[2] / 2, y: at[2] / 2), CGPoint(x: at[1] - at[2] / 2, y: at[2] / 2))
            case "wall": line(.frame, 5, CGPoint(x: at[0], y: 0), CGPoint(x: at[0], y: 170))
            case "ring": shapes.append(.ring(.frame, radius: at[2], a))
            case "dot": disc(.frame, 4, a)
            case "back":
                let angle = body.lean * .pi / 180
                let offset = CGPoint(x: -cos(angle) * 12, y: sin(angle) * 12)
                line(.pad, 9, body.hip + offset, body.neck + offset)
            case "cable", "band":
                let ink: Ink = kind == "cable" ? .cable : .band
                line(ink, kind == "cable" ? 1.8 : 3, a, hands[0])
                if armsDiffer { line(ink, kind == "cable" ? 1.8 : 3, mirrored(a), hands[1]) }
                if kind == "cable" {
                    disc(.frame, 5, a)
                    if isFront { disc(.frame, 5, mirrored(a)) }
                }
            case "cable1": line(.cable, 1.8, a, hands[0]); disc(.frame, 5, a)
            case "cablec": line(.cable, 1.8, a, betweenHands); disc(.frame, 5, a)
            case "arm":
                line(.frame, 4, a, hands[0])
                if isFront { line(.frame, 4, mirrored(a), hands[1]) }
            case "arm2": line(.frame, 4, a, hands[1])
            case "shoulder":
                line(.frame, 4, a, body.neck + CGPoint(x: -4, y: 8))
                onTop.append(.disc(.pad, radius: 7, body.neck + CGPoint(x: -2, y: 7)))
            case "bback":
                let bar = body.neck + CGPoint(x: -7, y: 4)
                shapes.append(.ring(.gear, radius: 19, bar))
                onTop.append(.disc(.gear, radius: 4, bar))
            case "sled":
                let plate = body.toes[0] + CGPoint(x: 2.8, y: 2.8), along = CGPoint(x: -0.7071, y: 0.7071)
                line(.pad, 6, plate + along * 12, plate + along * -26)
            case "ped": for ankle in ankles { line(.frame, 4, ankle + CGPoint(x: -8, y: -7), ankle + CGPoint(x: 18, y: -7)) }
            case "jrope": onTop.append(.curve(.band, width: 2.5, hands[1], CGPoint(x: 0, y: 2 * body.ropeHeight - hands[0].y), hands[0]))
            default: break
            }
        }

        func arm(_ side: Int, _ ink: Ink) { line(ink, 9, body.arms[side].start, body.arms[side].middle, body.arms[side].end) }
        func leg(_ side: Int, _ ink: Ink) {
            line(ink, 11, body.legs[side].start, body.legs[side].middle, body.legs[side].end)
            line(ink, 8, ankles[side], body.toes[side])
        }
        if isFront {
            leg(1, .near); leg(0, .near)
            line(.near, 19, body.hip, body.middle, body.neck + CGPoint(x: 0, y: -6))
            line(.near, 11, body.arms[1].start, body.arms[0].start)
            disc(.near, 10, body.head)
            arm(1, .near); arm(0, .near)
        } else {
            arm(1, .far); leg(1, .far); leg(0, .near)
            line(.near, 17, body.hip, body.middle, body.neck)
            disc(.near, 10, body.head)
            arm(0, .near)
        }

        // Whatever is held or worn goes in front.
        func dumbbell(_ c: CGPoint) {
            line(.gear, 3.5, c + CGPoint(x: -9, y: 0), c + CGPoint(x: 9, y: 0))
            for x in [-9.0, 9.0] { line(.gear, 7, c + CGPoint(x: x, y: -4), c + CGPoint(x: x, y: 4)) }
        }
        let held = armsDiffer ? hands : [hands[0]]
        for (kind, _) in props {
            switch kind {
            case "db": for hand in held { if isFront { dumbbell(hand) } else { disc(.gear, 8, hand) } }
            case "dh": held.forEach(dumbbell)
            case "db1": if isFront { dumbbell(betweenHands) } else { disc(.gear, 9, hands[0]) }
            case "dh1": dumbbell(hands[0])
            case "bb", "bbs":
                if isFront {
                    let y = betweenHands.y
                    line(.gear, 3.5, CGPoint(x: -66, y: y), CGPoint(x: 66, y: y))
                    for x in [-56.0, 56.0] { line(.gear, 7, CGPoint(x: x, y: y - 15), CGPoint(x: x, y: y + 15)) }
                } else {
                    shapes.append(.ring(.gear, radius: kind == "bb" ? 19 : 12, hands[0]))
                    disc(.gear, 4, hands[0])
                }
            case "bar": line(.gear, 4, hands[1] + CGPoint(x: -10, y: 0), hands[0] + CGPoint(x: 10, y: 0))
            case "grip", "bbar": held.forEach { disc(.gear, 4.5, $0) }
            case "grip1": disc(.gear, 4.5, hands[0])
            case "kb":
                let forearm = hands[0] - body.arms[0].middle
                let direction = forearm * (1 / max(0.01, hypot(forearm.x, forearm.y)))
                line(.gear, 4, hands[0], hands[0] + direction * 8)
                disc(.gear, 9, hands[0] + direction * 14)
            case "bhip":
                shapes.append(.ring(.gear, radius: 17, body.hip + CGPoint(x: 0, y: 10)))
                disc(.gear, 4, body.hip + CGPoint(x: 0, y: 10))
            case "rollp": disc(.gear, 7, body.hip + CGPoint(x: 0, y: 12))
            case "roll": disc(.gear, 6.5, ankles[0])
            case "rollk":
                if isFront {
                    disc(.gear, 6.5, knees[0] + CGPoint(x: 9, y: 0)); disc(.gear, 6.5, knees[1] + CGPoint(x: -9, y: 0))
                } else { disc(.gear, 6.5, knees[0] + CGPoint(x: -6, y: 9)) }
            case "wheel": shapes.append(.ring(.gear, radius: 12, hands[0]))
            case "bandf":
                line(.band, 3, ankles[0], hands[0])
                if armsDiffer { line(.band, 3, ankles[1], hands[1]) }
            case "bandf1": line(.band, 3, ankles[0], hands[0])
            case "bandh": line(.band, 3, hands[1], hands[0])
            default: break
            }
        }
        return shapes + onTop
    }

    private func measured() -> CGRect {
        var box = CGRect.null
        func include(_ p: CGPoint, _ r: Double) { box = box.union(CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)) }
        let samples = poses.count == 1 ? [poses[0]] : [0, 0.25, 0.5, 0.75, 1].map { Self.mix(poses[0], poses[1], $0) } + poses
        for shape in samples.flatMap({ shapes($0) }) {
            switch shape {
            case .line(_, let width, let points): points.forEach { include($0, width / 2) }
            case .disc(_, let r, let c): include(c, r)
            case .ring(_, let r, let c): include(c, r + 2)
            case .curve(_, let width, let a, let control, let b):
                include(a, width); include(b, width)
                include(CGPoint(x: (a.x + b.x) / 4 + control.x / 2, y: (a.y + b.y) / 4 + control.y / 2), width)
            }
        }
        // Leaves room for the floor line.
        if showsFloor { include(CGPoint(x: box.midX, y: 0), 3) }
        return box
    }

    // MARK: Reading the data

    private static let all: [String: ExerciseMotion] = {
        var shared: [String: ExerciseMotion] = [:], result: [String: ExerciseMotion] = [:]
        for row in ExerciseMotionData.text.split(separator: "\n") {
            let parts = row.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 4 else { continue }
            let props = tokens(parts[3])
            var motion: ExerciseMotion
            if parts[1].hasPrefix("@") {
                guard let base = shared[parts[1]] else { continue }
                let changes = readPoses(parts[2])
                let poses = (0..<max(base.poses.count, changes.count)).map { i in
                    base.poses[min(i, base.poses.count - 1)].merging(changes[min(i, changes.count - 1)]) { $1 }
                }
                motion = ExerciseMotion(view: base.view, poses: poses, props: base.props + props)
            } else {
                motion = ExerciseMotion(view: parts[1], poses: readPoses(parts[2]), props: props)
            }
            if parts[0].hasPrefix("@") { shared[parts[0]] = motion } else {
                motion.bounds = motion.measured()
                result[parts[0]] = motion
            }
        }
        return result
    }()

    private init(view: String, poses: [Pose], props: [(kind: String, at: [Double])]) {
        self.view = view
        self.poses = poses
        self.props = props
    }

    private static func tokens(_ text: String) -> [(kind: String, at: [Double])] {
        text.split(separator: " ").map { token in
            let parts = token.split(separator: "=", maxSplits: 1)
            return (String(parts[0]), parts.count > 1 ? parts[1].split(separator: ",").compactMap { Double($0) } : [])
        }
    }

    private static func readPoses(_ text: String) -> [Pose] {
        var current = Pose()
        return text.split(separator: ";", omittingEmptySubsequences: false).map { part in
            for (key, value) in tokens(String(part)) { current[key] = value }
            return current
        }
    }
}

private func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
private func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
private func * (a: CGPoint, s: Double) -> CGPoint { CGPoint(x: a.x * s, y: a.y * s) }
