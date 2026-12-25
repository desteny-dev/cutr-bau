@preconcurrency import AVFoundation
import CoreGraphics
import Foundation
import DrehKern

/// Ein gelesenes Vorschaubild. `CGImage` ändert sich nach dem Lesen nicht mehr; darum darf es zwischen den Fäden wandern.
struct FilmBildDaten: @unchecked Sendable {
    let bild: CGImage
}

/// Auftrag SN: die Bilder der Schnitt-Fläche (Timeline, das Bild an einer gezogenen Kante, die Takes zur Wahl). Welche Datei und
/// welche Stelle, sagt der Kern (`SchnittBild`); hier wird nur gelesen: abseits des Haupt-Fadens, nie ohne Frist, und was schon
/// gelesen ist, bleibt im Vorrat. Die Drehung kommt aus der Datei selbst (`appliesPreferredTrackTransform`), nie angenommen.
actor FilmBilder {
    /// So lange darf ein Bild höchstens brauchen; danach bleibt die Stelle ruhig grau.
    static let fristMs = 2_000
    /// So viele Bilder bleiben im Vorrat (das älteste geht zuerst).
    static let vorratMax = 600
    /// Ungenaue Bilder (Timeline) dürfen so weit neben der Stelle liegen; das ist viel schneller als genau.
    static let toleranzMs = 200

    private let ordner: URL
    /// Fertige Bilder, nur für den Katalog (dort gibt es keine Aufnahmen und keine Zeit zum Lesen); nil = aus der Datei lesen.
    let beispiel: @Sendable (SchnittBild) -> FilmBildDaten?
    private var vorrat: [String: FilmBildDaten] = [:]
    private var reihe: [String] = []

    /// - Parameter ordner: der Ordner mit den Filmen der Ablage (`SchnittLader.filmOrdner`).
    init(ordner: URL, beispiel: @escaping @Sendable (SchnittBild) -> FilmBildDaten? = { _ in nil }) {
        self.ordner = ordner
        self.beispiel = beispiel
    }

    /// Ein Bild, höchstens `kante` Punkte lang an der längeren Seite. `genau`: genau an der Stelle (Bild an der Kante); sonst ein
    /// Bild in der Nähe. nil, wenn die Datei fehlt, sich nicht lesen lässt oder die Frist abläuft.
    func bild(_ b: SchnittBild, kante: CGFloat, genau: Bool) async -> FilmBildDaten? {
        if let fertig = beispiel(b) { return fertig }
        let stelle = genau ? b.ms : (b.ms / Self.toleranzMs) * Self.toleranzMs
        let schluessel = b.dateiname + "@" + String(stelle) + (genau ? "g" : "") + "#" + String(Int(kante))
        if let da = vorrat[schluessel] { return da }
        let adresse = ordner.appendingPathComponent(b.dateiname)
        let fertig = Einmalig<FilmBildDaten?>()
        let lauf = Task.detached(priority: .userInitiated) {
            fertig.setzen(await Self.lesen(adresse, ms: stelle, kante: kante, genau: genau))
        }
        guard let gelesen = await fertig.warten(hoechstensMs: Self.fristMs) else {
            lauf.cancel()
            Protokoll.schreib("schnitt", "Bild kam nicht in der Frist: \(b.dateiname) bei \(stelle) ms")
            return nil
        }
        guard let daten = gelesen else { return nil }
        merken(daten, unter: schluessel)
        return daten
    }

    private func merken(_ daten: FilmBildDaten, unter schluessel: String) {
        if vorrat[schluessel] == nil { reihe.append(schluessel) }
        vorrat[schluessel] = daten
        while reihe.count > Self.vorratMax {
            let alt = reihe.removeFirst()
            vorrat[alt] = nil
        }
    }

    private static func lesen(_ adresse: URL, ms: Int, kante: CGFloat, genau: Bool) async -> FilmBildDaten? {
        guard FileManager.default.fileExists(atPath: adresse.path) else { return nil }
        let erzeuger = AVAssetImageGenerator(asset: AVURLAsset(url: adresse))
        erzeuger.appliesPreferredTrackTransform = true
        erzeuger.maximumSize = CGSize(width: kante, height: kante)
        let toleranz = genau ? CMTime.zero : CMTime(value: CMTimeValue(toleranzMs), timescale: 1000)
        erzeuger.requestedTimeToleranceBefore = toleranz
        erzeuger.requestedTimeToleranceAfter = toleranz
        do {
            let ergebnis = try await erzeuger.image(at: CMTime(value: CMTimeValue(ms), timescale: 1000))
            return FilmBildDaten(bild: ergebnis.image)
        } catch {
            return nil
        }
    }
}
