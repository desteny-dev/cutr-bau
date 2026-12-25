import Foundation

// Auftrag SC2: Was die Schnitt-Seite zum Öffnen braucht, als ein Stand (`SchnittStand`): der Plan, das Video, die Drehs mit
// ihren Ereignissen, das Schnitt-Dokument und das, was auf diesem iPhone liegt (Clips, Transkripte, Namen der Dateien). Die App
// reicht nur ihre Daten und den Ordner der Ablage herein; was daraus wird, regelt der Kern. Ohne Ordner (Bilder, Katalog)
// bleiben Clips und Dateien leer.

public enum SchnittLader {
    /// Die Sprache, mit der die Ablage Transkripte liest, deren Aufnahme nicht zu Ende kam.
    public static let ablageSprache = "de"

    /// Der Stand zum Schneiden eines Videos.
    /// - Parameter drehs: die Drehs dieses Videos (mit Ereignissen).
    /// - Parameter ordner: der Ordner der Aufnahme-Ablage auf diesem iPhone; nil = nichts auf dem Gerät.
    public static func stand(
        plan: Plan, video: Video, drehs: [DrehMitEreignissen], dokument: SchnittDokument?, geraete: [Geraet] = [],
        tempo: Int? = nil, vorgabeModus: DrehTextModus = .ablesen, vorgabeStilleAn: Bool = true, ordner: URL? = nil
    ) -> SchnittStand {
        var clips: [Clip] = []
        var transkripte: [Transkript] = []
        var dateien: Set<String> = []
        if let ordner, let ablage = try? AufnahmeAblage(ordner: ordner) {
            for dreh in drehs {
                if let gelesen = try? ablage.laden(dreh: dreh.dreh.id, sprache: ablageSprache) {
                    clips.append(contentsOf: gelesen.clips)
                    transkripte.append(contentsOf: gelesen.transkripte)
                }
            }
            let namen = (try? FileManager.default.contentsOfDirectory(atPath: ablage.filmOrdner.path)) ?? []
            dateien = Set(namen)
        }
        let aktuell = dokument.flatMap { $0.geloeschtAm == nil ? $0 : nil }
        return SchnittStand(
            plan: plan, video: video, drehs: drehs, clips: clips, geraete: geraete, dokument: aktuell,
            transkripte: transkripte, vorhandeneDateien: dateien, vorgabeModus: vorgabeModus,
            vorgabeStilleAn: vorgabeStilleAn, tempo: tempo)
    }

    /// Auftrag AS: Fehlen Stücke im Film, eine Zeile fürs Protokoll, die zeigt, warum: je Dreh das Gerät der Regie und die
    /// Clip-Einträge (Name, Gerät, Datei da?). nil, wenn nichts fehlt. Kennungen nur mit den ersten 8 Zeichen.
    public static func befund(_ stand: SchnittStand, film: Film) -> String? {
        let fehlende = film.fehlende.count
        guard fehlende > 0 else { return nil }
        func kurz(_ k: Kennung) -> String { String(k.text.prefix(8)) }
        var teile: [String] = []
        for dreh in stand.drehs {
            let zeit = DrehZeit(dreh: dreh, clips: stand.clips)
            let eigene = stand.clips.filter { $0.drehId == dreh.dreh.id }
            let liste = eigene.map { clip in
                let da = stand.vorhandeneDateien.contains(clip.dateiname) ? "da" : "Datei fehlt"
                return "\(clip.dateiname) (Gerät \(kurz(clip.geraetId)), \(da))"
            }
            let clips = liste.isEmpty ? "keine Clip-Einträge" : liste.joined(separator: ", ")
            teile.append("Dreh \(kurz(dreh.dreh.id)) Regie \(kurz(zeit.regieId)): \(clips)")
        }
        let drehs = teile.isEmpty ? "keine Drehs" : teile.joined(separator: " · ")
        return "\(fehlende) von \(film.stuecke.count) Stücken ohne Bild · \(stand.vorhandeneDateien.count) Dateien · " + drehs
    }

    /// Der Ordner mit den Filmen der Ablage, aus dem der Spieler liest; nil = nichts abzuspielen.
    public static func filmOrdner(_ ordner: URL?) -> URL? {
        guard let ordner, let ablage = try? AufnahmeAblage(ordner: ordner) else { return nil }
        return ablage.filmOrdner
    }
}
