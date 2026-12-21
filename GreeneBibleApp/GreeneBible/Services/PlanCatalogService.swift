import Foundation

/// One chapter within a reading plan (book ordinal + chapter number).
struct ChapterRef: Hashable {
    let bookOrdinal: Int
    let chapter: Int
}

/// One reading-plan day: a list of chapters (book ordinal + number).
struct PlanDay: Identifiable, Hashable {
    var id = UUID()
    let chapters: [ChapterRef]
}

/// A full reading plan as decoded from bundled plans.json.
struct ReadingPlan: Identifiable, Hashable {
    let id: String            // stable catalog id, e.g. "gospels30"
    let title: String
    let description: String
    let days: [PlanDay]

    var totalDays: Int { days.count }

    /// Chapters for a given 0-based day index (nil if out of range).
    func chapters(forDayIndex idx: Int) -> [ChapterRef]? {
        guard idx >= 0 && idx < days.count else { return nil }
        return days[idx].chapters
    }

    /// "Genesis 1" style label for one chapter entry.
    static func chapterLabel(bookOrdinal: Int, chapter: Int) -> String {
        let name = BibleBooks.table.first(where: { $0.0 == bookOrdinal })?.1 ?? "?"
        return "\(name) \(chapter)"
    }
}

/// Loads and caches the reading-plan catalog from the app bundle.
/// Observable so PlansTabView re-renders once decoding completes in .task.
final class PlanCatalogService: ObservableObject {
    static let shared = PlanCatalogService()

    @Published private(set) var plans: [ReadingPlan] = []
    @Published private(set) var attribution: String = ""
    private var loaded = false

    private init() {}

    func ensureLoaded() {
        guard !loaded else { return }
        defer { loaded = true }
        guard let url = Bundle.main.url(forResource: "plans", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return }

        struct Catalog: Decodable {
            let attribution: String?
            let plans: [RawPlan]
            struct RawPlan: Decodable {
                let id: String
                let title: String
                let description: String
                let days: [[ChapterEntry]]
                struct ChapterEntry: Decodable { let book: Int; let chapter: Int }
            }
        }

        guard let catalog = try? JSONDecoder().decode(Catalog.self, from: data) else { return }
        attribution = catalog.attribution ?? ""
        plans = catalog.plans.map { raw in
            ReadingPlan(id: raw.id, title: raw.title, description: raw.description,
                        days: raw.days.map { day in
                            PlanDay(chapters: day.map { ChapterRef(bookOrdinal: $0.book, chapter: $0.chapter) })
                        })
        }
    }

    func plan(withId id: String) -> ReadingPlan? {
        ensureLoaded()
        return plans.first(where: { $0.id == id })
    }
}