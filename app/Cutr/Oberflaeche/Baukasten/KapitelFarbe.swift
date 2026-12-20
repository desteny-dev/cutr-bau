import SwiftUI
import DrehKern

// Auftrag D8: Die Farbe eines Kapitels (Ton 1–5 im Plan, `Abschnitt.farbe`) an einer einzigen Stelle. Die Aufnahme-Timeline und die
// Mini-Timeline der Video-Seite füllen ihre Pillen damit; die Farben sind die ruhigen Format-Töne (`FormatFarbe`, Werte.swift), also
// keine neue Farbe und kein Grün (Grün gehört dem Stand „erledigt“). Die Oberfläche rechnet nichts: welcher Ton zu welchem Kapitel
// gehört, steht im Kern (`PlanKnoten.farbe`); hier wird nur der Ton in eine Farbe übersetzt.

// D10: Wie viel Farbe in einer Füllung steht, entscheidet die Ebene (Kern `EbenenFarbe`: Kapitel kräftig, Szene und Abschnitt zarter);
// hier gibt es keinen eigenen Anteil mehr. Text in der Textfarbe liegt auf jeder Stufe (≥ 4,5 : 1, `werkzeug/kontrast.mjs`).

enum KapitelFarbe {
    /// Die Töne 1–5 in der Reihenfolge der Format-Farben; andere Zahlen laufen im Kreis weiter, damit nie etwas fehlt.
    private static let reihe: [FormatFarbe] = [.violett, .blau, .tuerkis, .sand, .pink]

    /// Die Farbe des Tons (voll, für Punkte und Striche).
    static func farbe(_ ton: Int) -> FormatFarbe {
        let stelle = ((ton - 1) % reihe.count + reihe.count) % reihe.count
        return reihe[stelle]
    }

    /// Die volle Farbe als SwiftUI-Farbe.
    static func wert(_ ton: Int) -> Color { farbe(ton).wert }

    /// Alle Töne, die es gibt (für die Kontrast-Prüfung in `Werte.textPaare`).
    static var alleToene: [Int] { Array(1...reihe.count) }

    /// Die Füllung einer Pille: die Farbe, durchscheinend mit `prozent` % (aus dem Kern, `EbenenStil.fuellProzent`).
    static func fuellung(_ ton: Int, prozent: Int) -> Color {
        Color(uiColor: farbe(ton).ui.withAlphaComponent(anteil(prozent)))
    }

    /// Die Füllung einer Pille der Timeline: die Stufe der Ebene in der Farbfamilie (Kern `EbenenFarbe`, Fassung Familie).
    static func fuellung(_ ton: Int, ebene: PlanEbene) -> Color {
        fuellung(ton, prozent: EbenenFarbe.stil(ebene, fassung: .familie).fuellProzent)
    }

    /// Die Füllung auf einem festen Grund gemischt (für die Kontrast-Prüfung).
    static func fuellung(_ ton: Int, prozent: Int, auf grund: UIColor) -> UIColor {
        let farbe = farbe(ton).ui
        let a = anteil(prozent)
        return UIColor { merkmale in
            let vorn = farbe.resolvedColor(with: merkmale)
            let hinten = grund.resolvedColor(with: merkmale)
            var vr: CGFloat = 0, vg: CGFloat = 0, vb: CGFloat = 0, va: CGFloat = 0
            var hr: CGFloat = 0, hg: CGFloat = 0, hb: CGFloat = 0, ha: CGFloat = 0
            vorn.getRed(&vr, green: &vg, blue: &vb, alpha: &va)
            hinten.getRed(&hr, green: &hg, blue: &hb, alpha: &ha)
            return UIColor(red: vr * a + hr * (1 - a), green: vg * a + hg * (1 - a), blue: vb * a + hb * (1 - a), alpha: 1)
        }
    }

    private static func anteil(_ prozent: Int) -> CGFloat {
        CGFloat(min(max(prozent, 0), 100)) / 100
    }
}
