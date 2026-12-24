import Foundation

/// Eine Stelle, die der Rundgang sucht: was der Mensch will (`absicht`, steht so im Bericht) und woran der Test sie erkennt.
/// `kennung` ist die ganze Bedienkennung oder, mit `anfang`, ihr Anfang (dann zählt jedes Element, dessen Kennung so beginnt);
/// `beschriftung` muss zusätzlich im vorgelesenen Text stehen; Kennungen in `ohne` zählen nicht.
struct RundgangStelle {
    let absicht: String
    let kennung: String
    var anfang = false
    var beschriftung: String? = nil
    var ohne: [String] = []

    /// So steht die Stelle in einer Fehlermeldung: Absicht und genaue Suche.
    var beschreibung: String {
        var teile = [anfang ? "Kennung beginnt mit „\(kennung)“" : "Kennung „\(kennung)“"]
        if let beschriftung { teile.append("Beschriftung enthält „\(beschriftung)“") }
        return absicht + " (" + teile.joined(separator: ", ") + ")"
    }
}

/// Alle Stellen des Rundgangs an einem Ort, geordnet nach der Absicht des Nutzers (Auftrag RG).
/// Die Kennungen kommen nur aus `Bedienkennung` (`app/Cutr/Oberflaeche/Baukasten/Bedienkennung.swift`, dieselbe Datei wie in der App).
/// Bauen FP, SN, KE oder OP eine Seite um, ändert sich höchstens diese Datei; der Ablauf in `Rundgang.swift` sagt nur die Absicht.
enum RundgangZiele {
    // MARK: Test-Konto (erfunden; gleich wie `RundgangNetz.email` / `.code` im Kern, den dieses Ziel nicht einbindet)

    static let testEmail = "rundgang@beispiel.test"
    static let testCode = "000000"
    /// Die Namen, die der Rundgang vergibt (erfunden).
    static let kanalName = "Rundgang Kanal"
    static let formatName = "Rundgang Format"
    static let formatKuerzel = "RGF"
    static let videoMitPlan = "Rundgang Eins"
    static let videoOhnePlan = "Rundgang Zwei"
    static let videoDrehSeite = "Rundgang Fünf"
    static let planThema = "Ein Rundgang durch die App"

    // MARK: Anmelden

    static let email = RundgangStelle(absicht: "Feld E-Mail (Anmelden)", kennung: Bedienkennung.anmeldenEmail)
    static let code = RundgangStelle(absicht: "Feld Code (Anmelden)", kennung: Bedienkennung.anmeldenCode)
    static let anmeldenWeiter = RundgangStelle(absicht: "Knopf Weiter/Anmelden", kennung: Bedienkennung.anmeldenWeiter)

    // MARK: Tabs und Kopf

    static let tabDashboard = RundgangStelle(absicht: "Tab Dashboard", kennung: Bedienkennung.tabDashboard)
    static let tabArchiv = RundgangStelle(absicht: "Tab Archiv", kennung: Bedienkennung.tabVideos)
    static let tabDreh = RundgangStelle(absicht: "Tab Dreh", kennung: Bedienkennung.tabDreh)
    static let tabKanal = RundgangStelle(absicht: "Tab Kanal", kennung: Bedienkennung.tabKanal)
    static let konto = RundgangStelle(absicht: "Konto (Kopf)", kennung: Bedienkennung.konto)

    // MARK: Kanal anlegen

    static let kanalNeu = RundgangStelle(absicht: "Eingang „Kanal anlegen“", kennung: Bedienkennung.kanalNeu)
    static let kanalNameFeld = RundgangStelle(absicht: "Feld Name des Kanals", kennung: Bedienkennung.kanalName)
    static let kanalYouTube = RundgangStelle(absicht: "Plattform YouTube", kennung: Bedienkennung.kanalPlattformWahl("youtube"))
    static let kanalAnlegen = RundgangStelle(absicht: "Knopf „Kanal anlegen“", kennung: Bedienkennung.kanalAnlegen)

    // MARK: Format anlegen

    static let neuesFormat = RundgangStelle(absicht: "Eingang „Neues Format“ (Tab Dreh)", kennung: Bedienkennung.neuesFormat)
    static let formatNameFeld = RundgangStelle(absicht: "Feld Name des Formats", kennung: Bedienkennung.formatName)
    static let formatKuerzelFeld = RundgangStelle(absicht: "Feld Kürzel des Formats", kennung: Bedienkennung.formatKuerzel)
    static let formatAnlegen = RundgangStelle(absicht: "Knopf „Format anlegen“", kennung: Bedienkennung.formatAnlegen)

    // MARK: Neues Video

    static let neuesVideo = RundgangStelle(absicht: "„Neues Video“ (Tab Dreh)", kennung: Bedienkennung.drehTab("neu"))
    static let feldNeuesFormat = RundgangStelle(
        absicht: "Feld „Neues Format“ (Blatt Neues Video)", kennung: Bedienkennung.neuesVideoFeld("neues_format"))
    static let feldOhneFormat = RundgangStelle(
        absicht: "Feld „Ohne Format“ (Blatt Neues Video)", kennung: Bedienkennung.neuesVideoFeld("ohne_format"))
    /// Das Feld des Formats, das der Rundgang angelegt hat (Kennung aus der Kennung des Formats, darum über den Namen).
    static let feldFormat = RundgangStelle(
        absicht: "Feld des Formats „\(formatName)“ (Blatt Neues Video)", kennung: Bedienkennung.neuesVideoFeld(""), anfang: true,
        beschriftung: formatName)
    static let direktDrehen = RundgangStelle(absicht: "Knopf „Direkt drehen“", kennung: Bedienkennung.drehTab("direkt"))
    static let erstPlanen = RundgangStelle(absicht: "Knopf „Erst planen“", kennung: Bedienkennung.drehTab("erst_planen"))
    static let videoTitelFeld = RundgangStelle(absicht: "Feld Titel des Videos", kennung: Bedienkennung.videoTitel)
    static let videoAnlegen = RundgangStelle(absicht: "Knopf „Video anlegen“", kennung: Bedienkennung.videoAnlegen)

    /// Ein Video in einer Liste (Dreh, Archiv, Kanal), erkannt am Titel im vorgelesenen Text.
    static func video(_ titel: String) -> RundgangStelle {
        RundgangStelle(absicht: "Video „\(titel)“ in der Liste", kennung: Bedienkennung.videoPraefix, anfang: true, beschriftung: titel)
    }

    // MARK: Video-Seite

    static let videoDrehen = RundgangStelle(absicht: "„Drehen“ (Video-Seite)", kennung: Bedienkennung.videoSeite("drehen"))
    static let videoTakes = RundgangStelle(absicht: "„Takes“ (Video-Seite)", kennung: Bedienkennung.videoSeite("takes"))
    static let videoSchneiden = RundgangStelle(absicht: "„Schneiden“ (Video-Seite)", kennung: Bedienkennung.videoSeite("schneiden"))
    /// Den Einstieg „Plan von Hand“ gibt es nicht (berichte/RG_SACKGASSEN.md); gesucht wird er trotzdem, damit er im Bericht steht.
    static let planVonHand = RundgangStelle(
        absicht: "Einstieg „Plan von Hand“ (Plan erstellen)", kennung: Bedienkennung.planErstellen("hand"))

    // MARK: Plan erstellen (Claude, hier der nachgebaute Server)

    static let planThemaFeld = RundgangStelle(absicht: "Feld „Worum geht's?“", kennung: Bedienkennung.planErstellen("thema"))
    static let planHaupt = RundgangStelle(
        absicht: "Hauptknopf „Plan erstellen“ (Planen lassen / Plan ansehen)", kennung: Bedienkennung.planErstellen("haupt"))
    static let planAntwort = RundgangStelle(absicht: "Antwort von Claude", kennung: Bedienkennung.planErstellen("antwort"))
    static let planKopf = RundgangStelle(absicht: "Kopf der Plan-Seite", kennung: Bedienkennung.planSeite("kopf"))

    // MARK: Dreh-Seite

    static let drehStart = RundgangStelle(absicht: "Knopf Start (Dreh-Seite)", kennung: Bedienkennung.aufnahme("knopf_start"))
    static let drehStopp = RundgangStelle(absicht: "Knopf Stopp (Dreh-Seite)", kennung: Bedienkennung.aufnahme("knopf_stopp"))
    static let drehWeiter = RundgangStelle(absicht: "Knopf Weiter (Dreh-Seite)", kennung: Bedienkennung.aufnahme("knopf_weiter"))
    static let drehNochmal = RundgangStelle(absicht: "Knopf Nochmal (Dreh-Seite)", kennung: Bedienkennung.aufnahme("knopf_nochmal"))
    static let drehVorbereiten = RundgangStelle(
        absicht: "Dreh-Seite bereitet vor", kennung: Bedienkennung.aufnahme("dreh_vorbereiten"))
    static let drehMeldung = RundgangStelle(absicht: "Hinweis der Dreh-Seite", kennung: Bedienkennung.aufnahme("dreh_meldung"))
    static let optionen = RundgangStelle(absicht: "Menü „Optionen“ (Dreh-Seite)", kennung: Bedienkennung.aufnahme("kamera_menue"))
    static let optionenAnsicht = RundgangStelle(
        absicht: "Offenes Menü „Optionen“", kennung: Bedienkennung.aufnahme("kamera_menue_ansicht"))
    static let optionenZu = RundgangStelle(absicht: "✕ im Menü „Optionen“", kennung: Bedienkennung.aufnahme("kamera_menue_zu"))
    static let drehBeenden = RundgangStelle(absicht: "„Dreh beenden“ (Menü)", kennung: Bedienkennung.aufnahme("dreh_beenden"))
    static let kameraVorn = RundgangStelle(absicht: "Kamera vorn (Menü)", kennung: Bedienkennung.aufnahme("kamera_vorn"))
    static let kameraHinten = RundgangStelle(absicht: "Kamera hinten (Menü)", kennung: Bedienkennung.aufnahme("kamera_hinten"))
    static let textAblesen = RundgangStelle(absicht: "Text: Ablesen (Menü)", kennung: Bedienkennung.aufnahme("text_ablesen"))
    static let textFrei = RundgangStelle(absicht: "Text: Frei (Menü)", kennung: Bedienkennung.aufnahme("text_frei"))
    static func schrift(_ stufe: Int) -> RundgangStelle {
        RundgangStelle(absicht: "Schriftgröße \(stufe) (Menü)", kennung: Bedienkennung.aufnahme("schrift_" + String(stufe)))
    }
    /// Die Ziehgriffe zwischen den Bereichen; die Rohwerte sind `AufnahmeGriff.rawValue` im Kern.
    static let griffe = [
        RundgangStelle(absicht: "Griff Video ↔ Timeline", kennung: Bedienkennung.aufnahmeGriff("videoTimeline")),
        RundgangStelle(absicht: "Griff Timeline ↔ Text", kennung: Bedienkennung.aufnahmeGriff("timelineText")),
    ]

    // MARK: Takes, Schneiden, Film sichern

    static let takeZeile = RundgangStelle(absicht: "Ein Take in der Liste", kennung: Bedienkennung.takes("zeile_"), anfang: true)
    static let takeVorschau = [
        RundgangStelle(absicht: "Vorschau: voriger Take", kennung: Bedienkennung.takes("voriger")),
        RundgangStelle(absicht: "Vorschau: nächster Take", kennung: Bedienkennung.takes("naechster")),
        RundgangStelle(absicht: "Vorschau: verwerfen", kennung: Bedienkennung.takes("verwerfen")),
    ]
    static let schnittFilm = RundgangStelle(absicht: "Der Film (Schneiden)", kennung: Bedienkennung.schneiden("film"))
    static let schnittLeer = RundgangStelle(absicht: "„Noch nichts gedreht“ (Schneiden)", kennung: Bedienkennung.schneiden("leer"))
    static let filmSichern = RundgangStelle(absicht: "Knopf „Film sichern“", kennung: Bedienkennung.schneiden("sichern"))
    static let filmBaut = RundgangStelle(absicht: "Film wird gebaut (Abbrechen)", kennung: Bedienkennung.filmSichern("abbrechen"))
    static let filmInFotos = RundgangStelle(absicht: "„In Fotos ansehen“ (Film gesichert)", kennung: Bedienkennung.filmSichern("fotos"))
    static let filmNochmal = RundgangStelle(absicht: "„Nochmal“ (Film sichern ging schief)", kennung: Bedienkennung.filmSichern("nochmal"))

    // MARK: Wege zurück (in dieser Reihenfolge versucht)

    static let zurueck = [
        RundgangStelle(absicht: "✕ im ⓘ-Fenster", kennung: Bedienkennung.infoZu),
        RundgangStelle(absicht: "Abbrechen (Bestätigung)", kennung: Bedienkennung.bestaetigungAbbrechen),
        RundgangStelle(absicht: "✕ im Blatt", kennung: Bedienkennung.blattSchliessen),
        RundgangStelle(absicht: "Fläche neben der Kanal-Pille", kennung: Bedienkennung.kanalZu),
        RundgangStelle(absicht: "✕ im Menü „Optionen“", kennung: Bedienkennung.aufnahme("kamera_menue_zu")),
    ]
    static let blattZu = RundgangStelle(absicht: "✕ im Blatt", kennung: Bedienkennung.blattSchliessen)

    // MARK: Weg 4: was nicht angetippt wird

    /// Ziele, die etwas Endgültiges tun oder die App verlassen: Papierkorb, Abmelden, Server ändern, Rückgängig, Konten der
    /// Plattformen und „In Fotos“ (öffnen fremde Apps), Kopieren. Tabs und Konto besucht Weg 4 als eigene Seiten.
    static let nichtAntippen: [String] = [
        Bedienkennung.papierkorbHinein, Bedienkennung.kontoAbmelden, Bedienkennung.kontoServerAendern,
        Bedienkennung.kontoAbmeldenBestaetigen, Bedienkennung.kontoServerAendernBestaetigen,
        Bedienkennung.rueckgaengig, Bedienkennung.schneiden("rueckgaengig"), Bedienkennung.filmSichern("fotos"),
        Bedienkennung.claudeVerbinden("kopieren"), Bedienkennung.planErstellen("kopieren"),
        Bedienkennung.tabDashboard, Bedienkennung.tabVideos, Bedienkennung.tabDreh, Bedienkennung.tabKanal,
        Bedienkennung.tabSeiten, Bedienkennung.konto,
    ]
    /// Anfänge von Kennungen, die Weg 4 nicht antippt (Links nach außen).
    static let nichtAntippenAnfang: [String] = [Bedienkennung.kanalKonto(""), Bedienkennung.claudeVerbinden("trennen_")]
}
