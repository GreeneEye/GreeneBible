import SwiftUI
import SwiftData

/// Plans tab: catalog of bundled reading plans with start/continue and progress.
struct PlansTabView: View {
    @EnvironmentObject private var library: TranslationLibrary
    @EnvironmentObject private var readNavigation: ReadNavigation
    @Query(sort: \PlanProgress.startedOn, order: .reverse) private var progressRecords: [PlanProgress]
    @Environment(\.modelContext) private var modelContext

    @State private var planDetail: ReadingPlan?
    /// Observed so the list re-renders when ensureLoaded() finishes decoding.
    @ObservedObject private var catalogService = PlanCatalogService.shared

    var body: some View {
        NavigationStack {
            List {
                ForEach(catalogService.plans) { plan in
                    PlanRow(plan: plan, progress: progress(for: plan.id))
                        .contentShape(Rectangle())
                        .onTapGesture { planDetail = plan }
                }
            }
            .greeneScrollTheme()
            .navigationTitle("Plans")
            .navigationDestination(item: $planDetail) { plan in
                PlanDetailView(plan: plan)
            }
            .task { PlanCatalogService.shared.ensureLoaded() }
        }
    }

    private func progress(for planId: String) -> PlanProgress? {
        progressRecords.first(where: { $0.planId == planId })
    }
}

/// One catalog row: title, description, and a progress bar if started.
struct PlanRow: View {
    let plan: ReadingPlan
    var progress: PlanProgress?

    private var fraction: Double {
        guard let p = progress else { return 0 }
        return min(1, Double(p.completedDays) / Double(max(1, plan.totalDays)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(plan.title).font(.headline)
            Text(plan.description).font(.caption).foregroundStyle(.secondary)
            if let p = progress {
                HStack {
                    ProgressView(value: fraction)
                        .tint(ReadingPrefs.shared.theme.swiftUIAccent)
                    Text("\(p.completedDays)/\(plan.totalDays) days")
                        .font(.caption2).foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            } else {
                Text("Not started · \(plan.totalDays) days").font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Detail: list of days with chapters; tap a chapter to open the reader.
struct PlanDetailView: View {
    let plan: ReadingPlan
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var readNavigation: ReadNavigation
    @Query private var allProgress: [PlanProgress]

    @State private var todayIndex: Int = 0

    var body: some View {
        List {
            Section(header: Text("Today")) {
                ForEach(Array((plan.chapters(forDayIndex: todayIndex) ?? []).enumerated()), id: \.offset) { _, item in
                    PlanChapterRow(planId: plan.id, bookOrdinal: item.bookOrdinal, chapter: item.chapter)
                }
            }
            Section(header: Text("All days")) {
                ForEach(Array(plan.days.enumerated()), id: \.offset) { idx, day in
                    DisclosureGroup(isExpanded: .constant(idx == todayIndex)) {
                        ForEach(Array(day.chapters.enumerated()), id: \.offset) { _, item in
                            PlanChapterRow(planId: plan.id, bookOrdinal: item.bookOrdinal, chapter: item.chapter,
                                           isCompleted: idx < todayIndex)
                        }
                    } label: {
                        HStack {
                            Text("Day \(idx + 1)").font(.subheadline.weight(idx == todayIndex ? .semibold : .regular))
                            Spacer()
                            Text("\(day.chapters.count) ch").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .greeneScrollTheme()
        .navigationTitle(plan.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(progressForThisPlan == nil ? "Start" : "Mark today done") { startOrMarkDone() }
                    .disabled(progressForThisPlan != nil && progressForThisPlan!.completedDays >= plan.totalDays)
            }
        }
        .onAppear {
            todayIndex = progressForThisPlan?.dayIndexForToday(totalDays: plan.totalDays) ?? 0
        }
    }

    private var progressForThisPlan: PlanProgress? {
        allProgress.first(where: { $0.planId == plan.id })
    }

    private func startOrMarkDone() {
        if let p = progressForThisPlan {
            // Advance only if today's slot is the next uncompleted day.
            let idx = p.dayIndexForToday(totalDays: plan.totalDays) ?? 0
            if idx == p.completedDays {
                p.completedDays += 1
            }
        } else {
            modelContext.insert(PlanProgress(planId: plan.id, completedDays: 1))
            todayIndex = min(1, plan.totalDays - 1)
        }
    }
}

/// Tappable chapter row inside a plan; opens the reader at that chapter.
struct PlanChapterRow: View {
    let planId: String
    let bookOrdinal: Int
    let chapter: Int
    var isCompleted: Bool = false
    @EnvironmentObject private var readNavigation: ReadNavigation

    var body: some View {
        Button {
            readNavigation.pendingRoute = .chapter(bookOrdinal: bookOrdinal, chapter: chapter, verse: nil)
        } label: {
            HStack {
                Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isCompleted ? .green : .secondary)
                Text(ReadingPlan.chapterLabel(bookOrdinal: bookOrdinal, chapter: chapter))
                    .font(.body)
                Spacer()
            }
        }
    }
}