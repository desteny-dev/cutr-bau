import Foundation
import DrehKern

// Auftrag E06: Der Film eines Videos aus den Daten der App. Der Rohschnitt wird nie gespeichert: Er wird bei jedem Öffnen aus
// Plan, Drehs, den Aufnahmen auf diesem iPhone und dem Schnitt-Dokument neu gerechnet (Kern `FilmBau`).
extension AppZustand {
    /// Das Schnitt-Dokument eines Videos; nil, wenn es keins gibt (oder es im Papierkorb liegt).
    func schnitt(von video: Video) -> SchnittDokument? {
        daten.schnitte.first { $0.videoId == video.id && $0.geloeschtAm == nil }
    }

    /// Der Rohschnitt des Videos als Film, aus dem, was auf diesem iPhone liegt.
    func filmQuelle(von video: Video) -> FilmQuelle {
        let drehs = daten.drehs.filter { $0.dreh.videoId == video.id }
        return FilmQuelle.rohschnitt(plan: plan(von: video), drehs: drehs, schnitt: schnitt(von: video))
    }
}
