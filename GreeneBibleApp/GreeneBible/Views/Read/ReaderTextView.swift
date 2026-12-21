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
                // Re-render with highlight background on the active verse only.
                var hl = tv.attributedText.mutableCopy() as? NSMutableAttributedString
                hl?.addAttribute(.backgroundColor, value: UIColor.systemYellow.withAlphaComponent(0.28), range: range)
                if let hm = hl { tv.attributedText = hm }
            }
            tv.scrollRangeToVisible(range)
        }
    }

    static func dismantleUIView(_ uiView: UITextView, coordinator: Coordinator) {
        coordinator.detach()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onVerseTap: onVerseTap) }

    final class Coordinator: NSObject, UITextViewDelegate {
        var verseRanges: [Int: NSRange] = [:]
        weak var textView: UITextView?
        let onVerseTap: ((Int) -> Void)?

        init(onVerseTap: ((Int) -> Void)?) { self.onVerseTap = onVerseTap }

        @objc func handleTap(_ g: UITapGestureRecognizer) {
            guard let tv = textView else { return }
            let pt = tv.convert(g.location(in: tv), from: nil)
            // Map tap point to a character index in the attributed text.
            let lm = tv.layoutManager
            let idx = Int(lm.characterIndex(for: pt, in: tv.textContainer, fractionOfDistanceBetweenInsertionPoints: nil))
            guard !verseRanges.isEmpty else { return }
            // Find which verse range contains (or precedes) the tapped index.
            var candidate: Int? = nil
            for (verseIdx, range) in verseRanges.sorted(by: { $0.value.location < $1.value.location }) {
                if NSLocationInRange(idx, range) { candidate = verseIdx; break }
                if range.location > idx { break }
                candidate = verseIdx
            }
            if let c = candidate { onVerseTap?(c) }
        }

        func detach() { /* no persistent resources */ }

        // Delegate stubs (keep default selection behavior).
        func textViewDidChangeSelection(_ textView: UITextView) {}
    }
}