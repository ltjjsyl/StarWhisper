import SwiftUI

@main
struct StarWhisperApp: App {
    @State private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .task {
                    await store.bootstrap()
                }
        }
    }
}
