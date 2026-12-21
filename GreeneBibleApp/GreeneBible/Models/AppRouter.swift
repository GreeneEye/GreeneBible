import Foundation

/// App-wide tab/navigation coordination. Lets any tab (search results, saved
/// items, future notifications) jump the user into the Reader on another tab.
/// Currently exposes just the selected tab; ContentView watches
/// readNavigation.pendingRoute and switches to Read when a route is queued.
final class AppRouter: ObservableObject {
    @Published var selectedTab = 0
}