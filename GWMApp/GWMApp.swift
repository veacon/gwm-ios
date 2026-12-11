import SwiftUI

@main
struct GWMApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

struct RootView: View {
    @StateObject private var api = GwmAPI()

    var body: some View {
        Group {
            if api.isLoggedIn {
                DashboardView(api: api)
            } else {
                LoginView(api: api)
            }
        }
    }
}
