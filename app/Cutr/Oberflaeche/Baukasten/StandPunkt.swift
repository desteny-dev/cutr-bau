import SwiftUI
import DrehKern

/// Die Art des Zeichens (Auftrag D8, Punkt 5, fünf Stände, je eigene Form): geplant/offen = grauer Ring · im Dreh/gerade dran =
/// oranger Ring ohne Füllung · im Schnitt = oranger Ring mit kleinem Punkt darin · fertig = blauer ganzer Punkt · online/erledigt =
/// grüner ganzer Punkt. Der Verzug ist kein Stand: Er kommt als feiner roter Ring um das Zeichen dazu (`verzug`); nur die Warnung
/// in der Aufnahme benutzt die Art `.verzug` (roter Kreis mit „!“). Eine Warnung trägt immer das „!“, nie nur die Farbe.
enum StandPunktArt: Hashable, Sendable {
    case erledigt, dran, offen, verzug, schnitt, fertig

    var wort: String {
        switch self {
        case .erledigt: return "Erledigt"
        case .dran: return "In Arbeit"
        case .offen: return "Offen"
        case .verzug: return "Im Verzug"
        case .schnitt: return "Im Schnitt"
        case .fertig: return "Fertig"
        }
    }

    /// Das Zeichen eines Videos im Wochenstreifen und im Kalender (die Regel steht im Kern: `DrehZeichen`).
    init(_ zeichen: DrehZeichen) {
        switch zeichen {
        case .geplant: self = .offen
        case .imDreh: self = .dran
        case .imSchnitt: self = .schnitt
        case .fertig: self = .fertig
        case .online: self = .erledigt
        }
    }
}

/// Das Zeichen als kleiner runder Baustein. Eine Stelle für alle Orte: Wochenstreifen, Monat, Stand-Reihe der Video-Seite.
/// Farben nur aus `StandFarbe` (Werte.swift); der Vorlese-Text ist das Wort der Art.
struct StandPunkt: View {
    let art: StandPunktArt
    var groesse: CGFloat = Mass.standPunkt
    /// Das Video ist im Verzug: ein feiner roter Ring um das Zeichen (der Stand bleibt zu sehen).
    var verzug: Bool = false
    /// Was VoiceOver sagt (Standard: das Wort der Art; Tab Dreh: das Wort des Kern-Stands, z. B. „Online“).
    let vorlesetext: String

    init(_ art: StandPunktArt, groesse: CGFloat = Mass.standPunkt) {
        self.art = art
        self.groesse = groesse
        self.vorlesetext = art.wort
    }

    init(zeichen: DrehZeichen, verzug: Bool = false, groesse: CGFloat = Mass.standPunkt) {
        self.art = StandPunktArt(zeichen)
        self.groesse = groesse
        self.verzug = verzug
        self.vorlesetext = verzug ? zeichen.wort + ", " + DrehUebersicht.verzugWort : zeichen.wort
    }

    /// Der Rand, den der rote Ring um das Zeichen braucht (das Zeichen wird um so viel kleiner, der Platz bleibt gleich).
    private var ringRaum: CGFloat { verzug ? Mass.verzugRingAbstand : 0 }

    var body: some View {
        ZStack {
            zeichenBild
                .padding(ringRaum)
            if verzug {
                Circle().strokeBorder(StandFarbe.verzug.wert, lineWidth: Mass.verzugRing)
            }
        }
        .frame(width: groesse, height: groesse)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(vorlesetext)
    }

    @ViewBuilder private var zeichenBild: some View {
        ZStack {
            switch art {
            case .erledigt:
                Circle().fill(StandFarbe.erledigt.wert)
                if groesse >= Mass.standPunkt {
                    Image(systemName: "checkmark")
                        .font(.system(size: groesse * 0.5, weight: .heavy))
                        .foregroundStyle(Farbe.karte.wert)
                }
            case .dran:
                Circle().strokeBorder(StandFarbe.dran.wert, lineWidth: Mass.standPunktRand)
            case .offen:
                Circle().strokeBorder(StandFarbe.offen.wert, lineWidth: Mass.standPunktRand)
            case .schnitt:
                Circle().strokeBorder(StandFarbe.dran.wert, lineWidth: Mass.standPunktRand)
                Circle().fill(StandFarbe.dran.wert).frame(width: groesse * 0.34, height: groesse * 0.34)
            case .fertig:
                Circle().fill(StandFarbe.fertig.wert)
            case .verzug:
                Circle().fill(StandFarbe.verzug.wert)
                Image(systemName: "exclamationmark")
                    .font(.system(size: groesse * 0.55, weight: .heavy))
                    .foregroundStyle(Farbe.karte.wert)
            }
        }
    }
}

extension Mass {
    /// Das Zeichen für die fünf Stände (sichtbare Größe; die Tippfläche darum bleibt 44 × 44).
    static let standPunkt: CGFloat = 22
    /// Strichstärke des Rings.
    static let standPunktRand: CGFloat = 2
    /// Strichstärke des feinen roten Rings um ein Zeichen im Verzug.
    static let verzugRing: CGFloat = 1.5
    /// Abstand zwischen dem Zeichen und dem roten Ring.
    static let verzugRingAbstand: CGFloat = 2.5
}
