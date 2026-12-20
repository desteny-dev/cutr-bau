import Foundation
import DrehKern

/// Auftrag DA14: Was die Take-Seiten (Bibliothek, Vorschau, Bitte prüfen) von diesem iPhone brauchen: die Clips und Transkripte der
/// Drehs aus der Ablage und die gemerkten Geräte. Die App liest hier nur; Regeln, Zeiten und Stellen rechnet der Kern (`TakeLage`).
enum TakeQuelle {
    /// Die Sprache, mit der die Ablage Transkripte liest; die Take-Seiten brauchen sie nicht, `laden` verlangt sie.
    private static let ablageSprache = "de"

    /// Das Material der Drehs eines Videos. Ohne Ablage (Bilder, Beispiel-Modus) bleibt es bei den Geräten.
    static func material(
        drehs: [DrehMitEreignissen], geraete: [Geraet], hauptKamera: KameraBuchstabe = .d, tonGeraet: KameraBuchstabe = .d,
        ordner: URL = AufnahmeAusruestung.ordner()
    ) -> TakeMaterial {
        var clips: [Clip] = []
        var transkripte: [Transkript] = []
        if let ablage = try? AufnahmeAblage(ordner: ordner) {
            for dreh in drehs {
                if let stand = try? ablage.laden(dreh: dreh.dreh.id, sprache: ablageSprache) {
                    clips.append(contentsOf: stand.clips)
                    transkripte.append(contentsOf: stand.transkripte)
                }
            }
        }
        return TakeMaterial(
            geraete: geraete, clips: clips, hauptKamera: hauptKamera, tonGeraet: tonGeraet, transkripte: transkripte)
    }

    /// Die Stelle, die der Kern zum Abspielen nennt, als Film für den Spieler; der Ordner ist der mit den Filmen.
    static func film(_ stelle: AbspielStelle, ordner: URL = AufnahmeAusruestung.ordner()) -> FilmQuelle {
        let filme = (try? AufnahmeAblage(ordner: ordner))?.filmOrdner
        return FilmQuelle(film: stillFilm(stelle), ordner: filme)
    }

    /// Dieselbe Stelle als Film ohne Datei dahinter (für die Bilder: die ruhige Fläche mit dem Abspiel-Zeichen).
    static func stillFilm(_ stelle: AbspielStelle) -> Film {
        Film.einzeln(DateiStelle(dateiname: stelle.dateiname, vonMs: stelle.vonImClipMs, bisMs: stelle.bisImClipMs))
    }
}
