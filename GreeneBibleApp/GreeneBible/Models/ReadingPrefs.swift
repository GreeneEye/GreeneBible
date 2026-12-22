import SwiftUI

/// Reader theme options. Parchment Olive is the signature Greene Bible look:
/// warm aged-paper background with olive-green accents for an ancient Hebraic feel.
enum ThemeKind: Int, CaseIterable, Identifiable {
    case parchmentOlive = 0   // default — warm parchment + olive details
    case system = 1
    case light = 2
    case dark = 3
    case night = 4            // deep warm near-black — nighttime reading comfort
    case lowLight = 5         // dimmed parchment — reduced luminance, soft contrast

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .parchmentOlive: return "Parchment"
        case .system:         return "Auto"
        case .light:          return "Light"
        case .dark:           return "Dark"
        case .night:          return "Night"
        case .lowLight:       return "Low Light"
        }
    }

    /// Suggested ordering for pickers (reading-first grouping).
    static var pickerOrder: [ThemeKind] { [.parchmentOlive, .lowLight, .night, .dark, .system, .light] }

    /// Resolved colors for the attributed-string builder.
    func colors() -> (background: UIColor, text: UIColor, accent: UIColor) {
        switch self {
        case .parchmentOlive:
            // Aged parchment ground; deep olive-brown ink; olive branch accents.
            return (UIColor(red: 0.957, green: 0.929, blue: 0.863, alpha: 1),   // #F4EDDC
                    UIColor(red: 0.286, green: 0.255, blue: 0.188, alpha: 1),   // #484130 warm dark olive-brown
                    UIColor(red: 0.412, green: 0.475, blue: 0.278, alpha: 1))   // #697947 olive green
        case .night:
            // Near-black with a warm cast; ivory text that never glares; muted olive-gold accents.
            return (UIColor(red: 0.086, green: 0.071, blue: 0.055, alpha: 1),   // #16120E
                    UIColor(red: 0.914, green: 0.878, blue: 0.808, alpha: 1),   // #E9E0CE
                    UIColor(red: 0.639, green: 0.706, blue: 0.451, alpha: 1))   // #A3B473
        case .lowLight:
            // Dimmed parchment — everything a step darker/softer than daylight paper.
            return (UIColor(red: 0.871, green: 0.847, blue: 0.784, alpha: 1),   // #DED8C7
                    UIColor(red: 0.337, green: 0.310, blue: 0.251, alpha: 1),   // #564F40
                    UIColor(red: 0.494, green: 0.549, blue: 0.361, alpha: 1))   // #7E8C5D
        case .system:
            return (UIColor.systemBackground, UIColor.label, UIColor.secondaryLabel)
        case .light:
            return (UIColor.white, UIColor.black.withAlphaComponent(0.87), UIColor.systemGray)
        case .dark:
            return (UIColor(white: 0.10, alpha: 1), UIColor.white.withAlphaComponent(0.92), UIColor.systemGray2)
        }
    }

    /// Highlight tint shown behind the verse currently being spoken aloud.
    var highlightColor: UIColor {
        switch self {
        case .parchmentOlive: return UIColor(red: 0.616, green: 0.702, blue: 0.435, alpha: 0.30) // soft olive wash
        case .night:          return UIColor(red: 0.83, green: 0.69, blue: 0.35, alpha: 0.20)    // warm lamplight wash
        case .lowLight:       return UIColor(red: 0.596, green: 0.655, blue: 0.451, alpha: 0.22) // muted olive wash
        default:              return UIColor.systemYellow.withAlphaComponent(0.28)
        }
    }

    /// Whole-app page background per theme (nil = leave system backgrounds alone).
    var pageColor: Color? {
        switch self {
        case .parchmentOlive: return Color(red: 0.957, green: 0.929, blue: 0.863)
        case .night:          return Color(red: 0.086, green: 0.071, blue: 0.055)
        case .lowLight:       return Color(red: 0.871, green: 0.847, blue: 0.784)
        case .dark:           return Color(white: 0.10)
        case .system, .light: return nil
        }
    }

    /// System appearance forced app-wide so nav/tab chrome follows Dark/Night themes.
    var preferredScheme: ColorScheme? {
        switch self {
        case .night, .dark:                   return .dark
        case .parchmentOlive, .lowLight, .light: return .light
        case .system:                         return nil
        }
    }

    /// SwiftUI accent used across the app chrome (tints, section icons, links).
    var swiftUIAccent: Color {
        switch self {
        case .parchmentOlive: return Color(red: 0.412, green: 0.475, blue: 0.278)
        case .night:          return Color(red: 0.639, green: 0.706, blue: 0.451)
        case .lowLight:       return Color(red: 0.494, green: 0.549, blue: 0.361)
        default:              return Color.indigo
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
    /// When on, every verse renders on its own line instead of one continuous
    /// string (a "line per verse" reading mode).
    @Published var splitVerses: Bool {
        didSet { UserDefaults.standard.set(splitVerses, forKey: "gb.splitVerses") }
    }

    /// App-wide accent color derived from the active theme, for SwiftUI chrome
    /// (tab tint, buttons, links). ReadingPrefs.shared.theme drives it.
    var appAccent: Color { theme.swiftUIAccent }

    private init() {
        let d = UserDefaults.standard
        fontFamily = d.string(forKey: "gb.fontFamily") ?? ""
        fontSize = d.object(forKey: "gb.fontSize") as? Double ?? 18
        lineSpacingMultiplier = d.object(forKey: "gb.lineSpacing") as? Double ?? 1.25
        kerning = d.object(forKey: "gb.kerning") as? Double ?? 0
        verseGap = d.object(forKey: "gb.verseGap") as? Double ?? 10
        showVerseNumbers = d.object(forKey: "gb.showVerseNumbers") as? Bool ?? true
        splitVerses = d.object(forKey: "gb.splitVerses") as? Bool ?? false
        // One-time migration from the old ThemeKind raw values (system=0, light=1,
        // dark=2, sepia=3) to the new ordering (parchment=0, system=1, light=2, dark=3).
        // Only migrate when a legacy value actually exists — fresh installs always
        // get the new parchment-olive default.
        if d.object(forKey: "gb.themeMigratedV2") == nil {
            if d.object(forKey: "gb.theme") == nil {
                theme = .parchmentOlive   // never chosen → new default look
            } else {
                let legacyMap: [Int: ThemeKind] = [0: .system, 1: .light, 2: .dark, 3: .parchmentOlive]
                theme = legacyMap[d.integer(forKey: "gb.theme")] ?? .parchmentOlive
            }
            d.set(true, forKey: "gb.themeMigratedV2")
        } else {
            theme = ThemeKind(rawValue: d.integer(forKey: "gb.theme")) ?? .parchmentOlive
        }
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