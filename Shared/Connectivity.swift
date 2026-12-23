import Foundation
import WatchConnectivity

/// WatchConnectivity bridge: settings iPhone -> Watch, health snapshot
/// and "please speak this" Watch -> iPhone. The speak request is how
/// Charlie's 53 iPhone voices (including third-party provider voices
/// that cannot exist on watchOS) can still voice an encouragement.
public final class Connectivity: NSObject, ObservableObject {
    @Published public private(set) var status: String = "WatchConnectivity not started"
    public var onSettings: ((NotifierSettings) -> Void)?
    public var onSpeakRequest: ((String) -> Void)?
    public var onSnapshot: ((HealthSnapshot) -> Void)?
    @Published public private(set) var snapshotFromWatch: HealthSnapshot?

    public func activate() {
        guard WCSession.isSupported() else {
            status = "WatchConnectivity is not supported on this device"
            return
        }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    public func send(settings: NotifierSettings) {
        guard WCSession.isSupported(),
              let data = try? JSONEncoder().encode(settings) else { return }
        let payload: [String: Any] = ["settings": data]
        let session = WCSession.default
        // Latest-value channel for settings, plus queued delivery so an
        // edit made while the Watch is away still arrives.
        try? session.updateApplicationContext(payload)
        if session.isReachable {
            session.sendMessage(payload, replyHandler: nil) { [weak self] error in
                self?.status = "Live sync failed (\(error.localizedDescription)); queued instead"
                session.transferUserInfo(payload)
            }
            status = "Settings sent to the paired device"
        } else {
            session.transferUserInfo(payload)
            status = "Paired device not reachable; settings queued for next contact"
        }
    }

    public func requestSpeak(_ text: String) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        if session.isReachable {
            session.sendMessage(["speak": text], replyHandler: nil) { [weak self] error in
                self?.status = "iPhone speak request failed: \(error.localizedDescription)"
            }
            status = "Asked the iPhone to speak"
        } else {
            status = "iPhone not reachable, so it cannot speak this one"
        }
    }

    public func send(snapshot: HealthSnapshot) {
        guard WCSession.isSupported(),
              let data = try? JSONEncoder().encode(snapshot) else { return }
        try? WCSession.default.updateApplicationContext(["snapshot": data])
    }

    private func handle(_ payload: [String: Any], source: String) {
        if let data = payload["settings"] as? Data,
           let settings = try? JSONDecoder().decode(NotifierSettings.self, from: data) {
            DispatchQueue.main.async { self.onSettings?(settings) }
        }
        if let text = payload["speak"] as? String {
            DispatchQueue.main.async { self.onSpeakRequest?(text) }
        }
        if let data = payload["snapshot"] as? Data,
           let snapshot = try? JSONDecoder().decode(HealthSnapshot.self, from: data) {
            DispatchQueue.main.async { self.snapshotFromWatch = snapshot; self.onSnapshot?(snapshot) }
        }
        DispatchQueue.main.async { self.status = "Received \(source) from paired device" }
    }
}

extension Connectivity: WCSessionDelegate {
    public func session(_ session: WCSession,
                        activationDidCompleteWith activationState: WCSessionActivationState,
                        error: Error?) {
        DispatchQueue.main.async {
            if let error = error {
                self.status = "WatchConnectivity error: \(error.localizedDescription)"
            } else {
                #if os(iOS)
                self.status = session.isPaired
                    ? (session.isWatchAppInstalled
                        ? "Watch paired and app installed"
                        : "Watch paired, but the Watch app is not installed yet")
                    : "No Apple Watch paired with this iPhone"
                #else
                self.status = session.isReachable
                    ? "iPhone reachable"
                    : "iPhone not reachable right now"
                #endif
            }
        }
        if !session.receivedApplicationContext.isEmpty {
            handle(session.receivedApplicationContext, source: "saved settings")
        }
    }

    public func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        handle(applicationContext, source: "settings")
    }

    public func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handle(message, source: "message")
    }

    public func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        handle(userInfo, source: "queued settings")
    }

    #if os(iOS)
    public func sessionDidBecomeInactive(_ session: WCSession) {}
    public func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    public func sessionWatchStateDidChange(_ session: WCSession) {
        DispatchQueue.main.async {
            self.status = session.isWatchAppInstalled
                ? "Watch paired and app installed"
                : "Watch paired, but the Watch app is not installed yet"
        }
    }
    #endif
}
