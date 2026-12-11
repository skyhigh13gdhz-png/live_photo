import SwiftUI

@main
struct MacBatchToolApp: App {
    @StateObject private var store = BatchStore()
    var body: some Scene {
        WindowGroup {
            MainView(store: store)
                .frame(minWidth: 1120, minHeight: 720)
        }
        .commands {
            CommandGroup(replacing: .newItem) { }
        }
    }
}
