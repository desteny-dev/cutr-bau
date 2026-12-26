import Foundation

// Auftrag TL/SN: was ein Finger im Film-Streifen des Schnitts trifft und wie die Ansicht beim Ziehen nachgibt. Lineal, Zeiger und Bewegung
// sind die des Drehs (`TimelineLage`, `TimelineAusschnitt`); wo Zeit, Lineal und Bilder liegen, steht in `SchnittStreifen`.

extension TimelineLage {
    /// So viel weiter als der Film läuft die Timeline, solange eine Kante gezogen wird (`mitLuft`); vorher hält die Kante an ihrer Grenze.
    public static let schnittLuft = 20_000.0
}

extension TimelineAusschnitt {
    /// Solange eine Kante gezogen wird, darf die Timeline weiter laufen als der Film: Das Stück kann ja länger werden.
    public func mitLuft(_ pt: Double) -> TimelineAusschnitt {
        var neu = self
        neu.randVorPt += max(0, pt)
        neu.randNachPt += max(0, pt)
        return neu
    }

    /// Ein Griff wird gezogen und der Finger steht am Bildschirmrand: So schnell läuft die Timeline unter ihm weiter (Punkte je Sekunde;
    /// negativ = zu früheren Stellen), bis `randSchubGroesst`. Wer den Griff schon im Streifen `rand` anfasst, schiebt noch nichts: Der
    /// Streifen endet dort, wo der Finger aufsetzte, und erst weiter nach außen läuft der Film.
    public static func randSchub(fingerX: Double, startX: Double, breite: Double, rand: Double) -> Double {
        guard rand > 0, breite > 2 * rand else { return 0 }
        let links = min(rand, max(startX, 1))
        let rechts = min(rand, max(breite - startX, 1))
        if fingerX < links { return -randSchubGroesst * min(1, (links - fingerX) / links) }
        if fingerX > breite - rechts { return randSchubGroesst * min(1, (fingerX - (breite - rechts)) / rechts) }
        return 0
    }

    /// So schnell läuft die Timeline höchstens unter dem Finger weiter (Punkte je Sekunde).
    public static let randSchubGroesst = 360.0
}

/// Was ein Tipp im Schnitt trifft.
public enum SchnittTipp: Hashable, Sendable {
    case waehlen(SchnittAuswahl)
    /// Das Lineal: dorthin springen.
    case stelle(ms: Int)
    /// Ein Griff: nur antippen ändert nichts.
    case griff
    /// Nichts getroffen: hebt die Wahl auf.
    case leer
}

/// Was unter dem Finger liegt, für genau diesen Ausschnitt.
public struct SchnittFinger: Sendable {
    public let ansicht: SchnittAnsicht
    public let lage: TimelineLage
    public let ausschnitt: TimelineAusschnitt
    /// Die Zonen der Bild-Zeile (Auftrag WG).
    public let zonen: SchnittTreffer
    /// Wo die Stücke auf dem Bildschirm stehen, in der Reihenfolge des Films.
    private let lagen: [ClosedRange<Double>]

    /// `gewaehlt`: Dieses Stück trägt die Griffe.
    public init(ansicht: SchnittAnsicht, lage: TimelineLage, ausschnitt: TimelineAusschnitt, gewaehlt: Kennung?) {
        self.ansicht = ansicht
        self.lage = lage
        self.ausschnitt = ausschnitt
        let stuecke = ansicht.stuecke.map { s -> ClosedRange<Double> in
            let von = ausschnitt.x(ms: Double(s.filmVonMs))
            return von...max(von, ausschnitt.x(ms: Double(s.filmBisMs)))
        }
        lagen = stuecke
        zonen = SchnittTreffer(
            stuecke: stuecke, naehte: ansicht.naehte.map { ausschnitt.x(ms: Double($0.filmMs)) },
            gewaehlt: gewaehlt.flatMap { teil in ansicht.stuecke.firstIndex { $0.id == teil } })
    }

    private var bilder: TimelineBand { lage.reihen[0] }

    /// Die Fläche einer Zone, soweit sie zu sehen ist; nil = nicht im Bild.
    public func flaeche(_ ziel: SchnittTrefferZiel) -> BildRechteck? {
        guard let z = zonen.zone(ziel) else { return nil }
        return sichtbar(von: z.von, bis: z.bis)
    }

    /// Auftrag UE: Wo ein Stück vorgelesen wird; nil nur, wenn es nicht im Bild ist. Ein kurzes gewähltes Stück decken seine zwei
    /// Griffe ganz zu, es hat dann keine eigene Zone zum Tippen. Vorgelesen wird es trotzdem, dort, wo es zu sehen ist: Sonst
    /// verschwände für VoiceOver genau das Stück, das gewählt ist.
    public func vorleseFlaeche(stueck stelle: Int) -> BildRechteck? {
        if let r = flaeche(.stueck(stelle)) { return r }
        guard lagen.indices.contains(stelle) else { return nil }
        return sichtbar(von: lagen[stelle].lowerBound, bis: lagen[stelle].upperBound)
    }

    private func sichtbar(von: Double, bis: Double) -> BildRechteck? {
        let links = max(von, 0)
        let rechts = min(bis, lage.breite)
        guard rechts - links >= 1 else { return nil }
        return BildRechteck(x: links, y: bilder.y, breite: rechts - links, hoehe: bilder.hoehe)
    }

    /// Welche Kante des gewählten Stücks ein Finger hier anfasst; nil = keine, dann schiebt er.
    public func kante(x: Double, y: Double) -> RandSeite? {
        guard y >= bilder.y, y <= bilder.ende, case .griff(let seite)? = zonen.ziel(bei: x) else { return nil }
        return seite
    }

    /// „Stelle raus“: welchen der zwei Griffe ein Finger hier anfasst; liegen beide nah, zählt der nähere.
    public func rausGriff(x: Double, y: Double, vonMs: Int, bisMs: Int) -> RandSeite? {
        guard y >= bilder.y, y <= bilder.ende else { return nil }
        let von = abs(ausschnitt.x(ms: Double(vonMs)) - x)
        let bis = abs(ausschnitt.x(ms: Double(bisMs)) - x)
        guard min(von, bis) <= TimelineLage.tippBreite / 2 else { return nil }
        if von == bis { return x < ausschnitt.x(ms: Double(vonMs)) ? .anfang : .ende }
        return von < bis ? .anfang : .ende
    }

    /// Was ein Tipp trifft: oben das Lineal, darunter Stück oder Schnittstelle; unter den Bildern nichts.
    public func tipp(x: Double, y: Double) -> SchnittTipp {
        if y < bilder.y {
            let ms = ausschnitt.ms(beiX: x)
            return ms >= 0 && ms <= Double(ausschnitt.gesamtMs) ? .stelle(ms: Int(ms.rounded())) : .leer
        }
        guard y <= bilder.ende else { return .leer }
        switch zonen.ziel(bei: x) {
        case .stueck(let stelle)?: return .waehlen(.stueck(ansicht.stuecke[stelle].id))
        case .naht(let stelle)?: return .waehlen(.schnittstelle(ansicht.naehte[stelle].teilId))
        case .griff?: return .griff
        case nil: return .leer
        }
    }
}
