import SwiftUI

/// User selection of up to 4 translations for the compare view, persisted in UserDefaults.
/// Lives here (shared) because Compare is a mode inside the Read tab now.
final class CompareSelection: ObservableObject {
    @Published var codes: [String] = UserDefaults.standard.stringArray(forKey: "gb.compareCodes") ?? ["KJV", "WEB"] {
        didSet { UserDefaults.standard.set(codes, forKey: "gb.compareCodes") }
    }

    static let maxTranslations = 4

    func toggle(_ code: String) {
        if codes.contains(code) {
            codes.removeAll { $0 == code }
        } else if codes.count < Self.maxTranslations {
            codes.append(code)
        }
    }
}

/// Picker sheet: check up to N downloaded translations to compare.
struct TranslationPickerSheet: View {
    @ObservedObject var selection: CompareSelection
    @EnvironmentObject private var library: TranslationLibrary
    @Environment(\.dismiss) private var dismiss

    /// Catalog entries grouped by Bible language, English first.
    private var groupedItems: [(language: String, items: [TranslationItem])] {
        let groups = Dictionary(grouping: library.items, by: { $0.language })
        let order = ["English"] + groups.keys.filter { $0 != "English" }.sorted()
        return order.compactMap { lang in
            guard let items = groups[lang], !items.isEmpty else { return nil }
            return (language: lang, items: items)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(groupedItems, id: \.language) { group in
                    Section(header: Text(group.language)) {
                        ForEach(group.items) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(.headline)
                                    Text(item.description).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if !item.isDownloaded {
                                    Button("Get") {
                                        Task { await library.download(item) }
                                    }
                                    .buttonStyle(.bordered)
                                } else {
                                    Toggle("", isOn: Binding(
                                        get: { selection.codes.contains(item.code) },
                                        set: { _ in
                                            // Enforce max via toggle() semantics below.
                                            if selection.codes.contains(item.code) && selection.codes.count == 1 { return }
                                            if !selection.codes.contains(item.code) && selection.codes.count >= CompareSelection.maxTranslations { return }
                                            selection.toggle(item.code)
                                        }
                                    ))
                                    .disabled(selection.codes.count == 1 && selection.codes.contains(item.code))
                                }
                            }
                        }
                    }
                }
            }
            .greeneScrollTheme()
            .navigationTitle("Compare Translations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .topBarLeading) {
                    Text("\(selection.codes.count)/\(CompareSelection.maxTranslations)")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}