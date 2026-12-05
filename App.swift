import SwiftUI

@main
struct AniWaveApp: App {
    @StateObject private var store = LibraryStore()
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
    }
}
