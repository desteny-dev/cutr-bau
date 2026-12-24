import Foundation

// Auftrag FS1 (Konzept 13, 3.5; Skizze 06; Rückmeldung 24.12.): Liegt am Zeiger noch kein Take, zeigt das Bild eine Titelkarte: Nummer,
// Titel, Art und geplante Dauer vor einer mit Absicht groben Grafik. Die App wählt das Motiv nach Art und Ort des Bereichs, nie nach dem
// Titel. Das Motiv „Hände“ entfällt (Rückmeldung 24.12.); Handlung bekommt wie B-Roll Straße oder Zimmer.

/// Die grobe Grafik hinter der Titelkarte.
public enum TitelkartenMotiv: String, Hashable, Sendable, CaseIterable {
    /// Sprechen.
    case person
    /// Bildschirm.
    case bildschirm
    /// Handlung oder B-Roll draußen.
    case strasse
    /// Handlung oder B-Roll drinnen, und wenn man es nicht weiß.
    case zimmer
}

public struct Titelkarte: Hashable, Sendable {
    /// „2.2“ (nie gekürzt).
    public var nummer: String
    /// Der Name der Szene („Der Riss“); beim Kapitel ohne Szenen der Name des Kapitels.
    public var titel: String
    /// „Handlung · etwa 0:08 · noch nicht gedreht“.
    public var zeile: String
    public var motiv: TitelkartenMotiv

    /// Das Motiv aus Art und Ort (die einzige Stelle dieser Regel). `draussen`: liegt der wirksame Ort draußen? nil = unbekannt
    /// (heute immer: das Zeichen des Orts kommt mit PF2, `ort.zeichen`) – dann das Zimmer.
    public static func motiv(art: TeilArt?, draussen: Bool?) -> TitelkartenMotiv {
        switch art {
        case .sprechen: return .person
        case .bildschirm: return .bildschirm
        case .handlung, .bRoll, nil: return draussen == true ? .strasse : .zimmer
        }
    }

    /// Das Wort hinter der Dauer: Eine Titelkarte steht nur, wo noch kein Take liegt.
    public static let nochNichtGedreht = "noch nicht gedreht"

    /// Die Titelkarte eines Bereichs (Kapitel, Szene oder Abschnitt); nil, wenn es ihn im Plan nicht gibt.
    /// - Parameter draussen: ob der wirksame Ort (`PlanErbe.ort`) draußen liegt; nil = unbekannt.
    public static func bauen(plan: Plan, tempo: Int?, bereichId: Kennung, draussen: Bool? = nil) -> Titelkarte? {
        let gliederung = PlanGliederung.bauen(plan: plan, tempo: tempo)
        guard let stelle = PlanStelle.finden(bereichId, plan: plan, gliederung: gliederung) else { return nil }
        let art = stelle.szene?.art
        var teile: [String] = []
        if let art { teile.append(PlanSeite.artWort(art)) }
        teile.append("etwa " + DauerText.uhr(ms: stelle.knoten.dauerMs))
        teile.append(nochNichtGedreht)
        return Titelkarte(
            nummer: stelle.kurzname,
            titel: InfoZone.eineZeile((stelle.szeneKnoten ?? stelle.kapitelKnoten).name),
            zeile: teile.joined(separator: " · "),
            motiv: motiv(art: art, draussen: draussen))
    }
}
