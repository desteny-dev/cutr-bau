import SwiftUI
import DrehKern

/// Katalog-Einträge der Video-Seite (Auftrag D6, Punkt 7; Fassung 1 ist gelöscht): geplant (quer und hoch), im Schnitt und online.
/// Die Beispiel-Daten bringen erfundene Zahlen mit (`mitBeispielZahlen`); „online_leer“ zeigt dasselbe Video ohne Zahlen: dort steht
/// überall „–“. Der erste Eintrag zeigt die Seite so, wie man sie normal sieht. D10: die Seiten dahinter (Plan, Plan erstellen in
/// drei Ständen; die Schnitt-Seite steht seit D11 in `KatalogD11`) und die Video-Seite ohne Plan (Eingang „Plan erstellen“).
enum KatalogVideoSeite {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("video_seite_geplant", seite: "Video-Seite", zustand: "geplant, Video im Querformat: groß „Drehen“; Bild breit, nichts abgehakt außer Geplant; D12: Plan nur Gliederung (ohne Text), jeder Punkt mit Ring, Bild parallel zur Karte gerundet", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.video(geplantesVideo(quer: true))])
            },
            eintrag("video_seite_plan_teils", seite: "Video-Seite", zustand: "im Dreh: Plan als Liste (nur Gliederung und Thema, Pfeil öffnet den Plan), gedreht ✓, als Nächstes gerahmt, offen; WG: groß „Drehen“, darunter „Schneiden“", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.video(teilsGedrehtesVideo())])
            },
            eintrag("video_seite_geplant_hoch", seite: "Video-Seite", zustand: "geplant, Short im Hochformat: Bild schmal neben dem Titel", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.video(geplantesVideo(quer: false))])
            },
            eintrag("video_seite_online", seite: "Video-Seite", zustand: "online: groß „Ansehen“, darunter Drehen, Schneiden, Plan; Aufrufe, Likes, Kommentare, Geteilt, Hook-Kurve", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.video(videoKennung(.zahlen))])
            },
            eintrag("video_seite_gedreht", seite: "Video-Seite", zustand: "WG: im Schnitt: groß „Schneiden“ (öffnet die Film-Seite im Schnitt), darunter Drehen und Plan; Takes, Gewählt, Termin, Format – keine Übergabe", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.video(videoKennung(.material))])
            },
            eintrag("video_seite_online_leer", seite: "Video-Seite", zustand: "online ohne Zahlen: überall „–“", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.video(videoKennung(.zahlen))]).environment(ohneZahlen())
            },
            eintrag("video_seite_online_hell", seite: "Video-Seite", zustand: "online, hell", modus: .hell) {
                Geruest(ort: .videos, pfad: [.video(videoKennung(.zahlen))])
            },
            eintrag("video_seite_ohne_plan", seite: "Video-Seite", zustand: "geplant ohne Plan: WG: groß „Planen“ (öffnet „Plan erstellen“), darunter Drehen", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.video(geplantesVideo(quer: true))]).environment(ohnePlan(geplantesVideo(quer: true)))
            },
            eintrag("plan_seite", seite: "Plan", zustand: "PE: großer Plan zum Anfassen: Kapitel als Kopfzeilen, jedes Stück eine Zeile mit Text, Angaben-Symbolen und Griff; gedreht ✓; unten die leere Zeile zum Weiterschreiben", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.video(teilsGedrehtesVideo()), .plan(teilsGedrehtesVideo())])
            },
            eintrag("plan_seite_hell", seite: "Plan", zustand: "großer Plan, hell", modus: .hell) {
                Geruest(ort: .videos, pfad: [.video(teilsGedrehtesVideo()), .plan(teilsGedrehtesVideo())])
            },
            eintrag("plan_seite_leer", seite: "Plan", zustand: "PE: noch kein Plan: nur die leere Zeile zum Schreiben, unten „Claude planen lassen“", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.video(geplantesVideo(quer: true)), .plan(geplantesVideo(quer: true))])
                    .environment(ohnePlan(geplantesVideo(quer: true)))
            },
            eintrag("plan_seite_drei_zeilen", seite: "Plan", zustand: "PE: drei geschriebene Zeilen sind ein vollständiger Plan: drei Stücke ohne Kapitel, darunter die leere Zeile", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.video(geplantesVideo(quer: true)), .plan(geplantesVideo(quer: true))])
                    .environment(dreiZeilen(geplantesVideo(quer: true)))
            },
            eintrag("plan_seite_stueck_offen", seite: "Plan", zustand: "PE: ein Stück aufgeklappt: Art, Kamera, Dauer, Ort und die Symbole zum Verschieben, Zusammenlegen, neuen Kapitel und Löschen", modus: .dunkel) {
                NavigationStack {
                    PlanSeiteAnsicht(videoId: teilsGedrehtesVideo(), offen: erstesStueck(teilsGedrehtesVideo()))
                }
            },
            eintrag("plan_vorschlag", seite: "Plan erstellen", zustand: "PE: Vorschlag von Claude lesbar wie ein Plan: neu (+), geändert (•), weg (durchgestrichen); Annehmen und Verwerfen", modus: .dunkel) {
                NavigationStack { PlanErstellenSeite(videoId: teilsGedrehtesVideo()) }
                    .environment(mitVorschlag(teilsGedrehtesVideo()))
            },
            eintrag("plan_erstellen", seite: "Plan erstellen", zustand: "keine KI verbunden: was fehlt, Sprech-Art, „Claude verbinden“", modus: .dunkel) {
                NavigationStack { PlanErstellenSeite(videoId: geplantesVideo(quer: true), stand: .keineKI) }
            },
            eintrag("plan_erstellen_bereit", seite: "Plan erstellen", zustand: "Claude verbunden: Sprech-Art wählen, „Planen lassen“", modus: .dunkel) {
                NavigationStack { PlanErstellenSeite(videoId: geplantesVideo(quer: true), stand: .bereit(.claude)) }
            },
            eintrag("plan_wartet_auf_claude", seite: "Plan erstellen", zustand: "„Wartet auf Claude“: Thema, Satz zum Sagen, „Satz kopieren“, „Abbrechen“", modus: .dunkel) {
                NavigationStack {
                    PlanErstellenSeite(
                        videoId: geplantesVideo(quer: true), stand: .plant(.claude),
                        auftrag: planAuftrag(status: .offen, antwort: nil))
                }
            },
            eintrag("plan_claude_antwort", seite: "Plan erstellen", zustand: "Claude hat geantwortet, aber keinen Plan geschrieben: seine Antwort, Thema, „Noch einmal planen lassen“", modus: .dunkel) {
                NavigationStack {
                    PlanErstellenSeite(
                        videoId: geplantesVideo(quer: true), stand: .keinPlanGeschrieben(.claude),
                        auftrag: planAuftrag(
                            status: .erledigt,
                            antwort: "Ich habe keinen Plan geschrieben, weil „Worum geht’s?“ zu allgemein ist. Sag mir, was in dem Video passieren soll."))
                }
            },
        ]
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

    /// Ein Plan-Auftrag mit erfundenem Thema für die Bilder von „Plan erstellen“ (G2, A11).
    @MainActor
    private static func planAuftrag(status: ClaudeAuftragStatus, antwort: String?) -> ClaudeAuftrag {
        var auftrag = PlanErstellen.auftrag(
            videoId: Kennung(), modus: .frei, thema: "Wie eine Glocke gegossen wird", jetzt: BeispielDaten.jetzt)
        auftrag.status = status
        auftrag.antwortText = antwort
        return auftrag
    }

    /// Ein Video, das wirklich nur geplant ist (Bild „geplant“, keine Datei, nichts gedreht), im Quer- oder Hochformat.
    @MainActor
    private static func geplantesVideo(quer: Bool) -> Kennung {
        let zustand = AppZustand.beispiel()
        let treffer = zustand.videos.first {
            zustand.bildStand(von: $0) == .geplant
                && VideoSeiteInhalt.kartenArt(stand: zustand.stand(von: $0)) == .plan
                && ($0.art.bildformat.seitenverhaeltnis > 1) == quer
        }
        return (treffer ?? zustand.videos.first)?.id ?? Kennung()
    }

    /// Ein Video mit Plan, von dem schon Szenen gedreht sind (D9: der Plan zeigt gedreht · als Nächstes · offen);
    /// gibt es keins, das geplante Video im Querformat.
    @MainActor
    static func teilsGedrehtesVideo() -> Kennung {
        let zustand = AppZustand.beispiel()
        let treffer = zustand.videos.first { video in
            guard let timeline = zustand.videoSeiteInhalt(von: video).timeline else { return false }
            return timeline.zaehlung.gedreht > 0 && timeline.naechste != nil
        }
        return treffer?.id ?? geplantesVideo(quer: true)
    }

    /// Das erste Video der Beispiel-Daten, dessen Karte diese Art ist (Regel im Kern: `VideoSeiteInhalt.kartenArt`);
    /// gibt es keins, das erste Video.
    @MainActor
    private static func videoKennung(_ art: VideoKartenArt) -> Kennung {
        let zustand = AppZustand.beispiel()
        let treffer = zustand.videos.first { VideoSeiteInhalt.kartenArt(stand: zustand.stand(von: $0)) == art }
        return (treffer ?? zustand.videos.first)?.id ?? Kennung()
    }

    /// Die Beispiel-Daten ohne den Plan dieses Videos: so sieht ein Video aus, das noch keinen Plan hat.
    @MainActor
    private static func ohnePlan(_ videoId: Kennung) -> AppZustand {
        var daten = BeispielDaten.laden(bundle: .main)
        daten.plaene.removeAll { $0.videoId == videoId }
        return AppZustand(daten: daten, festesJetzt: BeispielDaten.jetzt, mitBeispielZahlen: true)
    }

    /// PE: Das Video mit einem Plan aus drei geschriebenen Zeilen („Die Lampe“), geschrieben über dieselbe Regel wie in der App.
    @MainActor
    private static func dreiZeilen(_ videoId: Kennung) -> AppZustand {
        var daten = BeispielDaten.laden(bundle: .main)
        daten.plaene.removeAll { $0.videoId == videoId }
        let text = "Heute baue ich eine Lampe aus einem alten Glas.\nZuerst bohre ich das Loch für das Kabel.\nZum Schluss leuchtet sie."
        let schritte = PlanEditor.einfuegen(text, an: .ende, plan: nil, video: videoId).schritte
        if let plan = PlanEditor.angewandt(schritte, auf: nil) {
            daten.plaene.append(plan)
        }
        return AppZustand(daten: daten, festesJetzt: BeispielDaten.jetzt, mitBeispielZahlen: true)
    }

    /// PE: Das erste Stück im Plan dieses Videos (für das Bild mit aufgeklapptem Stück).
    @MainActor
    private static func erstesStueck(_ videoId: Kennung) -> Kennung? {
        AppZustand.beispiel().planZumBearbeiten(videoId: videoId)?.alleTeile.first?.id
    }

    /// PE: Ein erledigter Auftrag von Claude mit einem Vorschlag, der ein Stück ändert, eins entfernt und eins anhängt.
    @MainActor
    private static func mitVorschlag(_ videoId: Kennung) -> AppZustand {
        var daten = BeispielDaten.laden(bundle: .main)
        daten.auftraege.removeAll { $0.auftrag.videoId == videoId }
        if var vorschlag = daten.plaene.first(where: { $0.videoId == videoId && $0.geloeschtAm == nil }),
           let kapitel = vorschlag.abschnitte.indices.first(where: { vorschlag.abschnitte[$0].teile.count > 1 }) {
            vorschlag.abschnitte[kapitel].teile[0].text = ["Erst zeige ich das fertige Stück, dann wie es entsteht."]
            vorschlag.abschnitte[kapitel].teile.remove(at: 1)
            vorschlag.abschnitte[vorschlag.abschnitte.count - 1].teile.append(
                Teil(titel: "Schluss", art: .sprechen, text: ["Schreib mir, was ich als Nächstes bauen soll."]))
            var auftrag = PlanErstellen.auftrag(
                videoId: videoId, modus: .frei, thema: "Wie eine Glocke gegossen wird", jetzt: BeispielDaten.jetzt)
            auftrag.status = .erledigt
            auftrag.vorschlag = vorschlag
            daten.auftraege.append(AuftragStand(version: 1, auftrag: auftrag))
        }
        return AppZustand(daten: daten, festesJetzt: BeispielDaten.jetzt, mitBeispielZahlen: true)
    }

    /// Die Beispiel-Daten ohne erfundene Zahlen und ohne Aufrufe: so sieht ein Video aus, zu dem es noch keine Zahlen gibt.
    @MainActor
    private static func ohneZahlen() -> AppZustand {
        var daten = BeispielDaten.laden(bundle: .main)
        daten.videoAufrufe = [:]
        return AppZustand(daten: daten, festesJetzt: BeispielDaten.jetzt, mitBeispielZahlen: false)
    }
}
