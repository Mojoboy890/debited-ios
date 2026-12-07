import SwiftUI

@main
struct DebitedApp: App {
    @StateObject private var store = DebitStore.shared

    var body: some Scene {
        WindowGroup {
            HomeView(store: store)
        }
    }
}
