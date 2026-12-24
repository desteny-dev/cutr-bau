import Foundation

// Auftrag E01: Was nach „Neues Video“ geschieht und was „Drehen“ und die Sprech-Art tun.
// Die Wahl „Direkt drehen“ oder „Erst planen“ merkt sich die App neben dem angelegten Video; danach entscheidet allein diese Regel,
// welche Seite aufgeht. Die Oberfläche rechnet und verzweigt nicht selbst.

/// Wie ein neues Video weitergeht.
public enum NeuesVideoWeg: String, Hashable, Sendable, CaseIterable {
    /// Gleich zum Drehen: der Tab Dreh mit dem Tag des Videos.
    case direktDrehen
    /// Zuerst planen: die Seite „Plan erstellen“ des Videos.
    case erstPlanen

    /// Die Wörter der zwei Knöpfe im Blatt „Neues Video“.
    public var knopf: String {
        switch self {
        case .direktDrehen: return "Direkt drehen"
        case .erstPlanen: return "Erst planen"
        }
    }

    /// Das Stück der Bedienkennung (`drehTab(...)`): unverändert seit D10.
    public var kennungTeil: String {
        switch self {
        case .direktDrehen: return "direkt"
        case .erstPlanen: return "erst_planen"
        }
    }

    /// Welche Seite nach dem Anlegen aufgeht.
    public var nachAnlegen: NachAnlegen {
        switch self {
        case .direktDrehen: return .dreh
        case .erstPlanen: return .planErstellen
        }
    }
}

/// Die Seite, die nach dem Anlegen eines Videos aufgeht.
public enum NachAnlegen: Hashable, Sendable {
    /// Die Video-Seite (so ging es bisher, ohne Wahl).
    case videoSeite
    /// Der Tab Dreh.
    case dreh
    /// „Plan erstellen“ des Videos.
    case planErstellen
}

/// „Drehen“ (Knopf auf der Video-Seite und „Direkt drehen“): Es führt zum Tab Dreh (Tag des Videos); mit Konto und Plan geht
/// darüber die Dreh-Seite des Videos auf (E04, `DrehSeite`).
public enum DrehEinstieg {
    public static let knopf = "Drehen"

    /// Der Tag, den der Tab Dreh zeigt: der Termin des Videos, sonst heute.
    public static func tag(video: Video, heute: Kalendertag) -> Kalendertag {
        video.termin ?? heute
    }

    /// Auftrag PE: Was fehlt, wenn „Drehen“ die Dreh-Seite nicht öffnen kann; nil = nichts fehlt. Statt still nichts zu tun, sagt
    /// die App diesen Satz und bietet einen Knopf, der es behebt. Fehlt das Video, zählt das zuerst (dann hilft kein Konto).
    /// - Parameters:
    ///   - angemeldet: Ein Konto ist angemeldet und der Abgleich läuft (ohne ihn speichert der Dreh nichts).
    ///   - videoDa: Das Video steht noch in den Daten.
    public static func hindernis(angemeldet: Bool, videoDa: Bool) -> DrehHindernis? {
        if !videoDa { return .videoFehlt }
        if !angemeldet { return .ohneKonto }
        return nil
    }
}

/// Auftrag PE: Warum „Drehen“ nicht aufgeht, mit einem Satz und dem Knopf, der es behebt.
public enum DrehHindernis: Hashable, Sendable {
    /// Ohne Konto (oder solange die Verbindung zum Konto fehlt) speichert der Dreh nichts: Der Knopf führt zum Konto.
    case ohneKonto
    /// Das Video gibt es nicht mehr (gelöscht, auf einem anderen Gerät): Der Knopf führt zu den Videos.
    case videoFehlt

    public var satz: String {
        switch self {
        case .ohneKonto: return "Zum Drehen musst du angemeldet sein."
        case .videoFehlt: return "Dieses Video gibt es nicht mehr."
        }
    }

    public var knopf: String {
        switch self {
        case .ohneKonto: return "Zum Konto"
        case .videoFehlt: return "Zu den Videos"
        }
    }
}

// MARK: - Sprech-Art am Video

extension PlanErstellen {
    /// Die Sprech-Art, die „Plan erstellen“ zuerst zeigt: die am Video, sonst die Vorgabe des Nutzers.
    public static func anfangsModus(video: Video?, vorgabe: DrehTextModus) -> DrehTextModus {
        video?.wirksamerDrehText(vorgabe: vorgabe) ?? vorgabe
    }

    /// Der Schritt, der die Sprech-Art am Video festhält; nil, wenn sie dort schon so steht.
    /// Eine Wahl, die der Vorgabe des Nutzers gleicht, wird trotzdem am Video gespeichert: So bleibt der Plan, was er war,
    /// auch wenn der Nutzer seine Vorgabe später ändert.
    public static func modusSchritt(video: Video, modus: DrehTextModus, id: Kennung = Kennung()) -> Schritt? {
        guard video.drehText != modus else { return nil }
        return Schritt(id: id, .videoAendern(video: video.id, feld: .drehText(modus)))
    }
}
