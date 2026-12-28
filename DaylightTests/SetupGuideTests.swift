import SwiftUI
import Testing
import UIKit
@testable import Daylight

@MainActor
@Suite(.serialized)
struct SetupGuideTests {
    @Test(arguments: [DeviceKind.iPhone, .iPad], [true, false])
    func switchingInstructionsLeavesTheSessionAlone(_ device: DeviceKind, _ welcome: Bool) async throws {
        let harness = Harness(device: device, nearby: .found([SampleMacs.studio]),
                              pairs: welcome ? [] : [SampleMacs.pairedStudio, SampleMacs.pairedAir],
                              seenWelcome: !welcome)
        harness.model.becameActive()
        let navigation = (welcome ? Scenario.firstRun : .setupGuide).makeNavigation()
        let size = device == .iPad ? CGSize(width: 1032, height: 1376) : CGSize(width: 375, height: 812)
        let content = Group {
            if welcome {
                RootView(model: harness.model, navigation: navigation)
                    .environment(\.scenePhase, .active)
            } else {
                SettingsScreen(model: harness.model, navigation: navigation)
            }
        }
        let (window, _) = try window(showing: content.transaction { $0.disablesAnimations = true }, size: size)
        defer { window.isHidden = true }
        let pairs = harness.model.pairedMacs
        try await until { window.setupPicker != nil }
        let picker = try #require(window.setupPicker)
        #expect(picker.numberOfSegments == 2)
        #expect(picker.titleForSegment(at: 0) == "Local network")
        #expect(picker.titleForSegment(at: 1) == "Over the internet")
        #expect(picker.selectedSegmentIndex == 0)
        picker.selectedSegmentIndex = 1
        picker.sendActions(for: .valueChanged)
        try await until { window.spokenElements.contains { $0.name == "Can’t connect?" } }
        let instructions = window.spokenElements.map(\.name)
        #expect(!instructions.contains("Share download link"))
        #expect(instructions.contains("Step 2. Sign in on this \(device.rawValue)"))
        #expect(instructions.contains { $0.contains("Sign in with Apple") && $0.contains("same Apple Account") })
        #expect(instructions.contains { $0.contains("On your account") && $0.contains("Connect") })
        #expect(instructions.contains("Continue") == welcome)

        let help = try #require(window.spokenElements.first { $0.name == "Can’t connect?" })
        try #require(help.press())
        try await until { window.spokenElements.contains { $0.name == "Mac offline?" } }
        let done = try #require(window.spokenElements.first { $0.name == "Done" })
        try #require(done.press())
        try await until { window.rootViewController?.presentedViewController == nil }
        #expect(picker.selectedSegmentIndex == 1)
        #expect(harness.model.showsWelcome == welcome)
        #expect(harness.preferences.hasSeenWelcome == !welcome)
        #expect(harness.discovery.isLooking == !welcome)
        #expect(!harness.account.isSignedIn)
        #expect(!harness.account.isWatching)
        #expect(!navigation.showsSunshineSetup)
        #expect(navigation.showsSettings == !welcome)
        #expect(harness.model.pairedMacs == pairs)
        let localLink = try #require(window.spokenElements.first { $0.name.hasPrefix("Pair once using") })
        try #require(localLink.press())
        try await until { window.spokenElements.contains { $0.name == "Using Sunshine instead?" } }
        #expect(window.spokenElements.contains { $0.name == "Share download link" })
        #expect(picker.selectedSegmentIndex == 0)

        picker.selectedSegmentIndex = 1
        picker.sendActions(for: .valueChanged)
        try await until { window.spokenElements.contains { $0.name == "Can’t connect?" } }
        if welcome {
            let next = try #require(window.spokenElements.first { $0.name == "Continue" })
            try #require(next.press())
            try await until { harness.discovery.isLooking }
            #expect(harness.preferences.hasSeenWelcome)
        } else {
            navigation.goBack()
            try await until { window.setupPicker == nil }
            navigation.settingsPath = [.setupGuide]
            try await until { window.setupPicker?.selectedSegmentIndex == 0 }
            #expect(harness.model.pairedMacs == pairs)
        }
    }
}

extension UIView {
    var setupPicker: UISegmentedControl? {
        if let picker = self as? UISegmentedControl { return picker }
        return subviews.lazy.compactMap(\.setupPicker).first
    }
}
