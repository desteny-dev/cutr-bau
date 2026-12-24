import Foundation

/// Der Name eines frei gedrehten Clips: `FREI_<JJJJMMTT>_<Gerät A–D>_<Nr 3-stellig>.mov`, z. B. `FREI_20261210_D_001.mov`.
/// Der Tag ist der Tag in Wien (Takt.standardZeitzone), an dem der Clip beginnt; die Nummer zählt je Tag und Gerät.
public struct FreiClipname: Hashable, Sendable, CustomStringConvertible {
    public static let vorsilbe = "FREI"

    public var tag: Kalendertag
    public var geraet: KameraBuchstabe
    /// 1–999.
    public var nummer: Int

    public init?(tag: Kalendertag, geraet: KameraBuchstabe, nummer: Int) {
        guard (1...999).contains(nummer), (0...9999).contains(tag.jahr) else { return nil }
        self.tag = tag
        self.geraet = geraet
        self.nummer = nummer
    }

    /// Liest `FREI_20261210_D_001.mov`; nil, wenn der Name der Regel nicht folgt.
    public init?(text: String) {
        let endung = "." + Clipname.endung
        guard text.hasSuffix(endung) else { return nil }
        let teile = text.dropLast(endung.count).split(separator: "_", omittingEmptySubsequences: false)
        guard teile.count == 4, teile[0] == FreiClipname.vorsilbe else { return nil }
        let datum = Array(teile[1].utf8)
        let nummer = Array(teile[3].utf8)
        guard datum.count == 8,
              let jahr = Ziffern.zahl(datum, 0, 4), let monat = Ziffern.zahl(datum, 4, 6), let tag = Ziffern.zahl(datum, 6, 8),
              (1...12).contains(monat), (1...Kalenderrechnung.tageImMonat(jahr: jahr, monat: monat)).contains(tag),
              nummer.count == 3, let laufend = Ziffern.zahl(nummer, 0, 3),
              let geraet = KameraBuchstabe(rawValue: String(teile[2]))
        else { return nil }
        self.init(tag: Kalendertag(jahr: jahr, monat: monat, tag: tag), geraet: geraet, nummer: laufend)
    }

    public var text: String {
        FreiClipname.vorsilbe + "_" + Ziffern.text(tag.jahr, 4) + Ziffern.text(tag.monat, 2) + Ziffern.text(tag.tag, 2)
            + "_" + geraet.rawValue + "_" + Ziffern.text(nummer, 3) + "." + Clipname.endung
    }

    /// Ohne Endung, z. B. `FREI_20261210_D_001` (so heißt auch der Material-Eintrag).
    public var ohneEndung: String {
        String(text.dropLast(Clipname.endung.count + 1))
    }

    public var description: String { text }
}

/// Frei drehen: Aufnahme ohne Video und ohne Teile; jeder fertige Clip wird ein Eintrag im Bereich Clips,
/// im Ordner „Frei gedreht“ (wird bei Bedarf angelegt).
public enum FreiDrehen {
    public static let ordnerName = "Frei gedreht"

    /// Der Dreh: Art `frei`, ohne Video, ohne Teile, Nummer 1.
    public static func dreh(id: Kennung = Kennung(), start: Zeitpunkt, ende: Zeitpunkt? = nil) -> Dreh {
        Dreh(id: id, videoId: nil, nummer: 1, art: .frei, teilIds: [], start: start, ende: ende)
    }

    /// Der Kalendertag eines Zeitpunkts in der Zeitzone (Standard: Wien).
    public static func tag(_ zeitpunkt: Zeitpunkt, zeitzone: TimeZone = Takt.standardZeitzone) -> Kalendertag {
        Kalendertag(zeitpunkt: zeitpunkt, zeitzone: zeitzone)
    }

    /// Der Name des nächsten Clips: Nummer = höchste vorhandene Nummer desselben Tags + 1, über alle Geräte gezählt
    /// (zwei Geräte mit demselben Buchstaben „D“ am selben Tag ergäben sonst zweimal `FREI_20261210_D_001.mov`, FP2 M7).
    /// `vorhandene` = Dateinamen der Clips, die es schon gibt (fremde Namen werden übergangen). nil nach 999 Clips.
    public static func naechsterName(
        start: Zeitpunkt,
        geraet: KameraBuchstabe,
        vorhandene: [String],
        zeitzone: TimeZone = Takt.standardZeitzone
    ) -> FreiClipname? {
        let heute = tag(start, zeitzone: zeitzone)
        let hoechste = vorhandene
            .compactMap(FreiClipname.init(text:))
            .filter { $0.tag == heute }
            .map(\.nummer)
            .max() ?? 0
        return FreiClipname(tag: heute, geraet: geraet, nummer: hoechste + 1)
    }

    /// Ein neuer Clip im freien Dreh (`ziel = material`), mit dem nächsten freien Namen.
    public static func clip(
        id: Kennung = Kennung(),
        dreh: Dreh,
        geraet: Geraet,
        start: Zeitpunkt,
        dauerMs: Int,
        bildrate: Int = KameraFormat.zielBildrate,
        vorhandene: [String],
        zeitzone: TimeZone = Takt.standardZeitzone
    ) -> Clip? {
        guard dreh.art == .frei,
              let name = naechsterName(start: start, geraet: geraet.buchstabe, vorhandene: vorhandene, zeitzone: zeitzone)
        else { return nil }
        return Clip(id: id, drehId: dreh.id, geraetId: geraet.id, dateiname: name.text, start: start,
                    dauerMs: dauerMs, bildrate: bildrate, ziel: .material)
    }

    /// Der Ordner „Frei gedreht“ im Bereich Clips des Kanals: vorhanden (neu = false) oder neu angelegt (neu = true).
    public static func ordner(kanalId: Kennung, vorhandene: [MaterialOrdner], neueId: Kennung = Kennung())
        -> (ordner: MaterialOrdner, neu: Bool) {
        let schluessel = MaterialPruefung.ordnerSchluessel(ordnerName)
        if let da = vorhandene.first(where: {
            $0.kanalId == kanalId && $0.bereich == .clips && !$0.imPapierkorb
                && MaterialPruefung.ordnerSchluessel($0.name) == schluessel
        }) {
            return (da, false)
        }
        return (MaterialOrdner(id: neueId, kanalId: kanalId, bereich: .clips, name: ordnerName), true)
    }

    /// Fertiger Clip → Material-Eintrag (Bereich Clips, Ordner „Frei gedreht“, herkunft frei_gedreht, clip_id gesetzt).
    /// Name = Clip-Name ohne Endung; angelegt = Ende des Clips; liegt auf dem Gerät, das ihn gedreht hat.
    /// Gibt den neuen Ordner mit zurück, wenn er erst angelegt werden musste.
    public static func eintrag(
        clip: Clip,
        kanalId: Kennung,
        ordner: [MaterialOrdner],
        breite: Int,
        hoehe: Int,
        groesseBytes: Int,
        vorschauBild: String? = nil,
        id: Kennung = Kennung(),
        neueOrdnerId: Kennung = Kennung()
    ) -> (eintrag: Material, neuerOrdner: MaterialOrdner?) {
        let (zielOrdner, neu) = self.ordner(kanalId: kanalId, vorhandene: ordner, neueId: neueOrdnerId)
        let name = FreiClipname(text: clip.dateiname)?.ohneEndung ?? TextRegel.ohneEndung(clip.dateiname)
        let eintrag = Material(
            id: id,
            kanalId: kanalId,
            bereich: .clips,
            ordnerId: zielOrdner.id,
            name: name,
            dateiname: clip.dateiname,
            dauerMs: clip.dauerMs,
            breite: breite,
            hoehe: hoehe,
            groesseBytes: groesseBytes,
            tags: [],
            // Der feste Clip-Name sagt nichts über den Inhalt; nur die Ableitungen (hochkant/quer).
            tagsKi: TagVorschlag.vorschlag(dateiname: nil, bereich: .clips, dauerMs: clip.dauerMs, breite: breite, hoehe: hoehe),
            herkunft: .freiGedreht,
            clipId: clip.id,
            liegtAuf: [.geraet(clip.geraetId)],
            vorschauBild: vorschauBild,
            angelegtAm: Zeitpunkt(millisekunden: clip.start.millisekunden + clip.dauerMs))
        return (eintrag, neu ? zielOrdner : nil)
    }

    /// Stellen der Marker „Merken“ (ms ab Start des Drehs), ohne zurückgenommene. Gilt auch für freie Drehs.
    public static func merkStellen(_ d: DrehMitEreignissen) -> [Int] {
        let alle = TakeAbleitung.nachZeit(d.ereignisse)
        let weg = TakeAbleitung.aufgehoben(alle)
        return alle.filter { $0.art == .merken && !weg.contains($0.id) }.map(\.zeitMs)
    }
}
