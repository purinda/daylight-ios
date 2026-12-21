import SwiftUI

/// "Looking for Macs on this network…", alone in the middle of Macs
/// (MacsLoading).
struct LookingForMacs: View {
    var body: some View {
        // Scrolls only when large text doesn't fit.
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text("Looking for Macs on this network…")
                        .daylightFont(.body)
                        .foregroundStyle(Color(.text))
                    Text("Keep Daylight open on your Mac with Host This Mac turned on.")
                        .daylightFont(.subheadline)
                        .foregroundStyle(Color(.detail))
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
                .padding(.bottom, 140)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                .accessibilityElement(children: .combine)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// The same, in one line under On This Network, while other sections
/// list Macs.
struct LookingRow: View {
    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text("Looking for Macs on this network…")
                .daylightFont(.subheadline)
                .foregroundStyle(Color(.detail))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .accessibilityElement(children: .combine)
    }
}

/// No Macs Found, with what to check, Try Again and Enter Address
/// (MacsEmpty).
struct NoMacsFoundCard: View {
    let device: DeviceKind
    let tryAgain: () -> Void
    let enterAddress: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            SearchingDisplayIcon()
                .foregroundStyle(Color(.detail))
            Text("No Macs Found")
                .daylightFont(.cardTitle)
                .foregroundStyle(Color(.text))
                .accessibilityAddTraits(.isHeader)
            Text("Make sure your Mac is on the same Wi‑Fi as this \(device.rawValue), with Daylight open and Host This Mac turned on.")
                .daylightFont(.subheadline)
                .foregroundStyle(Color(.detail))
            Button("Try Again", action: tryAgain)
                .buttonStyle(.pill(padding: 28))
                .padding(.top, 6)
            Button("Enter Address…", action: enterAddress)
                .buttonStyle(.text)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(EdgeInsets(top: 28, leading: 20, bottom: 18, trailing: 20))
        .card()
    }
}

/// Local Network Is Off, with Open Settings: the whole of On This Network
/// when nothing else is on screen (LocalDenied), or one row above the
/// account's Macs (MacsLocalOff).
struct LocalNetworkOff: View {
    let isFullCard: Bool
    let openSettings: () -> Void

    var body: some View {
        if isFullCard {
            VStack(spacing: 10) {
                SymbolIcon("wifi.slash", size: 34, box: 44, weight: .light)
                    .foregroundStyle(Color(.detail))
                Text("Local Network Is Off")
                    .daylightFont(.cardTitle)
                    .foregroundStyle(Color(.text))
                    .accessibilityAddTraits(.isHeader)
                Text("Daylight needs Local Network access to find and pair with your Macs. Turn on Local Network for Daylight in Settings.")
                    .daylightFont(.subheadline)
                    .foregroundStyle(Color(.detail))
                Button("Open Settings", action: openSettings)
                    .buttonStyle(.pill(padding: 28))
                    .padding(.top, 6)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(EdgeInsets(top: 28, leading: 20, bottom: 18, trailing: 20))
            .card()
        } else {
            HStack(alignment: .top, spacing: 12) {
                SymbolIcon("wifi.slash", size: 22, box: 28)
                    .foregroundStyle(Color(.detail))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Local Network Is Off")
                        .daylightFont(.headline)
                        .foregroundStyle(Color(.text))
                    Text("Turn on Local Network for Daylight in Settings to find and pair with Macs on this Wi‑Fi.")
                        .daylightFont(.subheadline)
                        .foregroundStyle(Color(.detail))
                    Button("Open Settings", action: openSettings)
                        .buttonStyle(.text(.subheadline.weight(.semibold), padding: 0))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
            .card()
        }
    }
}

/// The canvas's display with a magnifying glass, for No Macs Found. No
/// system symbol draws it.
struct SearchingDisplayIcon: View {
    @ScaledMetric(relativeTo: .title3) private var size: CGFloat = 44

    var body: some View {
        SearchingDisplay()
            .stroke(style: StrokeStyle(lineWidth: 1.4 * size / 24, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    /// Drawn on the canvas's 24-point grid.
    private struct SearchingDisplay: Shape {
        func path(in rect: CGRect) -> Path {
            let scale = rect.width / 24
            var path = Path()
            path.addRoundedRect(in: CGRect(x: 3, y: 4, width: 18, height: 12), cornerSize: CGSize(width: 1.5, height: 1.5))
            path.move(to: CGPoint(x: 8.5, y: 20))
            path.addLine(to: CGPoint(x: 15.5, y: 20))
            path.move(to: CGPoint(x: 12, y: 16))
            path.addLine(to: CGPoint(x: 12, y: 20))
            path.addEllipse(in: CGRect(x: 11 - 2.6, y: 9.5 - 2.6, width: 5.2, height: 5.2))
            path.move(to: CGPoint(x: 13, y: 11.5))
            path.addLine(to: CGPoint(x: 15, y: 13.5))
            return path.applying(CGAffineTransform(scaleX: scale, y: scale).translatedBy(x: rect.minX / scale, y: rect.minY / scale))
        }
    }
}
