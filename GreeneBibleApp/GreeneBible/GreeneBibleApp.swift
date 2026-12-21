import SwiftUI

@main
struct GreeneBibleApp: App {
    @StateObject private var library = TranslationLibrary()
    @StateObject private var speech = SpeechService()
    @StateObject private var readNavigation = ReadNavigation()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(library)
                .environmentObject(speech)
                .environmentObject(readNavigation)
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
        //   --gb-deeplink read/chapter/43/3     → Read tab, John 3 reader
        //   --gb-deeplink compare/chapter/43/3  → Compare tab, KJV+WEB synced view
        // Tab prefix defaults to "read" for backward compatibility.
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "--gb-deeplink"), idx + 1 < args.count {
            let parts = args[idx + 1].split(separator: "/").map(String.init)
            var route = args[idx + 1]
            var tab = "read"
            if ["read", "compare"].contains(parts[0]) {
                tab = parts[0]
                route = Array(parts.dropFirst()).joined(separator: "/")
            }
            // Per-tab keys avoid cross-tab consumption races at launch.
            let key = tab == "compare" ? "gb.debugCompareJump" : "gb.debugReadJump"
            UserDefaults.standard.set(tab, forKey: "gb.debugTargetTab")
            UserDefaults.standard.set(route, forKey: key)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var library: TranslationLibrary
    // Test hook: --gb-tab sets the initial tab (0=Read, 1=Compare, …).
    @State private var selectedTab: Int = UserDefaults.standard.integer(forKey: "gb.debugTab")

    var body: some View {
        TabView(selection: $selectedTab) {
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
        .onAppear { applyDebugTargetTab() }
    }

    /// Test hook: `--gb-deeplink <tab>/...` selects the matching tab before any
    /// tab's deep-link consumption runs. No-op in normal (manual) use.
    private func applyDebugTargetTab() {
        guard let target = UserDefaults.standard.string(forKey: "gb.debugTargetTab") else { return }
        UserDefaults.standard.removeObject(forKey: "gb.debugTargetTab")
        switch target {
        case "read":    selectedTab = 0
        case "compare": selectedTab = 1
        case "study":   selectedTab = 2
        case "plans":   selectedTab = 3
        case "inspire": selectedTab = 4
        default: break
        }
    }
}

// Placeholder tabs — built in later phases. Keeping the shell stable now.
struct StudyTabView: View {
    var body: some View {
        ContentUnavailableView("Study", systemImage: "magnifyingglass",
                               description: Text("Search, bookmarks & notes arrive in Phase 4."))
    }
}

struct PlansTabView: View {
    var body: some View {
        ContentUnavailableView("Reading Plans", systemImage: "checklist",
                               description: Text("Plans & progress tracking arrive in Phase 5."))
    }
}

struct InspireTabView: View {
    var body: some View {
        ContentUnavailableView("Inspire", systemImage: "sun.and.horizon.fill",
                               description: Text("Verse-of-the-day reminders arrive in Phase 5."))
    }
}