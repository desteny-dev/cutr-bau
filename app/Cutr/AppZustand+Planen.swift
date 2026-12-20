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

    /// Der jüngste Auftrag „Plan erstellen“ dieses Videos (G2, A11): daraus zeigt die Seite Thema und Antwort von Claude.
    func planAuftrag(videoId: Kennung) -> ClaudeAuftrag? {
        PlanErstellen.juengsterAuftrag(videoId: videoId, in: daten.auftraege)
    }

    /// „Planen lassen“: die Sprech-Art am Video festhalten und den Auftrag an Claude anlegen. `thema` ist die Antwort auf
    /// „Worum geht's?“ (G2, A11); es steht in den Angaben des Auftrags.
    func planenLassen(videoId: Kennung, modus: DrehTextModus, thema: String? = nil) async {
        if let anmeldung {
            await anmeldung.planenLassen(videoId: videoId, modus: modus, thema: thema)
            return
        }
        var neu = daten
        if let stelle = neu.videos.firstIndex(where: { $0.id == videoId }) {
            neu.videos[stelle].drehText = modus
        }
        neu.auftraege.append(
            AuftragStand(
                version: 1, auftrag: PlanErstellen.auftrag(videoId: videoId, modus: modus, thema: thema, jetzt: jetzt)))
        uebernehmen(neu)
    }

    /// „Abbrechen“ beim wartenden Auftrag (G2, A11): der Auftrag gilt als von Hand erledigt, Claude holt ihn nicht mehr ab.
    func planAbbrechen(videoId: Kennung) async {
        guard let offen = planAuftrag(videoId: videoId), offen.status == .offen else { return }
        if let anmeldung {
            await anmeldung.planAbbrechen(videoId: videoId, auftragId: offen.id)
            return
        }
        var neu = daten
        if let stelle = neu.auftraege.firstIndex(where: { $0.auftrag.id == offen.id }) {
            neu.auftraege[stelle].auftrag.status = .vonHand
        }
        uebernehmen(neu)
    }
}
