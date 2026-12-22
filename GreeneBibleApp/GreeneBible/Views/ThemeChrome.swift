import SwiftUI

/// Paints the active theme's page color behind any scrollable container so
/// parchment/night reads as one continuous surface instead of a white sheet.
/// Observes ReadingPrefs so switching themes re-renders instantly.
struct GreeneScrollTheme: ViewModifier {
    @ObservedObject var prefs: ReadingPrefs

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .toolbarBackground(prefs.theme.pageColor ?? Color(uiColor: .systemGroupedBackground),
                               for: .navigationBar)
    }
}

/// Plain themed page background for stack roots whose children mix lists and chrome.
struct GreenePageTheme: ViewModifier {
    @ObservedObject var prefs: ReadingPrefs

    func body(content: Content) -> some View {
        content.background(prefs.theme.pageColor ?? Color.clear)
    }
}

extension View {
    /// Apply the active theme to a List/ScrollView (hides its default background).
    func greeneScrollTheme() -> some View {
        modifier(GreeneScrollTheme(prefs: ReadingPrefs.shared))
    }

    /// Apply the active theme's page color behind a navigation stack root.
    func greenePage() -> some View {
        modifier(GreenePageTheme(prefs: ReadingPrefs.shared))
    }
}