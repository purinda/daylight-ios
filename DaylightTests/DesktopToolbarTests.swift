import SwiftUI
import Testing
import UIKit
@testable import Daylight

/// The desktop's toolbar at every text size, with and without Bold Text
/// (section 4.4).
@MainActor
struct DesktopToolbarTests {
    /// How wide the iPhone SE's screen is in landscape, where it has no
    /// side insets. Of the iPhones iOS 27 supports, it leaves the toolbar
    /// the least room.
    private static let narrowestLandscapeWidth: CGFloat = 667

    private func width(_ pointerMode: PointerMode, _ typeSize: DynamicTypeSize, _ weight: LegibilityWeight) -> CGFloat {
        let toolbar = DesktopToolbar(pointerMode: pointerMode, startTyping: {}, switchPointerMode: {},
                                     openSharing: {}, openControls: {}, disconnect: {})
            .environment(\.dynamicTypeSize, typeSize)
            .environment(\.legibilityWeight, weight)
        return UIHostingController(rootView: toolbar).sizeThatFits(in: UIView.layoutFittingExpandedSize).width
    }

    /// Its labels stop growing at the largest standard size, so it keeps
    /// them at the accessibility sizes too.
    @Test(arguments: PointerMode.allCases, [LegibilityWeight.regular, .bold])
    func fitsTheNarrowestIPhoneInLandscapeAtEveryTextSize(_ pointerMode: PointerMode, _ weight: LegibilityWeight) {
        for typeSize in DynamicTypeSize.allCases {
            #expect(width(pointerMode, typeSize, weight) <= Self.narrowestLandscapeWidth, "\(typeSize)")
        }
    }
}
