import SwiftUI

@main
struct GandiMobileApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var community = CommunityStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(community)
                .preferredColorScheme(.dark)
        }
    }
}