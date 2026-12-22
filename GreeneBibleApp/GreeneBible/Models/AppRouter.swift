import Foundation

/// App-wide tab/navigation coordination. Lets any tab (search results, saved
/// items, future notifications) jump the user into the Reader on another tab.
/// Tab indices match ContentView: 0 Inspire, 1 Read, 2 Plans, 3 Study, 4 Settings.
final class AppRouter: ObservableObject {
    @Published var selectedTab = 0   // launches on Inspire (home)
}