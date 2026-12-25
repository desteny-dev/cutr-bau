import Foundation
import DrehKern

/// Auftrag E06: Was die Wiedergabe braucht: der Film (vom Kern gerechnet) und der Ordner, in dem seine Dateien liegen.
/// Die App liest hier nur, was auf dem iPhone liegt (Clip-Einträge und Dateinamen der Ablage); alle Regeln stehen im Kern
/// (`TakeWiedergabe`). Den Film der Schnitt-Seite rechnet `SchnittBearbeitung` (SN).
struct FilmQuelle: Sendable {
    let film: Film
    /// Der Ordner mit den Filmen (`AufnahmeAblage.filmOrdner`); nil = es gibt nichts abzuspielen (Bilder, Katalog).
    let ordner: URL?

    static let leer = FilmQuelle(film: .leer, ordner: nil)

    /// Die Sprache, mit der die Ablage Transkripte liest; die Wiedergabe braucht sie nicht, `laden` verlangt sie.
    private static let ablageSprache = "de"

    /// Die Clips der Drehs und die Namen der Dateien, die in der Ablage liegen.
    private static func ablage(drehs: [DrehMitEreignissen], ordner: URL) -> (clips: [Clip], dateien: Set<String>, filme: URL)? {
        guard let ablage = try? AufnahmeAblage(ordner: ordner) else { return nil }
        var clips: [Clip] = []
        for dreh in drehs {
            if let stand = try? ablage.laden(dreh: dreh.dreh.id, sprache: ablageSprache) {
                clips.append(contentsOf: stand.clips)
            }
        }
        let namen = (try? FileManager.default.contentsOfDirectory(atPath: ablage.filmOrdner.path)) ?? []
        return (clips, Set(namen), ablage.filmOrdner)
    }

    /// Ein Take als Film (Wiedergabe auf der Dreh-Seite); nil, wenn seine Aufnahme nicht auf diesem iPhone liegt.
    static func take(_ take: Take, dreh: DrehMitEreignissen, ordner: URL = AufnahmeAusruestung.ordner()) -> FilmQuelle? {
        guard let gelesen = ablage(drehs: [dreh], ordner: ordner),
              let stelle = TakeWiedergabe.stelle(
                take: take, dreh: dreh, clips: gelesen.clips, vorhandeneDateien: gelesen.dateien)
        else { return nil }
        return FilmQuelle(film: Film.einzeln(stelle, teilId: take.teilId), ordner: gelesen.filme)
    }

    /// Auftrag FP2: Wo die Bilder der gedrehten Stücke liegen (für die Dreh-Timeline): je Bereich die Datei-Stelle seines Takes, dazu
    /// der Ordner der Filme. Takes, deren Aufnahme nicht auf diesem iPhone liegt, fehlen; nil, wenn es keine Ablage gibt.
    static func stellen(_ takes: [Kennung: Take], drehs: [DrehMitEreignissen],
                        ordner: URL = AufnahmeAusruestung.ordner()) -> (stellen: [Kennung: DateiStelle], filme: URL)? {
        guard let gelesen = ablage(drehs: drehs, ordner: ordner) else { return nil }
        var stellen: [Kennung: DateiStelle] = [:]
        for (bereich, take) in takes {
            guard let dreh = drehs.first(where: { $0.dreh.id == take.drehId }),
                  let stelle = TakeWiedergabe.stelle(take: take, dreh: dreh, clips: gelesen.clips, vorhandeneDateien: gelesen.dateien)
            else { continue }
            stellen[bereich] = stelle
        }
        return (stellen, gelesen.filme)
    }
}
