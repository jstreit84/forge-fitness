import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import Forge

final class WorkoutMathTests: XCTestCase {
    func testOneRepMax() {
        XCTAssertEqual(WorkoutMath.oneRepMax(weightKg: 100, reps: 1), 100)
        XCTAssertEqual(WorkoutMath.oneRepMax(weightKg: 100, reps: 6)!, 120, accuracy: 0.001)
        XCTAssertNil(WorkoutMath.oneRepMax(weightKg: 100, reps: 20))
        XCTAssertNil(WorkoutMath.oneRepMax(weightKg: 0, reps: 5))
    }

    func testPlates() {
        let lb: [Double] = [45, 35, 25, 10, 5, 2.5]
        XCTAssertEqual(WorkoutMath.plates(target: 225, bar: 45, available: lb), .init(perSide: [45, 45], missing: 0))
        XCTAssertEqual(WorkoutMath.plates(target: 137, bar: 45, available: lb), .init(perSide: [45], missing: 2))
        XCTAssertEqual(WorkoutMath.plates(target: 40, bar: 45, available: lb), .init(perSide: [], missing: 0))
    }

    func testPoundsSurviveConversion() {
        for value in stride(from: 2.5, through: 1000, by: 2.5) {
            XCTAssertEqual(WeightUnit.lb.text(WeightUnit.lb.toKg(value)), NumberText.short(value))
        }
    }

    func testOverlappingSleepCountsOnce() {
        let t = Date(timeIntervalSince1970: 0)
        let intervals = [DateInterval(start: t, duration: 100), DateInterval(start: t + 50, duration: 100), DateInterval(start: t + 200, duration: 10)]
        XCTAssertEqual(WorkoutMath.coveredTime(intervals), 160)
    }

    func testRecordsIgnoreWarmupsAndFirstAttempts() {
        let bench = ExerciseLibrary.byName["Bench Press (Barbell)"]!
        func exercise(_ info: ExerciseInfo, _ kg: Double, _ kind: SetKind = .normal) -> LiveExercise {
            LiveExercise(info: info, sets: [LiveSet(kind: kind, weightKg: kg, reps: 5, isDone: true)])
        }
        XCTAssertTrue(WorkoutMath.records(in: [exercise(bench, 100)], history: []).isEmpty)
        XCTAssertTrue(WorkoutMath.records(in: [exercise(bench, 100, .warmup)], history: [exercise(bench, 90)]).isEmpty)
        XCTAssertEqual(WorkoutMath.records(in: [exercise(bench, 100)], history: [exercise(bench, 90)]).count, 3)
    }
}

final class LiveWorkoutTests: XCTestCase {
    private let info = ExerciseInfo(name: "Row", muscle: .back)

    func testTickingFillsFromPreviousAndStartsRest() {
        var workout = LiveWorkout(exercises: [LiveExercise(info: info, restSeconds: 90, sets: [LiveSet(previousWeightKg: 60, previousReps: 8)])])
        let now = Date.now
        workout.toggleSet(workout.exercises[0].sets[0].id, at: now)
        XCTAssertEqual(workout.volumeKg, 480)
        XCTAssertEqual(workout.restEndsAt, now.addingTimeInterval(90))
        XCTAssertNil(workout.nextSet)
    }

    func testSupersetRestsOnlyAfterTheLastExercise() {
        let set = LiveSet(weightKg: 20, reps: 10)
        var workout = LiveWorkout(exercises: [
            LiveExercise(info: info, superset: 1, sets: [set]),
            LiveExercise(info: info, superset: 1, sets: [LiveSet(weightKg: 20, reps: 10)]),
        ])
        workout.toggleSet(workout.exercises[0].sets[0].id)
        XCTAssertNil(workout.restEndsAt)
        workout.toggleSet(workout.exercises[1].sets[0].id)
        XCTAssertNotNil(workout.restEndsAt)
    }

    func testFinishingDropsUndoneSets() {
        var workout = LiveWorkout(exercises: [
            LiveExercise(info: info, sets: [LiveSet(weightKg: 20, reps: 10), LiveSet(weightKg: 20, reps: 10)]),
            LiveExercise(info: info),
        ])
        workout.toggleSet(workout.exercises[0].sets[0].id)
        let done = workout.finished(at: .now)
        XCTAssertEqual(done.exercises.count, 1)
        XCTAssertEqual(done.exercises[0].sets.count, 1)
    }

    func testSyncMessageRoundTrip() throws {
        let workout = LiveWorkout(exercises: [LiveExercise(info: info)])
        let data = try JSONEncoder().encode(SyncMessage.live(workout))
        guard case .live(let copy) = try JSONDecoder().decode(SyncMessage.self, from: data) else { return XCTFail() }
        XCTAssertEqual(copy, workout)
    }
}

final class HevyCSVTests: XCTestCase {
    func testImport() throws {
        let csv = #"""
        "title","start_time","end_time","description","exercise_title","superset_id","exercise_notes","set_index","set_type","weight_lbs","reps","distance_miles","duration_seconds","rpe"
        "Push, heavy","28 Mar 2024, 17:29","28 Mar 2024, 18:29","","Bench Press (Barbell)",,"felt ""good""",0,"warmup",135,10,,,
        "Push, heavy","28 Mar 2024, 17:29","28 Mar 2024, 18:29","","Bench Press (Barbell)",,"",1,"normal",225,5,,,8.5
        "Push, heavy","28 Mar 2024, 17:29","28 Mar 2024, 18:29","","Plank",,"",0,"normal",,,,60,
        """#
        for text in [csv, csv.replacingOccurrences(of: "\n", with: "\r\n")] {
            let workouts = try HevyCSV.importWorkouts(text, known: ExerciseLibrary.byName)
            XCTAssertEqual(workouts.count, 1)
            XCTAssertEqual(workouts[0].name, "Push, heavy")
            XCTAssertEqual(workouts[0].exercises.map(\.sets.count), [2, 1])
            XCTAssertEqual(workouts[0].exercises[0].notes, "felt \"good\"")
            XCTAssertEqual(workouts[0].exercises[0].sets[1].weightKg!, 102.058, accuracy: 0.01)
            XCTAssertEqual(workouts[0].exercises[0].sets[1].rpe, 8.5)
            XCTAssertEqual(workouts[0].exercises[1].sets[0].reps, 60)
        }
    }

    func testRejectsOtherFiles() {
        XCTAssertThrowsError(try HevyCSV.importWorkouts("a,b\n1,2", known: [:]))
    }
}

final class FoodAITests: XCTestCase {
    private func reply(_ stop: String, _ text: String) throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "stop_reason": stop, "content": [["type": "thinking", "thinking": ""], ["type": "text", "text": text]],
        ] as [String: Any])
    }

    func testParsesEstimate() throws {
        let json = #"{"is_food":true,"meal_name":"Eggs","items":[{"name":"Egg","portion":"2 large","calories":143,"protein_g":12.6,"carbs_g":0.7,"fat_g":9.5,"fiber_g":0}],"confidence":"high","assumptions":"Size."}"#
        let meal = try FoodAI.parse(try reply("end_turn", json), status: 200)
        XCTAssertEqual(meal.items.first?.macros.protein, 12.6)
        XCTAssertEqual(meal.confidence, .high)
    }

    func testFailuresAreReported() throws {
        XCTAssertThrowsError(try FoodAI.parse(Data(), status: 401))
        XCTAssertThrowsError(try FoodAI.parse(Data(), status: 529))
        XCTAssertThrowsError(try FoodAI.parse(try reply("max_tokens", "{\"is_food\""), status: 200))
        XCTAssertThrowsError(try FoodAI.parse(try reply("refusal", ""), status: 200))
        let empty = #"{"is_food":false,"meal_name":"","items":[],"confidence":"low","assumptions":""}"#
        XCTAssertThrowsError(try FoodAI.parse(try reply("end_turn", empty), status: 200))
    }

    func testDietFlags() throws {
        let request = try FoodAI.request(apiKey: "k", model: .opus, photo: nil, note: "toast", previous: nil, diets: [.glutenFree, .fasting])
        let sent = String(decoding: request.httpBody!, as: UTF8.self)
        XCTAssertTrue(sent.contains("diet_flags"))
        XCTAssertFalse(sent.contains("fasting"))
        let json = #"{"is_food":true,"meal_name":"Toast","items":[{"name":"Toast","portion":"1 slice","calories":80,"protein_g":3,"carbs_g":15,"fat_g":1,"fiber_g":1,"diet_flags":[{"diet":"glutenFree","reason":"Wheat bread"},{"diet":"keto","reason":"Carbs"}]}],"confidence":"high","assumptions":""}"#
        let meal = try FoodAI.parse(try reply("end_turn", json), status: 200, diets: [.glutenFree])
        XCTAssertEqual(meal.items[0].flags, [DietFlag(diet: .glutenFree, reason: "Wheat bread")])
    }

    func testRequestShape() throws {
        let request = try FoodAI.request(apiKey: "k", model: .opus, photo: Data([1]), note: "with butter", previous: nil)
        let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
        XCTAssertEqual(body["model"] as? String, "claude-opus-5-6")
        XCTAssertNotNil((body["output_config"] as? [String: Any])?["format"])
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "k")
        let haiku = try FoodAI.request(apiKey: "k", model: .haiku, photo: nil, note: "toast", previous: nil)
        XCTAssertNil(haiku.value(forHTTPHeaderField: "anthropic-beta"))
    }
}

final class DietTests: XCTestCase {
    func testKetoCapsCarbsAndKeepsCalories() {
        let goal = Diet.adjust(MacroGoal(calories: 2200, protein: 160, carbs: 220, fat: 75), for: [.keto])
        XCTAssertEqual(goal.carbs, 45)
        XCTAssertEqual(goal.protein * 4 + goal.carbs * 4 + goal.fat * 9, 2200, accuracy: 5)
        XCTAssertEqual(Diet.adjust(goal, for: [.keto]), goal)
        XCTAssertEqual(Diet.adjust(MacroGoal(), for: [.vegan]), MacroGoal())
    }

    func testSelection() {
        XCTAssertEqual(Diet.toggling(.carnivore, in: [.fasting, .vegan]), [.fasting, .carnivore])
        XCTAssertEqual(Diet.toggling(.vegan, in: [.vegan]), [])
        XCTAssertEqual(Diet.decode(Diet.encode(Diet.allCases)), Diet.allCases)
    }

    func testEatingWindow() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        func at(_ hour: Double) -> Date { Date(timeIntervalSince1970: hour * 3600) }
        let noon = EatingWindow(startMinute: 12 * 60, hours: 8)
        XCTAssertEqual(noon.status(at: at(11), calendar: calendar), .fasting(until: at(12)))
        XCTAssertEqual(noon.status(at: at(12), calendar: calendar), .eating(until: at(20)))
        XCTAssertEqual(noon.status(at: at(20), calendar: calendar), .fasting(until: at(36)))
        let late = EatingWindow(startMinute: 20 * 60, hours: 6)
        XCTAssertEqual(late.status(at: at(25), calendar: calendar), .eating(until: at(26)))
    }
}

final class RecipeTests: XCTestCase {
    func testRequestCarriesDietAndRemainingMacros() throws {
        let request = try FoodAI.recipeRequest(
            apiKey: "k", model: .opus, diets: [.vegan], meal: .dinner, wish: "tofu",
            remaining: Macros(calories: 640, protein: 48, carbs: 60, fat: 20), avoid: ["Tofu Bowl"])
        let sent = String(decoding: request.httpBody!, as: UTF8.self)
        for expected in ["Vegan", "640", "Dinner", "Tofu Bowl"] { XCTAssertTrue(sent.contains(expected), expected) }
    }

    func testParsesRecipes() throws {
        let json = #"{"recipes":[{"name":"Bowl","summary":"Quick","servings":2,"minutes":20,"ingredients":["200 g tofu"],"steps":["Fry it"],"calories":400,"protein_g":30,"carbs_g":20,"fat_g":18,"fiber_g":5,"check_labels":"Soy sauce"}]}"#
        let data = try JSONSerialization.data(withJSONObject: ["stop_reason": "end_turn", "content": [["type": "text", "text": json]]] as [String: Any])
        let recipes = try FoodAI.parseRecipes(data, status: 200)
        XCTAssertEqual(recipes.first?.perServing.protein, 30)
        XCTAssertEqual(recipes.first?.checkLabels, "Soy sauce")
    }
}

final class CoachTests: XCTestCase {
    private let bench = ExerciseLibrary.byName["Bench Press (Barbell)"]!
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func session(_ lb: Double, _ reps: [Int], rpe: Double? = nil, daysAgo: Double = 3) -> PastSession {
        PastSession(date: now - daysAgo * 86_400, sets: reps.map {
            LiveSet(weightKg: WeightUnit.lb.toKg(lb), reps: $0, rpe: rpe, isDone: true)
        })
    }

    /// Targets as "weight x reps".
    private func targets(_ info: ExerciseInfo, _ sessions: [PastSession], _ goal: TrainingGoal = .muscle) -> [String]? {
        Coach.plan(info, sessions: sessions, goal: goal, unit: .lb, now: now)?.sets.map { "\(WeightUnit.lb.text($0.weightKg)) x \($0.reps)" }
    }

    func testAddsRepsThenWeight() {
        XCTAssertEqual(targets(bench, [session(135, [10, 9, 8])]), ["135 x 10", "135 x 10", "135 x 9"])
        XCTAssertEqual(targets(bench, [session(135, [10, 10, 10])]), ["140 x 8", "140 x 8", "140 x 8"])
        let squat = ExerciseLibrary.byName["Squat (Barbell)"]!
        XCTAssertEqual(targets(squat, [session(225, [10, 10])]), ["235 x 8", "235 x 8"])
        XCTAssertNil(targets(bench, [session(135, [10])], .off))
        XCTAssertNil(targets(bench, []))
    }

    func testEffortChangesTheTarget() {
        XCTAssertEqual(targets(bench, [session(135, [7, 7], rpe: 7)]), ["140 x 6", "140 x 6"])
        XCTAssertEqual(targets(bench, [session(135, [7, 7], rpe: 10)]), ["135 x 7", "135 x 7"])
    }

    func testBacksOffAfterAStallOrLayoff() {
        let stuck = [session(200, [7, 7]), session(200, [7, 7], daysAgo: 7), session(200, [7, 7], daysAgo: 11)]
        XCTAssertEqual(targets(bench, stuck), ["180 x 7", "180 x 7"])
        // The lighter session must not count as another stall.
        XCTAssertEqual(targets(bench, [session(180, [7, 7])] + stuck), ["180 x 8", "180 x 8"])
        XCTAssertEqual(targets(bench, [session(200, [4]), session(200, [4], daysAgo: 7)]), ["180 x 6"])
        XCTAssertEqual(targets(bench, [session(200, [8], daysAgo: 30)]), ["180 x 8"])
    }

    func testLightLiftsEarnBigJumps() {
        let raise = ExerciseLibrary.byName["Lateral Raise (Dumbbell)"]!
        XCTAssertEqual(targets(raise, [session(15, [15, 15])]), ["15 x 16", "15 x 16"])
        XCTAssertEqual(targets(raise, [session(15, [20, 20])]), ["20 x 10", "20 x 10"])
    }

    func testBodyweightAndTimed() {
        XCTAssertEqual(targets(ExerciseLibrary.byName["Pull Up"]!, [session(0, [6, 5])]), ["0 x 7", "0 x 6"])
        XCTAssertEqual(targets(ExerciseLibrary.byName["Plank"]!, [session(0, [60])]), ["0 x 65"])
        XCTAssertNil(targets(ExerciseLibrary.byName["Treadmill"]!, [session(0, [600])]))
    }

    func testWarmupsDoNotShiftWorkingSetsAndTickingLogsTheTarget() {
        var past = session(135, [8, 8])
        past.sets.insert(LiveSet(kind: .warmup, weightKg: 20, reps: 10, isDone: true), at: 0)
        var ready = Coach.prepare(LiveExercise(info: bench, sets: [LiveSet(), LiveSet(), LiveSet()]), sessions: [past],
                                  goal: .muscle, unit: .lb, now: now)
        XCTAssertEqual(ready.sets.map(\.previousReps), [8, 8, nil])
        XCTAssertEqual(ready.sets.map(\.targetReps), [9, 9, 9])
        XCTAssertNotNil(ready.coachNote)
        ready.sets[0].complete(at: now)
        XCTAssertEqual(ready.sets[0].reps, 9)
        ready.sets[1].reps = 6
        ready.sets[1].complete(at: now)
        XCTAssertEqual(ready.sets[1].reps, 6)
    }
}

final class ExerciseGuideTests: XCTestCase {
    func testEveryBuiltInExerciseHasInstructions() {
        for info in ExerciseLibrary.all {
            guard let guide = ExerciseGuide.of(info.name) else { XCTFail("No guide for \(info.name)"); continue }
            XCTAssertGreaterThanOrEqual(guide.steps.count, 4, info.name)
            XCTAssertFalse(guide.watchFor.isEmpty, info.name)
        }
        let listed = MuscleGroup.allCases.flatMap { ExerciseGuide.options(for: $0, gear: Set(Gear.allCases)) }
        XCTAssertEqual(Set(listed), Set(ExerciseLibrary.all))
        XCTAssertEqual(listed.count, ExerciseLibrary.all.count)
        // A misspelled equipment name would be dropped, making the exercise look equipment-free.
        for info in ExerciseLibrary.all where info.name.contains("Machine)") { XCTAssertEqual(ExerciseGuide.of(info.name)?.gear, [.machines]) }
        for info in ExerciseLibrary.all where info.name.contains("(Dumbbell)") { XCTAssertTrue(ExerciseGuide.of(info.name)!.gear.contains(.dumbbells)) }
        for info in ExerciseLibrary.all where info.name.contains("(Barbell)") { XCTAssertTrue(ExerciseGuide.of(info.name)!.gear.contains(.barbell)) }
        for info in ExerciseLibrary.all where info.name.contains("(Cable)") { XCTAssertEqual(ExerciseGuide.of(info.name)?.gear, [.cables]) }
        for info in ExerciseLibrary.all where info.name.contains("(Band)") { XCTAssertEqual(ExerciseGuide.of(info.name)?.gear, [.bands]) }
    }

    func testBuilderUsesOnlyTheEquipmentYouHave() {
        let home = WorkoutBuilder.build(muscles: [.chest, .back], gear: [.dumbbells, .bench])
        XCTAssertEqual(home.count, 6)
        XCTAssertEqual(Set(home).count, 6)
        XCTAssertEqual(Set(home.map(\.muscle)), [.chest, .back])
        XCTAssertTrue(home.allSatisfy { ExerciseGuide.of($0.name)!.gear.isSubset(of: [.dumbbells, .bench]) })
        for muscle in [MuscleGroup.chest, .back, .shoulders, .triceps, .quads, .hamstrings, .glutes, .calves, .core, .cardio] {
            XCTAssertFalse(WorkoutBuilder.build(muscles: [muscle], gear: []).isEmpty, muscle.rawValue)
        }
        XCTAssertTrue(WorkoutBuilder.build(muscles: [], gear: Set(Gear.allCases)).isEmpty)
    }

    func testSwapNeverRepeats() {
        let gear = Set(Gear.allCases)
        let workout = WorkoutBuilder.build(muscles: [.chest], gear: gear)
        let other = WorkoutBuilder.swap(workout[0], in: workout, gear: gear)!
        XCTAssertFalse(workout.contains(other))
        XCTAssertEqual(other.muscle, .chest)
        let raise = ExerciseLibrary.byName["Standing Calf Raise"]!
        XCTAssertNil(WorkoutBuilder.swap(raise, in: [raise], gear: []))
        XCTAssertEqual(Gear.decode(Gear.everything), gear)
    }
}

final class ExerciseMotionTests: XCTestCase {
    func testEveryBuiltInExerciseHasAnAnimation() {
        for info in ExerciseLibrary.all {
            guard let motion = ExerciseMotion.of(info.name) else { XCTFail("No animation for \(info.name)"); continue }
            XCTAssertTrue((60...260).contains(motion.bounds.width) && (40...260).contains(motion.bounds.height), "\(info.name) \(motion.bounds)")
            // Nothing may sink through the floor.
            if motion.showsFloor { XCTAssertGreaterThan(motion.bounds.minY, -14, info.name) }
            for time in stride(from: 0.0, to: 4, by: 0.13) {
                for case .line(_, _, let points) in motion.shapes(at: time) {
                    XCTAssertTrue(points.allSatisfy { $0.x.isFinite && $0.y.isFinite }, info.name)
                }
            }
        }
    }

    func testMovesBetweenPosesAndRepeats() {
        func hand(_ motion: ExerciseMotion, _ time: Double) -> CGFloat {
            for case .disc(.gear, _, let center) in motion.shapes(at: time) { return center.y }
            return .nan
        }
        let curl = ExerciseMotion.of("Bicep Curl (Dumbbell)")!
        XCTAssertGreaterThan(hand(curl, 1.7), hand(curl, 0) + 30)
        XCTAssertEqual(hand(curl, 0), hand(curl, 3.1), accuracy: 0.5)
        XCTAssertTrue(ExerciseMotion.of("Plank")!.isStill)
    }
}
