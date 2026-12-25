import Foundation
import DrehKern

// Auftrag E06/SN: der Schnitt eines Videos aus den Daten der App. Der Rohschnitt wird nie gespeichert: Er wird bei jedem Öffnen aus
// Plan, Drehs, den Aufnahmen auf diesem iPhone und dem Schnitt-Dokument neu gerechnet (Kern `SchnittLader`, `SchnittBearbeitung`).
// Jede Änderung auf der Schnitt-Fläche geht über denselben Weg wie die übrigen Änderungen der App (`fuehreAus`, `takeTippen`).
extension AppZustand {
    /// Das Schnitt-Dokument eines Videos; nil, wenn es keins gibt (oder es im Papierkorb liegt).
    func schnitt(von video: Video) -> SchnittDokument? {
        daten.schnitte.first { $0.videoId == video.id && $0.geloeschtAm == nil }
    }

    /// Alles zum Schneiden eines Videos; nil, solange es keinen Plan hat. Die Daten kommen vom Haupt-Faden, das Lesen der Dateien
    /// und das Rechnen laufen abseits davon.
    /// - Parameter ordner: der Ordner der Aufnahme-Ablage; nil = nichts auf dem Gerät (Bilder, Katalog).
    func schnittBearbeitung(von video: Video, ordner: URL?) async -> SchnittBearbeitung? {
        guard let plan = plan(von: video) else { return nil }
        let drehs = daten.drehs.filter { $0.dreh.videoId == video.id }
        let dokument = schnitt(von: video)
        let gemerkt = geraete.gemerkteGeraete()
        let tempo = gewaehlterKanal?.tempoWoerterProMinute
        let modus = sprechArtVorgabe
        return await Task.detached(priority: .userInitiated) {
            // Auftrag AF: Kein Stück ist länger als seine Datei: Anzeige und gesicherter Film sind so gleich lang.
            var dateiMs: [String: Int] = [:]
            if let ordner { dateiMs = await DateiLaengen.messen(SchnittLader.filmDateien(drehs: drehs, ordner: ordner)) }
            let bearbeitung = SchnittBearbeitung(SchnittLader.stand(
                plan: plan, video: video, drehs: drehs, dokument: dokument, geraete: gemerkt, tempo: tempo,
                vorgabeModus: modus, ordner: ordner, dateiMs: dateiMs))
            // Auftrag AS und AF: Fehlen Bilder, steht im Protokoll je Stück der Grund, dazu die Clip-Einträge und Dateien.
            let ansicht = bearbeitung.ansicht
            if ordner != nil, let befund = SchnittLader.befund(bearbeitung.stand, film: ansicht.film, rohschnitt: ansicht.rohschnitt) {
                Protokoll.schreib("schnitt", "Bilder fehlen: " + befund)
            }
            return bearbeitung
        }.value
    }

    /// „Film sichern“ für dieses Video: immer derselbe, solange die App läuft (auch nach dem Verlassen der Schnitt-Seite).
    func filmSicherer(fuer videoId: Kennung) -> FilmSicherer {
        if let da = filmSichernJeVideo[videoId] { return da }
        let neu = FilmSicherer()
        filmSichernJeVideo[videoId] = neu
        return neu
    }

    /// Speichert eine Änderung der Schnitt-Fläche: die Schritte am Schnitt-Dokument und die Ereignisse der Drehs (Take-Grenzen,
    /// Bewertung), sofort auf dem Gerät, gesendet wird im Hintergrund. Was nicht ging, steht im Protokoll.
    func schnittSpeichern(schritte: [Schritt], ereignisse: [Ereignis]) async {
        for schritt in schritte {
            let ausgang = await fuehreAus(schritt)
            if ausgang != .vorgemerkt {
                Protokoll.schreib("schnitt", "Schritt nicht gespeichert: \(ausgang)")
            }
        }
        if !ereignisse.isEmpty {
            await takeTippen(ereignisse)
        }
    }
}
