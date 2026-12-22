import SwiftUI

/// Typography settings sheet: font family picker (all device fonts), size,
/// line height, letter spacing, verse gap, theme, verse numbers.
struct TypographySheet: View {
    @ObservedObject var prefs: ReadingPrefs
    @Environment(\.dismiss) private var dismiss
    @State private var fontFamilyQuery = ""

    private var filteredFamilies: [String] {
        let all = ReadingPrefs.allFamilies
        if fontFamilyQuery.isEmpty { return all }
        let q = fontFamilyQuery.lowercased()
        return all.filter { $0.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Theme") {
                    Picker("Appearance", selection: $prefs.theme) {
                        ForEach(ThemeKind.pickerOrder) { kind in
                            Text(kind.label).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Font") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(ReadingPrefs.curatedFamilies, id: \.self) { fam in
                                Button {
                                    prefs.fontFamily = fam
                                } label: {
                                    Text(fam)
                                        .font(.custom(fam, size: 17))
                                        .padding(.horizontal, 12).padding(.vertical, 6)
                                        .background(prefs.fontFamily == fam ? ReadingPrefs.shared.theme.swiftUIAccent.opacity(0.25) : Color.gray.opacity(0.12),
                                                    in: Capsule())
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Search fonts…", text: $fontFamilyQuery)
                    }

                    List(filteredFamilies, id: \.self) { fam in
                        Button {
                            prefs.fontFamily = fam
                        } label: {
                            HStack {
                                Text(fam)
                                    .font(.custom(fam, size: 18))
                                Spacer()
                                if prefs.fontFamily == fam {
                                    Image(systemName: "checkmark").foregroundStyle(ReadingPrefs.shared.theme.swiftUIAccent)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 320)
                }

                Section("Size & Spacing") {
                    VStack(alignment: .leading) {
                        HStack { Text("Font size"); Spacer(); Text("\(Int(prefs.fontSize)) pt").foregroundStyle(.secondary) }
                        Slider(value: $prefs.fontSize, in: 12...40, step: 1)
                    }
                    VStack(alignment: .leading) {
                        HStack { Text("Line height"); Spacer(); Text(String(format: "%.2f×", prefs.lineSpacingMultiplier)).foregroundStyle(.secondary) }
                        Slider(value: $prefs.lineSpacingMultiplier, in: 0.9...2.5, step: 0.05)
                    }
                    VStack(alignment: .leading) {
                        HStack { Text("Letter spacing"); Spacer(); Text(String(format: "%.1f pt", prefs.kerning)).foregroundStyle(.secondary) }
                        Slider(value: $prefs.kerning, in: -2...5, step: 0.5)
                    }
                    VStack(alignment: .leading) {
                        HStack { Text("Verse spacing"); Spacer(); Text("\(Int(prefs.verseGap)) pt").foregroundStyle(.secondary) }
                        Slider(value: $prefs.verseGap, in: 0...40, step: 2)
                    }
                }

                Section("Display") {
                    Toggle("Show verse numbers", isOn: $prefs.showVerseNumbers)
                }

                Section {
                    Button("Reset to defaults") {
                        prefs.fontFamily = ""
                        prefs.fontSize = 18
                        prefs.lineSpacingMultiplier = 1.25
                        prefs.kerning = 0
                        prefs.verseGap = 10
                        prefs.theme = .parchmentOlive
                        prefs.showVerseNumbers = true
                    }
                    .foregroundStyle(.red)
                }
            }
            .greeneScrollTheme()
            .navigationTitle("Reading Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}