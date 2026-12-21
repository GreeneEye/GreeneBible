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
        // Test hook: `--gb-deeplink chapter/43/3` on launch opens a chapter directly.
        // Lets automated/simulator flows skip the iOS open-URL confirmation dialog.
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "--gb-deeplink"), idx + 1 < args.count {
            UserDefaults.standard.set(args[idx + 1], forKey: "gb.debugJump")
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var library: TranslationLibrary

    var body: some View {
        TabView {
            ReadTabView()
                .tabItem { Label("Read", systemImage: "book.fill") }
            StudyTabView()
                .tabItem { Label("Study", systemImage: "magnifyingglass") }
            PlansTabView()
                .tabItem { Label("Plans", systemImage: "checklist") }
            InspireTabView()
                .tabItem { Label("Inspire", systemImage: "sun.and.horizon.fill") }
        }
        .tint(.indigo)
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