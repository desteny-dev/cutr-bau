import SwiftUI
import UIKit
import DrehKern

/// Katalog-Einträge zu Auftrag DR: die Dreh-Seite mit genau den Inhalten der Soll-Bilder (`plan/soll_dreh/soll_1` bis `soll_5`), damit
/// man Bild und Soll nebeneinander legen kann (Größe `18promax`, wie die Soll-Bilder). Die Inhalte stehen im Kern (`DrehSollBeispiel`)
/// und sind dort geprüft; es gibt im Katalog keine Kamera, das Bild ist der Platzhalter.
enum KatalogDR {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        var alle: [KatalogEintrag] = sollBilder
        alle.append(contentsOf: weitere)
        return alle
    }

    /// Das iPhone mit 6,1 Zoll, oben links in das größere Bild gezeichnet.
    private static let klein = DrehBildschirm(breite: 393, hoehe: 852, obenFrei: 59, untenFrei: 34)

    @MainActor
    private static var sollBilder: [KatalogEintrag] {
        [
            eintrag("soll_1", zustand: "Soll-Bild 1, bereit mit Plan: Bild-Box mit Zurück, Dreh | Schnitt und 4K · 25; Timeline bei 0:37 mit der Spanne; 2.1 Wo stehen wir, Abschnitt b, Sprechen 0:09, Take 3, Neu Werkbank; der Text; unten nur Aufnahme") {
                bereit()
            },
            eintrag("soll_2", zustand: "Soll-Bild 2, die Aufnahme läuft seit vier Sekunden: rote Zeit im Bild, 0:04 / 0:09, der Text groß, unten Nochmal, Stopp, Weiter; der große Knopf an derselben Stelle wie in soll_1") {
                aufnahme()
            },
            eintrag("soll_3", zustand: "Soll-Bild 3, ohne Plan: Werkstatt-Runde, 3 Stücke · 0:17, als Nächstes Stück 4, die Stichworte zum Tippen, unten Abspielen und Aufnahme") {
                ohnePlan()
            },
            eintrag("soll_4", zustand: "Soll-Bild 4: Das Kamera-Blatt liegt unter dem Bild, das Bild bleibt frei und scharf; Auflösung und Bilder pro Sekunde, dann die Belichtung mit offenem Regler") {
                seite(DrehSollBeispiel.bereit(geraete: iPhone), kameraBlattOffen: true)
            },
            eintrag("soll_5", zustand: "Soll-Bild 5: Das Take-Feld ist angetippt, statt des Textes stehen die Takes da: Take 2 im Film, Take 1 Satz nicht zu Ende") {
                seite(DrehSollBeispiel.bereit(geraete: iPhone), takesOffen: true)
            },
        ]
    }

    @MainActor
    private static var weitere: [KatalogEintrag] {
        [
            eintrag("soll_film", zustand: "Der Zeiger steht auf Gedrehtem (Skizze 05): Das Bild zeigt den Film, die Kamera ist klein, unten Abspielen und Aufnahme") {
                seite(DrehSollBeispiel.ansehen(geraete: iPhone))
            },
            eintrag("soll_titelkarte", zustand: "Der Zeiger steht auf einer Szene, die noch nicht gedreht ist (Skizze 06): Das Bild zeigt die Titelkarte") {
                seite(DrehSollBeispiel.titelkarte(geraete: iPhone))
            },
            eintrag("soll_1_61", zustand: "Wie soll_1 auf 6,1 Zoll (393 × 852 Punkte, oben links gezeichnet)") {
                bereit(schirm: klein)
            },
            eintrag("soll_2_61", zustand: "Wie soll_2 auf 6,1 Zoll (393 × 852 Punkte, oben links gezeichnet)") {
                aufnahme(schirm: klein)
            },
            eintrag("soll_3_61", zustand: "Wie soll_3 auf 6,1 Zoll (393 × 852 Punkte, oben links gezeichnet)") {
                ohnePlan(schirm: klein)
            },
            eintrag("soll_1_gross", zustand: "Wie soll_1 mit der größten Schrift: nichts überlappt, der Name bleibt eine Zeile") {
                bereit().dynamicTypeSize(.accessibility5)
            },
            eintrag("soll_2_gross", zustand: "Wie soll_2 mit der größten Schrift: nichts überlappt") {
                aufnahme().dynamicTypeSize(.accessibility5)
            },
            eintrag("soll_5_gross", zustand: "Wie soll_5 mit der größten Schrift: Die Takes bleiben lesbar") {
                seite(DrehSollBeispiel.bereit(geraete: iPhone), takesOffen: true).dynamicTypeSize(.accessibility5)
            },
        ]
    }

    // MARK: - Die Bilder (Auftrag DN)

    /// So viele verschiedene Beispiele gibt es: Ausschnitte des freien Katalog-Fotos.
    private static let ausschnitte = [
        CGRect(x: 0.30, y: 0.22, width: 0.45, height: 0.45), CGRect(x: 0, y: 0, width: 0.6, height: 0.6),
        CGRect(x: 0.4, y: 0.4, width: 0.6, height: 0.6),
    ]

    private static func bildName(_ nummer: Int) -> String { "beispiel_\(nummer % ausschnitte.count).mov" }

    /// Statt der Aufnahmen: Jedes Stück und jeder Take zeigt ein anderes Bild, sofort da und auf demselben Weg wie in der App.
    @MainActor
    private static let beispielBilder: FilmBilder = {
        var bilder: [String: FilmBildDaten] = [:]
        let foto = Bundle.main.url(forResource: "schneeflocke", withExtension: "jpg").flatMap { UIImage(contentsOfFile: $0.path) }?.cgImage
        if let foto {
            for (nummer, teil) in ausschnitte.enumerated() {
                let flaeche = CGRect(
                    x: teil.minX * CGFloat(foto.width), y: teil.minY * CGFloat(foto.height),
                    width: teil.width * CGFloat(foto.width), height: teil.height * CGFloat(foto.height)).integral
                if let bild = foto.cropping(to: flaeche) { bilder[bildName(nummer)] = FilmBildDaten(bild: bild) }
            }
        }
        return FilmBilder(ordner: FileManager.default.temporaryDirectory, beispiele: bilder)
    }()

    private static var takeBilder: [String: SchnittBild] {
        var bilder: [String: SchnittBild] = [:]
        for (nummer, take) in DrehSollBeispiel.takes.enumerated() { bilder[take.id] = SchnittBild(dateiname: bildName(nummer), ms: 0) }
        return bilder
    }

    /// Ohne Plan: die Stücke der Reihe als Film, gerechnet wie in der App (`FilmSeite.drehFilm`).
    private static func stueckFilm(_ reihe: FilmReihe) -> Film {
        var stellen: [Kennung: DateiStelle] = [:]
        for (nummer, stueck) in (reihe.zeilen.first ?? []).enumerated() {
            stellen[stueck.id] = DateiStelle(dateiname: bildName(nummer), vonMs: 0, bisMs: stueck.bisMs - stueck.vonMs)
        }
        return FilmSeite.drehFilm(reihe, stellen: stellen)
    }

    // MARK: - Die Seiten

    private static var iPhone: [AufnahmeGeraet] { [KatalogFP.einIPhone(nimmtAuf: false)] }

    @MainActor
    private static func bereit(schirm: DrehBildschirm? = nil) -> FilmSeitenAnsicht {
        seite(DrehSollBeispiel.bereit(geraete: iPhone), schirm: schirm)
    }

    @MainActor
    private static func aufnahme(schirm: DrehBildschirm? = nil) -> FilmSeitenAnsicht {
        seite(DrehSollBeispiel.aufnahme(geraete: [KatalogFP.einIPhone(nimmtAuf: true)]), schirm: schirm)
    }

    /// Ohne Plan ist der Maßstab der des Soll-Bildes: fünf Sekunden sind 82 Punkte breit.
    @MainActor
    private static func ohnePlan(schirm: DrehBildschirm? = nil) -> FilmSeitenAnsicht {
        seite(DrehSollBeispiel.ohnePlan(geraete: iPhone), mitPlan: false, massstab: SchnittMassstab(punkteJeSekunde: 82.0 / 5.0),
              schirm: schirm)
    }

    @MainActor
    private static func seite(_ eingabe: FilmSeitenEingabe, mitPlan: Bool = true, massstab: SchnittMassstab = DrehSollBeispiel.massstab,
                              takesOffen: Bool = false, kameraBlattOffen: Bool = false,
                              schirm: DrehBildschirm? = nil) -> FilmSeitenAnsicht {
        let stand = FilmSeite.bauen(eingabe)
        return FilmSeitenAnsicht(
            stand: stand, mitPlan: mitPlan, kamera: AnyView(AufnahmeBildPlatzhalter()),
            film: AnyView(AufnahmeBildPlatzhalter()), stichworte: mitPlan ? [] : DrehSollBeispiel.stichworte,
            takes: mitPlan ? DrehSollBeispiel.takes : [], takeBilder: mitPlan ? takeBilder : [:],
            laufMs: { DrehSollBeispiel.aufnahmeMs },
            kameraBlatt: KatalogFP.kameraBlatt(), bildHilfen: [.gitter], massstab: massstab,
            bildFilm: mitPlan ? nil : stueckFilm(stand.reihe), bilder: beispielBilder,
            aktionen: FilmSeitenAktionen(wenden: {}), takesOffenVorgabe: takesOffen,
            kameraBlattVorgabe: kameraBlattOffen ? .belichtung : nil, bildschirmVorgabe: schirm)
    }

    @MainActor
    private static func eintrag<Seite: View>(
        _ name: String,
        zustand: String,
        @ViewBuilder baue: @escaping @MainActor () -> Seite
    ) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: "Dreh-Seite (Soll)", zustand: zustand, modus: .dunkel) {
            AnyView(baue().environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
        }
    }
}
