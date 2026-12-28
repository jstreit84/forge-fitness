#if canImport(UIKit)
import SwiftData
import SwiftUI
import XCTest
@testable import Forge

/// Draws screens to picture files, so they can be looked at without a phone. Does nothing unless PREVIEW_DIR is set.
@MainActor
final class ScreenTests: XCTestCase {
    private func save(_ name: String, _ view: some View, size: CGSize, dark: Bool = false) throws {
        guard let folder = ProcessInfo.processInfo.environment["PREVIEW_DIR"] else { throw XCTSkip("PREVIEW_DIR is not set") }
        // A window draws nothing until it belongs to a scene, and the app may still be connecting its own.
        var scene: UIWindowScene?
        for _ in 0..<50 {
            scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            if scene?.activationState == .foregroundActive { break }
            RunLoop.main.run(until: .now + 0.2)
        }
        let window = UIWindow(windowScene: try XCTUnwrap(scene))
        window.frame = CGRect(origin: .zero, size: size)
        window.overrideUserInterfaceStyle = dark ? .dark : .light
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: .now + 1.2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        try XCTUnwrap(image.jpegData(compressionQuality: 0.6)).write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".jpg"))
    }

    func testEveryExercisePicture() throws {
        let columns = Array(repeating: GridItem(.fixed(84), spacing: 4), count: 12)
        try save("exercises", LazyVGrid(columns: columns, spacing: 4) {
            ForEach(ExerciseLibrary.all) { info in
                VStack(spacing: 0) {
                    ExerciseThumbnail(info: info)
                    Text(info.name).font(.system(size: 8)).lineLimit(1)
                }
            }
        }.background(Color(uiColor: .systemBackground)), size: CGSize(width: 1060, height: 800))
    }

    func testGuideScreens() throws {
        let phone = CGSize(width: 390, height: 844)
        try save("guide", NavigationStack { ExerciseGuideView(info: ExerciseLibrary.byName["Bench Press (Barbell)"]!) }, size: phone)
        try save("guide-dark", NavigationStack { ExerciseGuideView(info: ExerciseLibrary.byName["Goblet Squat"]!) }, size: phone, dark: true)
    }

    func testBuilderAndWorkoutScreens() throws {
        let container = try ModelContainer(for: Workout.self, Routine.self, CustomExercise.self, WeighIn.self, SavedRecipe.self, FoodEntry.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let health = HealthService()
        let store = WorkoutStore(context: container.mainContext, health: health)
        let phone = CGSize(width: 390, height: 844)
        try save("builder", NavigationStack { BuildWorkoutView(muscles: [.chest, .triceps]) {} }
            .environment(store).environment(health).modelContainer(container), size: phone)
        let names = ["Bench Press (Barbell)", "Triceps Rope Pushdown"]
        try save("picker", ExercisePicker { _ in }.modelContainer(container), size: phone)
        let past = names.map { name in
            LiveExercise(info: ExerciseLibrary.byName[name]!, sets: (0..<3).map { _ in LiveSet(weightKg: 61.235, reps: 10, isDone: true) })
        }
        var done = LiveWorkout(name: "Push", startedAt: .now - 200_000, exercises: past)
        done.endedAt = .now - 197_000
        container.mainContext.insert(Workout(done))
        try container.mainContext.save()
        store.start(name: "Push", exercises: names.map { WorkoutBuilder.plan(ExerciseLibrary.byName[$0]!) })
        defer { store.discard() }
        try save("workout", LiveWorkoutView().environment(store).environment(health).modelContainer(container), size: phone)
    }
}
#endif
