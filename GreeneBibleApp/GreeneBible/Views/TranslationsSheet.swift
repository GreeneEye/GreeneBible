import SwiftUI

/// Sheet listing all available translations; download on-demand from GitHub Releases.
struct TranslationsSheet: View {
    @Binding var selectedCode: String
    @EnvironmentObject private var library: TranslationLibrary
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(library.items) { item in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name).font(.headline)
                        Text(item.description).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if library.isLoadingDownload == item.code {
                        ProgressView().progressViewStyle(.circular).scaleEffect(0.8)
                    } else if item.isDownloaded {
                        Button {
                            selectedCode = item.code
                            dismiss()
                        } label: {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(ReadingPrefs.shared.theme.swiftUIAccent)
                        }
                        .disabled(item.code == selectedCode)
                    } else {
                        Button("Get") {
                            Task { await library.download(item) }
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.vertical, 4)
            }
            .greeneScrollTheme()
            .navigationTitle("Translations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Download issue", isPresented: Binding(get: { library.lastError != nil }, set: { if !$0 { library.lastError = nil } })) {
                Button("OK", role: .cancel) { library.lastError = nil }
            } message: {
                Text(library.lastError ?? "")
            }
        }
    }
}