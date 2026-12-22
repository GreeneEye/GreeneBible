import SwiftUI

/// Shared helpers for the Audio settings section: friendly Kokoro speaker names.
enum AudioSettingsHelpers {
    static func speakerLabel(_ id: String) -> String {
        let map: [String: String] = [
            "af_heart": "Heart", "af_bella": "Bella", "af_nicole": "Nicole", "af_sky": "Sky",
            "am_adam": "Adam", "am_michael": "Michael", "bf_emma": "Emma", "bf_isabella": "Isabella",
            "bm_george": "George", "bm_lewis": "Lewis",
        ]
        let friendly = map[id.lowercased()] ?? id
        let prefix = id.hasPrefix("a") ? "Female · " : "Male · "
        return prefix + friendly
    }
}

/// A horizontal strip of small theme swatches under the Appearance picker, so
/// switching themes shows an immediate visual result in Settings itself.
struct ThemePreviewStrip: View {
    @ObservedObject var prefs: ReadingPrefs

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(ThemeKind.pickerOrder) { kind in
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(kind.pageColor ?? Color(.systemGroupedBackground))
                            .frame(width: 52, height: 36)
                            .overlay(
                                Text("Aa")
                                    .font(.custom("Georgia", size: 18).bold())
                                    .foregroundStyle(Color(kind.colors().text))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(kind == prefs.theme ? kind.swiftUIAccent : Color.gray.opacity(0.3),
                                            lineWidth: kind == prefs.theme ? 2.5 : 1)
                            )
                        Text(kind.label).font(.caption2)
                            .foregroundStyle(kind == prefs.theme ? kind.swiftUIAccent : Color.secondary)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }
}
