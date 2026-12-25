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
    /// - Parameter dateiMs: die gemessene Länge je Datei (Auftrag AF, `AufnahmeAblage.laden(_:sprache:dateiMs:)`).
    public static func stand(
        plan: Plan, video: Video, drehs: [DrehMitEreignissen], dokument: SchnittDokument?, geraete: [Geraet] = [],
        tempo: Int? = nil, vorgabeModus: DrehTextModus = .ablesen, vorgabeStilleAn: Bool = true, ordner: URL? = nil,
        dateiMs: [String: Int] = [:]
    ) -> SchnittStand {
        var clips: [Clip] = []
        var transkripte: [Transkript] = []
        var dateien: Set<String> = []
        if let ordner, let ablage = try? AufnahmeAblage(ordner: ordner) {
            for dreh in drehs {
                if let gelesen = try? ablage.laden(dreh, sprache: ablageSprache, dateiMs: dateiMs) {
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

    /// Auftrag AF: Die Dateien dieser Drehs, die auf dem Gerät liegen: ihre Länge misst die App (AVFoundation) und gibt sie `stand`.
    public static func filmDateien(drehs: [DrehMitEreignissen], ordner: URL) -> [URL] {
        guard let ablage = try? AufnahmeAblage(ordner: ordner) else { return [] }
        var namen = Set<String>()
        for dreh in drehs {
            for clip in (try? ablage.laden(dreh, sprache: ablageSprache))?.clips ?? [] { namen.insert(clip.dateiname) }
        }
        return namen.sorted().map { ablage.filmOrdner.appendingPathComponent($0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// Auftrag AF: Warum ein Stück des Films kein Bild hat, als Satz mit Zahlen. Genau drei Gründe: Zu seiner Aufnahme gehört keine
    /// Datei, die Datei ist nicht da, oder der Take liegt außerhalb der Datei.
    static func grund(_ stueck: FilmStueck, _ stand: SchnittStand, _ rohschnitt: Rohschnitt, takes: [Take]) -> String {
        let roh = rohschnitt.stuecke.first {
            $0.teilId == stueck.teilId && $0.filmVonMs <= stueck.filmVonMs && stueck.filmVonMs < $0.filmBisMs
        }
        guard let roh, let dreh = stand.drehs.first(where: { $0.dreh.id == roh.take.drehId }),
              let take = takes.first(where: {
                  $0.teilId == roh.teilId && $0.drehId == roh.take.drehId && $0.vonMs == roh.take.vonMs && $0.bisMs == roh.take.bisMs
              }) else { return "keine Zuordnung (Take nicht in den Ereignissen)" }
        let kopf = "Take \(take.nummer) in Aufnahme \(take.clip): "
        let zeit = DrehZeit(dreh: dreh, clips: stand.clips)
        guard let clip = zeit.regieClip(nummer: take.clip) else { return kopf + "keine Zuordnung, kein Clip-Eintrag zu dieser Aufnahme" }
        guard BauPlan.dateiname(clip, vorhanden: stand.vorhandeneDateien) != nil else {
            return kopf + "Datei nicht da (\(clip.dateiname))"
        }
        let start = clip.startDrehMs ?? take.clipStartMs
        let spanne = "Take \(take.vonMs)–\(take.bisMs) ms, Datei \(clip.dateiname) \(start)–\(start + clip.dauerMs) ms"
        return kopf + (zeit.regieTeil(take: take) == nil ? "Zeit außerhalb der Datei" : "Datei passt, die gewählte Kamera hat kein Bild")
            + " (\(spanne))"
    }

    /// Auftrag AS: Fehlen Stücke im Film, eine Zeile fürs Protokoll, die zeigt, warum: je Stück der Grund (`grund`, Auftrag AF), dann
    /// je Dreh das Gerät der Regie und die Clip-Einträge (Name, Gerät, Datei da?). nil, wenn nichts fehlt. Kennungen nur mit den
    /// ersten 8 Zeichen.
    public static func befund(_ stand: SchnittStand, film: Film, rohschnitt: Rohschnitt) -> String? {
        let fehlende = film.fehlende.count
        guard fehlende > 0 else { return nil }
        let takes = TakeAbleitung.takes(stand.drehs)
        let gruende = film.stuecke.enumerated().filter { $0.element.fehlt }.map { nummer, stueck in
            "Stück \(nummer + 1): " + grund(stueck, stand, rohschnitt, takes: takes)
        }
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
        let kopf = "\(fehlende) von \(film.stuecke.count) Stücken ohne Bild · \(stand.vorhandeneDateien.count) Dateien"
        return ([kopf] + gruende + [drehs]).joined(separator: " · ")
    }

    /// Der Ordner mit den Filmen der Ablage, aus dem der Spieler liest; nil = nichts abzuspielen.
    public static func filmOrdner(_ ordner: URL?) -> URL? {
        guard let ordner, let ablage = try? AufnahmeAblage(ordner: ordner) else { return nil }
        return ablage.filmOrdner
    }
}
