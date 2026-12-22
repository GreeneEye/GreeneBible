import SwiftUI

/// Synchronized chapter comparison across 2–4 translations.
/// Rows are keyed by verse number, so every translation stays aligned line-for-line.
struct ChapterCompareView: View {
    let bookOrdinal: Int
    let chapter: Int

    @EnvironmentObject private var library: TranslationLibrary
    @EnvironmentObject private var selection: CompareSelection
    @ObservedObject private var prefs = ReadingPrefs.shared

    /// One verse number with its text from each selected translation (nil = missing).
    struct Row: Identifiable {
        let verseNumber: Int
        let entries: [(code: String, text: String?)]
        var id: Int { verseNumber }
    }

    @State private var rows: [Row] = []
    @State private var isLoading = true
    @State private var missingCount = 0

    private var activeCodes: [String] {
        selection.codes.filter { code in
            library.items.first(where: { $0.code == code })?.isDownloaded ?? false
        }
    }

    var body: some View {
        ScrollView {
            if isLoading {
                ProgressView("Comparing translations…")
                    .frame(maxWidth: .infinity, minHeight: 200)
                    .padding(.top, 60)
            } else if activeCodes.count < 2 {
                ContentUnavailableView(
                    "Pick at least two translations",
                    systemImage: "square.on.square",
                    description: Text("Use the toolbar button on the Compare tab to choose which translations to show side by side."))
                    .padding(.top, 60)
            } else {
                LazyVStack(spacing: 18) {
                    ForEach(rows) { row in
                        CompareVerseRow(row: row, codes: activeCodes)
                            .padding(.horizontal, 8)
                    }
                }
                .padding(.vertical, 12)
            }
        }
        .greeneScrollTheme()
        .navigationTitle(titleText)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if missingCount > 0 {
                    Label("\(missingCount)", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
        }
        .task(id: activeCodes.joined(separator: ",")) { await loadRows() }
    }

    private var titleText: String {
        let name = BibleBooks.table.first(where: { $0.0 == bookOrdinal })?.1 ?? ""
        return "\(name) \(chapter)"
    }

    /// Load each selected translation's chapter in parallel and merge by verse number.
    private func loadRows() async {
        let codes = activeCodes
        guard codes.count >= 2, !codes.isEmpty else { rows = []; isLoading = false; missingCount = 0; return }
        isLoading = true
        missingCount = 0

        // Resolve DB handles on the main actor first (they're non-Sendable objects),
        // then fetch each translation's verses in parallel detached tasks — same
        // pattern proven in ReadTabView.loadBooks.
        let dbs: [(String, ScriptureDatabase)] = codes.compactMap { code in
            guard let db = library.database(for: code) else { return nil }
            return (code, db)
        }

        var results: [String: [Int: String]] = [:]
        await withTaskGroup(of: (String, [Int: String]).self) { group in
            for (code, db) in dbs {
                group.addTask {
                    var map: [Int: String] = [:]
                    for v in db.verses(bookOrdinal: bookOrdinal, chapter: chapter) where !v.text.isEmpty {
                        map[v.verse] = v.text
                    }
                    return (code, map)
                }
            }
            for await (code, map) in group { results[code] = map }
        }

        // Union of verse numbers across translations keeps rows aligned even if a
        // translation lacks one (shouldn't happen — all six share standard versification).
        let allNumbers = Set(results.values.flatMap { $0.keys }).sorted()
        var built: [Row] = []
        for n in allNumbers {
            let entries = codes.map { code in (code: code, text: results[code]?[n]) }
            if entries.contains(where: { $0.text == nil }) { missingCount += 1 }
            built.append(Row(verseNumber: n, entries: entries))
        }
        rows = built
        isLoading = false
    }
}

/// One synced verse row: a gutter (number + dot) then one or more translation columns.
/// Compact width (iPhone): translations stack vertically inside each row so lines
/// never get squeezed into unreadable narrow columns. Width is read from the
/// environment here rather than passed down, avoiding type-bridging entirely.
struct CompareVerseRow: View {
    let row: ChapterCompareView.Row
    let codes: [String]
    @Environment(\.horizontalSizeClass) private var envWidthClass

    /// nil (e.g. previews) defaults to compact/stacked like an iPhone.
    private var isWideLayout: Bool { envWidthClass == .regular }

    var body: some View {
        HStack(alignment: .top, spacing: isWideLayout ? 20 : 12) {
            // Verse number gutter — aligned across all rows.
            VStack(spacing: 4) {
                Text("\(row.verseNumber)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Circle()
                    .fill(ReadingPrefs.shared.theme.swiftUIAccent.opacity(0.35))
                    .frame(width: 6, height: 6)
            }
            .frame(width: 40)

            if isWideLayout {
                // Side-by-side columns (iPad / larger widths).
                ForEach(row.entries, id: \.code) { entry in
                    VerseEntryCell(entry: entry, showLabel: codes.count > 1)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                // Stacked translations (iPhone).
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(row.entries, id: \.code) { entry in
                        VerseEntryCell(entry: entry, showLabel: codes.count > 1)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

/// One translation's text for a verse row: colored code chip + body text.
struct VerseEntryCell: View {
    let entry: (code: String, text: String?)
    var showLabel: Bool = true
    @ObservedObject private var prefs = ReadingPrefs.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if showLabel {
                Text(entry.code)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(colorForCode(entry.code))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(colorForCode(entry.code).opacity(0.12), in: Capsule())
            }
            if let text = entry.text {
                Text(text)
                    .font(prefs.swiftUIFamily(size: CGFloat(max(14, prefs.fontSize - 1))))
                    .foregroundStyle(.primary)
            } else {
                Text("—")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Deterministic per-translation accent color.
    private func colorForCode(_ code: String) -> Color {
        let palette: [Color] = [.indigo, .orange, .teal, .pink]
        let idx = ["KJV", "WEB", "ASV", "YLT", "BBE", "DARBY"].firstIndex(of: code) ?? 0
        return palette[idx % palette.count]
    }
}