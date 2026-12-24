import SwiftUI

/// Licences, from the end of Settings: Daylight's own licence and source
/// code, and the software the app includes.
struct LicencesView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                SettingsSection(title: "Daylight",
                                footer: Text("Daylight is open source. You can use, change and share it under this licence. It comes with no warranty, as far as the law allows.\n\n© 2026 Nerdstorm Pty Ltd"),
                                top: 14) {
                    row(.daylight, label: Text("Licence"))
                    RowDivider()
                    WebsiteRow(title: "Source Code", destination: DaylightWebsite.sourceCode)
                }
                SettingsSection(title: "Included software") {
                    ForEach(Licence.includedSoftware, id: \.self) { licence in
                        if licence != Licence.includedSoftware.first {
                            RowDivider()
                        }
                        row(licence, label: Text(verbatim: licence.name))
                    }
                }
            }
            .frame(maxWidth: Layout.readableWidth)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 24)
        }
        .background(Color(.panel))
        .navigationTitle("Licences")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ licence: Licence, label: Text) -> some View {
        NavigationLink(value: SettingsPage.licence(licence)) {
            SettingsRow(showsChevron: true) {
                LabeledValue(label, value: Text(verbatim: licence.kind))
            }
        }
        .buttonStyle(.settingsRow)
    }
}

/// One licence, in full.
struct LicenceView: View {
    let licence: Licence
    private let paragraphs: [String]

    init(licence: Licence) {
        self.licence = licence
        paragraphs = Licence.paragraphs(of: licence.text)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 11) {
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    Text(verbatim: paragraph)
                        .daylightFont(.footnote)
                        .foregroundStyle(Color(.text))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 14, leading: 16, bottom: 16, trailing: 16))
            .card(cornerRadius: 13)
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .frame(maxWidth: Layout.readableWidth)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 24)
        }
        .background(Color(.panel))
        .navigationTitle(Text(verbatim: licence.name))
        .navigationBarTitleDisplayMode(.inline)
    }
}
