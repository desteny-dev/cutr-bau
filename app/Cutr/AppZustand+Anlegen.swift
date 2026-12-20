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
    case video(formatId: Kennung?, weg: NeuesVideoWeg? = nil)

    var id: Self { self }

    /// Der Titel des Blatts.
    var titel: String {
        switch self {
        case .kanal: return "Kanal hinzufügen"
        case .format: return "Neues Format"
        case .video: return "Neues Video"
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
    static func satz(_ nichtUebernommen: NichtUebernommen) -> String? {
        guard case .abgelehnt(_, let text) = nichtUebernommen.grund else { return nil }
        return AnmeldeSaetze.serverSatz(text)
    }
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
    /// (ohne Wahl die Seite des Videos).
    func legeVideoAn(titel: String, formatId: Kennung?, weg: NeuesVideoWeg? = nil) async -> AnlegeErgebnis {
        guard let kanalId = gewaehlteKanalId else { return .saetze([AnlegeSaetze.allgemein]) }
        let format = formate.first { $0.id == formatId }
        var video = NeuesVideo.anlegen(format: format, kanalId: kanalId, videos: daten.videos, jetzt: jetzt)
        video.titel = Self.getrimmt(titel)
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
    /// dieselbe Regel des Kerns den Schritt auf die Daten an und prüft sie mit denselben Sätzen.
    private func fuehreAus(_ schritt: Schritt) async -> SchrittAusgang {
        if let anmeldung {
            return await anmeldung.ausfuehren(schritt)
        }
        guard case .neu(let dokument) = schritt.anwenden(auf: nil) else { return .fehler }
        let maengel = dokument.maengel
        guard maengel.isEmpty else { return .saetze(maengel.map(\.text)) }
        var neu = daten
        switch dokument {
        case .kanal(let kanal): neu.kanaele.append(kanal)
        case .format(let format): neu.formate.append(format)
        case .video(let video): neu.videos.append(video)
        case .plan(let plan): neu.plaene.append(plan)
        case .dreh(let dreh): neu.drehs.append(DrehMitEreignissen(dreh: dreh, ereignisse: []))
        case .schnitt(let schnitt): neu.schnitte.append(schnitt)
        case .postblatt: break
        }
        uebernehmen(neu)
        return .vorgemerkt
    }

    private static func getrimmt(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
