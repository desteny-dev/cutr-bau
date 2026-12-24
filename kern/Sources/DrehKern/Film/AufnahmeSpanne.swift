import Foundation

// Auftrag FS1 (Konzept 13, 3.4; Skizze 04; Rückmeldung 24.12.): die Aufnahme-Spanne der Film-Seite. Zwei rote Striche fassen in der
// Timeline ein, was die nächste Aufnahme dreht. Antippen fasst einen Bereich ein, weitere Tipps lassen die Spanne wachsen, ein Tipp in die
// Spanne macht sie wieder so klein wie dieser Bereich, ein Strich rastet an Sätzen und Bereichen ein. Der Aufnahme-Knopf dreht immer die
// Spanne (`start` → `DrehAblauf.aufnahmeStarten`). Eine Beschriftung „Aufnahme bis hier“ gibt es nicht: der Kern liefert nur die Stelle
// der Linie (`bisHier`). Ohne Plan gibt es keine Spanne.

/// Wie weit jeder kleinste Bereich gedreht ist (aus `GeltendeTakes.uebersicht`). Ein Wert-Typ, damit Spanne, Info-Zone und Tests
/// dieselbe Regel nutzen.
public struct FilmTakeStand: Hashable, Sendable {
    /// Bereiche (`TeilAbschnitt.id`, sonst `Teil.id`), die fertig gedreht sind (`AufnahmeStellenStand.fertig`: ein ganzer Take gilt).
    public var gedreht: Set<Kennung>
    /// Je Bereich die höchste Take-Nummer, die es gibt (fehlt = noch kein Take).
    public var hoechsterTake: [Kennung: Int]

    public init(gedreht: Set<Kennung> = [], hoechsterTake: [Kennung: Int] = [:]) {
        self.gedreht = gedreht
        self.hoechsterTake = hoechsterTake
    }

    /// Aus der Übersicht der geltenden Takes. Gedreht heißt dort `fertig` (die einzige Stelle der Regel: `GeltendeTakes`).
    public static func aus(_ uebersicht: BereichsUebersicht) -> FilmTakeStand {
        var stand = FilmTakeStand()
        for bereich in uebersicht.bereiche {
            if bereich.stand == .fertig { stand.gedreht.insert(bereich.bereichId) }
            if let hoechste = bereich.takes.map({ $0.nummer }).max() { stand.hoechsterTake[bereich.bereichId] = hoechste }
        }
        return stand
    }

    public func istGedreht(_ bereichId: Kennung) -> Bool { gedreht.contains(bereichId) }

    /// Die Nummer des Takes, den die nächste Aufnahme in diesem Bereich macht (vorhandene + 1; der erste ist 1).
    public func naechsterTake(_ bereichId: Kennung) -> Int { (hoechsterTake[bereichId] ?? 0) + 1 }

    /// Es gibt in diesem Bereich schon einen Take.
    public func hatTake(_ bereichId: Kennung) -> Bool { hoechsterTake[bereichId] != nil }
}

/// Ein Stück des Rasters, an dem die Striche einrasten: ein Satz eines kleinsten Bereichs oder ein ganzer Bereich ohne Text.
public struct SpannenEinheit: Hashable, Sendable {
    /// Der kleinste Bereich (`TeilAbschnitt.id`, sonst `Teil.id`), wie in `Erkennung.bereiche`.
    public var bereichId: Kennung
    public var szeneId: Kennung
    public var kapitelId: Kennung
    /// Die Satz-Nummer im Text der Szene (ab 0, wie `von_satz`/`bis_satz`); nil = ein Bereich ohne Sprechtext.
    public var satz: Int?
    public var vonMs: Int
    public var bisMs: Int
}

/// Eine Stelle hinter einem Satz: dort steht im Text die gestrichelte Linie (ohne Beschriftung).
public struct SatzStelle: Hashable, Sendable {
    public var szeneId: Kennung
    /// Die Linie steht nach diesem Satz (Satz-Nummer im Text der Szene, ab 0).
    public var nachSatz: Int
}

/// Was `aufnahme_start` über die Spanne sagt (Schema: `bereich_id`, `bis_bereich_id`, `von_satz`, `bis_satz`). Felder, die nichts
/// sagen, bleiben leer: `vonSatz` nur, wenn die Spanne nicht am Anfang ihres ersten Bereichs beginnt; `bisBereichId` nur, wenn sie über
/// den ersten Bereich hinausreicht; `bisSatz` nur, wenn sie vor dem Ende ihres letzten Bereichs endet.
public struct SpannenStart: Hashable, Sendable {
    public var bereichId: Kennung
    public var bisBereichId: Kennung?
    public var vonSatz: Int?
    public var bisSatz: Int?

    public init(bereichId: Kennung, bisBereichId: Kennung? = nil, vonSatz: Int? = nil, bisSatz: Int? = nil) {
        self.bereichId = bereichId
        self.bisBereichId = bisBereichId
        self.vonSatz = vonSatz
        self.bisSatz = bisSatz
    }
}

/// Einer der beiden Striche.
public enum SpannenStrich: String, Hashable, Sendable, CaseIterable {
    case von
    case bis
}

/// Das Raster eines Plans: alle Einheiten in Reihenfolge des Plans, mit Zeiten aus `PlanGliederung`.
public struct SpannenRaster: Hashable, Sendable {
    public var einheiten: [SpannenEinheit]

    public init(einheiten: [SpannenEinheit]) {
        self.einheiten = einheiten
    }

    /// Jeder kleinste Bereich zerfällt in seine Sätze (ein Abschnitt reicht von seinem Satz bis vor den nächsten); ein Bereich ohne
    /// Sprechtext ist eine Einheit. Sätze vor dem ersten Abschnitt einer Szene gehören zu keinem Bereich und fehlen (wie in
    /// `Erkennung.bereiche`). Kapitel ohne Szenen haben keinen Bereich.
    public static func bauen(plan: Plan, tempo: Int?) -> SpannenRaster {
        let gliederung = PlanGliederung.bauen(plan: plan, tempo: tempo)
        var einheiten: [SpannenEinheit] = []
        for (kapStelle, kapitel) in plan.abschnitte.enumerated() {
            let knoten = kapStelle < gliederung.kapitel.count ? gliederung.kapitel[kapStelle].szenen : []
            for (szStelle, szene) in kapitel.teile.enumerated() {
                guard szStelle < knoten.count else { continue }
                let von = knoten[szStelle].szene.vonMs
                let bis = knoten[szStelle].szene.bisMs
                guard PlanRechnung.wirdGesprochen(szene) else {
                    einheiten.append(SpannenEinheit(bereichId: szene.id, szeneId: szene.id, kapitelId: kapitel.id, satz: nil,
                                                    vonMs: von, bisMs: bis))
                    continue
                }
                let anfaenge = PlanGliederung.satzAnfaenge(von: szene, szeneVon: von, szeneBis: bis, tempo: tempo)
                let abschnitte = PlanGliederung.gueltigeAbschnitte(von: szene)
                for satz in szene.text.indices {
                    let bereichId: Kennung
                    if abschnitte.isEmpty {
                        bereichId = szene.id
                    } else if let abschnitt = abschnitte.last(where: { $0.abSatz <= satz }) {
                        bereichId = abschnitt.id
                    } else {
                        continue
                    }
                    let ende = satz + 1 < anfaenge.count ? anfaenge[satz + 1] : bis
                    einheiten.append(SpannenEinheit(bereichId: bereichId, szeneId: szene.id, kapitelId: kapitel.id, satz: satz,
                                                    vonMs: anfaenge[satz], bisMs: max(anfaenge[satz], ende)))
                }
            }
        }
        return SpannenRaster(einheiten: einheiten)
    }

    /// Die kleinsten Bereiche in Reihenfolge des Plans.
    public var bereiche: [Kennung] { Self.ohneDoppelte(einheiten.map { $0.bereichId }) }

    /// Die Stellen der Einheiten eines Elements (Kapitel, Szene, Abschnitt oder Bereich); nil, wenn es keine hat.
    public func stellen(von id: Kennung) -> ClosedRange<Int>? {
        guard let erste = einheiten.firstIndex(where: { Self.gehoert($0, zu: id) }),
              let letzte = einheiten.lastIndex(where: { Self.gehoert($0, zu: id) }) else { return nil }
        return erste...letzte
    }

    static func gehoert(_ einheit: SpannenEinheit, zu id: Kennung) -> Bool {
        einheit.bereichId == id || einheit.szeneId == id || einheit.kapitelId == id
    }

    static func ohneDoppelte(_ liste: [Kennung]) -> [Kennung] {
        var gesehen: Set<Kennung> = []
        var ergebnis: [Kennung] = []
        for id in liste where !gesehen.contains(id) {
            gesehen.insert(id)
            ergebnis.append(id)
        }
        return ergebnis
    }
}

/// Die Spanne: zusammenhängende Einheiten `von...bis` des Rasters.
public struct AufnahmeSpanne: Hashable, Sendable {
    public private(set) var raster: SpannenRaster
    /// Erste und letzte Einheit (Stellen in `raster.einheiten`).
    public private(set) var von: Int
    public private(set) var bis: Int
    /// Die App hat die Spanne selbst gesetzt (am Anfang, nach Stopp). Der erste Tipp ersetzt sie dann, statt sie wachsen zu lassen.
    public private(set) var vonSelbst: Bool

    /// Die Spanne am Anfang: der erste Bereich, dem noch ein ganzer Take fehlt (alles gedreht: der erste Bereich).
    /// Ohne Plan oder ohne Bereich gibt es keine Spanne.
    public static func anfang(plan: Plan?, tempo: Int?, stand: FilmTakeStand) -> AufnahmeSpanne? {
        guard let plan else { return nil }
        let raster = SpannenRaster.bauen(plan: plan, tempo: tempo)
        let bereiche = raster.bereiche
        guard let ziel = bereiche.first(where: { !stand.istGedreht($0) }) ?? bereiche.first,
              let stellen = raster.stellen(von: ziel) else { return nil }
        return AufnahmeSpanne(raster: raster, von: stellen.lowerBound, bis: stellen.upperBound, vonSelbst: true)
    }

    /// Eine Spanne über genau dieses Element (Kapitel, Szene, Abschnitt); nil, wenn es keine Einheit hat.
    public static func ueber(_ id: Kennung, raster: SpannenRaster) -> AufnahmeSpanne? {
        guard let stellen = raster.stellen(von: id) else { return nil }
        return AufnahmeSpanne(raster: raster, von: stellen.lowerBound, bis: stellen.upperBound, vonSelbst: false)
    }

    // MARK: Gesten

    /// Ein Tipp auf ein Element der Timeline (Kapitel, Szene oder Abschnitt; die Ebene bestimmt die Größe).
    /// Hat die App die Spanne selbst gesetzt: sie wird dieses Element. Liegt das Element ganz in der Spanne (und ist kleiner): sie wird
    /// so klein wie das Element. Sonst wächst sie, bis das Element darin liegt, mit allem dazwischen. Unbekanntes Element: nichts.
    public mutating func antippen(_ id: Kennung) {
        guard let stellen = raster.stellen(von: id) else { return }
        if vonSelbst || (stellen.lowerBound >= von && stellen.upperBound <= bis) {
            von = stellen.lowerBound
            bis = stellen.upperBound
        } else {
            von = min(von, stellen.lowerBound)
            bis = max(bis, stellen.upperBound)
        }
        vonSelbst = false
    }

    /// Ein Strich wird gezogen und losgelassen: er rastet an der nächsten Grenze eines Satzes oder Bereichs ein. Mindestens eine
    /// Einheit bleibt in der Spanne; der Strich überholt den anderen nie.
    public mutating func strichZiehen(_ strich: SpannenStrich, zuMs ms: Int) {
        let e = raster.einheiten
        guard !e.isEmpty else { return }
        switch strich {
        case .von:
            var beste = von
            for stelle in 0...bis where abs(e[stelle].vonMs - ms) < abs(e[beste].vonMs - ms) { beste = stelle }
            von = beste
        case .bis:
            var beste = bis
            for stelle in von..<e.count where abs(e[stelle].bisMs - ms) < abs(e[beste].bisMs - ms) { beste = stelle }
            bis = beste
        }
        vonSelbst = false
    }

    /// Nach Stopp: Ist alles in der Spanne gedreht, rückt sie zum nächsten Bereich danach, dem noch ein ganzer Take fehlt (danach keiner:
    /// der erste offene im Plan; gar keiner: sie bleibt). Brach ein Satz ab (ein Bereich ist nicht fertig), bleibt sie, wo sie war.
    /// Auftrag FP: War es ein Nachdreh (alles in der Spanne war vorher schon gedreht), bleibt sie auch, damit man das Neue gleich ansieht.
    public mutating func nachStopp(stand: FilmTakeStand, nachdreh: Bool = false) {
        guard !nachdreh else {
            vonSelbst = true
            return
        }
        guard ersterOffener(stand: stand) == nil else { return }
        let alle = raster.bereiche
        let letzter = raster.einheiten[bis].bereichId
        let danach = (alle.firstIndex(of: letzter).map { Array(alle[($0 + 1)...]) }) ?? []
        guard let ziel = danach.first(where: { !stand.istGedreht($0) }) ?? alle.first(where: { !stand.istGedreht($0) }),
              let stellen = raster.stellen(von: ziel) else { return }
        von = stellen.lowerBound
        bis = stellen.upperBound
        vonSelbst = true
    }

    /// Auftrag FP: Die Aufnahme beginnt am Zeiger. Liegt er in der Spanne, beginnt sie an der Einheit unter ihm (das Ende bleibt);
    /// liegt er außerhalb, wird sie der kleinste Bereich an dieser Stelle. Hinter dem Ende des Plans bleibt sie, wie sie ist.
    public mutating func abZeiger(_ ms: Int) {
        let e = raster.einheiten
        guard let stelle = e.firstIndex(where: { ms < $0.bisMs }) else { return }
        if stelle >= von && stelle <= bis {
            if stelle != von {
                von = stelle
                vonSelbst = false
            }
            return
        }
        guard let stellen = raster.stellen(von: e[stelle].bereichId) else { return }
        von = stellen.lowerBound
        bis = stellen.upperBound
        vonSelbst = false
    }

    // MARK: Ausgaben

    /// Die Einheiten der Spanne.
    public var einheiten: [SpannenEinheit] { Array(raster.einheiten[von...bis]) }

    /// Die kleinsten Bereiche der Spanne in Reihenfolge.
    public var bereiche: [Kennung] { SpannenRaster.ohneDoppelte(einheiten.map { $0.bereichId }) }

    /// Die Zeit der beiden Striche im ganzen Video.
    public var vonMs: Int { raster.einheiten[von].vonMs }
    public var bisMs: Int { raster.einheiten[bis].bisMs }

    /// Was an `aufnahmeStarten` geht.
    public var start: SpannenStart {
        let e = raster.einheiten
        let erste = e[von]
        let letzte = e[bis]
        let beginntMitten = von > 0 && e[von - 1].bereichId == erste.bereichId
        let endetMitten = bis + 1 < e.count && e[bis + 1].bereichId == letzte.bereichId
        return SpannenStart(
            bereichId: erste.bereichId,
            bisBereichId: letzte.bereichId == erste.bereichId ? nil : letzte.bereichId,
            vonSatz: beginntMitten ? erste.satz : nil,
            bisSatz: endetMitten ? letzte.satz : nil)
    }

    /// Wo im Text die gestrichelte Linie steht: hinter dem letzten Satz der Spanne. nil, wenn die Spanne nicht in einem Text endet.
    public var bisHier: SatzStelle? {
        let letzte = raster.einheiten[bis]
        guard let satz = letzte.satz else { return nil }
        return SatzStelle(szeneId: letzte.szeneId, nachSatz: satz)
    }

    /// Der erste Bereich der Spanne, dem noch ein ganzer Take fehlt (die Info-Zone folgt ihm, Konzept 3.1 Regel 8); nil = alles gedreht.
    public func ersterOffener(stand: FilmTakeStand) -> Kennung? {
        bereiche.first { !stand.istGedreht($0) }
    }

    /// Liegt dieses Element (Kapitel, Szene, Abschnitt) ganz in der Spanne?
    public func enthaelt(_ id: Kennung) -> Bool {
        guard let stellen = raster.stellen(von: id) else { return false }
        return stellen.lowerBound >= von && stellen.upperBound <= bis
    }
}
