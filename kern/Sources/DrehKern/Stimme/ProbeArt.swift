import Foundation

// Auftrag E02: Was die Probe-Seite für die Messung M0 wählbar macht: die Sprache und die Art des Durchgangs.
// Die Seite zeichnet nur; welche Texte, Dauern und Schwellen gelten, steht hier.

/// Sprache der Probe (die Sprache der Videos des Kanals). Der Code geht an die Spracherkennung.
public enum ProbeSprache: String, CaseIterable, Codable, Hashable, Sendable {
    case deutsch = "de"
    case englisch = "en"

    /// Die Sprache, in der Jonathans Kanal spricht (Startwert der Probe).
    public static let kanal = ProbeSprache.deutsch

    public var code: String { rawValue }

    /// Name zum Anzeigen.
    public var name: String {
        switch self {
        case .deutsch: return "Deutsch"
        case .englisch: return "Englisch"
        }
    }

    /// Aus einem Code wie `de`, `de-DE` oder `en_US` (nil, wenn die Probe die Sprache nicht kennt).
    public static func aus(code: String) -> ProbeSprache? {
        let anfang = code.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? ""
        return ProbeSprache(rawValue: anfang)
    }
}

/// Die drei Durchgänge der Messung M0 (5 Minuten ablesen, 5 Minuten frei, 12 Minuten am Stück).
public enum ProbeArt: String, CaseIterable, Codable, Hashable, Sendable {
    /// Den Text vorlesen; die Seite rückt mit der Stimme vor.
    case ablesen
    /// Frei sprechen, ohne Text.
    case frei
    /// Frei sprechen, 12 Minuten am Stück ohne Pause der Aufnahme (prüft, ob die Erkennung durchhält).
    case lang

    public var titel: String {
        switch self {
        case .ablesen: return "Ablesen"
        case .frei: return "Frei"
        case .lang: return "Frei, 12 Min. am Stück"
        }
    }

    /// G1 (A5): Auf der Dreh-Seite wählt man die Art wie im Dreh: Ablesen oder Frei (Teil „Text“), und nur bei Frei die Dauer
    /// (Teil „Probe“): 5 Minuten oder 12 Minuten am Stück.
    public var textModus: DrehTextModus { self == .ablesen ? .ablesen : .frei }

    /// Der lange Durchgang am Stück.
    public var amStueck: Bool { self == .lang }

    /// Die Art aus der Wahl im Menü.
    public static func aus(textModus: DrehTextModus, amStueck: Bool) -> ProbeArt {
        switch textModus {
        case .ablesen: return .ablesen
        case .frei: return amStueck ? .lang : .frei
        }
    }

    /// Wörter der Dauer im Menü (nur bei Frei).
    public static let dauerTitel = "Dauer"
    public static func dauerWort(amStueck: Bool) -> String {
        amStueck ? "12 Min. am Stück" : "5 Min."
    }

    /// Dauer, die Jonathan sprechen soll.
    public var dauerMinuten: Int {
        switch self {
        case .ablesen, .frei: return 5
        case .lang: return 12
        }
    }

    /// Nur beim Ablesen steht ein Text da.
    public var mitText: Bool { self == .ablesen }

    /// Die Pausen-Schwelle des Modus (ms). Startwerte aus DA_KONZEPT 3.8: Frei 1,2 s (die Messung M0 prüft sie), Ablesen 3 s.
    /// Der Durchgang „12 Minuten“ ist frei gesprochen.
    public var pauseSchwelleMs: Int {
        switch self {
        case .ablesen: return Sprechauswertung.schwelleAblesenMs
        case .frei, .lang: return Sprechauswertung.schwelleFreiMs
        }
    }

    /// Der nächste Durchgang der Messung (nil nach dem letzten).
    public var naechste: ProbeArt? {
        switch self {
        case .ablesen: return .frei
        case .frei: return .lang
        case .lang: return nil
        }
    }

    /// Die drei Schritte, die in der Probe stehen (kurz, ein Satz je Schritt).
    public var anleitung: [String] {
        let sprechen: String
        switch self {
        case .ablesen:
            sprechen = "Lies den Text laut vor, \(dauerMinuten) Minuten. Die Seite rückt mit deiner Stimme vor."
        case .frei:
            sprechen = "Sprich \(dauerMinuten) Minuten frei über ein Thema deiner Videos. Es steht kein Text da."
        case .lang:
            sprechen = "Sprich \(dauerMinuten) Minuten frei am Stück über ein Thema deiner Videos. Nicht anhalten."
        }
        return [
            "iPhone flach in den Halter, Raum ruhig. Start tippen und einen Moment warten.",
            sprechen,
            "Stopp tippen und warten, bis „Fertig“ dasteht.",
        ]
    }
}
