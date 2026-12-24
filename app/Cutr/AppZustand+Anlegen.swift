import Foundation
import DrehKern

// Auftrag VA2: Kanal, Format und Video anlegen.
// Jede Anlage ist ein Schritt des Kerns (`Schritt`) und geht über den Abgleich (`AbgleichDienst`): sofort auf dem Gerät gespeichert,
// auch ohne Netz (er wartet dann in der Schlange), nach einem Neustart noch da. Ob die Eingabe gilt, sagt der Kern
// (`Vormerkung.ungueltig` mit seinen Sätzen); die App zeigt diese Sätze nur.
// Im Beispiel-Modus (Bilder, Tests, Vorführung) gibt es keinen Abgleich: Dort wendet dieselbe Regel des Kerns den Schritt auf die Daten an.

/// Welches Blatt zum Anlegen offen ist.
enum AnlegeBlatt: Hashable, Identifiable, Sendable {
    case kanal
    case format
    /// Ein neues Video im Format (`nil` = Einzeln). `weg`: „Direkt drehen“ oder „Erst planen“ (Auftrag E01); nil = die Seite des Videos.
    /// `termin`: der Tag, für den es angelegt wird (Auftrag PE: „Video für diesen Tag“ im Dreh-Tab); nil = ohne Termin.
    case video(formatId: Kennung?, weg: NeuesVideoWeg? = nil, termin: Kalendertag? = nil)
    /// Auftrag E09: Kanal, Format oder Video ändern (Name, Sprache, Takt, Länge, Termin …).
    case kanalAendern(Kennung)
    case formatAendern(Kennung)
    case videoAendern(Kennung)

    var id: Self { self }

    /// Auftrag PE: dasselbe Blatt mit diesem Termin (nur „Neues Video“ hat einen).
    func mitTermin(_ termin: Kalendertag?) -> AnlegeBlatt {
        guard case .video(let formatId, let weg, _) = self else { return self }
        return .video(formatId: formatId, weg: weg, termin: termin)
    }

    /// Der Titel des Blatts.
    var titel: String {
        switch self {
        case .kanal: return "Kanal hinzufügen"
        case .format: return "Neues Format"
        case .video: return "Neues Video"
        case .kanalAendern: return "Kanal ändern"
        case .formatAendern: return "Format ändern"
        case .videoAendern: return "Video ändern"
        }
    }
}

/// Was beim Anlegen herauskam.
enum AnlegeErgebnis: Equatable, Sendable {
    case angelegt(Kennung)
    /// Die Eingabe gilt nicht (oder es ging nicht): Diese Sätze stehen im Blatt, die Eingabe bleibt.
    case saetze([String])
}

/// Was die Ausführung eines Schritts ergab.
enum SchrittAusgang: Equatable, Sendable {
    /// Auf dem Gerät gespeichert, wartet auf das Senden (oder ist schon gesendet).
    case vorgemerkt
    /// Der Kern prüft den Schritt als ungültig; die Sätze sagen, was fehlt.
    case saetze([String])
    /// Der Kern hat den Schritt nicht angenommen oder das Speichern auf dem Gerät ging schief; der Kern liefert dazu keinen Satz.
    case fehler
}

/// Sätze und Werte zum Anlegen. Die Sätze zu Eingaben liefert der Kern (`Mangel.text`); hier steht nur, was der Kern nicht liefert.
enum AnlegeSaetze {
    /// Wenn der Kern keinen Satz liefert (Speichern auf dem Gerät gescheitert): der allgemeine Satz der Anmeldung (VA1).
    static let allgemein = AnmeldeSaetze.allgemein

    /// Der Satz zu einem Schritt, den der Server abgelehnt hat, wenn er ein Satz ist, den man zeigen darf; sonst nil.
    /// Auftrag E09: Hat jemand anderes (zum Beispiel Claude) dasselbe Feld inzwischen anders geändert, sagt der Kern es in einem Satz.
    static func satz(_ nichtUebernommen: NichtUebernommen) -> String? {
        if let inzwischen = nichtUebernommen.inzwischenSatz { return inzwischen }
        guard case .abgelehnt(_, let text) = nichtUebernommen.grund else { return nil }
        return AnmeldeSaetze.serverSatz(text)
    }
}

/// Was beim Ändern herauskam.
enum AendernErgebnis: Equatable, Sendable {
    /// Gespeichert (auch wenn nichts anders war): Das Blatt schließt.
    case gespeichert
    /// Die Eingabe gilt nicht (oder es ging nicht): Diese Sätze stehen im Blatt, die Eingabe bleibt.
    case saetze([String])
}

/// Was „Rückgängig“ nach dem Papierkorb tut: das Video wieder herausholen (`hinein` war wahr) oder wieder hineinlegen.
struct PapierkorbWende: Equatable, Sendable {
    let video: Kennung
    let hinein: Bool
}

/// Startwerte neuer Kanäle und Formate (Kern nachziehen: Der Kern hat dafür keine Regel, siehe `berichte/BERICHT_VA2.md`).
enum AnlegeStandard {
    /// Sprache der Videos eines neuen Kanals.
    static let sprache = "de"
    /// Takt eines neuen Formats: ein Video je Woche.
    static let takt = TaktZiel(anzahl: 1, zeitraum: .woche)
    /// Vorlage eines neuen Formats: quer, sechs Minuten.
    static let vorlage = Vorlage(bildformat: .quer, zielLaengeMs: 360_000)
    /// Die Farben für neue Formate der Reihe nach; Grau ist „Einzeln“ vorbehalten, Grün dem Stand „erledigt“ (D5).
    static let farben: [FormatFarbe] = FormatFarbe.allCases.filter { $0 != .grau && $0 != .gruen }
}

extension AppZustand {
    /// Öffnet ein Blatt zum Anlegen. Ohne Kanal gibt es nur das Blatt „Kanal hinzufügen“.
    func zeigeAnlegen(_ blatt: AnlegeBlatt) {
        if blatt != .kanal, gewaehlteKanalId == nil {
            anlegeBlatt = .kanal
        } else {
            anlegeBlatt = blatt
        }
    }

    /// Legt einen Kanal an (Name und Plattformen) und wählt ihn.
    func legeKanalAn(name: String, plattformen: Set<Plattform>) async -> AnlegeErgebnis {
        let verbindungen = Plattform.allCases
            .filter { plattformen.contains($0) }
            .map { Verbindung(plattform: $0, status: .offen) }
        let kanal = Kanal(name: Self.getrimmt(name), spracheVideos: AnlegeStandard.sprache, verbindungen: verbindungen)
        switch await fuehreAus(Schritt(.kanalAnlegen(kanal))) {
        case .vorgemerkt:
            waehleKanal(kanal.id)
            return .angelegt(kanal.id)
        case .saetze(let saetze):
            return .saetze(saetze)
        case .fehler:
            return .saetze([AnlegeSaetze.allgemein])
        }
    }

    /// Legt ein Format im gewählten Kanal an (Name und Kürzel; Farbe der Reihe nach).
    func legeFormatAn(name: String, kuerzel: String) async -> AnlegeErgebnis {
        guard let kanalId = gewaehlteKanalId else { return .saetze([AnlegeSaetze.allgemein]) }
        let farbe = AnlegeStandard.farben[formate.count % AnlegeStandard.farben.count]
        let format = Format(
            kanalId: kanalId, name: Self.getrimmt(name), farbe: farbe, kuerzel: Self.getrimmt(kuerzel),
            taktZiel: AnlegeStandard.takt, vorlage: AnlegeStandard.vorlage)
        switch await fuehreAus(Schritt(.formatAnlegen(format))) {
        case .vorgemerkt: return .angelegt(format.id)
        case .saetze(let saetze): return .saetze(saetze)
        case .fehler: return .saetze([AnlegeSaetze.allgemein])
        }
    }

    /// Legt ein Video im gewählten Kanal an (Titel; Folge-Nummer, Art und Ziel-Länge bestimmt der Kern: `NeuesVideo`).
    /// Bei Erfolg steht die Kennung in `angelegtesVideo`; das Gerüst öffnet die Seite, die `angelegtesVideoWeg` nennt
    /// (ohne Wahl die Seite des Videos). `termin`: der Tag, für den es angelegt wird (Auftrag PE); nil = ohne Termin.
    func legeVideoAn(
        titel: String, formatId: Kennung?, weg: NeuesVideoWeg? = nil, termin: Kalendertag? = nil
    ) async -> AnlegeErgebnis {
        guard let kanalId = gewaehlteKanalId else { return .saetze([AnlegeSaetze.allgemein]) }
        let format = formate.first { $0.id == formatId }
        var video = NeuesVideo.anlegen(format: format, kanalId: kanalId, videos: daten.videos, jetzt: jetzt)
        video.titel = Self.getrimmt(titel)
        if let termin { video.termin = termin }
        switch await fuehreAus(Schritt(.videoAnlegen(video))) {
        case .vorgemerkt:
            angelegtesVideoWeg = weg?.nachAnlegen ?? .videoSeite
            angelegtesVideo = video.id
            return .angelegt(video.id)
        case .saetze(let saetze):
            return .saetze(saetze)
        case .fehler:
            return .saetze([AnlegeSaetze.allgemein])
        }
    }

    /// Auftrag OP: „Losfilmen“ – legt ein Video an und öffnet gleich die Kamera (`NeuesVideoWeg.direktDrehen`); jede Aufnahme wird
    /// ein Stück. Ohne eigenen Titel heißt es nach Tag und Uhrzeit (`Losfilmen.titel`, später änderbar). Ohne Kanal kommt erst
    /// „Kanal hinzufügen“ (dann ohne Sätze).
    func losfilmen(formatId: Kennung? = nil, titel: String = "") async -> AnlegeErgebnis {
        guard gewaehlteKanalId != nil else {
            zeigeAnlegen(.kanal)
            return .saetze([])
        }
        let eigener = Self.getrimmt(titel)
        let name = eigener.isEmpty ? Losfilmen.titel(jetzt: jetzt) : eigener
        return await legeVideoAn(titel: name, formatId: formatId, weg: .direktDrehen)
    }

    /// Öffnet ein Blatt zum Ändern (Auftrag E09).
    func zeigeAendern(_ blatt: AnlegeBlatt) {
        anlegeBlatt = blatt
    }

    /// Ändert Name und Sprache des Kanals. Nur was sich ändert, geht als Schritt los (Regeln und Sätze: `Bearbeiten` im Kern).
    func aendereKanal(_ alt: Kanal, eingabe: KanalEingabe) async -> AendernErgebnis {
        await aendere(Bearbeiten.schritte(kanal: alt, eingabe: eingabe), saetze: Bearbeiten.saetze(kanal: alt, eingabe: eingabe))
    }

    /// Ändert Name, Takt, Länge und Hoch/Quer eines Formats.
    func aendereFormat(_ alt: Format, eingabe: FormatEingabe) async -> AendernErgebnis {
        await aendere(Bearbeiten.schritte(format: alt, eingabe: eingabe), saetze: Bearbeiten.saetze(format: alt, eingabe: eingabe))
    }

    /// Ändert Name, Termin und Sprech-Art eines Videos.
    func aendereVideo(_ alt: Video, eingabe: VideoEingabe) async -> AendernErgebnis {
        let vorgabe = sprechArtVorgabe
        return await aendere(
            Bearbeiten.schritte(video: alt, eingabe: eingabe, vorgabe: vorgabe),
            saetze: Bearbeiten.saetze(video: alt, eingabe: eingabe, vorgabe: vorgabe))
    }

    /// Was beim Konto als Sprech-Art eingestellt ist (gilt für Videos ohne eigene Angabe).
    var sprechArtVorgabe: DrehTextModus {
        daten.nutzer?.drehText ?? .ablesen
    }

    /// Legt ein Video in den Papierkorb (nichts wird gelöscht; `holeAusPapierkorb` holt es zurück).
    func legeInPapierkorb(_ video: Video) async -> AendernErgebnis {
        await aendere([PapierkorbText.hineinlegen(video, am: jetzt)], saetze: [])
    }

    /// Holt ein Video aus dem Papierkorb zurück.
    func holeAusPapierkorb(_ video: Video) async -> AendernErgebnis {
        await aendere([PapierkorbText.holen(video)], saetze: [])
    }

    /// Legt ein Video in den Papierkorb (`hinein`) oder holt es zurück und zeigt dazu den Hinweis mit „Rückgängig“ (5 s).
    func papierkorb(_ video: Video, hinein: Bool) async -> AendernErgebnis {
        let ergebnis = hinein ? await legeInPapierkorb(video) : await holeAusPapierkorb(video)
        if ergebnis == .gespeichert {
            papierkorbWende = PapierkorbWende(video: video.id, hinein: hinein)
            let text = hinein ? PapierkorbText.hineingelegt(video.titel) : PapierkorbText.zurueckgeholt(video.titel)
            papierkorbHinweis = RueckgaengigEintrag(text: text)
        }
        return ergebnis
    }

    /// „Rückgängig“ im Hinweis: das Video geht den Weg zurück.
    func papierkorbRueckgaengig() async {
        guard let wende = papierkorbWende, let video = daten.videos.first(where: { $0.id == wende.video }) else { return }
        papierkorbWende = nil
        _ = wende.hinein ? await holeAusPapierkorb(video) : await legeInPapierkorb(video)
    }

    /// Die Videos des gewählten Kanals im Papierkorb, zuletzt hineingelegte zuerst (Regel im Kern).
    var videosImPapierkorb: [Video] {
        PapierkorbText.videos(daten.videos, kanalId: gewaehlteKanalId)
    }

    /// „Gelesen“ unter dem Satz zu einem abgelehnten Schritt: Die Liste „nicht übernommen“ wird geleert.
    func abgelehntGelesen() async {
        if let anmeldung {
            await anmeldung.abgelehntGelesen()
        } else {
            var neu = daten
            neu.abgelehnt = []
            uebernehmen(neu)
        }
    }

    // MARK: intern

    /// Auf dem iPhone führt der Abgleich den Schritt aus (gespeichert, wartet auf das Senden). Ohne Abgleich (Beispiel-Modus) wendet
    /// dieselbe Regel des Kerns den Schritt auf die Daten an und prüft sie mit denselben Sätzen. Auch die Schnitt-Fläche (SN)
    /// speichert so (`schnittSpeichern`).
    func fuehreAus(_ schritt: Schritt) async -> SchrittAusgang {
        if let anmeldung {
            return await anmeldung.ausfuehren(schritt)
        }
        guard case .neu(let dokument) = schritt.anwenden(auf: dokumentInDaten(schritt.adresse)) else { return .fehler }
        let maengel = dokument.maengel
        guard maengel.isEmpty else { return .saetze(maengel.map(\.text)) }
        var neu = daten
        switch dokument {
        case .kanal(let kanal): Self.setze(kanal, in: &neu.kanaele) { $0.id == kanal.id }
        case .format(let format): Self.setze(format, in: &neu.formate) { $0.id == format.id }
        case .video(let video): Self.setze(video, in: &neu.videos) { $0.id == video.id }
        // Auftrag OP: Ein gewachsener Plan (Losfilmen) wird ersetzt, nicht ein zweites Mal angehängt; ein gespeicherter Dreh behält seine Ereignisse.
        case .plan(let plan): Self.setze(plan, in: &neu.plaene) { $0.videoId == plan.videoId }
        case .dreh(let dreh):
            let ereignisse = neu.drehs.first { $0.dreh.id == dreh.id }?.ereignisse ?? []
            Self.setze(DrehMitEreignissen(dreh: dreh, ereignisse: ereignisse), in: &neu.drehs) { $0.dreh.id == dreh.id }
        case .schnitt(let schnitt):
            // SN: Eine Korrektur ändert das Schnitt-Dokument des Videos; es wird ersetzt, nicht noch einmal angehängt.
            Self.setze(schnitt, in: &neu.schnitte) { $0.videoId == schnitt.videoId && $0.geloeschtAm == nil }
        case .ort(let ort): Self.setze(ort, in: &neu.orte) { $0.id == ort.id }
        case .postblatt: break
        }
        uebernehmen(neu)
        return .vorgemerkt
    }

    /// Alle Schritte nacheinander ausführen; der erste, der nicht geht, bricht ab (seine Sätze stehen im Blatt).
    private func aendere(_ schritte: [Schritt], saetze: [String]) async -> AendernErgebnis {
        guard saetze.isEmpty else { return .saetze(saetze) }
        for schritt in schritte {
            switch await fuehreAus(schritt) {
            case .vorgemerkt: continue
            case .saetze(let neu): return .saetze(neu)
            case .fehler: return .saetze([AnlegeSaetze.allgemein])
            }
        }
        return .gespeichert
    }

    /// Das Dokument zu einer Adresse, wie es in den Daten steht (Beispiel-Modus); nil, wenn es das nicht gibt.
    private func dokumentInDaten(_ adresse: DokumentAdresse) -> Dokument? {
        switch adresse.art {
        case .kanal: return daten.kanaele.first { $0.id == adresse.id }.map { Dokument.kanal($0) }
        case .format: return daten.formate.first { $0.id == adresse.id }.map { Dokument.format($0) }
        case .video: return daten.videos.first { $0.id == adresse.id }.map { Dokument.video($0) }
        case .schnitt: return daten.schnitte.first { $0.videoId == adresse.id && $0.geloeschtAm == nil }.map { Dokument.schnitt($0) }
        case .plan: return daten.plaene.first { $0.videoId == adresse.id }.map { Dokument.plan($0) }
        case .dreh: return daten.drehs.first { $0.dreh.id == adresse.id }.map { Dokument.dreh($0.dreh) }
        default: return nil
        }
    }

    /// Ersetzt das Dokument, das `passt`, oder hängt es an, wenn es neu ist.
    private static func setze<T>(_ wert: T, in liste: inout [T], passt: (T) -> Bool) {
        if let stelle = liste.firstIndex(where: passt) {
            liste[stelle] = wert
        } else {
            liste.append(wert)
        }
    }

    private static func getrimmt(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
