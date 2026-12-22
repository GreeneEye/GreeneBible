import UIKit
import SwiftUI

/// Builds the chapter NSAttributedString from verses + reading preferences.
/// Returns the attributed string plus each verse's character range so the UI can
/// highlight / scroll to a specific verse (speech alignment, tap-to-listen).
enum ChapterAttributedStringBuilder {
    struct Result {
        let attributed: NSAttributedString
        var verseRanges: [Int: NSRange]   // verse index -> range in attributed text
        var fullLength: Int
    }

    static func build(verses: [Verse], prefs: ReadingPrefs, showVerseNumbers: Bool) -> Result {
        let font = prefs.resolveFont(size: CGFloat(prefs.fontSize))
        let (bg, textColor, accent) = prefs.theme.colors()
        let para = NSMutableParagraphStyle()
        para.lineHeightMultiple = prefs.lineSpacingMultiplier   // Double, not CGFloat
        para.paragraphSpacing = CGFloat(prefs.verseGap)

        var baseAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: para,
        ]
        if prefs.kerning != 0 {
            baseAttrs[.kern] = CGFloat(prefs.kerning)
        }

        let attributed = NSMutableAttributedString()
        var verseRanges: [Int: NSRange] = [:]

        for (idx, v) in verses.enumerated() {
            let start = attributed.length
            if showVerseNumbers {
                let numText = "\(v.verse) "
                let numAttrs: [NSAttributedString.Key: Any] = [
                    .font: font.withSize(font.pointSize * 0.7),
                    .foregroundColor: accent,
                    .baselineOffset: font.pointSize * 0.35,   // superscript-ish lift
                ]
                attributed.append(NSAttributedString(string: numText, attributes: numAttrs))
            }
            attributed.append(NSAttributedString(string: v.text, attributes: baseAttrs))
            if prefs.splitVerses && idx < verses.count - 1 {
                // Line-per-verse mode: break after every verse except the last.
                attributed.append(NSAttributedString(
                    string: "\n",
                    attributes: [.paragraphStyle: para]))
            }
            verseRanges[idx] = NSRange(location: start, length: attributed.length - start)
        }

        return Result(attributed: attributed, verseRanges: verseRanges, fullLength: attributed.length)
    }
}

/// UITextView wrapper: read-only selectable text with tap-to-verse detection,
/// active-verse highlighting (speech), and theme background.
struct ReaderTextView: UIViewRepresentable {
    let verses: [Verse]
    @ObservedObject var prefs: ReadingPrefs
    /// Index of the verse currently being spoken (for highlight + auto-scroll).
    @Binding var highlightedVerseIndex: Int?
    var onVerseTap: ((Int) -> Void)?
    /// Fires when the user long-presses; reports the verse index under the finger.
    var onVerseLongPress: ((Int) -> Void)?
    /// Fires when scrolling settles; reports the verse at the top of the viewport
    /// (used by the bookmark button to save the true reading position).
    var onTopVisibleVerseChanged: ((Int?) -> Void)?

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.isScrollEnabled = true
        tv.alwaysBounceVertical = true
        tv.allowsEditingTextAttributes = false
        tv.dataDetectorTypes = []
        tv.delegate = context.coordinator
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tv.addGestureRecognizer(tap)
        // Long-press selects the specific verse for the read/copy/bookmark menu.
        let press = UILongPressGestureRecognizer(target: context.coordinator,
                                                 action: #selector(Coordinator.handleLongPress(_:)))
        press.minimumPressDuration = 0.35
        tv.addGestureRecognizer(press)
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        let result = ChapterAttributedStringBuilder.build(verses: verses, prefs: prefs, showVerseNumbers: prefs.showVerseNumbers)
        tv.attributedText = result.attributed
        context.coordinator.verseRanges = result.verseRanges
        context.coordinator.textView = tv
        tv.backgroundColor = prefs.theme.colors().background   // already a UIColor

        // Highlight the speaking verse + keep it visible.
        if let idx = highlightedVerseIndex, verses.indices.contains(idx),
           let range = result.verseRanges[idx] {
            if tv.attributedText.length > 0 {
                // Re-render with theme highlight on the active verse only.
                var hl = tv.attributedText.mutableCopy() as? NSMutableAttributedString
                hl?.addAttribute(.backgroundColor, value: prefs.theme.highlightColor, range: range)
                if let hm = hl { tv.attributedText = hm }
            }
            tv.scrollRangeToVisible(range)
        }
    }

    static func dismantleUIView(_ uiView: UITextView, coordinator: Coordinator) {
        coordinator.detach()
    }

    func makeCoordinator() -> Coordinator {
        let c = Coordinator(onVerseTap: onVerseTap, onVerseLongPress: onVerseLongPress)
        c.onTopVisibleVerseChanged = onTopVisibleVerseChanged
        return c
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var verseRanges: [Int: NSRange] = [:]
        weak var textView: UITextView?
        let onVerseTap: ((Int) -> Void)?
        let onVerseLongPress: ((Int) -> Void)?
        /// Fires when scrolling settles; reports the verse at the top of the viewport.
        var onTopVisibleVerseChanged: ((Int?) -> Void)?

        init(onVerseTap: ((Int) -> Void)?, onVerseLongPress: ((Int) -> Void)?) {
            self.onVerseTap = onVerseTap
            self.onVerseLongPress = onVerseLongPress
        }

        /// Resolve a point in the text view to the verse index containing it.
        private func verseIndex(at locationInTextView: CGPoint, from tv: UITextView) -> Int? {
            let pt = tv.convert(locationInTextView, from: nil)
            let lm = tv.layoutManager
            let idx = Int(lm.characterIndex(for: pt, in: tv.textContainer, fractionOfDistanceBetweenInsertionPoints: nil))
            guard !verseRanges.isEmpty else { return nil }
            var candidate: Int? = nil
            for (verseIdx, range) in verseRanges.sorted(by: { $0.value.location < $1.value.location }) {
                if NSLocationInRange(idx, range) { return verseIdx }
                if range.location > idx { break }
                candidate = verseIdx
            }
            return candidate
        }

        @objc func handleTap(_ g: UITapGestureRecognizer) {
            guard let tv = textView else { return }
            if let c = verseIndex(at: g.location(in: tv), from: tv) { onVerseTap?(c) }
        }

        @objc func handleLongPress(_ g: UILongPressGestureRecognizer) {
            guard g.state == .began, let tv = textView else { return }
            if let c = verseIndex(at: g.location(in: tv), from: tv) { onVerseLongPress?(c) }
        }

        func detach() { /* no persistent resources */ }

        // Delegate stubs (keep default selection behavior).
        func textViewDidChangeSelection(_ textView: UITextView) {}

        /// When scrolling stops, report which verse sits at the top of the view so
        /// the bookmark button can save the user's actual reading position.
        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { announceTopVerse() }
        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willContinue: Bool) {
            if !willContinue { announceTopVerse() }
        }

        private func announceTopVerse() {
            guard let tv = textView else { return }
            // Character index just inside the top edge of the visible viewport.
            let topPoint = CGPoint(x: tv.textContainerInset.left + 1, y: tv.contentOffset.y + tv.textContainerInset.top + 2)
            if let idx = verseIndex(at: topPoint, from: tv) { onTopVisibleVerseChanged?(idx) }
        }
    }
}