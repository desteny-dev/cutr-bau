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

    // MARK: Plan zum Anfassen (Auftrag PE)

    /// Der Plan eines Videos (auch ein leerer); nil, wenn es noch keinen gibt.
    func planZumBearbeiten(videoId: Kennung) -> Plan? {
        daten.plaene.first { $0.videoId == videoId && $0.geloeschtAm == nil }
    }

    /// Die Stücke, an denen schon Aufnahmen hängen: Löschen und Zusammenlegen fragen dort vorher.
    func planAufnahmen(videoId: Kennung) -> Set<Kennung> {
        PlanTafel.mitAufnahmen(daten.drehs.filter { $0.dreh.videoId == videoId })
    }

    /// Das Tempo (Wörter je Minute) des Kanals dieses Videos; nil = das Standard-Tempo des Kerns.
    func planTempo(videoId: Kennung) -> Int? {
        let video = daten.videos.first { $0.id == videoId }
        return daten.kanaele.first { $0.id == video?.kanalId }?.tempoWoerterProMinute
    }

    /// Was die Plan-Seite zeigt (Kern: `PlanTafel`).
    func planTafel(videoId: Kennung) -> PlanTafel {
        PlanTafel.bauen(
            plan: planZumBearbeiten(videoId: videoId), tempo: planTempo(videoId: videoId),
            mitAufnahmen: planAufnahmen(videoId: videoId), orte: daten.orte)
    }

    /// Führt eine Bearbeitung des Plans aus: jeder Schritt geht durch den Abgleich (sofort gespeichert, danach gesendet); im
    /// Beispiel-Modus wendet dieselbe Regel des Kerns ihn auf die Daten an. Der erste Schritt, der nicht geht, bricht ab.
    /// - Returns: true, wenn alle Schritte gespeichert sind.
    @discardableResult
    func planBearbeiten(_ schritte: [Schritt]) async -> Bool {
        for schritt in schritte {
            guard await fuehreAus(schritt) == .vorgemerkt else { return false }
        }
        return true
    }

    /// Claudes Vorschlag neben dem Plan: was neu, geändert oder weg wäre; nil ohne wartenden Vorschlag.
    func planVorschlag(videoId: Kennung) -> (auftrag: ClaudeAuftrag, vergleich: PlanVergleich)? {
        guard let auftrag = planAuftrag(videoId: videoId), let vorschlag = auftrag.vorschlag,
              auftrag.vorschlagEntscheidung == nil
        else { return nil }
        let vergleich = PlanVergleich.bauen(
            plan: planZumBearbeiten(videoId: videoId), vorschlag: vorschlag, mitAufnahmen: planAufnahmen(videoId: videoId))
        return (auftrag, vergleich)
    }

    /// „Annehmen“: Der Vorschlag ersetzt die Kapitel des Plans (ein Schritt im Abgleich); danach ist er normal bearbeitbar.
    func vorschlagAnnehmen(videoId: Kennung) async {
        guard let auftrag = planVorschlag(videoId: videoId)?.auftrag, let vorschlag = auftrag.vorschlag else { return }
        if let anmeldung {
            await anmeldung.vorschlagAnnehmen(videoId: videoId, auftragId: auftrag.id)
            return
        }
        let schritt = Schritt(.vorschlagUebernehmen(video: videoId, auftrag: auftrag.id, abschnitte: vorschlag.abschnitte))
        guard await fuehreAus(schritt) == .vorgemerkt else { return }
        entscheiden(auftrag.id, .uebernommen)
    }

    /// „Verwerfen“: Der Plan bleibt, wie er ist.
    func vorschlagVerwerfen(videoId: Kennung) async {
        guard let auftrag = planVorschlag(videoId: videoId)?.auftrag else { return }
        if let anmeldung {
            await anmeldung.vorschlagVerwerfen(videoId: videoId, auftragId: auftrag.id)
            return
        }
        entscheiden(auftrag.id, .verworfen)
    }

    /// Beispiel-Modus: die Entscheidung am Auftrag festhalten.
    private func entscheiden(_ auftragId: Kennung, _ entscheidung: VorschlagEntscheidung) {
        var neu = daten
        if let stelle = neu.auftraege.firstIndex(where: { $0.auftrag.id == auftragId }) {
            neu.auftraege[stelle].auftrag.vorschlagEntscheidung = entscheidung
        }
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
