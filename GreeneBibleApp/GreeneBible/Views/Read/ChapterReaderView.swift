import SwiftUI
import SwiftData
import UIKit

/// Full-screen chapter reader.
///
/// Layout: a compact top bar (Outline · Play/Pause · Bookmark) followed by the
/// scripture text. Verse actions come from a long-press; audio settings live in
/// the main Settings screen rather than here.
struct ChapterReaderView: View {
    let bookOrdinal: Int
    let chapter: Int
    let translationCode: String
    /// When set, the view scrolls to and highlights this verse on load (search results).
    var targetVerse: Int? = nil

    @EnvironmentObject private var library: TranslationLibrary
    @EnvironmentObject private var speech: SpeechService
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var prefs = ReadingPrefs.shared

    @State private var verses: [Verse] = []
    @State private var bookName = ""
    @State private var isLoading = true
    /// Verse index currently highlighted by speech (bound into ReaderTextView).
    @State private var highlightedIndex: Int?
    /// Top verse in the viewport as the user scrolls — what "current position" means.
    @State private var topVisibleVerse: Int?
    /// The verse selected by long-press, which drives the action menu below.
    @State private var pressedVerseIndex: Int?
    @State private var showOutline = false
    @State private var bookmarkFlash = false

    var body: some View {
        VStack(spacing: 0) {
            ReaderTopBar(
                isPlaying: speech.isSpeaking && !speech.isPaused,
                onPlayPause: togglePlayback,
                onOutline: { showOutline = true },
                onBookmark: bookmarkCurrentPosition,
                justBookmarked: $bookmarkFlash
            )

            if isLoading {
                ProgressView("Loading chapter…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if verses.isEmpty {
                ContentUnavailableView("Chapter not found", systemImage: "book.closed")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ReaderTextView(verses: verses, prefs: prefs, highlightedVerseIndex: $highlightedIndex,
                               onVerseTap: { idx in handleTap(idx) },
                               onVerseLongPress: { idx in pressedVerseIndex = idx },
                               onTopVisibleVerseChanged: { idx in topVisibleVerse = idx })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .greeneScrollTheme()
        .navigationTitle(bookName.isEmpty ? "Chapter" : "\(bookName) \(chapter)")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showOutline) {
            NavigationStack {
                ChapterOutlineView(bookOrdinal: bookOrdinal, translationCode: translationCode)
            }
        }
        // Long-press verse menu: read/copy/bookmark actions on the selected verse.
        .confirmationDialog(pressedVerseTitle, isPresented: Binding(
            get: { pressedVerseIndex != nil }, set: { if !$0 { pressedVerseIndex = nil } }),
            titleVisibility: .visible) {
            Button("Read Aloud From Here") { readAloudFromPressed() }
            Button("Read This Verse Only") { readThisVerseOnly() }
            Button("Copy Text") { copyPressedVerse() }
            Button("Add to Bookmarks") { bookmark(pressedVerseIndex) }
        }
        .task { await loadChapter() }
        .onDisappear { speech.stop() }
        // Keep the reader highlight in sync with the active spoken verse.
        .onChange(of: speech.currentVerseIndex) { newValue in
            highlightedIndex = newValue
        }
    }

    // MARK: - Derived text for the long-press menu

    private var pressedVerseTitle: String {
        guard let idx = pressedVerseIndex, verses.indices.contains(idx) else { return "Verse" }
        let name = BibleBooks.table.first(where: { $0.0 == bookOrdinal })?.1 ?? ""
        return "\(name) \(chapter):\(verses[idx].verse)"
    }

    private func verseReferenceText(_ idx: Int?) -> String {
        guard let idx, verses.indices.contains(idx) else { return "" }
        let name = BibleBooks.table.first(where: { $0.0 == bookOrdinal })?.1 ?? ""
        return "\(name) \(chapter):\(verses[idx].verse)"
    }

    // MARK: - Actions

    private func togglePlayback() {
        if speech.isSpeaking && !speech.isPaused {
            speech.pause()
        } else if speech.isPaused {
            speech.resume()
        } else {
            speech.playChapter(verses, fromIndex: highlightedIndex ?? topVisibleVerse ?? 0)
        }
    }

    private func handleTap(_ idx: Int) {
        // Tap = quick listen-from-here (fast path); long-press opens the full menu.
        if speech.hasLoadedVerses || speech.isSpeaking {
            speech.jumpTo(idx)
        } else {
            speech.playChapter(verses, fromIndex: idx)
        }
    }

    private func readAloudFromPressed() {
        guard let idx = pressedVerseIndex else { return }
        speech.playChapter(verses, fromIndex: idx)
    }

    private func readThisVerseOnly() {
        guard let idx = pressedVerseIndex, verses.indices.contains(idx) else { return }
        speech.readVerseOnly(verses[idx].text)
    }

    private func copyPressedVerse() {
        guard let idx = pressedVerseIndex, verses.indices.contains(idx) else { return }
        UIPasteboard.general.string = verseReferenceText(idx) + " — " + verses[idx].text
    }

    private func bookmark(_ targetIdx: Int?) {
        let target = targetIdx ?? topVisibleVerse ?? highlightedIndex ?? 0
        guard verses.indices.contains(target) else { return }
        let key = VerseKey(translationCode: translationCode, bookOrdinal: bookOrdinal,
                           chapter: chapter, verse: verses[target].verse)
        modelContext.insert(Bookmark(verseKey: key.id))
        try? modelContext.save()
        bookmarkFlash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { bookmarkFlash = false }
    }

    private func bookmarkCurrentPosition() {
        // Prefer the position the user actually scrolled to; fall back to playback position.
        bookmark(topVisibleVerse ?? speech.currentVerseIndex)
    }

    private func loadChapter() async {
        guard let db = library.database(for: translationCode) else { isLoading = false; return }
        let result: ([Verse], String) = await Task.detached(priority: .userInitiated) {
            (db.verses(bookOrdinal: bookOrdinal, chapter: chapter),
             BibleBooks.table.first(where: { $0.0 == bookOrdinal })?.1 ?? "")
        }.value
        verses = result.0
        bookName = result.1
        isLoading = false

        // If we were routed here with a target verse (e.g. from search), highlight it.
        if let tv = targetVerse {
            highlightedIndex = verses.firstIndex(where: { $0.verse == tv })
        }
    }
}

/// The reader's top action bar: Outline · Play/Pause · Bookmark, in that order.
/// Audio *settings* (voice, speed, pitch) live in the main Settings screen now,
/// so this bar only carries playback and navigation.
struct ReaderTopBar: View {
    let isPlaying: Bool
    let onPlayPause: () -> Void
    let onOutline: () -> Void
    let onBookmark: () -> Void
    @Binding var justBookmarked: Bool

    private var accent: Color { ReadingPrefs.shared.theme.swiftUIAccent }

    var body: some View {
        HStack(spacing: 32) {
            Button(action: onOutline) {
                VStack(spacing: 2) {
                    Image(systemName: "list.bullet.indent").font(.system(size: 19))
                    Text("Outline").font(.caption2)
                }
            }
            .accessibilityLabel("Chapter outline")

            Button(action: onPlayPause) {
                VStack(spacing: 2) {
                    Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(accent)
                    Text(isPlaying ? "Pause" : "Play").font(.caption2)
                }
            }
            .accessibilityLabel(isPlaying ? "Pause reading aloud" : "Play chapter aloud")

            Button(action: onBookmark) {
                VStack(spacing: 2) {
                    Image(systemName: justBookmarked ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 19))
                        .foregroundStyle(justBookmarked ? accent : Color.primary)
                    Text(justBookmarked ? "Saved" : "Save").font(.caption2)
                }
            }
            .accessibilityLabel("Bookmark this position")
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 36)
        .frame(maxWidth: .infinity)
        .background(Color(ReadingPrefs.shared.theme.colors().background.withAlphaComponent(0.5)))
    }
}
