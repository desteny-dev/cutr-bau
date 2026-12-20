import Foundation
import DrehKern

// Auftrag D5, Punkt 9: Zugriff der Video-Seite (beide Fassungen). Alle Regeln stehen im Kern (`VideoSeiteInhalt`);
// hier wird nur zusammengesteckt, was die App weiß.

extension AppZustand {
    /// Der Inhalt der Video-Seite: Stand-Reihe und Karte je Stand (Kern: `VideoSeiteInhalt.von`).
    /// Zahlen vom Server gibt es in der App noch nicht: Auf dem iPhone kennt die Seite nur die Aufrufe des ganzen Videos,
    /// alles andere steht als „–“. In Bildern, Tests und der Vorführung (`mitBeispielZahlen`) kommen erfundene Zahlen dazu.
    func videoSeiteInhalt(von video: Video) -> VideoSeiteInhalt {
        let eintrag = videoSeiteBestand(von: video)
        let formatName = formate.first { $0.id == video.formatId }?.name ?? Formate.nameEinzeln
        let kanal = daten.kanaele.first { $0.id == video.kanalId }
        let aufrufe = daten.videoAufrufe[video.id]
        var zahlen: ZahlenAntwort?
        if mitBeispielZahlen {
            zahlen = BeispielVideoZahlen.antwort(video: video, aufrufe: aufrufe, jetzt: jetzt)
        }
        return VideoSeiteInhalt.von(
            bestand: eintrag,
            plan: plan(von: video),
            drehs: daten.drehs,
            formatName: formatName,
            tempo: kanal?.tempoWoerterProMinute,
            zahlen: zahlen,
            aufrufeGesamt: aufrufe,
            heute: heute,
            jetzt: jetzt,
            postblaetter: daten.postblaetter)
    }

    /// Auftrag D10: die Plan-Seite eines Videos (Kern: `PlanSeite.bauen`); nil ohne Plan oder ohne Szenen.
    func planSeite(von video: Video) -> PlanSeite? {
        let kanal = daten.kanaele.first { $0.id == video.kanalId }
        return PlanSeite.bauen(plan: plan(von: video), bestand: videoSeiteBestand(von: video), tempo: kanal?.tempoWoerterProMinute)
    }

    /// Der Eintrag des Videos im Bestand; fehlt er (z. B. gerade angelegt), ein Eintrag ohne brauchbare Takes.
    private func videoSeiteBestand(von video: Video) -> VideoBestand {
        bestand[video.id]
            ?? VideoBestand(
                video: video, stand: stand(von: video), bildStand: bildStand(von: video), teileMitBrauchbaremTake: [])
    }
}

/// Erfundene Zahlen eines Videos, nur für Bilder, Tests und die Vorführung (nie auf dem iPhone).
enum BeispielVideoZahlen {
    /// Aufrufe, wenn das Beispiel keine kennt.
    static let standardAufrufe = 1_900

    static func antwort(video: Video, aufrufe: Int?, jetzt: Zeitpunkt) -> ZahlenAntwort {
        let gesamt = aufrufe ?? standardAufrufe
        let punkt = Messpunkt(zeit: jetzt, aufrufe: gesamt, likes: gesamt / 25, kommentare: gesamt / 160)
        let erster = video.posts.first
        let post = PostZahlen(
            plattform: erster?.plattform ?? .youtube,
            postZeit: erster?.zeit ?? jetzt,
            letzter: punkt,
            verlauf: [punkt])
        return ZahlenAntwort(videoId: video.id, stand: jetzt, plattformen: [post], kurve: kurve(jetzt: jetzt))
    }

    /// Eine fallende Kurve über 100 Stellen eines Videos von einer Minute: am Anfang fast alle, am Ende ein knappes Drittel.
    static func kurve(jetzt: Zeitpunkt) -> ZuschauerKurve {
        let dauerMs = 60_000
        let anzahl = 100
        var punkte: [KurvenPunkt] = []
        for stelle in 0..<anzahl {
            let rest = anzahl - 1 - stelle
            let abstand = 700 * rest * rest / 9_801
            punkte.append(KurvenPunkt(stelleMs: stelle * dauerMs / anzahl, anteilPromille: 300 + abstand))
        }
        return ZuschauerKurve(zeit: jetzt, dauerMs: dauerMs, punkte: punkte)
    }
}
