import SwiftUI
import SwiftData

/// Full-text search over all downloaded translations (FTS5). Results are verse
/// blocks; tapping one opens the reader at that verse.
struct SearchSection: View {
    @EnvironmentObject private var library: TranslationLibrary
    @EnvironmentObject private var readNavigation: ReadNavigation
    @State private var query = ""
    @State private var results: [SearchHit] = []
    @State private var isSearching = false
    @State private var hasSearched = false

    /// Test hook: `--gb-deeplink study/search` plus a prefilled auto-run query.
    func applyDebugPrefillIfNeeded() {
        guard let q = UserDefaults.standard.string(forKey: "gb.debugSearchQuery") else { return }
        UserDefaults.standard.removeObject(forKey: "gb.debugSearchQuery")
        query = q
        runSearch()
    }

    private var downloadedCodes: [String] {
        library.items.filter { $0.isDownloaded }.map { $0.code }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search Scripture…", text: $query)
                    .submitLabel(.search)
                    .onSubmit(runSearch)
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(10)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal)

            if isSearching {
                ProgressView().padding()
            } else if !hasSearched {
                ContentUnavailableView(
                    "Search Scripture",
                    systemImage: "magnifyingglass",
                    description: Text("Find any word or phrase across your downloaded translations."))
            } else if results.isEmpty {
                ContentUnavailableView("No matches", systemImage: "doc.text.magnifyingglass")
            } else {
                List(results) { hit in SearchResultRow(hit: hit) }
                    .listStyle(.plain)
                    .greeneScrollTheme()
            }
        }
        // Test hook: auto-run a prefilled query if one was seeded at launch.
        .onAppear(perform: applyDebugPrefillIfNeeded)
    }

    private func runSearch() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !downloadedCodes.isEmpty else { hasSearched = true; results = []; return }
        isSearching = true
        Task {
            let hits = await SearchService.search(query: q, codes: downloadedCodes, library: library)
            await MainActor.run {
                results = hits
                isSearching = false
                hasSearched = true
            }
        }
    }
}

/// One verse-block row: ref + translation chip + text preview; tap opens reader.
struct SearchResultRow: View {
    let hit: SearchHit
    @EnvironmentObject private var readNavigation: ReadNavigation

    var body: some View {
        Button {
            readNavigation.pendingRoute = .chapter(bookOrdinal: hit.bookOrdinal,
                                                   chapter: hit.chapter,
                                                   verse: hit.verse)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(hit.refText).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(hit.code)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(ReadingPrefs.shared.theme.swiftUIAccent)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(ReadingPrefs.shared.theme.swiftUIAccent.opacity(0.12), in: Capsule())
                }
                Text(hit.text)
                    .font(.body)
                    .lineSpacing(2)
                    .foregroundStyle(.primary)
                    .lineLimit(4)
            }
            .padding(.vertical, 4)
        }
    }
}

/// Bookmarks, highlights & notes (SwiftData). Newest first; swipe to delete.
struct SavedItemsList: View {
    @Query(sort: \Bookmark.createdAt, order: .reverse) private var bookmarks: [Bookmark]
    @Query(sort: \Highlight.createdAt, order: .reverse) private var highlights: [Highlight]
    @Query(sort: \StudyNote.updatedAt, order: .reverse) private var notes: [StudyNote]
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var readNavigation: ReadNavigation

    var body: some View {
        List {
            if !bookmarks.isEmpty {
                Section("Bookmarks") {
                    ForEach(bookmarks) { bm in SavedItemRow(item: .bookmark(bm)) }
                        .onDelete { idx in idx.map { bookmarks[$0] }.forEach(modelContext.delete) }
                }
            }
            if !highlights.isEmpty {
                Section("Highlights") {
                    ForEach(highlights) { hl in SavedItemRow(item: .highlight(hl)) }
                        .onDelete { idx in idx.map { highlights[$0] }.forEach(modelContext.delete) }
                }
            }
            if !notes.isEmpty {
                Section("Notes") {
                    ForEach(notes) { n in SavedItemRow(item: .note(n)) }
                        .onDelete { idx in idx.map { notes[$0] }.forEach(modelContext.delete) }
                }
            }
            if bookmarks.isEmpty && highlights.isEmpty && notes.isEmpty {
                ContentUnavailableView(
                    "Nothing saved yet",
                    systemImage: "bookmark",
                    description: Text("Save verses from search results, the reader, or Strong's links."))
                    .listRowInsets(EdgeInsets())
            }
        }
        .greeneScrollTheme()
    }
}

enum SavedItemKind {
    case bookmark(Bookmark)
    case highlight(Highlight)
    case note(StudyNote)

    var title: String {
        switch self {
        case .bookmark(let b): return VerseKey.parse(b.verseKey)?.refText ?? "Verse"
        case .highlight(let h): return VerseKey.parse(h.verseKey)?.refText ?? "Verse"
        case .note(let n): return VerseKey.parse(n.verseKey)?.refText ?? "Note"
        }
    }

    var subtitle: String? {
        switch self {
        case .bookmark(let b): return b.label
        case .highlight(let h):
            let base = HighlightPalette.name(at: h.colorIndex)
            if let noteText = h.note {
                return base + ": " + noteText
            }
            return base
        case .note(let n): return n.body
        }
    }

    var verseKey: String {
        switch self {
        case .bookmark(let b): return b.verseKey
        case .highlight(let h): return h.verseKey
        case .note(let n): return n.verseKey
        }
    }
}

struct SavedItemRow: View {
    let item: SavedItemKind
    @EnvironmentObject private var readNavigation: ReadNavigation

    var body: some View {
        Button {
            if let key = VerseKey.parse(item.verseKey) {
                readNavigation.pendingRoute = .chapter(bookOrdinal: key.bookOrdinal,
                                                       chapter: key.chapter,
                                                       verse: key.verse)
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.subheadline.weight(.semibold))
                if let sub = item.subtitle {
                    Text(sub).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
    }
}