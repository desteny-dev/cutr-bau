import Foundation

// Der Stand eines Videos, wie ihn das Bild zeigt (Auftrag D2, Punkt 13 und Nachtrag Punkt 6).
// Der Stand wird nie von Hand gesetzt, er ergibt sich aus dem, was passiert ist:
// ein Teil gedreht oder übergeben → im Schnitt · Datei da → fertig · Post unterwegs → wartet · gepostet → online.
// Diese Regel steht nur hier.

/// Fünf Zustände des Bilds eines Videos.
public enum BildStand: String, Hashable, Sendable, CaseIterable {
    /// Gestrichelter leerer Rahmen (Idee, Geplant, noch nichts gedreht).
    case geplant
    /// Gestrichelter Rahmen mit Schere (gedreht, in der Bearbeitung).
    case imSchnitt = "im_schnitt"
    /// Fertige Datei da, noch kein Post: Vorschaubild leicht unscharf mit Pfeil nach oben.
    case fertig
    /// Fertige Datei da, ein Post ist geplant und wartet: Vorschaubild leicht unscharf mit Uhr.
    case wartet
    /// Mindestens ein Post ist online: das Vorschaubild, scharf.
    case online

    /// Das Wort dazu (Vorlese-Text und Angabe in der Zeile).
    public var wort: String {
        switch self {
        case .geplant: return "Geplant"
        case .imSchnitt: return "Im Schnitt"
        case .fertig: return "Fertig, noch nicht gepostet"
        case .wartet: return "Fertig, Post geplant"
        case .online: return "Online"
        }
    }

    /// Kurzes Wort für Kacheln und Zeilen („Fertig“ statt des ganzen Satzes).
    public var kurzWort: String {
        switch self {
        case .geplant: return "Geplant"
        case .imSchnitt: return "Im Schnitt"
        case .fertig: return "Fertig"
        case .wartet: return "Wartet"
        case .online: return "Online"
        }
    }

    /// Der Stand eines Videos.
    /// - Parameters:
    ///   - stand: der abgeleitete Stand (`Stand.von`); seine Zuordnung zum Bild steht in `SichtbarerStand.bildStand`.
    ///   - hatDatei: ein Post-Blatt des Videos hat eine fertige Datei gewählt.
    ///   - postGeplant: ein Post des Videos ist unterwegs (`PostLauf.haeltVideoDa`), aber noch nicht online.
    public static func von(stand: Stand, hatDatei: Bool, postGeplant: Bool) -> BildStand {
        let sichtbar = stand.sichtbar.bildStand
        if sichtbar == .online { return .online }
        if postGeplant { return .wartet }
        return hatDatei ? .fertig : sichtbar
    }

    /// Der Stand eines Videos aus seinen Post-Blättern und Post-Läufen (andere Videos werden übergangen,
    /// ebenso Blätter im Papierkorb). Was „ein Post ist unterwegs“ heißt, sagt nur `PostLauf.haeltVideoDa`:
    /// ein Fehler mit neuem Versuch wartet weiter, ein endgültiger Fehler nicht. Ein Lauf, der online ist,
    /// zeigt „Online“, auch wenn der Link noch nicht im Video steht.
    /// Mit `dateien` (die Dateien des Kanals vom Server) zählt eine gewählte Datei nur, wenn es sie dort gibt (VK4);
    /// ohne (`nil`) genügt, dass das Blatt eine gewählt hat.
    public static func von(
        video: Video, stand: Stand, blaetter: [PostBlatt], laeufe: [PostLauf], dateien: [Datei]? = nil
    ) -> BildStand {
        let eigene = laeufe.filter { $0.videoId == video.id }
        if eigene.contains(where: { $0.zustand == .online }) { return .online }
        let hatDatei = blaetter.contains { blatt in
            guard blatt.videoId == video.id, blatt.geloeschtAm == nil, let dateiId = blatt.dateiId else { return false }
            guard let dateien else { return true }
            return dateien.contains { $0.id == dateiId }
        }
        let postGeplant = eigene.contains { $0.haeltVideoDa }
        return von(stand: stand, hatDatei: hatDatei, postGeplant: postGeplant)
    }

    /// Kurz-Reihenfolge für Zählungen: Geplant, Im Schnitt, Fertig, Wartet, Online.
    public var stufe: Int {
        switch self {
        case .geplant: return 0
        case .imSchnitt: return 1
        case .fertig: return 2
        case .wartet: return 3
        case .online: return 4
        }
    }
}

extension SichtbarerStand {
    /// Das Bild zu einem sichtbaren Stand (Geplant, Im Schnitt, Online). Die einzige Zuordnung dieser Art;
    /// „Fertig“ und „Wartet“ kommen erst mit Datei und Post dazu (`BildStand.von`).
    public var bildStand: BildStand {
        switch self {
        case .geplant: return .geplant
        case .imSchnitt: return .imSchnitt
        case .online: return .online
        }
    }
}
