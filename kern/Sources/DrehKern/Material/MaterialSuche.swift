import Foundation

/// Art-Filter: bei Sounds Effekt/Musik, bei Clips, B-Roll und Bildern Hochkant/Quer.
public enum MaterialArtFilter: String, Hashable, Sendable, CaseIterable {
    case effekt
    case musik
    case hochkant
    case quer

    public var anzeige: String {
        switch self {
        case .effekt: return "Effekt"
        case .musik: return "Musik"
        case .hochkant: return "Hochkant"
        case .quer: return "Quer"
        }
    }

    /// Die Art-Filter, die ein Bereich anbietet.
    public static func angebot(_ bereich: MaterialBereich) -> [MaterialArtFilter] {
        bereich == .sounds ? [.effekt, .musik] : [.hochkant, .quer]
    }

    func passt(_ m: Material) -> Bool {
        switch self {
        case .effekt: return m.bereich == .sounds && m.soundArt == .effekt
        case .musik: return m.bereich == .sounds && m.soundArt == .musik
        case .hochkant: return m.bereich.hatBild && m.istHochkant
        case .quer: return m.bereich.hatBild && m.istQuer
        }
    }
}

/// Dauer-Filter: unter 5 s · 5–30 s · über 30 s. Einträge ohne Dauer (Bilder) passen nie.
public enum MaterialDauerFilter: String, Hashable, Sendable, CaseIterable {
    case unter5
    case von5bis30
    case ueber30

    public var anzeige: String {
        switch self {
        case .unter5: return "unter 5 s"
        case .von5bis30: return "5–30 s"
        case .ueber30: return "über 30 s"
        }
    }

    /// Die Dauer-Filter, die ein Bereich anbietet (Bilder haben keine Dauer).
    public static func angebot(_ bereich: MaterialBereich) -> [MaterialDauerFilter] {
        bereich.hatDauer ? allCases : []
    }

    func passt(_ m: Material) -> Bool {
        guard let dauer = m.dauerMs else { return false }
        switch self {
        case .unter5: return dauer < 5000
        case .von5bis30: return dauer >= 5000 && dauer <= 30_000
        case .ueber30: return dauer > 30_000
        }
    }
}

/// Die gesetzten Filter. Alle gesetzten müssen passen; Tags: der Eintrag hat jeden gewählten Tag (in einer der beiden Listen).
public struct MaterialFilter: Hashable, Sendable {
    public var art: MaterialArtFilter?
    public var dauer: MaterialDauerFilter?
    public var tags: [String]

    public init(art: MaterialArtFilter? = nil, dauer: MaterialDauerFilter? = nil, tags: [String] = []) {
        self.art = art
        self.dauer = dauer
        self.tags = tags
    }

    public static let keiner = MaterialFilter()

    public var istAktiv: Bool { art != nil || dauer != nil || !tags.isEmpty }

    public func passt(_ m: Material) -> Bool {
        if let art, !art.passt(m) { return false }
        if let dauer, !dauer.passt(m) { return false }
        if !tags.isEmpty {
            let vorhanden = Set(m.tags + m.tagsKi)
            if !tags.allSatisfy(vorhanden.contains) { return false }
        }
        return true
    }
}

/// Ergebnis von Suche und Filter in einem Bereich.
public struct MaterialErgebnis: Hashable, Sendable {
    /// Die Treffer in Reihenfolge.
    public var treffer: [Material]
    /// Alle Einträge des Bereichs (ohne Papierkorb).
    public var gesamt: Int
    /// „40 Sounds“ · „6 von 40“ · „2 von 40 · Filter aktiv“.
    public var zaehlZeile: String
}

/// Suche und Filter im Material. Eine Stelle für alle Such-Regeln.
///
/// Suche: Treffer in Name, Tags (beide Listen) und Ordner-Name; ohne Unterschied bei Groß/Klein und Umlauten
/// (ä = ae = a); ein Such-Wort trifft, wenn ein Wort dort mit ihm beginnt; alle Such-Wörter müssen treffen.
/// Reihenfolge: je Such-Wort zählt das beste Feld (Name 0, Tag 1, Ordner 2), die Summe entscheidet;
/// dann neueste zuerst. Einträge im Papierkorb erscheinen nie.
public enum MaterialSuche {
    /// Suche und Filter in einem Bereich. `eintraege` und `ordner` dürfen alle Bereiche enthalten.
    public static func ergebnis(
        bereich: MaterialBereich,
        eintraege: [Material],
        ordner: [MaterialOrdner],
        suche: String = "",
        filter: MaterialFilter = .keiner
    ) -> MaterialErgebnis {
        let imBereich = eintraege.filter { $0.bereich == bereich && !$0.imPapierkorb }
        let gefunden = suchen(suche, in: imBereich, ordner: ordner)
        let treffer = gefunden.filter(filter.passt)
        let zeile = zaehlZeile(treffer: treffer.count, gesamt: imBereich.count, bereich: bereich,
                               sucheAktiv: !suchWoerter(suche).isEmpty, filterAktiv: filter.istAktiv)
        return MaterialErgebnis(treffer: treffer, gesamt: imBereich.count, zaehlZeile: zeile)
    }

    /// Die Suche allein (ohne Filter). Leerer Such-Text: alle, neueste zuerst.
    public static func suchen(_ text: String, in eintraege: [Material], ordner: [MaterialOrdner]) -> [Material] {
        let woerter = suchWoerter(text)
        let ordnerNamen = Dictionary(ordner.filter { !$0.imPapierkorb }.map { ($0.id, $0.name) },
                                     uniquingKeysWith: { erster, _ in erster })
        var bewertet: [(m: Material, rang: Int)] = []
        for m in eintraege where !m.imPapierkorb {
            let felder: [[String]] = [
                zerlegen(m.name),
                (m.tags + m.tagsKi).flatMap(zerlegen),
                m.ordnerId.flatMap { ordnerNamen[$0] }.map(zerlegen) ?? [],
            ]
            var rang = 0
            var alleTreffen = true
            for wort in woerter {
                guard let feld = felder.firstIndex(where: { $0.contains(where: { $0.hasPrefix(wort) }) }) else {
                    alleTreffen = false
                    break
                }
                rang += feld
            }
            if alleTreffen { bewertet.append((m, rang)) }
        }
        return bewertet.sorted { a, b in
            if a.rang != b.rang { return a.rang < b.rang }
            if a.m.angelegtAm != b.m.angelegtAm { return a.m.angelegtAm > b.m.angelegtAm }
            if a.m.name != b.m.name { return a.m.name < b.m.name }
            return a.m.id < b.m.id
        }.map(\.m)
    }

    /// Die Zähl-Zeile über der Liste.
    public static func zaehlZeile(treffer: Int, gesamt: Int, bereich: MaterialBereich,
                                  sucheAktiv: Bool, filterAktiv: Bool) -> String {
        if filterAktiv { return "\(treffer) von \(gesamt) · Filter aktiv" }
        if sucheAktiv { return "\(treffer) von \(gesamt)" }
        return "\(gesamt) " + (gesamt == 1 ? bereich.einzahl : bereich.anzeige)
    }

    /// Die häufigsten Tags eines Bereichs (beide Listen, je Eintrag einmal) als Vorschlag für den Tag-Filter.
    /// Gleich häufig: nach dem Alphabet.
    public static func haeufigsteTags(bereich: MaterialBereich, eintraege: [Material], anzahl: Int = 8) -> [String] {
        var zahl: [String: Int] = [:]
        for m in eintraege where m.bereich == bereich && !m.imPapierkorb {
            for tag in m.alleTags { zahl[tag, default: 0] += 1 }
        }
        return zahl.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(anzahl).map(\.key)
    }

    // MARK: - Wörter

    /// Wörter eines Textes in Such-Form (`TextRegel.falten`), getrennt an allem, was kein Buchstabe und keine Ziffer ist.
    /// Text und Such-Wort werden gleich gefaltet; darum trifft „feu“ „Feuer“ und „mull“ „Müller“ wie „Mueller“.
    static func zerlegen(_ text: String) -> [String] {
        TextRegel.falten(text)
            .split(whereSeparator: { !($0.isLetter || $0.isNumber) })
            .map(String.init)
    }

    static func suchWoerter(_ text: String) -> [String] {
        zerlegen(text)
    }
}
