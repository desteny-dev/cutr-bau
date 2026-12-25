import Foundation

// Auftrag SC1: was ein Tipp auf der Schnitt-Seite bewirkt (Konzept DA 4.12). Jede Aktion liefert eine `SchnittWirkung`:
// neue Ereignisse (dynamische Drehs: bester Take, Bewertung, Grenzen, Kamera), neue oder zurückgenommene Korrekturen im
// Schnitt-Dokument und die Stille am Video. Gespeichert wird nur in diesen Formen, mit derselben Versionierung und Migration wie
// die anderen Daten des Videos. Den neuen Film gibt `SchnittAnsicht(stand.mit(wirkung))` sofort; die Regel bleibt `FilmBau`.
// Rückgängig und Wiederholen (`SchnittBearbeitung`) erzeugen wieder nur solche Wirkungen; gelöscht wird nichts.
// Regeln: Ein Ereignis wird mit `rueckgaengig` zur Zeit des Ereignisses aufgehoben (so gilt die 5-s-Frist der Ableitung
// immer). Neue Korrekturen bekommen streng steigende `angelegtAm`, damit die spätere sicher gilt.

/// Die Stille am Video: neu und vorher (nil = die Vorgabe des Kontos).
public struct StilleWert: Hashable, Sendable {
    public var neu: Bool?
    public var vorher: Bool?

    public init(neu: Bool?, vorher: Bool?) {
        self.neu = neu
        self.vorher = vorher
    }
}

/// Was ein Tipp ändert.
public struct SchnittWirkung: Hashable, Sendable {
    public var ereignisse: [Ereignis]
    public var neueKorrekturen: [Korrektur]
    /// Korrekturen, die zurückgenommen werden (Kennungen nach `entfernt`).
    public var zurueckgenommen: [Kennung]
    public var stille: StilleWert?
    /// Der Satz für die Meldung („Take 3 gewählt“).
    public var text: String

    public init(ereignisse: [Ereignis] = [], neueKorrekturen: [Korrektur] = [], zurueckgenommen: [Kennung] = [],
                stille: StilleWert? = nil, text: String) {
        self.ereignisse = ereignisse
        self.neueKorrekturen = neueKorrekturen
        self.zurueckgenommen = zurueckgenommen
        self.stille = stille
        self.text = text
    }

    public var istLeer: Bool { ereignisse.isEmpty && neueKorrekturen.isEmpty && zurueckgenommen.isEmpty && stille == nil }
}

/// Die Sätze der Schnitt-Seite (eine Stelle).
public enum SchnittTexte {
    public static func takeGewaehlt(_ nummer: Int) -> String { "Take " + String(nummer) + " gewählt" }
    public static func kameraGewaehlt(_ b: KameraBuchstabe) -> String { "Kam. " + b.rawValue + " gewählt" }
    public static func geteilt(filmMs: Int, kamera: KameraBuchstabe) -> String {
        "Geteilt bei " + DauerText.uhr(ms: filmMs) + ", ab hier Kam. " + kamera.rawValue
    }
    public static func herausgenommen(_ ms: Int) -> String { "Stelle raus (" + sekunden(ms) + ")" }
    public static let zurueckgeholt = "Stelle zurückgeholt"
    public static let pauseRaus = "Pause raus"
    public static let pauseBleibt = "Pause bleibt"
    public static let stilleRaus = "Stille raus"
    public static let stilleBleibt = "Stille bleibt im Film"
    public static func uebergang(_ art: UebergangArt) -> String { "Übergang: " + art.wort }
    public static let kanteGezogen = "Kante gezogen"
    public static let rueckgaengigVorsatz = "Rückgängig: "

    /// „2,0 s“: auf Zehntel gerundet, mit Komma.
    public static func sekunden(_ ms: Int) -> String {
        let zehntel = (max(ms, 0) + 50) / 100
        return String(zehntel / 10) + "," + String(zehntel % 10) + " s"
    }
}

// MARK: - Die Aktionen

extension SchnittAnsicht {
    /// Die Zeit für neue Korrekturen: jetzt, aber immer nach der letzten Korrektur des Dokuments (streng steigend).
    func angelegt(_ jetzt: Zeitpunkt, stelle: Int = 0) -> Zeitpunkt {
        let letzte = stand.dokument?.korrekturen.map { $0.angelegtAm.millisekunden }.max() ?? Int.min
        let ab = letzte == Int.min ? jetzt.millisekunden : max(jetzt.millisekunden, letzte + 1)
        return Zeitpunkt(millisekunden: ab + stelle)
    }

    /// Die wirksame Korrektur einer Art für einen Teil (die zuletzt angelegte).
    func korrektur(_ art: KorrekturArt, teil: Kennung) -> Korrektur? {
        let d = stand.dokument.flatMap { $0.geloeschtAm == nil ? $0 : nil }
        return d?.wirksameKorrekturen.last { $0.art == art && $0.teilId == teil }
    }

    /// Take tauschen. Dynamischer Dreh: „bester Take“ (wie auf der Takes-Seite); sonst oder wenn schon eine Take-Korrektur gilt:
    /// Korrektur `take`. nil, wenn es den Take nicht gibt oder er schon gilt.
    /// Auftrag SN: Waren die Kanten des alten Takes gezogen (gegen das Erkannte) und die des neuen nicht, zieht der neue Take um
    /// dasselbe Stück mit (Ende 1,2 s kürzer, dann Take 2: Take 2 ist 1,2 s kürzer).
    public func tausche(teil: Kennung, drehId: Kennung, nummer: Int, jetzt: Zeitpunkt) -> SchnittWirkung? {
        guard let s = stueck(teil: teil), !(s.drehId == drehId && s.takeNummer == nummer),
              let ziel = teilErgebnisse[teil]?.takes.first(where: { $0.drehId == drehId && $0.nummer == nummer }) else { return nil }
        let text = SchnittTexte.takeGewaehlt(nummer)
        if korrektur(.take, teil: teil) == nil, let id = ziel.takeId,
           let e = lage.besterTakeWaehlen(takeId: id, bereichId: teil, jetzt: jetzt) {
            var ereignisse = [e]
            if let mit = kantenMitnehmen(von: s, auf: id, jetzt: jetzt) { ereignisse.append(mit) }
            return SchnittWirkung(ereignisse: ereignisse, text: text)
        }
        return SchnittWirkung(neueKorrekturen: [Korrektur.neuerTake(dreh: drehId, nummer: nummer, teil: teil, am: angelegt(jetzt))],
                              text: text)
    }

    /// Die gezogenen Kanten des Stücks `s` (gegen die erkannten Grenzen seines Takes) auf den Take `neu` übertragen.
    /// nil, wenn nichts gezogen ist oder der neue Take schon eigene Grenzen hat.
    func kantenMitnehmen(von s: SchnittAnsichtStueck, auf neu: Kennung, jetzt: Zeitpunkt) -> Ereignis? {
        guard s.dynamisch, let altId = s.takeId, altId != neu,
              let alt = lage.take(altId), let altErkannt = lage.erkanntJe[altId],
              let ziel = lage.take(neu), let zielErkannt = lage.erkanntJe[neu],
              ziel.vonMs == zielErkannt.vonMs, ziel.bisMs == zielErkannt.bisMs else { return nil }
        let vorne = alt.vonMs - altErkannt.vonMs
        let hinten = alt.bisMs - altErkannt.bisMs
        guard vorne != 0 || hinten != 0 else { return nil }
        let bis = max(zielErkannt.bisMs + hinten, zielErkannt.vonMs + Self.kuerzesterTeilMs)
        let von = min(max(zielErkannt.vonMs + vorne, 0), bis - Self.kuerzesterTeilMs)
        return lage.ziehen(takeId: neu, vonMs: von, bisMs: bis, jetzt: jetzt)
    }

    /// Deine Bewertung eines Takes (nur dynamische Drehs; die Empfehlung bleibt daneben stehen).
    public func bewerte(takeId: Kennung, wert: AufnahmeBewertung, jetzt: Zeitpunkt) -> SchnittWirkung? {
        guard let e = lage.bewerten(takeId: takeId, wert: wert, jetzt: jetzt) else { return nil }
        return SchnittWirkung(ereignisse: [e], text: TakeSeitenText.aenderung(.takeBewertet))
    }

    /// Kamera wechseln an einer Stelle. Ist das Stück geteilt: nur die Strecke an dieser Stelle (`take_kamera` mit Zeitraum).
    /// Sonst das ganze Stück: Korrektur `kamera` (gehört zum Teil, bleibt also beim Tausch des Takes; die Wahl für einen Take
    /// auf der Takes-Seite ist `take_kamera` ohne Zeitraum). nil, wenn die Kamera kein Bild hat oder schon zu sehen ist.
    public func kamera(teil: Kennung, buchstabe: KameraBuchstabe, filmMs: Int? = nil, jetzt: Zeitpunkt) -> SchnittWirkung? {
        guard let s = stueck(teil: teil) else { return nil }
        let text = SchnittTexte.kameraGewaehlt(buchstabe)
        let strecken = s.roh.kameraStrecken
        if strecken.count > 1, s.dynamisch, let takeId = s.takeId {
            let t = drehMs(filmMs: filmMs ?? s.filmVonMs, in: s)
            guard let strecke = strecken.first(where: { t >= $0.vonMs && t < $0.bisMs }) ?? strecken.last,
                  strecke.buchstabe != buchstabe,
                  let bild = s.roh.bild.first(where: { $0.kamera == buchstabe }),
                  let kopf = lage.ereignisKopf(drehId: s.drehId, jetzt: jetzt) else { return nil }
            let e = Ereignis.takeKamera(drehId: s.drehId, regieId: kopf.regieId, zeitMs: kopf.zeitMs, inhalt: TakeKamera(
                takeId: takeId, geraetId: bild.geraetId, vonMs: strecke.vonMs, bisMs: strecke.bisMs))
            return SchnittWirkung(ereignisse: [e], text: text)
        }
        guard s.roh.kamera.buchstabe != buchstabe,
              kameras(teil: teil).contains(where: { $0.buchstabe == buchstabe && $0.hatBild }) else { return nil }
        return SchnittWirkung(neueKorrekturen: [Korrektur.neueKamera(buchstabe, teil: teil, am: angelegt(jetzt))], text: text)
    }

    /// „Hier teilen“: ab dieser Stelle bis zum Ende der Strecke die nächste Kamera mit Bild (`take_kamera` mit Zeitraum).
    /// nil, wo `kannTeilen` nein sagt.
    public func teilen(filmMs: Int, jetzt: Zeitpunkt) -> SchnittWirkung? {
        guard let t = teilung(filmMs: filmMs), let takeId = t.stueck.takeId,
              let kopf = lage.ereignisKopf(drehId: t.stueck.drehId, jetzt: jetzt) else { return nil }
        let e = Ereignis.takeKamera(drehId: t.stueck.drehId, regieId: kopf.regieId, zeitMs: kopf.zeitMs, inhalt: TakeKamera(
            takeId: takeId, geraetId: t.andere.geraetId, vonMs: t.drehMs, bisMs: t.strecke.bisMs))
        return SchnittWirkung(ereignisse: [e], text: SchnittTexte.geteilt(filmMs: filmMs, kamera: t.andere.kamera))
    }

    /// Kante ziehen: Anfang oder Ende eines Stücks um `umMs` (positiv = länger). Dynamisch: neue Grenzen des Takes (die
    /// `Belegung` klemmt sie an die Nachbarn); sonst Korrektur `schnitt` (Schritte 0,5 s, höchstens ±2 s). Ein Teil bleibt
    /// mindestens `kuerzesterTeilMs` lang. nil, wenn sich nichts ändert.
    public func kante(teil: Kennung, seite: RandSeite, umMs: Int, jetzt: Zeitpunkt) -> SchnittWirkung? {
        guard let z = kantenZiel(teil: teil, seite: seite, umMs: umMs), z.umMs != 0 else { return nil }
        let text = SchnittTexte.kanteGezogen
        switch z.art {
        case .take(let takeId, let von, let bis):
            guard let e = lage.ziehen(takeId: takeId, vonMs: von, bisMs: bis, jetzt: jetzt) else { return nil }
            return SchnittWirkung(ereignisse: [e], text: text)
        case .korrektur(let anfang, let ende):
            return SchnittWirkung(
                neueKorrekturen: [Korrektur.neuerSchnitt(anfangMs: anfang, endeMs: ende, teil: teil, am: angelegt(jetzt))], text: text)
        }
    }

    /// Wohin eine Kante wirklich geht, wenn man sie um `umMs` zieht (positiv = länger): die Regel von `kante` (dynamisch neue
    /// Grenzen des Takes, mindestens `kuerzesterTeilMs`; sonst Korrektur `schnitt` in Schritten von 0,5 s, höchstens ±2 s) und die
    /// Verschiebung, die davon wirkt. nil ohne Stück.
    public func kantenZiel(teil: Kennung, seite: RandSeite, umMs: Int) -> KantenZiel? {
        guard let s = stueck(teil: teil) else { return nil }
        if s.dynamisch, let takeId = s.takeId, let t = lage.take(takeId) {
            var von = t.vonMs
            var bis = t.bisMs
            switch seite {
            case .anfang: von = min(max(t.vonMs - umMs, 0), t.bisMs - Self.kuerzesterTeilMs)
            case .ende: bis = max(t.bisMs + umMs, t.vonMs + Self.kuerzesterTeilMs)
            }
            let wirkt = seite == .anfang ? t.vonMs - von : bis - t.bisMs
            return KantenZiel(umMs: wirkt, art: .take(takeId: takeId, vonMs: von, bisMs: bis))
        }
        let schritt = SchnittDokument.schrittMs
        let grenze = SchnittDokument.verschiebungMaxMs
        let gerundet = (umMs >= 0 ? (umMs + schritt / 2) / schritt : -((-umMs + schritt / 2) / schritt)) * schritt
        let alt = korrektur(.schnitt, teil: teil)
        let altAnfang = alt?.anfangMs ?? 0
        let altEnde = alt?.endeMs ?? 0
        var anfang = altAnfang
        var ende = altEnde
        switch seite {
        case .anfang: anfang = min(max(anfang - gerundet, -grenze), grenze)
        case .ende: ende = min(max(ende + gerundet, -grenze), grenze)
        }
        let wirkt = seite == .anfang ? altAnfang - anfang : ende - altEnde
        return KantenZiel(umMs: wirkt, art: .korrektur(anfangMs: anfang, endeMs: ende))
    }

    /// Auftrag SL: Die Kante folgt einer Verschiebung um `umMs` noch (höchstens um einen Korrektur-Schritt gerundet) – sie steht
    /// nicht an ihrer Grenze. Läuft der Film unter einer Kante am Bildschirmrand weiter, hört er hier auf.
    public func kanteFolgt(teil: Kennung, seite: RandSeite, umMs: Int) -> Bool {
        guard let ziel = kantenZiel(teil: teil, seite: seite, umMs: umMs) else { return false }
        return abs(ziel.umMs - umMs) <= SchnittDokument.schrittMs / 2
    }

    /// Übergang am Anfang eines Stücks. nil, wenn er schon gilt.
    public func uebergang(teil: Kennung, _ art: UebergangArt, jetzt: Zeitpunkt) -> SchnittWirkung? {
        guard let s = stueck(teil: teil), s.uebergangText != art.wort else { return nil }
        return SchnittWirkung(neueKorrekturen: [Korrektur.neuerUebergang(art.wort, teil: teil, am: angelegt(jetzt))],
                              text: SchnittTexte.uebergang(art))
    }

    /// „Stelle raus“ von Hand über `vonMs`…`bisMs` im Film, auch über die Grenze eines Stücks: je berührtes Stück eine Korrektur
    /// `auslassen` (Dreh-Zeit, Zustand „gilt“). nil, wenn die Stelle kürzer als `kuerzesteStelleMs` ist.
    public func raus(vonMs: Int, bisMs: Int, jetzt: Zeitpunkt) -> SchnittWirkung? {
        let von = max(min(vonMs, bisMs), 0)
        let bis = min(max(vonMs, bisMs), dauerMs)
        guard bis - von >= Self.kuerzesteStelleMs else { return nil }
        var neu: [Korrektur] = []
        for s in stuecke where s.filmBisMs > von && s.filmVonMs < bis {
            let dv = drehMs(filmMs: max(von, s.filmVonMs), in: s)
            let db = drehMs(filmMs: min(bis, s.filmBisMs), in: s, ende: true)
            guard db > dv else { continue }
            neu.append(Korrektur(teilId: nil, art: .auslassen, angelegtAm: angelegt(jetzt, stelle: neu.count), drehId: s.drehId,
                                 vonMs: dv, clip: take(s)?.clip ?? 1, bisMs: db, quelle: .hand, zustand: .gilt))
        }
        guard !neu.isEmpty else { return nil }
        return SchnittWirkung(neueKorrekturen: neu, text: SchnittTexte.herausgenommen(bis - von))
    }

    /// Eine Stelle zurückholen: jede Korrektur der Stelle bekommt ein „abgelehnt“ (Kette); war Stille oder „Nochmal“ dabei,
    /// holt ein „abgelehnt“ über die ganze Stelle auch die gerechneten Spannen zurück.
    public func zurueckholen(_ stelle: SchnittStelle, jetzt: Zeitpunkt) -> SchnittWirkung? {
        let alle = stand.dokument?.korrekturen ?? []
        let clip = stueck(teil: stelle.teilId).flatMap { take($0) }?.clip ?? 1
        var neu: [Korrektur] = []
        for id in stelle.korrekturIds {
            guard let k = alle.first(where: { $0.id == id }) else { continue }
            neu.append(Korrektur(teilId: nil, art: .auslassen, angelegtAm: angelegt(jetzt, stelle: neu.count), drehId: k.drehId,
                                 dazuId: k.id, vonMs: k.vonMs, clip: k.clip ?? clip, bisMs: k.bisMs, quelle: k.quelle ?? .hand,
                                 zustand: .abgelehnt))
        }
        if stelle.herkunft.contains(.stille) || stelle.herkunft.contains(.nochmal) {
            neu.append(Korrektur(teilId: nil, art: .auslassen, angelegtAm: angelegt(jetzt, stelle: neu.count), drehId: stelle.drehId,
                                 vonMs: stelle.drehVonMs, clip: clip, bisMs: stelle.drehBisMs, quelle: .hand, zustand: .abgelehnt))
        }
        guard !neu.isEmpty else { return nil }
        return SchnittWirkung(neueKorrekturen: neu, text: SchnittTexte.zurueckgeholt)
    }

    /// Eine Pause umschalten: fällt sie heraus, bleibt sie danach im Film (ein „abgelehnt“); bleibt sie, fällt sie wieder heraus
    /// (das „abgelehnt“ wird zurückgenommen).
    public func pauseUmschalten(_ pause: SchnittPause, jetzt: Zeitpunkt) -> SchnittWirkung? {
        if !pause.raus {
            guard let id = pause.korrekturId else { return nil }
            return SchnittWirkung(zurueckgenommen: [id], text: SchnittTexte.pauseRaus)
        }
        let clip = stueck(teil: pause.teilId).flatMap { take($0) }?.clip ?? 1
        let k = Korrektur(teilId: nil, art: .auslassen, angelegtAm: angelegt(jetzt), drehId: pause.drehId,
                          vonMs: pause.drehVonMs, clip: clip, bisMs: pause.drehBisMs, quelle: .hand, zustand: .abgelehnt)
        return SchnittWirkung(neueKorrekturen: [k], text: SchnittTexte.pauseBleibt)
    }

    /// Alle Pausen auf einmal: Stille raus (true) oder im Film (false), am Video gespeichert. nil, wenn es schon so ist.
    public func stille(raus: Bool) -> SchnittWirkung? {
        guard stilleAn != raus else { return nil }
        return SchnittWirkung(stille: StilleWert(neu: raus, vorher: stand.video.stilleAuslassen),
                              text: raus ? SchnittTexte.stilleRaus : SchnittTexte.stilleBleibt)
    }

    // MARK: - Rückgängig und Wiederholen

    /// Die Wirkung, die `w` aufhebt: Ereignisse mit `rueckgaengig` (zur Zeit des Ereignisses), neue Korrekturen zurückgenommen,
    /// zurückgenommene als Kopie mit neuer Kennung wieder dazu (`ersetzt` merkt alt → neu), Stille wie vorher.
    func umkehrung(_ w: SchnittWirkung, ersetzt: inout [Kennung: Kennung]) -> SchnittWirkung {
        func aktuell(_ id: Kennung) -> Kennung {
            var i = id
            var schritte = 0
            while let n = ersetzt[i], schritte < 100 { i = n; schritte += 1 }
            return i
        }
        let auf = w.ereignisse.map { e in
            Ereignis(drehId: e.drehId, geraetId: e.geraetId, zeitMs: e.zeitMs, art: .rueckgaengig,
                     daten: [DatenSchluessel.ereignisIds: .liste([.text(e.id.text)])])
        }
        let alle = stand.dokument?.korrekturen ?? []
        var wieder: [Korrektur] = []
        for id in w.zurueckgenommen {
            guard let k = alle.first(where: { $0.id == aktuell(id) }) else { continue }
            var kopie = k
            kopie.id = Kennung()
            kopie.dazuId = k.dazuId.map(aktuell)
            ersetzt[k.id] = kopie.id
            wieder.append(kopie)
        }
        return SchnittWirkung(
            ereignisse: auf, neueKorrekturen: wieder, zurueckgenommen: w.neueKorrekturen.map { aktuell($0.id) },
            stille: w.stille.map { StilleWert(neu: $0.vorher, vorher: $0.neu) }, text: SchnittTexte.rueckgaengigVorsatz + w.text)
    }

    /// `w` noch einmal: Ereignisse als Kopie mit neuer Kennung und neuer Zeit, Korrekturen als Kopie mit neuer Kennung (die alte
    /// ist zurückgenommen), zurückgenommene Kennungen über `ersetzt`.
    func wiederholung(_ w: SchnittWirkung, ersetzt: inout [Kennung: Kennung], jetzt: Zeitpunkt) -> SchnittWirkung {
        func aktuell(_ id: Kennung) -> Kennung {
            var i = id
            var schritte = 0
            while let n = ersetzt[i], schritte < 100 { i = n; schritte += 1 }
            return i
        }
        let neu = w.ereignisse.map { e -> Ereignis in
            var kopie = e
            kopie.id = Kennung()
            kopie.zeitMs = lage.neueZeitMs(drehId: e.drehId, jetzt: jetzt)
            return kopie
        }
        let korrekturen = w.neueKorrekturen.map { k -> Korrektur in
            var kopie = k
            kopie.id = Kennung()
            kopie.dazuId = k.dazuId.map(aktuell)
            ersetzt[k.id] = kopie.id
            return kopie
        }
        return SchnittWirkung(ereignisse: neu, neueKorrekturen: korrekturen, zurueckgenommen: w.zurueckgenommen.map(aktuell),
                              stille: w.stille, text: w.text)
    }
}

// MARK: - Die Bearbeitung (Verlauf mit Rückgängig und Wiederholen)

/// Eine Bearbeitung der Schnitt-Seite: der Stand, die Ansicht dazu und der Verlauf. Jeder Schritt gibt die Wirkung (für die
/// Ereignisse) und die Schritte zum Speichern zurück. Rückgängig geht über alle Arten von Änderungen und ohne Frist.
public struct SchnittBearbeitung: Sendable {
    public private(set) var stand: SchnittStand
    public private(set) var ansicht: SchnittAnsicht
    var zurueck: [SchnittWirkung] = []
    var vor: [SchnittWirkung] = []
    var ersetzt: [Kennung: Kennung] = [:]

    public init(_ stand: SchnittStand) {
        self.stand = stand
        ansicht = SchnittAnsicht(stand)
    }

    public var kannRueckgaengig: Bool { !zurueck.isEmpty }
    public var kannWiederholen: Bool { !vor.isEmpty }
    /// Der Satz zur letzten Änderung (für „Rückgängig: …“).
    public var letzteAenderung: String? { zurueck.last?.text }

    mutating func anwenden(_ w: SchnittWirkung) -> [Schritt] {
        let neuesDokument = Kennung()
        let schritte = stand.schritte(w, neuesDokument: neuesDokument)
        stand = stand.mit(w, neuesDokument: neuesDokument)
        ansicht = SchnittAnsicht(stand)
        return schritte
    }

    /// Eine Wirkung aus der Ansicht ausführen. nil (nichts zu tun) ändert nichts. Löscht, was wiederholt werden könnte.
    @discardableResult
    public mutating func ausfuehren(_ w: SchnittWirkung?) -> [Schritt] {
        guard let w, !w.istLeer else { return [] }
        vor = []
        zurueck.append(w)
        return anwenden(w)
    }

    /// Die letzte Änderung zurücknehmen. nil, wenn es keine gibt.
    @discardableResult
    public mutating func rueckgaengig(jetzt: Zeitpunkt) -> (wirkung: SchnittWirkung, schritte: [Schritt])? {
        guard let w = zurueck.popLast() else { return nil }
        let u = ansicht.umkehrung(w, ersetzt: &ersetzt)
        vor.append(w)
        return (u, anwenden(u))
    }

    /// Die zuletzt zurückgenommene Änderung noch einmal. nil, wenn es keine gibt.
    @discardableResult
    public mutating func wiederholen(jetzt: Zeitpunkt) -> (wirkung: SchnittWirkung, schritte: [Schritt])? {
        guard let w = vor.popLast() else { return nil }
        let r = ansicht.wiederholung(w, ersetzt: &ersetzt, jetzt: jetzt)
        zurueck.append(r)
        return (r, anwenden(r))
    }
}
