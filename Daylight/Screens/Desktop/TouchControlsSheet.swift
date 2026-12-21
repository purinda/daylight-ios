import SwiftUI

/// Touch Controls (Gestures): what each gesture does in the pointer mode
/// chosen at the top, which switches this desktop's mode.
struct TouchControlsSheet: View {
    let pointerMode: PointerMode
    let switchPointerMode: @MainActor (PointerMode) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var pickerWidth: CGFloat = 300

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    Picker("Pointer mode", selection: Binding(get: { pointerMode }, set: switchPointerMode)) {
                        ForEach(PointerMode.allCases, id: \.self) { mode in
                            Text(mode.name).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: pickerWidth)
                    .padding(.horizontal, 28)

                    LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                        ForEach(pointerMode.gestures, id: \.title) { gesture in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(gesture.title)
                                    .daylightFont(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color(.text))
                                Text(gesture.how)
                                    .daylightFont(.footnote)
                                    .foregroundStyle(Color(.detail))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, 16)

                    Text("Hardware keyboards, trackpads and mice work too. iOS keeps Command-Tab and Command-Space for itself. Choose the default mode in Settings.")
                        .daylightFont(.footnote)
                        .foregroundStyle(Color(.detail))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 28)
                        .padding(.top, 16)
                }
                .frame(maxWidth: Layout.readableWidth)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 24)
            }
            .background(Color(.panel))
            .navigationTitle("Touch Controls")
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
    }

    /// Two columns, as on the board, or one at the accessibility sizes.
    private var columns: [GridItem] {
        let column = GridItem(.flexible(), spacing: 28, alignment: .topLeading)
        return typeSize.isAccessibilitySize ? [column] : [column, column]
    }
}

/// A gesture and how to make it, as Touch Controls lists them.
struct Gesture: Hashable, Sendable {
    let title: String
    let how: String
}

extension PointerMode {
    /// What each gesture does in this mode (section 4.4).
    var gestures: [Gesture] {
        switch self {
        case .trackpad:
            [Gesture(title: String(localized: "Move the pointer"), how: String(localized: "Drag one finger anywhere.")),
             Gesture(title: String(localized: "Click"), how: String(localized: "Tap with one finger.")),
             Gesture(title: String(localized: "Right-click"), how: String(localized: "Tap with two fingers.")),
             Gesture(title: String(localized: "Scroll"), how: String(localized: "Drag with two fingers.")),
             Gesture(title: String(localized: "Drag"), how: String(localized: "Double-tap and hold, then move.")),
             Gesture(title: String(localized: "Zoom"), how: String(localized: "Pinch. The view follows the pointer."))]
        case .touch:
            [Gesture(title: String(localized: "Click"), how: String(localized: "Tap where you want to click.")),
             Gesture(title: String(localized: "Right-click"), how: String(localized: "Tap with two fingers.")),
             Gesture(title: String(localized: "Scroll"), how: String(localized: "Drag with two fingers.")),
             Gesture(title: String(localized: "Drag"), how: String(localized: "Touch and hold, then move.")),
             Gesture(title: String(localized: "Zoom"), how: String(localized: "Pinch. Pinch back to see the whole desktop.")),
             Gesture(title: String(localized: "Type"), how: String(localized: "Tap Keyboard in the toolbar."))]
        }
    }
}

#Preview("Touch Controls") {
    TouchControlsSheet(pointerMode: .trackpad) { _ in }
}
