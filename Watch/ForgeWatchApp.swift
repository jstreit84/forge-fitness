import HealthKit
import SwiftUI
import WatchKit

@main
struct ForgeWatchApp: App {
    @WKApplicationDelegateAdaptor private var delegate: WatchAppDelegate

    var body: some Scene {
        WindowGroup {
            WatchRootView().environment(WatchStore.shared)
        }
    }
}

final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        MainActor.assumeIsolated { WatchStore.shared.activate() }
    }

    /// The phone started a workout and asked the watch to record it.
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        Task { @MainActor in await WatchStore.shared.phoneStartedWorkout() }
    }
}
