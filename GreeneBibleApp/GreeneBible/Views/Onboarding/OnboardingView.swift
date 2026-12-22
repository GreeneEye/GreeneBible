import SwiftUI

/// First-run onboarding: three quick pages explaining what the app does,
/// then drops into the tabs. Shown once (flag in UserDefaults).
struct OnboardingView: View {
    var onFinish: () -> Void
    @State private var page = 0
    @EnvironmentObject private var library: TranslationLibrary

    private let pages: [(title: String, body: String, icon: String)] = [
        ("Read Your Bible", "Six public-domain translations — King James, WEB, and more — all offline. Customize every font, size, and theme to suit your eyes.", "book.fill"),
        ("Listen & Compare", "Have any chapter read aloud while it highlights as you follow along. Compare up to four translations side by side, verse for verse.", "waveform"),
        ("Study & Stay Inspired", "Search all Scripture at once, bookmark and annotate, explore the original languages with Strong's lexicon — get daily verses and reading plans that stick.", "sparkles"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                ForEach(Array(pages.enumerated()), id: \.offset) { idx, p in
                    VStack(spacing: 16) {
                        Spacer()
                        Image(systemName: p.icon)
                            .font(.system(size: 64))
                            .foregroundStyle(ReadingPrefs.shared.theme.swiftUIAccent)
                        Text(p.title).font(.title.weight(.bold))
                        Text(p.body)
                            .font(.body)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 32)
                        Spacer()
                    }
                    .tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            Button {
                if page < pages.count - 1 {
                    withAnimation { page += 1 }
                } else {
                    library.bootstrap()
                    onFinish()
                }
            } label: {
                Text(page < pages.count - 1 ? "Next" : "Get Started")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .background(ReadingPrefs.shared.theme.swiftUIAccent)
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .background(Color(.systemBackground))
    }
}