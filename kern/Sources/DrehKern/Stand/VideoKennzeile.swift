import Foundation

/// R13 (Konzept C9, Variante B): die Kennzeichnung einer Video-Zeile – die einzige Stelle, an der sie entsteht.
/// Dashboard, Archiv, Dreh und Kanal zeichnen alle dieselbe Zeile (`VideoZeile`) aus diesen Werten:
/// - Titel, darunter das Format ausgeschrieben mit seiner Farbe (kein Kürzel; das Kürzel „D13“ bleibt im Dateinamen),
/// - die Folge-Nummer („13“) klein auf dem Vorschaubild,
/// - das Vorschaubild im Seitenverhältnis des Videos (quer flach, hoch schmal),
/// - der Stand als Ring rechts (`zeichen`).
/// Reine Rechnung aus dem, was das Video schon weiß: kein Feld im Daten-Format.
public struct VideoKennzeile: Hashable, Sendable {
    public var titel: String
    /// Name des Formats, ausgeschrieben („60 Days“); nil bei „Einzeln“ oder unbekanntem Format.
    public var formatName: String?
    /// Farbe des Formats; nil bei „Einzeln“ oder unbekanntem Format.
    public var formatFarbe: FormatFarbe?
    /// Die Folge-Nummer als Plakette: Text nur die Nummer („13“), Ton wie die Folge-Farbe. Nil ohne Folge.
    public var folge: Plakette?
    public var bildformat: Bildformat
    /// Der Stand als Ring (Plan-Baum und Dreh nehmen dieselben Ringe).
    public var zeichen: DrehZeichen

    public init(
        titel: String, formatName: String?, formatFarbe: FormatFarbe?, folge: Plakette?, bildformat: Bildformat,
        zeichen: DrehZeichen
    ) {
        self.titel = titel
        self.formatName = formatName
        self.formatFarbe = formatFarbe
        self.folge = folge
        self.bildformat = bildformat
        self.zeichen = zeichen
    }

    /// Die Kennzeichnung eines Videos.
    /// - Parameters:
    ///   - zeichen: der Ring; wer Termin und Verzug kennt (Dreh), gibt `DrehEintrag.zeichen` mit. Sonst `zeichen(bildStand:)`.
    ///   - formate: die Formate des Kanals; `videos`: alle Videos (ein Short erbt die Folge seines Originals).
    public static func von(video: Video, zeichen: DrehZeichen, formate: [Format], videos: [Video]) -> VideoKennzeile {
        let format = video.formatId.flatMap { id in formate.first { $0.id == id } }
        return VideoKennzeile(
            titel: video.titel, formatName: format?.name, formatFarbe: format?.farbe,
            folge: FolgeFarbe.nummerPlakette(von: video, formate: formate, videos: videos),
            bildformat: video.art.bildformat, zeichen: zeichen)
    }

    /// Der Ring zu einem Stand des Bilds (ohne Termin, nie Verzug): Geplant → geplant, Im Schnitt → in Bearbeitung,
    /// Fertig und Wartet → fertig, Online → online. Dieselbe Zuordnung wie `DrehUebersicht.zeichen` ohne Termin.
    public static func zeichen(bildStand: BildStand) -> DrehZeichen {
        switch bildStand {
        case .geplant: return .geplant
        case .imSchnitt: return .inBearbeitung
        case .fertig, .wartet: return .fertig
        case .online: return .online
        }
    }

    /// Das Vorschaubild passt in eine Fläche (`breite` × `hoehe`) und behält das Seitenverhältnis des Videos
    /// (`BildformatForm.verhaeltnis`): quer wird breit und flach, hoch schmal, quadratisch gleichseitig. Es füllt die Fläche in der
    /// Richtung, die zuerst anstößt; nie größer als die Fläche.
    public static func bildMass(_ bildformat: Bildformat, breite: Double, hoehe: Double) -> (breite: Double, hoehe: Double) {
        guard breite > 0, hoehe > 0 else { return (0, 0) }
        let verhaeltnis = BildformatForm.verhaeltnis(bildformat)
        if breite / hoehe <= verhaeltnis {
            return (breite, breite / verhaeltnis)
        }
        return (hoehe * verhaeltnis, hoehe)
    }

    /// Der Satz für VoiceOver: „Stille am Ofen, Wortlos, Folge 4, Hochformat, Online“. Teile, die fehlen, entfallen.
    public var vorlesetext: String {
        var teile = [titel]
        if let formatName { teile.append(formatName) }
        if let folge { teile.append("Folge " + folge.text) }
        teile.append(BildformatForm.wort(bildformat))
        teile.append(zeichen.wort)
        return teile.joined(separator: ", ")
    }
}

extension FolgeFarbe {
    /// Die Folge als Nummer-Plakette („13“, Ton wie `plakette`): für die Zeile, in der das Format schon ausgeschrieben steht.
    /// Dieselbe Regel wie `plakette` (ein Short erbt Nummer und Ton seines Originals); nil, wo es dort nil gibt.
    public static func nummerPlakette(von video: Video, formate: [Format], videos: [Video]) -> Plakette? {
        guard let voll = plakette(von: video, formate: formate, videos: videos),
              let nummer = stammVideo(von: video, videos: videos).folgeNummer
        else { return nil }
        return Plakette(text: String(nummer), ton: voll.ton)
    }
}
