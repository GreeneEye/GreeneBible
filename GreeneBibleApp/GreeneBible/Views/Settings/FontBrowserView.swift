import SwiftUI

/// Full-screen font picker: searchable list of every installed font family,
/// each rendered in its own typeface, with a sticky live preview card that
/// updates instantly as the user taps different fonts or changes size/spacing.
struct FontBrowserView: View {
    @ObservedObject var prefs: ReadingPrefs
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filteredFamilies: [String] {
        let all = ReadingPrefs.allFamilies
        if query.isEmpty { return all }
        let q = query.lowercased()
        return all.filter { $0.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TypographyPreview(prefs: prefs)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .padding(.vertical, 4)
                } header: { Text("Live preview") }

                Section {
                    ForEach(filteredFamilies, id: \.self) { fam in
                        Button {
                            prefs.fontFamily = fam
                        } label: {
                            HStack {
                                // Each row shows the name in its own typeface.
                                Text(fam)
                                    .font(.custom(fam, size: 18))
                                Spacer()
                                if prefs.fontFamily == fam {
                                    Image(systemName: "checkmark").foregroundStyle(prefs.theme.swiftUIAccent)
                                }
                            }
                        }
                    }
                }
            }
            .greeneScrollTheme()
            .navigationTitle("Fonts")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Search fonts…")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

/// Reusable live-preview card: a sample verse rendered with the user's current
/// font, size, spacing and theme. Shown in both the Reading settings section
/// and the font browser so every change is visible immediately.
struct TypographyPreview: View {
    @ObservedObject var prefs: ReadingPrefs

    private let sample = "In the beginning God created the heavens and the earth." +
        " And the earth was without form, and void; and darkness was upon the face of the deep."

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(sample)
                .font(prefs.swiftUIFamily(size: CGFloat(prefs.fontSize)))
                .lineSpacing(CGFloat(prefs.lineSpacingMultiplier) * CGFloat(prefs.fontSize) * 0.35)
                .kerning(prefs.kerning)
                .foregroundStyle(ThemeColors.text(for: prefs.theme))
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Text("Aa")
                    .font(prefs.swiftUIFamily(size: CGFloat(prefs.fontSize * 1.4)))
                    .foregroundStyle(prefs.theme.swiftUIAccent)
                Spacer()
                Text("\(Int(prefs.fontSize)) pt · \(String(format: "%.2f×", prefs.lineSpacingMultiplier)) line")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ThemeColors.page(for: prefs.theme), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(prefs.theme.swiftUIAccent.opacity(0.25)))
    }
}

/// Theme color helpers shared by SwiftUI views (reading mode lives in UIKit-land,
/// so this bridges the same palette into SwiftUI Color values).
enum ThemeColors {
    static func page(for theme: ThemeKind) -> Color {
        theme.pageColor ?? Color(.systemGroupedBackground)
    }
    static func text(for theme: ThemeKind) -> Color {
        let ui = theme.colors().text
        return Color(ui)
    }
}
