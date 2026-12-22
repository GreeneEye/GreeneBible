import SwiftUI

/// Outline of a book: one row per chapter showing its number, verse count, and
/// the opening verse as that chapter's "general message". Tapping jumps into
/// the reader at that chapter. Reached from the reader's top-bar Outline button
/// and from the Read tab.
struct ChapterOutlineView: View {
    let bookOrdinal: Int
    let translationCode: String

    @EnvironmentObject private var library: TranslationLibrary
    @EnvironmentObject private var readNavigation: ReadNavigation
    @Environment(\.dismiss) private var dismiss

    @State private var rows: [(chapter: Int, opening: String)] = []
    @State private var bookName = ""
    @State private var isLoading = true

    var body: some View {
        List {
            if isLoading {
                Text("Loading outline…").foregroundStyle(.secondary)
            } else if rows.isEmpty {
                ContentUnavailableView("No chapters", systemImage: "book.closed")
            } else {
                ForEach(rows, id: \.chapter) { row in
                    OutlineChapterRow(bookOrdinal: bookOrdinal, chapter: row.chapter, opening: row.opening,
                                      translationCode: translationCode)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            readNavigation.pendingRoute = .chapter(bookOrdinal: bookOrdinal,
                                                                   chapter: row.chapter, verse: nil)
                            dismiss()
                        }
                }
            }
        }
        .navigationTitle(bookName.isEmpty ? "Outline" : bookName)
        .navigationBarTitleDisplayMode(.inline)
        .greeneScrollTheme()
        .task { await load() }
    }

    private func load() async {
        guard let db = library.database(for: translationCode) else { isLoading = false; return }
        let result: ([(Int, String)], String) = await Task.detached(priority: .userInitiated) {
            (db.chapterOpenings(bookOrdinal: bookOrdinal),
             BibleBooks.table.first(where: { $0.0 == bookOrdinal })?.1 ?? "")
        }.value
        rows = result.0.map { (chapter: $0.0, opening: $0.1) }
        bookName = result.1
        isLoading = false
    }
}

/// One chapter row: number + verse count header, then the italic opening line.
private struct OutlineChapterRow: View {
    let bookOrdinal: Int
    let chapter: Int
    let opening: String
    let translationCode: String
    @EnvironmentObject private var library: TranslationLibrary

    /// Verse count for this chapter (cheap count query).
    @State private var verseCount = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Chapter \(chapter)")
                    .font(.headline)
                    .foregroundStyle(ReadingPrefs.shared.theme.swiftUIAccent)
                Spacer()
                if verseCount > 0 {
                    Text("\(verseCount) verses")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Text(opening)
                .font(.system(.subheadline, design: .serif))
                .italic()
                .lineLimit(3)
                .foregroundStyle(Color(ReadingPrefs.shared.theme.colors().text.withAlphaComponent(0.85)))
        }
        .padding(.vertical, 3)
        .task {
            guard let db = library.database(for: translationCode) else { return }
            verseCount = db.verseCount(bookOrdinal: bookOrdinal, chapter: chapter)
        }
    }
}