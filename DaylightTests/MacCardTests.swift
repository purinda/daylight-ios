import SwiftUI
import Testing
import UIKit
@testable import Daylight

/// What a touch on Macs reaches, card by card.
@MainActor
struct MacCardTests {
    /// The width of a card's column: on an iPad, where it is as wide as it
    /// gets, and on a 402-point iPhone.
    nonisolated static let columns: [CGFloat] = [Layout.readableWidth, 402]

    /// A Mac's picture is taller than the room its card gives it, more so
    /// the wider the card. What doesn't show of it must not take the touches
    /// meant for the card above, whose button is at its bottom.
    @Test(arguments: columns)
    func aCardLeavesTheTouchesOnTheCardAboveIt(_ width: CGFloat) async throws {
        let above = UIView()
        let cards = VStack(spacing: 12) {
            StandInCard(view: above)
                .frame(height: 200)
            MacCardView(card: MacCard(id: SampleMacs.studioID, name: "Studio Mac",
                                      status: .notPaired(hostName: "studio.local")),
                        isLarge: true, pair: {}, connect: {}, pairAgain: {})
        }
        .padding(.horizontal, 16)
        .frame(maxHeight: .infinity, alignment: .top)
        let (window, _) = try window(showing: cards, size: CGSize(width: width, height: 700))
        defer { window.isHidden = true }
        try await until { above.window != nil && above.bounds.height == 200 }

        let missed = stride(from: 2, to: 200, by: 4).filter { y in
            window.hitTest(above.convert(CGPoint(x: above.bounds.midX, y: y), to: window), with: nil) !== above
        }
        #expect(missed.isEmpty, "touches \(missed) points down the card above didn't reach it")
    }
}

/// A view in place of a card, so a test can tell whether a touch reaches it.
private struct StandInCard: UIViewRepresentable {
    let view: UIView

    func makeUIView(context: Context) -> UIView { view }
    func updateUIView(_ view: UIView, context: Context) {}
}
