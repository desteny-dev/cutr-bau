import Foundation

// Daten-Format 2 für den dynamischen Dreh (Auftrag DA17): was die Antworten vom 19.12. zusätzlich brauchen.
// Hier: die Ereignisse `grenze` und `take_bewertet`, die Herkunft eines Takes, die Prüfung dazu.
// Die Felder von `aufnahme_start` (erkennung, ab_hier) und von `takes_erkannt` (herkunft, optionale abdeckung/ganz) stehen
// in `DynamischerDreh.swift`, `dreh_text` in `Modell/Video.swift`, die Auslassung in `Modell/Auslassung.swift`.
// Quelle der Form: `schema/ereignis.schema.json`. Alte Ereignisse bleiben gültig: Alles Neue ist wahlweise.

extension DatenSchluessel {
    /// Schalter „Erkennung“ bei einer Aufnahme (aufnahme_start): `true` = an.
    public static let erkennung = "erkennung"
    /// „Ab hier“ war gewählt (aufnahme_start): die Auswahl reicht bis zum Ende des Videos.
    public static let abHier = "ab_hier"
    /// Welcher Tipp (grenze): `GrenzeTipp`.
    public static let tipp = "tipp"
    /// Bei Weiter und Pille: der Bereich, zu dem es geht (grenze).
    public static let zielBereichId = "ziel_bereich_id"
    /// Die Empfehlung der App oder einer KI (take_bewertet).
    public static let empfehlung = "empfehlung"
    /// Die Bewertung des Nutzers (take_bewertet).
    public static let nutzer = "nutzer"
    /// Der Wert einer Bewertung: `gut`, `teils_gut`, `schlecht` (`AufnahmeBewertung`).
    public static let wert = "wert"
    /// Woher eine Empfehlung kommt: `regel` oder `ki` (`EmpfehlungQuelle`).
    public static let quelle = "quelle"
}

/// Woher ein erkannter Take kommt.
public enum TakeHerkunft: String, Codable, Hashable, Sendable, CaseIterable {
    /// Die Erkennung hat ihn aus der Stimme geschnitten. Gilt auch für alte Takes ohne Angabe.
    case stimme
    /// Er entstand aus den Tipps (Nochmal, Weiter, Pille). Derselbe Wert wie `DatenSchluessel.herkunftKnopf`.
    case knopf
    /// Der Nutzer hat ein Prüf-Stück zugeordnet („Gehört zu …“).
    case hand
}

/// Welcher Tipp eine Grenze gesetzt hat. Die Pause ist ein eigenes Ereignis.
public enum GrenzeTipp: String, Codable, Hashable, Sendable, CaseIterable {
    /// „Das eben war nichts, ich sage es nochmal.“ Der Anlauf davor war schlecht.
    case nochmal
    /// „Das passt.“ Der Anlauf davor war gut.
    case weiter
    /// Eine andere Pille des Plans: es geht dort weiter.
    case pille
}

/// Inhalt von `grenze`: ein Tipp während der Aufnahme. Der Tipp ist eine sichere Grenze (Konzept 3.7); wo genau geschnitten wird,
/// entscheidet die Zuordnung später (letztes Wort davor + 0,25 s). Die Zeit des Tipps ist `Ereignis.zeitMs`.
public struct Grenze: Hashable, Sendable {
    public var tipp: GrenzeTipp
    /// Der Bereich unter dem Zeiger, als der Tipp kam. nil, wenn keiner gewählt war.
    public var bereichId: Kennung?
    /// Bei Weiter und Pille: der Bereich, zu dem es geht. Bei Pille Pflicht; bei Nochmal nie; bei Weiter fehlt er am Ende der Auswahl („Fertig“).
    public var zielBereichId: Kennung?

    public init(tipp: GrenzeTipp, bereichId: Kennung? = nil, zielBereichId: Kennung? = nil) {
        self.tipp = tipp
        self.bereichId = bereichId
        self.zielBereichId = zielBereichId
    }

    /// Stimmt die Zusammenstellung (Pille mit Ziel, Nochmal ohne Ziel)?
    public var istStimmig: Bool {
        switch tipp {
        case .nochmal: return zielBereichId == nil
        case .weiter: return true
        case .pille: return zielBereichId != nil
        }
    }

    var daten: [String: JSONWert] {
        var d: [String: JSONWert] = [DatenSchluessel.tipp: .text(tipp.rawValue)]
        if let bereichId { d[DatenSchluessel.bereichId] = .text(bereichId.text) }
        if let zielBereichId { d[DatenSchluessel.zielBereichId] = .text(zielBereichId.text) }
        return d
    }

    init?(daten d: [String: JSONWert]) {
        guard let wort = d[DatenSchluessel.tipp]?.textWert, let tipp = GrenzeTipp(rawValue: wort) else { return nil }
        var bereich: Kennung?
        if let roh = d[DatenSchluessel.bereichId] {
            guard let k = roh.kennung else { return nil }
            bereich = k
        }
        var ziel: Kennung?
        if let roh = d[DatenSchluessel.zielBereichId] {
            guard let k = roh.kennung else { return nil }
            ziel = k
        }
        self.init(tipp: tipp, bereichId: bereich, zielBereichId: ziel)
        guard istStimmig else { return nil }
    }
}

/// Woher eine Empfehlung kommt.
public enum EmpfehlungQuelle: String, Codable, Hashable, Sendable, CaseIterable {
    /// Die App, nach fester Regel (sofort, ohne Netz).
    case regel
    /// Eine KI (Claude).
    case ki
}

/// Die Empfehlung für einen Take (Konzept 4.11, das hohle Zeichen ◇).
public struct TakeEmpfehlung: Hashable, Sendable {
    public var wert: AufnahmeBewertung
    public var quelle: EmpfehlungQuelle

    public init(wert: AufnahmeBewertung, quelle: EmpfehlungQuelle) {
        self.wert = wert
        self.quelle = quelle
    }

    var json: JSONWert {
        .objekt([DatenSchluessel.wert: .text(wert.rawValue), DatenSchluessel.quelle: .text(quelle.rawValue)])
    }

    init?(json: JSONWert) {
        guard case .objekt(let o) = json, o.count == 2,
              let wert = o[DatenSchluessel.wert]?.textWert.flatMap(AufnahmeBewertung.init(rawValue:)),
              let quelle = o[DatenSchluessel.quelle]?.textWert.flatMap(EmpfehlungQuelle.init(rawValue:))
        else { return nil }
        self.init(wert: wert, quelle: quelle)
    }
}

/// Inhalt von `take_bewertet`: Empfehlung und Bewertung des Nutzers sind **zwei getrennte Felder** (Konzept 4.11).
/// Mindestens eines ist gesetzt. Die Bewertung des Nutzers geht immer vor; eine spätere Empfehlung überschreibt sie nie.
public struct TakeBewertet: Hashable, Sendable {
    public var takeId: Kennung
    /// Die Empfehlung von der App-Regel oder einer KI (◇).
    public var empfehlung: TakeEmpfehlung?
    /// Die Bewertung des Nutzers (◆).
    public var nutzer: AufnahmeBewertung?

    public init(takeId: Kennung, empfehlung: TakeEmpfehlung? = nil, nutzer: AufnahmeBewertung? = nil) {
        self.takeId = takeId
        self.empfehlung = empfehlung
        self.nutzer = nutzer
    }

    var daten: [String: JSONWert] {
        var d: [String: JSONWert] = [DatenSchluessel.takeId: .text(takeId.text)]
        if let empfehlung { d[DatenSchluessel.empfehlung] = empfehlung.json }
        if let nutzer { d[DatenSchluessel.nutzer] = .objekt([DatenSchluessel.wert: .text(nutzer.rawValue)]) }
        return d
    }

    init?(daten d: [String: JSONWert]) {
        guard let take = d[DatenSchluessel.takeId]?.kennung else { return nil }
        var empfehlung: TakeEmpfehlung?
        if let roh = d[DatenSchluessel.empfehlung] {
            guard let e = TakeEmpfehlung(json: roh) else { return nil }
            empfehlung = e
        }
        var nutzer: AufnahmeBewertung?
        if let roh = d[DatenSchluessel.nutzer] {
            guard case .objekt(let o) = roh, o.count == 1,
                  let n = o[DatenSchluessel.wert]?.textWert.flatMap(AufnahmeBewertung.init(rawValue:))
            else { return nil }
            nutzer = n
        }
        guard empfehlung != nil || nutzer != nil else { return nil }
        self.init(takeId: take, empfehlung: empfehlung, nutzer: nutzer)
    }
}

// MARK: - Mängel (aufgerufen von `Ereignis.maengel`, Modell/Pruefen.swift)

extension MaengelListe {
    /// Meldet jeden Schlüssel in `d`, der nicht in `erlaubt` steht (das Schema erlaubt bei den neuen Arten nichts Fremdes).
    mutating func fremdeSchluessel(_ d: [String: JSONWert], erlaubt: Set<String>, pfad: String) {
        for schluessel in d.keys.sorted() where !erlaubt.contains(schluessel) {
            wenn(true, pfad + "/" + schluessel, "Das Feld „\(schluessel)“ gehört nicht hierher.")
        }
    }

    /// `grenze`: Tipp, wahlweise Bereich unter dem Zeiger und Ziel-Bereich; Pille braucht ein Ziel, Nochmal hat keins.
    mutating func grenzeMaengel(_ d: [String: JSONWert]) {
        let tipp = d[DatenSchluessel.tipp]?.textWert.flatMap(GrenzeTipp.init(rawValue:))
        wenn(tipp == nil, "daten/tipp", "Der Tipp fehlt oder ist unbekannt (nochmal, weiter oder pille).")
        for (schluessel, was) in [(DatenSchluessel.bereichId, "Der Bereich unter dem Zeiger"),
                                  (DatenSchluessel.zielBereichId, "Der Ziel-Bereich")] where d[schluessel] != nil {
            kennungFeld(d, schluessel, "daten", was)
        }
        if tipp == .pille { wenn(d[DatenSchluessel.zielBereichId] == nil, "daten/ziel_bereich_id", "Eine andere Pille braucht ihren Ziel-Bereich.") }
        if tipp == .nochmal { wenn(d[DatenSchluessel.zielBereichId] != nil, "daten/ziel_bereich_id", "Nochmal hat keinen Ziel-Bereich.") }
        fremdeSchluessel(d, erlaubt: [DatenSchluessel.tipp, DatenSchluessel.bereichId, DatenSchluessel.zielBereichId], pfad: "daten")
    }

    /// `take_bewertet`: Take, und mindestens eines von Empfehlung (Wert und Quelle) und Bewertung des Nutzers (nur der Wert).
    mutating func takeBewertetMaengel(_ d: [String: JSONWert]) {
        kennungFeld(d, DatenSchluessel.takeId, "daten", "Der Take")
        wenn(d[DatenSchluessel.empfehlung] == nil && d[DatenSchluessel.nutzer] == nil, "daten",
             "Es fehlt die Empfehlung oder die Bewertung des Nutzers.")
        if let roh = d[DatenSchluessel.empfehlung] {
            wenn(TakeEmpfehlung(json: roh) == nil, "daten/empfehlung",
                 "Die Empfehlung braucht einen Wert (gut, teils_gut, schlecht) und eine Quelle (regel oder ki), sonst nichts.")
        }
        if let roh = d[DatenSchluessel.nutzer] {
            var ok = false
            if case .objekt(let o) = roh, o.count == 1, o[DatenSchluessel.wert]?.textWert.flatMap(AufnahmeBewertung.init(rawValue:)) != nil {
                ok = true
            }
            wenn(!ok, "daten/nutzer", "Die Bewertung des Nutzers hat nur einen Wert (gut, teils_gut, schlecht).")
        }
        fremdeSchluessel(d, erlaubt: [DatenSchluessel.takeId, DatenSchluessel.empfehlung, DatenSchluessel.nutzer], pfad: "daten")
    }
}

// MARK: - dreh_text am Video

extension Video {
    /// Wie bei diesem Video gesprochen wird: die Angabe am Video, sonst die Vorgabe des Nutzers (`Nutzer.drehText`).
    public func wirksamerDrehText(vorgabe: DrehTextModus) -> DrehTextModus {
        drehText ?? vorgabe
    }
}

// MARK: - Auslassungen im Schnitt-Dokument

extension Korrektur {
    /// Eine Auslassung (Spanne in Dreh-Zeit einer Aufnahme). `ersetzt` nennt die frühere Auslassung, deren Zustand sie ablöst.
    public static func neueAuslassung(dreh: Kennung, clip: Int, vonMs: Int, bisMs: Int, quelle: AuslassenQuelle,
                                      zustand: AuslassenZustand, grund: String? = nil, ersetzt: Kennung? = nil,
                                      am: Zeitpunkt, id: Kennung = Kennung()) -> Korrektur {
        Korrektur(id: id, teilId: nil, art: .auslassen, angelegtAm: am, drehId: dreh, dazuId: ersetzt, vonMs: vonMs,
                  clip: clip, bisMs: bisMs, quelle: quelle, grund: grund, zustand: zustand)
    }
}

extension SchnittDokument {
    /// Je Spanne die Auslassung mit dem letzten Wort: eine Auslassung mit `dazu_id` löst die frühere (und alle davor in der Kette)
    /// ab. Reihenfolge wie angelegt. Enthält auch `abgelehnt` und `vorschlag`; wer nur Geltendes braucht, nimmt `geltendeAuslassungen`.
    public var wirksameAuslassungen: [Korrektur] {
        var eintraege: [(wurzel: Kennung, korrektur: Korrektur)] = []
        var wurzelVon: [Kennung: Kennung] = [:]
        for k in wirksameKorrekturen where k.art == .auslassen {
            var wurzel = k.id
            if let frueher = k.dazuId, let w = wurzelVon[frueher] { wurzel = w }
            wurzelVon[k.id] = wurzel
            if let stelle = eintraege.firstIndex(where: { $0.wurzel == wurzel }) {
                eintraege[stelle] = (wurzel, k)
            } else {
                eintraege.append((wurzel, k))
            }
        }
        return eintraege.map { $0.korrektur }
    }

    /// Die Auslassungen, die den Rohschnitt später ändern (Zustand „gilt“). Vorschläge und abgelehnte zählen nicht.
    public var geltendeAuslassungen: [Korrektur] {
        wirksameAuslassungen.filter { $0.zustand == .gilt }
    }
}
