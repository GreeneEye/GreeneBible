import Foundation

/// One Strong's lexicon entry as stored in bundled strongs.json.
struct StrongEntry: Identifiable, Hashable {
    var id: String { key }
    let key: String          // "H7225" or "G2368"
    let lemma: String        // original-script word (or "" if absent)
    let transliteration: String
    let definition: String

    /// Human label, e.g. "Strong's H7225 — ḥesed".
    var displayTitle: String {
        let base = "H" == key.prefix(1) ? "Hebrew \(key)" : "Greek \(key)"
        return transliteration.isEmpty ? base : "\(base) — \(transliteration)"
    }
}

/// Loads the bundled Strong's lexicon once (lazy, on first use) and serves
/// exact-key lookups plus prefix/definition search for the study UI.
final class StrongLexiconService {
    static let shared = StrongLexiconService()

    private var entries: [String: StrongEntry] = [:]
    private(set) var attribution: String = ""
    private var loaded = false

    private init() {}

    /// Must be called once from a background task before first lookup.
    func ensureLoaded() {
        guard !loaded else { return }
        defer { loaded = true }
        guard let url = Bundle.main.url(forResource: "strongs", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return }
        struct Envelope: Decodable {
            let attribution: String?
            let entries: [String: Entry]
            struct Entry: Decodable { let lemma: String?; let translit: String?; let def: String? }
        }
        guard let env = try? JSONDecoder().decode(Envelope.self, from: data) else { return }
        attribution = env.attribution ?? ""
        var map: [String: StrongEntry] = [:]
        map.reserveCapacity(env.entries.count)
        for (key, e) in env.entries {
            map[key] = StrongEntry(key: key,
                                    lemma: e.lemma ?? "",
                                    transliteration: e.translit ?? "",
                                    definition: e.def ?? "")
        }
        entries = map
    }

    /// Exact lookup, e.g. lookup("H7225") or lookup("G2368").
    func lookup(_ key: String) -> StrongEntry? {
        ensureLoaded()
        return entries[key.uppercased()]
    }

    /// Search by definition text, transliteration, or Strong's number (e.g. "7225"
    /// matches H7225/G7225; "lovingkindness" matches definitions), capped for UI.
    func search(query: String, limit: Int = 60) -> [StrongEntry] {
        ensureLoaded()
        let q = query.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        var out: [StrongEntry] = []
        for e in entries.values {
            if e.key.lowercased().contains(q)
                || e.definition.lowercased().contains(q)
                || e.transliteration.lowercased().contains(q) {
                out.append(e)
                if out.count >= limit { break }
            }
        }
        return out.sorted { $0.key < $1.key }
    }

    /// All loaded keys for alphabet browsing (e.g. filter by prefix "H7").
    func keys(prefix: String, limit: Int = 200) -> [String] {
        ensureLoaded()
        let p = prefix.uppercased()
        let matched = entries.keys.filter { $0.hasPrefix(p) }.sorted()
        return Array(matched.prefix(limit))
    }
}