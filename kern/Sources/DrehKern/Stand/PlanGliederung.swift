import Foundation

// Auftrag D8, Begriffe: Ein Video ist im Plan gegliedert in Kapitel → Szene → Abschnitt (die dritte Ebene darf fehlen), darunter die
// Takes. Im Modell heißt das Kapitel `Abschnitt` und die Szene `Teil`; der Abschnitt ist `TeilAbschnitt` (Plan.swift). Die Namen im
// Code bleiben, hier stehen die Wörter der Oberfläche und die Rechnung der Gliederung. Angezeigt wird immer der Name, den der
// Nutzer eingegeben hat; hat er keinen eingegeben, steht der Name der Ebene mit Nummer („Kapitel 1“, „Szene 2“, „Abschnitt 1“).
// Die Oberfläche rechnet nichts: Namen, Zeiten und Zahlen der Timeline, der Aufnahme und der Video-Seite kommen von hier.

/// Die drei Ebenen des Plans.
public enum PlanEbene: String, Hashable, Sendable, CaseIterable {
    case kapitel
    case szene
    case abschnitt

    /// Das Wort der Ebene („Kapitel“).
    public var wort: String {
        switch self {
        case .kapitel: return "Kapitel"
        case .szene: return "Szene"
        case .abschnitt: return "Abschnitt"
        }
    }
}

/// Die Namen der Ebenen. Die einzige Stelle dieser Regel: Name eingegeben → der Name, sonst „Kapitel 1“.
public enum PlanNamen {
    /// - Parameters:
    ///   - eingegeben: der Name, den der Nutzer eingegeben hat; nil, leer oder nur Leerraum = keiner.
    ///   - nummer: die Stelle in ihrer Ebene ab 1 (Kapitel: im Plan; Szene: im ganzen Plan; Abschnitt: in der Szene).
    public static func name(_ eingegeben: String?, ebene: PlanEbene, nummer: Int) -> String {
        let sauber = eingegeben?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return sauber.isEmpty ? ebene.wort + " " + String(nummer) : sauber
    }

    public static func kapitel(_ kapitel: Abschnitt, nummer: Int) -> String {
        name(kapitel.titel, ebene: .kapitel, nummer: nummer)
    }

    public static func szene(_ szene: Teil, nummer: Int) -> String {
        name(szene.titel, ebene: .szene, nummer: nummer)
    }

    public static func abschnitt(_ abschnitt: TeilAbschnitt, nummer: Int) -> String {
        name(abschnitt.titel, ebene: .abschnitt, nummer: nummer)
    }

    /// Die Kurznummer einer Stelle (die einzige Stelle dieser Regel): Kapitel „2“, Szene „2.1“ (die Nummer der Szene im
    /// Kapitel), Abschnitt „2.1 b“. Die Stellen zählen ab 0 (`kapitel` im Plan, `szene` im Kapitel, `abschnitt` in
    /// `PlanGliederung.gueltigeAbschnitte`).
    public static func kurzname(kapitel: Int, szene: Int? = nil, abschnitt: Int? = nil) -> String {
        var text = String(kapitel + 1)
        guard let szene else { return text }
        text += "." + String(szene + 1)
        guard let abschnitt else { return text }
        return text + " " + buchstabe(abschnitt)
    }

    /// Der Buchstabe eines Abschnitts in seiner Szene: „a“, „b“ … (Stelle ab 0); nach „z“ die Nummer.
    public static func buchstabe(_ stelle: Int) -> String {
        guard stelle >= 0, stelle < 26, let zeichen = UnicodeScalar(97 + stelle) else { return String(stelle + 1) }
        return String(Character(zeichen))
    }
}

/// Eine Stelle der Gliederung: ein Kapitel, eine Szene oder ein Abschnitt, mit Name, Nummer und Zeit im ganzen Video.
public struct PlanKnoten: Hashable, Sendable {
    public var ebene: PlanEbene
    /// Kennung als Text; beim Abschnitt die der Szene mit „-a“ und der Nummer.
    public var id: String
    /// Der Name (eingegeben oder „Szene 2“).
    public var name: String
    /// Die Stelle in der Ebene ab 1 (Kapitel: im Plan; Szene: im ganzen Plan; Abschnitt: in der Szene).
    public var nummer: Int
    public var vonMs: Int
    public var bisMs: Int
    /// Ton 1–5 des Kapitels, zu dem die Stelle gehört.
    public var farbe: Int
    /// Bei Szenen: die Kennung der Szene (`Teil.id`); bei Abschnitten die der Szene, in der er liegt; bei Kapiteln nil.
    public var szeneId: Kennung?
    /// Bei Szenen und Abschnitten: die Szene wird nicht vor der Kamera gedreht (B-Roll, Bildschirm).
    public var bleibtFuerSpaeter: Bool

    public var dauerMs: Int { max(0, bisMs - vonMs) }
}

/// Eine Szene mit ihren Abschnitten (leer, wenn die dritte Ebene fehlt).
public struct PlanSzeneKnoten: Hashable, Sendable {
    public var szene: PlanKnoten
    public var abschnitte: [PlanKnoten]
}

/// Ein Kapitel mit seinen Szenen.
public struct PlanKapitelKnoten: Hashable, Sendable {
    public var kapitel: PlanKnoten
    public var szenen: [PlanSzeneKnoten]
}

public struct PlanGliederung: Hashable, Sendable {
    public var kapitel: [PlanKapitelKnoten]
    public var gesamtMs: Int

    /// Alle Szenen in Reihenfolge des Plans.
    public var szenen: [PlanKnoten] { kapitel.flatMap { $0.szenen.map(\.szene) } }

    /// Alle Abschnitte in Reihenfolge des Plans.
    public var abschnitte: [PlanKnoten] { kapitel.flatMap { $0.szenen.flatMap(\.abschnitte) } }

    /// Mindestens eine Szene hat Abschnitte (die dritte Ebene wird gezeigt).
    public var hatAbschnitte: Bool { kapitel.contains { $0.szenen.contains { !$0.abschnitte.isEmpty } } }

    /// Der Knoten der Szene mit dieser Kennung.
    public func szene(_ id: Kennung) -> PlanKnoten? { szenen.first { $0.szeneId == id } }

    /// Die Gliederung eines Plans. Zeiten wie die Timeline der Aufnahme: aus `PlanRechnung` (Text und Tempo).
    public static func bauen(plan: Plan, tempo: Int?) -> PlanGliederung {
        var ort = 0
        var szenenNummer = 0
        var kapitelListe: [PlanKapitelKnoten] = []
        for (stelle, kap) in plan.abschnitte.enumerated() {
            let kapVon = ort
            let kapDauer = PlanRechnung.dauerMs(abschnitt: kap, tempo: tempo)
            var szeneOrt = kapVon
            var szenenListe: [PlanSzeneKnoten] = []
            for szene in kap.teile {
                szenenNummer += 1
                let dauer = PlanRechnung.dauerMs(teil: szene, tempo: tempo)
                let spaeter = DrehBereich.bleibtFuerSpaeter(szene.art)
                let knoten = PlanKnoten(
                    ebene: .szene, id: szene.id.text, name: PlanNamen.szene(szene, nummer: szenenNummer), nummer: szenenNummer,
                    vonMs: szeneOrt, bisMs: szeneOrt + dauer, farbe: kap.farbe, szeneId: szene.id, bleibtFuerSpaeter: spaeter)
                szenenListe.append(
                    PlanSzeneKnoten(
                        szene: knoten,
                        abschnitte: abschnitte(von: szene, szeneVon: szeneOrt, szeneBis: szeneOrt + dauer, farbe: kap.farbe,
                                               spaeter: spaeter, tempo: tempo)))
                szeneOrt += dauer
            }
            ort = kapVon + kapDauer
            kapitelListe.append(
                PlanKapitelKnoten(
                    kapitel: PlanKnoten(
                        ebene: .kapitel, id: kap.id.text, name: PlanNamen.kapitel(kap, nummer: stelle + 1), nummer: stelle + 1,
                        vonMs: kapVon, bisMs: ort, farbe: kap.farbe, szeneId: nil, bleibtFuerSpaeter: false),
                    szenen: szenenListe))
        }
        return PlanGliederung(kapitel: kapitelListe, gesamtMs: ort)
    }

    /// Die Abschnitte einer Szene mit ihren Zeiten. Ein Abschnitt reicht vom ersten seiner Sätze bis zum nächsten Abschnitt; der
    /// letzte endet mit der Szene. Abschnitte ohne gültigen Satz (hinter dem Text) und Szenen ohne Sprechtext haben keine.
    static func abschnitte(
        von szene: Teil, szeneVon: Int, szeneBis: Int, farbe: Int, spaeter: Bool, tempo: Int?
    ) -> [PlanKnoten] {
        let ohneDoppelte = gueltigeAbschnitte(von: szene)
        guard !ohneDoppelte.isEmpty else { return [] }
        let anfaenge = satzAnfaenge(von: szene, szeneVon: szeneVon, szeneBis: szeneBis, tempo: tempo)
        func anfang(satz: Int) -> Int { satz > 0 && satz < anfaenge.count ? anfaenge[satz] : szeneVon }
        var ergebnis: [PlanKnoten] = []
        for (stelle, eintrag) in ohneDoppelte.enumerated() {
            let von = anfang(satz: eintrag.abSatz)
            let bis = stelle + 1 < ohneDoppelte.count ? anfang(satz: ohneDoppelte[stelle + 1].abSatz) : szeneBis
            ergebnis.append(
                PlanKnoten(
                    ebene: .abschnitt, id: szene.id.text + "-a" + String(stelle), name: PlanNamen.abschnitt(eintrag, nummer: stelle + 1),
                    nummer: stelle + 1, vonMs: von, bisMs: bis, farbe: farbe, szeneId: szene.id, bleibtFuerSpaeter: spaeter))
        }
        return ergebnis
    }

    /// Die Zeit am Anfang jedes Satzes der Szene (Stelle = Satz-Nummer im Text, ab 0), im ganzen Video (die einzige Stelle dieser
    /// Regel): die Wörter davor, wie die Timeline der Aufnahme sie rechnet; nie hinter dem Ende der Szene. Der erste Satz beginnt mit der Szene.
    public static func satzAnfaenge(von szene: Teil, szeneVon: Int, szeneBis: Int, tempo: Int?) -> [Int] {
        szene.text.indices.map { satz in
            if satz <= 0 { return szeneVon }
            let woerter = PlanRechnung.woerter(saetze: Array(szene.text.prefix(satz)))
            return min(szeneBis, szeneVon + PlanRechnung.dauerMs(woerter: woerter, tempo: tempo))
        }
    }

    /// Die Abschnitte einer Szene, die gelten, in Reihenfolge (die einzige Stelle dieser Regel): Der Satz, bei dem der Abschnitt
    /// beginnt, gibt es; nach Satz-Nummer geordnet, gleiche Anfänge nur einmal. Szenen ohne Sprechtext haben keine.
    /// Die Stelle in dieser Liste ist die Nummer im Namen und in der Kennung („-a0“).
    public static func gueltigeAbschnitte(von szene: Teil) -> [TeilAbschnitt] {
        guard let roh = szene.abschnitte, !roh.isEmpty, PlanRechnung.wirdGesprochen(szene) else { return [] }
        let anzahl = szene.text.count
        let gueltig = roh.filter { $0.abSatz >= 0 && $0.abSatz < anzahl }.sorted { $0.abSatz < $1.abSatz }
        var ohneDoppelte: [TeilAbschnitt] = []
        for eintrag in gueltig where ohneDoppelte.last?.abSatz != eintrag.abSatz { ohneDoppelte.append(eintrag) }
        return ohneDoppelte
    }

    /// Die Sätze eines Abschnitts: von seinem Satz bis vor den nächsten Abschnitt (der letzte bis zum Ende der Szene).
    /// `stelle` ist die Stelle in `gueltigeAbschnitte`; außerhalb leer.
    public static func saetze(von szene: Teil, abschnitt stelle: Int) -> [String] {
        let liste = gueltigeAbschnitte(von: szene)
        guard stelle >= 0, stelle < liste.count else { return [] }
        let von = liste[stelle].abSatz
        let bis = stelle + 1 < liste.count ? liste[stelle + 1].abSatz : szene.text.count
        return Array(szene.text[von..<bis])
    }
}

/// Wie viele Szenen es gibt und wie viele davon gedreht sind: eine Quelle für „Szenen 12“ und „Gedreht 0 von 12“.
public struct SzenenZaehlung: Hashable, Sendable {
    /// Szenen, die vor der Kamera gedreht werden (alle ohne B-Roll; ein Take zählt für sie).
    public var zuDrehen: [Kennung]
    /// Davon gedreht (die Szene hat einen brauchbaren Take).
    public var gedreht: Int

    public var anzahl: Int { zuDrehen.count }

    /// „0 von 12“.
    public var text: String { String(gedreht) + " von " + String(anzahl) }

    /// - Parameters:
    ///   - zuDrehen: die Szenen, die gedreht werden (`VideoVerlauf.zuDrehendeTeile`).
    ///   - mitTake: die Szenen mit einem brauchbaren Take (`Bestand.teileMitBrauchbaremTake`).
    public static func rechnen(zuDrehen: [Kennung], mitTake: Set<Kennung>) -> SzenenZaehlung {
        SzenenZaehlung(zuDrehen: zuDrehen, gedreht: zuDrehen.filter { mitTake.contains($0) }.count)
    }
}
