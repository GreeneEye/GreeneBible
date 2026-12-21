import SwiftUI

/// Navigation routes for the Read tab. `verse` on .chapter optionally scrolls
/// to a specific verse (used by search results, notifications, Strong's links);
/// pass nil for plain chapter opens.
enum ReadRoute: Hashable {
    case book(Int)            // ordinal -> chapter list
    case chapter(bookOrdinal: Int, chapter: Int, verse: Int?)
}

struct ReadTabView: View {
    @EnvironmentObject private var library: TranslationLibrary
    @EnvironmentObject private var readNavigation: ReadNavigation
    @State private var books: [BookInfo] = []
    @State private var selectedCode = "KJV"
    @State private var showTranslations = false
    @State private var path = NavigationPath()

    private var otBooks: [BookInfo] { books.filter { $0.testament == "OT" } }
    private var ntBooks: [BookInfo] { books.filter { $0.testament == "NT" } }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section(header: Text("Old Testament")) {
                    ForEach(otBooks) { book in
                        BookRow(book: book) { path.append(ReadRoute.book(book.ordinal)) }
                    }
                }
                Section(header: Text("New Testament")) {
                    ForEach(ntBooks) { book in
                        BookRow(book: book) { path.append(ReadRoute.book(book.ordinal)) }
                    }
                }
            }
            .navigationTitle("Read")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showTranslations = true
                    } label: {
                        Label(selectedLabel, systemImage: "character.book.closed")
                    }
                }
            }
            .navigationDestination(for: ReadRoute.self) { route in
                switch route {
                case .book(let ord):
                    ChapterListView(bookOrdinal: ord, translationCode: selectedCode) { ch in
                        path.append(ReadRoute.chapter(bookOrdinal: ord, chapter: ch, verse: nil))
                    }
                case .chapter(let ord, let ch, let targetVerse):
                    ChapterReaderView(bookOrdinal: ord, chapter: ch, translationCode: selectedCode, targetVerse: targetVerse)
                }
            }
            .sheet(isPresented: $showTranslations) {
                TranslationsSheet(selectedCode: $selectedCode)
            }
            .task { await loadBooks() }
            // Deep links (greenebible://chapter/…) land the user in the reader.
            .onChange(of: readNavigation.pendingRoute) { newRoute in
                if let route = newRoute {
                    path.append(route)
                    readNavigation.pendingRoute = nil
                }
            }
        }
        .onAppear(perform: consumeDebugJump)
    }

    /// Test hook (see GreeneBibleApp.init): a `--gb-deeplink read/chapter/…`
    /// launch argument is persisted here and consumed once so automated flows
    /// can open the reader without tap automation.
    private func consumeDebugJump() {
        guard let jump = UserDefaults.standard.string(forKey: "gb.debugReadJump") else { return }
        UserDefaults.standard.removeObject(forKey: "gb.debugReadJump")
        let parts = jump.split(separator: "/").map(String.init)
        guard parts.count >= 3, parts[0] == "chapter",
              let ord = Int(parts[1]), let ch = Int(parts[2]),
              ord >= 1, ord <= 66, ch >= 1 else { return }
        path.append(ReadRoute.chapter(bookOrdinal: ord, chapter: ch, verse: nil))
    }

    private var selectedLabel: String {
        library.items.first(where: { $0.code == selectedCode })?.name ?? "KJV"
    }

    private func loadBooks() async {
        let db = library.database(for: selectedCode)
        guard let db else { books = []; return }
        // SQLite is fast for this query, but keep the main thread free anyway.
        let result: [BookInfo] = await Task.detached(priority: .userInitiated) {
            db.books().filter { $0.chapterCount > 0 }
        }.value
        books = result
    }
}

struct BookRow: View {
    let book: BookInfo
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack {
                Text(book.name)
                    .font(.title3.weight(.medium))
                Spacer()
                Text("\(book.chapterCount) ch")
                    .foregroundStyle(.secondary)
                    .font(.caption)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
        }
    }
}

struct ChapterListView: View {
    let bookOrdinal: Int
    let translationCode: String
    let onSelectChapter: (Int) -> Void

    @EnvironmentObject private var library: TranslationLibrary
    @State private var chapters: [Int] = []
    @State private var bookName = ""

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                ForEach(chapters, id: \.self) { ch in
                    Button {
                        onSelectChapter(ch)
                    } label: {
                        Text("\(ch)")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.indigo.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
            .padding()
        }
        .navigationTitle(bookName.isEmpty ? "Chapters" : bookName)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        guard let db = library.database(for: translationCode) else { return }
        let (chs, name): ([Int], String) = await Task.detached(priority: .userInitiated) {
            let all = BibleBooks.table.first(where: { $0.0 == bookOrdinal })
            return (db.chapters(bookOrdinal: bookOrdinal), all?.1 ?? "")
        }.value
        chapters = chs
        bookName = name
    }
}