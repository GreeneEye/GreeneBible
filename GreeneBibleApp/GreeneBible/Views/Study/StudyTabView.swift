import SwiftUI
import SwiftData

/// Study tab: full-text search across translations, saved items (bookmarks,
/// highlights, notes), and a Strong's lexicon browser. Sections are stacked;
/// the search field filters Scripture verses via FTS5.
struct StudyTabView: View {
    @EnvironmentObject private var library: TranslationLibrary
    @EnvironmentObject private var readNavigation: ReadNavigation
    @State private var section: StudySection = .search

    enum StudySection: String, CaseIterable, Identifiable {
        case search = "Search"
        case saved = "Saved"
        case strongs = "Strongs"
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $section) {
                    ForEach(StudySection.allCases) { s in Text(s.rawValue).tag(s) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal).padding(.vertical, 8)

                switch section {
                case .search: SearchSection()
                case .saved: SavedItemsList()
                case .strongs: StrongsBrowserView()
                }
            }
            .greenePage()
            .navigationTitle("Study")
        }
        // Test hook: `--gb-deeplink study/search|saved|strongs` selects a section.
        .onAppear(perform: consumeDebugJump)
    }

    private func consumeDebugJump() {
        guard let jump = UserDefaults.standard.string(forKey: "gb.debugStudyJump") else { return }
        UserDefaults.standard.removeObject(forKey: "gb.debugStudyJump")
        switch jump.lowercased() {
        case "search":   section = .search
        case "saved":    section = .saved
        case "strongs":  section = .strongs
        default: break
        }
    }
}