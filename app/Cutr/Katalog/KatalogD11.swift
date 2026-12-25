import SwiftUI
import DrehKern

/// Katalog-Einträge von Auftrag D11/SN: die Schnitt-Seite und die Wege von den Take-Seiten in den Schnitt. „Film sichern“ steht
/// seit Auftrag SI oben rechts (`FilmSichernKnopf`, die Einträge `schnitt_sichern_*` zeigen ihn stehend, ohne Bau; auf der
/// Film-Seite: `film_schnitt_sichern_*` in KatalogFP).
/// Die Schnitt-Einträge zeigen dieselbe Seite wie die App (`SchnittSeite` mit `SchnittArbeit`), nur mit den erfundenen Daten
/// aus dem Kern (`SchnittBeispiel`): „Der Tisch“, sechs Stücke in drei Drehs, Stück 2 mit drei Takes und einem Wechsel auf
/// Kamera B, Pausen in Stück 4 und 6, eine herausgenommene Stelle in Stück 5. Ohne Dateien zeigt die Timeline graue Kacheln
/// statt Bilder. Das Blatt mit den Takes steht hier fest unten (das System-Blatt zeichnet der Bilder-Test nicht).
/// Der erste Eintrag jeder Seite zeigt sie so, wie man sie normal sieht.
enum KatalogD11 {
    private static let schnitt = "Schnitt"

    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("schnitt", seite: schnitt, zustand: "nichts gewählt: oben groß der Film, darunter Zeit mit ↶ ↷ und die Timeline mit Bildern, Stücken, Schnittstellen, Pausen und dem Zeiger in der Mitte; unten nur Abspielen; oben rechts Film sichern (SI)", modus: .dunkel) {
                seite(arbeit(SchnittBeispiel.bauen(), zeigerMs: 4_000))
            },
            eintrag("schnitt_hell", seite: schnitt, zustand: "dieselbe Seite, hell", modus: .hell) {
                seite(arbeit(SchnittBeispiel.bauen(), zeigerMs: 4_000))
            },
            eintrag("schnitt_stueck", seite: schnitt, zustand: "Stück 2 gewählt: Rahmen mit zwei Kanten-Griffen, darunter Name, Take und Länge, die Symbole Takes, Stelle raus, Kamera und Bewerten", modus: .dunkel) {
                let b = SchnittBeispiel.bauen()
                seite(arbeit(b, auswahl: .stueck(b.teile[1]), zeigerMs: mitte(b, 1)))
            },
            eintrag("schnitt_stueck_lang", seite: schnitt, zustand: "SL: nah herangezoomt ist Stück 2 breiter als der Bildschirm; gewählt rückt der Ausschnitt so, dass beide Kanten mit Griff zu sehen sind (Kern SchnittAusschnitt.passend)", modus: .dunkel) {
                seite(langesStueck())
            },
            eintrag("schnitt_kurz", seite: schnitt, zustand: "WG: ein kurzer Film (drei Stücke, wenige Sekunden), der Maßstab ist von einem langen Film gemerkt: zu Beginn füllt der Film die Breite, jedes Stück ist gut greifbar (Kern SchnittAusschnitt.start)", modus: .dunkel) {
                seite(kurzerFilm())
            },
            eintrag("schnitt_kurz_gewaehlt", seite: schnitt, zustand: "WG: im kurzen Film ist das kürzeste Stück gewählt: herangezoomt, gut zu sehen, beide Griffe im Bild; die Nachbarn bleiben antippbar (Kern SchnittTreffer)", modus: .dunkel) {
                seite(kurzerFilm(kuerzestesWaehlen: true))
            },
            eintrag("schnitt_kante", seite: schnitt, zustand: "die rechte Kante von Stück 2 wird gezogen, 1,2 s nach links: das große Bild zeigt das Bild an der Kante, darüber „Ende · 1,2 s kürzer“", modus: .dunkel) {
                let b = SchnittBeispiel.bauen()
                let a = arbeit(b, auswahl: .stueck(b.teile[1]), zeigerMs: mitte(b, 1))
                a.zeigeZug(KantenZug(teil: b.teile[1], seite: .ende, umMs: -1_200, rast: nil, punkte: []))
                return seite(a)
            },
            eintrag("schnitt_schnittstelle", seite: schnitt, zustand: "die Schnittstelle vor Stück 2 gewählt: darunter nur die Übergänge Harter Schnitt, Blende und Über Schwarz", modus: .dunkel) {
                let b = SchnittBeispiel.bauen()
                seite(arbeit(b, auswahl: .schnittstelle(b.teile[1]), zeigerMs: anfang(b, 1)))
            },
            eintrag("schnitt_takes_raster", seite: schnitt, zustand: "Blatt „Takes für Stück 2“ als Raster: drei Takes mit Bild, Länge und Bewertung, Take 3 gilt; oben Liste | Raster, unten „Alle Takes und Vorschau“", modus: .dunkel) {
                let b = SchnittBeispiel.bauen()
                seite(arbeit(b, auswahl: .stueck(b.teile[1]), zeigerMs: mitte(b, 1)), blattFest: true)
            },
            eintrag("schnitt_takes_liste", seite: schnitt, zustand: "dasselbe Blatt als Liste: je Take eine Zeile mit kleinem Bild, Länge, Inhalt und Bewertung", modus: .dunkel) {
                let b = SchnittBeispiel.bauen()
                let a = arbeit(b, auswahl: .stueck(b.teile[1]), zeigerMs: mitte(b, 1))
                a.takeAnsicht = .liste
                return seite(a, blattFest: true)
            },
            eintrag("schnitt_pause", seite: schnitt, zustand: "eine Pause in Stück 4 gewählt: darunter, wie lang sie ist, das Symbol raus/bleibt und „alle Pausen“ mit der Zeile, wie viel kürzer der Film ohne Pausen ist", modus: .dunkel) {
                let b = SchnittBeispiel.bauen()
                let a = arbeit(b, zeigerMs: 4_000)
                if let p = a.ansicht?.pausen.first {
                    a.auswahl = .pause(teil: p.teilId, drehVonMs: p.drehVonMs)
                    a.springen(zuMs: p.filmMs)
                }
                return seite(a)
            },
            eintrag("schnitt_kamera", seite: schnitt, zustand: "zwei iPhones: Stück 2 gewählt, Kamera aufgeklappt mit den Buchstaben D und B, B gilt an dieser Stelle", modus: .dunkel) {
                let b = SchnittBeispiel.bauen()
                let a = arbeit(b, auswahl: .stueck(b.teile[1]), zeigerMs: anfang(b, 1) + 3_000)
                a.werkzeug = .kamera
                return seite(a)
            },
            eintrag("schnitt_ein_iphone", seite: schnitt, zustand: "ein iPhone: Stück 2 gewählt, ohne Kamera-Symbol (nur Takes, Stelle raus, Bewerten)", modus: .dunkel) {
                let b = SchnittBeispiel.bauen(einIPhone: true)
                seite(arbeit(b, auswahl: .stueck(b.teile[1]), zeigerMs: mitte(b, 1)))
            },
            eintrag("schnitt_bewerten", seite: schnitt, zustand: "Stück 2 gewählt, Bewerten aufgeklappt: gut · teils gut · schlecht mit ◇ Empfehlung und ◆ deine", modus: .dunkel) {
                let b = SchnittBeispiel.bauen()
                let a = arbeit(b, auswahl: .stueck(b.teile[1]), zeigerMs: mitte(b, 1))
                a.werkzeug = .bewerten
                return seite(a)
            },
            eintrag("schnitt_stelle_raus", seite: schnitt, zustand: "Stelle raus in Stück 2: zwei Griffe um den Zeiger auf der Timeline, darunter „Raus: … · 2,0 s“ mit Abbrechen und Raus", modus: .dunkel) {
                let b = SchnittBeispiel.bauen()
                let a = arbeit(b, auswahl: .stueck(b.teile[1]), zeigerMs: mitte(b, 1))
                a.rausBeginnt()
                return seite(a)
            },
            eintrag("schnitt_rueckgaengig", seite: schnitt, zustand: "nach einem Tausch in Stück 2: Take 1 gilt, unten der Hinweis „Take 1 gewählt · Rückgängig“, ↶ ist an", modus: .dunkel) {
                seite(nachTausch())
            },
            eintrag("schnitt_luecke", seite: schnitt, zustand: "bei Stück 3 fehlt die Aufnahme auf diesem iPhone: gestrichelt in der Timeline, schwarzes Bild mit „Aufnahme fehlt“, darunter die Warnzeile", modus: .dunkel) {
                let b = SchnittBeispiel.bauen(mitLuecke: true)
                seite(arbeit(b, zeigerMs: mitte(b, 2)))
            },
            eintrag("schnitt_leer", seite: schnitt, zustand: "noch nichts gedreht: der Eingang „Drehen“", modus: .dunkel) {
                seite(arbeit(SchnittBeispiel.bauen(leer: true), zeigerMs: 0))
            },
            eintrag("schnitt_weg_takes", seite: schnitt, zustand: "Weg hinein: die Take-Bibliothek mit „Im Schnitt ansehen“ oben", modus: .dunkel) {
                NavigationStack {
                    TakesAnsicht(
                        lage: TakeBeispiel.bauen().lage, jetzt: { TakeBeispiel.jetzt }, still: true, tippen: { _ in },
                        drehen: {}, pruefen: { _ in }, schnitt: {})
                        .navigationTitle(TakeSeitenText.titel)
                        .navigationBarTitleDisplayMode(.inline)
                }
            },
            eintrag("schnitt_weg_pruefen", seite: schnitt, zustand: "Weg hinein: „Bitte prüfen“ mit „Im Schnitt ansehen“ unter der Liste", modus: .dunkel) {
                NavigationStack {
                    PruefenAnsicht(
                        lage: TakeBeispiel.bauen().lage, knotenId: nil, jetzt: { TakeBeispiel.jetzt }, tippen: { _ in },
                        schnitt: {})
                        .navigationTitle(TakeSeitenText.pruefenTitel)
                        .navigationBarTitleDisplayMode(.inline)
                }
            },
            eintrag("schnitt_sichern_laeuft", seite: schnitt, zustand: "SI: Film sichern läuft: oben rechts der Ring (40 %), oben „Lass Cutr offen, bis der Film fertig ist.“ und Abbrechen; läuft weiter, wenn man die Seite verlässt", modus: .dunkel) {
                seite(arbeit(SchnittBeispiel.bauen(), zeigerMs: 4_000,
                             sicherer: FilmSicherer(still: .baut, fortschritt: 0.4)))
            },
            eintrag("schnitt_sichern_fertig", seite: schnitt, zustand: "SI: Film gesichert: oben rechts ein Haken, oben ganz zu sehen „Der Film liegt in Fotos.“, In Fotos ansehen und ✕", modus: .dunkel) {
                seite(arbeit(SchnittBeispiel.bauen(), zeigerMs: 4_000, sicherer: FilmSicherer(still: .fertig, aktiv: true)))
            },
            eintrag("schnitt_sichern_fehler", seite: schnitt, zustand: "Fotos nicht erlaubt: oben rechts ein Ausrufezeichen, oben ganz zu sehen die Warnung mit dem, was zu tun ist, Nochmal versuchen und ✕", modus: .dunkel) {
                seite(arbeit(SchnittBeispiel.bauen(), zeigerMs: 4_000,
                             sicherer: FilmSicherer(still: .fehler(FilmSichernText.fotosNichtErlaubt), aktiv: true)))
            },
        ]
    }

    // MARK: Schnitt mit Beispiel-Daten

    /// Der Zustand der Seite aus einem Beispiel: ohne Dateien (kein Spieler, keine Bilder), Speichern tut nichts.
    @MainActor
    private static func arbeit(_ beispiel: SchnittBeispiel, auswahl: SchnittAuswahl = .nichts, zeigerMs: Int,
                               sicherer: FilmSicherer? = nil) -> SchnittArbeit {
        arbeit(SchnittBearbeitung(beispiel.stand), auswahl: auswahl, zeigerMs: zeigerMs, sicherer: sicherer)
    }

    @MainActor
    private static func arbeit(_ bearbeitung: SchnittBearbeitung, auswahl: SchnittAuswahl = .nichts, zeigerMs: Int,
                               sicherer: FilmSicherer? = nil) -> SchnittArbeit {
        let a = SchnittArbeit(
            bearbeitung: bearbeitung, spieler: FilmSpieler(still: bearbeitung.ansicht.film, positionMs: zeigerMs),
            filmOrdner: nil, speichern: { _, _ in }, uhr: { SchnittBeispiel.jetzt(0) },
            sicherer: sicherer ?? FilmSicherer(aktiv: true))
        a.auswahl = auswahl
        return a
    }

    /// Auftrag SL: Stück 2 nah herangezoomt (breiter als jeder Bildschirm), der Zeiger an seinem Anfang, dann gewählt wie mit
    /// einem Tipp: Der Ausschnitt rückt, bis beide Kanten mit Griff zu sehen sind. Breite: die kleinste Bild-Breite (375) ohne
    /// den Seitenrand, damit es auf jedem Gerät passt.
    @MainActor
    private static func langesStueck() -> SchnittArbeit {
        let b = SchnittBeispiel.bauen()
        let a = arbeit(b, zeigerMs: anfang(b, 1))
        a.massstab = SchnittMassstab(punkteJeSekunde: 240)
        a.waehle(.stueck(b.teile[1]))
        if let neu = a.passenderAusschnitt(breite: 375 - 2 * Double(Abstand.seite), rand: Double(SchnittTimeline.randAbstand)) {
            a.zeige(neu)
        }
        return a
    }

    /// Auftrag WG: der kurze Beispiel-Film mit dem Maßstab eines langen Films (12 pt/s). Der Start-Ausschnitt füllt die Breite
    /// (wie in der App beim Öffnen); mit `kuerzestesWaehlen` ist danach das kürzeste Stück gewählt wie mit einem Tipp.
    @MainActor
    private static func kurzerFilm(kuerzestesWaehlen: Bool = false) -> SchnittArbeit {
        let b = SchnittBeispiel.bauen(kurz: true)
        let ansicht = SchnittAnsicht(b.stand)
        let a = arbeit(b, zeigerMs: 0)
        let breite = 375 - 2 * Double(Abstand.seite)
        let rand = Double(SchnittTimeline.randAbstand)
        a.massstab = SchnittMassstab(punkteJeSekunde: 12)
        a.zeige(SchnittAusschnitt.start(gemerkt: a.massstab, zeigerMs: 0, filmMs: ansicht.film.dauerMs, breite: breite, rand: rand))
        if kuerzestesWaehlen, let kurz = ansicht.stuecke.min(by: { $0.dauerMs < $1.dauerMs }) {
            a.waehle(.stueck(kurz.teilId))
            if let neu = a.passenderAusschnitt(breite: breite, rand: rand) { a.zeige(neu) }
        }
        return a
    }

    /// Stück 2 nach dem Tausch auf Take 1, mit dem Hinweis „Rückgängig“ (der Kern rechnet den Tausch wie in der App).
    @MainActor
    private static func nachTausch() -> SchnittArbeit {
        let b = SchnittBeispiel.bauen()
        let teil = b.teile[1]
        var bearbeitung = SchnittBearbeitung(b.stand)
        var text: String?
        if let take1 = bearbeitung.ansicht.takes(teil: teil).first(where: { $0.wahl.nummer == 1 }),
           let w = bearbeitung.ansicht.tausche(teil: teil, drehId: take1.wahl.drehId, nummer: 1, jetzt: SchnittBeispiel.jetzt(1)) {
            _ = bearbeitung.ausfuehren(w)
            text = w.text
        }
        let a = arbeit(bearbeitung, auswahl: .stueck(teil), zeigerMs: mitte(bearbeitung.ansicht, teil))
        a.hinweis = text.map { RueckgaengigEintrag(text: $0) }
        return a
    }

    /// Film-Zeit in der Mitte bzw. am Anfang des Stücks mit dem Index `i`.
    private static func mitte(_ b: SchnittBeispiel, _ i: Int) -> Int {
        mitte(SchnittAnsicht(b.stand), b.teile[i])
    }

    private static func mitte(_ a: SchnittAnsicht, _ teil: Kennung) -> Int {
        guard let s = a.stueck(teil: teil) else { return 0 }
        return (s.filmVonMs + s.filmBisMs) / 2
    }

    private static func anfang(_ b: SchnittBeispiel, _ i: Int) -> Int {
        SchnittAnsicht(b.stand).stueck(teil: b.teile[i])?.filmVonMs ?? 0
    }

    @MainActor
    private static func seite(_ arbeit: SchnittArbeit, blattFest: Bool = false) -> some View {
        NavigationStack {
            SchnittSeite(videoId: KatalogVideoSeite.teilsGedrehtesVideo(), arbeit: arbeit, blattFest: blattFest)
        }
    }

    @MainActor
    private static func eintrag<Seite: View>(
        _ name: String,
        seite: String,
        zustand: String,
        modus: KatalogEintrag.Modus,
        @ViewBuilder baue: @escaping @MainActor () -> Seite
    ) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: seite, zustand: zustand, modus: modus) {
            AnyView(baue().environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
        }
    }
}
