import Foundation
import DrehKern

// Auftrag DA14: Die Take-Seiten eines Videos aus den Daten der App. Alles, was gilt, empfohlen ist oder zu prüfen ist, rechnet der
// Kern (`TakeLage`); hier wird nur zusammengesteckt und gespeichert.
extension AppZustand {
    /// Die Lage der Takes eines Videos (Bibliothek, Vorschau, Bitte prüfen); nil, solange das Video keinen Plan hat.
    func takeLage(von video: Video) -> TakeLage? {
        guard let plan = plan(von: video) else { return nil }
        let drehs = daten.drehs.filter { $0.dreh.videoId == video.id }
        let dokument = schnitt(von: video)
        // Auftrag WG: liest Clips und Transkripte aus Dateien; dauert es lange, steht es im Protokoll.
        let material = Protokoll.arbeit("Takes lesen") {
            TakeQuelle.material(
                drehs: drehs, geraete: geraete.gemerkteGeraete(),
                hauptKamera: dokument?.hauptKamera ?? .d, tonGeraet: dokument?.tonGeraet ?? .d)
        }
        return TakeLage(plan: plan, tempo: gewaehlterKanal?.tempoWoerterProMinute, drehs: drehs, material: material)
    }

    /// Speichert die Tipps der Take-Seiten (Ereignisse), je Dreh in der Reihenfolge, in der sie kamen. Sofort auf dem Gerät, gesendet
    /// wird im Hintergrund. Ohne Anmeldung (Beispiel-Modus, Bilder) kommen sie in die Daten im Speicher. Ein Tipp ohne Dreh fällt weg.
    func takeTippen(_ ereignisse: [Ereignis]) async {
        var jeDreh: [(dreh: Kennung, ereignisse: [Ereignis])] = []
        for ereignis in ereignisse {
            if let stelle = jeDreh.firstIndex(where: { $0.dreh == ereignis.drehId }) {
                jeDreh[stelle].ereignisse.append(ereignis)
            } else {
                jeDreh.append((dreh: ereignis.drehId, ereignisse: [ereignis]))
            }
        }
        for gruppe in jeDreh {
            if let anmeldung {
                _ = await anmeldung.ereignisseSpeichern(gruppe.ereignisse, dreh: gruppe.dreh)
            } else {
                ereignisseImSpeicher(gruppe.ereignisse, dreh: gruppe.dreh)
            }
        }
    }
}
