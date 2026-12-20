@preconcurrency import AVFoundation
import Foundation
import DrehKern

// Auftrag E08: die Dateien hinter den Vorschau-Filmen. Alle Regeln (wie viele Stücke, welcher Name, wann aufgegeben wird) liegen im
// Kern (`VorschauRegel`, `VorschauEmpfang`, `KameraSteuerung`); hier stehen nur der Export und das Lesen und Schreiben von Dateien.
//
// Kamera: `quelle(filmOrdner:)`. Der Film `B_001.mov` bekommt neben sich `B_001_vorschau.mp4` (kleine Auflösung, Ton bleibt). Der
// Export schreibt in den Ordner für Temporäres und rückt die Datei erst fertig an ihren Platz: unter dem richtigen Namen liegt nie
// eine halbe Datei. Gibt es sie schon (nach einem Neustart), wird sie nicht noch einmal gemacht.
// Regie: `ablage(filmOrdner:teileOrdner:)`. Teile in einem eigenen Ordner, die fertige Datei in einem Zug in den Film-Ordner.

enum VorschauDienst {
    /// Auflösung der Vorschau (klein: ein Film von 5 Minuten bleibt bei einigen MB).
    static let exportPreset = AVAssetExportPreset640x480

    // MARK: Kamera

    static func quelle(filmOrdner: URL) -> VorschauQuelle {
        VorschauQuelle(
            vorhanden: { clip in groesse(vorschauDatei(clip, filmOrdner)) },
            machen: { clip in await machen(clip, filmOrdner: filmOrdner) },
            lesen: { clip, bereich in lesen(vorschauDatei(clip, filmOrdner), bereich) })
    }

    private static func vorschauDatei(_ clip: Clip, _ filmOrdner: URL) -> URL {
        filmOrdner.appendingPathComponent(VorschauRegel.dateiname(zu: clip.dateiname))
    }

    private static func groesse(_ datei: URL) -> Int? {
        guard let werte = try? datei.resourceValues(forKeys: [.fileSizeKey]), let n = werte.fileSize, n > 0 else { return nil }
        return n
    }

    /// Macht die Vorschau-Datei des Clips; liefert ihre Größe oder nil, wenn es nicht ging (Film fehlt, Export scheitert).
    private static func machen(_ clip: Clip, filmOrdner: URL) async -> Int? {
        let ziel = vorschauDatei(clip, filmOrdner)
        if let da = groesse(ziel) { return da }
        let quelle = filmOrdner.appendingPathComponent(clip.dateiname)
        guard FileManager.default.fileExists(atPath: quelle.path),
              let sitzung = AVAssetExportSession(asset: AVURLAsset(url: quelle), presetName: exportPreset) else { return nil }
        let zwischen = FileManager.default.temporaryDirectory
            .appendingPathComponent("vorschau_\(clip.id.text).\(VorschauRegel.endung)")
        try? FileManager.default.removeItem(at: zwischen)
        do {
            try await sitzung.export(to: zwischen, as: .mp4)
            try? FileManager.default.removeItem(at: ziel)
            try FileManager.default.moveItem(at: zwischen, to: ziel)
        } catch {
            try? FileManager.default.removeItem(at: zwischen)
            return nil
        }
        return groesse(ziel)
    }

    private static func lesen(_ datei: URL, _ bereich: Range<Int>) -> Data? {
        guard bereich.lowerBound >= 0, !bereich.isEmpty, let handle = try? FileHandle(forReadingFrom: datei) else { return nil }
        defer { try? handle.close() }
        do {
            try handle.seek(toOffset: UInt64(bereich.lowerBound))
            let daten = try handle.read(upToCount: bereich.count)
            return daten?.count == bereich.count ? daten : nil
        } catch {
            return nil
        }
    }

    // MARK: Regie

    private static func teileDir(_ teileOrdner: URL, _ clip: Kennung) -> URL {
        teileOrdner.appendingPathComponent(clip.text, isDirectory: true)
    }

    private static func teilDatei(_ teileOrdner: URL, _ clip: Kennung, _ nr: Int) -> URL {
        teileDir(teileOrdner, clip).appendingPathComponent("\(nr).teil")
    }

    static func ablage(filmOrdner: URL, teileOrdner: URL) -> VorschauAblage {
        return VorschauAblage(
            teilSchreiben: { clip, nr, daten in
                do {
                    try FileManager.default.createDirectory(at: teileDir(teileOrdner, clip), withIntermediateDirectories: true)
                    try daten.write(to: teilDatei(teileOrdner, clip, nr), options: .atomic)
                    return true
                } catch {
                    return false
                }
            },
            teile: { clip in
                let namen = (try? FileManager.default.contentsOfDirectory(atPath: teileDir(teileOrdner, clip).path)) ?? []
                return Set(namen.compactMap { name in
                    name.hasSuffix(".teil") ? Int(name.dropLast(".teil".count)) : nil
                })
            },
            teilLesen: { clip, nr in try? Data(contentsOf: teilDatei(teileOrdner, clip, nr)) },
            dateiSchreiben: { name, daten in
                do {
                    try daten.write(to: filmOrdner.appendingPathComponent(name), options: .atomic)
                    return true
                } catch {
                    return false
                }
            },
            dateiDa: { name in FileManager.default.fileExists(atPath: filmOrdner.appendingPathComponent(name).path) },
            teileLoeschen: { clip in try? FileManager.default.removeItem(at: teileDir(teileOrdner, clip)) })
    }

    /// Der Empfang der Regie: Teile unter `<Ordner der Aufnahmen>/vorschau_teile`, die fertige Datei im Film-Ordner. Ist die
    /// Vorschau fertig, wird der Eintrag des Clips mit `vorschauDateiname` noch einmal angehängt (der spätere Eintrag gilt, siehe
    /// `AufnahmeAblage.laden`). Einen Clip, den der Empfang noch nicht kennt (z. B. nach einem Neustart der Regie), sucht er in
    /// den Einträgen der Ablage.
    static func empfang(ablage: AufnahmeAblage) -> VorschauEmpfang {
        let teile = ablage.ordner.appendingPathComponent("vorschau_teile", isDirectory: true)
        return VorschauEmpfang(
            ablage: Self.ablage(filmOrdner: ablage.filmOrdner, teileOrdner: teile),
            clipSuchen: { id in
                for dreh in (try? ablage.drehs()) ?? [] {
                    if let stand = try? ablage.laden(dreh: dreh, sprache: ""), let c = stand.clips.first(where: { $0.id == id }) {
                        return c
                    }
                }
                return nil
            },
            fertig: { clip in _ = try? ablage.clipEintragen(clip) })
    }

    /// Die Clips dieser Kamera aus ihrer Ablage (für die Vorschau nach einem Neustart der App).
    static func clips(ablage: AufnahmeAblage) -> [Clip] {
        ((try? ablage.drehs()) ?? []).flatMap { dreh in
            (try? ablage.laden(dreh: dreh, sprache: ""))?.clips ?? []
        }
    }
}
