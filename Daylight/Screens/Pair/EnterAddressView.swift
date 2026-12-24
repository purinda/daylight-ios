import SwiftUI

/// Enter Address, for a Mac that isn't listed on this network
/// (EnterAddress). Pair asks what answers at the address.
struct EnterAddressView: View {
    let lookup: AddressLookup
    let onPair: (String) -> Void
    let onCancel: () -> Void
    @State private var address = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        Page {
            NavigationRow(title: Text("Enter Address"), cancel: onCancel)
        } content: {
            Text("If your Mac or Sunshine computer isn’t listed, enter its address. You’ll pair with it next.")
                .daylightFont(.body)
                .foregroundStyle(Color(.text))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 20)
            Text("Hostname or IP address")
                .daylightFont(.footnote.weight(.semibold))
                .foregroundStyle(Color(.detail))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 22)
                .padding(.bottom, 8)
                // The field says it to VoiceOver.
                .accessibilityHidden(true)
            AddressField(address: $address, onSubmit: pair)
                .focused($isTyping)
                .disabled(isLookingUp)
                .padding(.horizontal, 16)
            Text("On a Mac, Daylight shows its address under Host This Mac.")
                .daylightFont(.footnote)
                .foregroundStyle(Color(.detail))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 8)
        } actions: {
            VStack(spacing: 10) {
                Button(action: pair) {
                    // The spinner takes the label's place while the
                    // address is looked up, so the button keeps its size.
                    Text("Pair")
                        .opacity(isLookingUp ? 0 : 1)
                        .overlay {
                            if isLookingUp { ProgressView().tint(.white) }
                        }
                }
                .buttonStyle(.pill(.large, padding: nil))
                .disabled(isLookingUp || trimmedAddress.isEmpty)
                .accessibilityLabel(Text("Pair"))
                TrustedNetworkNote()
            }
            .padding(.horizontal, 16)
        }
        // Shows the address being looked up, as the model has it. Typing
        // is this screen's only job, so the field is focused when it opens,
        // as iOS focuses such fields, and again after OK on Nothing Found.
        .onChange(of: lookup, initial: true) { _, lookup in
            switch lookup {
            case .lookingUp(let looked), .noAnswer(let looked): address = looked
            case .editing: isTyping = true
            }
        }
    }

    private var isLookingUp: Bool {
        if case .lookingUp = lookup { true } else { false }
    }

    private var trimmedAddress: String {
        address.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func pair() {
        guard !isLookingUp, !trimmedAddress.isEmpty else { return }
        onPair(address)
    }
}

/// The address, typed as a hostname or IP address: no capitals or
/// corrections.
private struct AddressField: View {
    @Binding var address: String
    let onSubmit: () -> Void

    var body: some View {
        TextField("Hostname or IP address", text: $address, prompt: Text(verbatim: "192.168.1.20"))
            .daylightFont(.body)
            .foregroundStyle(Color(.text))
            .keyboardType(.URL)
            .textContentType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.go)
            .onSubmit(onSubmit)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(.field))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color(.line), lineWidth: 1)
            }
    }
}

#Preview("Enter Address") { RootView(model: Scenario.enterAddress.makeModel(), navigation: Scenario.enterAddress.makeNavigation()) }
#Preview("Nothing at the address") { RootView(model: Scenario.addressNotFound.makeModel(), navigation: Scenario.addressNotFound.makeNavigation()) }
