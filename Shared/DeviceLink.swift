import Foundation
import WatchConnectivity

/// Everything that travels between the phone and the watch.
enum SyncMessage: Codable {
    case live(LiveWorkout)
    case finished(LiveWorkout)
    case discarded(UUID)
    case stats(UUID, HealthStats)
    case heartRate(Double)
}

/// Latest-wins state, delivered even when the other app is closed.
struct SyncContext: Codable {
    var routines: [RoutineTemplate] = []
    var live: LiveWorkout?
    var unit: WeightUnit = .lb
}

/// Thin wrapper around WCSession, used by both apps.
final class DeviceLink: NSObject, WCSessionDelegate {
    static let shared = DeviceLink()

    /// Called on the main thread, in the order things arrived.
    var onMessage: ((SyncMessage) -> Void)?
    var onContext: ((SyncContext) -> Void)?
    var onReady: (() -> Void)?

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    private var isActive: Bool {
        WCSession.isSupported() && WCSession.default.activationState == .activated
    }

    /// Sends only if the other app can receive right now.
    func sendNow(_ message: SyncMessage) {
        guard isActive, WCSession.default.isReachable, let data = try? JSONEncoder().encode(message) else { return }
        WCSession.default.sendMessageData(data, replyHandler: nil, errorHandler: nil)
    }

    /// Sends right away if possible and also queues, so it arrives eventually. Receivers must
    /// tolerate getting the same message twice.
    func sendReliably(_ message: SyncMessage) {
        sendNow(message)
        guard isActive, let data = try? JSONEncoder().encode(message) else { return }
        WCSession.default.transferUserInfo(["message": data])
    }

    func setContext(_ context: SyncContext) {
        guard isActive, let data = try? JSONEncoder().encode(context) else { return }
        #if os(iOS)
        guard WCSession.default.isPaired, WCSession.default.isWatchAppInstalled else { return }
        #endif
        try? WCSession.default.updateApplicationContext(["context": data])
    }

    private func handle(messageData: Data) {
        guard let message = try? JSONDecoder().decode(SyncMessage.self, from: messageData) else { return }
        DispatchQueue.main.async { self.onMessage?(message) }
    }

    private func handle(context: [String: Any]) {
        guard let data = context["context"] as? Data,
              let value = try? JSONDecoder().decode(SyncContext.self, from: data) else { return }
        DispatchQueue.main.async { self.onContext?(value) }
    }

    // MARK: WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        guard activationState == .activated else { return }
        handle(context: session.receivedApplicationContext)
        DispatchQueue.main.async { self.onReady?() }
    }

    func session(_ session: WCSession, didReceiveMessageData messageData: Data) { handle(messageData: messageData) }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        if let data = userInfo["message"] as? Data { handle(messageData: data) }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        handle(context: applicationContext)
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async { self.onReady?() }
    }

    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    func sessionWatchStateDidChange(_ session: WCSession) {
        DispatchQueue.main.async { self.onReady?() }
    }
    #endif
}
