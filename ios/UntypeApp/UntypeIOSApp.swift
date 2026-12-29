import SwiftUI

@main
struct UntypeIOSApp: App {
    @StateObject private var engine = BackgroundVoiceEngine.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(engine)
                .onOpenURL { url in
                    guard url.scheme?.lowercased() == "untype" else { return }
                    let host = url.host?.lowercased() ?? ""
                    if host == "activate" {
                        engine.activateSession(autoStartRecording: false)
                    } else if host == "dictate" {
                        engine.activateSession(autoStartRecording: true)
                    }
                }
        }
    }
}
