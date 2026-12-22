import Foundation

// Dynamischer Dreh (Auftrag DA01): die Ereignisse, die ein Dreh der Art `dynamisch` zusätzlich schreibt.
// Hier steht nur das Format (Schlüssel, Typen, Schreiben, Lesen). Die Erkennung selbst und die Ableitung des Stands kommen in DA02.
// Quelle der Form: `schema/ereignis.schema.json` (`$defs`: satz, erkannter_take, pruef_stueck). Der Kern liest streng:
// Ein Ereignis mit fehlerhaftem Inhalt ergibt bei `Ereignis.dynamisch` nil (und bei `maengel` eine Meldung).

extension DatenSchluessel {
    /// Kennung eines erkannten Takes. Sie ändert sich nie, auch wenn der Nutzer die Grenzen zieht.
    public static let takeId = "take_id"
    /// Kennung des kleinsten Bereichs: der Abschnitt (`TeilAbschnitt.id`) oder, wenn die Szene keine Abschnitte hat, die Szene (`Teil.id`).
    public static let bereichId = "bereich_id"
    /// Kennung eines Prüf-Stücks.
    public static let pruefId = "pruef_id"
    /// Nummer der Aufnahme im Dreh, ab 1 (takes_erkannt).
    public static let clip = "clip"
    /// Die Prüf-Stücke einer Aufnahme (takes_erkannt).
    public static let pruefen = "pruefen"
    /// Die Sätze eines erkannten Takes.
    public static let saetze = "saetze"
    /// Nummer des Satzes im Text des Bereichs, ab 0 (in `saetze`).
    public static let satz = "satz"
    /// Jeder Satz des Bereichs ist zu mindestens 70 % im Take (erkannter Take).
    public static let ganz = "ganz"
    /// Warum ein Stück zu prüfen ist (Prüf-Stück): `PruefGrund`.
    public static let grund = "grund"
    /// Ein oder zwei Bereiche, zu denen das Prüf-Stück passen könnte (Prüf-Stück).
    public static let vorschlag = "vorschlag"
    /// Wie ein Prüf-Stück gelöst wurde (pruefen_geloest): `gehoert_zu` oder `weg`.
    public static let loesung = "loesung"
    public static let loesungGehoertZu = "gehoert_zu"
    public static let loesungWeg = "weg"
}

// MARK: - Bausteine

/// Ein Satz im erkannten Take: Nummer im Text des Bereichs, Zeit im Dreh, Abdeckung in Prozent.
public struct TakeSatz: Hashable, Sendable {
    /// Nummer im Text des Bereichs, ab 0.
    public var satz: Int
    public var vonMs: Int
    public var bisMs: Int
    /// 0–100.
    public var abdeckung: Int

    public init(satz: Int, vonMs: Int, bisMs: Int, abdeckung: Int) {
        self.satz = satz
        self.vonMs = vonMs
        self.bisMs = bisMs
        self.abdeckung = abdeckung
    }

    var json: JSONWert {
        .objekt([
            DatenSchluessel.satz: .ganzzahl(satz),
            DatenSchluessel.vonMs: .ganzzahl(vonMs),
            DatenSchluessel.bisMs: .ganzzahl(bisMs),
            DatenSchluessel.abdeckung: .ganzzahl(abdeckung),
        ])
    }

    init?(json: JSONWert) {
        guard case .objekt(let o) = json,
              let satz = o[DatenSchluessel.satz]?.ganzzahl, satz >= 0,
              let von = o[DatenSchluessel.vonMs]?.msWert,
              let bis = o[DatenSchluessel.bisMs]?.msWert,
              let abdeckung = o[DatenSchluessel.abdeckung]?.prozentWert
        else { return nil }
        self.init(satz: satz, vonMs: von, bisMs: bis, abdeckung: abdeckung)
    }
}

/// Ein erkannter Take an einem Bereich. `vonMs`/`bisMs` sind hier das, was die App gefunden hat; Griffe des Nutzers kommen als `take_grenzen`.
public struct ErkannterTake: Hashable, Sendable {
    public var takeId: Kennung
    public var bereichId: Kennung
    public var vonMs: Int
    public var bisMs: Int
    /// Nur die Sätze, die im Take vorkommen; ein fehlender Satz steht nicht in der Liste.
    public var saetze: [TakeSatz]
    /// Über alle Sätze des Bereichs, 0–100. nil bei Takes ohne Erkennung und beim freien Sprechen (dann ist `saetze` leer);
    /// `abdeckung` und `ganz` sind zusammen da oder fehlen zusammen.
    public var abdeckung: Int?
    /// Jeder Satz des Bereichs ist zu mindestens 70 % im Take. nil zusammen mit `abdeckung`.
    public var ganz: Bool?
    /// Format 2: woher der Take kommt. nil bei den alten Takes; sie kamen von der Stimme (`herkunftWirksam`).
    public var herkunft: TakeHerkunft?

    public init(takeId: Kennung = Kennung(), bereichId: Kennung, vonMs: Int, bisMs: Int, saetze: [TakeSatz],
                abdeckung: Int? = nil, ganz: Bool? = nil, herkunft: TakeHerkunft? = nil) {
        self.takeId = takeId
        self.bereichId = bereichId
        self.vonMs = vonMs
        self.bisMs = bisMs
        self.saetze = saetze
        self.abdeckung = abdeckung
        self.ganz = ganz
        self.herkunft = herkunft
    }

    /// Die Herkunft; bei einem alten Take ohne Angabe die Stimme.
    public var herkunftWirksam: TakeHerkunft { herkunft ?? .stimme }

    var json: JSONWert {
        var o: [String: JSONWert] = [
            DatenSchluessel.takeId: .text(takeId.text),
            DatenSchluessel.bereichId: .text(bereichId.text),
            DatenSchluessel.vonMs: .ganzzahl(vonMs),
            DatenSchluessel.bisMs: .ganzzahl(bisMs),
            DatenSchluessel.saetze: .liste(saetze.map(\.json)),
        ]
        if let abdeckung { o[DatenSchluessel.abdeckung] = .ganzzahl(abdeckung) }
        if let ganz { o[DatenSchluessel.ganz] = .wahrheit(ganz) }
        if let herkunft { o[DatenSchluessel.herkunft] = .text(herkunft.rawValue) }
        return .objekt(o)
    }

    init?(json: JSONWert) {
        guard case .objekt(let o) = json,
              let take = o[DatenSchluessel.takeId]?.kennung,
              let bereich = o[DatenSchluessel.bereichId]?.kennung,
              let von = o[DatenSchluessel.vonMs]?.msWert,
              let bis = o[DatenSchluessel.bisMs]?.msWert,
              let rohSaetze = o[DatenSchluessel.saetze]?.listenWert
        else { return nil }
        let saetze = rohSaetze.compactMap { TakeSatz(json: $0) }
        guard saetze.count == rohSaetze.count else { return nil }
        // Abdeckung und „ganz“ stehen zusammen oder gar nicht; ein Wert in falscher Form ist ein Fehler, kein „fehlt“.
        var abdeckung: Int?
        var ganz: Bool?
        switch (o[DatenSchluessel.abdeckung], o[DatenSchluessel.ganz]) {
        case (nil, nil):
            break
        case (let a?, .wahrheit(let g)?):
            guard let a = a.prozentWert else { return nil }
            abdeckung = a
            ganz = g
        default:
            return nil
        }
        var herkunft: TakeHerkunft?
        if let roh = o[DatenSchluessel.herkunft] {
            guard let wort = roh.textWert, let h = TakeHerkunft(rawValue: wort) else { return nil }
            herkunft = h
        }
        self.init(takeId: take, bereichId: bereich, vonMs: von, bisMs: bis, saetze: saetze, abdeckung: abdeckung, ganz: ganz,
                  herkunft: herkunft)
    }
}

/// Die zwei Gruppen der Prüf-Gründe (Konzept DA 2.6): unklar, wohin ein Stück gehört · sonst gesagt.
public enum PruefGruppe: String, Hashable, Sendable, CaseIterable {
    case unklar
    case sonstGesagt = "sonst_gesagt"
}

/// Warum ein Stück mit Stimme „Bitte prüfen“ ist.
public enum PruefGrund: String, Codable, Hashable, Sendable, CaseIterable {
    /// Das Stück passt zu zwei Stellen im Text (Vorschlag: genau zwei Bereiche).
    case zweiStellen = "zwei_stellen"
    /// Zu wenig erkannt, um es sicher zuzuordnen (Vorschlag: mindestens ein Bereich).
    case zuWenigErkannt = "zu_wenig_erkannt"
    /// Der Bereich hat keinen Text (Vorschlag: mindestens ein Bereich).
    case bereichOhneText = "bereich_ohne_text"
    /// Es wurde etwas gesagt, das nicht im Text steht.
    case nichtImText = "nicht_im_text"
    /// Ein sehr kurzes Stück mit Stimme.
    case sehrKurz = "sehr_kurz"
    /// Format 2: Ein ungeteilter Take (Ebene ohne Erkennung, Konzept 2.4) hat keine Grenze; der Nutzer zieht einen Griff
    /// (Vorschlag: mindestens ein Bereich).
    case grenzeFehlt = "grenze_fehlt"

    public var gruppe: PruefGruppe {
        switch self {
        case .zweiStellen, .zuWenigErkannt, .bereichOhneText, .grenzeFehlt: return .unklar
        case .nichtImText, .sehrKurz: return .sonstGesagt
        }
    }

    /// Wie viele Bereiche der Vorschlag mindestens nennt.
    public var mindestVorschlaege: Int {
        switch self {
        case .zweiStellen: return 2
        case .zuWenigErkannt, .bereichOhneText, .grenzeFehlt: return 1
        case .nichtImText, .sehrKurz: return 0
        }
    }

    /// Wie viele Bereiche der Vorschlag höchstens nennt.
    public static let hoechstVorschlaege = 2
}

/// Ein Stück mit Stimme, das die App nicht sicher zuordnen kann.
public struct PruefStueck: Hashable, Sendable {
    public var pruefId: Kennung
    public var vonMs: Int
    public var bisMs: Int
    public var grund: PruefGrund
    /// Bereiche, zu denen das Stück passen könnte: höchstens 2, mindestens `grund.mindestVorschlaege`.
    public var vorschlag: [Kennung]

    public init(pruefId: Kennung = Kennung(), vonMs: Int, bisMs: Int, grund: PruefGrund, vorschlag: [Kennung] = []) {
        self.pruefId = pruefId
        self.vonMs = vonMs
        self.bisMs = bisMs
        self.grund = grund
        self.vorschlag = vorschlag
    }

    var json: JSONWert {
        .objekt([
            DatenSchluessel.pruefId: .text(pruefId.text),
            DatenSchluessel.vonMs: .ganzzahl(vonMs),
            DatenSchluessel.bisMs: .ganzzahl(bisMs),
            DatenSchluessel.grund: .text(grund.rawValue),
            DatenSchluessel.vorschlag: .liste(vorschlag.map { .text($0.text) }),
        ])
    }

    init?(json: JSONWert) {
        guard case .objekt(let o) = json,
              let pruef = o[DatenSchluessel.pruefId]?.kennung,
              let von = o[DatenSchluessel.vonMs]?.msWert,
              let bis = o[DatenSchluessel.bisMs]?.msWert,
              let grund = o[DatenSchluessel.grund]?.textWert.flatMap(PruefGrund.init(rawValue:)),
              let rohVorschlag = o[DatenSchluessel.vorschlag]?.listenWert
        else { return nil }
        let vorschlag = rohVorschlag.compactMap { $0.kennung }
        guard vorschlag.count == rohVorschlag.count,
              vorschlag.count <= PruefGrund.hoechstVorschlaege,
              vorschlag.count >= grund.mindestVorschlaege
        else { return nil }
        self.init(pruefId: pruef, vonMs: von, bisMs: bis, grund: grund, vorschlag: vorschlag)
    }
}

/// Inhalt von `takes_erkannt`: was die App am Ende einer Aufnahme gefunden hat.
public struct TakesErkannt: Hashable, Sendable {
    /// Nummer der Aufnahme im Dreh, ab 1 (dieselbe Nummer wie `ClipBereich.nummer` der Ableitung).
    public var clip: Int
    public var takes: [ErkannterTake]
    public var pruefen: [PruefStueck]

    public init(clip: Int, takes: [ErkannterTake], pruefen: [PruefStueck]) {
        self.clip = clip
        self.takes = takes
        self.pruefen = pruefen
    }
}

/// Wie ein Prüf-Stück gelöst wurde.
public enum PruefLoesung: Hashable, Sendable {
    /// Das Stück wird ein Take an diesem Bereich (Herkunft: Hand), mit dieser neuen Kennung.
    case gehoertZu(bereichId: Kennung, takeId: Kennung)
    /// Das Stück gilt nicht (Merkzeichen, kein Löschen).
    case weg
}

/// Inhalt von `take_kamera`: welche Kamera für einen Take (oder ein Stück davon) gilt. Die Kamera ist ein Gerät; ihren Buchstaben nennt `geraet_da`.
public struct TakeKamera: Hashable, Sendable {
    public var takeId: Kennung
    public var geraetId: Kennung
    /// Beide nil = der ganze Take; sonst beide gesetzt = dieses Stück des Takes.
    public var vonMs: Int?
    public var bisMs: Int?

    public init(takeId: Kennung, geraetId: Kennung, vonMs: Int? = nil, bisMs: Int? = nil) {
        self.takeId = takeId
        self.geraetId = geraetId
        self.vonMs = vonMs
        self.bisMs = bisMs
    }
}

// MARK: - Lesen

/// Der Inhalt eines Ereignisses des dynamischen Drehs, gelesen aus `Ereignis.daten`.
public enum DynamischesEreignis: Hashable, Sendable {
    /// `aufnahme_start` mit Bereich.
    case aufnahmeStart(bereichId: Kennung)
    case takesErkannt(TakesErkannt)
    case takeGrenzen(takeId: Kennung, vonMs: Int, bisMs: Int)
    case takeVerworfen(takeId: Kennung, verworfen: Bool)
    case pruefenGeloest(pruefId: Kennung, loesung: PruefLoesung)
    case takeKamera(TakeKamera)
    /// `bester_take` in der neuen Form (mit Take und Bereich).
    case besterTake(takeId: Kennung, bereichId: Kennung)
    /// Format 2: ein Tipp während der Aufnahme.
    case grenze(Grenze)
    /// Format 2: Empfehlung und/oder Bewertung des Nutzers für einen Take.
    case takeBewertet(TakeBewertet)
    /// VS12: die gehörten Wörter eines Takes.
    case takeWoerter(TakeWoerterInhalt)

    /// nil = die Art gehört nicht dazu oder der Inhalt ist fehlerhaft.
    init?(art: EreignisArt, daten d: [String: JSONWert]) {
        switch art {
        case .aufnahmeStart:
            guard let bereich = d[DatenSchluessel.bereichId]?.kennung else { return nil }
            self = .aufnahmeStart(bereichId: bereich)
        case .takesErkannt:
            guard let clip = d[DatenSchluessel.clip]?.ganzzahl, clip >= 1,
                  let rohTakes = d[DatenSchluessel.takes]?.listenWert,
                  let rohPruefen = d[DatenSchluessel.pruefen]?.listenWert
            else { return nil }
            let takes = rohTakes.compactMap { ErkannterTake(json: $0) }
            let pruefen = rohPruefen.compactMap { PruefStueck(json: $0) }
            guard takes.count == rohTakes.count, pruefen.count == rohPruefen.count else { return nil }
            self = .takesErkannt(TakesErkannt(clip: clip, takes: takes, pruefen: pruefen))
        case .takeGrenzen:
            guard let take = d[DatenSchluessel.takeId]?.kennung,
                  let von = d[DatenSchluessel.vonMs]?.msWert,
                  let bis = d[DatenSchluessel.bisMs]?.msWert
            else { return nil }
            self = .takeGrenzen(takeId: take, vonMs: von, bisMs: bis)
        case .takeVerworfen:
            guard let take = d[DatenSchluessel.takeId]?.kennung,
                  case .wahrheit(let verworfen)? = d[DatenSchluessel.verworfen]
            else { return nil }
            self = .takeVerworfen(takeId: take, verworfen: verworfen)
        case .pruefenGeloest:
            guard let pruef = d[DatenSchluessel.pruefId]?.kennung,
                  let wort = d[DatenSchluessel.loesung]?.textWert
            else { return nil }
            if wort == DatenSchluessel.loesungWeg {
                self = .pruefenGeloest(pruefId: pruef, loesung: .weg)
            } else if wort == DatenSchluessel.loesungGehoertZu {
                guard let bereich = d[DatenSchluessel.bereichId]?.kennung,
                      let take = d[DatenSchluessel.takeId]?.kennung
                else { return nil }
                self = .pruefenGeloest(pruefId: pruef, loesung: .gehoertZu(bereichId: bereich, takeId: take))
            } else {
                return nil
            }
        case .takeKamera:
            guard let take = d[DatenSchluessel.takeId]?.kennung,
                  let geraet = d[DatenSchluessel.geraetId]?.kennung
            else { return nil }
            let von = d[DatenSchluessel.vonMs]
            let bis = d[DatenSchluessel.bisMs]
            if von == nil && bis == nil {
                self = .takeKamera(TakeKamera(takeId: take, geraetId: geraet))
            } else if let v = von?.msWert, let b = bis?.msWert {
                self = .takeKamera(TakeKamera(takeId: take, geraetId: geraet, vonMs: v, bisMs: b))
            } else {
                return nil
            }
        case .besterTake:
            guard let take = d[DatenSchluessel.takeId]?.kennung,
                  let bereich = d[DatenSchluessel.bereichId]?.kennung
            else { return nil }
            self = .besterTake(takeId: take, bereichId: bereich)
        case .grenze:
            guard let g = Grenze(daten: d) else { return nil }
            self = .grenze(g)
        case .takeBewertet:
            guard let b = TakeBewertet(daten: d) else { return nil }
            self = .takeBewertet(b)
        case .takeWoerter:
            guard let w = TakeWoerterInhalt(daten: d) else { return nil }
            self = .takeWoerter(w)
        default:
            return nil
        }
    }
}

extension Ereignis {
    /// Der Inhalt, wenn dies ein Ereignis des dynamischen Drehs ist (neue Arten, `aufnahme_start` mit Bereich, `bester_take` mit Take)
    /// und sein Inhalt stimmt; sonst nil.
    public var dynamisch: DynamischesEreignis? { DynamischesEreignis(art: art, daten: daten) }

    /// Die Kennung des Bereichs, in dem eine Aufnahme beginnt (`aufnahme_start`, wahlweise). Ältere Dreh-Arten schreiben sie nicht.
    public var aufnahmeBereichId: Kennung? {
        art == .aufnahmeStart ? daten[DatenSchluessel.bereichId]?.kennung : nil
    }

    /// Format 2: war bei dieser Aufnahme die Erkennung an (`true`) oder aus (`false`)? nil = nicht angegeben (alte Drehs, andere Arten).
    public var aufnahmeErkennung: Bool? {
        guard art == .aufnahmeStart, case .wahrheit(let an)? = daten[DatenSchluessel.erkennung] else { return nil }
        return an
    }

    /// Format 3 (PF1): der Bereich, in dem die Aufnahme endet, wenn sie über mehrere Bereiche reicht (`aufnahme_start`, wahlweise).
    /// nil = sie endet im Bereich, in dem sie beginnt.
    public var aufnahmeBisBereichId: Kennung? {
        art == .aufnahmeStart ? daten[DatenSchluessel.bisBereichId]?.kennung : nil
    }

    /// Format 3 (PF1): Nummer (ab 0) des ersten Satzes, mit dem die Aufnahme beginnt; nil = vom Anfang des Bereichs.
    public var aufnahmeVonSatz: Int? {
        art == .aufnahmeStart ? daten[DatenSchluessel.vonSatz]?.ganzzahl : nil
    }

    /// Format 3 (PF1): Nummer (ab 0) des letzten Satzes der Aufnahme; nil = bis zum Ende des Bereichs.
    public var aufnahmeBisSatz: Int? {
        art == .aufnahmeStart ? daten[DatenSchluessel.bisSatz]?.ganzzahl : nil
    }

    /// Format 2: war „Ab hier“ gewählt (die Auswahl reicht bis zum Ende des Videos)? Ohne Angabe: nein.
    public var aufnahmeAbHier: Bool {
        guard art == .aufnahmeStart, case .wahrheit(let ja)? = daten[DatenSchluessel.abHier] else { return false }
        return ja
    }
}

// MARK: - Schreiben

extension Ereignis {
    /// `aufnahme_start` mit dem Bereich, in dem die Aufnahme beginnt (ohne Angabe: kein Bereich gewählt, DA10).
    /// Mit `erkennung` (Schalter an/aus) und `abHier` (Format 2) und der Spanne (`bisBereichId`, `vonSatz`, `bisSatz`, Format 3)
    /// nur, wenn sie angegeben sind; sonst bleibt das Ereignis wie vorher.
    public static func aufnahmeStart(id: Kennung = Kennung(), drehId: Kennung, regieId: Kennung, zeitMs: Int,
                                     bereichId: Kennung?, erkennung: Bool? = nil, abHier: Bool? = nil,
                                     bisBereichId: Kennung? = nil, vonSatz: Int? = nil, bisSatz: Int? = nil) -> Ereignis {
        var daten: [String: JSONWert] = [:]
        if let bereichId { daten[DatenSchluessel.bereichId] = .text(bereichId.text) }
        if let erkennung { daten[DatenSchluessel.erkennung] = .wahrheit(erkennung) }
        if let abHier { daten[DatenSchluessel.abHier] = .wahrheit(abHier) }
        if let bisBereichId { daten[DatenSchluessel.bisBereichId] = .text(bisBereichId.text) }
        if let vonSatz { daten[DatenSchluessel.vonSatz] = .ganzzahl(vonSatz) }
        if let bisSatz { daten[DatenSchluessel.bisSatz] = .ganzzahl(bisSatz) }
        return Ereignis(id: id, drehId: drehId, geraetId: regieId, zeitMs: zeitMs, art: .aufnahmeStart, daten: daten)
    }

    /// `takes_erkannt`: einmal am Ende jeder Aufnahme.
    public static func takesErkannt(id: Kennung = Kennung(), drehId: Kennung, regieId: Kennung, zeitMs: Int,
                                    inhalt: TakesErkannt) -> Ereignis {
        Ereignis(id: id, drehId: drehId, geraetId: regieId, zeitMs: zeitMs, art: .takesErkannt, daten: [
            DatenSchluessel.clip: .ganzzahl(inhalt.clip),
            DatenSchluessel.takes: .liste(inhalt.takes.map(\.json)),
            DatenSchluessel.pruefen: .liste(inhalt.pruefen.map(\.json)),
        ])
    }

    /// `take_grenzen`: der Nutzer hat die Grenzen eines Takes gezogen.
    public static func takeGrenzen(id: Kennung = Kennung(), drehId: Kennung, regieId: Kennung, zeitMs: Int,
                                   takeId: Kennung, vonMs: Int, bisMs: Int) -> Ereignis {
        Ereignis(id: id, drehId: drehId, geraetId: regieId, zeitMs: zeitMs, art: .takeGrenzen, daten: [
            DatenSchluessel.takeId: .text(takeId.text),
            DatenSchluessel.vonMs: .ganzzahl(vonMs),
            DatenSchluessel.bisMs: .ganzzahl(bisMs),
        ])
    }

    /// `take_verworfen`: ein Take ist verworfen (`true`) oder zurückgeholt (`false`).
    public static func takeVerworfen(id: Kennung = Kennung(), drehId: Kennung, regieId: Kennung, zeitMs: Int,
                                     takeId: Kennung, verworfen: Bool) -> Ereignis {
        Ereignis(id: id, drehId: drehId, geraetId: regieId, zeitMs: zeitMs, art: .takeVerworfen, daten: [
            DatenSchluessel.takeId: .text(takeId.text),
            DatenSchluessel.verworfen: .wahrheit(verworfen),
        ])
    }

    /// `pruefen_geloest`: ein Prüf-Stück ist zugeordnet oder weg.
    public static func pruefenGeloest(id: Kennung = Kennung(), drehId: Kennung, regieId: Kennung, zeitMs: Int,
                                      pruefId: Kennung, loesung: PruefLoesung) -> Ereignis {
        var daten: [String: JSONWert] = [DatenSchluessel.pruefId: .text(pruefId.text)]
        switch loesung {
        case .gehoertZu(let bereichId, let takeId):
            daten[DatenSchluessel.loesung] = .text(DatenSchluessel.loesungGehoertZu)
            daten[DatenSchluessel.bereichId] = .text(bereichId.text)
            daten[DatenSchluessel.takeId] = .text(takeId.text)
        case .weg:
            daten[DatenSchluessel.loesung] = .text(DatenSchluessel.loesungWeg)
        }
        return Ereignis(id: id, drehId: drehId, geraetId: regieId, zeitMs: zeitMs, art: .pruefenGeloest, daten: daten)
    }

    /// `take_kamera`: die Kamera für einen Take. Nur beide Zeiten zusammen gelten als Stück; sonst gilt die Kamera für den ganzen Take.
    public static func takeKamera(id: Kennung = Kennung(), drehId: Kennung, regieId: Kennung, zeitMs: Int,
                                  inhalt: TakeKamera) -> Ereignis {
        var daten: [String: JSONWert] = [
            DatenSchluessel.takeId: .text(inhalt.takeId.text),
            DatenSchluessel.geraetId: .text(inhalt.geraetId.text),
        ]
        if let von = inhalt.vonMs, let bis = inhalt.bisMs {
            daten[DatenSchluessel.vonMs] = .ganzzahl(von)
            daten[DatenSchluessel.bisMs] = .ganzzahl(bis)
        }
        return Ereignis(id: id, drehId: drehId, geraetId: regieId, zeitMs: zeitMs, art: .takeKamera, daten: daten)
    }

    /// `bester_take` in der neuen Form: der gewählte erkannte Take für einen Bereich.
    public static func besterTake(id: Kennung = Kennung(), drehId: Kennung, regieId: Kennung, zeitMs: Int,
                                  takeId: Kennung, bereichId: Kennung) -> Ereignis {
        Ereignis(id: id, drehId: drehId, geraetId: regieId, zeitMs: zeitMs, art: .besterTake, daten: [
            DatenSchluessel.takeId: .text(takeId.text),
            DatenSchluessel.bereichId: .text(bereichId.text),
        ])
    }

    /// `grenze`: ein Tipp während der Aufnahme (Format 2).
    public static func grenze(id: Kennung = Kennung(), drehId: Kennung, regieId: Kennung, zeitMs: Int, inhalt: Grenze) -> Ereignis {
        Ereignis(id: id, drehId: drehId, geraetId: regieId, zeitMs: zeitMs, art: .grenze, daten: inhalt.daten)
    }

    /// `take_bewertet`: Empfehlung und/oder Bewertung des Nutzers für einen Take (Format 2).
    public static func takeBewertet(id: Kennung = Kennung(), drehId: Kennung, regieId: Kennung, zeitMs: Int,
                                    inhalt: TakeBewertet) -> Ereignis {
        Ereignis(id: id, drehId: drehId, geraetId: regieId, zeitMs: zeitMs, art: .takeBewertet, daten: inhalt.daten)
    }
}

// MARK: - Hilfen

extension JSONWert {
    /// Zeit in ms (Ganzzahl ab 0), sonst nil.
    var msWert: Int? {
        guard let z = ganzzahl, z >= 0 else { return nil }
        return z
    }

    /// Prozent (Ganzzahl 0–100), sonst nil.
    var prozentWert: Int? {
        guard let z = ganzzahl, (0...100).contains(z) else { return nil }
        return z
    }
}

// MARK: - Mängel (aufgerufen von `Ereignis.maengel`, Modell/Pruefen.swift)

extension MaengelListe {
    mutating func kennungFeld(_ o: [String: JSONWert], _ schluessel: String, _ pfad: String, _ was: String) {
        wenn(!(o[schluessel]?.textWert.map(Grenzen.istKennung) ?? false), pfad + "/" + schluessel, was + " fehlt.")
    }

    mutating func msFeld(_ o: [String: JSONWert], _ schluessel: String, _ pfad: String, _ was: String) {
        wenn(o[schluessel]?.msWert == nil, pfad + "/" + schluessel, was + " fehlt oder liegt vor dem Start.")
    }

    mutating func prozentFeld(_ o: [String: JSONWert], _ schluessel: String, _ pfad: String, _ was: String) {
        wenn(o[schluessel]?.prozentWert == nil, pfad + "/" + schluessel, was + " muss 0 bis 100 sein.")
    }

    /// `aufnahme_start`: der Bereich ist wahlweise, aber wenn er da ist, eine Kennung.
    mutating func aufnahmeStartDynamisch(_ d: [String: JSONWert]) {
        if d[DatenSchluessel.bereichId] != nil { kennungFeld(d, DatenSchluessel.bereichId, "daten", "Der Bereich") }
        for (schluessel, was) in [(DatenSchluessel.erkennung, "Die Erkennung"), (DatenSchluessel.abHier, "„Ab hier“")] {
            guard let wert = d[schluessel] else { continue }
            if case .wahrheit(_) = wert { continue }
            wenn(true, "daten/" + schluessel, was + " ist ja oder nein.")
        }
        // Format 3 (PF1): die Spanne über mehrere Bereiche; alles wahlweise.
        if d[DatenSchluessel.bisBereichId] != nil { kennungFeld(d, DatenSchluessel.bisBereichId, "daten", "Der Bereich am Ende der Aufnahme") }
        for (schluessel, was) in [(DatenSchluessel.vonSatz, "Der erste Satz"), (DatenSchluessel.bisSatz, "Der letzte Satz")] {
            guard let wert = d[schluessel] else { continue }
            wenn((wert.ganzzahl ?? -1) < 0, "daten/" + schluessel, was + " ist eine ganze Zahl ab 0.")
        }
    }

    /// `bester_take`: `take_id` und `bereich_id` nur zusammen.
    mutating func besterTakeDynamisch(_ d: [String: JSONWert]) {
        let take = d[DatenSchluessel.takeId] != nil
        let bereich = d[DatenSchluessel.bereichId] != nil
        guard take || bereich else { return }
        wenn(take != bereich, "daten", "Der beste Take braucht Take und Bereich zusammen.")
        if take { kennungFeld(d, DatenSchluessel.takeId, "daten", "Der Take") }
        if bereich { kennungFeld(d, DatenSchluessel.bereichId, "daten", "Der Bereich") }
    }

    mutating func takesErkanntMaengel(_ d: [String: JSONWert]) {
        wenn(d[DatenSchluessel.clip]?.ganzzahl.map { $0 < 1 } ?? true, "daten/clip", "Die Nummer der Aufnahme fehlt (ab 1).")
        let takes = d[DatenSchluessel.takes]?.listenWert
        wenn(takes == nil, "daten/takes", "Die erkannten Takes fehlen.")
        for (i, roh) in (takes ?? []).enumerated() {
            let pfad = "daten/takes/\(i)"
            guard case .objekt(let o) = roh else {
                wenn(true, pfad, "Ein erkannter Take ist kein Eintrag.")
                continue
            }
            kennungFeld(o, DatenSchluessel.takeId, pfad, "Die Kennung des Takes")
            kennungFeld(o, DatenSchluessel.bereichId, pfad, "Der Bereich des Takes")
            msFeld(o, DatenSchluessel.vonMs, pfad, "Der Beginn des Takes")
            msFeld(o, DatenSchluessel.bisMs, pfad, "Das Ende des Takes")
            // Abdeckung und „ganz“ stehen zusammen oder gar nicht (bei Takes ohne Erkennung fehlen beide).
            let hatAbdeckung = o[DatenSchluessel.abdeckung] != nil
            let hatGanz = o[DatenSchluessel.ganz] != nil
            wenn(hatAbdeckung != hatGanz, pfad, "Abdeckung und „ganz“ gehören zusammen.")
            if hatAbdeckung { prozentFeld(o, DatenSchluessel.abdeckung, pfad, "Die Abdeckung des Takes") }
            if hatGanz, case .wahrheit(_)? = o[DatenSchluessel.ganz] {} else if hatGanz {
                wenn(true, pfad + "/ganz", "Es fehlt, ob der Take ganz ist.")
            }
            if let herkunft = o[DatenSchluessel.herkunft] {
                wenn(herkunft.textWert.flatMap(TakeHerkunft.init(rawValue:)) == nil, pfad + "/herkunft",
                     "Die Herkunft des Takes ist unbekannt (stimme, knopf oder hand).")
            }
            let saetze = o[DatenSchluessel.saetze]?.listenWert
            wenn(saetze == nil, pfad + "/saetze", "Die Sätze des Takes fehlen.")
            for (j, rohSatz) in (saetze ?? []).enumerated() {
                let satzPfad = pfad + "/saetze/\(j)"
                guard case .objekt(let s) = rohSatz else {
                    wenn(true, satzPfad, "Ein Satz ist kein Eintrag.")
                    continue
                }
                wenn(s[DatenSchluessel.satz]?.ganzzahl.map { $0 < 0 } ?? true, satzPfad + "/satz", "Die Nummer des Satzes fehlt (ab 0).")
                msFeld(s, DatenSchluessel.vonMs, satzPfad, "Der Beginn des Satzes")
                msFeld(s, DatenSchluessel.bisMs, satzPfad, "Das Ende des Satzes")
                prozentFeld(s, DatenSchluessel.abdeckung, satzPfad, "Die Abdeckung des Satzes")
            }
        }
        let pruefen = d[DatenSchluessel.pruefen]?.listenWert
        wenn(pruefen == nil, "daten/pruefen", "Die Prüf-Stücke fehlen.")
        for (i, roh) in (pruefen ?? []).enumerated() {
            let pfad = "daten/pruefen/\(i)"
            guard case .objekt(let o) = roh else {
                wenn(true, pfad, "Ein Prüf-Stück ist kein Eintrag.")
                continue
            }
            kennungFeld(o, DatenSchluessel.pruefId, pfad, "Die Kennung des Prüf-Stücks")
            msFeld(o, DatenSchluessel.vonMs, pfad, "Der Beginn des Prüf-Stücks")
            msFeld(o, DatenSchluessel.bisMs, pfad, "Das Ende des Prüf-Stücks")
            let grund = o[DatenSchluessel.grund]?.textWert.flatMap(PruefGrund.init(rawValue:))
            wenn(grund == nil, pfad + "/grund", "Der Grund des Prüf-Stücks fehlt oder ist unbekannt.")
            let vorschlag = o[DatenSchluessel.vorschlag]?.listenWert
            wenn(vorschlag == nil, pfad + "/vorschlag", "Der Vorschlag des Prüf-Stücks fehlt.")
            if let vorschlag {
                wenn(vorschlag.count > PruefGrund.hoechstVorschlaege, pfad + "/vorschlag", "Der Vorschlag nennt höchstens zwei Bereiche.")
                wenn(vorschlag.contains(where: { !($0.textWert.map(Grenzen.istKennung) ?? false) }), pfad + "/vorschlag",
                     "Ein Bereich im Vorschlag ist keine Kennung.")
                if let grund {
                    wenn(vorschlag.count < grund.mindestVorschlaege, pfad + "/vorschlag", "Der Vorschlag nennt zu wenige Bereiche.")
                }
            }
        }
    }

    mutating func takeGrenzenMaengel(_ d: [String: JSONWert]) {
        kennungFeld(d, DatenSchluessel.takeId, "daten", "Der Take")
        msFeld(d, DatenSchluessel.vonMs, "daten", "Der Beginn")
        msFeld(d, DatenSchluessel.bisMs, "daten", "Das Ende")
    }

    mutating func takeVerworfenMaengel(_ d: [String: JSONWert]) {
        kennungFeld(d, DatenSchluessel.takeId, "daten", "Der Take")
        if case .wahrheit(_)? = d[DatenSchluessel.verworfen] {} else { wenn(true, "daten/verworfen", "Es fehlt, ob der Take verworfen ist.") }
    }

    mutating func pruefenGeloestMaengel(_ d: [String: JSONWert]) {
        kennungFeld(d, DatenSchluessel.pruefId, "daten", "Das Prüf-Stück")
        let loesung = d[DatenSchluessel.loesung]?.textWert
        wenn(loesung != DatenSchluessel.loesungGehoertZu && loesung != DatenSchluessel.loesungWeg, "daten/loesung",
             "Es fehlt, wie das Prüf-Stück gelöst wurde (gehört zu oder weg).")
        if loesung == DatenSchluessel.loesungGehoertZu {
            kennungFeld(d, DatenSchluessel.bereichId, "daten", "Der Bereich")
            kennungFeld(d, DatenSchluessel.takeId, "daten", "Der neue Take")
        }
    }

    mutating func takeKameraMaengel(_ d: [String: JSONWert]) {
        kennungFeld(d, DatenSchluessel.takeId, "daten", "Der Take")
        kennungFeld(d, DatenSchluessel.geraetId, "daten", "Die Kamera")
        let von = d[DatenSchluessel.vonMs] != nil
        let bis = d[DatenSchluessel.bisMs] != nil
        wenn(von != bis, "daten", "Beginn und Ende des Stücks gehören zusammen.")
        if von { msFeld(d, DatenSchluessel.vonMs, "daten", "Der Beginn") }
        if bis { msFeld(d, DatenSchluessel.bisMs, "daten", "Das Ende") }
    }
}
