import DrehKern
import Foundation

// Das Archiv (Auftrag D6, Punkt 4): die Einträge der drei Arten. Reihenfolge, Texte und Filter kommen aus dem Kern (`Archiv`).

extension AppZustand {
    /// Die Videos des gewählten Kanals als Kacheln, neueste zuerst (Kern: `Archiv.videoEintraege`).
    var archivVideos: [ArchivEintrag] {
        var staende: [Kennung: BildStand] = [:]
        for lage in lagen { staende[lage.video.id] = lage.bildStand }
        return Archiv.videoEintraege(
            videos: videos, formate: formate, plaene: plaene, staende: staende,
            tempo: gewaehlterKanal?.tempoWoerterProMinute, jetzt: jetzt)
    }

    /// Alle Einträge einer Art (Clips und Sounds sind erfunden, bis das Modell sie kennt).
    func archivEintraege(_ art: ArchivArt) -> [ArchivEintrag] {
        art == .videos ? archivVideos : EntwurfBibliothek.eintraege(art)
    }
}
