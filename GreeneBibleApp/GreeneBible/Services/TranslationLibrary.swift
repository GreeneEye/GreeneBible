import Foundation
import CryptoKit

/// One installable/uninstalled translation row shown in the UI.
struct TranslationItem: Identifiable {
    var id: String { code }
    let code: String          // "KJV", "WEB", …
    let name: String
    let description: String
    /// Bible language, e.g. "English", "Spanish". Drives grouping in pickers.
    let language: String
    let assetFileName: String // GreeneBible-KJV.sqlite
    var isDownloaded: Bool
    var localURL: URL?        // nil until downloaded/bundled

    /// Short label for the compare toolbar, e.g. "KJV + WEB".
    var abbreviatedName: String { code }
}

enum LibraryError: LocalizedError {
    case noManifest
    case checksumMismatch(String)
    case downloadFailed(String)

    var errorDescription: String? {
        switch self {
        case .noManifest: return "Could not read the release manifest."
        case .checksumMismatch(let f): return "Checksum mismatch for \(f). File may be corrupt — try again."
        case .downloadFailed(let m): return "Download failed: \(m)"
        }
    }
}

/// Catalog of all publishable translations (mirrors tools/build_db.py output + manifest.json).
/// Bundled seed = KJV shipped in the app; others download from GitHub Releases.
@MainActor
final class TranslationLibrary: ObservableObject {
    @Published var items: [TranslationItem] = []
    @Published var isLoadingDownload: String? = nil   // code currently downloading
    @Published var lastError: String?

    /// GitHub release serving the translation databases.
    static let repoOwner = "GreeneEye"
    static let repoName = "GreeneBible"
    static let releaseTag = "v0.1.0"   // bump when a new release is cut

    private var databases: [String: ScriptureDatabase] = [:]

    /// Full catalog with download state; call after bootstrap().
    static var catalog: [TranslationItem] {
        let specs: [(String, String, String, Bool)] = [
            // English
            ("KJV",   "King James Version",         "1769 edition, public domain. Includes footnotes & Strong's.", true),
            ("WEB",   "World English Bible",       "Modern American English, public domain.", false),
            ("ASV",   "American Standard Version", "1901 classic standard, public domain.", false),
            ("YLT",   "Young's Literal Translation","Very literal 1862 translation.", false),
            ("BBE",   "Bible in Basic English",    "Plain-language paraphrase.", false),
            ("DARBY", "Darby Bible",               "Literal 1865/1890 translation, public domain.", false),
            // Spanish
            ("RV1909","Reina Valera 1909",         "Santa Biblia Reina Valera 1909, dominio público.", false),
            // German
            ("LUT",   "Lutherbibel 1912",          "Deutsche Lutherbibel 1912, gemeinfrei.", false),
            // French
            ("LSG",   "Louis Segond 1910",         "Bible Louis Segond 1910, domaine public.", false),
            // Italian
            ("DIOD",  "Bibbia Diodati 1885",       "Bibbia di Giovanni Diodati 1885, pubblico dominio.", false),
        ]
        let languages: [String: String] = [
            "KJV": "English", "WEB": "English", "ASV": "English", "YLT": "English",
            "BBE": "English", "DARBY": "English", "RV1909": "Spanish",
            "LUT": "German", "LSG": "French", "DIOD": "Italian",
        ]
        return specs.map { code, name, desc, bundled in
            TranslationItem(code: code, name: name, description: desc,
                            language: languages[code] ?? "English",
                            assetFileName: "GreeneBible-\(code).sqlite",
                            isDownloaded: bundled, localURL: nil)
        }
    }

    private var appSupportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("GreeneBible", isDirectory: true)
    }

    /// Copy the bundled KJV into Application Support and mark catalog state.
    func bootstrap() {
        try? FileManager.default.createDirectory(at: appSupportDir, withIntermediateDirectories: true)
        var updated = Self.catalog
        for (idx, item) in updated.enumerated() {
            let local = appSupportDir.appendingPathComponent(item.assetFileName)
            if item.isDownloaded || FileManager.default.fileExists(atPath: local.path) {
                updated[idx].isDownloaded = true
                updated[idx].localURL = local
            }
        }
        // Seed bundled KJV on first run.
        let kjvDest = appSupportDir.appendingPathComponent("GreeneBible-KJV.sqlite")
        if !FileManager.default.fileExists(atPath: kjvDest.path),
           let bundled = Bundle.main.url(forResource: "GreeneBible-KJV", withExtension: "sqlite") {
            try? FileManager.default.copyItem(at: bundled, to: kjvDest)
            if let i = updated.firstIndex(where: { $0.code == "KJV" }) {
                updated[i].isDownloaded = true
                updated[i].localURL = kjvDest
            }
        }
        self.items = updated
    }

    /// Open (or return cached) database for a translation code.
    func database(for code: String) -> ScriptureDatabase? {
        if let db = databases[code] { return db }
        guard let item = items.first(where: { $0.code == code && $0.isDownloaded }),
              let url = item.localURL,
              let db = ScriptureDatabase(url: url, translationCode: code) else { return nil }
        databases[code] = db
        return db
    }

    /// Fetch release asset list + manifest.json; returns (assetURLs, checksums by filename).
    private func fetchReleaseInfo() async throws -> ([String: URL], [String: String]) {
        let releaseURL = URL(string: "https://api.github.com/repos/\(Self.repoOwner)/\(Self.repoName)/releases/tags/\(Self.releaseTag)")!
        guard let (data, resp) = try? await URLSession.shared.data(from: releaseURL),
              (resp as? HTTPURLResponse)?.statusCode == 200 else {
            throw LibraryError.downloadFailed("GitHub API unreachable")
        }
        struct ReleaseJSON: Decodable { struct Asset: Decodable { let name: String; let browserDownloadUrl: URL }; let assets: [Asset] }
        guard let release = try? JSONDecoder().decode(ReleaseJSON.self, from: data) else {
            throw LibraryError.downloadFailed("Malformed release JSON")
        }
        var urls: [String: URL] = [:]
        for a in release.assets { urls[a.name] = a.browserDownloadUrl }

        guard let manifestURL = urls["manifest.json"] else { throw LibraryError.noManifest }
        let (mData, _) = try await URLSession.shared.data(from: manifestURL)
        struct ManifestFile: Decodable { let file: String; let sha256: String }
        struct Manifest: Decodable { let translations: [ManifestFile] }
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: mData) else {
            throw LibraryError.noManifest
        }
        return (urls, Dictionary(uniqueKeysWithValues: manifest.translations.map { ($0.file, $0.sha256.lowercased()) }))
    }

    /// Download a translation with SHA-256 verification against the release manifest.
    func download(_ item: TranslationItem) async {
        guard isLoadingDownload == nil else { return }
        isLoadingDownload = item.code
        lastError = nil
        defer { isLoadingDownload = nil }

        do {
            let (assetURLs, expectedHashes) = try await fetchReleaseInfo()
            guard let assetURL = assetURLs[item.assetFileName] else {
                throw LibraryError.downloadFailed("Asset not found in release \(Self.releaseTag)")
            }

            let (tempURL, _) = try await URLSession.shared.download(from: assetURL)
            let dest = appSupportDir.appendingPathComponent(item.assetFileName)
            if FileManager.default.fileExists(atPath: dest.path) {
                try? FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.moveItem(at: tempURL, to: dest)

            // Verify checksum when the manifest provides one.
            if let expected = expectedHashes[item.assetFileName] {
                let data = try Data(contentsOf: dest)
                let hex = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                if hex != expected.lowercased() {
                    try? FileManager.default.removeItem(at: dest)
                    throw LibraryError.checksumMismatch(item.assetFileName)
                }
            }

            if let idx = items.firstIndex(where: { $0.code == item.code }) {
                items[idx].isDownloaded = true
                items[idx].localURL = dest
            }
        } catch {
            lastError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}