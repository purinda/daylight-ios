import SwiftUI
import Testing
import UIKit
@testable import Daylight

/// How large the toolbar is where it's offered this width, or any.
@MainActor
private func size(_ pointerMode: PointerMode, _ typeSize: DynamicTypeSize, _ weight: LegibilityWeight,
                  in width: CGFloat = UIView.layoutFittingExpandedSize.width) -> CGSize {
    let toolbar = DesktopToolbar(pointerMode: pointerMode, startTyping: {}, switchPointerMode: {},
                                 openSharing: {}, openControls: {}, disconnect: {})
        .environment(\.dynamicTypeSize, typeSize)
        .environment(\.legibilityWeight, weight)
    return UIHostingController(rootView: toolbar)
        .sizeThatFits(in: CGSize(width: width, height: UIView.layoutFittingExpandedSize.height))
}

/// The desktop's toolbar (section 4.4): with its names, or its symbols
/// alone where those don't fit, at the text sizes and with and without Bold
/// Text.
@MainActor
struct DesktopToolbarTests {
    /// How wide the iPhone SE's screen is in landscape, where it has no
    /// side insets. Of the iPhones iOS 27 supports, it leaves the toolbar
    /// the least room.
    private static let narrowestLandscapeWidth: CGFloat = 667
    /// The five buttons 48 points wide and 48 tall, or 44 wide.
    private static let symbols = CGSize(width: 263, height: 56)
    private static let narrowSymbols = CGSize(width: 243, height: 56)

    /// Its labels stop growing at the largest standard size, so it keeps
    /// them at the accessibility sizes too.
    @Test(arguments: PointerMode.allCases, [LegibilityWeight.regular, .bold])
    func fitsTheNarrowestIPhoneInLandscapeAtEveryTextSize(_ pointerMode: PointerMode, _ weight: LegibilityWeight) {
        for typeSize in DynamicTypeSize.allCases {
            let named = size(pointerMode, typeSize, weight)
            #expect(named.width <= Self.narrowestLandscapeWidth, "\(typeSize)")
            #expect(size(pointerMode, typeSize, weight, in: Self.narrowestLandscapeWidth) == named, "\(typeSize)")
        }
    }

    @Test(arguments: [DynamicTypeSize.large, .accessibility5], [LegibilityWeight.regular, .bold])
    func showsItsSymbolsAloneOnlyWhereItsNamesDontFit(_ typeSize: DynamicTypeSize, _ weight: LegibilityWeight) {
        for mode in PointerMode.allCases {
            let named = size(mode, typeSize, weight)
            #expect(named.width >= 435 && named.height >= 60)
            let narrowest = named.width.rounded(.up)
            #expect(size(mode, typeSize, weight, in: narrowest) == named)
            #expect(size(mode, typeSize, weight, in: narrowest - 1) == Self.symbols)
            #expect(size(mode, typeSize, weight, in: Self.symbols.width) == Self.symbols)
            #expect(size(mode, typeSize, weight, in: Self.symbols.width - 1) == Self.narrowSymbols)
        }
    }

    /// Sunshine shares nothing, so its toolbar offers nothing to share with.
    @Test func leavesOutClipboardAndFilesWhereNothingCanBeShared() {
        let root = DesktopToolbar(pointerMode: .touch, startTyping: {}, switchPointerMode: {}, openSharing: nil,
                                  openControls: {}, disconnect: {})
        let without = UIHostingController(rootView: root.dynamicTypeSize(.large))
            .sizeThatFits(in: UIView.layoutFittingExpandedSize)
        // The button is 104 points wide, with 2 between it and the next.
        #expect(without.width == size(.touch, .large, .regular).width - 106)
    }

    /// Without its name, only the pointer button's symbol says which mode
    /// is on.
    @Test func thePointerButtonsSymbolSaysTheModeOnlyWithoutItsName() {
        for form in DesktopToolbar.Form.widestFirst {
            #expect(form.pointerSymbol(for: .trackpad) == "cursorarrow")
            #expect(form.pointerSymbol(for: .touch) == (form == .names ? "cursorarrow" : "hand.tap"))
        }
        #expect(UIImage(systemName: "hand.tap") != nil)
    }
}

/// The toolbar on the desktop screen, in windows as narrow as an iPad's
/// can be.
@MainActor
@Suite(.serialized)
struct DesktopToolbarScreenTests {
    enum TextSize: CaseIterable {
        case standard, largest

        var category: UIContentSizeCategory {
            self == .standard ? .large : .accessibilityExtraExtraExtraLarge
        }

        var typeSize: DynamicTypeSize { self == .standard ? .large : .accessibility5 }
    }

    private func set(_ window: UIWindow, _ textSize: TextSize, _ weight: UILegibilityWeight) {
        window.traitOverrides.preferredContentSizeCategory = textSize.category
        window.traitOverrides.legibilityWeight = weight
        window.updateTraitsIfNeeded()
        window.layoutIfNeeded()
    }

    private func names(_ mode: PointerMode) -> [String] {
        ["Keyboard", "Pointer mode: \(mode.name)", "Clipboard & Files", "Controls", "Disconnect"]
    }

    /// Waits for the toolbar to show its names, or its symbols alone, which
    /// make it 56 points tall rather than 60 or more.
    private func toolbar(in window: UIWindow, named: Bool) async throws -> SpokenGroup {
        try await until {
            guard let group = window.spokenGroup("Desktop controls") else { return false }
            return (group.frame.height > 56.5) == named
        }
        return try #require(window.spokenGroup("Desktop controls"))
    }

    @Test(arguments: [CGFloat(320), 375, 434, 435, 436, 545, 546, 566, 567, 820], TextSize.allCases)
    func everyButtonIsInTheWindowUnderItsName(_ width: CGFloat, _ textSize: TextSize) async throws {
        let (window, harness, _, _) = try await desktop(size: CGSize(width: width, height: 420))
        defer { window.isHidden = true }
        for weight in [UILegibilityWeight.regular, .bold] {
            set(window, textSize, weight)
            for mode in PointerMode.allCases {
                harness.model.switchDesktopPointerMode(to: mode)
                try await until {
                    window.spokenGroup("Desktop controls")?.elements.map(\.name) == self.names(mode)
                }
                // At the largest size "Touch" takes less room than "Trackpad".
                let withNames = size(mode, textSize.typeSize, weight == .bold ? .bold : .regular).width
                let group = try await toolbar(in: window, named: withNames <= width)
                #expect(group.elements.map(\.name) == names(mode))
                #expect(window.bounds.insetBy(dx: -0.5, dy: 0).contains(group.frame))
                for button in group.elements {
                    #expect(group.frame.contains(button.frame), "\(button)")
                    #expect(button.frame.width > 47.9 && button.frame.height > 47.9, "\(button)")
                }
                for (left, right) in zip(group.elements, group.elements.dropFirst()) {
                    #expect(left.frame.maxX <= right.frame.minX, "\(left) \(right)")
                }
            }
        }
    }

    @Test(arguments: [CGFloat(320), 820])
    func eachButtonDoesWhatItsNameSays(_ width: CGFloat) async throws {
        var asked: [String] = []
        let root = DesktopToolbar(pointerMode: .touch, startTyping: { asked.append("Keyboard") },
                                  switchPointerMode: { asked.append("Pointer mode: Touch") },
                                  openSharing: { asked.append("Clipboard & Files") },
                                  openControls: { asked.append("Controls") },
                                  disconnect: { asked.append("Disconnect") })
        let (window, _) = try window(showing: root, size: CGSize(width: width, height: 420))
        defer { window.isHidden = true }
        for button in try await toolbar(in: window, named: width == 820).elements {
            #expect(button.press())
        }
        #expect(asked == names(.touch))
    }

    /// The arrow becomes a tapping finger, and the other symbols stay.
    @Test func withoutNamesOnlyThePointerButtonLooksDifferentInEachMode() async throws {
        let (window, harness, chrome, _) = try await desktop(size: CGSize(width: 375, height: 420))
        defer { window.isHidden = true }
        let pointer = try #require(try await toolbar(in: window, named: false).elements.dropFirst().first).frame
        #expect(chrome.showsToolbar)
        let trackpad = Screenshot(of: window)
        harness.model.switchDesktopPointerMode(to: .touch)
        try await until {
            window.spokenGroup("Desktop controls")?.elements.map(\.name) == self.names(.touch)
        }
        let touch = Screenshot(of: window)
        var changed = CGRect.null
        for y in 0 ..< Int(window.bounds.height) {
            for x in 0 ..< Int(window.bounds.width) {
                let point = CGPoint(x: x, y: y)
                guard !trackpad.shade(at: point).isNear(touch.shade(at: point)) else { continue }
                changed = changed.union(CGRect(origin: point, size: CGSize(width: 1, height: 1)))
            }
        }
        #expect(!changed.isNull && pointer.contains(changed), "\(changed) \(pointer)")
    }

    /// An iPad window can change size, and the text its size and weight,
    /// while the desktop is open.
    @Test func changesFormWithTheWindowAndTheTextAndLeavesTheRestAlone() async throws {
        let pictures = StandInPictures()
        pictures.send(try madeUpPicture(width: 320, height: 180))
        let (window, _, chrome, session) = try await desktop(pictures: pictures, size: CGSize(width: 820, height: 420))
        defer { window.isHidden = true }
        try await until { window.pictureHost != nil }
        let picture = try #require(window.pictureHost)
        func expectThePictureFillsTheWindow() {
            window.layoutIfNeeded()
            #expect(window.pictureHost === picture)
            #expect(picture.convert(picture.bounds, to: window) == window.bounds)
        }
        func widen(to width: CGFloat) { window.frame.size.width = width }
        _ = try await toolbar(in: window, named: true)

        widen(to: 375)
        _ = try await toolbar(in: window, named: false)
        expectThePictureFillsTheWindow()
        widen(to: 550)
        _ = try await toolbar(in: window, named: true)
        expectThePictureFillsTheWindow()
        // The largest text's names just fit there, unless they are bold.
        set(window, .largest, .regular)
        try await until { window.spokenGroup("Desktop controls").map { $0.frame.width > 540 } == true }
        set(window, .largest, .bold)
        _ = try await toolbar(in: window, named: false)
        expectThePictureFillsTheWindow()
        set(window, .standard, .bold)
        _ = try await toolbar(in: window, named: true)
        expectThePictureFillsTheWindow()

        // Under a sheet, which stays.
        chrome.open(.controls)
        try await until { window.rootViewController?.presentedViewController?.isBeingPresented == false }
        let sheet = try #require(window.rootViewController?.presentedViewController)
        widen(to: 375)
        set(window, .largest, .bold)
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        #expect(chrome.sheet == .controls && window.rootViewController?.presentedViewController === sheet)
        #expect(!sheet.isBeingDismissed)
        chrome.sheet = nil
        try await until { !chrome.isSheetUp }
        _ = try await toolbar(in: window, named: false)
        expectThePictureFillsTheWindow()

        // With the keyboard up, which stays too.
        chrome.startTyping()
        try await until { window.first(KeyInputView.self)?.isFirstResponder == true }
        let keyboard = try #require(window.first(KeyInputView.self))
        widen(to: 820)
        set(window, .standard, .regular)
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        #expect(chrome.isTyping && keyboard.isFirstResponder && window.first(KeyInputView.self) === keyboard)
        chrome.stopTyping()
        _ = try await toolbar(in: window, named: true)
        #expect(session.isOpen && session.inputs.isEmpty && session.pointerInputs.isEmpty)
    }
}

/// What VoiceOver reads as a group, and what is in it, in order.
struct SpokenGroup {
    struct Element {
        let name: String
        /// In the screen's points.
        let frame: CGRect
        /// Does what a double tap does with VoiceOver on.
        let press: @MainActor () -> Bool
    }

    let frame: CGRect
    let elements: [Element]
}

extension NSObject {
    /// The group VoiceOver knows by this name, in this view.
    @MainActor
    func spokenGroup(_ name: String) -> SpokenGroup? {
        if !isAccessibilityElement, accessibilityLabel == name {
            return SpokenGroup(frame: accessibilityFrame, elements: spokenElements)
        }
        return spokenChildren.lazy.compactMap { $0.spokenGroup(name) }.first
    }

    @MainActor
    private var spokenElements: [SpokenGroup.Element] {
        if isAccessibilityElement {
            return [.init(name: accessibilityLabel ?? "", frame: accessibilityFrame, press: accessibilityActivate)]
        }
        return spokenChildren.flatMap(\.spokenElements)
    }

    @MainActor
    private var spokenChildren: [NSObject] {
        if let elements = accessibilityElements { return elements.compactMap { $0 as? NSObject } }
        return (self as? UIView)?.subviews ?? []
    }
}
