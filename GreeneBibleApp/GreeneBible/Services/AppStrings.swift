import Foundation
import SwiftUI

/// Supported UI languages. Each maps to a dictionary of translated chrome
/// strings; unknown keys fall back to English so partial translations never
/// show blanks. Bible *text* language is separate (TranslationItem.language).
enum UILanguage: String, CaseIterable, Identifiable {
    case en = "en", es = "es", fr = "fr", de = "de", it = "it"
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .en: return "English"
        case .es: return "Español"
        case .fr: return "Français"
        case .de: return "Deutsch"
        case .it: return "Italiano"
        }
    }

    /// Native-language name shown in the settings picker (same as display here,
    /// kept separate so future locales can differ).
    var nativeName: String { displayName }
}

/// Runtime UI localization without app restarts.
/// Usage in views: `@ObservedObject private var l = AppStrings.shared; l.t("Read")`
final class AppStrings: ObservableObject {
    static let shared = AppStrings()

    @Published var language: UILanguage = {
        if let saved = UserDefaults.standard.string(forKey: "gb.uiLanguage"),
           let lang = UILanguage(rawValue: saved) { return lang }
        return .en
    }() {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "gb.uiLanguage") }
    }

    private let tables: [UILanguage: [String: String]] = buildTables()
    private init() {}

    /// Translate a chrome key for the active language (English fallback).
    func t(_ key: String) -> String {
        tables[language]?[key] ?? key
    }

    private static func buildTables() -> [UILanguage: [String: String]] {
        var t = [UILanguage: [String: String]]()

        // English (identity table — keys pass through).
        t[.en] = [:]

        // Spanish
        t[.es] = [
            "Read": "Leer", "Compare": "Comparar", "Study": "Estudio",
            "Plans": "Planes", "Inspire": "Inspiración", "Settings": "Ajustes",
            "Verse of the Day": "Versículo del día",
            "Daily reminders": "Recordatorios diarios",
            "Set reminder times": "Fijar hora de recordatorio",
            "Old Testament": "Antiguo Testamento", "New Testament": "Nuevo Testamento",
            "View mode": "Modo de vista", "Single": "Único",
            "Reading Settings": "Ajustes de lectura",
            "Font, size & spacing": "Fuente, tamaño y espaciado",
            "Manage translations": "Gestionar traducciones",
            "Daily verse reminders": "Recordatorios versículos diarios",
            "Theme": "Tema", "Parchment": "Papel pergamino",
            "Auto": "Auto", "Light": "Claro", "Dark": "Oscuro",
            "Font": "Fuente", "Size & Spacing": "Tamaño y espaciado",
            "Display": "Pantalla", "Show verse numbers": "Mostrar números de versículo",
            "Reset to defaults": "Restablecer valores",
            "Reading speed": "Velocidad de lectura",
            "Choose voice": "Elegir voz",
            "Share": "Compartir", "Read in reader": "Leer en el lector",
            "Get": "Obtener", "Done": "Listo",
            "Compare Translations": "Comparar traducciones",
            "Translations": "Traducciones",
            "About": "Acerca de", "Version": "Versión",
            "Language": "Idioma",
        ]

        // French
        t[.fr] = [
            "Read": "Lire", "Compare": "Comparer", "Study": "Étude",
            "Plans": "Programmes", "Inspire": "Inspiration", "Settings": "Réglages",
            "Verse of the Day": "Verset du jour",
            "Daily reminders": "Rappels quotidiens",
            "Set reminder times": "Définir les horaires de rappel",
            "Old Testament": "Ancien Testament", "New Testament": "Nouveau Testament",
            "View mode": "Mode d'affichage", "Single": "Seul",
            "Reading Settings": "Réglages de lecture",
            "Font, size & spacing": "Police, taille et espacement",
            "Manage translations": "Gérer les traductions",
            "Daily verse reminders": "Rappels de versets quotidiens",
            "Theme": "Thème", "Parchment": "Parchemin",
            "Auto": "Auto", "Light": "Clair", "Dark": "Sombre",
            "Font": "Police", "Size & Spacing": "Taille et espacement",
            "Display": "Affichage", "Show verse numbers": "Afficher les numéros de verset",
            "Reset to defaults": "Réinitialiser",
            "Reading speed": "Vitesse de lecture",
            "Choose voice": "Choisir la voix",
            "Share": "Partager", "Read in reader": "Lire dans le lecteur",
            "Get": "Obtenir", "Done": "Terminé",
            "Compare Translations": "Comparer les traductions",
            "Translations": "Traductions",
            "About": "À propos", "Version": "Version",
            "Language": "Langue",
        ]

        // German
        t[.de] = [
            "Read": "Lesen", "Compare": "Vergleichen", "Study": "Studium",
            "Plans": "Pläne", "Inspire": "Ermutigung", "Settings": "Einstellungen",
            "Verse of the Day": "Vers des Tages",
            "Daily reminders": "Tägliche Erinnerungen",
            "Set reminder times": "Erinnerungszeiten festlegen",
            "Old Testament": "Altes Testament", "New Testament": "Neues Testament",
            "View mode": "Ansichtsmodus", "Single": "Einzeln",
            "Reading Settings": "Leseeinstellungen",
            "Font, size & spacing": "Schrift, Größe und Abstand",
            "Manage translations": "Übersetzungen verwalten",
            "Daily verse reminders": "Tägliche Vers-Erinnerungen",
            "Theme": "Thema", "Parchment": "Pergament",
            "Auto": "Auto", "Light": "Hell", "Dark": "Dunkel",
            "Font": "Schriftart", "Size & Spacing": "Größe und Abstand",
            "Display": "Anzeige", "Show verse numbers": "Versnummern anzeigen",
            "Reset to defaults": "Zurücksetzen",
            "Reading speed": "Lesegeschwindigkeit",
            "Choose voice": "Stimme wählen",
            "Share": "Teilen", "Read in reader": "Im Reader lesen",
            "Get": "Holen", "Done": "Fertig",
            "Compare Translations": "Übersetzungen vergleichen",
            "Translations": "Übersetzungen",
            "About": "Info", "Version": "Version",
            "Language": "Sprache",
        ]

        // Italian
        t[.it] = [
            "Read": "Leggere", "Compare": "Confronta", "Study": "Studio",
            "Plans": "Piani", "Inspire": "Ispirazione", "Settings": "Impostazioni",
            "Verse of the Day": "Versetto del giorno",
            "Daily reminders": "Promemoria giornalieri",
            "Set reminder times": "Imposta orari promemoria",
            "Old Testament": "Antico Testamento", "New Testament": "Nuovo Testamento",
            "View mode": "Modalità di vista", "Single": "Singolo",
            "Reading Settings": "Impostazioni di lettura",
            "Font, size & spacing": "Carattere, dimensione e spaziatura",
            "Manage translations": "Gestisci traduzioni",
            "Daily verse reminders": "Promemoria versetti giornalieri",
            "Theme": "Tema", "Parchment": "Pergamena",
            "Auto": "Auto", "Light": "Chiaro", "Dark": "Scuro",
            "Font": "Carattere", "Size & Spacing": "Dimensione e spaziatura",
            "Display": "Visualizzazione", "Show verse numbers": "Mostra numeri versetto",
            "Reset to defaults": "Ripristina",
            "Reading speed": "Velocità di lettura",
            "Choose voice": "Scegli voce",
            "Share": "Condividi", "Read in reader": "Leggi nel lettore",
            "Get": "Ottieni", "Done": "Fatto",
            "Compare Translations": "Confronta traduzioni",
            "Translations": "Traduzioni",
            "About": "Informazioni", "Version": "Versione",
            "Language": "Lingua",
        ]

        return t
    }
}