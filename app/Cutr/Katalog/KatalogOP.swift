import SwiftUI
import DrehKern

/// Katalog-Einträge zu Auftrag OP (Einfach losfilmen): die Seite eines losgefilmten Videos (Titel aus Tag und Uhrzeit, darunter der
/// Vorschlag aus dem Gesprochenen; der Plan sind die Stücke) und ein Video mit Plan, in das man ein Stück dazufilmen kann.
/// „Losfilmen“ selbst steht in den Blättern „Neues Video“ (`KatalogAnlegen`: `dreh_neues_video`, `video_anlegen`).
/// Alle Daten sind erfunden; Plan und Namen kommen aus dem Kern (`Losfilmen`).
enum KatalogOP {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            KatalogEintrag(name: "op_video_losgefilmt", seite: "Video-Seite", zustand: "losgefilmt: Titel aus Tag und Uhrzeit, darunter der Vorschlag aus dem Gesprochenen; der Plan sind die Stücke", modus: .dunkel) {
                let (zustand, videoId) = losgefilmt()
                return AnyView(Geruest(ort: .videos, pfad: [.video(videoId)])
                    .environment(zustand).environment(\.ohneBewegung, true))
            },
            KatalogEintrag(name: "op_video_losgefilmt_hell", seite: "Video-Seite", zustand: "losgefilmt, hell", modus: .hell) {
                let (zustand, videoId) = losgefilmt()
                return AnyView(Geruest(ort: .videos, pfad: [.video(videoId)])
                    .environment(zustand).environment(\.ohneBewegung, true))
            },
            KatalogEintrag(name: "op_video_dazufilmen", seite: "Video-Seite", zustand: "Video mit Plan: unter „Drehen“ der Knopf „Stück dazufilmen“", modus: .dunkel) {
                AnyView(Geruest(ort: .videos, pfad: [.video(KatalogVideoSeite.teilsGedrehtesVideo())])
                    .environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
            },
        ]
    }

    // MARK: - Beispiel (erfunden)

    /// Die Beispiel-Daten mit einem losgefilmten Video: zwei Stücke, das zweite schon aus dem Gehörten benannt.
    @MainActor
    private static func losgefilmt() -> (AppZustand, Kennung) {
        var daten = BeispielDaten.laden(bundle: .main)
        let kanalId = daten.kanaele.first?.id ?? Kennung()
        let video = Video(
            id: Kennung(text: "0b7e3c11-5a2f-4d8e-9c41-7f20a6d3e901") ?? Kennung(), kanalId: kanalId,
            titel: Losfilmen.titel(jetzt: BeispielDaten.jetzt), angelegtAm: BeispielDaten.jetzt)
        let erstes = Losfilmen.neuesStueck(plan: nil, video: video)
        let zweites = Losfilmen.neuesStueck(
            plan: erstes.plan, video: video, id: Kennung(text: "0b7e3c11-5a2f-4d8e-9c41-7f20a6d3e902") ?? Kennung())
        let benannt = Losfilmen.umbenennen(plan: zweites.plan, teil: zweites.teil.id, titel: "Hier ist der Schalter")
        daten.videos.append(video)
        daten.plaene.append(benannt?.plan ?? zweites.plan)
        return (AppZustand(daten: daten, festesJetzt: BeispielDaten.jetzt, mitBeispielZahlen: true), video.id)
    }
}
