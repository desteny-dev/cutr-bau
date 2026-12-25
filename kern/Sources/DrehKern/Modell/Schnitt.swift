import Foundation

// Auftrag S24: das Schnitt-Dokument – die Korrekturen von Hand am Rohschnitt eines Videos.
// JSON-Form: `schema/schnitt.schema.json`. Eines je Video, mit Version (Abgleich wie der Plan).
// Der Rohschnitt selbst wird nie gespeichert; er wird aus Plan, Drehs und diesen Korrekturen gerechnet.

/// Art einer Korrektur.
public enum KorrekturArt: String, Codable, Hashable, Sendable, CaseIterable {
    case kamera
    case take
    case schnitt
    case overlayText = "overlay_text"
    case bRoll = "b_roll"
    case sound
    case effekt
    case uebergang
    case kritzelei
    /// Format 2 (DA17): eine Spanne in einer Aufnahme, die der Rohschnitt überspringt. Gehört zu keinem Teil.
    case auslassen
    /// Auftrag SN: das Stück an einer Stelle (Dreh-Zeit) in zwei trennen. Das hintere trägt die Kennung dieser Korrektur.
    case trennen
    /// Auftrag SN: ein Stück aus dem Film nehmen (das Material bleibt).
    case entfernen
    /// Auftrag SN: Anfang und Ende eines getrennten Stücks (Dreh-Zeit).
    case rand
    /// Auftrag SN: Lautstärke eines Stücks und stumm.
    case ton
}

/// Woher eine Auslassung kommt (nur die gespeicherten; gerechnete Auslassungen stehen nicht im Dokument).
public enum AuslassenQuelle: String, Codable, Hashable, Sendable, CaseIterable {
    /// Vom Nutzer.
    case hand
    /// Von einer KI (später).
    case ki
}

/// Zustand einer Auslassung (Konzept 2.11).
public enum AuslassenZustand: String, Codable, Hashable, Sendable, CaseIterable {
    /// Nur von einer KI vorgeschlagen; ändert den Film nicht.
    case vorschlag
    /// Der Rohschnitt überspringt die Spanne.
    case gilt
    /// Der Nutzer will die Spanne behalten; hebt auch eine gerechnete Auslassung auf.
    case abgelehnt
}

/// Was eine B-Roll-Korrektur tut.
public enum BRollAktion: String, Codable, Hashable, Sendable, CaseIterable {
    case tauschen
    case hinzufuegen
    case entfernen
}

/// Form eines Strichs einer Kritzelei.
public enum StrichArt: String, Codable, Hashable, Sendable, CaseIterable {
    case frei
    case kreis
    case pfeil
}

/// Ein Strich einer Kritzelei. Punkte als `[x, y]` in Promille des Bildes (0 = links/oben, 1000 = rechts/unten).
public struct Strich: Codable, Hashable, Sendable {
    /// `#RRGGBB`, Großbuchstaben.
    public var farbe: String
    /// Strich-Breite in Promille der Bildbreite (1 … 100).
    public var breite: Int
    public var art: StrichArt
    /// Je Punkt genau zwei Zahlen 0 … 1000.
    public var punkte: [[Int]]

    public init(farbe: String, breite: Int, art: StrichArt, punkte: [[Int]]) {
        self.farbe = farbe
        self.breite = breite
        self.art = art
        self.punkte = punkte
    }
}

/// Eine Korrektur von Hand. Je Art sind genau die Felder dieser Art gesetzt (die anderen `nil`); anlegen über die
/// `neue…`-Funktionen unten, dann stimmt das immer. Zeiten in ms ab dem Beginn des Stücks dieses Teils im Film.
public struct Korrektur: Codable, Hashable, Sendable, Identifiable {
    public var id: Kennung
    /// Der Teil, zu dem die Korrektur gehört. Nur `auslassen` hat keinen (nil); alle anderen Arten verlangen ihn.
    public var teilId: Kennung?
    public var art: KorrekturArt
    public var angelegtAm: Zeitpunkt
    /// kamera
    public var kamera: KameraBuchstabe?
    /// take: Dreh und Nummer des Takes (Nummer je Teil über alle Drehs, wie `Take.nummer`). auslassen: der Dreh der Aufnahme.
    public var drehId: Kennung?
    public var takeNummer: Int?
    /// schnitt: Verschiebung von Anfang und Ende im Material, Schritte von 500 ms, höchstens ±2000. Negativ = früher.
    public var anfangMs: Int?
    public var endeMs: Int?
    /// overlay_text, b_roll (tauschen, entfernen): die Zugabe (`Dazu.kennung`) oder eine frühere b_roll-Korrektur.
    /// auslassen: die frühere Auslassung, deren Zustand diese Korrektur ersetzt.
    public var dazuId: Kennung?
    /// overlay_text
    public var text: String?
    /// b_roll
    public var aktion: BRollAktion?
    /// b_roll (tauschen, hinzufuegen), sound
    public var materialId: Kennung?
    /// b_roll: Beginn und Dauer im Stück. auslassen: Beginn der Spanne in Dreh-Zeit (ms ab Start des Drehs).
    public var vonMs: Int?
    /// b_roll, kritzelei
    public var dauerMs: Int?
    /// sound, effekt, kritzelei: Stelle im Stück.
    public var stelleMs: Int?
    /// effekt, uebergang
    public var name: String?
    /// kritzelei
    public var striche: [Strich]?
    /// auslassen: Nummer der Aufnahme im Dreh (ab 1, wie bei `takes_erkannt`).
    public var clip: Int?
    /// auslassen: Ende der Spanne in Dreh-Zeit.
    public var bisMs: Int?
    /// auslassen
    public var quelle: AuslassenQuelle?
    /// auslassen: ein kurzes Wort, z. B. `versprecher`, `stoerung`, `nicht_zum_thema`.
    public var grund: String?
    /// auslassen
    public var zustand: AuslassenZustand?
    /// trennen, entfernen, rand, ton, uebergang: das Stück, wenn der Teil getrennt ist – die Kennung der `trennen`-Korrektur, mit
    /// der es beginnt. Fehlt = das ganze oder das vorderste Stück. (entfernen: `dazuId` = die Trennung, mit der es endet.)
    public var stueckId: Kennung?
    /// ton: 0…100 (Prozent; 100 = wie aufgenommen).
    public var lautstaerke: Int?
    /// ton: stumm (die Lautstärke bleibt gemerkt). Fehlt = nein.
    public var stumm: Bool?

    public init(id: Kennung = Kennung(), teilId: Kennung?, art: KorrekturArt, angelegtAm: Zeitpunkt,
                kamera: KameraBuchstabe? = nil, drehId: Kennung? = nil, takeNummer: Int? = nil,
                anfangMs: Int? = nil, endeMs: Int? = nil, dazuId: Kennung? = nil, text: String? = nil,
                aktion: BRollAktion? = nil, materialId: Kennung? = nil, vonMs: Int? = nil, dauerMs: Int? = nil,
                stelleMs: Int? = nil, name: String? = nil, striche: [Strich]? = nil,
                clip: Int? = nil, bisMs: Int? = nil, quelle: AuslassenQuelle? = nil, grund: String? = nil,
                zustand: AuslassenZustand? = nil, stueckId: Kennung? = nil, lautstaerke: Int? = nil, stumm: Bool? = nil) {
        self.id = id
        self.teilId = teilId
        self.art = art
        self.angelegtAm = angelegtAm
        self.kamera = kamera
        self.drehId = drehId
        self.takeNummer = takeNummer
        self.anfangMs = anfangMs
        self.endeMs = endeMs
        self.dazuId = dazuId
        self.text = text
        self.aktion = aktion
        self.materialId = materialId
        self.vonMs = vonMs
        self.dauerMs = dauerMs
        self.stelleMs = stelleMs
        self.name = name
        self.striche = striche
        self.clip = clip
        self.bisMs = bisMs
        self.quelle = quelle
        self.grund = grund
        self.zustand = zustand
        self.stueckId = stueckId
        self.lautstaerke = lautstaerke
        self.stumm = stumm
    }

    enum CodingKeys: String, CodingKey {
        case id
        case teilId = "teil_id"
        case art
        case angelegtAm = "angelegt_am"
        case kamera
        case drehId = "dreh_id"
        case takeNummer = "take_nummer"
        case anfangMs = "anfang_ms"
        case endeMs = "ende_ms"
        case dazuId = "dazu_id"
        case text
        case aktion
        case materialId = "material_id"
        case vonMs = "von_ms"
        case dauerMs = "dauer_ms"
        case stelleMs = "stelle_ms"
        case name
        case striche
        case clip
        case bisMs = "bis_ms"
        case quelle
        case grund
        case zustand
        case stueckId = "stueck_id"
        case lautstaerke
        case stumm
    }

    /// Steht im JSON in `stueck_korrekturen` statt in `korrekturen`: alles, was eine App vor Auftrag SN nicht kennt. Eine
    /// unbekannte Art in `korrekturen` ließe dort den ganzen Abgleich scheitern; über eine unbekannte Liste liest sie hinweg.
    var gehoertZumStueck: Bool {
        switch art {
        case .trennen, .entfernen, .rand, .ton: return true
        case .uebergang: return stueckId != nil || dauerMs != nil
        default: return false
        }
    }

    // MARK: Anlegen je Art

    public static func neueKamera(_ kamera: KameraBuchstabe, teil: Kennung, am: Zeitpunkt, id: Kennung = Kennung()) -> Korrektur {
        Korrektur(id: id, teilId: teil, art: .kamera, angelegtAm: am, kamera: kamera)
    }

    public static func neuerTake(dreh: Kennung, nummer: Int, teil: Kennung, am: Zeitpunkt, id: Kennung = Kennung()) -> Korrektur {
        Korrektur(id: id, teilId: teil, art: .take, angelegtAm: am, drehId: dreh, takeNummer: nummer)
    }

    public static func neuerSchnitt(anfangMs: Int, endeMs: Int, teil: Kennung, am: Zeitpunkt, id: Kennung = Kennung()) -> Korrektur {
        Korrektur(id: id, teilId: teil, art: .schnitt, angelegtAm: am, anfangMs: anfangMs, endeMs: endeMs)
    }

    public static func neuerOverlayText(_ text: String, dazu: Kennung, teil: Kennung, am: Zeitpunkt, id: Kennung = Kennung()) -> Korrektur {
        Korrektur(id: id, teilId: teil, art: .overlayText, angelegtAm: am, dazuId: dazu, text: text)
    }

    /// B-Roll: hinzufügen (ohne `dazu`), tauschen (mit beidem) oder entfernen (ohne `material`).
    public static func neueBRoll(_ aktion: BRollAktion, material: Kennung?, dazu: Kennung?, vonMs: Int, dauerMs: Int,
                                 teil: Kennung, am: Zeitpunkt, id: Kennung = Kennung()) -> Korrektur {
        Korrektur(id: id, teilId: teil, art: .bRoll, angelegtAm: am, dazuId: dazu, aktion: aktion, materialId: material,
                  vonMs: vonMs, dauerMs: dauerMs)
    }

    public static func neuerSound(material: Kennung, stelleMs: Int, teil: Kennung, am: Zeitpunkt, id: Kennung = Kennung()) -> Korrektur {
        Korrektur(id: id, teilId: teil, art: .sound, angelegtAm: am, materialId: material, stelleMs: stelleMs)
    }

    public static func neuerEffekt(_ name: String, stelleMs: Int, teil: Kennung, am: Zeitpunkt, id: Kennung = Kennung()) -> Korrektur {
        Korrektur(id: id, teilId: teil, art: .effekt, angelegtAm: am, stelleMs: stelleMs, name: name)
    }

    public static func neuerUebergang(_ name: String, dauerMs: Int? = nil, teil: Kennung, stueck: Kennung? = nil, am: Zeitpunkt,
                                      id: Kennung = Kennung()) -> Korrektur {
        Korrektur(id: id, teilId: teil, art: .uebergang, angelegtAm: am, dauerMs: dauerMs, name: name, stueckId: stueck)
    }

    /// `drehMs`: die Stelle in Dreh-Zeit. Gilt nur, solange der Teil diesen Take zeigt.
    public static func neueTrennung(drehMs: Int, dreh: Kennung, nummer: Int, teil: Kennung, stueck: Kennung?, am: Zeitpunkt,
                                    id: Kennung = Kennung()) -> Korrektur {
        Korrektur(id: id, teilId: teil, art: .trennen, angelegtAm: am, drehId: dreh, takeNummer: nummer, vonMs: drehMs,
                  stueckId: stueck)
    }

    /// Gilt nur für diesen Take und nur, solange das Stück an denselben Trennungen beginnt (`stueck`) und endet (`bisStueck`).
    public static func neuesEntfernen(dreh: Kennung, nummer: Int, teil: Kennung, stueck: Kennung?, bisStueck: Kennung?, am: Zeitpunkt,
                                      id: Kennung = Kennung()) -> Korrektur {
        Korrektur(id: id, teilId: teil, art: .entfernen, angelegtAm: am, drehId: dreh, takeNummer: nummer, dazuId: bisStueck,
                  stueckId: stueck)
    }

    public static func neuerRand(vonMs: Int, bisMs: Int, dreh: Kennung, nummer: Int, teil: Kennung, stueck: Kennung?, bisStueck: Kennung?,
                                 am: Zeitpunkt, id: Kennung = Kennung()) -> Korrektur {
        Korrektur(id: id, teilId: teil, art: .rand, angelegtAm: am, drehId: dreh, takeNummer: nummer, dazuId: bisStueck, vonMs: vonMs,
                  bisMs: bisMs, stueckId: stueck)
    }

    public static func neuerTon(lautstaerke: Int, stumm: Bool, teil: Kennung, stueck: Kennung?, am: Zeitpunkt,
                                id: Kennung = Kennung()) -> Korrektur {
        Korrektur(id: id, teilId: teil, art: .ton, angelegtAm: am, stueckId: stueck, lautstaerke: lautstaerke,
                  stumm: stumm ? true : nil)
    }

    public static func neueKritzelei(_ striche: [Strich], stelleMs: Int, dauerMs: Int, teil: Kennung, am: Zeitpunkt,
                                     id: Kennung = Kennung()) -> Korrektur {
        Korrektur(id: id, teilId: teil, art: .kritzelei, angelegtAm: am, dauerMs: dauerMs, stelleMs: stelleMs, striche: striche)
    }

    /// Reihenfolge, in der Korrekturen gelten: zuerst angelegt zuerst, bei gleicher Zeit nach Kennung.
    static func frueher(_ a: Korrektur, _ b: Korrektur) -> Bool {
        if a.angelegtAm != b.angelegtAm { return a.angelegtAm < b.angelegtAm }
        return a.id < b.id
    }
}

/// Der Rohschnitt rechnet mit den Korrekturen des Schnitt-Dokuments (Name aus S23).
public typealias RohschnittKorrektur = Korrektur

/// Das Schnitt-Dokument eines Videos.
public struct SchnittDokument: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var version: Int
    /// Gesetzt = im Papierkorb.
    public var geloeschtAm: Zeitpunkt?
    public var videoId: Kennung
    /// Fehlt = D (die Regie).
    public var hauptKamera: KameraBuchstabe?
    /// Fehlt = D (die Regie).
    public var tonGeraet: KameraBuchstabe?
    /// Alle Korrekturen, auch zurückgenommene (die stehen zusätzlich in `entfernt`).
    public var korrekturen: [Korrektur]
    /// Kennungen zurückgenommener Korrekturen. Bleiben entfernt, auch wenn ein anderes Gerät sie noch hat.
    public var entfernt: [Kennung]
    /// Einträge in `stueck_korrekturen`, die diese App nicht kennt (von einer neueren): unverändert behalten und mitgeschrieben.
    var fremde: [JSONWert] = []

    public init(id: Kennung = Kennung(), schemaVersion: Int = Kodierung.schemaVersion, version: Int = 1,
                geloeschtAm: Zeitpunkt? = nil, videoId: Kennung, hauptKamera: KameraBuchstabe? = nil,
                tonGeraet: KameraBuchstabe? = nil, korrekturen: [Korrektur] = [], entfernt: [Kennung] = []) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.version = version
        self.geloeschtAm = geloeschtAm
        self.videoId = videoId
        self.hauptKamera = hauptKamera
        self.tonGeraet = tonGeraet
        self.korrekturen = korrekturen
        self.entfernt = entfernt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case schemaVersion = "schema_version"
        case version
        case geloeschtAm = "geloescht_am"
        case videoId = "video_id"
        case hauptKamera = "haupt_kamera"
        case tonGeraet = "ton_geraet"
        case korrekturen
        case stueckKorrekturen = "stueck_korrekturen"
        case entfernt
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Kennung.self, forKey: .id)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        version = try c.decode(Int.self, forKey: .version)
        geloeschtAm = try c.decodeIfPresent(Zeitpunkt.self, forKey: .geloeschtAm)
        videoId = try c.decode(Kennung.self, forKey: .videoId)
        hauptKamera = try c.decodeIfPresent(KameraBuchstabe.self, forKey: .hauptKamera)
        tonGeraet = try c.decodeIfPresent(KameraBuchstabe.self, forKey: .tonGeraet)
        entfernt = try c.decode([Kennung].self, forKey: .entfernt)
        korrekturen = try c.decode([Korrektur].self, forKey: .korrekturen)
        guard let liste = try c.decodeIfPresent([StueckEintrag].self, forKey: .stueckKorrekturen), !liste.isEmpty else { return }
        for e in liste {
            switch e {
            case .bekannt(let k): korrekturen.append(k)
            case .fremd(let j): fremde.append(j)
            }
        }
        // Eine Liste im Kern, in der Reihenfolge des Entstehens.
        korrekturen.sort(by: Korrektur.frueher)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(schemaVersion, forKey: .schemaVersion)
        try c.encode(version, forKey: .version)
        try c.encodeIfPresent(geloeschtAm, forKey: .geloeschtAm)
        try c.encode(videoId, forKey: .videoId)
        try c.encodeIfPresent(hauptKamera, forKey: .hauptKamera)
        try c.encodeIfPresent(tonGeraet, forKey: .tonGeraet)
        try c.encode(korrekturen.filter { !$0.gehoertZumStueck }, forKey: .korrekturen)
        let neue = korrekturen.filter { $0.gehoertZumStueck }.map { StueckEintrag.bekannt($0) } + fremde.map { StueckEintrag.fremd($0) }
        if !neue.isEmpty { try c.encode(neue, forKey: .stueckKorrekturen) }
        try c.encode(entfernt, forKey: .entfernt)
    }

    /// Ein Eintrag in `stueck_korrekturen`: eine Korrektur oder etwas, das erst eine neuere App kennt.
    private enum StueckEintrag: Codable {
        case bekannt(Korrektur)
        case fremd(JSONWert)

        init(from decoder: any Decoder) throws {
            if let k = try? Korrektur(from: decoder) { self = .bekannt(k) } else { self = .fremd(try JSONWert(from: decoder)) }
        }

        func encode(to encoder: any Encoder) throws {
            switch self {
            case .bekannt(let k): try k.encode(to: encoder)
            case .fremd(let j): try j.encode(to: encoder)
            }
        }
    }

    /// Die Korrekturen, die gelten (ohne zurückgenommene), in der Reihenfolge, in der sie angelegt wurden.
    public var wirksameKorrekturen: [Korrektur] {
        let weg = Set(entfernt)
        return korrekturen.filter { !weg.contains($0.id) }.sorted(by: Korrektur.frueher)
    }

    /// Höchstens so groß als JSON (wie der Server). G7: einzige Quelle `schema/grenzen.json › dokument_max_bytes`;
    /// ein Test (`NachtragFK3ATests.zahlenEineQuelle`) vergleicht diesen Wert mit der Datei.
    public static let maxBytes = 262_144
}

extension SchnittDokument: KannImPapierkorb {}

// MARK: - Kennung einer Zugabe

extension Dazu {
    /// Kennung einer Zugabe ohne eigene `id` (alte Pläne, Zugaben von Claude): abgeleitet aus dem Teil und der Stelle
    /// in `teil.dazu` (0 = erste, Tafeln mitgezählt). Ändert sich, wenn davor eine Zugabe eingefügt wird; darum
    /// bekommt jede neue Zugabe eine feste `id`. Nur die letzten zwei Bytes der Kennung des Teils werden verändert.
    public static func kennung(teil: Kennung, stelle: Int) -> Kennung {
        var u = teil.uuid.uuid
        u.14 ^= 0xDA
        u.15 ^= UInt8(truncatingIfNeeded: stelle &+ 1)
        return Kennung(UUID(uuid: u))
    }

    /// Die Kennung, auf die Korrekturen zeigen: die feste `id`, sonst die aus Teil und Stelle (`kennung(teil:stelle:)`).
    /// Die einzige Stelle, die das entscheidet (Rohschnitt und Oberfläche rufen sie).
    public func festeKennung(teil: Kennung, stelle: Int) -> Kennung {
        id ?? Dazu.kennung(teil: teil, stelle: stelle)
    }
}

// MARK: - Prüfung (wie schema/schnitt.schema.json)

extension SchnittDokument {
    /// Erlaubte Verschiebung eines Rands im Material.
    public static let schrittMs = 500
    public static let verschiebungMaxMs = 2000
    public static let stricheMax = 20
    public static let punkteMax = 200
    /// Längste Dauer eines Übergangs.
    public static let uebergangMaxMs = 2000

    /// Was dem Schnitt-Dokument fehlt, damit das Daten-Format es annimmt (leer = in Ordnung).
    public var maengel: [Mangel] {
        var m = MaengelListe()
        m.kopf(schemaVersion: schemaVersion, version: version)
        m.wenn(Set(entfernt).count != entfernt.count, "entfernt", "Eine zurückgenommene Korrektur steht doppelt in der Liste.")
        for k in korrekturen {
            Self.pruefen(k, &m)
        }
        if m.alle.isEmpty, let groesse = try? Self.kompakt(self).count, groesse > Self.maxBytes {
            m.wenn(true, "", "Das Schnitt-Dokument ist zu groß: höchstens \(Self.maxBytes / 1024) KB.")
        }
        return m.alle
    }

    /// JSON ohne Leerraum (so misst auch der Server).
    static func kompakt(_ dokument: SchnittDokument) throws -> Data {
        let kodierer = JSONEncoder()
        kodierer.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try kodierer.encode(dokument)
    }

    /// Je Art: Pflichtfelder da, fremde Felder leer, Grenzen eingehalten.
    static func pruefen(_ k: Korrektur, _ m: inout MaengelListe) {
        let p = "korrekturen/" + k.id.text
        // Welche Felder diese Art hat (die übrigen müssen fehlen).
        let erlaubt: Set<String>
        switch k.art {
        case .kamera: erlaubt = ["kamera"]
        case .take: erlaubt = ["dreh_id", "take_nummer"]
        case .schnitt: erlaubt = ["anfang_ms", "ende_ms"]
        case .overlayText: erlaubt = ["dazu_id", "text"]
        case .bRoll: erlaubt = ["aktion", "dazu_id", "material_id", "von_ms", "dauer_ms"]
        case .sound: erlaubt = ["material_id", "stelle_ms"]
        case .effekt: erlaubt = ["name", "stelle_ms"]
        case .uebergang: erlaubt = ["name", "dauer_ms", "stueck_id"]
        case .kritzelei: erlaubt = ["stelle_ms", "dauer_ms", "striche"]
        case .auslassen: erlaubt = ["dreh_id", "clip", "von_ms", "bis_ms", "quelle", "grund", "zustand", "dazu_id"]
        case .trennen: erlaubt = ["dreh_id", "take_nummer", "stueck_id", "von_ms"]
        case .entfernen: erlaubt = ["dreh_id", "take_nummer", "stueck_id", "dazu_id"]
        case .rand: erlaubt = ["dreh_id", "take_nummer", "stueck_id", "dazu_id", "von_ms", "bis_ms"]
        case .ton: erlaubt = ["stueck_id", "lautstaerke", "stumm"]
        }
        let gesetzt: [(String, Bool)] = [
            ("kamera", k.kamera != nil), ("dreh_id", k.drehId != nil), ("take_nummer", k.takeNummer != nil),
            ("anfang_ms", k.anfangMs != nil), ("ende_ms", k.endeMs != nil), ("dazu_id", k.dazuId != nil),
            ("text", k.text != nil), ("aktion", k.aktion != nil), ("material_id", k.materialId != nil),
            ("von_ms", k.vonMs != nil), ("dauer_ms", k.dauerMs != nil), ("stelle_ms", k.stelleMs != nil),
            ("name", k.name != nil), ("striche", k.striche != nil), ("clip", k.clip != nil), ("bis_ms", k.bisMs != nil),
            ("quelle", k.quelle != nil), ("grund", k.grund != nil), ("zustand", k.zustand != nil),
            ("stueck_id", k.stueckId != nil), ("lautstaerke", k.lautstaerke != nil), ("stumm", k.stumm != nil),
        ]
        for (feld, da) in gesetzt where da && !erlaubt.contains(feld) {
            m.wenn(true, p + "/" + feld, "Eine Korrektur „\(k.art.rawValue)“ hat ein fremdes Feld: \(feld).")
        }
        // Der Teil: jede Art hat einen, nur `auslassen` gehört zu keinem.
        if k.art == .auslassen {
            m.wenn(k.teilId != nil, p + "/teil_id", "Eine Auslassung gehört zu keinem Teil.")
        } else {
            m.wenn(k.teilId == nil, p + "/teil_id", "Einer Korrektur „\(k.art.rawValue)“ fehlt teil_id.")
        }
        func pflicht(_ feld: String, _ da: Bool) {
            m.wenn(!da, p + "/" + feld, "Einer Korrektur „\(k.art.rawValue)“ fehlt \(feld).")
        }
        func stelle(_ feld: String, _ wert: Int?) {
            pflicht(feld, wert != nil)
            if let wert { m.wenn(wert < 0, p + "/" + feld, "Eine Stelle darf nicht vor dem Anfang des Stücks liegen.") }
        }
        func dauer(_ wert: Int?) {
            pflicht("dauer_ms", wert != nil)
            if let wert { m.wenn(wert < 1, p + "/dauer_ms", "Die Dauer muss mindestens 1 ms sein.") }
        }
        func name(_ wert: String?) {
            pflicht("name", wert != nil)
            if let wert {
                let n = wert.unicodeScalars.count
                m.wenn(n < 1 || n > 60, p + "/name", "Der Name muss 1 bis 60 Zeichen lang sein.")
            }
        }
        func derTake() {
            pflicht("dreh_id", k.drehId != nil)
            pflicht("take_nummer", k.takeNummer != nil)
            if let n = k.takeNummer { m.wenn(n < 1, p + "/take_nummer", "Die Take-Nummer beginnt bei 1.") }
        }
        switch k.art {
        case .kamera:
            pflicht("kamera", k.kamera != nil)
        case .take:
            derTake()
        case .trennen:
            derTake()
            stelle("von_ms", k.vonMs)
        case .entfernen:
            derTake()
        case .rand:
            derTake()
            stelle("von_ms", k.vonMs)
            pflicht("bis_ms", k.bisMs != nil)
            if let von = k.vonMs, let bis = k.bisMs {
                m.wenn(bis <= von, p + "/bis_ms", "Das Ende eines Stücks muss nach seinem Anfang liegen.")
            }
        case .ton:
            pflicht("lautstaerke", k.lautstaerke != nil)
            if let l = k.lautstaerke { m.wenn(l < 0 || l > 100, p + "/lautstaerke", "Die Lautstärke geht von 0 bis 100.") }
        case .schnitt:
            for (feld, wert) in [("anfang_ms", k.anfangMs), ("ende_ms", k.endeMs)] {
                pflicht(feld, wert != nil)
                if let w = wert {
                    m.wenn(abs(w) > verschiebungMaxMs, p + "/" + feld, "Ein Rand verschiebt sich höchstens um 2 s.")
                    m.wenn(w % schrittMs != 0, p + "/" + feld, "Ein Rand verschiebt sich in Schritten von 0,5 s.")
                }
            }
        case .overlayText:
            pflicht("dazu_id", k.dazuId != nil)
            pflicht("text", k.text != nil)
            if let t = k.text {
                let n = t.unicodeScalars.count
                m.wenn(n < 1 || n > 200, p + "/text", "Der Text eines Overlays muss 1 bis 200 Zeichen lang sein.")
            }
        case .bRoll:
            pflicht("aktion", k.aktion != nil)
            stelle("von_ms", k.vonMs)
            dauer(k.dauerMs)
            switch k.aktion {
            case .hinzufuegen?: pflicht("material_id", k.materialId != nil)
            case .tauschen?: pflicht("dazu_id", k.dazuId != nil); pflicht("material_id", k.materialId != nil)
            case .entfernen?: pflicht("dazu_id", k.dazuId != nil)
            case nil: break
            }
        case .sound:
            pflicht("material_id", k.materialId != nil)
            stelle("stelle_ms", k.stelleMs)
        case .effekt:
            name(k.name)
            stelle("stelle_ms", k.stelleMs)
        case .uebergang:
            name(k.name)
            if let d = k.dauerMs {
                m.wenn(d < 1 || d > uebergangMaxMs, p + "/dauer_ms", "Ein Übergang dauert höchstens 2 s.")
            }
        case .auslassen:
            pflicht("dreh_id", k.drehId != nil)
            pflicht("clip", k.clip != nil)
            pflicht("von_ms", k.vonMs != nil)
            pflicht("bis_ms", k.bisMs != nil)
            pflicht("quelle", k.quelle != nil)
            pflicht("zustand", k.zustand != nil)
            m.wenn((k.clip ?? 1) < 1, p + "/clip", "Die Nummer der Aufnahme beginnt bei 1.")
            m.wenn((k.vonMs ?? 0) < 0, p + "/von_ms", "Der Beginn der Spanne liegt vor dem Start des Drehs.")
            if let von = k.vonMs, let bis = k.bisMs {
                m.wenn(bis <= von, p + "/bis_ms", "Das Ende der Spanne muss nach ihrem Beginn liegen.")
            }
            m.wenn(k.quelle == .hand && k.zustand == .vorschlag, p + "/zustand",
                   "Ein Vorschlag kommt nur von einer KI; von Hand gilt oder wird abgelehnt.")
            if let g = k.grund {
                let z = Array(g.utf8)
                m.wenn(z.isEmpty || z.count > 30 || !z.allSatisfy({ ($0 >= 97 && $0 <= 122) || $0 == 95 }), p + "/grund",
                       "Der Grund ist ein kurzes Wort aus a–z und _ (höchstens 30 Zeichen).")
            }
        case .kritzelei:
            stelle("stelle_ms", k.stelleMs)
            dauer(k.dauerMs)
            pflicht("striche", k.striche != nil)
            if let striche = k.striche {
                m.wenn(striche.isEmpty || striche.count > stricheMax, p + "/striche", "Eine Kritzelei hat 1 bis 20 Striche.")
                for (i, s) in striche.enumerated() {
                    let sp = p + "/striche/\(i)"
                    m.wenn(!istFarbe(s.farbe), sp + "/farbe", "Die Farbe eines Strichs muss so aussehen: #FF3B30.")
                    m.wenn(s.breite < 1 || s.breite > 100, sp + "/breite", "Die Breite eines Strichs muss 1 bis 100 sein.")
                    m.wenn(s.punkte.isEmpty || s.punkte.count > punkteMax, sp + "/punkte", "Ein Strich hat 1 bis 200 Punkte.")
                    m.wenn(s.punkte.contains { $0.count != 2 || $0.contains { $0 < 0 || $0 > 1000 } }, sp + "/punkte",
                           "Ein Punkt eines Strichs hat genau zwei Zahlen von 0 bis 1000.")
                }
            }
        }
    }

    /// `#RRGGBB` mit Ziffern und Großbuchstaben A–F.
    static func istFarbe(_ text: String) -> Bool {
        let z = Array(text.utf8)
        guard z.count == 7, z[0] == UInt8(ascii: "#") else { return false }
        return z[1...].allSatisfy(istHexZiffer)
    }

    /// 0–9 oder A–F (groß).
    private static func istHexZiffer(_ c: UInt8) -> Bool {
        let ziffer = c >= UInt8(ascii: "0") && c <= UInt8(ascii: "9")
        let buchstabe = c >= UInt8(ascii: "A") && c <= UInt8(ascii: "F")
        return ziffer || buchstabe
    }
}

// MARK: - Hinzufügen, zurücknehmen, zusammenführen

extension SchnittDokument {
    /// Ein neues Schnitt-Dokument für ein Video (noch ohne Korrekturen).
    public static func neu(video: Kennung, id: Kennung = Kennung()) -> SchnittDokument {
        SchnittDokument(id: id, videoId: video)
    }

    /// Das Dokument mit einer Korrektur mehr. Gibt es die Kennung schon, bleibt alles, wie es ist.
    public func mitKorrektur(_ korrektur: Korrektur) -> SchnittDokument {
        guard !korrekturen.contains(where: { $0.id == korrektur.id }) else { return self }
        var d = self
        d.korrekturen.append(korrektur)
        return d
    }

    /// Die zuletzt angelegte Korrektur, die noch gilt (das, was „Rückgängig“ zurücknimmt).
    public var letzteKorrektur: Korrektur? { wirksameKorrekturen.last }

    /// Nimmt eine Korrektur zurück: Ihre Kennung kommt nach `entfernt` (gelöscht wird nichts).
    public func ohneKorrektur(_ id: Kennung) -> SchnittDokument {
        guard !entfernt.contains(id) else { return self }
        var d = self
        d.entfernt.append(id)
        return d
    }

    /// Nimmt die zuletzt angelegte Korrektur zurück; ohne Korrektur bleibt alles, wie es ist.
    public func ohneLetzteKorrektur() -> SchnittDokument {
        guard let letzte = letzteKorrektur else { return self }
        return ohneKorrektur(letzte.id)
    }

    /// Zwei Fassungen desselben Videos zusammenführen (z. B. von zwei Geräten): alle Korrekturen beider (je Kennung
    /// einmal, die von `self` zuerst), `entfernt` aus beiden – was auf einem Gerät zurückgenommen ist, bleibt entfernt.
    /// Kennung, Version und Einstellungen bleiben die von `self`. Ein zweites Zusammenführen ändert nichts mehr.
    public func zusammengefuehrt(mit anderes: SchnittDokument) -> SchnittDokument {
        var d = self
        var da = Set(korrekturen.map(\.id))
        for k in anderes.korrekturen where !da.contains(k.id) {
            d.korrekturen.append(k)
            da.insert(k.id)
        }
        var weg = Set(entfernt)
        for id in anderes.entfernt where !weg.contains(id) {
            d.entfernt.append(id)
            weg.insert(id)
        }
        for f in anderes.fremde where !d.fremde.contains(f) { d.fremde.append(f) }
        if d.hauptKamera == nil { d.hauptKamera = anderes.hauptKamera }
        if d.tonGeraet == nil { d.tonGeraet = anderes.tonGeraet }
        return d
    }
}
