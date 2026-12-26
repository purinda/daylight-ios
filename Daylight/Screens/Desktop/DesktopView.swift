import SwiftUI

/// The Mac's desktop (section 4.4): the Mac's picture, or the artwork for a
/// session with none, as the sample data's. Over it are the toolbar, which
/// hides a few seconds after its last use, and its sheets; the keyboard,
/// with its key row, takes the toolbar's place while it is up and the
/// picture shrinks to the space above it. On iPhone the desktop holds
/// landscape while it is open.
struct DesktopView: View {
    let model: AppModel
    @Bindable var chrome: DesktopChrome
    /// Holds landscape on iPhone while the desktop is on screen.
    let orientation: any OrientationHolding
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// The touches on the Mac's picture and the mouse over it, and how far
    /// the picture is pinched.
    @State private var pointing = DesktopPointing()
    /// The on-screen keyboard and one joined to this device.
    @State private var keys = DesktopKeys()

    private var isOpen: Bool {
        if case .connected = model.connection { true } else { false }
    }

    private var canShare: Bool {
        #if DAYLIGHT_REFERENCE_STREAM && DAYLIGHT_SESSION_DIAGNOSTICS
        if model.trace.benchmark != nil { return false }
        #endif
        return mac?.kind != .sunshine
    }

    /// Whether the desktop is open with no sheet or alert over it.
    private var isInFront: Bool {
        isOpen && !chrome.isSheetUp && !chrome.showsDisplays && model.accountAlert == nil
            && model.displays?.switching == nil && model.displays?.failed == nil
    }

    var body: some View {
        ZStack(alignment: .top) {
            DesktopBackdrop(desktop: model.desktop, isOpen: isOpen, macName: macName)
                .magnified(pointing.magnification)
                // Touches are taken in the space the picture has when it is
                // whole, which a pinch doesn't change, so that a finger is
                // over what it looks to be over.
                .overlay {
                    if isOpen, let desktop = model.desktop {
                        DesktopTouchSurface(pointing: pointing, picture: desktop.pictureSize,
                                            mode: model.desktopPointerMode, takesMouse: model.device == .iPad,
                                            arrowHidesIn: pointing.arrowHidesIn)
                            .allowsHitTesting(isInFront)
                            .accessibilityHidden(true)
                    }
                }
                .ignoresSafeArea(.container)
            // A sheet covers the toolbar, which shows again as it goes.
            if chrome.sheet == nil {
                if chrome.showsToolbar {
                    DesktopToolbar(pointerMode: model.desktopPointerMode,
                                   startTyping: { chrome.startTyping() },
                                   switchPointerMode: switchPointerMode,
                                   openSharing: canShare ? { chrome.open(.sharing) } : nil,
                                   openDisplays: model.displays?.canChoose == true ? { chrome.openDisplays() } : nil,
                                   showsDisplays: chrome.showsDisplays,
                                   openControls: { chrome.open(.controls) },
                                   disconnect: { model.disconnect() })
                        .padding(.top, 10)
                        .clearOfWindowControls()
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                } else if isOpen, !chrome.isTyping {
                    ToolbarGrabber { chrome.showToolbar() }
                        .clearOfWindowControls()
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let displays = model.displays, let notice = displays.notice {
                DisplayNotice(notice: notice)
                    .task(id: notice) {
                        do { try await Task.sleep(for: .seconds(2)) } catch { return }
                        if displays.notice == notice { displays.dismissNotice() }
                    }
            } else if chrome.showsHint {
                DesktopHint()
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .overlayPreferenceValue(DisplayButtonAnchor.self) { anchor in
            if let displays = model.displays {
                if chrome.showsDisplays, displays.canChoose, let anchor {
                    DisplayMenu(displays: displays, anchor: anchor, close: chrome.closeDisplays)
                } else if let id = displays.switching, let title = displays.title(id) {
                    DisplayProgress(title: title)
                }
            }
        }
        .onChange(of: model.displays?.canChoose) { _, available in
            if available != true { chrome.closeDisplays() }
        }
        .onChange(of: model.displays?.active) { previous, current in
            guard let previous, previous != 0, let current, current != 0 else { return }
            pointing.resetViewport()
        }
        .alert("Couldn’t switch displays", isPresented: Binding(
            get: { model.displays?.failed != nil },
            set: { if !$0 { model.displays?.dismissFailure() } }
        ), presenting: model.displays?.failed) { id in
            Button("OK", role: .cancel) {}
            Button("Try Again") { model.displays?.choose(id) }
        } message: { _ in
            if let displays = model.displays, let title = displays.title(displays.active) {
                Text("Still showing \(title).")
            }
        }
        .background {
            HardwareKeyboard(keys: keys, isReading: isInFront && !chrome.isTyping)
                .frame(width: 1, height: 1)
                .accessibilityHidden(true)
            DesktopKeyboard(isTyping: chrome.isTyping,
                            keys: keys,
                            row: KeyRowView(row: chrome.keyRow, kind: mac?.kind ?? .mac,
                                            press: { keys.type(chrome.press($0)) },
                                            toggle: { chrome.toggle($0) },
                                            toggleFunctionKeys: { chrome.toggleFunctionKeys() },
                                            hideKeyboard: { chrome.stopTyping() }),
                            type: { keys.type(chrome.type($0)) },
                            deleteBackward: { keys.type(chrome.press(.delete)) },
                            keyboardGone: { chrome.stopTyping() })
                .frame(width: 1, height: 1)
                .accessibilityHidden(true)
        }
        .animation(.easeInOut(duration: 0.25), value: chrome.showsToolbar)
        .animation(.easeInOut(duration: 0.25), value: chrome.showsHint)
        .animation(.easeInOut(duration: 0.25), value: chrome.sheet)
        .persistentSystemOverlays(.hidden)
        .sheet(item: $chrome.sheet, onDismiss: { chrome.sheetClosed() }) { sheet in
            Group {
                switch sheet {
                case .sharing:
                    SharingSheet(sharing: model.sharing, macName: macName, device: model.device)
                case .controls:
                    TouchControlsSheet(pointerMode: model.desktopPointerMode) { model.switchDesktopPointerMode(to: $0) }
                }
            }
            .onAppear { chrome.sheetShown() }
        }
        .onAppear {
            orientation.holdLandscape()
            if isOpen { chrome.opened() } else { chrome.close() }
            pointing.send = { [model] in model.send($0) }
            if isOpen { pointing.follow(model.desktop?.pictures) }
            keys.send = { [model] in model.send($0) }
            keys.takeLatched = { [chrome] in chrome.takeLatched() }
            keys.isInFront = isInFront
        }
        .onDisappear {
            chrome.desktopGone()
            pointing.close()
            keys.isInFront = false
            orientation.release()
        }
        .onChange(of: isOpen) { _, isOpen in
            if !isOpen {
                chrome.close()
                pointing.close()
            }
        }
        // Nothing stays held on the Mac under a sheet or an alert, or once
        // the app has left the front: Command-Tab goes to iOS, and with it
        // the moment Command comes up.
        .onChange(of: isInFront) { _, isInFront in
            keys.isInFront = isInFront
            if !isInFront { pointing.letGo() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                pointing.letGo()
                keys.letGo()
            }
        }
        // A toolbar that hides is hard to find with VoiceOver or Switch
        // Control, so it stays while either runs.
        .onChange(of: voiceOver || switchControl, initial: true) { _, holds in
            chrome.holdsToolbar = holds
        }
    }

    /// The computer whose desktop this is.
    private var mac: MacSummary? {
        switch model.connection {
        case .connecting(let mac), .connected(let mac), .ended(let mac): mac
        case .idle: nil
        }
    }

    private var macName: String { mac?.name ?? "" }

    private func switchPointerMode() {
        model.switchDesktopPointerMode(to: model.desktopPointerMode == .trackpad ? .touch : .trackpad)
        chrome.used()
    }
}

/// The toolbar over the desktop: Keyboard, Pointer mode, Clipboard & Files,
/// Display (when available), Touch Controls and Disconnect. Each button has its name under its
/// symbol, unless the toolbar doesn't fit the width it has that way, as in
/// a narrow iPad window: then it shows its symbols alone. Like the system's
/// bars, its labels stop growing at the largest standard text size, and
/// each shows in the large content viewer beyond that.
struct DesktopToolbar: View {
    let pointerMode: PointerMode
    let startTyping: () -> Void
    let switchPointerMode: () -> Void
    /// Nil for a computer that can't share, which has no Clipboard & Files.
    let openSharing: (() -> Void)?
    var openDisplays: (() -> Void)?
    var showsDisplays = false
    let openControls: () -> Void
    let disconnect: () -> Void

    /// What the toolbar's buttons show.
    enum Form: Hashable {
        case names
        /// Symbols alone, each on a button this wide.
        case symbols(width: CGFloat)

        /// The first that fits is shown.
        static let widestFirst: [Form] = [.names, .symbols(width: 48), .symbols(width: 44)]

        /// The pointer button's symbol. Its name says which mode is on, so
        /// without one the symbol does.
        func pointerSymbol(for mode: PointerMode) -> String {
            switch (self, mode) {
            case (.symbols, .touch): "hand.tap"
            case (.symbols, .trackpad), (.names, _): "cursorarrow"
            }
        }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(Form.widestFirst, id: \.self) { bar($0) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Desktop controls"))
    }

    private func bar(_ form: Form) -> some View {
        HStack(spacing: 2) {
            ToolbarButton(form: form, title: Text("Keyboard"), symbol: "keyboard", width: 76, action: startTyping)
            ToolbarButton(form: form, title: Text(pointerMode.name),
                          spokenName: Text("Pointer mode: \(pointerMode.name)"),
                          symbol: form.pointerSymbol(for: pointerMode), width: 76, action: switchPointerMode)
            if let openSharing {
                ToolbarButton(form: form, title: Text("Clipboard & Files"), symbol: "clipboard", width: 104,
                              action: openSharing)
            }
            if let openDisplays {
                ToolbarButton(form: form, title: Text("Display"), symbol: "display", width: 76,
                              showsChevron: true, action: openDisplays)
                    .background(.white.opacity(showsDisplays ? 0.18 : 0), in: RoundedRectangle(cornerRadius: 18))
                    .anchorPreference(key: DisplayButtonAnchor.self, value: .bounds) { $0 }
            }
            ToolbarButton(form: form, title: Text("Controls"), symbol: "hand.raised", width: 76,
                          action: openControls)
            Rectangle()
                .fill(.white.opacity(0.27))
                .frame(width: 1)
                .padding(.vertical, 16)
                .padding(.horizontal, 2)
                .accessibilityHidden(true)
            ToolbarButton(form: form, title: Text("Disconnect"), symbol: "power", width: 80, action: disconnect)
        }
        .padding(4)
        .fixedSize()
        .background {
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            shape
                .fill(LinearGradient(colors: [Color(white: 0x3D / 255), Color(white: 0x22 / 255)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay { shape.strokeBorder(.white.opacity(0.29), lineWidth: 0.7) }
                .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
        }
    }
}

/// A button in the desktop's toolbar: a symbol over its name, or alone.
private struct ToolbarButton: View {
    let form: DesktopToolbar.Form
    let title: Text
    /// What VoiceOver reads, if not the title.
    var spokenName: Text?
    let symbol: String
    /// How wide the button is with its name.
    let width: CGFloat
    var showsChevron = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            label
                .foregroundStyle(.white)
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(ToolbarButtonStyle())
        .accessibilityLabel(spokenName ?? title)
        .accessibilityShowsLargeContentViewer {
            Image(systemName: symbol)
            title
        }
    }

    @ViewBuilder
    private var label: some View {
        let icon = SymbolIcon(symbol, size: 19, box: 22, relativeTo: .caption2)
            .overlay(alignment: .trailing) {
                if showsChevron {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .offset(x: 10)
                        .accessibilityHidden(true)
                }
            }
        switch form {
        case .names:
            VStack(spacing: 4) {
                icon
                title
                    .daylightFont(.caption2)
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
            .frame(minWidth: width, minHeight: 52)
        case .symbols(let width):
            icon.frame(minWidth: width, minHeight: 48)
        }
    }
}

private struct ToolbarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(.white.opacity(configuration.isPressed ? 0.18 : 0))
            }
    }
}

/// What stays at the top while the toolbar is hidden, to bring it back.
private struct ToolbarGrabber: View {
    let show: () -> Void

    var body: some View {
        Button(action: show) {
            Capsule()
                .fill(.white.opacity(0.75))
                .frame(width: 36, height: 5)
                .shadow(color: .black.opacity(0.5), radius: 2)
                .frame(width: 88, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Show Controls"))
    }
}

private extension View {
    /// Centres a view across the top, clear of iPad's window controls,
    /// which sit in a top corner of a window that doesn't fill the screen.
    /// It takes the window's width and no more, even if the view is wider,
    /// so that what lies behind it keeps the window's size.
    @ViewBuilder
    func clearOfWindowControls() -> some View {
        if #available(iOS 26, *) {
            frame(minWidth: 0, maxWidth: .infinity)
                .containerCornerOffset(.horizontal, sizeToFit: true)
        } else {
            frame(minWidth: 0, maxWidth: .infinity)
        }
    }
}

/// "Drag with two fingers to scroll · Pinch to zoom", when the desktop
/// opens.
private struct DesktopHint: View {
    var body: some View {
        Text("Drag with two fingers to scroll · Pinch to zoom")
            .daylightFont(.footnote)
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.vertical, 8)
            .padding(.horizontal, 14)
            .background {
                let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
                shape
                    .fill(Color(white: 0x22 / 255).opacity(0.92))
                    .overlay { shape.strokeBorder(.white.opacity(0.22), lineWidth: 0.7) }
            }
            .padding(.horizontal, 16)
            // 62 points above the screen's bottom edge, as on the board,
            // where the home indicator takes 21.
            .padding(.bottom, 41)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .allowsHitTesting(false)
    }
}

#Preview("Desktop") {
    RootView(model: Scenario.desktop.makeModel(), navigation: Scenario.desktop.makeNavigation())
}

#Preview("Session ended") {
    RootView(model: Scenario.sessionEnded.makeModel(), navigation: Scenario.sessionEnded.makeNavigation())
}
