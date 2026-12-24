import Foundation

// Auftrag DA09 (Konzept DA 4.4 bis 4.7): die Grundlage der drei Ansichten Take-Bibliothek, Take-Vorschau und Bitte prüfen.
// `TakeLage` liest einmal alles, was die Ansichten brauchen (welcher Take gilt aus `GeltendeTakes`, die Spannen aus der `Belegung`,
// Bewertungen, Kamera-Wahl von Hand, Wörter) und gibt es als Texte und Zahlen heraus. Die Oberfläche rechnet nichts: Sie zeichnet,
// was in den Ansichten steht, und ruft für jeden Tipp eine Fabrik von hier auf, die das Ereignis baut (`Ereignis.besterTake` usw.).
// Nichts wird gespeichert; dieselben Ereignisse ergeben immer dieselben Ansichten.

/// Eine Stelle der Gliederung mit allem, was die Ansichten zeigen: Name, Kurzname („1.1 a“), Text und Nachbarn im Baum.
public struct TakeKnoten: Hashable, Sendable {
    public var ebene: PlanEbene
    /// Kapitel: `Abschnitt.id`; Szene: `Teil.id`; Abschnitt: `TeilAbschnitt.id` (wie `KnotenLage.id`).
    public var id: Kennung
    /// Der Name, den der Nutzer eingegeben hat; nil = keiner (Leerraum zählt als keiner).
    public var titel: String?
    /// Kapitel „1“, Szene „1.1“, Abschnitt „1.1 a“ (die Nummer der Szene im Kapitel, der Buchstabe im Abschnitt).
    public var kurzname: String
    /// Nur beim Abschnitt: „a“, „b“ … (die Stelle in der Szene).
    public var buchstabe: String?
    /// Die Knoten darüber, nächster zuerst (Szene, Kapitel).
    public var vorfahren: [Kennung]
    /// Die Knoten direkt darunter (Kapitel: Szenen; Szene: Abschnitte).
    public var kinder: [Kennung]
    /// Die kleinsten Bereiche darunter (ein kleinster Bereich: er selbst), in Reihenfolge des Plans.
    public var bereiche: [Kennung]
    /// Die Sätze des Knotens (Abschnitt: seine; Szene: alle der Szene; Kapitel: keine).
    public var saetze: [String]
    /// Der wirksame Kamera-Wunsch an dieser Stelle (`PlanErbe.kamera`: Video → Kapitel → Szene → Abschnitt); nil = kein Wunsch.
    public var kameraWunsch: KameraBuchstabe?

    /// Ein kleinster Bereich: keine Kinder, der Knoten ist selbst sein einziger Bereich.
    public var istBlatt: Bool { bereiche == [id] }

    /// „Szene 1.1 · Begrüßung“, ohne eingegebenen Namen „Szene 1.1“.
    public var ebenenName: String {
        ebene.wort + " " + kurzname + (titel.map { " · " + $0 } ?? "")
    }

    /// „1.1 b“ oder mit eingegebenem Namen „1.3 Flasche zeigen“ (für Knöpfe).
    public var knopfText: String {
        kurzname + (titel.map { " " + $0 } ?? "")
    }

    /// Der Anfang des Textes, „Heute bauen wir …“ (höchstens `textAnfangWoerter` Wörter, mit Auslassung, wenn mehr folgen);
    /// nil, wenn der Knoten keinen Text hat.
    public var textAnfang: String? {
        guard let erster = saetze.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { return nil }
        let woerter = erster.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !woerter.isEmpty else { return nil }
        let vorn = woerter.prefix(TakeKnoten.textAnfangWoerter).joined(separator: " ")
        return woerter.count > TakeKnoten.textAnfangWoerter ? vorn + " …" : vorn
    }

    /// Die Wörter, die der Anfang des Textes höchstens zeigt.
    public static let textAnfangWoerter = 4

    /// Die Überschrift einer Zeile in einer Bibliothek: „Abschnitt a · „Heute bauen wir …““. Der Abschnitt steht dort unter seiner
    /// Szene und heißt nur mit Buchstaben; sonst gilt der Kurzname.
    public func zeilenTitel(unterSzene: Bool) -> String {
        let nenner = (unterSzene ? buchstabe : nil) ?? kurzname
        var text = ebene.wort + " " + nenner
        if let titel {
            text += " · " + titel
        } else if let anfang = textAnfang {
            text += " · „" + anfang + "“"
        }
        return text
    }
}

/// Die Bewertung eines Takes, wie die Oberfläche sie zeigt (Konzept DA 4.11): die Empfehlung (◇) oder deine Bewertung (◆).
public struct TakeBewertung: Hashable, Sendable {
    public var wert: AufnahmeBewertung
    /// true = Bewertung des Nutzers (◆); sie geht immer vor. false = Empfehlung (◇).
    public var vomNutzer: Bool
    /// Woher die Empfehlung kommt; nil bei der Bewertung des Nutzers.
    public var quelle: EmpfehlungQuelle?

    public init(wert: AufnahmeBewertung, vomNutzer: Bool, quelle: EmpfehlungQuelle? = nil) {
        self.wert = wert
        self.vomNutzer = vomNutzer
        self.quelle = quelle
    }

    /// „◆“ für deine Bewertung, „◇“ für eine Empfehlung.
    public var zeichen: String { vomNutzer ? "\u{25C6}" : "\u{25C7}" }

    /// Wer es sagt: „Deine Bewertung“, „Empfehlung der App“, „Empfehlung von Claude“.
    public var herkunftText: String {
        if vomNutzer { return "Deine Bewertung" }
        return quelle == .ki ? "Empfehlung von Claude" : "Empfehlung der App"
    }

    /// „◇ gut (Empfehlung)“, „◆ schlecht (deine Bewertung)“.
    public var text: String {
        zeichen + " " + wert.wort + (vomNutzer ? " (deine Bewertung)" : " (Empfehlung)")
    }
}

/// Was zu den Kameras und Wörtern der Drehs gehört: die Geräte, ihre Clips mit Uhren, die Einstellung der Kameras und die Wörter.
/// Fehlt es (`keine`), zeigen die Ansichten keine Kamera und keine Wörter.
public struct TakeMaterial: Sendable {
    public var geraete: [Geraet]
    public var clips: [Clip]
    /// Die Uhren je Dreh (`regieNullMs`, Verläufe der Kameras); fehlt ein Dreh, gilt keine Messung.
    public var uhren: [Kennung: DrehUhren]
    /// Die Haupt-Kamera der Einstellung (wie beim Rohschnitt).
    public var hauptKamera: KameraBuchstabe
    /// Die Kamera, deren Ton gewollt ist.
    public var tonGeraet: KameraBuchstabe
    /// Die gehörten Wörter je Clip (`Transkript.clipId`).
    public var transkripte: [Transkript]

    public init(geraete: [Geraet] = [], clips: [Clip] = [], uhren: [Kennung: DrehUhren] = [:],
                hauptKamera: KameraBuchstabe = .d, tonGeraet: KameraBuchstabe = .d, transkripte: [Transkript] = []) {
        self.geraete = geraete
        self.clips = clips
        self.uhren = uhren
        self.hauptKamera = hauptKamera
        self.tonGeraet = tonGeraet
        self.transkripte = transkripte
    }

    public static let keine = TakeMaterial()
}

/// Alles, was Bibliothek, Vorschau und Prüfliste brauchen, einmal gelesen aus Plan, Drehs und Material.
/// Die Ansichten entstehen mit `bibliothek(_:)`, `vorschau(_:)` und `pruefListe(knoten:)`.
public struct TakeLage: Sendable {
    public let plan: Plan
    public let tempo: Int?
    public let drehs: [DrehMitEreignissen]
    /// Was gilt, Stand und Soll · Ist (DA05).
    public let uebersicht: BereichsUebersicht
    /// Alle Knoten der Gliederung in Reihenfolge des Plans: Kapitel, dann seine Szenen, je Szene ihre Abschnitte.
    public let knoten: [TakeKnoten]
    /// Alle Takes, die gelten (ohne verworfene), in der Reihenfolge ihres Entstehens.
    public let takes: [Take]
    let material: TakeMaterial
    let knotenJe: [Kennung: Int]
    let takeJe: [Kennung: Take]
    let drehJe: [Kennung: DrehMitEreignissen]
    let belegungen: [Kennung: Belegung]
    let zeiten: [Kennung: DrehZeit]
    /// Was die App an Grenzen gefunden hat und der Bereich des Takes, auch von verworfenen Takes.
    let erkanntJe: [Kennung: ErkannterTake]
    let bewertungen: [Kennung: TakeBewertung]
    /// Die Kamera, die der Nutzer für den ganzen Take gewählt hat (das Gerät).
    let handKamera: [Kennung: Kennung]

    public init(plan: Plan, tempo: Int?, drehs: [DrehMitEreignissen], material: TakeMaterial = .keine) {
        self.plan = plan
        self.tempo = tempo
        self.drehs = drehs
        self.material = material
        uebersicht = GeltendeTakes.uebersicht(plan: plan, tempo: tempo, drehs: drehs)
        let liste = Self.knotenListe(plan: plan)
        knoten = liste
        var index: [Kennung: Int] = [:]
        for (i, k) in liste.enumerated() where index[k.id] == nil { index[k.id] = i }
        knotenJe = index
        let alle = TakeAbleitung.takes(drehs)
        takes = alle
        var nachId: [Kennung: Take] = [:]
        for t in alle { if let id = t.takeId { nachId[id] = t } }
        takeJe = nachId

        var drehMap: [Kennung: DrehMitEreignissen] = [:]
        var belegt: [Kennung: Belegung] = [:]
        var erkannt: [Kennung: ErkannterTake] = [:]
        var bewertet: [Kennung: TakeBewertung] = [:]
        var hand: [Kennung: Kennung] = [:]
        var zeitMap: [Kennung: DrehZeit] = [:]
        let regieAusGeraeten = material.geraete.filter { $0.rolle == .regie }.sorted { $0.id < $1.id }.first?.id
        for d in TakeAbleitung.sortiert(drehs) where drehMap[d.dreh.id] == nil {
            drehMap[d.dreh.id] = d
            let ausEreignissen = TakeAbleitung.regieGeraet(d)
            zeitMap[d.dreh.id] = DrehZeit(dreh: d, clips: material.clips, uhren: material.uhren[d.dreh.id],
                                          regieId: ausEreignissen == nil ? regieAusGeraeten : nil)
            guard d.dreh.art == .dynamisch else { continue }
            let b = Belegung.aus(d)
            belegt[d.dreh.id] = b
            for s in b.takes + b.verworfen { if let t = s.take { erkannt[t.takeId] = t } }
            for (id, wert) in TakeAbleitung.bewertungsLage(d) { bewertet[id] = wert }
            for e in TakeAbleitung.gueltig(d.ereignisse) {
                if case .takeKamera(let k)? = e.dynamisch, k.vonMs == nil, k.bisMs == nil { hand[k.takeId] = k.geraetId }
            }
        }
        drehJe = drehMap
        belegungen = belegt
        erkanntJe = erkannt
        bewertungen = bewertet
        handKamera = hand
        zeiten = zeitMap
    }

    // MARK: - Lesen

    public func knoten(_ id: Kennung) -> TakeKnoten? {
        knotenJe[id].map { knoten[$0] }
    }

    /// Ein Take, der gilt (nicht verworfen), nach fester Kennung.
    public func take(_ takeId: Kennung) -> Take? { takeJe[takeId] }

    /// Die Bewertung, die zu einem Take gezeigt wird: deine, sonst die Empfehlung; nil, wenn es keine gibt.
    public func bewertung(_ takeId: Kennung) -> TakeBewertung? { bewertungen[takeId] }

    /// Die Spanne, die der Take in der Belegung belegt (die Grenzen, die gelten).
    func spanne(_ take: Take) -> BelegteSpanne? {
        guard let id = take.takeId else { return nil }
        return belegungen[take.drehId]?.spanne(id)
    }

    /// Wie viele Sätze der Bereich hat, zu dem der Take gehört (0 bei einem Bereich ohne Text).
    func saetzeAnzahl(_ take: Take) -> Int {
        uebersicht.bereich(take.teilId)?.saetzeAnzahl ?? knoten(take.teilId)?.saetze.count ?? 0
    }

    /// Die Sätze (ab 0), die der Take deckt (`GeltendeTakes.gedeckteSaetze`): ohne Erkennung am Bereich alle.
    func gedeckteSaetze(_ take: Take) -> [Int] {
        let n = saetzeAnzahl(take)
        var erkannt: ErkannterTake?
        if let id = take.takeId, let ek = erkanntJe[id], ek.bereichId == take.teilId, ek.ganz != nil { erkannt = ek }
        return GeltendeTakes.gedeckteSaetze(erkannt, n: n)
    }

    /// Was der Take enthält (Konzept DA 4.4): „ganz“, „Satz 1, bricht ab“, „Satz 2–3“, „Satz 2 fehlt“, „kein Satz erkannt“.
    public func inhaltText(_ take: Take) -> String {
        let n = saetzeAnzahl(take)
        let gedeckt = gedeckteSaetze(take)
        let fehlend = (0..<n).filter { !gedeckt.contains($0) }
        if fehlend.isEmpty { return "ganz" }
        if gedeckt.isEmpty { return "kein Satz erkannt" }
        let laeufe = Self.laeufe(gedeckt)
        guard laeufe.count == 1 else { return GeltendeTakes.fehltText(fehlend) ?? "ganz" }
        let text = Self.satzText(gedeckt)
        return gedeckt.first == 0 ? text + ", bricht ab" : text
    }

    /// Der Dreh, in dem ein Take liegt.
    func dreh(_ drehId: Kennung) -> DrehMitEreignissen? { drehJe[drehId] }

    // MARK: - Texte (eine Stelle)

    /// Zusammenhängende Läufe einer sortierten Liste von Sätzen (ab 0): [0, 1, 3] → [[0, 1], [3]].
    static func laeufe(_ saetze: [Int]) -> [[Int]] {
        var ergebnis: [[Int]] = []
        for s in saetze.sorted() {
            if var letzter = ergebnis.last, let ende = letzter.last, s == ende + 1 {
                letzter.append(s)
                ergebnis[ergebnis.count - 1] = letzter
            } else if let ende = ergebnis.last?.last, s == ende {
                continue
            } else {
                ergebnis.append([s])
            }
        }
        return ergebnis
    }

    /// „Satz 1“, „Satz 2–3“ (ein Lauf), „Sätze 1, 3“ (mehrere Läufe); Nummern ab 1.
    static func satzText(_ saetze: [Int]) -> String {
        let teile = laeufe(saetze)
        func lauf(_ l: [Int]) -> String {
            guard let a = l.first, let b = l.last else { return "" }
            return a == b ? String(a + 1) : String(a + 1) + "\u{2013}" + String(b + 1)
        }
        if teile.count == 1 { return "Satz " + lauf(teile[0]) }
        return "Sätze " + teile.map(lauf).joined(separator: ", ")
    }

    /// „0:52–0:57“ (Dreh-Zeit).
    static func spannenText(von: Int, bis: Int) -> String {
        DauerText.uhr(ms: von) + "\u{2013}" + DauerText.uhr(ms: bis)
    }

    // MARK: - Gliederung

    static func knotenListe(plan: Plan) -> [TakeKnoten] {
        var liste: [TakeKnoten] = []
        func eigen(_ text: String?) -> String? {
            let sauber = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return sauber.isEmpty ? nil : sauber
        }
        for (k, kapitel) in plan.abschnitte.enumerated() {
            let kapitelStelle = liste.count
            liste.append(TakeKnoten(
                ebene: .kapitel, id: kapitel.id, titel: eigen(kapitel.titel), kurzname: PlanNamen.kurzname(kapitel: k), buchstabe: nil,
                vorfahren: [], kinder: kapitel.teile.map { $0.id }, bereiche: [], saetze: [],
                kameraWunsch: PlanErbe.kamera(in: plan, stelle: ErbeStelle(kapitel: kapitel)).wert))
            var kapitelBereiche: [Kennung] = []
            for (s, szene) in kapitel.teile.enumerated() {
                let szeneKurz = PlanNamen.kurzname(kapitel: k, szene: s)
                let szeneStelle = liste.count
                let abschnitte = PlanGliederung.gueltigeAbschnitte(von: szene)
                liste.append(TakeKnoten(
                    ebene: .szene, id: szene.id, titel: eigen(szene.titel), kurzname: szeneKurz, buchstabe: nil, vorfahren: [kapitel.id],
                    kinder: abschnitte.map { $0.id }, bereiche: [], saetze: szene.text,
                    kameraWunsch: PlanErbe.kamera(in: plan, stelle: ErbeStelle(kapitel: kapitel, szene: szene)).wert))
                if abschnitte.isEmpty {
                    liste[szeneStelle].bereiche = [szene.id]
                    kapitelBereiche.append(szene.id)
                    continue
                }
                for (a, abschnitt) in abschnitte.enumerated() {
                    let b = PlanNamen.buchstabe(a)
                    let stelle = ErbeStelle(kapitel: kapitel, szene: szene, abschnitt: abschnitt)
                    liste.append(TakeKnoten(
                        ebene: .abschnitt, id: abschnitt.id, titel: eigen(abschnitt.titel),
                        kurzname: PlanNamen.kurzname(kapitel: k, szene: s, abschnitt: a), buchstabe: b,
                        vorfahren: [szene.id, kapitel.id], kinder: [], bereiche: [abschnitt.id],
                        saetze: PlanGliederung.saetze(von: szene, abschnitt: a),
                        kameraWunsch: PlanErbe.kamera(in: plan, stelle: stelle).wert))
                    liste[szeneStelle].bereiche.append(abschnitt.id)
                    kapitelBereiche.append(abschnitt.id)
                }
            }
            liste[kapitelStelle].bereiche = kapitelBereiche
        }
        return liste
    }
}

// MARK: - Was ein Tipp bewirkt (die Ereignisse)

extension TakeLage {
    /// Die Zeit für ein neues Ereignis im Dreh: jetzt (ms ab Start des Drehs), aber nie vor dem letzten Ereignis des Drehs.
    /// So gilt, was zuletzt getippt wurde, auch wenn die Uhr ungenau war.
    public func neueZeitMs(drehId: Kennung, jetzt: Zeitpunkt) -> Int {
        guard let d = drehJe[drehId] else { return 0 }
        let letztes = d.ereignisse.map { $0.zeitMs }.max() ?? 0
        return max(letztes, jetzt.millisekunden - d.dreh.start.millisekunden)
    }

    func ereignisKopf(drehId: Kennung, jetzt: Zeitpunkt) -> (regieId: Kennung, zeitMs: Int)? {
        guard let d = drehJe[drehId], let regie = TakeAbleitung.regieGeraet(d) else { return nil }
        return (regieId: regie, zeitMs: neueZeitMs(drehId: drehId, jetzt: jetzt))
    }

    /// Kreis in der Bibliothek, `[ Bester Take ]` in der Vorschau: dieser Take gilt für den Bereich. nil, wenn es den Take nicht gibt.
    public func besterTakeWaehlen(takeId: Kennung, bereichId: Kennung, jetzt: Zeitpunkt) -> Ereignis? {
        guard let t = takeJe[takeId], let k = ereignisKopf(drehId: t.drehId, jetzt: jetzt) else { return nil }
        return Ereignis.besterTake(drehId: t.drehId, regieId: k.regieId, zeitMs: k.zeitMs, takeId: takeId, bereichId: bereichId)
    }

    /// Dein Tipp auf die Bewertung: ◆ mit diesem Wert (die Empfehlung bleibt gespeichert, deine Bewertung geht vor).
    public func bewerten(takeId: Kennung, wert: AufnahmeBewertung, jetzt: Zeitpunkt) -> Ereignis? {
        guard let t = takeJe[takeId], let k = ereignisKopf(drehId: t.drehId, jetzt: jetzt) else { return nil }
        return Ereignis.takeBewertet(drehId: t.drehId, regieId: k.regieId, zeitMs: k.zeitMs,
                                     inhalt: TakeBewertet(takeId: takeId, nutzer: wert))
    }

    /// `[ Verwerfen ]`: der Take zählt nicht mehr (5 s Rückgängig und „Verworfene zeigen“ sind Sache der Oberfläche).
    public func verwerfen(takeId: Kennung, jetzt: Zeitpunkt) -> Ereignis? {
        guard let t = takeJe[takeId], let k = ereignisKopf(drehId: t.drehId, jetzt: jetzt) else { return nil }
        return Ereignis.takeVerworfen(drehId: t.drehId, regieId: k.regieId, zeitMs: k.zeitMs, takeId: takeId, verworfen: true)
    }

    /// Einen verworfenen Take zurückholen. nil, wenn er nicht verworfen ist.
    public func zurueckholen(takeId: Kennung, jetzt: Zeitpunkt) -> Ereignis? {
        for (drehId, b) in belegungen where b.verworfen.contains(where: { $0.id == takeId }) {
            guard let k = ereignisKopf(drehId: drehId, jetzt: jetzt) else { return nil }
            return Ereignis.takeVerworfen(drehId: drehId, regieId: k.regieId, zeitMs: k.zeitMs, takeId: takeId, verworfen: false)
        }
        return nil
    }

    /// Griffe ziehen: neue Grenzen in Dreh-Zeit. Die `Belegung` klemmt sie an den Nachbarn (das Ereignis trägt, was verlangt wurde).
    public func ziehen(takeId: Kennung, vonMs: Int, bisMs: Int, jetzt: Zeitpunkt) -> Ereignis? {
        guard let t = takeJe[takeId], let k = ereignisKopf(drehId: t.drehId, jetzt: jetzt) else { return nil }
        return Ereignis.takeGrenzen(drehId: t.drehId, regieId: k.regieId, zeitMs: k.zeitMs, takeId: takeId, vonMs: vonMs, bisMs: bisMs)
    }

    /// „Zurück auf erkannt“: die Grenzen, die die App gefunden hat. nil, wenn es den Take nicht gibt.
    public func zurueckAufErkannt(takeId: Kennung, jetzt: Zeitpunkt) -> Ereignis? {
        guard let erkannt = erkanntJe[takeId] else { return nil }
        return ziehen(takeId: takeId, vonMs: erkannt.vonMs, bisMs: erkannt.bisMs, jetzt: jetzt)
    }

    /// Prüf-Stück „gehört hierher“: wird ein Take dieses Bereichs. `neueTakeId` ist die feste Kennung des neuen Takes.
    public func pruefZuordnen(pruefId: Kennung, bereichId: Kennung, neueTakeId: Kennung = Kennung(), jetzt: Zeitpunkt) -> Ereignis? {
        guard let drehId = drehIdDesPruefStuecks(pruefId), let k = ereignisKopf(drehId: drehId, jetzt: jetzt) else { return nil }
        return Ereignis.pruefenGeloest(drehId: drehId, regieId: k.regieId, zeitMs: k.zeitMs, pruefId: pruefId,
                                       loesung: .gehoertZu(bereichId: bereichId, takeId: neueTakeId))
    }

    /// Prüf-Stück `[ Weg ]`: gehört zu nichts (ein Merkzeichen, kein Löschen).
    public func pruefWeg(pruefId: Kennung, jetzt: Zeitpunkt) -> Ereignis? {
        guard let drehId = drehIdDesPruefStuecks(pruefId), let k = ereignisKopf(drehId: drehId, jetzt: jetzt) else { return nil }
        return Ereignis.pruefenGeloest(drehId: drehId, regieId: k.regieId, zeitMs: k.zeitMs, pruefId: pruefId, loesung: .weg)
    }

    func drehIdDesPruefStuecks(_ pruefId: Kennung) -> Kennung? {
        belegungen.first { $0.value.spanne(pruefId)?.pruefStueck != nil }?.key
    }
}
