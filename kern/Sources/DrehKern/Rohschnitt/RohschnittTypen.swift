import Foundation

// Rohschnitt (Auftrag S23): Typen der Eingabe und des Ergebnisses.
// Der Rohschnitt wird jedes Mal neu berechnet und nie gespeichert (Rechnung: `Rohschnitt.rechnen`).

/// Alles, woraus der Rohschnitt entsteht.
public struct RohschnittEingabe: Hashable, Sendable {
    public var plan: Plan
    /// Alle Drehs des Videos mit ihren Ereignissen.
    public var drehs: [DrehMitEreignissen]
    /// Clips aller Geräte (mit `start_dreh_ms` und `uhr_genauigkeit_ms`, S02).
    public var clips: [Clip]
    public var geraete: [Geraet]
    /// Die Haupt-Kamera (Vorgabe D).
    public var hauptKamera: KameraBuchstabe
    /// Das Gerät, von dem der Ton kommt (Vorgabe D).
    public var tonGeraet: KameraBuchstabe
    /// Korrekturen von Hand (S24): die wirksamen des Schnitt-Dokuments (`SchnittDokument.wirksameKorrekturen`).
    public var korrekturen: [RohschnittKorrektur]
    /// Uhren je Dreh (Kennung des Drehs). Fehlt ein Dreh: es gilt nur, was an den Clips steht (`start_dreh_ms`).
    public var uhren: [Kennung: DrehUhren]
    /// Das Material des Kanals (S24). Gesetzt: Korrekturen mit Material, das hier fehlt oder im Papierkorb liegt,
    /// werden übersprungen („verwaist“). `nil` = nicht geprüft.
    public var material: [Material]?
    /// Stille überspringen (DA20); `.aus` = wie vor DA20.
    public var stille: StilleEinstellung
    /// Transkripte der Clips der Regie (Wörter mit Zeiten): daraus die Sprechstellen für die Stille.
    public var transkripte: [Transkript]
    /// Weitere Sprechstellen (Dreh-Zeit), z. B. aus der Lautstärke (DA16). Zählen wie Wörter.
    public var sprechstellen: [Sprechstelle]
    /// Weitere gerechnete Auslassungen (Dreh-Zeit), z. B. das Stück vor „Nochmal“.
    public var weitereAuslassungen: [AuslassungsSpanne]
    /// Gemessene Lautstärke je Clip der Regie (Kennung des Clips, DA16): Stille-Auslassungen rasten an der echten Stille
    /// ein. Fehlt ein Clip: wie vor DA16.
    public var pegel: [Kennung: Pegel]

    public init(
        plan: Plan,
        drehs: [DrehMitEreignissen],
        clips: [Clip],
        geraete: [Geraet],
        hauptKamera: KameraBuchstabe = .d,
        tonGeraet: KameraBuchstabe = .d,
        korrekturen: [RohschnittKorrektur] = [],
        uhren: [Kennung: DrehUhren] = [:],
        material: [Material]? = nil,
        stille: StilleEinstellung = .aus,
        transkripte: [Transkript] = [],
        sprechstellen: [Sprechstelle] = [],
        weitereAuslassungen: [AuslassungsSpanne] = [],
        pegel: [Kennung: Pegel] = [:]
    ) {
        self.plan = plan
        self.drehs = drehs
        self.clips = clips
        self.geraete = geraete
        self.hauptKamera = hauptKamera
        self.tonGeraet = tonGeraet
        self.korrekturen = korrekturen
        self.uhren = uhren
        self.material = material
        self.stille = stille
        self.transkripte = transkripte
        self.sprechstellen = sprechstellen
        self.weitereAuslassungen = weitereAuslassungen
        self.pegel = pegel
    }
}

/// Warum eine Kamera gewählt ist.
public enum KameraGrund: String, Codable, Hashable, Sendable, CaseIterable {
    /// Der Kamera-Wunsch des Teils.
    case plan
    /// Ohne Wunsch (oder Wunsch A): die Haupt-Kamera.
    case vorgabe
    /// Die gewünschte Kamera hatte kein Bild.
    case ersatz
    /// Von Hand geändert (ab S24).
    case korrektur
}

/// Art eines Grundes für ein „?“. Reihenfolge = Reihenfolge der Sätze an einer Stelle.
public enum UnsicherArt: String, Codable, Hashable, Sendable, CaseIterable {
    case teilFehlt = "teil_fehlt"
    case takeFrage = "take_frage"
    /// Seit der Take-Wahl von Hand gibt es einen neueren guten Take (S24).
    case neuerTake = "neuer_take"
    case zuordnung
    case abdeckung
    case kamera
    case keinBild = "kein_bild"
    case tonFehlt = "ton_fehlt"
    case uhr
}

/// Ein Grund für ein „?“ mit dem Satz, der ihn erklärt.
public struct RohschnittGrund: Codable, Hashable, Sendable {
    public var art: UnsicherArt
    public var satz: String

    public init(art: UnsicherArt, satz: String) {
        self.art = art
        self.satz = satz
    }
}

/// Eine unsichere Stelle („?“): je Teil höchstens eine, mit allen Gründen.
public struct UnsichereStelle: Codable, Hashable, Sendable {
    public var teilId: Kennung
    public var filmMs: Int
    public var gruende: [RohschnittGrund]

    public init(teilId: Kennung, filmMs: Int, gruende: [RohschnittGrund]) {
        self.teilId = teilId
        self.filmMs = filmMs
        self.gruende = gruende
    }

    enum CodingKeys: String, CodingKey {
        case teilId = "teil_id"
        case filmMs = "film_ms"
        case gruende
    }
}

/// Der verwendete Take eines Stücks.
public struct RohschnittTake: Codable, Hashable, Sendable {
    public var drehId: Kennung
    /// Nummer je Teil über alle Drehs (wie `Take.nummer`).
    public var nummer: Int
    /// Beginn und Ende in ms ab Start des Drehs (wie `Take.vonMs`, `Take.bisMs`).
    public var vonMs: Int
    public var bisMs: Int

    public init(drehId: Kennung, nummer: Int, vonMs: Int, bisMs: Int) {
        self.drehId = drehId
        self.nummer = nummer
        self.vonMs = vonMs
        self.bisMs = bisMs
    }

    enum CodingKeys: String, CodingKey {
        case drehId = "dreh_id"
        case nummer
        case vonMs = "von_ms"
        case bisMs = "bis_ms"
    }
}

/// Die gewählte Kamera eines Stücks.
public struct RohschnittKamera: Codable, Hashable, Sendable {
    public var buchstabe: KameraBuchstabe
    /// Platz des Geräts („nah“), sonst die Vorgabe des Buchstabens.
    public var platz: String
    public var grund: KameraGrund
    /// Das Gerät, dessen Bild genommen wird; fehlt, wenn kein Gerät mit diesem Buchstaben ein Bild hat.
    public var geraetId: Kennung?

    public init(buchstabe: KameraBuchstabe, platz: String, grund: KameraGrund, geraetId: Kennung?) {
        self.buchstabe = buchstabe
        self.platz = platz
        self.grund = grund
        self.geraetId = geraetId
    }

    enum CodingKeys: String, CodingKey {
        case buchstabe
        case platz
        case grund
        case geraetId = "geraet_id"
    }
}

/// Wo ein Stück in einem Clip liegt (Bild oder Ton).
public struct StelleImClip: Codable, Hashable, Sendable {
    public var kamera: KameraBuchstabe
    public var geraetId: Kennung
    public var clipId: Kennung
    /// ms ab erstem Bild des Clips (Uhr des Geräts).
    public var vonImClipMs: Int
    public var bisImClipMs: Int
    /// Wie genau die Stelle bekannt ist (Regie 0); `nil` = Uhr nicht gemessen.
    public var genauigkeitMs: Int?

    public init(kamera: KameraBuchstabe, geraetId: Kennung, clipId: Kennung,
                vonImClipMs: Int, bisImClipMs: Int, genauigkeitMs: Int?) {
        self.kamera = kamera
        self.geraetId = geraetId
        self.clipId = clipId
        self.vonImClipMs = vonImClipMs
        self.bisImClipMs = bisImClipMs
        self.genauigkeitMs = genauigkeitMs
    }

    enum CodingKeys: String, CodingKey {
        case kamera
        case geraetId = "geraet_id"
        case clipId = "clip_id"
        case vonImClipMs = "von_im_clip_ms"
        case bisImClipMs = "bis_im_clip_ms"
        case genauigkeitMs = "genauigkeit_ms"
    }
}

/// Ein Stück des Rohschnitts: ein Take eines Teils an seiner Stelle im Film.
public struct RohschnittStueck: Codable, Hashable, Sendable {
    public var teilId: Kennung
    public var abschnittId: Kennung
    public var take: RohschnittTake
    /// Lage im Film (ms ab 0).
    public var filmVonMs: Int
    public var filmBisMs: Int
    /// Lage im Dreh (Dreh-Zeit, mit Zugabe).
    public var drehVonMs: Int
    public var drehBisMs: Int
    public var kamera: RohschnittKamera
    /// 1000 oder 1080.
    public var zoomPromille: Int
    /// Je Kamera, die das ganze Stück aufgenommen hat (Reihenfolge A, B, C, D).
    public var bild: [StelleImClip]
    /// `nil` = kein Gerät hat den Ton.
    public var ton: StelleImClip?
    /// Overlay, B-Roll und Sound aus dem Plan (Tafeln nicht), am Anfang des Teils.
    /// Overlay-Texte nach Korrektur; B-Roll, die eine Korrektur getauscht oder entfernt hat, fehlt hier (S24).
    public var dazu: [Dazu]
    /// Was Korrekturen dazulegen (S24): B-Roll, Sounds, Kritzeleien. In der Reihenfolge der Korrekturen.
    public var zusatz: [RohschnittZusatz]
    /// Was der Film aus dem Stück überspringt (DA20): Dreh-Zeit, innerhalb von `drehVonMs`…`drehBisMs`, geordnet, ohne
    /// Überlappung. Länge im Film = `drehBisMs - drehVonMs - ausgelassenMs`. Leer = das ganze Stück (fehlt dann im JSON).
    public var auslassungen: [RohschnittAuslassung]
    /// Kamera-Wechsel im Stück (SC1, Konzept DA 2.9): lückenlos über `drehVonMs`…`drehBisMs`, geordnet. Leer = das ganze Stück
    /// auf `kamera` (fehlt dann im JSON). Immer vollständig: `kameraStrecken`.
    public var kameraSpur: [RohschnittKameraStrecke] = []
    /// Auftrag SN: getrennt, Lautstärke, Übergang. Alles auf Vorgabe fehlt im JSON.
    public var eigenes: StueckEigenes = .vorgabe

    /// Das Stück: ungetrennt und vorn die Kennung des Teils, sonst die der Trennung, mit der es beginnt.
    public var id: Kennung { eigenes.stueckId ?? teilId }
    public var dauerMs: Int { filmBisMs - filmVonMs }

    public init(teilId: Kennung, abschnittId: Kennung, take: RohschnittTake,
                filmVonMs: Int, filmBisMs: Int, drehVonMs: Int, drehBisMs: Int,
                kamera: RohschnittKamera, zoomPromille: Int, bild: [StelleImClip], ton: StelleImClip?, dazu: [Dazu],
                zusatz: [RohschnittZusatz] = [], auslassungen: [RohschnittAuslassung] = [],
                kameraSpur: [RohschnittKameraStrecke] = [], eigenes: StueckEigenes = .vorgabe) {
        self.teilId = teilId
        self.abschnittId = abschnittId
        self.take = take
        self.filmVonMs = filmVonMs
        self.filmBisMs = filmBisMs
        self.drehVonMs = drehVonMs
        self.drehBisMs = drehBisMs
        self.kamera = kamera
        self.zoomPromille = zoomPromille
        self.bild = bild
        self.ton = ton
        self.dazu = dazu
        self.zusatz = zusatz
        self.auslassungen = auslassungen
        self.kameraSpur = kameraSpur
        self.eigenes = eigenes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        teilId = try c.decode(Kennung.self, forKey: .teilId)
        abschnittId = try c.decode(Kennung.self, forKey: .abschnittId)
        take = try c.decode(RohschnittTake.self, forKey: .take)
        filmVonMs = try c.decode(Int.self, forKey: .filmVonMs)
        filmBisMs = try c.decode(Int.self, forKey: .filmBisMs)
        drehVonMs = try c.decode(Int.self, forKey: .drehVonMs)
        drehBisMs = try c.decode(Int.self, forKey: .drehBisMs)
        kamera = try c.decode(RohschnittKamera.self, forKey: .kamera)
        zoomPromille = try c.decode(Int.self, forKey: .zoomPromille)
        bild = try c.decode([StelleImClip].self, forKey: .bild)
        ton = try c.decodeIfPresent(StelleImClip.self, forKey: .ton)
        dazu = try c.decode([Dazu].self, forKey: .dazu)
        zusatz = try c.decode([RohschnittZusatz].self, forKey: .zusatz)
        auslassungen = try c.decodeIfPresent([RohschnittAuslassung].self, forKey: .auslassungen) ?? []
        kameraSpur = try c.decodeIfPresent([RohschnittKameraStrecke].self, forKey: .kameraSpur) ?? []
        eigenes = try c.decodeIfPresent(StueckEigenes.self, forKey: .eigenes) ?? .vorgabe
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(teilId, forKey: .teilId)
        try c.encode(abschnittId, forKey: .abschnittId)
        try c.encode(take, forKey: .take)
        try c.encode(filmVonMs, forKey: .filmVonMs)
        try c.encode(filmBisMs, forKey: .filmBisMs)
        try c.encode(drehVonMs, forKey: .drehVonMs)
        try c.encode(drehBisMs, forKey: .drehBisMs)
        try c.encode(kamera, forKey: .kamera)
        try c.encode(zoomPromille, forKey: .zoomPromille)
        try c.encode(bild, forKey: .bild)
        try c.encodeIfPresent(ton, forKey: .ton)
        try c.encode(dazu, forKey: .dazu)
        try c.encode(zusatz, forKey: .zusatz)
        if !auslassungen.isEmpty { try c.encode(auslassungen, forKey: .auslassungen) }
        if !kameraSpur.isEmpty { try c.encode(kameraSpur, forKey: .kameraSpur) }
        if eigenes != .vorgabe { try c.encode(eigenes, forKey: .eigenes) }
    }

    enum CodingKeys: String, CodingKey {
        case teilId = "teil_id"
        case abschnittId = "abschnitt_id"
        case take
        case filmVonMs = "film_von_ms"
        case filmBisMs = "film_bis_ms"
        case drehVonMs = "dreh_von_ms"
        case drehBisMs = "dreh_bis_ms"
        case kamera
        case zoomPromille = "zoom_promille"
        case bild
        case ton
        case dazu
        case zusatz
        case auslassungen
        case kameraSpur = "kamera_spur"
        case eigenes
    }
}

/// Art einer Zugabe durch eine Korrektur.
public enum ZusatzArt: String, Codable, Hashable, Sendable, CaseIterable {
    case bRoll = "b_roll"
    case sound
    case kritzelei
}

/// Was eine Korrektur zu einem Stück dazulegt. Zeiten in ms ab Beginn des Stücks; reicht etwas über das Ende des
/// Stücks, wird es im Bau-Plan am Ende abgeschnitten.
public struct RohschnittZusatz: Codable, Hashable, Sendable {
    public var art: ZusatzArt
    /// Die Korrektur, die es dazulegt.
    public var korrekturId: Kennung
    /// B-Roll, Sound.
    public var materialId: Kennung?
    public var vonMs: Int
    /// B-Roll, Kritzelei; `nil` beim Sound (läuft, so lang er ist).
    public var dauerMs: Int?
    /// Kritzelei.
    public var striche: [Strich]?

    public init(art: ZusatzArt, korrekturId: Kennung, materialId: Kennung? = nil, vonMs: Int,
                dauerMs: Int? = nil, striche: [Strich]? = nil) {
        self.art = art
        self.korrekturId = korrekturId
        self.materialId = materialId
        self.vonMs = vonMs
        self.dauerMs = dauerMs
        self.striche = striche
    }

    enum CodingKeys: String, CodingKey {
        case art
        case korrekturId = "korrektur_id"
        case materialId = "material_id"
        case vonMs = "von_ms"
        case dauerMs = "dauer_ms"
        case striche
    }
}

/// Warum eine Korrektur nicht angewendet wurde.
public enum UebersprungenGrund: String, Codable, Hashable, Sendable, CaseIterable {
    /// Teil, Take, Zugabe oder Material gibt es nicht (mehr). Die Korrektur bleibt im Dokument.
    case verwaist
    /// Die gewählte Kamera hat dieses Stück nicht aufgenommen.
    case keinBild = "kein_bild"
}

/// Eine Korrektur, die nicht angewendet wurde (sie bleibt im Schnitt-Dokument).
public struct RohschnittUebersprungen: Codable, Hashable, Sendable {
    public var korrekturId: Kennung
    public var teilId: Kennung
    public var grund: UebersprungenGrund

    public init(korrekturId: Kennung, teilId: Kennung, grund: UebersprungenGrund) {
        self.korrekturId = korrekturId
        self.teilId = teilId
        self.grund = grund
    }

    enum CodingKeys: String, CodingKey {
        case korrekturId = "korrektur_id"
        case teilId = "teil_id"
        case grund
    }
}

/// Lage eines Abschnitts im Film. Ohne Stück: Länge 0 an der Stelle, wo er stünde.
public struct RohschnittAbschnitt: Codable, Hashable, Sendable {
    public var abschnittId: Kennung
    public var filmVonMs: Int
    public var filmBisMs: Int

    public var dauerMs: Int { filmBisMs - filmVonMs }

    public init(abschnittId: Kennung, filmVonMs: Int, filmBisMs: Int) {
        self.abschnittId = abschnittId
        self.filmVonMs = filmVonMs
        self.filmBisMs = filmBisMs
    }

    enum CodingKeys: String, CodingKey {
        case abschnittId = "abschnitt_id"
        case filmVonMs = "film_von_ms"
        case filmBisMs = "film_bis_ms"
    }
}

/// Art eines Markers im Rohschnitt.
public enum RohschnittMarkerArt: String, Codable, Hashable, Sendable, CaseIterable {
    /// Knopf „Merken“ im Dreh.
    case merken
    /// Wunsch A: hier gehört das Bild der Kamera A hin.
    case kameraA = "kamera_a"
    /// Effekt von Hand (S24), Text = Name des Effekts.
    case effekt
    /// Übergang von Hand (S24) am Anfang des Teils, Text = Name des Übergangs.
    case uebergang
}

/// Ein Marker im Film.
public struct RohschnittMarker: Codable, Hashable, Sendable {
    public var art: RohschnittMarkerArt
    public var text: String
    public var filmMs: Int
    public var teilId: Kennung

    public init(art: RohschnittMarkerArt, text: String, filmMs: Int, teilId: Kennung) {
        self.art = art
        self.text = text
        self.filmMs = filmMs
        self.teilId = teilId
    }

    enum CodingKeys: String, CodingKey {
        case art
        case text
        case filmMs = "film_ms"
        case teilId = "teil_id"
    }
}

/// Der Rohschnitt eines Videos. JSON-Form: `schema/rohschnitt.schema.json`.
public struct Rohschnitt: Codable, Hashable, Sendable {
    public var dauerMs: Int
    /// Je Abschnitt des Plans, in Plan-Reihenfolge.
    public var abschnitte: [RohschnittAbschnitt]
    /// In Film-Reihenfolge, lückenlos ab 0.
    public var stuecke: [RohschnittStueck]
    /// In Film-Reihenfolge, je Teil höchstens eine.
    public var unsicher: [UnsichereStelle]
    /// In Film-Reihenfolge.
    public var marker: [RohschnittMarker]
    /// Korrekturen, die nicht angewendet wurden (S24), in der Reihenfolge der Korrekturen.
    public var uebersprungen: [RohschnittUebersprungen]

    public init(dauerMs: Int, abschnitte: [RohschnittAbschnitt], stuecke: [RohschnittStueck],
                unsicher: [UnsichereStelle], marker: [RohschnittMarker], uebersprungen: [RohschnittUebersprungen] = []) {
        self.dauerMs = dauerMs
        self.abschnitte = abschnitte
        self.stuecke = stuecke
        self.unsicher = unsicher
        self.marker = marker
        self.uebersprungen = uebersprungen
    }

    enum CodingKeys: String, CodingKey {
        case dauerMs = "dauer_ms"
        case abschnitte
        case stuecke
        case unsicher
        case marker
        case uebersprungen
    }
}
