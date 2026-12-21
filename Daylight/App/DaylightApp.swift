import SwiftUI

@main
struct DaylightApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var start = AppStart(.launch)

    var body: some Scene {
        WindowGroup {
            StartView(start: start)
        }
    }
}
