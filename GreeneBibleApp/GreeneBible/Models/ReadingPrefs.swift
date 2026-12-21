import SwiftUI

/// Reader theme options. Sepia is a fixed warm-paper look for long reading sessions.
enum ThemeKind: Int, CaseIterable, Identifiable {
    case system = 0, light = 1, dark = 2, sepia = 3
    var id: Int { rawValue }

    var label: String {
        switch self {
        case .system: return "Auto"
        case .light:  return "Light"
        case .dark:   return "Dark"
        case .sepia:  return "Sepia"
        }
    }

    /// Resolved colors for the attributed-string builder.
    func colors() -> (background: UIColor, text: UIColor, accent: UIColor) {
        switch self {
        case .system:
            return (UIColor.systemBackground, UIColor.label, UIColor.secondaryLabel)
        case .light:
            return (UIColor.white, UIColor.black.withAlphaComponent(0.87), UIColor.systemGray)
        case .dark:
            return (UIColor(white: 0.10, alpha: 1), UIColor.white.withAlphaComponent(0.92), UIColor.systemGray2)
        case .sepia:
            return (UIColor(red: 0.957, green: 0.925, blue: 0.847, alpha: 1),   // #F4ECD8
                    UIColor(red: 0.357, green: 0.275, blue: 0.212, alpha: 1),   // #5B4636
                    UIColor(red: 0.545, green: 0.435, blue: 0.325, alpha: 1))   // #8B6F53
        }
    }
}

/// Singleton typography preferences backed by UserDefaults.
/// Single shared instance so the settings sheet and reader stay in sync.
final class ReadingPrefs: ObservableObject {
    static let shared = ReadingPrefs()

    @Published var fontFamily: String {
        didSet { UserDefaults.standard.set(fontFamily, forKey: "gb.fontFamily") }
    }
    @Published var fontSize: Double {
        didSet { UserDefaults.standard.set(fontSize, forKey: "gb.fontSize") }
    }
    @Published var lineSpacingMultiplier: Double {
        didSet { UserDefaults.standard.set(lineSpacingMultiplier, forKey: "gb.lineSpacing") }
    }
    @Published var kerning: Double {
        didSet { UserDefaults.standard.set(kerning, forKey: "gb.kerning") }
    }
    @Published var verseGap: Double {
        didSet { UserDefaults.standard.set(verseGap, forKey: "gb.verseGap") }
    }
    @Published var theme: ThemeKind {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: "gb.theme") }
    }
    @Published var showVerseNumbers: Bool {
        didSet { UserDefaults.standard.set(showVerseNumbers, forKey: "gb.showVerseNumbers") }
    }

    private init() {
        let d = UserDefaults.standard
        fontFamily = d.string(forKey: "gb.fontFamily") ?? ""
        fontSize = d.object(forKey: "gb.fontSize") as? Double ?? 18
        lineSpacingMultiplier = d.object(forKey: "gb.lineSpacing") as? Double ?? 1.25
        kerning = d.object(forKey: "gb.kerning") as? Double ?? 0
        verseGap = d.object(forKey: "gb.verseGap") as? Double ?? 10
        theme = ThemeKind(rawValue: d.integer(forKey: "gb.theme")) ?? .system
        showVerseNumbers = d.object(forKey: "gb.showVerseNumbers") as? Bool ?? true
    }

    /// Resolve a concrete UIFont from the chosen family + size, falling back to system.
    func resolveFont(size: CGFloat) -> UIFont {
        if !fontFamily.isEmpty, let f = UIFont(name: fontFamily, size: size) {
            return f
        }
        // Try common curated families before generic system fallback.
        for candidate in ["New York", "Georgia", "Palatino", "Baskerville", "Charter"] {
            if let f = UIFont(name: candidate, size: size) { return f }
        }
        return UIFont.systemFont(ofSize: size)
    }

    /// Curated quick-pick families (only those actually installed on device).
    static var curatedFamilies: [String] {
        let installed = Set(UIFont.familyNames)
        return ["New York", "Georgia", "Palatino", "Charter", "Baskerville",
                "Optima", "Avenir Next", "Helvetica Neue", "Menlo"].filter { installed.contains($0) }
    }

    /// SwiftUI `Font` mirroring the reader typography settings (used by Compare
    /// and other SwiftUI text views; resolveFont is for UIKit attributed strings).
    func swiftUIFamily(size: CGFloat) -> Font {
        if !fontFamily.isEmpty, UIFont(name: fontFamily, size: size) != nil {
            return .custom(fontFamily, size: size)
        }
        for candidate in ["New York", "Georgia", "Palatino", "Charter"] {
            if UIFont(name: candidate, size: size) != nil {
                return .custom(candidate, size: size)
            }
        }
        return .system(size: size, design: .serif)
    }

    /// All font families available on the device (includes user-installed fonts).
    static var allFamilies: [String] {
        UIFont.familyNames.sorted()
    }
}