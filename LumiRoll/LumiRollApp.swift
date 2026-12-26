import SwiftUI

@main
struct LumiRollApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var rollStore = RollStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
                .environmentObject(rollStore)
                .preferredColorScheme(.dark)
        }
    }
}
