import Foundation

// Auftrag S24: der Bau-Plan – woraus der Film zum Abspielen (S26) und für den Export (S25) gebaut wird.
// Rohschnitt + vorhandene Dateien → je Abschnitt die Stücke (welche Datei, welche Stelle) und die Ebenen
// (B-Roll, Sounds, Overlay-Texte, Kritzeleien). Je Abschnitt ein Fingerabdruck: Nur Abschnitte, deren Fingerabdruck
// sich ändert, müssen neu gebaut werden.

/// Woher die Datei eines Stücks kommt.
public enum BauQuelle: String, Codable, Hashable, Sendable, CaseIterable {
    /// Die kleine Vorschau-Datei des Clips liegt auf dem Gerät.
    case vorschau
    /// Nur das Original liegt auf dem Gerät.
    case original
    /// Weder Vorschau noch Original ist da (oder keine Kamera hat ein Bild).
    case fehlt
}

/// Eine Stelle in einer Datei (Bild oder Ton eines Stücks).
public struct BauDatei: Codable, Hashable, Sendable {
    public var quelle: BauQuelle
    /// `nil`, wenn die Datei fehlt.
    public var dateiname: String?
    /// Der Clip, aus dem die Stelle stammt; `nil`, wenn keine Kamera ein Bild hat.
    public var clipId: Kennung?
    /// Stelle in der Datei (ms ab erstem Bild; Vorschau und Original haben dieselbe Zeit).
    public var vonMs: Int
    public var bisMs: Int

    public init(quelle: BauQuelle, dateiname: String?, clipId: Kennung?, vonMs: Int, bisMs: Int) {
        self.quelle = quelle
        self.dateiname = dateiname
        self.clipId = clipId
        self.vonMs = vonMs
        self.bisMs = bisMs
    }

    enum CodingKeys: String, CodingKey {
        case quelle
        case dateiname
        case clipId = "clip_id"
        case vonMs = "von_ms"
        case bisMs = "bis_ms"
    }
}

/// Ein Stück im Bau-Plan.
public struct BauStueck: Codable, Hashable, Sendable {
    public var teilId: Kennung
    public var kamera: KameraBuchstabe
    /// Lage im Film (ms ab 0).
    public var filmVonMs: Int
    public var filmBisMs: Int
    public var zoomPromille: Int
    public var bild: BauDatei
    /// `nil` = kein Ton.
    public var ton: BauDatei?
    /// Auftrag SN: das Stück im Schnitt, wenn der Teil getrennt ist (sonst nil).
    public var stueckId: Kennung?
    /// 0…99; nil = 100 (wie aufgenommen).
    public var lautstaerke: Int?
    /// Der sichtbare Übergang am Anfang (Blende, Über Schwarz) und seine Dauer; nil = harter Schnitt.
    public var uebergang: UebergangArt?
    public var uebergangMs: Int?

    public init(teilId: Kennung, kamera: KameraBuchstabe, filmVonMs: Int, filmBisMs: Int, zoomPromille: Int,
                bild: BauDatei, ton: BauDatei?) {
        self.teilId = teilId
        self.kamera = kamera
        self.filmVonMs = filmVonMs
        self.filmBisMs = filmBisMs
        self.zoomPromille = zoomPromille
        self.bild = bild
        self.ton = ton
    }

    enum CodingKeys: String, CodingKey {
        case teilId = "teil_id"
        case kamera
        case filmVonMs = "film_von_ms"
        case filmBisMs = "film_bis_ms"
        case zoomPromille = "zoom_promille"
        case bild
        case ton
        case stueckId = "stueck_id"
        case lautstaerke
        case uebergang
        case uebergangMs = "uebergang_ms"
    }
}

/// Art einer Ebene über den Stücken.
public enum BauEbenenArt: String, Codable, Hashable, Sendable, CaseIterable {
    case bRoll = "b_roll"
    case sound
    case overlay
    case kritzelei
}

/// Etwas über den Stücken: B-Roll, Sound, Overlay-Text oder Kritzelei, mit Zeit im Film.
public struct BauEbene: Codable, Hashable, Sendable {
    public var art: BauEbenenArt
    public var teilId: Kennung
    /// Beginn im Film (ms ab 0).
    public var filmVonMs: Int
    /// Ende im Film; `nil` beim Sound (läuft, so lang er ist).
    public var filmBisMs: Int?
    /// B-Roll, Sound: der Eintrag im Material (fehlt bei frei geschriebenen Zugaben im Plan).
    public var materialId: Kennung?
    /// Dateiname aus dem Material; `nil`, wenn das Material nicht bekannt ist.
    public var dateiname: String?
    /// Overlay: der Text; B-Roll, Sound aus dem Plan: die Beschreibung.
    public var text: String?
    /// Kritzelei.
    public var striche: [Strich]?
    /// Die Korrektur, aus der die Ebene stammt; `nil` = aus dem Plan.
    public var korrekturId: Kennung?

    public init(art: BauEbenenArt, teilId: Kennung, filmVonMs: Int, filmBisMs: Int?, materialId: Kennung? = nil,
                dateiname: String? = nil, text: String? = nil, striche: [Strich]? = nil, korrekturId: Kennung? = nil) {
        self.art = art
        self.teilId = teilId
        self.filmVonMs = filmVonMs
        self.filmBisMs = filmBisMs
        self.materialId = materialId
        self.dateiname = dateiname
        self.text = text
        self.striche = striche
        self.korrekturId = korrekturId
    }

    enum CodingKeys: String, CodingKey {
        case art
        case teilId = "teil_id"
        case filmVonMs = "film_von_ms"
        case filmBisMs = "film_bis_ms"
        case materialId = "material_id"
        case dateiname
        case text
        case striche
        case korrekturId = "korrektur_id"
    }
}

/// Ein Abschnitt im Bau-Plan.
public struct BauAbschnitt: Codable, Hashable, Sendable {
    public var abschnittId: Kennung
    public var filmVonMs: Int
    public var filmBisMs: Int
    /// In Film-Reihenfolge.
    public var stuecke: [BauStueck]
    /// Je Stück: zuerst die aus dem Plan, dann die aus Korrekturen.
    public var ebenen: [BauEbene]
    /// 16 Hex-Zeichen. Gleich, solange sich im Abschnitt nichts ändert – auch wenn er im Film wandert.
    public var fingerabdruck: String

    public init(abschnittId: Kennung, filmVonMs: Int, filmBisMs: Int, stuecke: [BauStueck], ebenen: [BauEbene],
                fingerabdruck: String) {
        self.abschnittId = abschnittId
        self.filmVonMs = filmVonMs
        self.filmBisMs = filmBisMs
        self.stuecke = stuecke
        self.ebenen = ebenen
        self.fingerabdruck = fingerabdruck
    }

    enum CodingKeys: String, CodingKey {
        case abschnittId = "abschnitt_id"
        case filmVonMs = "film_von_ms"
        case filmBisMs = "film_bis_ms"
        case stuecke
        case ebenen
        case fingerabdruck
    }
}

/// Der Bau-Plan eines Videos.
public struct BauPlan: Codable, Hashable, Sendable {
    public var dauerMs: Int
    /// Je Abschnitt des Rohschnitts, in Plan-Reihenfolge.
    public var abschnitte: [BauAbschnitt]

    public init(dauerMs: Int, abschnitte: [BauAbschnitt]) {
        self.dauerMs = dauerMs
        self.abschnitte = abschnitte
    }

    enum CodingKeys: String, CodingKey {
        case dauerMs = "dauer_ms"
        case abschnitte
    }

    /// Welche Datei eines Clips auf dem Gerät gilt: die Vorschau, wenn sie da ist, sonst das Original; nil, wenn keine da ist.
    public static func datei(_ clip: Clip, vorhanden: Set<String>) -> (quelle: BauQuelle, name: String)? {
        if let v = clip.vorschauDateiname, vorhanden.contains(v) { return (.vorschau, v) }
        if vorhanden.contains(clip.dateiname) { return (.original, clip.dateiname) }
        return nil
    }

    /// Der Dateiname, der für einen Clip gilt (wie `datei`).
    public static func dateiname(_ clip: Clip, vorhanden: Set<String>) -> String? {
        datei(clip, vorhanden: vorhanden)?.name
    }

    /// Den Bau-Plan rechnen. `vorhandeneDateien`: Dateinamen, die auf dem Gerät liegen (Vorschauen und Originale).
    public static func bauen(_ rohschnitt: Rohschnitt, clips: [Clip], material: [Material],
                             vorhandeneDateien: Set<String>) -> BauPlan {
        let clipMit = Dictionary(clips.map { ($0.id, $0) }, uniquingKeysWith: { erster, _ in erster })
        let materialMit = Dictionary(material.map { ($0.id, $0) }, uniquingKeysWith: { erster, _ in erster })

        func datei(_ stelle: StelleImClip?) -> BauDatei {
            guard let stelle else { return BauDatei(quelle: .fehlt, dateiname: nil, clipId: nil, vonMs: 0, bisMs: 0) }
            let gewaehlt = clipMit[stelle.clipId].flatMap { Self.datei($0, vorhanden: vorhandeneDateien) }
            let quelle = gewaehlt?.quelle ?? .fehlt
            let name = gewaehlt?.name
            return BauDatei(quelle: quelle, dateiname: name, clipId: stelle.clipId,
                            vonMs: stelle.vonImClipMs, bisMs: stelle.bisImClipMs)
        }

        let abschnitte = rohschnitt.abschnitte.map { a -> BauAbschnitt in
            let teile = rohschnitt.stuecke.filter { $0.abschnittId == a.abschnittId }
            var stuecke: [BauStueck] = []
            var ebenen: [BauEbene] = []
            for s in teile {
                let ersteStelle = stuecke.count
                // Ohne Auslassung und Kamera-Wechsel ein Bau-Stück; sonst eins je Spanne, die bleibt (DA20), und je Kamera (SC1).
                for rest in Self.imFilm(s) {
                    for teil in Self.jeKamera(s, rest) {
                        stuecke.append(BauStueck(teilId: s.teilId, kamera: teil.strecke.buchstabe, filmVonMs: teil.filmVonMs,
                                                 filmBisMs: teil.filmBisMs, zoomPromille: s.zoomPromille,
                                                 bild: datei(teil.strecke.bild.map {
                                                     KameraSpur.verschoben($0, vonMs: teil.strecke.vonMs, bisMs: teil.strecke.bisMs,
                                                                           spanne: teil.spanne)
                                                 }),
                                                 ton: s.ton.map { datei(Self.verschoben($0, s, teil.spanne)) }))
                    }
                }
                for i in stuecke.indices[ersteStelle...] {
                    stuecke[i].stueckId = s.eigenes.stueckId
                    if s.eigenes.hoerbar < 100 { stuecke[i].lautstaerke = s.eigenes.hoerbar }
                }
                if ersteStelle < stuecke.count, let art = s.eigenes.uebergang.flatMap({ UebergangArt(wort: $0) }), art != .schnitt {
                    stuecke[ersteStelle].uebergang = art
                    stuecke[ersteStelle].uebergangMs = s.eigenes.uebergangMs ?? art.vorgabeMs
                }
                ebenen += Self.ebenen(s, materialMit)
            }
            return BauAbschnitt(abschnittId: a.abschnittId, filmVonMs: a.filmVonMs, filmBisMs: a.filmBisMs,
                                stuecke: stuecke, ebenen: ebenen,
                                fingerabdruck: Self.fingerabdruck(stuecke: stuecke, ebenen: ebenen, ab: a.filmVonMs))
        }
        return BauPlan(dauerMs: rohschnitt.dauerMs, abschnitte: abschnitte)
    }

    /// Was von einem Stück im Film bleibt (DA20): je Spanne die Lage im Film. Ohne Auslassung das ganze Stück.
    static func imFilm(_ s: RohschnittStueck) -> [(spanne: DrehSpanne, filmVonMs: Int, filmBisMs: Int)] {
        guard !s.auslassungen.isEmpty else {
            return [(DrehSpanne(vonMs: s.drehVonMs, bisMs: s.drehBisMs), s.filmVonMs, s.filmBisMs)]
        }
        var film = s.filmVonMs
        var aus: [(spanne: DrehSpanne, filmVonMs: Int, filmBisMs: Int)] = []
        for spanne in s.behalten {
            aus.append((spanne, film, film + spanne.dauerMs))
            film += spanne.dauerMs
        }
        return aus
    }

    /// Eine Spanne, die im Film bleibt, geteilt an den Kamera-Wechseln des Stücks (SC1): je Teil die Strecke der Kamera,
    /// die Spanne in Dreh-Zeit und die Lage im Film. Ohne Wechsel: die Spanne mit der Kamera des Stücks.
    static func jeKamera(_ s: RohschnittStueck, _ rest: (spanne: DrehSpanne, filmVonMs: Int, filmBisMs: Int))
        -> [(strecke: RohschnittKameraStrecke, spanne: DrehSpanne, filmVonMs: Int, filmBisMs: Int)] {
        var aus: [(strecke: RohschnittKameraStrecke, spanne: DrehSpanne, filmVonMs: Int, filmBisMs: Int)] = []
        for strecke in s.kameraStrecken {
            let von = max(strecke.vonMs, rest.spanne.vonMs)
            let bis = min(strecke.bisMs, rest.spanne.bisMs)
            guard bis > von else { continue }
            let filmVon = rest.filmVonMs + von - rest.spanne.vonMs
            aus.append((strecke, DrehSpanne(vonMs: von, bisMs: bis), filmVon, filmVon + bis - von))
        }
        return aus
    }

    /// Die Stelle im Clip für einen Teil des Stücks (Dreh-Zeit): um den Abstand zum Anfang des Stücks verschoben,
    /// nie über die Stelle des ganzen Stücks hinaus.
    static func verschoben(_ stelle: StelleImClip, _ s: RohschnittStueck, _ spanne: DrehSpanne) -> StelleImClip {
        guard spanne.vonMs != s.drehVonMs || spanne.bisMs != s.drehBisMs else { return stelle }
        var neu = stelle
        neu.vonImClipMs = min(stelle.vonImClipMs + spanne.vonMs - s.drehVonMs, stelle.bisImClipMs)
        neu.bisImClipMs = min(stelle.vonImClipMs + spanne.bisMs - s.drehVonMs, stelle.bisImClipMs)
        return neu
    }

    /// Die Ebenen eines Stücks: Zugaben aus dem Plan am Anfang (B-Roll und Overlay über das ganze Stück), dann die aus
    /// Korrekturen an ihrer Stelle. Nichts reicht über das Ende des Stücks hinaus (der Sound beginnt nur darin).
    static func ebenen(_ s: RohschnittStueck, _ materialMit: [Kennung: Material]) -> [BauEbene] {
        var aus: [BauEbene] = []
        func an(_ ms: Int) -> Int { s.filmVonMs + min(max(ms, 0), s.dauerMs) }
        for d in s.dazu {
            let name = d.materialId.flatMap { materialMit[$0]?.dateiname }
            switch d.art {
            case .bRoll:
                aus.append(BauEbene(art: .bRoll, teilId: s.teilId, filmVonMs: s.filmVonMs, filmBisMs: s.filmBisMs,
                                    materialId: d.materialId, dateiname: name, text: d.text))
            case .overlay:
                aus.append(BauEbene(art: .overlay, teilId: s.teilId, filmVonMs: s.filmVonMs, filmBisMs: s.filmBisMs,
                                    text: d.text))
            case .sound:
                aus.append(BauEbene(art: .sound, teilId: s.teilId, filmVonMs: s.filmVonMs, filmBisMs: nil,
                                    materialId: d.materialId, dateiname: name, text: d.text))
            case .tafel:
                continue
            }
        }
        for z in s.zusatz {
            let name = z.materialId.flatMap { materialMit[$0]?.dateiname }
            let von = an(z.vonMs)
            let bis = z.dauerMs.map { an(z.vonMs + $0) }
            let art: BauEbenenArt
            switch z.art {
            case .bRoll: art = .bRoll
            case .sound: art = .sound
            case .kritzelei: art = .kritzelei
            }
            aus.append(BauEbene(art: art, teilId: s.teilId, filmVonMs: von, filmBisMs: bis, materialId: z.materialId,
                                dateiname: name, striche: z.striche, korrekturId: z.korrekturId))
        }
        return aus
    }

    // MARK: - Fingerabdruck

    /// FNV-1a (64 Bit) über alles, was der Abschnitt zeigt, mit Zeiten ab seinem Beginn.
    static func fingerabdruck(stuecke: [BauStueck], ebenen: [BauEbene], ab: Int) -> String {
        var h = Fnv()
        for s in stuecke {
            h.feld("s")
            h.feld(s.teilId.text)
            h.feld(s.kamera.rawValue)
            h.zahl(s.filmVonMs - ab)
            h.zahl(s.filmBisMs - ab)
            h.zahl(s.zoomPromille)
            h.datei(s.bild)
            if let t = s.ton { h.datei(t) } else { h.feld("ohne-ton") }
            if let l = s.lautstaerke { h.feld("laut"); h.zahl(l) }
            if let u = s.uebergang { h.feld(u.rawValue); h.zahl(s.uebergangMs ?? 0) }
        }
        for e in ebenen {
            h.feld("e")
            h.feld(e.art.rawValue)
            h.feld(e.teilId.text)
            h.zahl(e.filmVonMs - ab)
            h.feld(e.filmBisMs.map { String($0 - ab) } ?? "-")
            h.feld(e.materialId?.text ?? "-")
            h.feld(e.dateiname ?? "-")
            h.feld(e.text ?? "-")
            for strich in e.striche ?? [] {
                h.feld(strich.farbe)
                h.zahl(strich.breite)
                h.feld(strich.art.rawValue)
                for p in strich.punkte {
                    for z in p { h.zahl(z) }
                    h.feld(";")
                }
            }
        }
        return h.hex
    }

    /// Die Abschnitte, die neu gebaut werden müssen: neu dazugekommen oder mit anderem Fingerabdruck
    /// (in der Reihenfolge von `neu`). Ohne alten Bau-Plan: alle.
    public static func geaenderteAbschnitte(alt: BauPlan?, neu: BauPlan) -> [Kennung] {
        var vorher: [Kennung: String] = [:]
        for a in alt?.abschnitte ?? [] where vorher[a.abschnittId] == nil { vorher[a.abschnittId] = a.fingerabdruck }
        return neu.abschnitte.filter { vorher[$0.abschnittId] != $0.fingerabdruck }.map(\.abschnittId)
    }
}

/// FNV-1a, 64 Bit. Jedes Feld endet mit einem Trennzeichen, damit „ab“+„c“ nicht „a“+„bc“ gleicht.
struct Fnv {
    private(set) var wert: UInt64 = 0xcbf2_9ce4_8422_2325
    private static let primzahl: UInt64 = 0x0000_0100_0000_01b3

    mutating func byte(_ x: UInt8) {
        wert ^= UInt64(x)
        wert = wert &* Self.primzahl
    }

    mutating func feld(_ text: String) {
        for x in text.utf8 { byte(x) }
        byte(0x1f)
    }

    mutating func zahl(_ z: Int) {
        feld(String(z))
    }

    mutating func datei(_ d: BauDatei) {
        feld(d.quelle.rawValue)
        feld(d.dateiname ?? "-")
        feld(d.clipId?.text ?? "-")
        zahl(d.vonMs)
        zahl(d.bisMs)
    }

    var hex: String {
        let s = String(wert, radix: 16)
        return String(repeating: "0", count: 16 - s.count) + s
    }
}
