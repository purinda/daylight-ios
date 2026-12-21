import SwiftUI

@main
struct DaylightApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    /// The app runs on fake services and sample Macs until the kit's
    /// services replace them.
    @State private var model = Scenario.launch.makeModel()
    @State private var navigation = Scenario.launch.makeNavigation()

    var body: some Scene {
        WindowGroup {
            RootView(model: model, navigation: navigation)
        }
    }
}
