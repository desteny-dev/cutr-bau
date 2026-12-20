import Foundation

// Auftrag VS12: Claude sieht den Dreh. Die gehörten Wörter eines Takes (nur Text mit Zeiten) gehen als Ereignis `take_woerter`
// an den Server, sobald der Take steht. Claudes Empfehlung kommt als `take_bewertet` mit Quelle `ki` zurück.
// Beides sind gewöhnliche Ereignisse im Dreh: sie laufen über denselben Weg wie alle anderen (anhängen, später senden).

extension DatenSchluessel {
    /// Die gehörten Wörter eines Takes (take_woerter).
    public static let woerter = "woerter"
    /// Ein gehörtes Wort (Eintrag in `woerter`).
    public static let wort = "wort"
}

/// Inhalt von `take_woerter`: die Wörter, die im Take zu hören waren, mit Zeiten in Dreh-Zeit (wie `von_ms` und `bis_ms` des Takes).
/// Ein neueres Ereignis zum selben Take ersetzt das ältere.
public struct TakeWoerterInhalt: Hashable, Sendable {
    /// So viele Wörter nimmt das Daten-Format je Take (Schema `ereignis.schema.json`).
    public static let hoechstWoerter = 3000
    /// So lang darf ein Wort sein.
    public static let hoechstWortLaenge = 80

    public var takeId: Kennung
    public var bereichId: Kennung
    public var vonMs: Int
    public var bisMs: Int
    public var woerter: [Wort]

    public init(takeId: Kennung, bereichId: Kennung, vonMs: Int, bisMs: Int, woerter: [Wort]) {
        self.takeId = takeId
        self.bereichId = bereichId
        self.vonMs = vonMs
        self.bisMs = bisMs
        self.woerter = woerter
    }

    var daten: [String: JSONWert] {
        let liste: [JSONWert] = woerter.map {
            .objekt([DatenSchluessel.wort: .text($0.wort),
                     DatenSchluessel.vonMs: .ganzzahl($0.vonMs),
                     DatenSchluessel.bisMs: .ganzzahl($0.bisMs)])
        }
        return [DatenSchluessel.takeId: .text(takeId.text),
                DatenSchluessel.bereichId: .text(bereichId.text),
                DatenSchluessel.vonMs: .ganzzahl(vonMs),
                DatenSchluessel.bisMs: .ganzzahl(bisMs),
                DatenSchluessel.woerter: .liste(liste)]
    }

    init?(daten d: [String: JSONWert]) {
        guard let take = d[DatenSchluessel.takeId]?.kennung,
              let bereich = d[DatenSchluessel.bereichId]?.kennung,
              let von = d[DatenSchluessel.vonMs]?.msWert,
              let bis = d[DatenSchluessel.bisMs]?.msWert,
              let roh = d[DatenSchluessel.woerter]?.listenWert
        else { return nil }
        let liste = roh.compactMap { Self.wort(json: $0) }
        guard liste.count == roh.count else { return nil }
        self.init(takeId: take, bereichId: bereich, vonMs: von, bisMs: bis, woerter: liste)
    }

    /// Ein Wort aus seiner JSON-Form; nil bei fehlenden oder fremden Feldern.
    static func wort(json: JSONWert) -> Wort? {
        guard case .objekt(let o) = json, o.count == 3,
              let text = o[DatenSchluessel.wort]?.textWert, !text.isEmpty,
              let von = o[DatenSchluessel.vonMs]?.msWert,
              let bis = o[DatenSchluessel.bisMs]?.msWert
        else { return nil }
        return Wort(wort: text, vonMs: von, bisMs: bis)
    }
}

extension MaengelListe {
    /// `take_woerter`: Take, Bereich, Spanne und die Wörter (jedes mit Text und beiden Zeiten, sonst nichts).
    mutating func takeWoerterMaengel(_ d: [String: JSONWert]) {
        kennungFeld(d, DatenSchluessel.takeId, "daten", "Der Take")
        kennungFeld(d, DatenSchluessel.bereichId, "daten", "Der Bereich")
        msFeld(d, DatenSchluessel.vonMs, "daten", "Der Beginn")
        msFeld(d, DatenSchluessel.bisMs, "daten", "Das Ende")
        if let liste = d[DatenSchluessel.woerter]?.listenWert {
            wenn(liste.count > TakeWoerterInhalt.hoechstWoerter, "daten/woerter",
                 "Es sind höchstens \(TakeWoerterInhalt.hoechstWoerter) Wörter je Take.")
            for (i, roh) in liste.enumerated() {
                let wort = TakeWoerterInhalt.wort(json: roh)
                wenn(wort == nil || (wort?.wort.count ?? 0) > TakeWoerterInhalt.hoechstWortLaenge, "daten/woerter/\(i)",
                     "Ein Wort braucht Text (höchstens \(TakeWoerterInhalt.hoechstWortLaenge) Zeichen), Beginn und Ende, sonst nichts.")
            }
        } else {
            wenn(true, "daten/woerter", "Es fehlt die Liste der Wörter.")
        }
        fremdeSchluessel(d, erlaubt: [DatenSchluessel.takeId, DatenSchluessel.bereichId, DatenSchluessel.vonMs,
                                      DatenSchluessel.bisMs, DatenSchluessel.woerter], pfad: "daten")
    }
}

extension Ereignis {
    public static func takeWoerter(id: Kennung = Kennung(), drehId: Kennung, regieId: Kennung, zeitMs: Int,
                                   inhalt: TakeWoerterInhalt) -> Ereignis {
        Ereignis(id: id, drehId: drehId, geraetId: regieId, zeitMs: zeitMs, art: .takeWoerter, daten: inhalt.daten)
    }
}

/// Welche `take_woerter` ein Dreh noch schuldet: je Take, der steht und dessen Clip sein Transkript hat, ein Ereignis, wenn der
/// Server (die gespeicherten Ereignisse) noch nicht genau diese Wörter hat. Rechnet nur; senden und speichern tut die App.
public enum TakeWoerterAbleitung {
    /// - Parameters:
    ///   - dreh: der Dreh mit allen seinen Ereignissen (auch den schon gesendeten `take_woerter`).
    ///   - clips: die Clips des Drehs (Regie und Kameras; gebraucht wird der Clip der Regie je Aufnahme).
    ///   - transkripte: die Transkripte der Clips (`Transkript.clipId`).
    ///   - jetzt: die Uhrzeit für das neue Ereignis; es liegt nie vor dem letzten Ereignis des Drehs.
    /// - Returns: die neuen Ereignisse, leer wenn nichts zu senden ist, der Dreh nicht dynamisch ist oder keine Regie hat.
    public static func neue(dreh: DrehMitEreignissen, clips: [Clip], transkripte: [Transkript], uhren: DrehUhren? = nil,
                            jetzt: Zeitpunkt) -> [Ereignis] {
        guard dreh.dreh.art == .dynamisch, let regie = TakeAbleitung.regieGeraet(dreh) else { return [] }
        let zeit = DrehZeit(dreh: dreh, clips: clips, uhren: uhren)
        let belegung = Belegung.aus(dreh)
        let bisher = zuletzt(dreh.ereignisse)
        let letztes = dreh.ereignisse.map { $0.zeitMs }.max() ?? 0
        let zeitMs = max(letztes, jetzt.millisekunden - dreh.dreh.start.millisekunden)
        var neue: [Ereignis] = []
        for s in belegung.takes {
            guard let take = s.take, let clip = zeit.regieClip(nummer: s.clip),
                  let transkript = transkripte.first(where: { $0.clipId == clip.id })
            else { continue }
            let start = clip.startDrehMs ?? belegung.aufnahmen.first { $0.nummer == s.clip }?.startMs ?? 0
            let inhalt = TakeWoerterInhalt(takeId: take.takeId, bereichId: take.bereichId, vonMs: s.vonMs, bisMs: s.bisMs,
                                     woerter: woerterImTake(transkript.woerter, start: start, vonMs: s.vonMs, bisMs: s.bisMs))
            if bisher[take.takeId] == inhalt { continue }
            neue.append(Ereignis.takeWoerter(drehId: dreh.dreh.id, regieId: regie, zeitMs: zeitMs, inhalt: inhalt))
        }
        return neue
    }

    /// Die Wörter, deren Mitte im Take liegt (wie in der Take-Vorschau), in Dreh-Zeit, nach Beginn; leere Wörter fallen weg,
    /// zu lange werden gekürzt, mehr als `hoechstWoerter` werden abgeschnitten.
    static func woerterImTake(_ woerter: [Wort], start: Int, vonMs: Int, bisMs: Int) -> [Wort] {
        var liste: [Wort] = []
        for w in woerter {
            let text = String(w.wort.trimmingCharacters(in: .whitespacesAndNewlines).prefix(TakeWoerterInhalt.hoechstWortLaenge))
            guard !text.isEmpty else { continue }
            let von = max(0, start + w.vonMs)
            let bis = max(von, start + w.bisMs)
            let mitte = (von + bis) / 2
            guard mitte >= vonMs, mitte < bisMs else { continue }
            liste.append(Wort(wort: text, vonMs: von, bisMs: bis))
        }
        liste.sort { $0.vonMs < $1.vonMs }
        return Array(liste.prefix(TakeWoerterInhalt.hoechstWoerter))
    }

    /// Je Take der zuletzt gespeicherte Inhalt von `take_woerter` (nach Zeit, bei gleicher Zeit nach Reihenfolge).
    static func zuletzt(_ ereignisse: [Ereignis]) -> [Kennung: TakeWoerterInhalt] {
        var je: [Kennung: TakeWoerterInhalt] = [:]
        for e in TakeAbleitung.nachZeit(ereignisse) where e.art == .takeWoerter {
            if case .takeWoerter(let w)? = e.dynamisch { je[w.takeId] = w }
        }
        return je
    }
}

/// Eine Empfehlung von Claude zu einem Take, wie der Server sie der App gibt (nur Take und Wert; der Grund bleibt beim Server).
public struct ClaudeEmpfehlung: Hashable, Sendable {
    public var takeId: Kennung
    public var wert: AufnahmeBewertung

    public init(takeId: Kennung, wert: AufnahmeBewertung) {
        self.takeId = takeId
        self.wert = wert
    }
}

/// Macht aus Claudes Empfehlungen Ereignisse `take_bewertet` mit Quelle `ki`. Die Bewertung des Nutzers rührt das nie an:
/// die Empfehlung ist ein eigenes Feld, und die Bewertung des Nutzers geht vor (`TakeBewertungen`).
public enum ClaudeEmpfehlungen {
    /// - Returns: je Take, dessen Empfehlung von Claude sich gegenüber der zuletzt gespeicherten geändert hat (oder neu ist), ein
    ///   Ereignis. Takes, die der Dreh nicht kennt (auch verworfene zählen als bekannt), und Drehs ohne Regie ergeben nichts.
    public static func ereignisse(_ liste: [ClaudeEmpfehlung], dreh: DrehMitEreignissen, jetzt: Zeitpunkt) -> [Ereignis] {
        guard dreh.dreh.art == .dynamisch, let regie = TakeAbleitung.regieGeraet(dreh) else { return [] }
        let belegung = Belegung.aus(dreh)
        var bekannt: Set<Kennung> = []
        for s in belegung.takes + belegung.verworfen { if let t = s.take { bekannt.insert(t.takeId) } }
        var gespeichert: [Kennung: AufnahmeBewertung] = [:]
        for e in TakeAbleitung.nachZeit(dreh.ereignisse) {
            if case .takeBewertet(let b)? = e.dynamisch, let emp = b.empfehlung, emp.quelle == .ki { gespeichert[b.takeId] = emp.wert }
        }
        let letztes = dreh.ereignisse.map { $0.zeitMs }.max() ?? 0
        let zeitMs = max(letztes, jetzt.millisekunden - dreh.dreh.start.millisekunden)
        var neue: [Ereignis] = []
        var schon: Set<Kennung> = []
        for e in liste where bekannt.contains(e.takeId) && gespeichert[e.takeId] != e.wert && !schon.contains(e.takeId) {
            schon.insert(e.takeId)
            neue.append(Ereignis.takeBewertet(drehId: dreh.dreh.id, regieId: regie, zeitMs: zeitMs,
                                              inhalt: TakeBewertet(takeId: e.takeId,
                                                                   empfehlung: TakeEmpfehlung(wert: e.wert, quelle: .ki))))
        }
        return neue
    }
}
