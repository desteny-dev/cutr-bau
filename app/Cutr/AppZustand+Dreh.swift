import Foundation
import DrehKern

// Auftrag D5: Zugriffe für den Tab Dreh (Arbeits-Dashboard) und den Rhythmus mit Umschalter.
// Alle Regeln stehen im Kern (`DrehUebersicht`, `RhythmusAnsicht`, `AlsNaechstes`); hier wird nur zusammengesteckt.

extension AppZustand {
    /// Alle Videos des Kanals, die an einem Tag stehen, mit Zeichen, Verzug und ursprünglichem Tag.
    var drehEintraege: [DrehEintrag] {
        var staende: [Kennung: Stand] = [:]
        var bildStaende: [Kennung: BildStand] = [:]
        for video in videos {
            staende[video.id] = stand(von: video)
            bildStaende[video.id] = bildStand(von: video)
        }
        return DrehUebersicht.eintraege(
            videos: videos, staende: staende, bildStaende: bildStaende, formate: formate, heute: heute)
    }

    /// Die Format-Übersicht (Name, Kürzel, große Zahl, zuletzt dran) für die Woche, die oben im Tab Dreh gewählt ist (Auftrag D9).
    var formatAktivitaeten: [FormatAktivitaet] {
        let zeitpunkt = DrehUebersicht.ringZeitpunkt(bezug: drehBezug, heute: heute, jetzt: jetzt)
        let takt: [TaktZeile]
        if let kanal = gewaehlterKanal {
            takt = Takt.zeilen(kanal: kanal, formate: formate, videos: videos, jetzt: zeitpunkt)
        } else {
            takt = []
        }
        return DrehUebersicht.aktivitaeten(
            formate: formate, videos: videos, drehs: daten.drehs.map(\.dreh), heute: heute, takt: takt, bezug: drehBezug)
    }

    /// Der Tag, den der Tab Dreh gerade zeigt: der gewählte oder heute.
    var drehBezug: Kalendertag { drehTag ?? heute }

    /// Der Wochenstreifen um den gewählten Tag.
    var drehWoche: DrehUebersicht.Woche {
        DrehUebersicht.woche(mit: drehBezug, eintraege: drehEintraege, heute: heute)
    }

    /// Der Monat um den gewählten Tag.
    var drehMonat: DrehUebersicht.Monat {
        DrehUebersicht.monat(mit: drehBezug, eintraege: drehEintraege, heute: heute)
    }

    /// Die Videos des gewählten Tags.
    var drehTagesEintraege: [DrehEintrag] {
        DrehUebersicht.eintraege(am: drehBezug, in: drehEintraege)
    }

    /// Auftrag SL: die offenen Videos ohne Termin, das zuletzt benutzte zuerst (Regel im Kern: `DrehUebersicht.ohneTermin`).
    var drehOhneTermin: [DrehEintrag] {
        var staende: [Kennung: Stand] = [:]
        var bildStaende: [Kennung: BildStand] = [:]
        for video in videos where video.termin == nil && video.posts.isEmpty {
            staende[video.id] = stand(von: video)
            bildStaende[video.id] = bildStand(von: video)
        }
        return DrehUebersicht.ohneTermin(
            videos: videos, staende: staende, bildStaende: bildStaende, formate: formate, drehs: daten.drehs.map(\.dreh),
            heute: heute)
    }

    /// Die Videos, die als Nächstes dran sind, das dringendste zuerst, jedes mit Schritt und Grund (der Kern wählt und begründet).
    /// Wie bisher ohne die Takes (die Seite hat sie nie übergeben); leer, wenn nichts offen ist.
    var naechstesMitGrund: [NaechstesVideo] {
        AlsNaechstes.eintraege(videos: videos, plaene: plaene, heute: heute)
    }

    // MARK: Rhythmus mit Umschalter

    /// Der Zeitraum der Kalender-Ansicht: der gewählte, sonst der, den der Kern aus allen Zielen wählt.
    var rhythmusZeitraum: KalenderAnsicht {
        rhythmusZeitraumWahl ?? RhythmusAnsicht.passend(zeilen: taktZeilen(plattform: nil))
    }

    /// Die Videos im Zeitraum der Kalender-Ansicht (rund um heute).
    var rhythmusEintraege: [DrehEintrag] {
        RhythmusAnsicht.eintraege(ansicht: rhythmusZeitraum, bezug: heute, liste: drehEintraege)
    }

    // MARK: Rhythmus als Woche oder Monat (D10)

    /// Die Zeilen des Rhythmus in der Anzeige Woche oder Monat: dieselben Daten wie `taktZeilen`, die Ziele rechnet der Kern um
    /// (`RhythmusZeitraum.zeilen`).
    func rhythmusTaktZeilen(plattform: Plattform?, zeitraum: Zeitraum) -> [TaktZeile] {
        guard let kanal = gewaehlterKanal else { return [] }
        return RhythmusZeitraum.zeilen(
            kanal: kanal, formate: formate, videos: videos, jetzt: jetzt, plattform: plattform, zeitraum: zeitraum)
    }

    /// Die Zeilen der Jahres-Liste.
    var rhythmusMonatsZeilen: [RhythmusAnsicht.MonatsZeile] {
        RhythmusAnsicht.monatsZeilen(bezug: heute, liste: drehEintraege)
    }
}
