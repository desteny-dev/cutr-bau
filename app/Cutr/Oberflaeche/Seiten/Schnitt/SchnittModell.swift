import Foundation
import DrehKern

// Auftrag D11 (Design): das Modell der Schnitt-Seite als PLATZHALTER. Der Auftrag verbietet Änderungen am Kern; darum stehen die
// Beispiel-Rechnung (Länge des Films, Lage der Stücke, Kamera-Wechsel, Auslassungen) und die Texte hier in der App. SC1 baut die
// echte Rechnung im Kern (`SchnittDokument`, Korrekturen `auslassen` und Übergang) und ersetzt dieses Modell; SC2 verbindet die
// Seite damit. Bis dahin wird nichts gespeichert: Jede Änderung wirkt nur auf der offenen Seite (und ist 5 s rückgängig).
// Was gezeigt wird, folgt Konzept DA 4.12: Der Film ist immer gerechnet = geltende Takes + Kamera-Spur − Auslassungen.

/// Wie ein Stück beginnt (DA 4.12, `[ Übergang ]`): harter Schnitt (Vorgabe) oder Blende. Mehr Arten später.
enum SchnittUebergang: String, CaseIterable, Identifiable, Hashable {
    case schnitt
    case blende

    var id: String { rawValue }

    var wort: String {
        switch self {
        case .schnitt: return "Harter Schnitt"
        case .blende: return "Blende"
        }
    }
}

/// Woher eine Auslassung kommt (DA 2.11): gerechnet (Stille) oder von Hand („Stelle raus“). Die Vorschläge einer KI kommen später.
enum AuslassungQuelle: Hashable {
    case stille
    case hand
}

/// Eine Spanne in einem Take, die der Film überspringt (Zeiten im Take, ms ab seinem Anfang). Nichts wird gelöscht.
struct SchnittAuslassung: Identifiable, Hashable {
    let id: Int
    let stueckId: Int
    let takeNummer: Int
    let vonMs: Int
    let bisMs: Int
    let quelle: AuslassungQuelle
    /// false = abgelehnt: Die Spanne bleibt im Film (holt auch eine gerechnete Stille zurück).
    var gilt: Bool

    var dauerMs: Int { bisMs - vonMs }
}

/// Ein Take eines Bereichs mit seinen zwei getrennten Bewertungen (DA 4.11): ◇ Empfehlung, ◆ deine Bewertung.
struct SchnittTake: Identifiable, Hashable {
    let nummer: Int
    let dauerMs: Int
    /// Was darin gesagt wird (die ersten Wörter).
    let inhalt: String
    let empfehlung: AufnahmeBewertung?
    var deine: AufnahmeBewertung?

    var id: Int { nummer }
    var titel: String { SchnittText.take(nummer) }

    /// Beide Bewertungen, getrennt, als Kern-Werte (Zeichen und Wörter kommen aus dem Kern, `TakeBewertung`).
    var bewertungen: [TakeBewertung] {
        var alle: [TakeBewertung] = []
        if let empfehlung { alle.append(TakeBewertung(wert: empfehlung, vomNutzer: false)) }
        if let deine { alle.append(TakeBewertung(wert: deine, vomNutzer: true)) }
        return alle
    }

    /// „◇ gut   ◆ teils gut“ für die Zeile; nil = noch keine Bewertung.
    var bewertungKurz: String? {
        let alle = bewertungen
        return alle.isEmpty ? nil : alle.map { $0.kurzText }.joined(separator: "   ")
    }

    /// Das Zeichen, das im Streifen am Stück steht: ◆, sobald du bewertet hast (deine geht vor), sonst ◇.
    var zeichen: String? { bewertungen.last?.zeichen }
}

/// Ab dieser Stelle im Take ist diese Kamera zu sehen (der erste Wechsel eines Stücks steht immer bei 0).
struct KameraWechsel: Hashable {
    let abMs: Int
    var kamera: KameraBuchstabe
}

/// Ein Kapitel des Plans (für die Reihe „Kapitel“): Name und Ton der Kapitel-Farbe.
struct SchnittKapitel: Hashable {
    let nummer: Int
    let name: String
    let ton: Int

    var titel: String { String(nummer) + " " + name }
}

/// Ein Stück des Films: ein Bereich des Plans mit seinem geltenden Take.
struct SchnittStueck: Identifiable, Hashable {
    let id: Int
    /// „1.1 b“ (Kapitel.Szene Abschnitt).
    let name: String
    /// Name der Szene, „Begrüßung“.
    let szene: String
    /// Stelle in `SchnittModell.kapitel`.
    let kapitel: Int
    var takes: [SchnittTake]
    var takeNummer: Int
    /// Länge, wenn es keine Takes zur Wahl gibt (Film aus dem Rohschnitt ohne Take-Angaben).
    let rohMs: Int
    /// Welche Kameras das Stück haben (die erste ist die Regie).
    let kameras: [KameraBuchstabe]
    var wechsel: [KameraWechsel]
    /// Kanten: so viel ist vorne und hinten vom Take abgeschnitten (ms).
    var vorneMs: Int = 0
    var hintenMs: Int = 0
    var uebergang: SchnittUebergang = .schnitt
    /// Die Aufnahme liegt nicht auf diesem iPhone (blasses Feld, im Bild „Aufnahme fehlt“).
    var fehlt: Bool = false

    var take: SchnittTake? { takes.first { $0.nummer == takeNummer } }
    var vollMs: Int { take?.dauerMs ?? rohMs }
    /// Erstes und letztes ms des Takes, das im Film liegt.
    var anfangImTake: Int { vorneMs }
    var endeImTake: Int { max(vorneMs, vollMs - hintenMs) }
}

/// Wo ein Stück im Film liegt (ms im Film).
struct StueckLage: Hashable {
    let stueckId: Int
    let vonMs: Int
    let bisMs: Int
}

/// Ein Stück der Kamera-Reihe (ms im Film).
struct SchnittKameraLage: Hashable {
    let stueckId: Int
    let vonMs: Int
    let bisMs: Int
    let kamera: KameraBuchstabe
    /// true = hier beginnt ein Wechsel mitten im Stück (Strich).
    let mitten: Bool
}

/// Ein Kapitel in der Reihe (ms im Film).
struct KapitelLage: Hashable {
    let kapitel: SchnittKapitel
    let vonMs: Int
    let bisMs: Int
    let erstesStueck: Int
}

/// Eine herausgenommene Stelle im Streifen: steht als dünner Strich an ihrer Stelle im Film.
struct AuslassungLage: Hashable, Identifiable {
    let auslassung: SchnittAuslassung
    let filmMs: Int

    var id: Int { auslassung.id }
}

/// Das ganze Modell der Seite (Platzhalter für SC1).
struct SchnittModell: Hashable {
    var kapitel: [SchnittKapitel]
    var stuecke: [SchnittStueck]
    var auslassungen: [SchnittAuslassung]
    /// Stille überspringen (DA 3.4/3.8: abschaltbar). Aus = alle gerechneten Pausen bleiben im Film.
    var stilleRaus: Bool = true
    /// Ziel-Länge des Videos (aus dem Plan); nil = keins.
    var zielMs: Int?
    var gewaehlt: Int
    var zeigerMs: Int
    var naechsteId: Int = 1000

    // MARK: Rechnung (Platzhalter)

    func stueck(_ id: Int) -> SchnittStueck? { stuecke.first { $0.id == id } }

    var gewaehltesStueck: SchnittStueck? { stueck(gewaehlt) }

    /// Zählt diese Auslassung im Film? Gerechnete nur, solange „Stille raus“ an ist; jede nur, solange sie gilt und im Take liegt.
    func zaehlt(_ a: SchnittAuslassung, in s: SchnittStueck) -> Bool {
        guard a.stueckId == s.id, a.takeNummer == s.takeNummer, a.gilt else { return false }
        if a.quelle == .stille, !stilleRaus { return false }
        return a.vonMs >= s.anfangImTake && a.bisMs <= s.endeImTake
    }

    /// Die geltenden Auslassungen eines Stücks, nach ihrer Stelle im Take.
    func geltende(in s: SchnittStueck) -> [SchnittAuslassung] {
        auslassungen.filter { zaehlt($0, in: s) }.sorted { $0.vonMs < $1.vonMs }
    }

    /// Wie lang das Stück im Film ist: Take zwischen den Kanten minus Auslassungen.
    func filmLaenge(_ s: SchnittStueck) -> Int {
        let raus = geltende(in: s).reduce(0) { $0 + $1.dauerMs }
        return max(0, s.endeImTake - s.anfangImTake - raus)
    }

    var lagen: [StueckLage] {
        var start = 0
        var ergebnis: [StueckLage] = []
        for s in stuecke {
            let laenge = filmLaenge(s)
            ergebnis.append(StueckLage(stueckId: s.id, vonMs: start, bisMs: start + laenge))
            start += laenge
        }
        return ergebnis
    }

    var dauerMs: Int { lagen.last?.bisMs ?? 0 }

    func lage(_ id: Int) -> StueckLage? { lagen.first { $0.stueckId == id } }

    /// Das Stück an einer Stelle im Film (am Ende: das letzte).
    func stueckId(beiMs ms: Int) -> Int? {
        let alle = lagen
        return alle.first { ms >= $0.vonMs && ms < $0.bisMs }?.stueckId ?? alle.last?.stueckId
    }

    /// Stelle im Take → Stelle im Film (Auslassungen davor zählen nicht mit).
    func filmMs(imTake t: Int, in s: SchnittStueck) -> Int {
        guard let lage = self.lage(s.id) else { return 0 }
        var lokal = min(max(t, s.anfangImTake), s.endeImTake) - s.anfangImTake
        for a in geltende(in: s) where a.vonMs < t {
            lokal -= min(t, a.bisMs) - a.vonMs
        }
        return lage.vonMs + max(0, lokal)
    }

    /// Stelle im Film → Stelle im Take des Stücks (springt über Auslassungen).
    func takeMs(imFilm ms: Int, in s: SchnittStueck) -> Int {
        guard let lage = self.lage(s.id) else { return s.anfangImTake }
        var t = s.anfangImTake + max(0, ms - lage.vonMs)
        for a in geltende(in: s) where a.vonMs <= t {
            t += a.dauerMs
        }
        return min(t, s.endeImTake)
    }

    var kapitelLagen: [KapitelLage] {
        var ergebnis: [KapitelLage] = []
        for (s, lage) in zip(stuecke, lagen) {
            if let letzte = ergebnis.last, letzte.kapitel.nummer == kapitel[s.kapitel].nummer {
                ergebnis[ergebnis.count - 1] = KapitelLage(
                    kapitel: letzte.kapitel, vonMs: letzte.vonMs, bisMs: lage.bisMs, erstesStueck: letzte.erstesStueck)
            } else {
                ergebnis.append(KapitelLage(kapitel: kapitel[s.kapitel], vonMs: lage.vonMs, bisMs: lage.bisMs, erstesStueck: s.id))
            }
        }
        return ergebnis
    }

    var kameraLagen: [SchnittKameraLage] {
        var ergebnis: [SchnittKameraLage] = []
        for s in stuecke {
            guard let lage = self.lage(s.id) else { continue }
            let teile = s.wechsel.sorted { $0.abMs < $1.abMs }
            for (stelle, w) in teile.enumerated() {
                let von = stelle == 0 ? lage.vonMs : filmMs(imTake: w.abMs, in: s)
                let bis = stelle + 1 < teile.count ? filmMs(imTake: teile[stelle + 1].abMs, in: s) : lage.bisMs
                if bis > von {
                    ergebnis.append(SchnittKameraLage(stueckId: s.id, vonMs: von, bisMs: bis, kamera: w.kamera, mitten: stelle > 0))
                }
            }
        }
        return ergebnis
    }

    var auslassungLagen: [AuslassungLage] {
        stuecke.flatMap { s in
            geltende(in: s).map { AuslassungLage(auslassung: $0, filmMs: filmMs(imTake: $0.vonMs, in: s)) }
        }
    }

    /// Alle gerechneten Pausen (auch abgelehnte), für das Blatt „Stille“.
    var pausen: [SchnittAuslassung] {
        auslassungen.filter { a in
            a.quelle == .stille && stueck(a.stueckId).map { $0.takeNummer == a.takeNummer } == true
        }
    }

    /// So viel kürzer macht die Stille den Film gerade.
    var stilleMs: Int {
        stuecke.reduce(0) { summe, s in
            summe + geltende(in: s).filter { $0.quelle == .stille }.reduce(0) { $0 + $1.dauerMs }
        }
    }

    /// Die Kamera, die am Zeiger zu sehen ist (im gewählten Stück).
    var kameraAmZeiger: KameraBuchstabe? {
        guard let s = gewaehltesStueck else { return nil }
        let t = takeMs(imFilm: zeigerMs, in: s)
        return s.wechsel.sorted { $0.abMs < $1.abMs }.last { $0.abMs <= t }?.kamera
    }

    /// Der Film für den Spieler: ein Stück je Stück, nahtlos hintereinander (für die Bilder ohne echte Dateien).
    var film: Film {
        let teile = zip(stuecke, lagen).map { (paar: (SchnittStueck, StueckLage)) -> FilmStueck in
            let (s, lage) = paar
            let datei = s.fehlt ? nil : DateiStelle(dateiname: "schnitt_" + String(s.id) + ".mov", vonMs: 0, bisMs: lage.bisMs - lage.vonMs)
            return FilmStueck(
                teilId: Kennung(), abschnittId: Kennung(), kamera: s.wechsel.first?.kamera ?? .d,
                filmVonMs: lage.vonMs, filmBisMs: lage.bisMs, bild: datei, ton: datei)
        }
        return Film(dauerMs: dauerMs, stuecke: teile)
    }

    // MARK: Änderungen (jede gibt den Satz für den Rückgängig-Hinweis zurück)

    private mutating func aendere(_ id: Int, _ aenderung: (inout SchnittStueck) -> Void) {
        guard let stelle = stuecke.firstIndex(where: { $0.id == id }) else { return }
        aenderung(&stuecke[stelle])
    }

    /// Zeiger setzen; das Stück darunter wird gewählt.
    mutating func zeiger(_ ms: Int) {
        zeigerMs = min(max(0, ms), max(0, dauerMs - 1))
        if let id = stueckId(beiMs: zeigerMs) { gewaehlt = id }
    }

    /// Ein Stück wählen; der Zeiger springt an seinen Anfang, wenn er nicht schon darin steht.
    mutating func waehle(_ id: Int) {
        gewaehlt = id
        if let lage = self.lage(id), zeigerMs < lage.vonMs || zeigerMs >= lage.bisMs { zeigerMs = lage.vonMs }
    }

    @discardableResult
    mutating func tausche(take nummer: Int) -> String {
        aendere(gewaehlt) { s in
            s.takeNummer = nummer
            s.vorneMs = 0
            s.hintenMs = 0
            let dauer = s.vollMs
            s.wechsel = s.wechsel.filter { $0.abMs < dauer }
        }
        waehle(gewaehlt)
        return SchnittText.takeGewaehlt(nummer)
    }

    @discardableResult
    mutating func bewerte(_ wert: AufnahmeBewertung) -> String {
        aendere(gewaehlt) { s in
            guard let stelle = s.takes.firstIndex(where: { $0.nummer == s.takeNummer }) else { return }
            s.takes[stelle].deine = wert
        }
        return TakeSeitenText.aenderung(.takeBewertet)
    }

    /// „Kamera“: gilt für das Stück, nach „Hier teilen“ für den Teil, in dem der Zeiger steht.
    @discardableResult
    mutating func kamera(_ kamera: KameraBuchstabe) -> String {
        guard let s = gewaehltesStueck else { return "" }
        let t = takeMs(imFilm: zeigerMs, in: s)
        aendere(gewaehlt) { s in
            let sortiert = s.wechsel.sorted { $0.abMs < $1.abMs }
            guard let teil = sortiert.last(where: { $0.abMs <= t }),
                  let stelle = s.wechsel.firstIndex(of: teil) else { return }
            s.wechsel[stelle].kamera = kamera
        }
        return SchnittText.kameraGewaehlt(kamera)
    }

    /// „Hier teilen“: am Zeiger ein Wechsel-Punkt; ab dort ist die nächste Kamera zu sehen. Der Take bleibt ein Take.
    @discardableResult
    mutating func teilen() -> String {
        guard let s = gewaehltesStueck, s.kameras.count > 1 else { return "" }
        let t = takeMs(imFilm: zeigerMs, in: s)
        let jetzt = kameraAmZeiger ?? s.kameras[0]
        let andere = s.kameras.first { $0 != jetzt } ?? jetzt
        aendere(gewaehlt) { s in
            guard t > s.anfangImTake, !s.wechsel.contains(where: { $0.abMs == t }) else { return }
            s.wechsel.append(KameraWechsel(abMs: t, kamera: andere))
        }
        return SchnittText.geteilt(DauerText.uhr(ms: zeigerMs), andere)
    }

    /// „Stelle raus“: was zwischen den Griffen liegt (ms im Film), überspringt der Film.
    @discardableResult
    mutating func raus(vonMs: Int, bisMs: Int) -> String {
        guard let s = gewaehltesStueck else { return "" }
        let von = takeMs(imFilm: vonMs, in: s)
        let bis = takeMs(imFilm: bisMs, in: s)
        guard bis > von else { return "" }
        auslassungen.append(SchnittAuslassung(
            id: naechsteId, stueckId: s.id, takeNummer: s.takeNummer, vonMs: von, bisMs: bis, quelle: .hand, gilt: true))
        naechsteId += 1
        zeiger(vonMs)
        return SchnittText.herausgenommen(bis - von)
    }

    /// Ein Tipp auf den dünnen Strich: holt die Stelle zurück (eine gerechnete Pause gilt dann als abgelehnt).
    @discardableResult
    mutating func zurueckholen(_ id: Int) -> String {
        guard let stelle = auslassungen.firstIndex(where: { $0.id == id }) else { return "" }
        auslassungen[stelle].gilt = false
        return SchnittText.zurueckgeholt
    }

    /// Eine Pause im Blatt „Stille“ umschalten (raus ↔ bleibt).
    @discardableResult
    mutating func pauseUmschalten(_ id: Int) -> String {
        guard let stelle = auslassungen.firstIndex(where: { $0.id == id }) else { return "" }
        auslassungen[stelle].gilt.toggle()
        return auslassungen[stelle].gilt ? SchnittText.pauseRaus : SchnittText.pauseBleibt
    }

    @discardableResult
    mutating func stille(raus: Bool) -> String {
        stilleRaus = raus
        zeiger(zeigerMs)
        return raus ? SchnittText.stilleRaus : SchnittText.stilleBleibt
    }

    @discardableResult
    mutating func uebergang(_ art: SchnittUebergang) -> String {
        aendere(gewaehlt) { $0.uebergang = art }
        return SchnittText.uebergangGewaehlt(art)
    }

    /// Kante des gewählten Stücks ziehen (Anfang oder Ende des Takes); `um` in ms, + = Stück wird länger.
    @discardableResult
    mutating func kante(vorne: Bool, um ms: Int) -> String {
        aendere(gewaehlt) { s in
            let rest = SchnittText.kuerzesterTeilMs
            if vorne {
                s.vorneMs = min(max(0, s.vorneMs - ms), max(0, s.vollMs - s.hintenMs - rest))
            } else {
                s.hintenMs = min(max(0, s.hintenMs - ms), max(0, s.vollMs - s.vorneMs - rest))
            }
        }
        zeiger(zeigerMs)
        return SchnittText.kanteGezogen
    }
}

/// Die zwei Griffe von „Stelle raus“ (ms im Film).
struct RausSpanne: Hashable {
    var vonMs: Int
    var bisMs: Int
}

extension SchnittModell {
    /// Wie viele gerechnete Pausen gerade im Film fehlen.
    var stilleAnzahl: Int {
        stuecke.reduce(0) { summe, s in summe + geltende(in: s).filter { $0.quelle == .stille }.count }
    }

    /// Das Modell ohne Zeiger und Wahl: wechselt nur, wenn sich der Film selbst ändert (dann wird der Spieler neu gebaut).
    var filmFassung: SchnittModell {
        var fassung = self
        fassung.zeigerMs = 0
        fassung.gewaehlt = 0
        return fassung
    }

    /// Wo die zwei Griffe von „Stelle raus“ zuerst stehen: je `griffeAnfangMs` um den Zeiger, im gewählten Stück.
    var rausAnfang: RausSpanne? {
        guard let lage = self.lage(gewaehlt), lage.bisMs > lage.vonMs else { return nil }
        let mitte = min(max(zeigerMs, lage.vonMs), lage.bisMs)
        let von = max(lage.vonMs, mitte - SchnittText.griffeAnfangMs)
        let bis = min(lage.bisMs, mitte + SchnittText.griffeAnfangMs)
        guard bis - von >= SchnittText.kuerzesteStelleMs else { return RausSpanne(vonMs: lage.vonMs, bisMs: lage.bisMs) }
        return RausSpanne(vonMs: von, bisMs: bis)
    }

    /// Nach „Hier teilen“: wo der Teil beginnt, in dem der Zeiger steht (ms im Film); nil = das Stück hat nur einen Teil.
    var teilAnfangMs: Int? {
        guard let s = gewaehltesStueck, s.wechsel.count > 1 else { return nil }
        let t = takeMs(imFilm: zeigerMs, in: s)
        guard let teil = s.wechsel.sorted(by: { $0.abMs < $1.abMs }).last(where: { $0.abMs <= t }) else { return nil }
        return teil.abMs == 0 ? lage(s.id)?.vonMs : filmMs(imTake: teil.abMs, in: s)
    }
}
