import SwiftUI

@main
struct ContribrickApp: App {
    var body: some Scene {
        WindowGroup {
            if ProcessInfo.processInfo.arguments.contains("-speedtest") {
                SpeedTestScreen()
            } else {
                RootView(app: .shared)
            }
        }
    }
}
