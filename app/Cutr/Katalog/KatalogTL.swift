import SwiftUI
import DrehKern

/// Auftrag TL: die Timeline allein, in jedem Zustand. Der Name sagt, zu welchem Soll-Bild ein Eintrag gehört (`tl_soll_1_…` neben
/// `soll_1`). Die Reihen sind erfunden (Kern `TimelineBeispiel`); der App-Test misst mit denselben. Auf ganzen Seiten steht sie in
/// den Einträgen `film_…` und `soll_…`; der Streifen im Schnitt steht in `schnitt_soll_…`.
enum KatalogTL {
    private static let dreh = "Timeline im Dreh"

    /// Die Höhen der Soll-Bilder.
    private static let hoeheBereit: CGFloat = 146
    private static let hoeheFlach: CGFloat = 73
    private static let hoeheOhnePlan: CGFloat = 116

    @MainActor
    static var eintraege: [KatalogEintrag] { mitPlan + ohnePlan }

    @MainActor
    private static var mitPlan: [KatalogEintrag] {
        [
            eintrag("tl_soll_1_bereit", seite: dreh, zustand: "wie soll_1: Lineal, drei Reihen in Farbe, Striche um 2.1 b, Zeiger mit 0:37") {
                DrehTimeline(reihe: TimelineBeispiel.soll.reihe(), massstab: SchnittMassstab(), aktionen: FilmSeitenAktionen())
                    .frame(height: hoeheBereit)
            },
            eintrag("tl_soll_2_aufnahme", seite: dreh, zustand: "wie soll_2: flach während der Aufnahme, Zeiger bei 0:41, keine Griffe") {
                DrehTimeline(reihe: TimelineBeispiel.soll.reihe(zeigerMs: 41_000), massstab: SchnittMassstab(), zurueck: true,
                             aktionen: FilmSeitenAktionen())
                    .frame(height: hoeheFlach)
            },
            eintrag("tl_soll_1_spanne_gross", seite: dreh, zustand: "Szene 2.1 und 2.2 gewählt: die Striche stehen um beide") {
                DrehTimeline(reihe: grosseSpanne().reihe(), massstab: SchnittMassstab(), aktionen: FilmSeitenAktionen())
                    .frame(height: hoeheBereit)
            },
            eintrag("tl_soll_1_ganzer_film", seite: dreh, zustand: "40 Abschnitte, ganz herausgezoomt: der ganze Film zwischen den Rändern") {
                DrehTimeline(reihe: TimelineBeispiel.vierzig.reihe(), massstab: SchnittMassstab(punkteJeSekunde: 0.1),
                             aktionen: FilmSeitenAktionen())
                    .frame(height: hoeheBereit)
            },
            eintrag("tl_soll_1_ganz_nah", seite: dreh, zustand: "40 Abschnitte, herangezoomt bis auf einzelne Sätze: feines Lineal, 2.1 a groß") {
                DrehTimeline(reihe: TimelineBeispiel.vierzig.reihe(), massstab: SchnittMassstab(), aktionen: FilmSeitenAktionen(),
                             nahVorgabe: 30)
                    .frame(height: hoeheBereit)
            },
        ]
    }

    @MainActor
    private static var ohnePlan: [KatalogEintrag] {
        [
            eintrag("tl_soll_3_ohne_plan", seite: dreh, zustand: "wie soll_3: drei Stücke, Zeiger bei 0:17, dahinter das nächste leere Stück") {
                DrehTimeline(reihe: TimelineBeispiel.ohnePlan(), massstab: SchnittMassstab(), ziehbar: true,
                             aktionen: FilmSeitenAktionen())
                    .frame(height: hoeheOhnePlan)
            },
            eintrag("tl_soll_3_stueck_gewaehlt", seite: dreh, zustand: "ohne Plan: das zweite Stück ist gewählt") {
                DrehTimeline(reihe: TimelineBeispiel.ohnePlan(gewaehlt: 1), massstab: SchnittMassstab(), ziehbar: true,
                             aktionen: FilmSeitenAktionen())
                    .frame(height: hoeheOhnePlan)
            },
            eintrag("tl_soll_3_stueck_gezogen", seite: dreh, zustand: "ohne Plan: das zweite Stück wird gerade gezogen") {
                gezogen()
                    .frame(height: hoeheOhnePlan)
            },
        ]
    }

    // MARK: Zustände

    /// Wie nach einem Tipp auf Szene 2.1 und einem auf 2.2.
    private static func grosseSpanne() -> TimelineBeispiel {
        var beispiel = TimelineBeispiel.soll
        let szenen = beispiel.reihe().zeilen[1]
        for szene in szenen where szene.kurz == "2.1" || szene.kurz == "2.2" { beispiel.spanne?.antippen(szene.id) }
        return beispiel
    }

    @MainActor
    private static func gezogen() -> DrehTimeline {
        let reihe = TimelineBeispiel.ohnePlan()
        return DrehTimeline(reihe: reihe, massstab: SchnittMassstab(), ziehbar: true, aktionen: FilmSeitenAktionen(),
                            zugVorgabe: StueckZug(id: reihe.zeilen[0][1].id, um: 60))
    }

    /// Die Timeline läuft über die ganze Breite, sonst ist die Seite leer.
    @MainActor
    private static func eintrag<Inhalt: View>(
        _ name: String, seite: String, zustand: String, @ViewBuilder baue: @escaping @MainActor () -> Inhalt
    ) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: seite, zustand: zustand, modus: .dunkel) {
            AnyView(
                baue()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Farbe.hintergrund.wert)
                    .environment(AppZustand.beispiel())
                    .environment(\.ohneBewegung, true))
        }
    }
}
