import Foundation

/// Eine Ordner-Zeile: Ordner mit der Zahl seiner Einträge.
public struct MaterialOrdnerZeile: Hashable, Sendable {
    public var ordner: MaterialOrdner
    public var anzahl: Int
}

/// Eine Zeile je Eintrag, fertig zum Anzeigen.
public struct MaterialZeile: Hashable, Sendable {
    public var id: Kennung
    public var name: String
    /// „0:04“; nil bei Einträgen ohne Dauer (Bilder).
    public var dauer: String?
    /// Höchstens 3 Tags, bestätigte zuerst.
    public var tags: [String]
    /// Wo die Datei liegt, in Klartext: „dieses iPhone“, „PC“, „iPhone 13 Pro Max“.
    public var liegtAuf: [String]
    /// Die Datei liegt auf diesem Gerät.
    public var spielbar: Bool
}

/// Die Liste eines Bereichs: Ordner (nach Namen), darunter die Einträge ohne Ordner (neueste zuerst).
public struct MaterialBereichListe: Hashable, Sendable {
    public var ordner: [MaterialOrdnerZeile]
    public var eintraege: [MaterialZeile]
}

/// Listen und Zeilen des Materials. Einträge und Ordner im Papierkorb erscheinen nicht;
/// Einträge, deren Ordner fehlt oder im Papierkorb liegt, stehen bei „ohne Ordner“.
public enum MaterialListe {
    public static let tagsJeZeile = 3
    public static let diesesGeraet = "dieses iPhone"
    public static let pc = "PC"
    public static let unbekanntesGeraet = "anderes Gerät"

    /// Liste eines Bereichs. `hier` = Kennung dieses Geräts.
    public static func bereich(
        _ bereich: MaterialBereich,
        eintraege: [Material],
        ordner: [MaterialOrdner],
        geraete: [Geraet],
        hier: Kennung
    ) -> MaterialBereichListe {
        let ordnerDesBereichs = ordner.filter { $0.bereich == bereich && !$0.imPapierkorb }
        let ordnerIds = Set(ordnerDesBereichs.map(\.id))
        let aktiv = eintraege.filter { $0.bereich == bereich && !$0.imPapierkorb }
        var zahl: [Kennung: Int] = [:]
        for m in aktiv { if let o = m.ordnerId, ordnerIds.contains(o) { zahl[o, default: 0] += 1 } }
        let ordnerZeilen = ordnerDesBereichs
            .sorted { (TextRegel.falten($0.name), $0.id) < (TextRegel.falten($1.name), $1.id) }
            .map { MaterialOrdnerZeile(ordner: $0, anzahl: zahl[$0.id] ?? 0) }
        let ohneOrdner = neuesteZuerst(aktiv.filter { m in m.ordnerId.map { !ordnerIds.contains($0) } ?? true })
        return MaterialBereichListe(
            ordner: ordnerZeilen,
            eintraege: ohneOrdner.map { zeile($0, geraete: geraete, hier: hier) })
    }

    /// Die Einträge eines Ordners (neueste zuerst).
    public static func ordner(_ ordnerId: Kennung, eintraege: [Material], geraete: [Geraet], hier: Kennung) -> [MaterialZeile] {
        neuesteZuerst(eintraege.filter { $0.ordnerId == ordnerId && !$0.imPapierkorb })
            .map { zeile($0, geraete: geraete, hier: hier) }
    }

    /// Zeile eines Eintrags.
    public static func zeile(_ m: Material, geraete: [Geraet], hier: Kennung) -> MaterialZeile {
        MaterialZeile(
            id: m.id,
            name: m.name,
            dauer: m.dauerMs.map { DauerText.uhr(ms: $0) },
            tags: Array(m.alleTags.prefix(tagsJeZeile)),
            liegtAuf: liegtAuf(m.liegtAuf, geraete: geraete, hier: hier),
            spielbar: istSpielbar(m, hier: hier))
    }

    /// „liegt auf“ in Klartext; dieses Gerät zuerst, dann wie gespeichert.
    public static func liegtAuf(_ orte: [MaterialOrt], geraete: [Geraet], hier: Kennung) -> [String] {
        let sortiert = orte.filter { $0 == .geraet(hier) } + orte.filter { $0 != .geraet(hier) }
        var gesehen = Set<String>()
        return sortiert.map { ort -> String in
            switch ort {
            case .pc: return pc
            case .geraet(let id) where id == hier: return diesesGeraet
            case .geraet(let id): return geraete.first(where: { $0.id == id })?.name ?? unbekanntesGeraet
            }
        }.filter { gesehen.insert($0).inserted }
    }

    /// Spielbar heißt: die Datei liegt auf diesem Gerät.
    public static func istSpielbar(_ m: Material, hier: Kennung) -> Bool {
        m.liegtAuf.contains(.geraet(hier))
    }

    static func neuesteZuerst(_ liste: [Material]) -> [Material] {
        liste.sorted { ($0.angelegtAm, $1.id) > ($1.angelegtAm, $0.id) }
    }
}
