import Foundation

/// Ein Verstoß gegen eine Regel des Materials. Dieselben Regeln prüft `schema/material.schema.json`;
/// was mehrere Dokumente braucht (Ordner im selben Bereich, Name je Bereich eindeutig), prüft nur der Kern.
public enum MaterialFehler: Hashable, Sendable {
    // Name und Datei
    case nameLeer
    case nameZuLang
    case nameLeerraumAmRand
    case dateinameLeer
    case dateinameZuLang
    case groesseNegativ
    // Maße und Dauer je Bereich
    case soundOhneDauer
    case ohneDauer
    case dauerBeiBild
    case dauerNegativ
    case bildOhneMasse
    case ohneMasse
    case soundMitMassen
    case masseNichtPositiv
    // nur bei Sounds
    case soundArtNurBeiSounds
    case wellenformNurBeiSounds
    case wellenformNicht60Werte(anzahl: Int)
    case wellenformWertAusserhalb(wert: Int)
    // Vorschau
    case vorschauZuGross(bytes: Int)
    case vorschauKeinJPEG
    // Tags (gilt für `tags` und `tags_ki`)
    case tagLeer
    case tagNichtKlein(String)
    case tagMehrAlsZweiWoerter(String)
    case tagLeerraum(String)
    case tagZuLang(String)
    case tagDoppelt(String)
    case mehrAls12Tags(anzahl: Int)
    // Herkunft und Ort
    case freiGedrehtOhneClip
    case liegtAufDoppelt
    // Ordner (nur wenn die Ordner übergeben werden)
    case ordnerUnbekannt
    case ordnerAusAnderemBereich
    case ordnerAusAnderemKanal
}

/// Ein Verstoß gegen eine Regel der Ordner.
public enum MaterialOrdnerFehler: Hashable, Sendable {
    case nameLeer
    case nameZuLang
    case nameLeerraumAmRand
    /// Im selben Kanal und Bereich gibt es schon einen Ordner mit diesem Namen (ohne Unterschied bei Groß/Klein).
    case nameDoppelt
}

/// Regeln für einen einzelnen Tag: klein geschrieben, ein oder zwei Wörter (ein Leerzeichen), höchstens 24 Zeichen.
public enum TagRegel {
    public static let hoechstLaenge = 24
    public static let hoechstWoerter = 2
    /// Höchstens so viele Tags je Liste (`tags`, `tags_ki`).
    public static let hoechstAnzahl = 12

    /// Fehler eines Tags; leer = gültig.
    public static func fehler(_ tag: String) -> [MaterialFehler] {
        if tag.isEmpty { return [.tagLeer] }
        var fehler: [MaterialFehler] = []
        if tag != tag.lowercased() { fehler.append(.tagNichtKlein(tag)) }
        let woerter = tag.split(separator: " ", omittingEmptySubsequences: false)
        if woerter.contains(where: { $0.isEmpty })
            || tag.unicodeScalars.contains(where: { $0 != " " && $0.properties.isWhitespace }) {
            fehler.append(.tagLeerraum(tag))
        } else if woerter.count > hoechstWoerter {
            fehler.append(.tagMehrAlsZweiWoerter(tag))
        }
        if tag.unicodeScalars.count > hoechstLaenge { fehler.append(.tagZuLang(tag)) }
        return fehler
    }

    public static func istGueltig(_ tag: String) -> Bool { fehler(tag).isEmpty }

    /// Macht aus einer Eingabe einen Tag: klein, Leerraum zusammengefasst. nil, wenn er danach nicht gültig ist.
    public static func normal(_ eingabe: String) -> String? {
        let tag = eingabe.lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        return istGueltig(tag) ? tag : nil
    }

    /// Fehler einer Liste: jeder Tag, Dopplung, Anzahl.
    public static func fehler(liste: [String]) -> [MaterialFehler] {
        var fehler: [MaterialFehler] = []
        var gesehen = Set<String>()
        for tag in liste {
            fehler += self.fehler(tag)
            if !gesehen.insert(tag).inserted { fehler.append(.tagDoppelt(tag)) }
        }
        if liste.count > hoechstAnzahl { fehler.append(.mehrAls12Tags(anzahl: liste.count)) }
        return fehler
    }
}

/// Prüft Einträge und Ordner. Jede Regel des Materials steht hier genau einmal.
public enum MaterialPruefung {
    public static let nameHoechstLaenge = 80
    public static let dateinameHoechstLaenge = 255
    public static let ordnerNameHoechstLaenge = 40
    public static let wellenformWerte = 60
    public static let wellenformHoechstwert = 100
    /// Größte Vorschau in Bytes (als Base64 höchstens 27 308 Zeichen).
    public static let vorschauHoechstBytes = 20_480

    /// Fehler eines Eintrags; leer = gültig. Mit `ordner` werden auch Ordner-Verweise geprüft.
    public static func fehler(_ m: Material, ordner: [MaterialOrdner]? = nil) -> [MaterialFehler] {
        var f: [MaterialFehler] = []

        f += textFehler(m.name, hoechst: nameHoechstLaenge, leer: MaterialFehler.nameLeer, zuLang: .nameZuLang, rand: .nameLeerraumAmRand)
        if m.dateiname.isEmpty { f.append(.dateinameLeer) }
        if m.dateiname.unicodeScalars.count > dateinameHoechstLaenge { f.append(.dateinameZuLang) }
        if m.groesseBytes < 0 { f.append(.groesseNegativ) }

        switch m.bereich {
        case .sounds:
            if m.dauerMs == nil { f.append(.soundOhneDauer) }
            if m.breite != nil || m.hoehe != nil { f.append(.soundMitMassen) }
        case .bilder:
            if m.breite == nil || m.hoehe == nil { f.append(.bildOhneMasse) }
            if m.dauerMs != nil { f.append(.dauerBeiBild) }
        case .clips, .bRoll:
            if m.dauerMs == nil { f.append(.ohneDauer) }
            if m.breite == nil || m.hoehe == nil { f.append(.ohneMasse) }
        }
        if let dauer = m.dauerMs, dauer < 0 { f.append(.dauerNegativ) }
        if (m.breite.map { $0 < 1 } ?? false) || (m.hoehe.map { $0 < 1 } ?? false) { f.append(.masseNichtPositiv) }

        if m.bereich != .sounds {
            if m.soundArt != nil { f.append(.soundArtNurBeiSounds) }
            if m.wellenform != nil { f.append(.wellenformNurBeiSounds) }
        }
        if let welle = m.wellenform {
            if welle.count != wellenformWerte { f.append(.wellenformNicht60Werte(anzahl: welle.count)) }
            if let aus = welle.first(where: { $0 < 0 || $0 > wellenformHoechstwert }) {
                f.append(.wellenformWertAusserhalb(wert: aus))
            }
        }

        if let vorschau = m.vorschauBild {
            if !vorschau.hasPrefix("/9j/") || !istBase64(vorschau) { f.append(.vorschauKeinJPEG) }
            let bytes = base64Bytes(vorschau)
            if bytes > vorschauHoechstBytes { f.append(.vorschauZuGross(bytes: bytes)) }
        }

        f += TagRegel.fehler(liste: m.tags)
        f += TagRegel.fehler(liste: m.tagsKi)

        if m.herkunft == .freiGedreht && m.clipId == nil { f.append(.freiGedrehtOhneClip) }
        if Set(m.liegtAuf).count != m.liegtAuf.count { f.append(.liegtAufDoppelt) }

        if let ordner, let ordnerId = m.ordnerId {
            // Unbekannt ist nur ein Ordner, den es gar nicht gibt; einer im Papierkorb ist bekannt (FP2 G3).
            if let o = ordner.first(where: { $0.id == ordnerId }) {
                if o.bereich != m.bereich { f.append(.ordnerAusAnderemBereich) }
                if o.kanalId != m.kanalId { f.append(.ordnerAusAnderemKanal) }
            } else {
                f.append(.ordnerUnbekannt)
            }
        }
        return f
    }

    /// Fehler eines Ordners; `alle` = die übrigen Ordner (zum Prüfen, ob der Name schon vergeben ist).
    public static func fehler(_ o: MaterialOrdner, alle: [MaterialOrdner] = []) -> [MaterialOrdnerFehler] {
        var f = textFehler(o.name, hoechst: ordnerNameHoechstLaenge, leer: MaterialOrdnerFehler.nameLeer,
                           zuLang: .nameZuLang, rand: .nameLeerraumAmRand)
        let schluessel = ordnerSchluessel(o.name)
        if alle.contains(where: {
            $0.id != o.id && !$0.imPapierkorb && $0.kanalId == o.kanalId && $0.bereich == o.bereich
                && ordnerSchluessel($0.name) == schluessel
        }) {
            f.append(.nameDoppelt)
        }
        return f
    }

    /// Vergleichs-Form eines Ordner-Namens: ohne Unterschied bei Groß/Klein.
    public static func ordnerSchluessel(_ name: String) -> String { name.lowercased() }

    /// Zahl der Bytes hinter einem Base64-Text.
    static func base64Bytes(_ text: String) -> Int {
        let zeichen = text.utf8.count
        let auffuellung = text.utf8.reversed().prefix(while: { $0 == UInt8(ascii: "=") }).count
        return zeichen / 4 * 3 + (zeichen % 4 == 0 ? 0 : max(0, zeichen % 4 - 1)) - auffuellung
    }

    static func istBase64(_ text: String) -> Bool {
        var ende = false
        for c in text.utf8 {
            if c == UInt8(ascii: "=") { ende = true; continue }
            if ende { return false }
            let gueltig = (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || (c >= 48 && c <= 57)
                || c == UInt8(ascii: "+") || c == UInt8(ascii: "/")
            if !gueltig { return false }
        }
        return true
    }

    private static func textFehler<F>(_ text: String, hoechst: Int, leer: F, zuLang: F, rand: F) -> [F] {
        if text.isEmpty { return [leer] }
        var f: [F] = []
        if text.unicodeScalars.count > hoechst { f.append(zuLang) }
        if text.first?.isWhitespace == true || text.last?.isWhitespace == true { f.append(rand) }
        return f
    }
}
