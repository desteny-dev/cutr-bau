import SwiftUI
import DrehKern

/// Die Art des Zeichens (Auftrag D9, fünf Stände): geplant/offen = grauer Ring · in Bearbeitung/gerade dran = oranger Ring ·
/// fertig = grüner Ring · online/erledigt = grüner gefüllter Punkt · Verzug = roter gefüllter Punkt. Ringe heißen „noch nicht
/// draußen“, gefüllte Punkte „entschieden“ (online oder zu spät). Ab der Größe `Mass.standPunktMitZeichen` trägt online den Haken
/// und der Verzug das „!“ (eine Warnung nie nur über die Farbe); die kleinen Punkte im Kalender bleiben nur Form und Farbe.
enum StandPunktArt: Hashable, Sendable {
    case erledigt, dran, offen, verzug, fertig

    var wort: String {
        switch self {
        case .erledigt: return "Erledigt"
        case .dran: return "In Arbeit"
        case .offen: return "Offen"
        case .verzug: return "Im Verzug"
        case .fertig: return "Fertig"
        }
    }

    /// Das Zeichen eines Videos im Wochenstreifen und im Kalender (die Regel steht im Kern: `DrehZeichen`).
    init(_ zeichen: DrehZeichen) {
        switch zeichen {
        case .geplant: self = .offen
        case .inBearbeitung: self = .dran
        case .fertig: self = .fertig
        case .online: self = .erledigt
        case .verzug: self = .verzug
        }
    }
}

/// Das Zeichen als kleiner runder Baustein. Eine Stelle für alle Orte: Wochenstreifen, Monat, Liste des Tags, ⓘ-Pop-up,
/// Stand-Reihe der Video-Seite. Farben nur aus `StandFarbe` (Werte.swift); der Vorlese-Text ist das Wort.
struct StandPunkt: View {
    let art: StandPunktArt
    var groesse: CGFloat = Mass.standPunkt
    /// Was VoiceOver sagt (Standard: das Wort der Art; Tab Dreh: das Wort des Kern-Stands, z. B. „Online“).
    let vorlesetext: String

    init(_ art: StandPunktArt, groesse: CGFloat = Mass.standPunkt) {
        self.art = art
        self.groesse = groesse
        self.vorlesetext = art.wort
    }

    init(zeichen: DrehZeichen, groesse: CGFloat = Mass.standPunkt) {
        self.art = StandPunktArt(zeichen)
        self.groesse = groesse
        self.vorlesetext = zeichen.wort
    }

    /// Haken und „!“ erst ab `Mass.standPunktMitZeichen` (im Wochenstreifen, 12–13 pt, wären sie nicht lesbar).
    private var mitInnenzeichen: Bool { groesse >= Mass.standPunktMitZeichen }

    var body: some View {
        zeichenBild
            .frame(width: groesse, height: groesse)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(vorlesetext)
    }

    @ViewBuilder private var zeichenBild: some View {
        ZStack {
            switch art {
            case .erledigt:
                Circle().fill(StandFarbe.erledigt.wert)
                if mitInnenzeichen {
                    Image(systemName: "checkmark")
                        .font(.system(size: groesse * 0.5, weight: .heavy))
                        .foregroundStyle(Farbe.karte.wert)
                }
            case .dran:
                Circle().strokeBorder(StandFarbe.dran.wert, lineWidth: Mass.standPunktRand)
            case .offen:
                Circle().strokeBorder(StandFarbe.offen.wert, lineWidth: Mass.standPunktRand)
            case .fertig:
                Circle().strokeBorder(StandFarbe.erledigt.wert, lineWidth: Mass.standPunktRand)
            case .verzug:
                Circle().fill(StandFarbe.verzug.wert)
                if mitInnenzeichen {
                    Image(systemName: "exclamationmark")
                        .font(.system(size: groesse * 0.55, weight: .heavy))
                        .foregroundStyle(Farbe.karte.wert)
                }
            }
        }
    }
}

extension Mass {
    /// Das Zeichen für die fünf Stände (sichtbare Größe; die Tippfläche darum bleibt 44 × 44).
    static let standPunkt: CGFloat = 22
    /// Strichstärke des Rings.
    static let standPunktRand: CGFloat = 2
    /// Ab dieser Größe tragen online den Haken und der Verzug das „!“ (Warnung in der Aufnahme: 16).
    static let standPunktMitZeichen: CGFloat = 16
}
