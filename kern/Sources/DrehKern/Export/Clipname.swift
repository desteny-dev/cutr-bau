import Foundation

/// Der feste Dateiname eines Clips: `<Video-Kürzel>_L<Dreh-Nummer 2-stellig>_<Gerät A–D>_<Nummer 3-stellig>.mov`,
/// z. B. `D13_L02_D_001.mov`. Diese Regel steht nur hier.
public struct Clipname: Hashable, Sendable, CustomStringConvertible {
    /// Kürzel des Videos: 1–3 Großbuchstaben, dann Ziffern, z. B. `D13`.
    public var videoKuerzel: String
    /// Nummer des Drehs (1–99), im Namen 2-stellig: `L02`.
    public var drehNummer: Int
    public var geraet: KameraBuchstabe
    /// Laufende Nummer des Clips (1–999), im Namen 3-stellig: `001`.
    public var nummer: Int

    public static let endung = "mov"

    public init?(videoKuerzel: String, drehNummer: Int, geraet: KameraBuchstabe, nummer: Int) {
        guard Clipname.istKuerzel(videoKuerzel), (1...99).contains(drehNummer), (1...999).contains(nummer) else {
            return nil
        }
        self.videoKuerzel = videoKuerzel
        self.drehNummer = drehNummer
        self.geraet = geraet
        self.nummer = nummer
    }

    /// Liest einen Namen wie `D13_L02_D_001.mov`; nil, wenn er der Regel nicht folgt.
    public init?(text: String) {
        let endung = "." + Clipname.endung
        guard text.hasSuffix(endung) else { return nil }
        let teile = text.dropLast(endung.count).split(separator: "_", omittingEmptySubsequences: false)
        guard teile.count == 4 else { return nil }
        let dreh = Array(teile[1].utf8)
        let nummer = Array(teile[3].utf8)
        guard dreh.count == 3, dreh[0] == UInt8(ascii: "L"),
              let drehNummer = Ziffern.zahl(dreh, 1, 3),
              nummer.count == 3, let laufend = Ziffern.zahl(nummer, 0, 3),
              let geraet = KameraBuchstabe(rawValue: String(teile[2]))
        else { return nil }
        self.init(videoKuerzel: String(teile[0]), drehNummer: drehNummer, geraet: geraet, nummer: laufend)
    }

    /// Auftrag WG: Die Dreh-Nummern, für die es unter diesen Dateinamen schon Clips des Videos gibt (andere Namen zählen nicht).
    public static func belegteDrehNummern(dateinamen: [String], videoKuerzel: String) -> Set<Int> {
        Set(dateinamen.compactMap { Clipname(text: $0) }.filter { $0.videoKuerzel == videoKuerzel }.map { $0.drehNummer })
    }

    /// Der Dateiname, z. B. `D13_L02_D_001.mov`.
    public var text: String {
        videoKuerzel + "_L" + Ziffern.text(drehNummer, 2) + "_" + geraet.rawValue + "_" + Ziffern.text(nummer, 3)
            + "." + Clipname.endung
    }

    /// Der Name ohne Endung (so heißt der Clip in Resolve), z. B. `D13_L02_D_001`.
    public var ohneEndung: String {
        String(text.dropLast(Clipname.endung.count + 1))
    }

    public var description: String { text }

    /// Video-Kürzel = Format-Kürzel (`Format.istGueltigesKuerzel`), dann mindestens eine Ziffer 0–9, bei einem Short
    /// dazu `S` und Ziffern (`FolgeFarbe.dateiKuerzel`; wie im Daten-Format, schema/clip.schema.json).
    /// „D13“ und „D13S2“ ja; „D“, „D13S“, „ABCD1“, „d13“ nein.
    static func istKuerzel(_ kuerzel: String) -> Bool {
        func nurZiffern(_ text: Substring) -> Bool {
            !text.isEmpty && text.allSatisfy { $0.isASCII && $0.isNumber }
        }
        let buchstaben = kuerzel.prefix { $0.isASCII && $0.isLetter }
        let rest = kuerzel.dropFirst(buchstaben.count)
        let ziffern = rest.prefix { $0.isASCII && $0.isNumber }
        let short = rest.dropFirst(ziffern.count)
        guard Format.istGueltigesKuerzel(String(buchstaben)), !ziffern.isEmpty else { return false }
        return short.isEmpty || (short.hasPrefix(FolgeFarbe.shortMarke) && nurZiffern(short.dropFirst()))
    }
}
