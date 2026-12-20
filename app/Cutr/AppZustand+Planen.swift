import Foundation
import DrehKern

// Auftrag E01: Zugriff der Seite „Plan erstellen“ auf echte Daten. Jede Regel steht im Kern (`PlanErstellen`, `KIVerbindung`);
// hier wird nur zusammengesteckt, was die App weiß: die Aufträge des Abgleichs, der Plan im Video, die Liste der verbundenen Clients.
// Im Beispiel-Modus (Bilder, Tests, Vorführung) gibt es keinen Abgleich: Dort legt „Planen lassen“ den Auftrag nur in den Daten an.

extension AppZustand {
    /// Ob eine KI verbunden ist. Im Beispiel-Modus nein; auf dem iPhone sagt es die Liste der verbundenen Clients.
    var kiVerbindung: KIVerbindung {
        anmeldung?.kiVerbindung ?? .keine
    }

    /// Wo „Plan erstellen“ bei diesem Video steht (Kern: `PlanErstellen.stand`).
    func planErstellenStand(videoId: Kennung) -> PlanErstellenStand {
        let auftrag = PlanErstellen.juengsterAuftrag(videoId: videoId, in: daten.auftraege)
        let plan = daten.plaene.first { $0.videoId == videoId && $0.geloeschtAm == nil }
        return PlanErstellen.stand(
            verbindung: kiVerbindung, auftrag: auftrag, planVorhanden: PlanErstellen.hatPlan(plan),
            fehler: anmeldung?.planFehler[videoId])
    }

    /// Die Sprech-Art, die die Seite zuerst zeigt: die am Video, sonst die Vorgabe des Nutzers.
    func planModus(videoId: Kennung) -> DrehTextModus {
        PlanErstellen.anfangsModus(
            video: daten.videos.first { $0.id == videoId }, vorgabe: daten.nutzer?.drehText ?? .ablesen)
    }

    /// „Planen lassen“: die Sprech-Art am Video festhalten und den Auftrag an Claude anlegen.
    func planenLassen(videoId: Kennung, modus: DrehTextModus) async {
        if let anmeldung {
            await anmeldung.planenLassen(videoId: videoId, modus: modus)
            return
        }
        var neu = daten
        if let stelle = neu.videos.firstIndex(where: { $0.id == videoId }) {
            neu.videos[stelle].drehText = modus
        }
        neu.auftraege.append(
            AuftragStand(version: 1, auftrag: PlanErstellen.auftrag(videoId: videoId, modus: modus, jetzt: jetzt)))
        uebernehmen(neu)
    }
}
