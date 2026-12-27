import SwiftUI

extension EnvironmentValues {
    /// Previews and screen renders can supply a display the simulator lacks.
    @Entry var pictureDisplay: PictureDisplay?
}

/// A paired Mac's settings (MacDetail): its picture, kept on this device
/// for the Mac, and Forget. Changes apply as they are made.
struct MacSettingsView: View {
    let model: AppModel
    let id: MacID
    let forget: () -> Void
    /// The Mac as last seen paired, so the page keeps its content while it
    /// closes after Forget.
    @State private var lastSeen: MacSummary?
    @State private var draft: BitrateDraft
    @FocusState private var typingMbps: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.pictureDisplay) private var pictureDisplay
    @ScaledMetric(relativeTo: .body) private var artSize: CGFloat = 56
    @ScaledMetric(relativeTo: .footnote) private var pickerWidth: CGFloat = 190
    @ScaledMetric(relativeTo: .body) private var fieldWidth: CGFloat = 64
    @ScaledMetric(relativeTo: .body) private var fieldHeight: CGFloat = 32

    init(model: AppModel, id: MacID, forget: @escaping () -> Void) {
        self.model = model
        self.id = id
        self.forget = forget
        _lastSeen = State(initialValue: model.pairedMac(id))
        _draft = State(initialValue: BitrateDraft(model.pictureSettings(for: id).bitrate))
    }

    private var mac: MacSummary? { model.pairedMac(id) ?? lastSeen }
    private var settings: PictureSettings { model.pictureSettings(for: id) }
    private var isManual: Bool { settings.bitrate != .automatic }
    private var frameRate: Int {
        guard let mac else { return PictureSettings.frameRate }
        return (pictureDisplay ?? .current).frameRate(for: settings, kind: mac.kind, local: mac.hostName != nil)
    }

    var body: some View {
        ScrollView {
            if let mac {
                VStack(spacing: 0) {
                    header(mac)
                    picture
                    rememberLastScreen
                    forgetRow(mac)
                }
                .frame(maxWidth: Layout.readableWidth)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 24)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(.panel))
        .navigationTitle(mac?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The number pad has no key that closes it.
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { typingMbps = false }
            }
        }
        .onChange(of: model.pairedMac(id)) { _, mac in
            if let mac { lastSeen = mac }
        }
        // What's typed is saved when typing ends: on leaving the field, or
        // this page or Settings while typing.
        .onChange(of: typingMbps) { _, typing in
            if !typing { model.finishTypingBitrate(&draft, for: id) }
        }
        .onDisappear {
            model.finishTypingBitrate(&draft, for: id)
        }
    }

    private func header(_ mac: MacSummary) -> some View {
        HStack(spacing: 12) {
            MacArtwork(cornerRadius: 12, lastScreen: model.lastScreens.image(for: id))
                .frame(width: artSize, height: artSize)
            VStack(alignment: .leading, spacing: 2) {
                Text(mac.name)
                    .daylightFont(.headline)
                    .foregroundStyle(Color(.text))
                Group {
                    if let hostName = mac.hostName {
                        Text("Paired · \(hostName)")
                    } else {
                        Text("Paired")
                    }
                }
                .daylightFont(.subheadline)
                .foregroundStyle(Color(.detail))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .card()
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .accessibilityElement(children: .combine)
    }

    // MARK: Picture

    private var picture: some View {
        VStack(spacing: 0) {
            SettingsSection(title: "Picture", top: 22) {
                NavigationLink(value: SettingsPage.resolution(id)) {
                    SettingsRow(showsChevron: true) {
                        LabeledValue(Text("Resolution"), value: Text(settings.resolution.name))
                    }
                }
                .buttonStyle(.settingsRow)
                RowDivider()
                bitrateRow
                if isManual {
                    RowDivider()
                    mbpsRow
                }
            }
            if !isManual {
                Footnote(Text("Daylight uses the resolution and recent network conditions to suggest a bitrate for the next connection."),
                         top: 7)
            } else if draft.bitrate == nil {
                Footnote(Text("Enter whole Mbps from 5 to 150.").foregroundStyle(Color(.warning)), top: 7)
            }
            Footnote(Text(settings.summary(frameRate: frameRate)).monospacedDigit(), top: 7)
        }
    }

    private var bitrateRow: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return SettingsRow(minHeight: 52) {
            layout {
                Text("Bitrate")
                    .frame(maxWidth: stacked ? nil : .infinity, alignment: .leading)
                Picker("Bitrate", selection: bitrateChoice) {
                    Text("Automatic").tag(BitrateChoice.automatic)
                    Text("Manual").tag(BitrateChoice.manual)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: stacked ? nil : pickerWidth)
            }
        }
    }

    private var mbpsRow: some View {
        SettingsRow {
            HStack(spacing: 8) {
                // The field carries the label and range for VoiceOver.
                Text("Mbps")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
                Text("5–150")
                    .daylightFont(.subheadline)
                    .foregroundStyle(Color(.detail))
                    .accessibilityHidden(true)
                TextField(text: $draft.text, prompt: nil) {
                    Text("Mbps")
                }
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .focused($typingMbps)
                .padding(.horizontal, 8)
                .frame(width: fieldWidth, height: fieldHeight)
                .background(Color(.field), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color(.line), lineWidth: 1)
                }
                .accessibilityHint(Text("Enter whole Mbps from 5 to 150."))
            }
        }
    }

    private enum BitrateChoice: Hashable {
        case automatic
        case manual
    }

    /// Automatic or Manual. Manual starts from what was typed, if valid.
    private var bitrateChoice: Binding<BitrateChoice> {
        Binding(get: { isManual ? .manual : .automatic },
                set: { choice in
                    switch choice {
                    case .automatic:
                        typingMbps = false
                        model.setBitrate(.automatic, for: id)
                    case .manual:
                        model.setBitrate(draft.chooseManual(), for: id)
                    }
                })
    }

    private var rememberLastScreen: some View {
        SettingsSection(title: nil, footer: Text("Save a thumbnail on this \(model.device.rawValue) after each session. Turn this off to delete it.")) {
            SettingsRow {
                Toggle("Remember Last Screen", isOn: Binding(
                    get: { model.lastScreens.enabled(for: id) },
                    set: { model.lastScreens.setEnabled($0, for: id) }
                ))
                .tint(Color(.button))
            }
        }
    }

    // MARK: Forget

    private func forgetRow(_ mac: MacSummary) -> some View {
        SettingsSection(title: nil, top: 26) {
            Button(action: forget) {
                SettingsRow { Text("Forget \(mac.name)…").foregroundStyle(Color(.warning)) }
            }
            .buttonStyle(.settingsRow)
        }
    }
}
