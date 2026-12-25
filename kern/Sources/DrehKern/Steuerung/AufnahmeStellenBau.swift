import Foundation

// Auftrag D8, Punkt 7: Die Stellen der Timeline der Aufnahme: Kapitel → Szene → Abschnitt (die dritte Ebene darf fehlen). Jede Stelle
// hat Name, Zeit (mit „mehr Zeit“ schon eingerechnet), Farbe des Kapitels, Stand (Rand der Pille), „aktiv“ (der Zeiger steht dort)
// und, bei Szenen, ob sie in der Auswahl liegt und ob ein Take fixiert ist. Der Titel oben links („Kapitel 1 · Szene 2 · Abschnitt 1
// · Take 3“) kommt von hier. Die Oberfläche rechnet nichts: sie zeichnet, was hier steht.

/// Eine Stelle der Timeline.
public struct AufnahmeStelle: Hashable, Sendable {
    /// Name, Nummer, Farbe und Zeit im ganzen Video (mit Zugaben).
    public var knoten: PlanKnoten
    public var vonPromille: Int
    public var bisPromille: Int
    public var stand: AufnahmeStellenStand
    /// Der Zeiger steht in dieser Stelle (weißer Rand).
    public var aktiv: Bool
    /// Nur Szenen und ihre Abschnitte: in der Auswahl, die jetzt gedreht wird.
    public var gewaehlt: Bool
    /// Nur Szenen und ihre Abschnitte: Ein Take ist fixiert (festgehalten).
    public var fixiert: Bool
    /// „+0:05“, wenn die Szene mehr Zeit bekommen hat.
    public var zugabeText: String?

    public var id: String { knoten.id }
    public var name: String { knoten.name }
    public var ebene: PlanEbene { knoten.ebene }
    public var szeneId: Kennung? { knoten.szeneId }
}

/// Alle Stellen der Timeline mit dem Zeiger.
public struct AufnahmeStellenTimeline: Hashable, Sendable {
    /// Länge mit allen Zugaben.
    public var gesamtMs: Int
    public var gesamtText: String
    public var zeigerMs: Int
    public var zeigerText: String
    public var zeigerPromille: Int
    public var kapitel: [AufnahmeStelle]
    public var szenen: [AufnahmeStelle]
    /// Leer, wenn keine Szene Abschnitte hat.
    public var abschnitte: [AufnahmeStelle]
    /// „Kapitel 1 · Szene 2 · Abschnitt 1 · Take 3“; Abschnitt und Take nur, wenn es sie gibt.
    public var kopf: String

    /// Die Ebenen von oben nach unten; die dritte nur, wenn es Abschnitte gibt.
    public var ebenen: [[AufnahmeStelle]] { abschnitte.isEmpty ? [kapitel, szenen] : [kapitel, szenen, abschnitte] }

    public var aktiveSzene: AufnahmeStelle? { szenen.first { $0.aktiv } }
    public var aktiverAbschnitt: AufnahmeStelle? { abschnitte.first { $0.aktiv } }
    public var aktivesKapitel: AufnahmeStelle? { kapitel.first { $0.aktiv } }

    /// Auftrag D9: Der Ton (Farbe) des Kopfs der Timeline: der Ton der genauesten Stelle am Zeiger (Abschnitt, sonst Szene, sonst
    /// Kapitel); nil, wenn der Zeiger nirgends steht.
    public var kopfFarbe: Int? { (aktiverAbschnitt ?? aktiveSzene ?? aktivesKapitel)?.knoten.farbe }
}

public enum AufnahmeStellenBau {
    /// - Parameters:
    ///   - zeigerMs: Stelle im ganzen Video mit Zugaben; wird auf 0…Länge geklemmt.
    ///   - takes: die Takes je Szene; `gewaehlteTakes` der Wunsch je Szene.
    ///   - zugaben: „mehr Zeit“ je Szene (`AufnahmeZugabe`).
    ///   - takeNummer: Nummer des Takes, der läuft oder gilt; nil = im Titel keiner.
    public static func bauen(
        plan: Plan, tempo: Int?, zeigerMs: Int, takes: [Kennung: [AufnahmeTakeEingabe]] = [:],
        gewaehlteTakes: [Kennung: Int] = [:], zugaben: [Kennung: Int] = [:], auswahl: AufnahmeAuswahl = .alles,
        takeNummer: Int? = nil
    ) -> AufnahmeStellenTimeline {
        let roh = PlanGliederung.bauen(plan: plan, tempo: tempo)
        let gliederung = AufnahmeZugabe.verschieben(roh, zugaben: zugaben)
        let gesamt = gliederung.gesamtMs
        let zeiger = min(max(0, zeigerMs), gesamt)
        func promille(_ ms: Int) -> Int { gesamt > 0 ? min(1000, ms * 1000 / gesamt) : 0 }
        let gewaehlteIds = Set(auswahl.teilIds(plan: plan))

        // Die Szene am Zeiger: die letzte, die nicht nach dem Zeiger beginnt.
        let szenenKnoten = gliederung.szenen
        let aktiveSzeneId = (szenenKnoten.last { $0.vonMs <= zeiger } ?? szenenKnoten.first)?.id

        func standDerSzene(_ id: Kennung?) -> AufnahmeStellenStand {
            guard let id else { return .offen }
            return AufnahmeStellenStand.szene(takes: takes[id] ?? [], wunsch: gewaehlteTakes[id])
        }
        func fest(_ id: Kennung?) -> Bool {
            guard let id else { return false }
            return (takes[id] ?? []).contains { $0.fixiert }
        }
        func stelle(_ knoten: PlanKnoten, stand: AufnahmeStellenStand, aktiv: Bool) -> AufnahmeStelle {
            let id = knoten.szeneId
            return AufnahmeStelle(
                knoten: knoten, vonPromille: promille(knoten.vonMs), bisPromille: promille(knoten.bisMs), stand: stand, aktiv: aktiv,
                gewaehlt: knoten.ebene != .kapitel && id.map { gewaehlteIds.contains($0) } == true,
                fixiert: knoten.ebene != .kapitel && fest(id),
                zugabeText: knoten.ebene == .szene ? id.flatMap { AufnahmeZugabe.text(ms: zugaben[$0] ?? 0) } : nil)
        }

        var kapitelStellen: [AufnahmeStelle] = []
        var szenenStellen: [AufnahmeStelle] = []
        var abschnittStellen: [AufnahmeStelle] = []
        for eintrag in gliederung.kapitel {
            var staende: [AufnahmeStellenStand] = []
            var kapitelAktiv = false
            for szeneneintrag in eintrag.szenen {
                let knoten = szeneneintrag.szene
                let stand = standDerSzene(knoten.szeneId)
                let aktiv = knoten.id == aktiveSzeneId
                if aktiv { kapitelAktiv = true }
                if !knoten.bleibtFuerSpaeter { staende.append(stand) }
                szenenStellen.append(stelle(knoten, stand: stand, aktiv: aktiv))
                // Der Abschnitt am Zeiger: nur in der aktiven Szene, der letzte, der nicht nach dem Zeiger beginnt.
                var aktiverAbschnittId: String?
                if aktiv {
                    let davor = szeneneintrag.abschnitte.filter { $0.vonMs <= zeiger }
                    aktiverAbschnittId = (davor.last ?? szeneneintrag.abschnitte.first)?.id
                }
                for abschnitt in szeneneintrag.abschnitte {
                    abschnittStellen.append(stelle(abschnitt, stand: stand, aktiv: abschnitt.id == aktiverAbschnittId))
                }
            }
            kapitelStellen.append(stelle(eintrag.kapitel, stand: AufnahmeStellenStand.zusammen(staende), aktiv: kapitelAktiv))
        }

        var teile: [String] = []
        if let k = kapitelStellen.first(where: { $0.aktiv }), let s = szenenStellen.first(where: { $0.aktiv }) {
            teile = [k.name, s.name]
            if let a = abschnittStellen.first(where: { $0.aktiv }) { teile.append(a.name) }
            if let takeNummer { teile.append("Take " + String(takeNummer)) }
        }

        return AufnahmeStellenTimeline(
            gesamtMs: gesamt, gesamtText: DauerText.uhr(ms: gesamt), zeigerMs: zeiger, zeigerText: DauerText.uhr(ms: zeiger),
            zeigerPromille: promille(zeiger), kapitel: kapitelStellen, szenen: szenenStellen, abschnitte: abschnittStellen,
            kopf: teile.joined(separator: " · "))
    }

    /// Die Stelle (ms) zu einer Stelle in Promille der ganzen Länge.
    public static func ms(promille: Int, gesamtMs: Int) -> Int {
        min(gesamtMs, max(0, promille * gesamtMs / 1000))
    }
}

extension AufnahmeZugabe {
    /// Rechnet eine Stelle mit Zugaben zurück auf die Stelle im Plan ohne Zugaben (für Text und Takes, die auf dem Plan rechnen).
    /// Innerhalb der Zugabe einer Szene bleibt der Wert am Ende der Szene.
    public static func zurueck(ms: Int, gliederung: PlanGliederung, zugaben: [Kennung: Int]) -> Int {
        var versatz = 0
        for szene in gliederung.szenen {
            var zusatz = 0
            if let id = szene.szeneId { zusatz = max(0, zugaben[id] ?? 0) }
            let von = szene.vonMs + versatz
            let bis = szene.bisMs + versatz + zusatz
            if ms < von { return max(0, ms - versatz) }
            if ms < bis { return min(szene.bisMs, szene.vonMs + (ms - von)) }
            versatz += zusatz
        }
        return min(gliederung.gesamtMs, max(0, ms - versatz))
    }
}

/// Die vier Bildhilfen am rechten Rand des Bildes (Auftrag KB, Soll-Bild 1): Wo ist die Mitte? Steht es gerade? Ist es zu hell? Ist es
/// scharf? Welche an sind, merkt sich die Dreh-Seite.
public enum AufnahmeBildHilfe: String, Hashable, Sendable, CaseIterable {
    case schaerfe
    case zebra
    case gitter
    case waage

    /// Von oben nach unten im Bild (die Plätze rechnet die Dreh-Seite in derselben Folge).
    public static let imBild: [AufnahmeBildHilfe] = [.gitter, .waage, .zebra, .schaerfe]

    /// Der Name, der beim Tippen kurz erscheint.
    public var wort: String {
        switch self {
        case .schaerfe: return "Schärfe"
        case .zebra: return "Zu hell"
        case .gitter: return "Gitter"
        case .waage: return "Wasserwaage"
        }
    }

    /// Eine Zeile dazu: was die Hilfe im Bild zeigt.
    public var zeile: String {
        switch self {
        case .schaerfe: return "Scharfe Kanten leuchten"
        case .zebra: return "Zu helle Stellen sind gestreift"
        case .gitter: return "Drittel-Linien im Bild"
        case .waage: return "Zeigt, ob das iPhone gerade steht"
        }
    }

    /// Das Symbol im Menü.
    public var symbol: String {
        switch self {
        case .schaerfe: return "scope"
        case .zebra: return "circle.lefthalf.striped.horizontal"
        case .gitter: return "grid"
        case .waage: return "level"
        }
    }

    /// Schaltet eine Hilfe an oder aus.
    public static func umschalten(_ aktiv: Set<AufnahmeBildHilfe>, _ hilfe: AufnahmeBildHilfe) -> Set<AufnahmeBildHilfe> {
        var neu = aktiv
        if neu.contains(hilfe) { neu.remove(hilfe) } else { neu.insert(hilfe) }
        return neu
    }
}
