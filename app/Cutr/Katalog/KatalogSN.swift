import SwiftUI
import DrehKern

/// Katalog-Einträge zu Auftrag SN: der Schnitt nach dem Zielbild. `schnitt_soll_1` bis `schnitt_soll_6` haben genau die Inhalte der
/// Soll-Bilder (`plan/soll_schnitt/schnitt_1` bis `schnitt_6`), damit man Bild und Soll nebeneinander legen kann (Größe `18promax`). Sie
/// stehen im Kern (`SchnittSollBeispiel`) und sind dort geprüft. Gezeichnet wird die ganze Film-Seite wie in der App; statt der Aufnahmen
/// stehen Ausschnitte des Katalog-Fotos da. Die übrigen Einträge zeigen den Film aus `SchnittBeispiel` („Der Tisch“).
enum KatalogSN {
    @MainActor
    static var eintraege: [KatalogEintrag] { sollBilder + weitere }

    // MARK: - Die Soll-Bilder

    private typealias Soll = SchnittSollBeispiel

    @MainActor
    private static var sollBilder: [KatalogEintrag] {
        [
            eintrag("schnitt_soll_1", zustand: "Soll-Bild 1, nichts gewählt: der ganze Film mit sechs Stücken, darunter 6 Stücke · 0:58, der Titel, 4 Pausen 0:06 mit Raus und der mitlaufende Text") {
                ganzerFilm()
            },
            eintrag("schnitt_soll_2", zustand: "Soll-Bild 2, Stück 2.1 b gewählt: weißer Rahmen mit zwei Griffen, die Nachbarn dunkel; Trennen, Stelle raus, Ton, Entfernen, darunter die Zeile „Takes“ mit Liste | Raster rechts und die zwei Takes") {
                gewaehlt()
            },
            eintrag("schnitt_soll_3", zustand: "Soll-Bild 3, die rechte Kante von 2.1 b wird gezogen: der Zeiger steht an der Kante (0:31,2), darunter 0:09,2 und der Text; was hinter der Kante liegt, ist durchgestrichen") {
                kante()
            },
            eintrag("schnitt_soll_4", zustand: "Soll-Bild 4, Stelle raus: zwei rote Griffe auf dem Streifen, darunter der Satz zum Wischen mit „also, äh,“ in Rot; Abbrechen und 1,8 s raus") {
                stelleRaus()
            },
            eintrag("schnitt_soll_5", zustand: "Soll-Bild 5, der Übergang vor 2.1 c gewählt: Schnitt, Blende, Über Schwarz als kleine Bilder und die Dauer 0,5 s") {
                uebergang()
            },
            eintrag("schnitt_soll_6", zustand: "Soll-Bild 6, gesichert: oben rechts der Haken, unten In Fotos gesichert, 4K · 0:58 und Ansehen") {
                ganzerFilm(sicherer: FilmSicherer(still: .fertig, aktiv: true, gesichertMs: 58_000, gesichertFilmMs: 58_000, groesse: "4K"))
            },
            eintrag("schnitt_soll_ton", zustand: "Ton von Stück 2.1 b offen, an der Stelle der Werkzeuge: Lautstärke-Regler, Stumm und Zurück") {
                gewaehlt(werkzeug: .ton)
            },
            eintrag("schnitt_soll_raster", zustand: "Die Takes von 2.1 b als Raster: große Bilder, darunter Take, Länge und der Hinweis; der Haken steht am Take im Film") {
                gewaehlt(werkzeug: .raster)
            },
            eintrag("schnitt_soll_sichern_laeuft", zustand: "Film sichern läuft: nur der Ring oben rechts (40 %), keine Meldung, der Schnitt bleibt bedienbar") {
                ganzerFilm(sicherer: FilmSicherer(still: .baut, fortschritt: 0.4))
            },
            eintrag("schnitt_soll_sichern_fehler", zustand: "Film sichern ging nicht: unten ein Satz, was zu tun ist, und Nochmal") {
                ganzerFilm(sicherer: FilmSicherer(still: .fehler(FilmSichernText.fotosNichtErlaubt), aktiv: true))
            },
            eintrag("schnitt_soll_1_gross", zustand: "Wie schnitt_soll_1 mit der größten Schrift: nichts überlappt") {
                ganzerFilm().dynamicTypeSize(.accessibility5)
            },
            eintrag("schnitt_soll_2_gross", zustand: "Wie schnitt_soll_2 mit der größten Schrift: nichts überlappt, die Werkzeuge bleiben ganz zu sehen") {
                gewaehlt().dynamicTypeSize(.accessibility5)
            },
            eintrag("schnitt_soll_4_gross", zustand: "Wie schnitt_soll_4 mit der größten Schrift: Abbrechen und Raus bleiben zu sehen") {
                stelleRaus().dynamicTypeSize(.accessibility5)
            },
            eintrag("schnitt_soll_1_61", zustand: "Wie schnitt_soll_1 auf 6,1 Zoll (393 × 852 Punkte, oben links gezeichnet)") {
                ganzerFilm(schirm: KatalogDR.klein)
            },
            eintrag("schnitt_soll_2_61", zustand: "Wie schnitt_soll_2 auf 6,1 Zoll (393 × 852 Punkte, oben links gezeichnet)") {
                gewaehlt(schirm: KatalogDR.klein)
            },
        ]
    }

    @MainActor
    private static func ganzerFilm(sicherer: FilmSicherer? = nil, schirm: DrehBildschirm? = nil) -> some View {
        seite(sollArbeit(zeigerMs: 26_000, sicherer: sicherer), schirm: schirm)
    }

    @MainActor
    private static func gewaehlt(werkzeug: SchnittWerkzeug = .keins, schirm: DrehBildschirm? = nil) -> some View {
        let a = sollArbeit(auswahl: .stueck(Soll.b), zeigerMs: 26_000)
        a.werkzeug = werkzeug
        return seite(a, fenster: 14_000..<40_000, schirm: schirm)
    }

    @MainActor
    private static func kante() -> some View {
        let a = sollArbeit(.danach, auswahl: .stueck(Soll.b), zeigerMs: 26_000)
        if let s = a.ansicht?.stueck(teil: Soll.b) {
            a.zeigeZug(KantenZug(teil: Soll.b, seite: .ende, umMs: 9_200 - s.dauerMs, rast: nil, punkte: []))
        }
        return seite(a, fenster: 24_000..<34_000)
    }

    @MainActor
    private static func stelleRaus() -> some View {
        let a = sollArbeit(.mitte, auswahl: .stueck(Soll.b), zeigerMs: 27_500)
        if let ansicht = a.ansicht {
            let woerter = ansicht.woerter(teil: Soll.b)
            if let von = woerter.first(where: { $0.text == "also," }), let bis = woerter.first(where: { $0.text == "äh," }),
               let stelle = ansicht.stelle(von: von, bis: bis, in: woerter) {
                a.zeigeRaus(vonMs: stelle.vonMs, bisMs: stelle.bisMs)
            }
        }
        return seite(a, fenster: 21_000..<33_000)
    }

    @MainActor
    private static func uebergang() -> some View {
        let naht = Soll.stuecke[4]
        var bearbeitung = SchnittBearbeitung(Soll.bauen().stand)
        _ = bearbeitung.ausfuehren(bearbeitung.ansicht.uebergang(teil: naht, .blende, dauerMs: 500, jetzt: SchnittBeispiel.jetzt(0)))
        let a = arbeit(bearbeitung, auswahl: .schnittstelle(naht), zeigerMs: 31_000, pegel: Soll.bauen().pegel)
        return seite(a, fenster: 16_000..<40_000)
    }

    @MainActor
    private static func sollArbeit(_ versprecher: Soll.Versprecher = .keiner, auswahl: SchnittAuswahl = .nichts, zeigerMs: Int,
                                   sicherer: FilmSicherer? = nil) -> SchnittArbeit {
        let b = Soll.bauen(versprecher)
        var bearbeitung = SchnittBearbeitung(b.stand)
        // Wie im Soll-Bild gibt es schon etwas zum Zurücknehmen: Der Ton von Stück 1 ging einmal leiser und wieder zurück.
        for (i, laut) in [80, 100].enumerated() {
            _ = bearbeitung.ausfuehren(
                bearbeitung.ansicht.ton(teil: Soll.stuecke[0], lautstaerke: laut, stumm: false, jetzt: SchnittBeispiel.jetzt(i)))
        }
        return arbeit(bearbeitung, auswahl: auswahl, zeigerMs: zeigerMs, pegel: b.pegel, sicherer: sicherer)
    }

    // MARK: - Weitere Zustände

    @MainActor
    private static var weitere: [KatalogEintrag] {
        [
            eintrag("schnitt", zustand: "nichts gewählt: der ganze Film „Der Tisch“, darunter Titel, Pausen und Text") {
                seite(arbeit(SchnittBeispiel.bauen(), zeigerMs: 4_000))
            },
            eintrag("schnitt_kamera", zustand: "zwei iPhones: Stück 2 gewählt, die Wahl der Kamera steht zwischen den Werkzeugen und den Takes (bei mehreren Takes rechts daneben Liste | Raster), B gilt an dieser Stelle") {
                let b = SchnittBeispiel.bauen()
                seite(arbeit(b, auswahl: .stueck(b.teile[1]), zeigerMs: anfang(b, 1) + 3_000))
            },
            eintrag("schnitt_kurz", zustand: "ein kurzer Film (drei Stücke, wenige Sekunden) füllt die Breite, jedes Stück ist gut greifbar") {
                seite(arbeit(SchnittBeispiel.bauen(kurz: true), zeigerMs: 0))
            },
            eintrag("schnitt_kurz_gewaehlt", zustand: "im kurzen Film ist das kürzeste Stück gewählt: beide Griffe sind im Bild, die Nachbarn bleiben antippbar") {
                let a = arbeit(SchnittBeispiel.bauen(kurz: true), zeigerMs: 0)
                if let kurz = a.ansicht?.stuecke.min(by: { $0.dauerMs < $1.dauerMs }) { a.waehle(stueck: kurz.id, beiMs: kurz.filmVonMs) }
                return seite(a)
            },
            eintrag("schnitt_luecke", zustand: "bei Stück 3 fehlt die Aufnahme auf diesem iPhone: im Bild steht „Aufnahme fehlt“, auf dem Streifen bleibt das Stück ohne Bilder") {
                let b = SchnittBeispiel.bauen(mitLuecke: true)
                seite(arbeit(b, zeigerMs: anfang(b, 2) + 500))
            },
            eintrag("schnitt_leer", zustand: "noch nichts gedreht: der Eingang „Drehen“") {
                seite(arbeit(SchnittBeispiel.bauen(leer: true), zeigerMs: 0))
            },
            eintrag("schnitt_weg_takes", zustand: "Weg hinein: die Take-Bibliothek mit „Im Schnitt ansehen“ oben") {
                NavigationStack {
                    TakesAnsicht(
                        lage: TakeBeispiel.bauen().lage, jetzt: { TakeBeispiel.jetzt }, still: true, tippen: { _ in },
                        drehen: {}, pruefen: { _ in }, schnitt: {})
                        .navigationTitle(TakeSeitenText.titel)
                        .navigationBarTitleDisplayMode(.inline)
                }
            },
            eintrag("schnitt_weg_pruefen", zustand: "Weg hinein: „Bitte prüfen“ mit „Im Schnitt ansehen“ unter der Liste") {
                NavigationStack {
                    PruefenAnsicht(
                        lage: TakeBeispiel.bauen().lage, knotenId: nil, jetzt: { TakeBeispiel.jetzt }, tippen: { _ in },
                        schnitt: {})
                        .navigationTitle(TakeSeitenText.pruefenTitel)
                        .navigationBarTitleDisplayMode(.inline)
                }
            },
        ]
    }

    // MARK: - Bausteine

    /// Der Zustand der Seite aus einem Beispiel: ohne Dateien (kein Spieler), Speichern tut nichts.
    @MainActor
    private static func arbeit(_ beispiel: SchnittBeispiel, auswahl: SchnittAuswahl = .nichts, zeigerMs: Int) -> SchnittArbeit {
        arbeit(SchnittBearbeitung(beispiel.stand), auswahl: auswahl, zeigerMs: zeigerMs)
    }

    @MainActor
    private static func arbeit(_ bearbeitung: SchnittBearbeitung, auswahl: SchnittAuswahl, zeigerMs: Int, pegel: [String: Pegel] = [:],
                               sicherer: FilmSicherer? = nil) -> SchnittArbeit {
        let a = SchnittArbeit(
            bearbeitung: bearbeitung, spieler: FilmSpieler(still: bearbeitung.ansicht.film, positionMs: zeigerMs),
            filmOrdner: nil, speichern: { _, _ in }, uhr: { SchnittBeispiel.jetzt(0) },
            sicherer: sicherer ?? FilmSicherer(aktiv: true), bilder: KatalogBilder.aufnahme, pegel: pegel)
        a.auswahl = auswahl
        return a
    }

    private static func anfang(_ b: SchnittBeispiel, _ i: Int) -> Int {
        SchnittAnsicht(b.stand).stueck(teil: b.teile[i])?.filmVonMs ?? 0
    }

    /// Die Film-Seite wie in der App, auf Schnitt gestellt.
    @MainActor
    private static func seite(_ arbeit: SchnittArbeit, fenster: Range<Int>? = nil, schirm: DrehBildschirm? = nil) -> FilmSeitenAnsicht {
        var sitzung = DrehSollBeispiel.sitzung
        sitzung.modusWechseln(.schnitt)
        let eingabe = DrehSollBeispiel.bereit(geraete: [KatalogFP.einIPhone(nimmtAuf: false)], sitzung: sitzung)
        return FilmSeitenAnsicht(
            stand: FilmSeite.bauen(eingabe), mitPlan: true, kamera: AnyView(AufnahmeBildPlatzhalter()),
            schnitt: AnyView(SchnittSeite(videoId: KatalogVideoSeite.teilsGedrehtesVideo(), arbeit: arbeit, fenster: fenster)),
            sicherer: arbeit.sicherer, aktionen: FilmSeitenAktionen(wenden: {}), bildschirmVorgabe: schirm)
    }

    @MainActor
    private static func eintrag<Seite: View>(
        _ name: String, zustand: String, @ViewBuilder baue: @escaping @MainActor () -> Seite
    ) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: "Schnitt", zustand: zustand, modus: .dunkel) {
            AnyView(baue().environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
        }
    }
}
