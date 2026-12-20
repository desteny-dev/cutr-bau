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

/// „Drehen“ (Knopf auf der Video-Seite und „Direkt drehen“): Heute führt es zum Tab Dreh. Die echte Dreh-Steuerung eines Videos
/// kommt mit E04; bis dahin zeigt der Tab Dreh den Tag des Videos.
public enum DrehEinstieg {
    public static let knopf = "Drehen"

    /// Der Tag, den der Tab Dreh zeigt: der Termin des Videos, sonst heute.
    public static func tag(video: Video, heute: Kalendertag) -> Kalendertag {
        video.termin ?? heute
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
