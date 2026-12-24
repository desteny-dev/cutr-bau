import SwiftUI
import DrehKern

/// Katalog-Einträge zu Auftrag KE: das Kamera-Blatt auf der Dreh-Seite. Die Bilder zeichnen dieselbe Ansicht wie die App
/// (`DrehSeitenAnsicht` mit `KameraBlatt`); die Kamera ist erfunden (`KameraBeispiel.dreiHinten`: drei Linsen hinten), gerechnet
/// wird nach der Regel des Kerns (`KameraBedienung.nachgebaut`).
enum KatalogKE {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("kamera_blatt_standard", zustand: "Kamera-Blatt offen, alles automatisch (4K · 25), Gruppe Bild: Auflösung, Bilder/s als Stufen, Codec, Farbe, Stabilisierung; das Kamerabild bleibt darüber sichtbar") {
                ansicht(start: nil, gruppe: .bild)
            },
            eintrag("kamera_blatt_von_hand", zustand: "Kamera-Blatt, Gruppe Belichtung von Hand: Regler für Verschluss und ISO in den Grenzen des Formats") {
                ansicht(start: vonHand, gruppe: .belichtung)
            },
            eintrag("kamera_blatt_angepasst", zustand: "Kamera-Blatt nach der Wahl Tele, 4K, 120: Tele kann keine 120, die nächste mögliche Bildrate ist gewählt und der Hinweis in Orange zeigt sie") {
                ansicht(start: teleSchnell, gruppe: .bild)
            },
            eintrag("kamera_blatt_aufnahme", zustand: "Kamera-Blatt während der Aufnahme: Auflösung, Bilder/s, Codec, Farbe und Stabilisierung tragen ein Schloss; roter Punkt im Kopf") {
                ansicht(start: nil, gruppe: .bild, laeuft: true)
            },
            eintrag("kamera_blatt_aufnahme_belichtung", zustand: "Kamera-Blatt während der Aufnahme, Gruppe Belichtung: Auto, Fest, Hand und die Korrektur bleiben änderbar") {
                ansicht(start: nil, gruppe: .belichtung, laeuft: true)
            },
        ]
    }

    // MARK: - Beispiel (erfunden)

    private static var faehig: KameraFaehigkeiten { KameraBeispiel.dreiHinten }

    private static var vonHand: KameraEinstellung {
        var e = KameraRegel.standard(faehig).einstellung
        e.belichtung = .hand
        e.weiss = .hand
        e.fokus = .hand
        return e
    }

    private static var teleSchnell: KameraEinstellung {
        var e = KameraRegel.standard(faehig).einstellung
        e.linse = .tele
        e.bildrate = 120
        return e
    }

    private static var video: Video {
        Video(kanalId: Kennung(text: "e7a0b1c2-0000-4000-8000-000000000911") ?? Kennung(), titel: "Ein Tag in der Glockengießerei",
              angelegtAm: BeispielDaten.jetzt)
    }

    private static var ersatz: Plan { OhnePlanDrehen.ersatz(video: video) }
    private static var teilId: Kennung { ersatz.abschnitte.first?.teile.first?.id ?? Kennung() }

    private static func stand(laeuft: Bool) -> DrehSeitenStand {
        if laeuft {
            return DrehSeitenStand(
                phase: .aufnahme, teilId: teilId, teilNummer: 1, satz: 0, takeNummer: 1,
                zeitText: DauerText.uhr(ms: 7_000), textModus: .frei)
        }
        return DrehSeitenStand(phase: .bereit, teilId: teilId, teilNummer: 1, satz: 0, takeNummer: 1, textModus: .frei)
    }

    // MARK: - Hilfe

    @MainActor
    private static func ansicht(start: KameraEinstellung?, gruppe: KameraGruppe, laeuft: Bool = false) -> DrehSeitenAnsicht {
        let bedienung = KameraBedienung.nachgebaut(faehig, start: start, laeuft: { laeuft })
        var eingabe = DrehSeitenEingabe(stand: stand(laeuft: laeuft), plan: ersatz, takes: [:], kameraSeite: .hinten,
                                        freiZeile: OhnePlanDrehen.zeile(videoTitel: video.titel))
        eingabe.kameraBlatt = KameraBlattStand(bedienung: bedienung, aufnahmeLaeuft: laeuft)
        return DrehSeitenAnsicht(eingabe: eingabe, bild: AnyView(AufnahmeBildPlatzhalter()), aktionen: DrehSeitenAktionen(),
                                 blattGruppe: gruppe)
    }

    @MainActor
    private static func eintrag<Seite: View>(
        _ name: String,
        zustand: String,
        @ViewBuilder baue: @escaping @MainActor () -> Seite
    ) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: "Dreh-Seite: Kamera-Blatt", zustand: zustand, modus: .dunkel) {
            AnyView(baue().environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
        }
    }
}
