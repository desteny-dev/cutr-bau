import Foundation

// Erkennung laufend (Auftrag DA04, Konzept DA 3.5): Die Wörter kommen Wort für Wort, während gedreht wird.
// - Vorwärts: jedes gehörte Wort geht sofort durch denselben Abgleicher wie im Nachhinein (`Abgleicher.schritt`).
// - Neu gerechnet wird das offene Ende (seit dem festen Punkt) bei einer Sprechpause ab `pauseMs`, spätestens alle
//   `spaetestensMs` und bei jedem Tipp. Die Rechnung ist dieselbe wie danach (`Erkennung.auswerten`), nur über das offene Ende,
//   mit dem Weg aus dem Vorwärts-Abgleich und dem letzten festen Take als Umfeld (`Erkennung.Davor`).
// - Fest wird ein Take, wenn nach ihm schon ein neuer begonnen hat und sein Ende mehr als `festNachMs` zurückliegt. Der feste Punkt
//   ist das Ende des letzten festen Takes; davor ändert die laufende Rechnung nichts mehr. Der letzte Take ist immer vorläufig.
// - Bei Pause oder Stopp: `ende` rechnet die ganze Aufnahme neu (End-Durchgang). Erst dieses Ergebnis wird `takes_erkannt`.
//   Ein Take des End-Durchgangs, der zu einem festen passt, behält dessen Kennung.

/// Ein Take, wie ihn die laufende Erkennung gerade sieht.
public struct LaufenderTake: Hashable, Sendable {
    public var take: ErkannterTake
    /// Fest: ändert sich nicht mehr. Sonst vorläufig (kann sich bei der nächsten Rechnung ändern oder wegfallen).
    public var fest: Bool

    public init(take: ErkannterTake, fest: Bool) {
        self.take = take
        self.fest = fest
    }
}

/// Was die laufende Erkennung gerade weiß: alle Takes (feste und vorläufige) und Prüf-Stücke, nach Beginn sortiert.
public struct LaufenderStand: Hashable, Sendable {
    public var takes: [LaufenderTake]
    public var pruefen: [PruefStueck]
    /// Der feste Punkt in ms im Dreh: Ende des letzten festen Takes (am Anfang der Beginn der Aufnahme).
    public var festBisMs: Int

    public init(takes: [LaufenderTake], pruefen: [PruefStueck], festBisMs: Int) {
        self.takes = takes
        self.pruefen = pruefen
        self.festBisMs = festBisMs
    }
}

/// Auftrag DN: Wo die Stimme gerade ist: der Bereich und der Satz.
public struct StimmenStelle: Hashable, Sendable {
    public var bereichId: Kennung
    /// Der Satz ab 0: bei `LaufendeErkennung.stimme` im Bereich, nach `SpannenRaster.imText` im Text der Szene.
    public var satz: Int

    public init(bereichId: Kennung, satz: Int) {
        self.bereichId = bereichId
        self.satz = satz
    }
}

/// Die laufende Erkennung einer Aufnahme (ein Wert-Typ; die App hält ihn während der Aufnahme und füttert ihn).
public struct LaufendeErkennung: Sendable {
    /// Ab so langer Stille nach dem letzten Wort wird neu gerechnet (Sprechpause).
    public static let pauseMs = 700
    /// Spätestens nach so viel Zeit seit der letzten Rechnung wird neu gerechnet.
    public static let spaetestensMs = 2000
    /// Ein Take wird fest, wenn nach ihm ein neuer begonnen hat und sein Ende mehr als so lange zurückliegt.
    public static let festNachMs = 10_000
    /// Ein Take des End-Durchgangs ist derselbe wie ein fester bei gleichem Bereich und beiden Grenzen so nahe (wie die Messung).
    public static let gleichToleranzMs = Messung.takeToleranzMs

    public let bereiche: [TeilText]
    public let aufnahmeNummer: Int
    public let startMs: Int
    public let startBereichId: Kennung?
    public let art: ErkennungsArt
    public let sprache: String
    public let regeln: AbgleichRegeln

    let folge: TextFolge
    /// Alle Wörter der Aufnahme, wie sie kamen (für den End-Durchgang).
    private(set) var alleWoerter: [Wort] = []
    /// Die Wörter des offenen Endes (ab dem festen Punkt).
    private(set) var offeneWoerter: [Wort] = []
    private(set) var tipps: [ErkennungsTipp] = []
    /// Nur bei Ablesen mit Text: der Vorwärts-Abgleich.
    private(set) var vorwaerts: VorwaertsWeg?

    /// Auftrag DN: Wo die Stimme zuletzt sicher war (für den Zeiger der Timeline); nil, solange noch nichts Passendes gehört wurde, und
    /// nach „Nochmal“ und einer Pille wieder, bis Neues passt. Ein einzelnes passendes Wort zählt nicht.
    public private(set) var stimme: StimmenStelle?
    /// Der Lauf des Abgleichs beim letzten Tipp und seine Treffer: Sie zählen für die Stelle danach nicht mehr.
    private var vorTipp: (lauf: Int, treffer: Int)?
    static let stimmeWoerter = 2

    /// Der feste Punkt: Ende des letzten festen Takes.
    public private(set) var festBisMs: Int
    /// Der Bereich unter dem Zeiger am festen Punkt (Start-Bereich des offenen Endes).
    private var zeigerFest: Kennung?
    private var davor: Erkennung.Davor?
    private var festeTakes: [ErkannterTake] = []
    private var festePruef: [PruefStueck] = []
    /// Ergebnis der letzten Rechnung über das offene Ende (ohne die Takes, die inzwischen fest sind).
    private var offen: Erkennung.Auswertung?

    /// Die Zeit, bis zu der die Erkennung etwas weiß (letztes Wort, Tipp oder Uhr).
    public private(set) var jetztMs: Int
    private var letztesWortBisMs: Int?
    private var letzteRechnungMs: Int
    private var neuSeitRechnung = false
    /// Wie oft das offene Ende bisher gerechnet wurde.
    public private(set) var rechnungen = 0

    public init(bereiche: [TeilText], aufnahmeNummer: Int = 1, startMs: Int, startBereichId: Kennung? = nil,
                art: ErkennungsArt = .ablesen, sprache: String = "en", regeln: AbgleichRegeln = .standard) {
        self.bereiche = bereiche
        self.aufnahmeNummer = aufnahmeNummer
        self.startMs = startMs
        self.startBereichId = startBereichId
        self.art = art
        self.sprache = sprache
        self.regeln = regeln
        folge = TextFolge(teile: bereiche, sprache: sprache)
        if art == .ablesen && folge.anzahl > 0 { vorwaerts = VorwaertsWeg(folge: folge, regeln: regeln) }
        festBisMs = startMs
        zeigerFest = startBereichId
        jetztMs = startMs
        letzteRechnungMs = startMs
    }

    /// Wie `init`, mit Bereichen, Aufnahme (Nummer, Beginn), Start-Bereich, Art und Sprache aus einem Eingang
    /// (Wörter, Tipps und Ende des Eingangs zählen nicht).
    public init(_ e: ErkennungsEingang, regeln: AbgleichRegeln = .standard) {
        self.init(bereiche: e.bereiche, aufnahmeNummer: e.aufnahme.nummer, startMs: e.aufnahme.startMs,
                  startBereichId: e.startBereichId, art: e.art, sprache: e.sprache, regeln: regeln)
    }

    // MARK: - Eingaben

    /// Ein neu gehörtes Wort (in der Reihenfolge der Zeit). Liegt davor eine Sprechpause, wird zuerst neu gerechnet.
    public mutating func wort(_ w: Wort) {
        guard w.vonMs >= startMs else { return }
        if neuSeitRechnung, let bis = letztesWortBisMs, w.vonMs - bis >= Self.pauseMs { rechnen(w.vonMs) }
        alleWoerter.append(w)
        letztesWortBisMs = max(letztesWortBisMs ?? w.bisMs, w.bisMs)
        jetztMs = max(jetztMs, w.bisMs)
        // Ein Wort vor dem festen Punkt (zu spät gekommen) zählt erst im End-Durchgang.
        guard w.vonMs >= festBisMs else { return }
        offeneWoerter.append(w)
        let gehoert = folge.gehoert(w)   // erst lesen, dann ändern (Swift 6.2 am Mac verlangt exklusiven Zugriff)
        vorwaerts?.hinzu(gehoert)
        stimmeNachfuehren()
        neuSeitRechnung = true
        if jetztMs - letzteRechnungMs >= Self.spaetestensMs { rechnen(jetztMs) }
    }

    /// Ein Tipp (Ereignis `grenze`): sofort neu rechnen.
    public mutating func tipp(_ t: ErkennungsTipp) {
        guard t.zeitMs > startMs else { return }
        tipps.append(t)
        jetztMs = max(jetztMs, t.zeitMs)
        if t.grenze.tipp != .weiter {
            stimme = nil
            vorTipp = vorwaerts.map { weg in
                let spur = weg.abgleicher.spuren[weg.abgleicher.bester]
                return (lauf: spur.lauf, treffer: spur.treffer)
            }
        }
        rechnen(jetztMs)
    }

    /// Die Stelle aus dem besten Weg des Abgleichs. Nach einem Sprung im Text gilt sie erst, wenn er wie ein Neustart sicher ist.
    private mutating func stimmeNachfuehren() {
        guard let abgleicher = vorwaerts?.abgleicher, abgleicher.bester > 0 else { return }
        let spur = abgleicher.spuren[abgleicher.bester]
        var treffer = spur.treffer
        if let vorTipp, vorTipp.lauf == spur.lauf { treffer -= vorTipp.treffer }
        if spur.gesprungen {
            guard spur.treffer >= regeln.neustartWoerter, spur.fruehFehler <= regeln.neustartFehler else { return }
        }
        guard treffer >= Self.stimmeWoerter, let stelle = folge.stelle(zustand: abgleicher.bester) else { return }
        stimme = StimmenStelle(bereichId: stelle.teilId, satz: stelle.satz)
    }

    /// Die Uhr (z. B. alle 100 ms): rechnet bei einer Sprechpause nach neuen Wörtern und spätestens alle `spaetestensMs`.
    public mutating func uhr(_ zeitMs: Int) {
        jetztMs = max(jetztMs, zeitMs)
        let pause = neuSeitRechnung && jetztMs - (letztesWortBisMs ?? jetztMs) >= Self.pauseMs
        if pause || jetztMs - letzteRechnungMs >= Self.spaetestensMs { rechnen(jetztMs) }
    }

    // MARK: - Stand

    /// Feste und vorläufige Takes und die Prüf-Stücke, nach Beginn sortiert.
    public var stand: LaufenderStand {
        var takes = festeTakes.map { LaufenderTake(take: $0, fest: true) }
        takes += (offen?.ergebnis.takes ?? []).map { LaufenderTake(take: $0, fest: false) }
        takes.sort { $0.take.vonMs < $1.take.vonMs }
        var pruefen = festePruef + (offen?.ergebnis.pruefen ?? [])
        pruefen.sort { $0.vonMs < $1.vonMs }
        return LaufenderStand(takes: takes, pruefen: pruefen, festBisMs: festBisMs)
    }

    // MARK: - End-Durchgang

    /// Der End-Durchgang bei Pause oder Stopp: die ganze Aufnahme bis `endeMs` mit den endgültigen Wörtern (nil = die gehörten),
    /// genau wie die Erkennung danach. Ein Take, der zu einem festen passt, behält dessen Kennung.
    public func ende(woerter endgueltig: [Wort]? = nil, endeMs: Int) -> TakesErkannt {
        let e = ErkennungsEingang(bereiche: bereiche, woerter: endgueltig ?? alleWoerter,
                                  aufnahme: BelegungAufnahme(nummer: aufnahmeNummer, startMs: startMs, endeMs: endeMs),
                                  tipps: tipps, startBereichId: startBereichId, art: art, sprache: sprache)
        var ergebnis = Erkennung.auswerten(e, regeln: regeln, folge: folge).ergebnis
        var frei = festeTakes
        for i in ergebnis.takes.indices {
            guard let k = frei.firstIndex(where: { Self.gleich($0, ergebnis.takes[i]) }) else { continue }
            ergebnis.takes[i].takeId = frei[k].takeId
            frei.remove(at: k)
        }
        return ergebnis
    }

    /// Was der End-Durchgang anders zuordnet als die laufende Rechnung: jeder feste Take ohne passenden Take im Ende, und jeder Take
    /// des Endes, der in die feste Zeit reicht, ohne zu einem festen zu passen. Leer = nichts Festes hat sich geändert.
    public func abweichungen(zu ende: TakesErkannt) -> [String] {
        var ergebnis: [String] = []
        var frei = ende.takes
        func text(_ t: ErkannterTake) -> String {
            let nummer = bereiche.first { $0.teilId == t.bereichId }?.nummer ?? 0
            return "Bereich \(nummer) \(t.vonMs)–\(t.bisMs)"
        }
        for f in festeTakes {
            if let k = frei.firstIndex(where: { Self.gleich(f, $0) }) {
                frei.remove(at: k)
            } else {
                ergebnis.append("fester Take fehlt im Ende: " + text(f))
            }
        }
        for t in frei where t.vonMs + Self.gleichToleranzMs < festBisMs {
            ergebnis.append("im Ende neu in fester Zeit: " + text(t))
        }
        return ergebnis
    }

    /// Gleicher Bereich, beide Grenzen höchstens `gleichToleranzMs` auseinander.
    static func gleich(_ a: ErkannterTake, _ b: ErkannterTake) -> Bool {
        a.bereichId == b.bereichId && abs(a.vonMs - b.vonMs) <= gleichToleranzMs && abs(a.bisMs - b.bisMs) <= gleichToleranzMs
    }

    // MARK: - intern: Rechnen und Festlegen

    /// Das offene Ende neu rechnen (wie danach, ab dem festen Punkt) und festlegen, was fest geworden ist.
    private mutating func rechnen(_ jetzt: Int) {
        rechnungen += 1
        letzteRechnungMs = jetzt
        neuSeitRechnung = false
        let ende = max(jetzt, letztesWortBisMs ?? jetzt, festBisMs + 1)
        let e = ErkennungsEingang(bereiche: bereiche, woerter: offeneWoerter,
                                  aufnahme: BelegungAufnahme(nummer: aufnahmeNummer, startMs: festBisMs, endeMs: ende),
                                  tipps: tipps.filter { $0.zeitMs > festBisMs }, startBereichId: zeigerFest, art: art,
                                  sprache: sprache)
        offen = Erkennung.auswerten(e, regeln: regeln, folge: folge, weg: vorwaerts?.weg(), davor: davor)
        festlegen(jetzt)
    }

    /// Fest wird jeder Take, nach dem ein neuer begonnen hat und dessen Ende mehr als `festNachMs` zurückliegt (also immer die ersten
    /// Takes des offenen Endes). Der feste Punkt rückt an das Ende des letzten festen Takes; Prüf-Stücke davor bleiben, wie sie sind.
    private mutating func festlegen(_ jetzt: Int) {
        guard var a = offen else { return }
        let takes = a.ergebnis.takes.sorted { $0.vonMs < $1.vonMs }
        var anzahl = 0
        for i in takes.indices where i + 1 < takes.count && jetzt - takes[i].bisMs > Self.festNachMs { anzahl = i + 1 }
        guard anzahl > 0 else { return }
        let letzter = takes[anzahl - 1]
        let punkt = letzter.bisMs
        // Ohne Bereich unter dem Zeiger (nach „Fertig“) lässt sich das offene Ende nicht ab hier rechnen: nichts festlegen.
        let zeigerHier = zeiger(bei: punkt)
        guard zeigerHier != nil || bereiche.isEmpty else { return }

        festeTakes += takes[0..<anzahl]
        festePruef += a.ergebnis.pruefen.filter { $0.bisMs <= punkt }
        a.ergebnis.takes = Array(takes[anzahl...])
        a.ergebnis.pruefen.removeAll { $0.bisMs <= punkt }
        offen = a

        // Der letzte feste Take rechnet als Umfeld weiter mit (mit seinem Lauf, wenn er aus der Stimme kam).
        var lauf: Erkennung.Lauf?
        if letzter.herkunftWirksam == .stimme {
            lauf = a.laeufe.last { l in
                folge.teile[l.bereich].teilId == letzter.bereichId && l.ersteMs >= letzter.vonMs && l.letzteMs <= letzter.bisMs
            }
        }
        let stueck = Erkennung.Stueck(inhalt: .take(letzter), ersteMs: lauf?.ersteMs ?? letzter.vonMs,
                                      letzteMs: lauf?.letzteMs ?? letzter.bisMs, vonMs: letzter.vonMs, bisMs: letzter.bisMs,
                                      fest: true, kontext: true)
        davor = Erkennung.Davor(stueck: stueck, lauf: lauf)
        festBisMs = punkt
        zeigerFest = zeigerHier

        var weg = 0
        while weg < offeneWoerter.count && offeneWoerter[weg].vonMs < punkt { weg += 1 }
        offeneWoerter.removeFirst(weg)
        vorwaerts?.abschneiden(woerter: weg)
    }

    /// Der Bereich unter dem Zeiger zur Zeit `punkt` (nach einem Tipp genau dort: der neue), nach den Regeln der Erkennung danach.
    private func zeiger(bei punkt: Int) -> Kennung? {
        let e = ErkennungsEingang(bereiche: bereiche, woerter: [],
                                  aufnahme: BelegungAufnahme(nummer: aufnahmeNummer, startMs: startMs,
                                                             endeMs: max(jetztMs, punkt) + 1),
                                  tipps: tipps, startBereichId: startBereichId, art: art, sprache: sprache)
        // „Nochmal“ schneidet wie in `Erkennung.auswerten`: ohne Erkennung und bei Ablesen mit Text (Bereiche ohne Text), sonst nicht.
        let schneidet = art == .ohneErkennung || (art == .ablesen && folge.anzahl > 0)
        return Erkennung.zeigerStuecke(e, nochmalSchneidet: schneidet).last { $0.vonMs <= punkt }?.bereichId
    }
}

// MARK: - Nachspielen

extension LaufendeErkennung {
    /// Eine Eingabe in der Reihenfolge, wie sie während der Aufnahme kommt.
    enum Eingabe: Hashable, Sendable {
        case wort(Wort)
        case tipp(ErkennungsTipp)
        case uhr(Int)
    }

    mutating func anwenden(_ x: Eingabe) {
        switch x {
        case .wort(let w): wort(w)
        case .tipp(let t): tipp(t)
        case .uhr(let z): uhr(z)
        }
    }

    /// Eine fertige Aufnahme als Folge von Eingaben: jedes Wort zu seinem Ende (nicht früher als das vorige), die Tipps zu ihrer Zeit,
    /// die Uhr alle `taktMs` vom Beginn bis zum Ende. Bei gleicher Zeit zuerst das Wort, dann der Tipp, dann die Uhr.
    static func eingaben(_ e: ErkennungsEingang, taktMs: Int = 100) -> [Eingabe] {
        var liste: [(zeit: Int, rang: Int, x: Eingabe)] = []
        var zeit = e.aufnahme.startMs
        for w in e.woerter.sorted(by: { $0.vonMs < $1.vonMs }) {
            zeit = max(zeit, w.bisMs)
            liste.append((zeit, 0, .wort(w)))
        }
        for t in e.tipps { liste.append((t.zeitMs, 1, .tipp(t))) }
        for z in stride(from: e.aufnahme.startMs, through: e.aufnahme.endeMs, by: max(1, taktMs)) {
            liste.append((z, 2, .uhr(z)))
        }
        // stabil: nach Zeit, dann Rang, dann Stelle in der Liste
        let sortiert = liste.enumerated().sorted { a, b in
            if a.element.zeit != b.element.zeit { return a.element.zeit < b.element.zeit }
            if a.element.rang != b.element.rang { return a.element.rang < b.element.rang }
            return a.offset < b.offset
        }
        return sortiert.map { $0.element.x }
    }
}

// MARK: - Vorwärts-Abgleich mit Rückweg

/// Der Abgleich vorwärts, Wort für Wort, mit dem Rückweg über das offene Ende. Dieselbe Speicherregel wie `Nachhinein`: höchstens
/// `Nachhinein.zeilenHalbeGrenze` Zeilen der Rückweg-Tabelle; ältere Zeilen fallen weg und werden beim Zurückgehen ab dem zuletzt
/// gemerkten Abgleicher (alle so viele Marken einer) neu gerechnet.
struct VorwaertsWeg: Sendable {
    typealias Zeile = (herkunft: [Int32], art: [SchrittArt])

    private(set) var abgleicher: Abgleicher
    /// Die gehörten Marken ab der ältesten gemerkten Stelle (`sicherungen[0]`).
    private var gehoert: [GehoerteMarke] = []
    private var zeilen: [Zeile?] = []
    /// Ab hier sind Zeilen da (davor weggefallen).
    private var ersteMitZeile = 0
    /// Die erste Marke des offenen Endes.
    private(set) var anfang = 0
    /// Marken je Wort des offenen Endes (zum Abschneiden ganzer Wörter).
    private var markenJeWort: [Int] = []
    /// Gemerkte Abgleicher vor der Marke `nr`; der erste liegt immer bei 0.
    private var sicherungen: [(nr: Int, abgleicher: Abgleicher)]
    /// Höchstens so viele Zeilen und so viele Marken zwischen zwei Sicherungen.
    let hoechstensZeilen: Int

    init(folge: TextFolge, regeln: AbgleichRegeln) {
        abgleicher = Abgleicher(folge: folge, regeln: regeln)
        sicherungen = [(0, abgleicher)]
        hoechstensZeilen = regeln.wegGrenzeBytes.map {
            Nachhinein.zeilenHalbeGrenze(zustaende: folge.anzahl + 1, grenzeBytes: $0)
        } ?? Int.max
    }

    /// Wie viele Zeilen gerade im Speicher sind (für Tests).
    var zeilenImSpeicher: Int { zeilen.count - ersteMitZeile }

    /// Die Marken eines Worts vorwärts rechnen.
    mutating func hinzu(_ marken: [GehoerteMarke]) {
        markenJeWort.append(marken.count)
        for h in marken {
            if let s = sicherungen.last, gehoert.count - s.nr >= hoechstensZeilen {
                sicherungen.append((gehoert.count, abgleicher))
            }
            let r = abgleicher.schritt(h)
            gehoert.append(h)
            zeilen.append(r)
            while zeilen.count - ersteMitZeile > hoechstensZeilen {
                zeilen[ersteMitZeile] = nil
                ersteMitZeile += 1
            }
        }
    }

    /// Der beste Weg durch die Marken des offenen Endes, vom jetzt besten Zustand zurück (wie `Nachhinein.weg`).
    func weg() -> [WegSchritt] {
        var schritte: [WegSchritt] = []
        schritte.reserveCapacity(gehoert.count - anfang)
        var s = abgleicher.bester
        var j = gehoert.count - 1
        while j >= anfang {
            if let z = zeilen[j] {
                let von = Int(z.herkunft[s])
                schritte.append(WegSchritt(gehoert: gehoert[j], zustand: s, von: von, art: z.art[s]))
                s = von
                j -= 1
                continue
            }
            // Zeilen weggefallen: ab der letzten Sicherung davor neu rechnen.
            guard let k = sicherungen.lastIndex(where: { $0.nr <= j }) else { break }
            var b = sicherungen[k].abgleicher
            let von0 = sicherungen[k].nr
            var neu: [Zeile] = []
            neu.reserveCapacity(j - von0 + 1)
            for i in von0...j { neu.append(b.schritt(gehoert[i])) }
            var i = j
            while i >= max(von0, anfang) {
                let z = neu[i - von0]
                let von = Int(z.herkunft[s])
                schritte.append(WegSchritt(gehoert: gehoert[i], zustand: s, von: von, art: z.art[s]))
                s = von
                i -= 1
            }
            j = von0 - 1
        }
        return schritte.reversed()
    }

    /// Die ersten `anzahl` Wörter des offenen Endes sind fest: Sie gehören nicht mehr zum Rückweg. Was vor der letzten Sicherung
    /// davor liegt, fällt aus dem Speicher.
    mutating func abschneiden(woerter anzahl: Int) {
        let n = min(anzahl, markenJeWort.count)
        guard n > 0 else { return }
        anfang += markenJeWort.prefix(n).reduce(0, +)
        markenJeWort.removeFirst(n)
        // Zeilen vor dem offenen Ende braucht der Rückweg nicht mehr.
        while ersteMitZeile < min(anfang, zeilen.count) {
            zeilen[ersteMitZeile] = nil
            ersteMitZeile += 1
        }
        guard let k = sicherungen.lastIndex(where: { $0.nr <= anfang }), sicherungen[k].nr > 0 else { return }
        let weg = sicherungen[k].nr
        gehoert.removeFirst(weg)
        zeilen.removeFirst(weg)
        sicherungen = sicherungen[k...].map { (nr: $0.nr - weg, abgleicher: $0.abgleicher) }
        anfang -= weg
        ersteMitZeile -= weg
    }
}
