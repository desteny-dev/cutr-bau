import Foundation

// Ein neues Video anlegen (Auftrag D3, Punkt 10): im Tab Dreh „Neues Video“ für ein Format (oder „Einzeln“).
// Welche Angaben ein neues Video bekommt, steht nur hier: die Folge-Nummer, die Art nach dem Bildformat des Formats,
// die Ziel-Länge der Vorlage.

public enum NeuesVideo {
    /// Der Titel, bis Claude beim Planen einen besseren setzt.
    public static let titel = "Neues Video"

    /// Das Video, das beim Start entsteht. Es hat weder Termin noch Posts und ist damit „Geplant“.
    /// - Parameters:
    ///   - format: das Format; nil = „Einzeln“ (ein Langvideo ohne Ziel-Länge).
    ///   - videos: alle Videos des Kanals (für die nächste Folge-Nummer, der Papierkorb zählt mit).
    public static func anlegen(
        format: Format?, kanalId: Kennung, videos: [Video], jetzt: Zeitpunkt, id: Kennung = Kennung()
    ) -> Video {
        let nummer = Formate.naechsteFolge(formatId: format?.id, videos: videos.filter { $0.kanalId == kanalId })
        return Video(
            id: id,
            kanalId: kanalId,
            formatId: format?.id,
            titel: titel,
            art: art(format?.vorlage.bildformat ?? .quer),
            zielLaengeMs: format?.vorlage.zielLaengeMs,
            folgeNummer: nummer,
            angelegtAm: jetzt)
    }

    /// Die Art eines Videos zu einem Bildformat (Gegenstück zu `VideoArt.bildformat`).
    public static func art(_ bildformat: Bildformat) -> VideoArt {
        switch bildformat {
        case .quer: return .langvideo
        case .hoch: return .short
        case .quadratisch: return .bild
        }
    }
}
