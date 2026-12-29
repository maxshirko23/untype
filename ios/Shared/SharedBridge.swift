import Foundation

enum UntypeShared {
    /// Update this App Group ID in project.yml if Igor uses a different bundle prefix.
    static let appGroupID = "group.me.maxshirko.untype"
    static let activateURLScheme = "untype://activate"

    static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    enum Key {
        static let phase = "untype.ios.phase"               // idle | recording | processing | error
        static let sessionAliveUntil = "untype.ios.aliveUntil"
        static let heartbeat = "untype.ios.heartbeat"
        static let lastText = "untype.ios.lastText"
        static let lastTextID = "untype.ios.lastTextID"
        static let pendingChunks = "untype.ios.pendingChunks"
        static let lastLevel = "untype.ios.lastLevel"
        static let language = "untype.ios.language"         // auto | ru | uk | en
        static let sessionMinutes = "untype.ios.sessionMinutes" // 30 | 120 | 360
        static let history = "untype.ios.history"
        static let dictionary = "untype.ios.dictionary"
        static let pauseOnBluetooth = "untype.ios.pauseOnBluetooth"
    }

    enum Notify {
        static let cmdStart = "me.maxshirko.untype.cmd.start" as CFString
        static let cmdStop = "me.maxshirko.untype.cmd.stop" as CFString
        static let cmdCancel = "me.maxshirko.untype.cmd.cancel" as CFString
        static let evtState = "me.maxshirko.untype.evt.state" as CFString
        static let evtText = "me.maxshirko.untype.evt.text" as CFString
        static let evtLevel = "me.maxshirko.untype.evt.level" as CFString
    }

    static func post(_ name: CFString) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(name),
            nil,
            nil,
            true
        )
    }

    static var phase: String {
        get { defaults.string(forKey: Key.phase) ?? "idle" }
        set {
            defaults.set(newValue, forKey: Key.phase)
            post(Notify.evtState)
        }
    }

    static var language: String {
        get { defaults.string(forKey: Key.language) ?? "auto" }
        set { defaults.set(newValue, forKey: Key.language) }
    }

    /// Default: 30 minutes (App Store Review friendly; user can switch to 2h / 6h)
    static var sessionMinutes: Int {
        get {
            let v = defaults.integer(forKey: Key.sessionMinutes)
            return v > 0 ? v : 30
        }
        set { defaults.set(newValue, forKey: Key.sessionMinutes) }
    }

    static var isBackgroundSessionAlive: Bool {
        let hb = defaults.double(forKey: Key.heartbeat)
        let now = Date().timeIntervalSince1970
        let aliveUntil = defaults.double(forKey: Key.sessionAliveUntil)
        return (now - hb) < 8.0 && now < aliveUntil
    }

    static func writeHeartbeat(aliveUntil: TimeInterval) {
        defaults.set(Date().timeIntervalSince1970, forKey: Key.heartbeat)
        defaults.set(aliveUntil, forKey: Key.sessionAliveUntil)
    }

    static func clearHeartbeat() {
        defaults.set(0.0, forKey: Key.heartbeat)
        defaults.set(0.0, forKey: Key.sessionAliveUntil)
    }

    static var dictionary: [String] {
        get { defaults.stringArray(forKey: Key.dictionary) ?? [] }
        set { defaults.set(newValue, forKey: Key.dictionary) }
    }

    /// Default: true — pauses background mic session when connecting to car/Bluetooth audio so music stays crisp stereo.
    static var pauseOnBluetooth: Bool {
        get {
            if defaults.object(forKey: Key.pauseOnBluetooth) == nil { return true }
            return defaults.bool(forKey: Key.pauseOnBluetooth)
        }
        set { defaults.set(newValue, forKey: Key.pauseOnBluetooth) }
    }

    static func publishTranscribedText(_ text: String) {
        let id = UUID().uuidString
        let ts = String(Date().timeIntervalSince1970)
        var queue = (defaults.array(forKey: Key.pendingChunks) as? [[String: String]]) ?? []
        queue.append(["id": id, "text": text, "ts": ts])
        if queue.count > 40 {
            queue = Array(queue.suffix(40))
        }
        defaults.set(queue, forKey: Key.pendingChunks)
        defaults.set(text, forKey: Key.lastText)
        defaults.set(id, forKey: Key.lastTextID)
        post(Notify.evtText)
    }

    /// Drains pending chunks that are fresh (within maxAgeSec) so stale tails never paste into another chat.
    static func drainPendingChunks(maxAgeSec: TimeInterval = 15.0) -> [(id: String, text: String)] {
        guard let queue = defaults.array(forKey: Key.pendingChunks) as? [[String: String]],
              !queue.isEmpty else {
            return []
        }
        defaults.set([[String: String]](), forKey: Key.pendingChunks)
        let now = Date().timeIntervalSince1970
        return queue.compactMap { item in
            guard let id = item["id"], let text = item["text"], !text.isEmpty else { return nil }
            if let tsStr = item["ts"], let ts = Double(tsStr), (now - ts) > maxAgeSec {
                return nil
            }
            return (id: id, text: text)
        }
    }
}
