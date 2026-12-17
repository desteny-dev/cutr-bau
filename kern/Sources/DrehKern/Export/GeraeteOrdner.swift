import Foundation

// Ordner einer Kamera für die Übergabe (S04): gleicher Name wie die Mappe der Regie (`Dreh_<Kürzel>_<Tag>`),
// darin die eigenen Clips und `geraet.json` (Buchstabe, Clips mit Dauer). Am PC führt `pc/uebergabe_sammeln.mjs`
// alle Ordner zusammen und prüft sie gegen `erwartet.json` der Regie.

/// Inhalt von `geraet.json` (Ordner einer Kamera).
public struct GeraetDatei: Codable, Hashable, Sendable {
    public struct ClipAngabe: Codable, Hashable, Sendable {
        public var dateiname: String
        public var dauerMs: Int

        public init(dateiname: String, dauerMs: Int) {
            self.dateiname = dateiname
            self.dauerMs = dauerMs
        }

        enum CodingKeys: String, CodingKey {
            case dateiname
            case dauerMs = "dauer_ms"
        }
    }

    public var buchstabe: KameraBuchstabe
    /// Nach Dateiname sortiert.
    public var clips: [ClipAngabe]

    public init(buchstabe: KameraBuchstabe, clips: [ClipAngabe]) {
        self.buchstabe = buchstabe
        self.clips = clips
    }
}

/// Der Ordner eines Geräts: Name, Clips, die hinein verschoben werden, und `geraet.json`.
public struct GeraeteOrdner: Hashable, Sendable {
    public static let geraetDatei = "geraet.json"

    /// Gleich wie der Ordner der Regie, z. B. `Dreh_D13_2026-12-09`.
    public var ordner: String
    public var buchstabe: KameraBuchstabe
    /// Dateinamen der eigenen Clips, nach Namen sortiert.
    public var clips: [String]
    /// Nur `geraet.json`.
    public var dateien: [UebergabeDatei]
    /// Clips, die ausgelassen wurden (fehlen, falscher Name, kürzer als ein Bild), nach Namen (FP3 M5).
    public var ausgelassen: [AusgelasseneDatei] = []

    /// - Parameters:
    ///   - drehs: alle Drehs des Videos (für den Ordnernamen: Tag des Drehs mit der höchsten Nummer).
    ///   - clips: Clips des Videos (auch fremde); es zählen nur die Video-Clips dieses Geräts in diesen Drehs.
    ///   - geraetId: dieses Gerät.
    ///   - fehlendeDateien: Clips, die der Aufrufer nicht gefunden hat; sie bleiben draußen wie die mit falschem
    ///     Namen oder unter einem Bild und stehen in `ausgelassen` (FP3 M5, dieselbe Regel wie bei der Mappe).
    public static func fuer(
        videoKuerzel: String, drehs: [Dreh], clips: [Clip], geraetId: Kennung,
        fehlendeDateien: Set<String> = [], zeitzone: TimeZone = Takt.standardZeitzone
    ) throws -> GeraeteOrdner {
        guard Clipname.istKuerzel(videoKuerzel) else { throw ExportFehler.kuerzelUngueltig(videoKuerzel) }
        let drehIds = Set(drehs.map(\.id))
        let eigene = clips
            .filter { $0.geraetId == geraetId && $0.ziel == .video && drehIds.contains($0.drehId) }
            .sorted { $0.dateiname < $1.dateiname }
        guard !eigene.isEmpty, let tag = Uebergabe.tag(drehs: drehs, zeitzone: zeitzone) else {
            throw ExportFehler.keineClips
        }
        let auswahl = AusgelasseneDatei.aussortieren(eigene, kuerzel: videoKuerzel, fehlendeDateien: fehlendeDateien)
        guard !auswahl.brauchbar.isEmpty else { throw ExportFehler.keineClips }
        var buchstaben = Set<KameraBuchstabe>()
        for clip in auswahl.brauchbar {
            // Der Name ist geprüft (`aussortieren`); `clipnameFalsch` kann hier nicht mehr eintreten.
            guard let name = Clipname(text: clip.dateiname) else { throw ExportFehler.clipnameFalsch(clip.dateiname) }
            buchstaben.insert(name.geraet)
        }
        guard buchstaben.count == 1, let buchstabe = buchstaben.first else { throw ExportFehler.geraeteGemischt }
        let angabe = GeraetDatei(
            buchstabe: buchstabe,
            clips: auswahl.brauchbar.map { GeraetDatei.ClipAngabe(dateiname: $0.dateiname, dauerMs: $0.dauerMs) })
        let inhalt = try Kodierung.schreiben(angabe)
        return GeraeteOrdner(
            ordner: Uebergabe.ordnerName(videoKuerzel: videoKuerzel, tag: tag),
            buchstabe: buchstabe,
            clips: auswahl.brauchbar.map(\.dateiname),
            dateien: [UebergabeDatei(pfad: geraetDatei, inhalt: inhalt)],
            ausgelassen: auswahl.ausgelassen)
    }

    /// Dasselbe aus einer Übergabe-Eingabe (am PC und in den Tests).
    public static func fuer(
        _ eingabe: UebergabeEingabe, geraetId: Kennung, fehlendeDateien: Set<String> = [],
        zeitzone: TimeZone = Takt.standardZeitzone
    ) throws -> GeraeteOrdner {
        try fuer(
            videoKuerzel: eingabe.videoKuerzel, drehs: eingabe.drehs.map(\.dreh), clips: eingabe.clips,
            geraetId: geraetId, fehlendeDateien: fehlendeDateien, zeitzone: zeitzone)
    }
}
