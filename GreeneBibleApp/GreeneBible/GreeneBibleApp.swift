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
                .onAppear {
                    library.bootstrap()
                    // Pick up any previously downloaded neural voice model.
                    NeuralVoiceService.shared.bootstrap()
                }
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
        // Mark onboarding complete so automated checks skip the intro carousel.
        if args.contains("--gb-onboard") {
            UserDefaults.standard.set(true, forKey: "gb.onboarded")
        }
        if let idx = args.firstIndex(of: "--gb-deeplink"), idx + 1 < args.count {
            let parts = args[idx + 1].split(separator: "/").map(String.init)
            var route = args[idx + 1]
            var tab = "read"
            if ["read", "compare", "study", "plans", "inspire", "settings"].contains(parts[0]) {
                tab = parts[0]
                route = Array(parts.dropFirst()).joined(separator: "/")
            }
            UserDefaults.standard.set(tab, forKey: "gb.debugTargetTab")
            if tab == "compare" {
                // Compare now lives inside the Read tab: pre-select compare mode
                // so ReadTabView consumes gb.debugCompareJump on appear.
                UserDefaults.standard.set(1, forKey: "gb.readMode")
            }
            if !route.isEmpty && route != tab {
                // Per-tab keys avoid cross-tab consumption races at launch.
                let key = tab == "compare" ? "gb.debugCompareJump"
                        : (tab == "study" ? "gb.debugStudyJump" : "gb.debugReadJump")
                UserDefaults.standard.set(route, forKey: key)
            }
        }
        // Optional theme override for automated visual verification (--gb-theme N).
        if let idx = args.firstIndex(of: "--gb-theme"), idx + 1 < args.count {
            UserDefaults.standard.set(Int(args[idx + 1]) ?? 0, forKey: "gb.theme")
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
    /// UI language (persisted; runtime switch without restart).
    @ObservedObject private var strings = AppStrings.shared
    /// Observed so tab tint + appearance update the instant a theme is chosen.
    @ObservedObject private var prefs = ReadingPrefs.shared
    /// First-run onboarding gate (persisted in UserDefaults).
    @State private var hasOnboarded = UserDefaults.standard.bool(forKey: "gb.onboarded")

    var body: some View {
        Group {
            if hasOnboarded {
                mainTabs
            } else {
                OnboardingView {
                    hasOnboarded = true
                    UserDefaults.standard.set(true, forKey: "gb.onboarded")
                }
            }
        }
    }

    /// Tab order per design review: Inspire home → Read (with Compare selector)
    /// → Plans → Study → Settings.
    private var mainTabs: some View {
        TabView(selection: $appRouter.selectedTab) {
            InspireTabView()
                .tag(0)
                .tabItem { Label(strings.t("Inspire"), systemImage: "sun.and.horizon.fill") }
            ReadTabView()
                .tag(1)
                .tabItem { Label(strings.t("Read"), systemImage: "book.fill") }
            PlansTabView()
                .tag(2)
                .tabItem { Label(strings.t("Plans"), systemImage: "checklist") }
            StudyTabView()
                .tag(3)
                .tabItem { Label(strings.t("Study"), systemImage: "magnifyingglass") }
            SettingsView()
                .tag(4)
                .tabItem { Label(strings.t("Settings"), systemImage: "gearshape") }
        }
        .tint(prefs.theme.swiftUIAccent)
        // Force system appearance app-wide so nav/tab chrome follows Dark/Night.
        .preferredColorScheme(prefs.theme.preferredScheme)
        // Any queued route (search result, saved item, notification deep link)
        // pulls the user into the Read tab.
        .onChange(of: readNavigation.pendingRoute) { newRoute in
            if newRoute != nil { appRouter.selectedTab = 1 }
        }
        .onAppear { applyDebugTargetTab() }
    }

    /// Test hook: `--gb-deeplink <tab>/...` selects the matching tab before any
    /// tab's deep-link consumption runs. No-op in normal (manual) use.
    private func applyDebugTargetTab() {
        guard let target = UserDefaults.standard.string(forKey: "gb.debugTargetTab") else { return }
        UserDefaults.standard.removeObject(forKey: "gb.debugTargetTab")
        switch target {
        case "read":     appRouter.selectedTab = 1
        case "compare":  appRouter.selectedTab = 1   // Compare now lives inside Read.
        case "study":    appRouter.selectedTab = 3
        case "plans":    appRouter.selectedTab = 2
        case "inspire":  appRouter.selectedTab = 0
        case "settings": appRouter.selectedTab = 4
        default: break
        }
    }
}

// Placeholder removed — PlansTabView and InspireTabView now live in Views/Plans/
// and Views/Inspire/ respectively. Keeping the shell stable: tabs are wired above.