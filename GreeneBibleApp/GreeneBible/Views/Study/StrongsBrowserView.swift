import SwiftUI

/// Strong's lexicon browser: search definitions/transliterations or jump by number.
struct StrongsBrowserView: View {
    @State private var query = ""
    @State private var selectedEntry: StrongEntry?

    private let service = StrongLexiconService.shared

    var body: some View {
        List {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search e.g. 'grace' or 'H7225'…", text: $query)
                    .autocorrectionDisabled()
            }
            .padding(10)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))

            ForEach(service.search(query: query)) { entry in
                Button { selectedEntry = entry } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.displayTitle).font(.subheadline.weight(.semibold))
                            .foregroundStyle(ReadingPrefs.shared.theme.swiftUIAccent)
                        if !entry.definition.isEmpty {
                            Text(entry.definition).font(.caption).foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                }
            }
            .navigationDestination(item: $selectedEntry) { entry in
                StrongsEntryDetailView(entry: entry)
            }
        }
        .onAppear { service.ensureLoaded() }
    }
}

struct StrongsEntryDetailView: View {
    let entry: StrongEntry
    @EnvironmentObject private var readNavigation: ReadNavigation

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(entry.key).font(.title2.weight(.bold)).foregroundStyle(ReadingPrefs.shared.theme.swiftUIAccent)
                if !entry.lemma.isEmpty {
                    Label("Original word", systemImage: "textformat")
                        .font(.caption).foregroundStyle(.secondary)
                    Text(entry.lemma).font(.title3)
                }
                if !entry.transliteration.isEmpty {
                    Label("Transliteration", systemImage: "translate")
                        .font(.caption).foregroundStyle(.secondary)
                    Text(entry.transliteration).font(.headline)
                }
                if !entry.definition.isEmpty {
                    Label("Definition", systemImage: "book.open")
                        .font(.caption).foregroundStyle(.secondary)
                    Text(entry.definition).font(.body)
                }
                Divider()
                Text(StrongLexiconService.shared.attribution)
                    .font(.caption2).foregroundStyle(.tertiary)
            }
            .padding()
        }
        .navigationTitle(entry.key)
    }
}