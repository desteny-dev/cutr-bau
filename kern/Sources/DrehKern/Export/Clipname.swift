import Foundation

/// Der feste Dateiname eines Clips: `<Video-Kürzel>_L<Dreh-Nummer 2-stellig>_<Gerät A–D>_<Nummer 3-stellig>.mov`,
/// z. B. `D13_L02_D_001.mov`. Diese Regel steht nur hier.
///
/// Auftrag AS: Die eigenen Aufnahmen eines Drehs tragen dazu die Marke des Drehs (`_<Marke>`, die ersten 8 Zeichen seiner
/// Kennung), z. B. `D13_L02_D_001_1EA6C11A.mov`. So gibt es keinen Namen zweimal, auch nicht über Videos, Drehs und Geräte
/// hinweg. Ist ein Name trotzdem belegt, hängt `naechsterFreier` `-2`, `-3` … an; die Nummer bleibt die des Clips im Dreh.
/// Videos ohne Folge-Nummer bekommen das Ersatz-Kürzel `ohneKuerzel`. Alte Namen (ohne Marke, und `Clip_001.mov` aus
/// Builds vor AS) bleiben lesbar (`nummer(dateiname:)`).
public struct Clipname: Hashable, Sendable, CustomStringConvertible {
    /// Kürzel des Videos: 1–3 Großbuchstaben, dann Ziffern, z. B. `D13`.
    public var videoKuerzel: String
    /// Nummer des Drehs (1–99), im Namen 2-stellig: `L02`.
    public var drehNummer: Int
    public var geraet: KameraBuchstabe
    /// Laufende Nummer des Clips (1–999), im Namen 3-stellig: `001`.
    public var nummer: Int
    /// Auftrag AS: Marke des Drehs (1–12 Zeichen A–Z, 0–9; `marke(dreh:)`); nil bei Namen von vor AS und bei den Kameras.
    public var marke: String?
    /// Auftrag AS: Zusatz, wenn der Name schon belegt war (2, 3 …; im Namen `-2`); nil = keiner.
    public var zusatz: Int?

    public static let endung = "mov"

    /// Auftrag AS: Kürzel für die Clips eines Videos ohne Folge-Nummer (losgefilmt, einzeln). Eindeutig macht den Namen die Marke.
    public static let ohneKuerzel = "V0"

    /// Auftrag AS: So hießen die Clips von Videos ohne Kürzel vor AS (`Clip_001.mov`); nur noch zum Lesen.
    static let alteVorsilbe = "Clip_"

    public init?(videoKuerzel: String, drehNummer: Int, geraet: KameraBuchstabe, nummer: Int, marke: String? = nil,
                 zusatz: Int? = nil) {
        guard Clipname.istKuerzel(videoKuerzel), (1...99).contains(drehNummer), (1...999).contains(nummer) else {
            return nil
        }
        if let marke, !Clipname.istMarke(marke) { return nil }
        if let zusatz, zusatz < 2 { return nil }
        self.videoKuerzel = videoKuerzel
        self.drehNummer = drehNummer
        self.geraet = geraet
        self.nummer = nummer
        self.marke = marke
        self.zusatz = zusatz
    }

    /// Liest einen Namen wie `D13_L02_D_001.mov` oder `D13_L02_D_001_1EA6C11A-2.mov`; nil, wenn er der Regel nicht folgt.
    public init?(text: String) {
        let endung = "." + Clipname.endung
        guard text.hasSuffix(endung) else { return nil }
        var teile = text.dropLast(endung.count).split(separator: "_", omittingEmptySubsequences: false).map(String.init)
        guard teile.count == 4 || teile.count == 5 else { return nil }
        var zusatz: Int?
        let letzter = teile[teile.count - 1]
        if let strich = letzter.firstIndex(of: "-") {
            let ziffern = letzter[letzter.index(after: strich)...]
            guard !ziffern.isEmpty, ziffern.allSatisfy({ $0.isASCII && $0.isNumber }), let wert = Int(ziffern) else {
                return nil
            }
            zusatz = wert
            teile[teile.count - 1] = String(letzter[..<strich])
        }
        let dreh = Array(teile[1].utf8)
        let nummer = Array(teile[3].utf8)
        guard dreh.count == 3, dreh[0] == UInt8(ascii: "L"),
              let drehNummer = Ziffern.zahl(dreh, 1, 3),
              nummer.count == 3, let laufend = Ziffern.zahl(nummer, 0, 3),
              let geraet = KameraBuchstabe(rawValue: teile[2])
        else { return nil }
        self.init(videoKuerzel: teile[0], drehNummer: drehNummer, geraet: geraet, nummer: laufend,
                  marke: teile.count == 5 ? teile[4] : nil, zusatz: zusatz)
    }

    /// Auftrag WG: Die Dreh-Nummern, für die es unter diesen Dateinamen schon Clips des Videos gibt (andere Namen zählen nicht).
    /// Auftrag AS: Namen mit und ohne Marke zählen (so bleibt die Dreh-Nummer je Video eindeutig, auch für die Kameras).
    public static func belegteDrehNummern(dateinamen: [String], videoKuerzel: String) -> Set<Int> {
        Set(dateinamen.compactMap { Clipname(text: $0) }
            .filter { $0.videoKuerzel == videoKuerzel }
            .map { $0.drehNummer })
    }

    // MARK: Auftrag AS: eindeutige Namen

    /// Die Marke eines Drehs: die ersten 8 Zeichen seiner Kennung, groß (`1EA6C11A`).
    public static func marke(dreh: Kennung) -> String {
        String(dreh.uuid.uuidString.prefix(8)).uppercased()
    }

    /// Der Name der `nummer`-ten eigenen Aufnahme eines Drehs (Nummer = Zahl der Aufnahmen im Dreh bis dahin). Gibt es immer:
    /// ohne gültiges Kürzel `ohneKuerzel`, Dreh-Nummer und Nummer in ihren Grenzen; eindeutig durch die Marke.
    public static func fuerDreh(videoKuerzel: String, drehNummer: Int, drehId: Kennung, geraet: KameraBuchstabe,
                                nummer: Int) -> String {
        let kuerzel = istKuerzel(videoKuerzel) ? videoKuerzel : ohneKuerzel
        let zeichen = Clipname.marke(dreh: drehId)
        if let name = Clipname(videoKuerzel: kuerzel, drehNummer: min(max(drehNummer, 1), 99), geraet: geraet,
                               nummer: min(max(nummer, 1), 999), marke: zeichen) {
            return name.text
        }
        return ohneKuerzel + "_" + zeichen + "_" + Ziffern.text(max(nummer, 0), 3) + "." + endung
    }

    /// Der erste Name, der nicht belegt ist: der Name selbst, sonst mit `-2`, `-3` … vor der Endung (die Nummer im Dreh
    /// bleibt). Eine vorhandene Datei wird so nie überschrieben.
    public static func naechsterFreier(_ name: String, belegt: (String) -> Bool) -> String {
        guard belegt(name) else { return name }
        var ohneZusatz = name
        if var gelesen = Clipname(text: name), gelesen.zusatz != nil {
            gelesen.zusatz = nil
            ohneZusatz = gelesen.text
        }
        let stamm = (ohneZusatz as NSString).deletingPathExtension
        let art = (ohneZusatz as NSString).pathExtension
        let hinten = art.isEmpty ? "" : "." + art
        for zusatz in 2...9999 {
            let neu = stamm + "-" + String(zusatz) + hinten
            if !belegt(neu) { return neu }
        }
        return stamm + "-" + Kennung().text + hinten
    }

    /// Die Nummer der Aufnahme im Dreh aus ihrem Dateinamen: neue und alte Namen (`D13_L01_D_001.mov`,
    /// `V0_L01_D_002_1EA6C11A-2.mov`), frei gedrehte (`FREI_20261210_D_001.mov`) und `Clip_001.mov` aus Builds vor AS.
    /// nil = der Name trägt keine Nummer. Die eine Stelle, an der ein Take seine Datei findet (`DrehZeit.regieClip`).
    public static func nummer(dateiname: String) -> Int? {
        if let name = Clipname(text: dateiname) { return name.nummer }
        if let frei = FreiClipname(text: dateiname) { return frei.nummer }
        let endung = "." + Clipname.endung
        guard dateiname.hasPrefix(alteVorsilbe), dateiname.hasSuffix(endung) else { return nil }
        var mitte = dateiname.dropFirst(alteVorsilbe.count).dropLast(endung.count)
        if let strich = mitte.firstIndex(of: "-") { mitte = mitte[..<strich] }
        let ziffern = Array(mitte.utf8)
        guard ziffern.count == 3, let wert = Ziffern.zahl(ziffern, 0, 3), wert > 0 else { return nil }
        return wert
    }

    /// Marke: 1–12 Zeichen A–Z oder 0–9.
    static func istMarke(_ marke: String) -> Bool {
        let zeichen = Array(marke.utf8)
        return (1...12).contains(zeichen.count) && zeichen.allSatisfy { c in
            (c >= UInt8(ascii: "A") && c <= UInt8(ascii: "Z")) || (c >= UInt8(ascii: "0") && c <= UInt8(ascii: "9"))
        }
    }

    /// Der Dateiname, z. B. `D13_L02_D_001.mov` oder `D13_L02_D_001_1EA6C11A.mov`.
    public var text: String {
        var name = videoKuerzel + "_L" + Ziffern.text(drehNummer, 2) + "_" + geraet.rawValue + "_" + Ziffern.text(nummer, 3)
        if let marke { name += "_" + marke }
        if let zusatz { name += "-" + String(zusatz) }
        return name + "." + Clipname.endung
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
