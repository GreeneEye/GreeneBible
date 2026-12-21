import SwiftUI

@main
struct GreeneBibleApp: App {
    @StateObject private var library = TranslationLibrary()
    @StateObject private var speech = SpeechService()
    @StateObject private var readNavigation = ReadNavigation()
    @StateObject private var appRouter = AppRouter()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(library)
                .environmentObject(speech)
                .environmentObject(readNavigation)
                .environmentObject(appRouter)
                .modelContainer(for: [Bookmark.self, Highlight.self, StudyNote.self, PlanProgress.self, ReminderSchedule.self])
                .onAppear(perform: library.bootstrap)
                .onOpenURL { url in
                    if let route = ReadNavigation.route(for: url) {
                        readNavigation.pendingRoute = route
                    }
                }
        }
    }

    init() {
        // Test hooks (automated/simulator verification only):
        //   --gb-deeplink read/chapter/43/3       → Read tab, John 3 reader
        //   --gb-deeplink compare/chapter/43/3    → Compare tab, KJV+WEB synced view
        //   --gb-deeplink study/search|saved|strongs → Study tab section
        //   --gb-deeplink plans | inspire          → Plans / Inspire tab (no route payload)
        // Tab prefix defaults to "read" for backward compatibility.
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "--gb-deeplink"), idx + 1 < args.count {
            let parts = args[idx + 1].split(separator: "/").map(String.init)
            var route = args[idx + 1]
            var tab = "read"
            if ["read", "compare", "study", "plans", "inspire"].contains(parts[0]) {
                tab = parts[0]
                route = Array(parts.dropFirst()).joined(separator: "/")
            }
            UserDefaults.standard.set(tab, forKey: "gb.debugTargetTab")
            if !route.isEmpty && route != tab {
                // Per-tab keys avoid cross-tab consumption races at launch.
                let key = tab == "compare" ? "gb.debugCompareJump"
                        : (tab == "study" ? "gb.debugStudyJump" : "gb.debugReadJump")
                UserDefaults.standard.set(route, forKey: key)
            }
        }
        // Optional prefilled search query for Study-tab automated checks.
        if let idx = args.firstIndex(of: "--gb-search"), idx + 1 < args.count {
            UserDefaults.standard.set(args[idx + 1], forKey: "gb.debugSearchQuery")
            UserDefaults.standard.set("study", forKey: "gb.debugTargetTab")
            UserDefaults.standard.set("search", forKey: "gb.debugStudyJump")
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var library: TranslationLibrary
    @EnvironmentObject private var readNavigation: ReadNavigation
    @EnvironmentObject private var appRouter: AppRouter
    /// First-run onboarding gate (persisted in UserDefaults).
    @State private var hasOnboarded = UserDefaults.standard.bool(forKey: "gb.onboarded")
    @State private var showSettings = false

    var body: some View {
        Group {
            if hasOnboarded {
                mainTabs
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button { showSettings = true } label: { Image(systemName: "gearshape") }
                                .accessibilityLabel("Settings")
                        }
                    }
                    .sheet(isPresented: $showSettings) { SettingsView() }
            } else {
                OnboardingView {
                    hasOnboarded = true
                    UserDefaults.standard.set(true, forKey: "gb.onboarded")
                }
            }
        }
    }

    private var mainTabs: some View {
        TabView(selection: $appRouter.selectedTab) {
            ReadTabView()
                .tag(0)
                .tabItem { Label("Read", systemImage: "book.fill") }
            CompareTabView()
                .tag(1)
                .tabItem { Label("Compare", systemImage: "square.on.square") }
            StudyTabView()
                .tag(2)
                .tabItem { Label("Study", systemImage: "magnifyingglass") }
            PlansTabView()
                .tag(3)
                .tabItem { Label("Plans", systemImage: "checklist") }
            InspireTabView()
                .tag(4)
                .tabItem { Label("Inspire", systemImage: "sun.and.horizon.fill") }
        }
        .tint(.indigo)
        // Any queued route (search result, saved item, notification deep link)
        // pulls the user into the Read tab.
        .onChange(of: readNavigation.pendingRoute) { newRoute in
            if newRoute != nil { appRouter.selectedTab = 0 }
        }
        .onAppear { applyDebugTargetTab() }
    }

    /// Test hook: `--gb-deeplink <tab>/...` selects the matching tab before any
    /// tab's deep-link consumption runs. No-op in normal (manual) use.
    private func applyDebugTargetTab() {
        guard let target = UserDefaults.standard.string(forKey: "gb.debugTargetTab") else { return }
        UserDefaults.standard.removeObject(forKey: "gb.debugTargetTab")
        switch target {
        case "read":    appRouter.selectedTab = 0
        case "compare": appRouter.selectedTab = 1
        case "study":   appRouter.selectedTab = 2
        case "plans":   appRouter.selectedTab = 3
        case "inspire": appRouter.selectedTab = 4
        default: break
        }
    }
}

// Placeholder removed — PlansTabView and InspireTabView now live in Views/Plans/
// and Views/Inspire/ respectively. Keeping the shell stable: tabs are wired above.