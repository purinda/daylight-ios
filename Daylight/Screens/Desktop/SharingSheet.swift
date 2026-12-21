import QuickLook
import SwiftUI

/// Clipboard & Files (Sharing): what the Mac allows this device to share,
/// Paste to Mac, which uses the system paste button (A10), Send a File,
/// which uses the document picker (A11), and the files on their way or
/// arrived. Each card shows what the Mac allows and says what it doesn't.
/// While the Mac hasn't said, allows nothing or can't be reached, or once
/// sharing has stopped, a message takes the cards' place.
struct SharingSheet: View {
    /// Nil once the session has ended, as the sheet goes.
    let sharing: DesktopSharing?
    let macName: String
    let device: DeviceKind
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var picksFile = false
    @State private var preview: URL?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let sharing {
                    content(sharing)
                }
            }
            .background(Color(.panel))
            .navigationTitle("Clipboard & Files")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        // A sheet in landscape too, over the desktop, rather than the whole
        // screen.
        .presentationCompactAdaptation(.none)
        .fileImporter(isPresented: $picksFile, allowedContentTypes: [.item]) { result in
            if case .success(let url) = result {
                sharing?.sendFile(at: url)
            }
        }
        .quickLookPreview($preview)
    }

    private func content(_ sharing: DesktopSharing) -> some View {
        VStack(spacing: 0) {
            switch sharing.status {
            case .checking:
                checking
            case .allowed(let permissions) where permissions.isEmpty:
                // Pending approval: proposed wording, not yet in the design.
                SharingMessage(Text("Sharing is off for this \(device.rawValue). Change access in Paired Devices on \(macName)."))
                earlierFiles(sharing)
            case .unreachable:
                // Pending approval: proposed wording, not yet in the design.
                SharingMessage(text: Text("Couldn’t reach sharing on \(macName). Check the connection and try again. Your desktop is still connected.")) {
                    Button("Try Again", action: sharing.retry)
                        .buttonStyle(.pill(.medium, .secondary, padding: nil))
                }
                earlierFiles(sharing)
            case .stopped:
                // Pending approval: proposed wording, not yet in the design.
                SharingMessage(Text("Sharing stopped. The desktop stays connected. Reconnect to share again."))
                earlierFiles(sharing)
            case .allowed(let permissions):
                summary(permissions)
                    .daylightFont(.footnote)
                    .foregroundStyle(Color(.detail))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                columns {
                    if !permissions.isDisjoint(with: [.textToMac, .textFromMac]) {
                        clipboard(permissions, sharing)
                    }
                    // Files from the Mac show here as they arrive.
                    if !permissions.isDisjoint(with: [.filesToMac, .filesFromMac]) || !sharing.transfers.isEmpty {
                        files(permissions, sharing)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: Layout.readableWidth)
        .frame(maxWidth: .infinity)
        .padding(.bottom, 24)
    }

    /// Until the Mac says what it allows.
    private var checking: some View {
        HStack(spacing: 10) {
            ProgressView()
            // Pending approval: proposed wording, not yet in the design.
            Text("Checking permissions with \(macName)…")
                .daylightFont(.subheadline)
                .foregroundStyle(Color(.detail))
        }
        .padding(.horizontal, 16)
        .padding(.top, 24)
        .accessibilityElement(children: .combine)
    }

    /// The files from earlier in the session, under a message in the
    /// cards' place, so those that arrived can still be shown.
    @ViewBuilder
    private func earlierFiles(_ sharing: DesktopSharing) -> some View {
        if !sharing.transfers.isEmpty {
            files(nil, sharing)
                .padding(.horizontal, 16)
                .padding(.top, 16)
        }
    }

    /// What the Mac allows, over the cards: all of it, as on the board, or
    /// some, with where to change it.
    @ViewBuilder
    private func summary(_ permissions: SharingPermissions) -> some View {
        if permissions == .all {
            Text("\(macName) allows clipboard and files both ways for this \(device.rawValue).")
        } else {
            // Pending approval: proposed wording, not yet in the design.
            VStack(spacing: 2) {
                Text("\(macName) allows some sharing for this \(device.rawValue).")
                Text("Change access for this \(device.rawValue) in Paired Devices on \(macName).")
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// Two columns, as on the board, or one at the accessibility sizes.
    private var columns: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 16))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
    }

    private func clipboard(_ permissions: SharingPermissions, _ sharing: DesktopSharing) -> some View {
        SharingCard(title: "Clipboard", spacing: 10) {
            if permissions.contains(.textFromMac) {
                Text("Text you copy on \(macName) is ready to paste on this \(device.rawValue).")
                    .daylightFont(.subheadline)
                    .foregroundStyle(Color(.text))
            } else {
                // Pending approval: proposed wording, not yet in the design.
                NotAllowed(Text("Text you copy on \(macName) stays on \(macName)."))
            }
            if permissions.contains(.textToMac) {
                PasteToMacButton { sharing.pasteToMac($0) }
                Text("Sends the text on this \(device.rawValue)’s clipboard to \(macName).")
                    .daylightFont(.footnote)
                    .foregroundStyle(Color(.detail))
            } else {
                // Pending approval: proposed wording, not yet in the design.
                NotAllowed(Text("\(macName) doesn’t accept text from this \(device.rawValue)."))
            }
        }
    }

    /// The Files card, with Send a File where the Mac allows it, or where
    /// files from the Mac go where it allows only those, or only the
    /// transfers under a message.
    private func files(_ permissions: SharingPermissions?, _ sharing: DesktopSharing) -> some View {
        SharingCard(title: "Files", spacing: 8) {
            if permissions?.contains(.filesToMac) == true {
                Button {
                    picksFile = true
                } label: {
                    HStack(spacing: 8) {
                        SymbolIcon("arrow.up", size: 17, box: 20, weight: .semibold, relativeTo: .headline)
                        Text("Send a File…")
                    }
                }
                .buttonStyle(.pill(.medium, .tinted, padding: nil))
                Text("Choose a file of 8 GB or less.")
                    .daylightFont(.footnote)
                    .foregroundStyle(Color(.detail))
            } else if let permissions {
                if permissions.contains(.filesFromMac) {
                    // Pending approval: proposed wording, not yet in the design.
                    Text("Files from \(macName) are saved in Files.")
                        .daylightFont(.subheadline)
                        .foregroundStyle(Color(.text))
                }
                // Pending approval: proposed wording, not yet in the design.
                NotAllowed(Text("\(macName) doesn’t accept files from this \(device.rawValue)."))
            }
            ForEach(sharing.transfers) { transfer in
                // Under a message, nothing is above the first file.
                TransferRow(transfer: transfer, macName: macName,
                            divided: permissions != nil || transfer.id != sharing.transfers.first?.id,
                            cancel: { sharing.cancel(transfer.id) },
                            show: { preview = transfer.savedAt })
            }
        }
    }
}

/// A card that says where sharing stands, with anything that can be done
/// about it, in place of Clipboard and Files.
private struct SharingMessage<Action: View>: View {
    let text: Text
    @ViewBuilder let action: Action

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            text
                .daylightFont(.subheadline)
                .foregroundStyle(Color(.text))
                .frame(maxWidth: .infinity, alignment: .leading)
            action
        }
        .padding(14)
        .card(cornerRadius: 13)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

extension SharingMessage where Action == EmptyView {
    init(_ text: Text) {
        self.init(text: text) { EmptyView() }
    }
}

/// What the Mac doesn't allow, in a card's place for it.
private struct NotAllowed: View {
    let text: Text

    init(_ text: Text) {
        self.text = text
    }

    var body: some View {
        text
            .daylightFont(.subheadline)
            .foregroundStyle(Color(.detail))
    }
}

/// A card under its heading, as Clipboard and Files are.
private struct SharingCard<Content: View>: View {
    let title: LocalizedStringKey
    let spacing: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: title, top: 0, bottom: 7, inset: 4)
            VStack(alignment: .leading, spacing: spacing) {
                content
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(cornerRadius: 13)
        }
        .frame(maxWidth: .infinity)
    }
}

/// A file on its way, with its progress and a cancel button, one that
/// arrived, with Show, or one that didn't, saying why.
private struct TransferRow: View {
    let transfer: FileTransfer
    let macName: String
    /// Whether a line parts the file from what's above it in the card.
    let divided: Bool
    let cancel: () -> Void
    let show: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: transfer.name)
                    .daylightFont(.subheadline)
                    .foregroundStyle(Color(.text))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if case .moving(let fraction) = transfer.state {
                    ProgressBar(fraction: fraction)
                        .padding(.top, 5)
                        .padding(.bottom, 4)
                }
                status
                    .daylightFont(.footnote)
                    .foregroundStyle(Color(.detail))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            if case .moving = transfer.state {
                Button(action: cancel) {
                    SymbolIcon("xmark", size: 15, box: 18, weight: .semibold, relativeTo: .subheadline)
                        .foregroundStyle(Color(.detail))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Cancel transfer of \(transfer.name)"))
            } else if transfer.direction == .receiving, transfer.savedAt != nil {
                Button("Show", action: show)
                    .buttonStyle(.text(.subheadline.weight(.medium), padding: 6))
            }
        }
        .padding(.top, divided ? 8 : 0)
        .overlay(alignment: .top) {
            if divided {
                Rectangle()
                    .fill(Color(.line))
                    .frame(height: 1)
            }
        }
    }

    /// What the boards say of a file, "Sending · 62%" and "Received ·
    /// Saved in Files", the same of a file going the other way, and how
    /// one that didn't arrive ended.
    private var status: Text {
        switch (transfer.direction, transfer.state) {
        case (.sending, .moving(let fraction)):
            Text("Sending · \(fraction, format: .percent.precision(.fractionLength(0)))")
        // Pending approval: proposed wording, not yet in the design.
        case (.receiving, .moving(let fraction)):
            Text("Receiving · \(fraction, format: .percent.precision(.fractionLength(0)))")
        // Pending approval: proposed wording, not yet in the design.
        case (.sending, .done):
            Text("Sent to \(macName)")
        case (.receiving, .done):
            Text("Received · Saved in Files")
        // Pending approval: proposed wording, not yet in the design.
        case (_, .cancelled):
            Text("Cancelled")
        // Pending approval: proposed wording, not yet in the design.
        case (.sending, .failed):
            // Sent again with Send a File…, as the row doesn't keep the file.
            Text("Couldn’t send. Send it again.")
        // Pending approval: proposed wording, not yet in the design.
        case (.receiving, .failed):
            Text("Couldn’t receive. Send it again from \(macName).")
        // Pending approval: proposed wording, not yet in the design.
        case (_, .declined):
            Text("Declined by \(macName)")
        }
    }
}

/// How much of a file has arrived. The status under it says the same, so
/// VoiceOver skips it.
private struct ProgressBar: View {
    let fraction: Double

    var body: some View {
        Capsule()
            .fill(Color(.line))
            .frame(height: 4)
            .overlay(alignment: .leading) {
                GeometryReader { bar in
                    Capsule()
                        .fill(Color(.button))
                        .frame(width: bar.size.width * min(max(fraction, 0), 1))
                }
            }
            .accessibilityHidden(true)
    }
}

#Preview("Clipboard & Files") {
    RootView(model: Scenario.sharing.makeModel(), navigation: Scenario.sharing.makeNavigation())
}
