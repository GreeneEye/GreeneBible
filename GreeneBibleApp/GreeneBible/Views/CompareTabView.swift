import SwiftUI

/// Navigation routes for the Compare tab.
enum CompareRoute: Hashable {
    case book(Int)
    case chapter(bookOrdinal: Int, chapter: Int)
}

/// User selection of up to 4 translations for the compare view, persisted in UserDefaults.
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

struct CompareTabView: View {
    @EnvironmentObject private var library: TranslationLibrary
    @StateObject private var selection = CompareSelection()
    @State private var books: [BookInfo] = []
    @State private var showTranslationPicker = false
    @State private var path = NavigationPath()

    /// The chapter grid only needs *a* DB (versification is identical across
    /// translations). Prefer the user's first selection if downloaded; fall back
    /// to any available one so an un-downloaded primary never yields an empty grid.
    private var chapterListCode: String {
        if library.items.first(where: { $0.code == selection.codes[0] })?.isDownloaded ?? false {
            return selection.codes[0]
        }
        return library.items.first(where: { $0.isDownloaded })?.code ?? "KJV"
    }

    private var otBooks: [BookInfo] { books.filter { $0.testament == "OT" } }
    private var ntBooks: [BookInfo] { books.filter { $0.testament == "NT" } }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section(header: Text("Old Testament")) {
                    ForEach(otBooks) { book in
                        BookRow(book: book) { path.append(CompareRoute.book(book.ordinal)) }
                    }
                }
                Section(header: Text("New Testament")) {
                    ForEach(ntBooks) { book in
                        BookRow(book: book) { path.append(CompareRoute.book(book.ordinal)) }
                    }
                }
            }
            .navigationTitle("Compare")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showTranslationPicker = true
                    } label: {
                        Label(selectionLabel, systemImage: "square.on.square")
                    }
                }
            }
            .navigationDestination(for: CompareRoute.self) { route in
                switch route {
                case .book(let ord):
                    ChapterListView(bookOrdinal: ord, translationCode: chapterListCode) { ch in
                        path.append(CompareRoute.chapter(bookOrdinal: ord, chapter: ch))
                    }
                case .chapter(let ord, let ch):
                    ChapterCompareView(bookOrdinal: ord, chapter: ch)
                }
            }
            .sheet(isPresented: $showTranslationPicker) {
                TranslationPickerSheet(selection: selection)
            }
            .task { await loadBooks() }
        }
        // ChapterCompareView reads CompareSelection from the environment.
        .environmentObject(selection)
        .onAppear(perform: consumeDebugJump)
    }

    /// Test hook (see GreeneBibleApp.init): a `--gb-deeplink compare/chapter/…`
    /// launch argument pushes this tab straight into the compared chapter.
    private func consumeDebugJump() {
        guard let jump = UserDefaults.standard.string(forKey: "gb.debugCompareJump") else { return }
        UserDefaults.standard.removeObject(forKey: "gb.debugCompareJump")
        let parts = jump.split(separator: "/").map(String.init)
        guard parts.count >= 3, parts[0] == "chapter",
              let ord = Int(parts[1]), let ch = Int(parts[2]),
              ord >= 1, ord <= 66, ch >= 1 else { return }
        path.append(CompareRoute.chapter(bookOrdinal: ord, chapter: ch))
    }

    private var selectionLabel: String {
        library.items.filter { selection.codes.contains($0.code) }
            .map { $0.abbreviatedName ?? $0.code }.joined(separator: " + ")
    }

    private func loadBooks() async {
        // Any downloaded DB gives us the canonical book table; KJV is always present.
        guard let db = library.database(for: "KJV") ?? library.items.compactMap({ $0.isDownloaded ? library.database(for: $0.code) : nil }).first else { books = []; return }
        books = await Task.detached(priority: .userInitiated) {
            db.books().filter { $0.chapterCount > 0 }
        }.value
    }
}

/// Picker sheet: check up to N downloaded translations to compare.
struct TranslationPickerSheet: View {
    @ObservedObject var selection: CompareSelection
    @EnvironmentObject private var library: TranslationLibrary
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(library.items) { item in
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
                        .tint(.indigo)
                    }
                }
            }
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