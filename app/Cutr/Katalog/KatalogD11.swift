import SwiftUI
import DrehKern

/// Katalog-Einträge von Auftrag D11: die Schnitt-Seite, die Wege von den Take-Seiten in den Schnitt und „Film sichern“.
/// Alle zeigen das erfundene Video „Der Tisch“ (`SchnittSeitenBeispiel`, `FilmSichernBeispiel`): sechs Stücke, gewählt ist 1.1 b mit
/// drei Takes, Kamera D (dieses iPhone) und B. Blätter stehen hier fest unten (das System-Blatt zeichnet der Bilder-Test nicht).
/// Der erste Eintrag jeder Seite zeigt sie so, wie man sie normal sieht.
enum KatalogD11 {
    private static let schnitt = "Schnitt"
    private static let sichern = "Film sichern"

    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("schnitt", seite: schnitt, zustand: "Film oben, darunter die Reihen Zeiger, Kapitel, Stücke (◇ Empfehlung, ◆ deine) und Kamera; 1.1 b gewählt: Zeile mit Take, Länge, Kamera, Übergang, Bewertung und die Knöpfe Take, Kamera, Übergang, Hier teilen, Stelle raus; unten „Film sichern“", modus: .dunkel) {
                seite(SchnittVorgabe(modell: SchnittSeitenBeispiel.modell()))
            },
            eintrag("schnitt_hell", seite: schnitt, zustand: "dieselbe Seite, hell", modus: .hell) {
                seite(SchnittVorgabe(modell: SchnittSeitenBeispiel.modell()))
            },
            eintrag("schnitt_take", seite: schnitt, zustand: "Blatt „Take“: drei Takes von 1.1 b mit Kreis (welcher gilt), Länge und Inhalt, Bewertung gut · teils gut · schlecht mit ◇ Empfehlung und ◆ deine, „Alle Takes und Vorschau“", modus: .dunkel) {
                seite(SchnittVorgabe(modell: SchnittSeitenBeispiel.modell(), blatt: .take))
            },
            eintrag("schnitt_kamera", seite: schnitt, zustand: "Blatt „Kamera“: Kam. D · Regie oder Kam. B für 1.1 b, darunter „Hier teilen“", modus: .dunkel) {
                seite(SchnittVorgabe(modell: SchnittSeitenBeispiel.modell(), blatt: .kamera))
            },
            eintrag("schnitt_uebergang", seite: schnitt, zustand: "Blatt „Übergang“: wie 1.1 b beginnt, Harter Schnitt oder Blende", modus: .dunkel) {
                seite(SchnittVorgabe(modell: SchnittSeitenBeispiel.modell(), blatt: .uebergang))
            },
            eintrag("schnitt_stelle_raus", seite: schnitt, zustand: "Stelle raus: zwei Griffe um den Zeiger markieren 2 s in 1.1 b, darunter „Raus: … · 2,0 s“ mit Abbrechen und Raus", modus: .dunkel) {
                let modell = SchnittSeitenBeispiel.modell()
                seite(SchnittVorgabe(modell: modell, spanne: modell.rausAnfang))
            },
            eintrag("schnitt_stille", seite: schnitt, zustand: "Blatt „Stille“: Stille raus an, die Pausen je mit Raus oder Bleibt; in den Reihen gestrichelt, was herausgenommen ist", modus: .dunkel) {
                seite(SchnittVorgabe(modell: SchnittSeitenBeispiel.modell(), blatt: .stille))
            },
            eintrag("schnitt_rueckgaengig", seite: schnitt, zustand: "nach einem Tausch: Take 1 gilt, unten der Hinweis „Take 1 gewählt · Rückgängig“ (5 s), an den Reihen ↶", modus: .dunkel) {
                let vorher = SchnittSeitenBeispiel.modell()
                var nachher = vorher
                let text = nachher.tausche(take: 1)
                seite(SchnittVorgabe(modell: nachher, hinweis: text, vorher: vorher))
            },
            eintrag("schnitt_luecke", seite: schnitt, zustand: "bei einem Stück fehlt die Aufnahme auf diesem iPhone: gestrichelt in der Reihe, schwarzes Bild mit „Aufnahme fehlt“", modus: .dunkel) {
                seite(SchnittVorgabe(modell: SchnittSeitenBeispiel.mitLuecke()))
            },
            eintrag("schnitt_leer", seite: schnitt, zustand: "noch nichts gedreht: der Eingang „Drehen“", modus: .dunkel) {
                seite(SchnittVorgabe(modell: SchnittModell.aus(film: .leer)))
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
            eintrag("film_sichern", seite: sichern, zustand: "bereit: drei Schritte (Stücke holen, Film bauen, in Fotos legen), die iPhones (D dieses, B mit 4 Stücken), Platz, Knopf „Film sichern“", modus: .dunkel) {
                sichernSeite(.bereit)
            },
            eintrag("film_sichern_laeuft", seite: sichern, zustand: "läuft: Schritt 1 mit Ladekreis, Kamera B „2 von 4 Stücken · läuft“ mit Balken, „Lass die iPhones beieinander“, Abbrechen", modus: .dunkel) {
                sichernSeite(.laeuft)
            },
            eintrag("film_sichern_unterbrochen", seite: sichern, zustand: "abgebrochen: „Unterbrochen bei 2 von 4 Stücken. Was schon geholt ist, bleibt.“, Abbrechen und Weitermachen", modus: .dunkel) {
                sichernSeite(.unterbrochen)
            },
            eintrag("film_sichern_nicht_erreichbar", seite: sichern, zustand: "Kamera B antwortet nicht: Warnung mit dem, was zu tun ist, Zeile B „nicht erreichbar“, Abbrechen und Nochmal versuchen", modus: .dunkel) {
                sichernSeite(.nichtErreichbar(.b))
            },
            eintrag("film_sichern_speicher", seite: sichern, zustand: "zu wenig Platz: „Auf diesem iPhone fehlen 0,5 GB.“, Platz-Zeile mit Warnzeichen, Abbrechen und Nochmal versuchen", modus: .dunkel) {
                sichernSeite(.zuWenigPlatz)
            },
            eintrag("film_sichern_fertig", seite: sichern, zustand: "fertig: „Der Film liegt in Fotos.“ mit Länge und Größe, alle Schritte ✓, Zurück zum Schnitt und In Fotos ansehen", modus: .dunkel) {
                sichernSeite(.fertig)
            },
            eintrag("film_sichern_hell", seite: sichern, zustand: "läuft, hell", modus: .hell) {
                sichernSeite(.laeuft)
            },
        ]
    }

    @MainActor
    private static func seite(_ vorgabe: SchnittVorgabe) -> some View {
        NavigationStack {
            SchnittSeite(videoId: KatalogVideoSeite.teilsGedrehtesVideo(), vorgabe: vorgabe)
        }
    }

    @MainActor
    private static func sichernSeite(_ stand: FilmSichernStand) -> some View {
        NavigationStack {
            FilmSichernSeite(videoId: KatalogVideoSeite.teilsGedrehtesVideo(), lage: FilmSichernBeispiel.lage(stand))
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
