import Foundation

// Auftrag S24: Vorschläge beim Korrigieren – ohne KI, nur aus Plan, Material und früheren Korrekturen.

/// Vorschläge für B-Roll, Sounds und Effekte.
public enum KorrekturVorschlaege {
    /// So viele Vorschläge höchstens.
    public static let hoechstens = 6
    /// Die festen Effekt-Namen (Reihenfolge = Anzeige).
    public static let effektNamen = ["Zoom-Ruck", "Text-Einblendung", "Wackler"]
    /// Kürzere Wörter zählen nicht für die Suche (außer sie treffen ein Wort am Anfang genau).
    static let mindestWortLaenge = 3

    /// B-Roll-Vorschläge zu einem Teil.
    public struct BRoll: Hashable, Sendable {
        /// Bestes zuerst, höchstens `hoechstens`.
        public var material: [Material]
        /// Die Suchwörter aus Titel und Text des Teils (gefaltet, ohne Füllwörter, je einmal) – für das Suchfeld.
        public var suchwoerter: [String]
    }

    /// Material (B-Roll und Clips, nicht im Papierkorb), dessen Name, Tags oder Dateiname zu Wörtern aus Titel und Text
    /// des Teils passt. Bestes zuerst: mehr getroffene Wörter, dann Treffer im Namen, dann neuer, dann Name, dann Kennung.
    /// Ein Wort trifft, wenn ein Wort des Materials damit beginnt (oder umgekehrt, ab 4 Buchstaben).
    public static func bRoll(teil: Teil, material: [Material]) -> BRoll {
        let woerter = suchwoerter(teil)
        var bewertet: [(m: Material, zahl: Int, imNamen: Bool)] = []
        for m in material where !m.imPapierkorb && (m.bereich == .bRoll || m.bereich == .clips) {
            let name = MaterialSuche.zerlegen(m.name)
            var alle: [String] = name
            for tag in m.tags + m.tagsKi {
                alle += MaterialSuche.zerlegen(tag)
            }
            alle += MaterialSuche.zerlegen(TextRegel.ohneEndung(m.dateiname))
            let getroffen = woerter.filter { w in alle.contains { passt(w, $0) } }
            guard !getroffen.isEmpty else { continue }
            let imNamen = getroffen.contains { w in name.contains { passt(w, $0) } }
            bewertet.append((m: m, zahl: getroffen.count, imNamen: imNamen))
        }
        let geordnet = bewertet.sorted { a, b in
            if a.zahl != b.zahl { return a.zahl > b.zahl }
            if a.imNamen != b.imNamen { return a.imNamen }
            if a.m.angelegtAm != b.m.angelegtAm { return a.m.angelegtAm > b.m.angelegtAm }
            if a.m.name != b.m.name { return a.m.name < b.m.name }
            return a.m.id < b.m.id
        }
        return BRoll(material: Array(geordnet.prefix(hoechstens).map(\.m)), suchwoerter: woerter)
    }

    /// Wörter aus Titel und Text eines Teils: gefaltet, ohne Füllwörter, mindestens 3 Zeichen, je einmal (erste zuerst).
    public static func suchwoerter(_ teil: Teil) -> [String] {
        var gesehen = Set<String>()
        var aus: [String] = []
        for wort in MaterialSuche.zerlegen(([teil.titel] + teil.text).joined(separator: " "))
        where wort.count >= mindestWortLaenge && !TextRegel.istFuellwort(wort) && gesehen.insert(wort).inserted {
            aus.append(wort)
        }
        return aus
    }

    /// Trifft das Such-Wort ein Wort des Materials?
    static func passt(_ such: String, _ wort: String) -> Bool {
        wort.hasPrefix(such) || (wort.count >= 4 && such.hasPrefix(wort))
    }

    /// Die zuletzt benutzten Sounds eines Kanals: aus den Sound-Korrekturen seiner Schnitt-Dokumente (neueste zuerst,
    /// je Sound einmal, höchstens `hoechstens`). Nur Sounds dieses Kanals, die es gibt und die nicht im Papierkorb sind.
    /// `schnitte`: die Schnitt-Dokumente der Videos des Kanals (andere werden über das Material ausgefiltert).
    public static func sounds(kanal: Kennung, schnitte: [SchnittDokument], material: [Material]) -> [Material] {
        var sounds: [Kennung: Material] = [:]
        for m in material where m.kanalId == kanal && m.bereich == .sounds && !m.imPapierkorb {
            sounds[m.id] = m
        }
        let benutzt = schnitte.filter { !$0.imPapierkorb }
            .flatMap(\.wirksameKorrekturen)
            .filter { $0.art == .sound && $0.materialId != nil }
            .sorted { Korrektur.frueher($1, $0) }
        var gesehen = Set<Kennung>()
        var aus: [Material] = []
        for k in benutzt {
            guard let id = k.materialId, let m = sounds[id], gesehen.insert(id).inserted else { continue }
            aus.append(m)
            if aus.count == hoechstens { break }
        }
        return aus
    }
}
