import Foundation

/// Ein Kenn-Wort der Erkennung am Gerät (englisch), mit Sicherheit 0–100.
public struct KennWort: Hashable, Sendable {
    public var wort: String
    public var sicherheit: Int

    public init(_ wort: String, sicherheit: Int) {
        self.wort = wort
        self.sicherheit = sicherheit
    }
}

/// Tag-Vorschlag für einen Eintrag aus drei Quellen:
/// (a) Wörter aus Dateiname und Ordner-Name, (b) Kenn-Wörter der Erkennung, übersetzt über `KennWoerter`,
/// (c) feste Ableitungen (Sound unter 5 s → effekt, über 30 s → musik; hochkant/quer).
///
/// Punkte: Wort im Dateinamen 60, im Ordner-Namen 50, Kenn-Wort = seine Sicherheit (unter 30 fällt weg),
/// effekt/musik 40, hochkant/quer 30. Kommt ein Tag aus mehreren Quellen, zählen alle Punkte zusammen.
/// Reihenfolge: mehr Punkte zuerst, bei Gleichstand wie zuerst gefunden. Höchstens 5.
public enum TagVorschlag {
    public static let hoechstens = 5
    public static let mindestSicherheit = 30
    static let punkteDateiname = 60
    static let punkteOrdner = 50
    static let punkteDauer = 40
    static let punkteForm = 30
    /// Sound kürzer als das → „effekt“.
    public static let effektBisMs = 5000
    /// Sound länger als das → „musik“.
    public static let musikAbMs = 30_000

    /// Wörter aus Dateinamen, die nie ein Tag werden (Geräte, Formate, Bearbeitungs-Vermerke).
    /// Dazu kommen immer die Füllwörter (`TextRegel.istFuellwort`: „mit“, „und“, „the“).
    static let stoppwoerter: Set<String> = [
        "final", "neu", "neue", "kopie", "copy", "img", "vid", "dsc", "dji", "gopr", "pxl", "mov", "wav", "mp",
        "mp3", "mp4", "version", "edit", "bearbeitet", "export", "take",
    ]

    public static func vorschlag(
        dateiname: String?,
        ordnerName: String? = nil,
        kennWoerter: [KennWort] = [],
        bereich: MaterialBereich,
        dauerMs: Int? = nil,
        breite: Int? = nil,
        hoehe: Int? = nil,
        vorhandene: [String] = []
    ) -> [String] {
        var punkte: [String: Int] = [:]
        var reihenfolge: [String] = []
        func dazu(_ tag: String, _ wert: Int) {
            guard TagRegel.istGueltig(tag), !vorhandene.contains(tag) else { return }
            if punkte[tag] == nil { reihenfolge.append(tag) }
            punkte[tag, default: 0] += wert
        }
        // Je Quelle zählt ein Tag nur einmal.
        for wort in einmalig(dateiname.map { woerter(TextRegel.ohneEndung($0)) } ?? []) { dazu(wort, punkteDateiname) }
        for wort in einmalig(ordnerName.map(woerter) ?? []) { dazu(wort, punkteOrdner) }
        var kennBeste: [String: Int] = [:]
        var kennReihe: [String] = []
        for k in kennWoerter where k.sicherheit >= mindestSicherheit {
            guard let tag = KennWoerter.deutsch(k.wort) else { continue }
            if kennBeste[tag] == nil { kennReihe.append(tag) }
            kennBeste[tag] = max(kennBeste[tag] ?? 0, min(k.sicherheit, 100))
        }
        for tag in kennReihe { dazu(tag, kennBeste[tag]!) }
        for (tag, wert) in ableitungen(bereich: bereich, dauerMs: dauerMs, breite: breite, hoehe: hoehe) {
            dazu(tag, wert)
        }
        let geordnet = reihenfolge.enumerated()
            .sorted { (punkte[$0.element]!, -$0.offset) > (punkte[$1.element]!, -$1.offset) }
            .map(\.element)
        return Array(geordnet.prefix(hoechstens))
    }

    /// Vorschlag für einen vorhandenen Eintrag (seine bestätigten Tags werden nicht noch einmal vorgeschlagen).
    public static func vorschlag(fuer m: Material, ordnerName: String? = nil, kennWoerter: [KennWort] = []) -> [String] {
        vorschlag(dateiname: m.dateiname, ordnerName: ordnerName, kennWoerter: kennWoerter, bereich: m.bereich,
                  dauerMs: m.dauerMs, breite: m.breite, hoehe: m.hoehe, vorhandene: m.tags)
    }

    /// Feste Ableitungen mit Punkten.
    static func ableitungen(bereich: MaterialBereich, dauerMs: Int?, breite: Int?, hoehe: Int?) -> [(String, Int)] {
        var liste: [(String, Int)] = []
        if bereich == .sounds, let dauer = dauerMs {
            if dauer < effektBisMs { liste.append((SoundArt.effekt.rawValue, punkteDauer)) }
            if dauer > musikAbMs { liste.append((SoundArt.musik.rawValue, punkteDauer)) }
        }
        if bereich.hatBild, let breite, let hoehe {
            if hoehe > breite { liste.append(("hochkant", punkteForm)) }
            if breite > hoehe { liste.append(("quer", punkteForm)) }
        }
        return liste
    }

    /// Jedes Element einmal, in der Reihenfolge des ersten Auftretens.
    static func einmalig(_ liste: [String]) -> [String] {
        var gesehen = Set<String>()
        return liste.filter { gesehen.insert($0).inserted }
    }

    /// Wörter eines Namens als Tags: getrennt an Trennzeichen, Groß-Klein-Wechsel (`HammerSchlag`) und Ziffern;
    /// klein geschrieben; Ziffern-Folgen, Wörter unter 2 Zeichen, Stoppwörter und Füllwörter fallen weg.
    static func woerter(_ text: String) -> [String] {
        var stuecke: [String] = []
        var aktuell = ""
        var vorher: Character?
        for c in text {
            let teil = c.isLetter || c.isNumber
            if !teil {
                if !aktuell.isEmpty { stuecke.append(aktuell); aktuell = "" }
                vorher = nil
                continue
            }
            if let v = vorher, !aktuell.isEmpty {
                let wechsel = (v.isLowercase && c.isUppercase) || (v.isLetter && c.isNumber) || (v.isNumber && c.isLetter)
                if wechsel { stuecke.append(aktuell); aktuell = "" }
            }
            aktuell.append(c)
            vorher = c
        }
        if !aktuell.isEmpty { stuecke.append(aktuell) }
        return stuecke
            .map { $0.lowercased() }
            .filter { wort in
                wort.count >= 2 && !wort.allSatisfy({ $0.isNumber }) && !stoppwoerter.contains(wort) && !TextRegel.istFuellwort(wort)
            }
    }
}
