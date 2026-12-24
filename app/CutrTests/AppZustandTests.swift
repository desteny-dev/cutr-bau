import XCTest
import DrehKern
@testable import Cutr

/// Prüft den App-Zustand (Auftrag 14): Beispiel-Fassung lädt `beispiele/day13/`, Geräte-Fassung ist bis Auftrag 11 leer.
@MainActor
final class AppZustandTests: XCTestCase {

    func testBeispielLaedtDay13() {
        let zustand = AppZustand.beispiel()
        XCTAssertEqual(zustand.kanalName, "Nathan")
        XCTAssertEqual(zustand.kontoBuchstabe, "K")
        XCTAssertEqual(zustand.kanaele.map(\.name), ["Nathan", "DESTENY"], "Day 13 hat einen Kanal; der zweite kommt aus der App")
        XCTAssertEqual(zustand.daten.formate.count, 2 + BeispielDaten.zusatzFormate.count, "zwei aus Day 13, dazu die der App")
        XCTAssertEqual(zustand.daten.plaene.count, 2)
        XCTAssertEqual(zustand.videos.count, zustand.daten.videos.count, "Alle Beispiel-Videos gehören zum Kanal Nathan")
        XCTAssertTrue(zustand.videos.contains { $0.id == BeispielDaten.wartendesVideo }, "Das Video mit dem geplanten Post ist dabei")
    }

    func testZweiterBeispielKanalHatKeinVideo() {
        let zustand = AppZustand.beispiel()
        let vorher = zustand.videos.count
        zustand.waehleKanal(BeispielDaten.zweiterKanal.id)
        XCTAssertEqual(zustand.kanalName, "DESTENY")
        XCTAssertTrue(zustand.videos.isEmpty)
        XCTAssertTrue(zustand.ordner.isEmpty, "Dann steht auf Videos der Eingang „Neues Video“")
        let nathan = zustand.kanaele.first(where: { $0.name == "Nathan" })
        XCTAssertNotNil(nathan)
        if let nathan {
            zustand.waehleKanal(nathan.id)
        }
        XCTAssertEqual(zustand.videos.count, vorher)
    }

    func testOrdnerEnthaltenJedesVideoGenauEinmal() {
        let zustand = AppZustand.beispiel()
        let ordner = zustand.ordner
        let kennungen = ordner.flatMap { $0.eintraege.map(\.video.id) }
        XCTAssertEqual(kennungen.count, zustand.videos.count)
        XCTAssertEqual(Set(kennungen), Set(zustand.videos.map(\.id)))
        XCTAssertEqual(ordner.last?.name, "Einzeln", "„Einzeln“ steht nach den Formaten")
        XCTAssertNil(ordner.last?.format)
        for einer in ordner {
            XCTAssertFalse(einer.eintraege.isEmpty, "Leere Ordner zeigt die Seite nicht: \(einer.name)")
            let erwartet = Ordner.eintraege(formatId: einer.format?.id, videos: zustand.videos)
            XCTAssertEqual(einer.eintraege, erwartet, "Reihenfolge aus dem Kern: \(einer.name)")
        }
    }

    func testStandEinesVideosKommtAusDemKern() {
        let zustand = AppZustand.beispiel()
        for video in zustand.videos {
            let plan = zustand.plaene.first(where: { $0.videoId == video.id })
            XCTAssertEqual(zustand.stand(von: video), Stand.von(video: video, plan: plan), video.titel)
        }
        let online = Verlauf.eintraege(videos: zustand.videos)
        for eintrag in online {
            XCTAssertEqual(zustand.stand(von: eintrag.video).sichtbar, .online, eintrag.video.titel)
        }
    }

    func testGeraetIstLeer() {
        let zustand = AppZustand.geraet()
        XCTAssertEqual(zustand.kanalName, "Kanal")
        XCTAssertEqual(zustand.kontoBuchstabe, "?")
        XCTAssertTrue(zustand.kanaele.isEmpty)
        XCTAssertNil(zustand.gewaehlterKanal)
    }

    func testUebernehmenWaehltErstenKanal() {
        let zustand = AppZustand.geraet()
        zustand.uebernehmen(AppZustand.beispiel().daten)
        XCTAssertEqual(zustand.kanalName, "Nathan")
    }

    func testKatalogStartetMitDashboard() {
        let namen = SeitenKatalog.eintraege.map(\.name)
        XCTAssertEqual(namen.first, "dashboard")
        let erwartet = [
            "dashboard_hell", "dashboard_leer", "dashboard_gross", "dashboard_instagram",
            "dashboard_hervor", "dashboard_kanal_offen", "verlauf", "verlauf_1j", "verlauf_alles", "verlauf_instagram",
            "kanal_youtube", "kanal_instagram", "kanal_tiktok", "kanal_pinterest", "kanal_leer", "kanal_hervor",
            "geruest_videos", "videos_liste", "geruest_videos_leer", "format", "dreh", "dreh_tag_voll", "dreh_monat",
            "dreh_verzug", "dreh_info", "baukasten_hell", "baukasten_dunkel", "baukasten_plattformen_dunkel",
            "kanal_gesamt", "kanal_videos", "kanal_anlegen", "verlauf_follower",
            "video_seite_geplant", "video_seite_geplant_hoch", "video_seite_online", "video_seite_gedreht",
            "aufnahme_vor", "aufnahme_klein", "aufnahme_timeline_gross", "aufnahme_takes_offen", "aufnahme_wiedergabe",
            "aufnahme_text_gross", "aufnahme_kamera_menue",
        ]
        XCTAssertEqual(Set(namen).count, namen.count, "Jeder Name im Katalog kommt nur einmal vor")
        for name in erwartet {
            XCTAssertTrue(namen.contains(name), "Im Katalog fehlt: \(name)")
        }
    }

    // MARK: - Übersicht (Auftrag D1)

    func testUhrStehtInDerBeispielFassungFest() {
        let zustand = AppZustand.beispiel()
        XCTAssertEqual(zustand.jetzt, BeispielDaten.jetzt)
        XCTAssertEqual(zustand.heute, Kalendertag(zeitpunkt: BeispielDaten.jetzt, zeitzone: Takt.standardZeitzone))
        XCTAssertNil(AppZustand.geraet().festesJetzt, "Auf dem iPhone gilt die Uhr des iPhones")
    }

    func testUebersichtBeispielNurInDerBeispielFassungBisEchteZahlenKommen() {
        let zustand = AppZustand.beispiel()
        XCTAssertEqual(zustand.uebersicht, BeispielDaten.uebersicht(heute: zustand.heute))
        XCTAssertEqual(AppZustand.geraet().uebersicht, UebersichtZahlen(), "Auf dem iPhone nie erfundene Zahlen")

        let echt = UebersichtZahlen(
            follower: [FollowerStand(plattform: .youtube, follower: 7, zuwachs: 1)],
            tage: [TagesAufrufe(tag: zustand.heute, aufrufe: 5)])
        zustand.uebernehmen(uebersicht: echt)
        XCTAssertEqual(zustand.uebersicht, echt)
    }

    func testBeispielZahlenReichenFuerZweiWochen() {
        let zustand = AppZustand.beispiel()
        let zahlen = zustand.uebersicht
        XCTAssertGreaterThanOrEqual(zahlen.tage.count, 2 * Uebersicht.tage, "Mindestens zwei Wochen; für den Verlauf gibt es mehr (Auftrag D6)")
        XCTAssertEqual(zahlen.tage.last?.tag, zustand.heute, "Der letzte Tag der Beispiel-Zahlen ist heute")
        let woche = Uebersicht.aufrufe(zahlen.tage, heute: zustand.heute)
        XCTAssertEqual(woche.saeulen.count, Uebersicht.tage)
        XCTAssertEqual(woche.saeulen.last?.istHeute, true)
        XCTAssertNotNil(woche.veraenderungText, "Mit zwei Wochen gibt es den Vergleich zur Vorwoche")
        XCTAssertFalse(zahlen.follower.isEmpty)
    }

    func testPlaeneUndFarbenDesKanals() {
        let zustand = AppZustand.beispiel()
        XCTAssertEqual(zustand.plaene.count, zustand.daten.plaene.count, "Alle Beispiel-Pläne gehören zu Videos des Kanals")
        XCTAssertEqual(zustand.formatFarbe(nil), .grau, "Ohne Format (Einzeln) grau")
        let format = zustand.formate.first
        XCTAssertNotNil(format)
        XCTAssertEqual(zustand.formatFarbe(format?.id), format?.farbe)
    }

    func testAlsNaechstesHatInDenBeispielenEinErstesVideo() {
        let zustand = AppZustand.beispiel()
        let offene = AlsNaechstes.eintraege(videos: zustand.videos, plaene: zustand.plaene, heute: zustand.heute)
        let online = Verlauf.eintraege(videos: zustand.videos)
        XCTAssertFalse(offene.isEmpty, "Start zeigt ein nächstes Video")
        XCTAssertFalse(online.isEmpty, "Start zeigt „Zuletzt online“")
        XCTAssertEqual(offene.count + online.count, zustand.videos.count, "Jedes Video ist entweder offen oder online")
    }

    func testLeeresKontoHatKeinNaechstesVideo() {
        let zustand = AppZustand(daten: .leer, festesJetzt: BeispielDaten.jetzt)
        let offene = AlsNaechstes.eintraege(videos: zustand.videos, plaene: zustand.plaene, heute: zustand.heute)
        XCTAssertTrue(offene.isEmpty, "Dann steht dort der Eingang „Neues Video“")
        XCTAssertEqual(zustand.uebersicht, UebersichtZahlen())
    }

    // MARK: - Design Runde 3 (Auftrag D2)

    func testBildStandKommtAusDemKernUndAlleStaendeKommenVor() {
        let zustand = AppZustand.beispiel()
        var gesehen = Set<BildStand>()
        for video in zustand.videos {
            let stand = zustand.bildStand(von: video)
            let erwartet = BildStand.von(
                video: video, stand: zustand.stand(von: video),
                blaetter: zustand.daten.postblaetter, laeufe: zustand.daten.postlaeufe)
            XCTAssertEqual(stand, erwartet, video.titel)
            gesehen.insert(stand)
        }
        XCTAssertEqual(gesehen, Set(BildStand.allCases), "Die Beispiel-Daten zeigen alle fünf Stände")
    }

    func testArchivZeigtJedesVideoEinmalNeuesteZuerstUndFiltertNachFormat() {
        let zustand = AppZustand.beispiel()
        let archiv = zustand.archivVideos
        XCTAssertEqual(archiv.count, zustand.videos.count)
        XCTAssertEqual(Set(archiv.map(\.id)).count, archiv.count, "Jedes Video steht einmal da")
        XCTAssertEqual(archiv, Archiv.sortiert(archiv), "Die Reihenfolge ist die des Kerns")
        for gruppe in Archiv.gruppen(archiv) {
            let treffer = Archiv.filtern(archiv, gruppe: gruppe.name)
            XCTAssertEqual(treffer.count, gruppe.anzahl, gruppe.name)
        }
        XCTAssertTrue(zustand.archivEintraege(.clips).isEmpty, "Clips: keine erfundenen Einträge (E09)")
        XCTAssertTrue(zustand.archivEintraege(.sounds).isEmpty, "Sounds: keine erfundenen Einträge (E09)")
        XCTAssertEqual(zustand.archivArten, [.videos], "Leere Clips und Sounds stehen nicht zur Wahl (PE)")
    }

    func testKachelnGebenJedesVideoEinmalUndAuchLeereFormate() {
        let zustand = AppZustand.beispiel()
        let kacheln = zustand.kacheln
        XCTAssertGreaterThanOrEqual(kacheln.count, zustand.formate.count)
        XCTAssertEqual(kacheln.map(\.anzahl).reduce(0, +), zustand.videos.count)
        for kachel in kacheln {
            XCTAssertEqual(zustand.kachel(formatId: kachel.formatId), kachel, kachel.name)
        }
        let leer = AppZustand(daten: AppDaten(nutzer: nil, kanaele: zustand.daten.kanaele, formate: zustand.formate, videos: [], plaene: []),
                              festesJetzt: BeispielDaten.jetzt)
        XCTAssertEqual(leer.kacheln.count, leer.formate.count, "Ein Format ohne Video hat trotzdem seine Kachel")
    }

    func testFilterGiltFuerDieSichtUndFaelltZurueck() {
        let zustand = AppZustand.beispiel()
        XCTAssertEqual(zustand.zahlenAuswahl, .gesamt)
        XCTAssertEqual(zustand.auswahlOptionen.first, .gesamt)
        zustand.waehle(zahlen: .plattform(.instagram))
        XCTAssertEqual(zustand.sicht.auswahl, .plattform(.instagram))
        XCTAssertEqual(zustand.sicht, Uebersicht.sicht(zustand.uebersicht, auswahl: .plattform(.instagram), heute: zustand.heute))
        let leer = AppZustand(daten: .leer, festesJetzt: BeispielDaten.jetzt)
        leer.waehle(zahlen: .plattform(.instagram))
        XCTAssertEqual(leer.zahlenAuswahl, .gesamt, "Ohne verbundene Plattform bleibt es bei „Gesamt“")
    }

    // MARK: - Design Runde 4 (Auftrag D3)

    func testHervorhebungRahmtDieTrefferUndHebtSichAuf() {
        let zustand = AppZustand.beispiel()
        guard let erstes = zustand.videos.first(where: { $0.formatId != nil }) else {
            XCTFail("Die Beispiele haben Videos mit Format")
            return
        }
        XCTAssertFalse(zustand.videos.contains { zustand.istHervorgehoben($0) }, "Ohne Hervorhebung ist nichts hervorgehoben")
        XCTAssertNil(zustand.hervorhebungName)
        zustand.hebeHervor(formatId: erstes.formatId)
        for video in zustand.videos {
            XCTAssertEqual(zustand.istHervorgehoben(video), video.formatId == erstes.formatId, video.titel)
        }
        XCTAssertTrue(zustand.videos.contains { !zustand.istHervorgehoben($0) }, "Die Beispiele haben mehrere Formate")
        XCTAssertNotNil(zustand.hervorhebungName, "Die Leiste nennt das hervorgehobene Format")
        zustand.hebeHervor(formatId: erstes.formatId)
        XCTAssertFalse(zustand.videos.contains { zustand.istHervorgehoben($0) }, "Dasselbe Format noch einmal hebt auf")
        zustand.hebeHervor(formatId: erstes.formatId)
        zustand.loeseHervorhebung()
        XCTAssertNil(zustand.hervorhebung)
    }

    func testKanalZeigtNurDiePlattformenDesKanalsUndDieErsteAlsStandard() {
        let zustand = AppZustand.beispiel()
        let arten = zustand.kanalArten
        XCTAssertEqual(arten, PlattformArt.angeboten(kanal: zustand.gewaehlterKanal!, videos: zustand.videos))
        XCTAssertFalse(arten.isEmpty)
        XCTAssertEqual(zustand.kanalPlattform, arten.first)
        for art in arten {
            XCTAssertNotNil(art.plattform, "Zeigt die App eine Plattform, kennt auch der Kern sie: \(art.name)")
        }
        let andere = arten.dropFirst().first
        XCTAssertNotNil(andere, "Die Beispiele haben mehr als eine Plattform")
        if let andere {
            zustand.waehle(kanalPlattform: andere)
            XCTAssertEqual(zustand.kanalPlattform, andere)
        }
        let leer = AppZustand(daten: .leer, festesJetzt: BeispielDaten.jetzt)
        XCTAssertTrue(leer.kanalArten.isEmpty, "Ohne Kanal gibt es keine Plattform")
        XCTAssertNil(leer.kanalPlattform)
    }

    func testKanalKopfKommtAusDemKernUndDieBioNurAusDenBeispielen() {
        let zustand = AppZustand.beispiel()
        let gesamt = zustand.kanalKopf(fuer: nil)
        XCTAssertEqual(gesamt.name, zustand.kanalName)
        XCTAssertEqual(gesamt.zahlen.last?.wert, zustand.followerGesamtText)
        XCTAssertEqual(gesamt.zahlen.first?.wert, String(zustand.onlineEintraege(fuer: nil).count))
        XCTAssertNotNil(gesamt.bio, "Die Beispiele haben eine erfundene Bio")
        for art in zustand.kanalArten {
            let kopf = zustand.kanalKopf(fuer: art)
            XCTAssertEqual(kopf.art, KanalKopfBau.art(art))
            XCTAssertEqual(kopf.videosQuer, KanalKopfBau.videosQuer(art))
            XCTAssertTrue(kopf.zahlen.contains { $0.wert == zustand.followerText(fuer: art) }, "Follower: \(art.name)")
            XCTAssertEqual(kopf.linkText != nil, zustand.kontoAdresse(fuer: art) != nil, "Link nur mit https-Adresse: \(art.name)")
        }
        let ohne = AppZustand(daten: BeispielDaten.laden(bundle: .main), festesJetzt: BeispielDaten.jetzt)
        XCTAssertNil(ohne.kanalBio, "Echte Konten haben keine erfundene Bio")
    }

    func testKanalStartetMitGesamtUndWechseltZurPlattformUndZurueck() {
        let zustand = AppZustand.beispiel()
        XCTAssertGreaterThan(zustand.kanalArten.count, 1, "Die Beispiele haben mehr als eine Plattform")
        XCTAssertTrue(zustand.kanalZeigtGesamt, "Der Tab Kanal beginnt mit Gesamt")
        zustand.waehle(kanalPlattform: .instagram)
        XCTAssertFalse(zustand.kanalZeigtGesamt)
        XCTAssertEqual(zustand.kanalPlattform, .instagram)
        zustand.waehleKanalGesamt()
        XCTAssertTrue(zustand.kanalZeigtGesamt)
        let sicht = Uebersicht.sicht(zustand.uebersicht, auswahl: .gesamt, heute: zustand.heute)
        XCTAssertEqual(zustand.followerGesamtText, sicht.followerText, "Die Follower kommen aus dem Kern")
        XCTAssertEqual(zustand.letztePosts, VideoVerlauf.letzte(videos: zustand.videos))
        XCTAssertEqual(zustand.bestesVideo, VideoVerlauf.bestes(videos: zustand.videos, aufrufe: zustand.daten.videoAufrufe))
        let leer = AppZustand(daten: .leer, festesJetzt: BeispielDaten.jetzt)
        XCTAssertFalse(leer.kanalZeigtGesamt, "Ohne Plattform gibt es nichts zusammenzufassen")
    }

    func testKontoAdresseNurFuerGueltigeHttpsAdressen() {
        let zustand = AppZustand.beispiel()
        for art in zustand.kanalArten {
            if let adresse = zustand.kontoAdresse(fuer: art) {
                XCTAssertEqual(adresse.scheme, "https", "Nur https wird geöffnet: \(art.name)")
            }
        }
        XCTAssertNil(zustand.kontoAdresse(fuer: .facebook), "Zu einer Art ohne Plattform im Kern gibt es kein Konto")
    }

    func testDieBeispieleZeigenMehrereFormatFarbenUndPlattformen() {
        let zustand = AppZustand.beispiel()
        let farben = Set(zustand.formate.map { zustand.formatFarbe($0.id) })
        XCTAssertGreaterThanOrEqual(farben.count, 5, "Die Beispiele zeigen mehrere verschiedene Format-Farben")
        let instagram = zustand.feed(fuer: .instagram)
        XCTAssertFalse(instagram.isEmpty, "Instagram hat Felder im Raster")
        let tiktok = zustand.feed(fuer: .tiktok)
        XCTAssertFalse(tiktok.isEmpty, "TikTok hat Felder im Raster")
        XCTAssertTrue(zustand.feed(fuer: .facebook).isEmpty, "Mit den Beispielen ist Facebook nicht verbunden")
    }

    func testNeuesVideoLegtGenauEinsAnUndDiePlaketteStimmtDamitUeberein() async {
        let zustand = AppZustand.beispiel()
        guard let format = zustand.formate.first else {
            XCTFail("Die Beispiele haben ein Format")
            return
        }
        let vorher = zustand.videos.count
        let versprochen = zustand.plaketteNeuesVideo(formatId: format.id)
        XCTAssertEqual(zustand.videos.count, vorher, "Die Vorschau der Plakette speichert nichts")
        let ergebnis = await zustand.legeVideoAn(titel: "Folge Neu", formatId: format.id)
        guard case .angelegt(let id) = ergebnis else {
            XCTFail("Das Video wird angelegt: \(ergebnis)")
            return
        }
        let nachher = zustand.videos
        XCTAssertEqual(nachher.count, vorher + 1)
        guard let neu = nachher.first(where: { $0.id == id }) else {
            XCTFail("Das neue Video steht im Kanal")
            return
        }
        XCTAssertEqual(neu.formatId, format.id)
        XCTAssertEqual(zustand.plakette(von: neu), versprochen, "Die Plakette aus der Vorschau ist die des angelegten Videos")
        XCTAssertEqual(zustand.stand(von: neu).sichtbar, .geplant)
    }

    func testVerlaufZeigtImmerNurEinenWert() {
        let zustand = AppZustand.beispiel()
        XCTAssertEqual(zustand.verlaufWert, .aufrufe, "Die Seite beginnt mit den Aufrufen")
        zustand.waehle(verlaufWert: .follower)
        XCTAssertEqual(zustand.verlaufWert, .follower)
        XCTAssertEqual(VerlaufWert.allCases.count, 2)
    }

    func testVerlaufFolgtDemZeitraumUndDemFilter() {
        let zustand = AppZustand.beispiel()
        zustand.waehle(zeitraum: .tage7)
        XCTAssertEqual(zustand.verlauf, Uebersicht.verlauf(zustand.uebersicht, auswahl: .gesamt, zeitraum: .tage7, heute: zustand.heute))
        zustand.waehle(zahlen: .plattform(.instagram))
        zustand.waehle(zeitraum: .alles)
        XCTAssertEqual(
            zustand.verlauf,
            Uebersicht.verlauf(zustand.uebersicht, auswahl: .plattform(.instagram), zeitraum: .alles, heute: zustand.heute))
        XCTAssertEqual(
            zustand.followerLinie,
            Uebersicht.verlauf(zustand.uebersicht, auswahl: .plattform(.instagram), zeitraum: .tage30, heute: zustand.heute))
    }

    func testAnsichtenGeltenJeStelle() {
        let zustand = AppZustand.beispiel()
        XCTAssertEqual(zustand.videosAnsicht, .raster)
        zustand.waehle(videosAnsicht: .liste)
        XCTAssertEqual(zustand.videosAnsicht, .liste)
    }
}
