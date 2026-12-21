import SwiftUI

@main
struct DaylightApp: App {
    /// The app runs on fake services and sample Macs until the kit's
    /// services replace them.
    @State private var model = Scenario.launch.makeModel()

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
        }
    }
}
