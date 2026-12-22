import SwiftUI

/// Reading modes for the Read tab. Compare replaces the chapter destination
/// with the synced multi-translation view (design review: Compare is a
/// selector inside Read rather than its own tab).
enum ReadMode: Int, CaseIterable {
    case single = 0
    case compare = 1

    var label: String { self == .single ? "Single" : "Compare" }
    var debugKey: String { self == .compare ? "gb.debugCompareJump" : "gb.debugReadJump" }
}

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
    @State private var showComparePicker = false
    @State private var path = NavigationPath()
    /// Compare selections live at tab level so the picker sheet and compare
    /// destination can both observe them.
    @StateObject private var compareSelection = CompareSelection()
    /// Persisted across launches (UserDefaults-backed for instant restore).
    @State private var mode: ReadMode = UserDefaults.standard.integer(forKey: "gb.readMode") == 1 ? .compare : .single

    private var otBooks: [BookInfo] { books.filter { $0.testament == "OT" } }
    private var ntBooks: [BookInfo] { books.filter { $0.testament == "NT" } }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                // Mode selector — Compare is a choice inside Read now.
                Section(header: Text("View mode")) {
                    Picker("", selection: $mode) {
                        ForEach(ReadMode.allCases, id: \.self) { m in
                            Text(m.label).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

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
            .greeneScrollTheme()
            .navigationTitle("Read")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showTranslations = true
                    } label: {
                        Label(selectedLabel, systemImage: "character.book.closed")
                    }
                }
                if mode == .compare {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showComparePicker = true
                        } label: {
                            Label(selectionLabel, systemImage: "square.on.square")
                        }
                        .accessibilityLabel("Choose translations to compare")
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
                    // Same route, different presentation depending on mode:
                    // compare shows the synced multi-translation view instead.
                    if mode == .compare {
                        ChapterCompareView(bookOrdinal: ord, chapter: ch)
                    } else {
                        ChapterReaderView(bookOrdinal: ord, chapter: ch, translationCode: selectedCode, targetVerse: targetVerse)
                    }
                }
            }
            .sheet(isPresented: $showTranslations) {
                TranslationsSheet(selectedCode: $selectedCode)
            }
            .sheet(isPresented: $showComparePicker) {
                TranslationPickerSheet(selection: compareSelection)
            }
            // ChapterCompareView reads CompareSelection from the environment.
            .environmentObject(compareSelection)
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

    /// Test hook (see GreeneBibleApp.init): a `--gb-deeplink read/chapter/…` or
    /// `compare/chapter/…` launch argument is persisted here and consumed once.
    private func consumeDebugJump() {
        let key = mode == .compare ? "gb.debugCompareJump" : "gb.debugReadJump"
        guard let jump = UserDefaults.standard.string(forKey: key) else { return }
        UserDefaults.standard.removeObject(forKey: key)
        let parts = jump.split(separator: "/").map(String.init)
        guard parts.count >= 3, parts[0] == "chapter",
              let ord = Int(parts[1]), let ch = Int(parts[2]),
              ord >= 1, ord <= 66, ch >= 1 else { return }
        path.append(ReadRoute.chapter(bookOrdinal: ord, chapter: ch, verse: nil))
    }

    private var selectedLabel: String {
        library.items.first(where: { $0.code == selectedCode })?.name ?? "KJV"
    }

    private var selectionLabel: String {
        library.items.filter { compareSelection.codes.contains($0.code) }
            .map { $0.abbreviatedName }.joined(separator: " + ")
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
                            .background(ReadingPrefs.shared.theme.swiftUIAccent.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
            .padding()
        }
        .greeneScrollTheme()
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