import Foundation

/// Routes deep links like `greenebible://chapter/43/3` (John 3) into the Read tab's
/// navigation path. Will also back notification taps for verse-of-the-day in Phase 5.
final class ReadNavigation: ObservableObject {
    @Published var pendingRoute: ReadRoute?

    /// Parse a greenebible:// deep link; returns nil for unrecognized URLs.
    static func route(for url: URL) -> ReadRoute? {
        guard url.scheme == "greenebible" else { return nil }
        let parts = url.pathComponents.filter { !$0.isEmpty }
        switch parts.first {
        case "book":
            guard parts.count > 1, let ord = Int(parts[1]) else { return nil }
            return .book(ord)
        case "chapter":
            guard parts.count > 2,
                  let ord = Int(parts[1]),
                  let ch = Int(parts[2]),
                  ord >= 1, ord <= 66, ch >= 1 else { return nil }
            // Optional verse target: greenebible://chapter/43/3/16 → John 3:16.
            let targetVerse = parts.count > 3 ? Int(parts[3]) : nil
            return .chapter(bookOrdinal: ord, chapter: ch, verse: targetVerse)
        default:
            return nil
        }
    }
}