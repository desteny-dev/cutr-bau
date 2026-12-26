import Foundation

/// Eine Stelle, die der Rundgang sucht: was der Mensch will (`absicht`, steht so im Bericht) und woran der Test sie erkennt.
/// `kennung` ist die ganze Bedienkennung oder, mit `anfang`, ihr Anfang (dann zählt jedes Element, dessen Kennung so beginnt);
/// `beschriftung` muss zusätzlich im vorgelesenen Text stehen, `muster` (regulärer Ausdruck) auf den ganzen vorgelesenen Text
/// passen; Kennungen in `ohne` zählen nicht.
struct RundgangStelle {
    let absicht: String
    let kennung: String
    var anfang = false
    var beschriftung: String? = nil
    var muster: String? = nil
    var ohne: [String] = []

    /// So steht die Stelle in einer Fehlermeldung: Absicht und genaue Suche.
    var beschreibung: String {
        var teile = [anfang ? "Kennung beginnt mit „\(kennung)“" : "Kennung „\(kennung)“"]
        if let beschriftung { teile.append("Beschriftung enthält „\(beschriftung)“") }
        if let muster { teile.append("Beschriftung passt auf „\(muster)“") }
        return absicht + " (" + teile.joined(separator: ", ") + ")"
    }
}

/// Alle Stellen des Rundgangs an einem Ort, geordnet nach der Absicht des Nutzers (Aufträge RG, RG2).
/// Die Kennungen kommen nur aus `Bedienkennung` (`app/Cutr/Oberflaeche/Baukasten/Bedienkennung.swift`, dieselbe Datei wie in der App).
/// Baut jemand eine Seite um, ändert sich höchstens diese Datei; der Ablauf in `Rundgang.swift` sagt nur die Absicht.
enum RundgangZiele {
    // MARK: Test-Konto (erfunden; gleich wie `RundgangNetz.email` / `.code` im Kern, den dieses Ziel nicht einbindet)

    static let testEmail = "rundgang@beispiel.test"
    static let testCode = "000000"
    /// Die Namen, die der Rundgang vergibt (erfunden).
    static let kanalName = "Rundgang Kanal"
    static let formatName = "Rundgang Format"
    static let formatKuerzel = "RGF"
    static let videoMitPlan = "Rundgang Eins"
    static let planThema = "Ein Rundgang durch die App"
    /// Die drei Zeilen des eigenen Plans (Weg 1): die ersten drei Sätze des Probe-Texts, den die Test-Stimme im Simulator in Echtzeit
    /// spricht (200 ms je Wort, zusammen rund 7 s). Nur dann erkennt der Dreh die Takes. Gleich wie `RundgangNetz.anfangSaetze`
    /// (geprüft von `RGRundgangNetzTests.anfangKennungImRundgang`).
    static let planZeilen = [
        "Willkommen zurück auf dem Kanal.",
        "Heute zeige ich dir Schritt für Schritt, wie aus einer kleinen Idee ein fertiges Video wird, ganz ohne Aufregung und ohne teure Technik.",
        "Alles beginnt mit einem einfachen Satz.",
    ]
    static let zeileVonHand = "Noch ein Satz von Hand."

    // MARK: Der vorbereitete Anfang (Nachtrag 4: `RundgangNetz.anfang` im Kern, Start-Schalter `-rundgang-vorbereitet`)
    // Der Kern-Test `RGRundgangNetzTests.anfangKennungImRundgang` prüft, dass diese drei Texte gleich wie im Kern sind.

    static let anfangKanalKennung = "b9eced7d-b147-4d83-a79a-e58264edd7f8"
    static let anfangKanalName = "Vorbereiteter Kanal"
    static let anfangVideo = "Vorbereitet Plan"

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
    static let kontoFehlerbericht = RundgangStelle(absicht: "Fehlerbericht teilen (Konto)", kennung: Bedienkennung.kontoFehlerbericht)
    static let kontoTeilenFenster = RundgangStelle(absicht: "Apples Teilen-Fenster", kennung: Bedienkennung.kontoTeilenFenster)

    // MARK: Kanal anlegen und wählen

    static let kanalNeu = RundgangStelle(absicht: "Eingang „Kanal anlegen“", kennung: Bedienkennung.kanalNeu)
    static let kanalNameFeld = RundgangStelle(absicht: "Feld Name des Kanals", kennung: Bedienkennung.kanalName)
    static let kanalYouTube = RundgangStelle(absicht: "Plattform YouTube", kennung: Bedienkennung.kanalPlattformWahl("youtube"))
    static let kanalAnlegen = RundgangStelle(absicht: "Knopf „Kanal anlegen“", kennung: Bedienkennung.kanalAnlegen)
    static let kanalWahl = RundgangStelle(absicht: "Kanal-Pille", kennung: Bedienkennung.kanalWahl)
    static let kanalZu = RundgangStelle(absicht: "Fläche neben der Kanal-Pille", kennung: Bedienkennung.kanalZu)
    static func kanal(kennung: String) -> RundgangStelle {
        RundgangStelle(absicht: "Kanal in der Kanal-Pille", kennung: Bedienkennung.kanal(kennung: kennung))
    }
    /// Ein Kanal in der offenen Kanal-Pille, erkannt am Namen (Rückfall, wenn die Kennung nicht passt).
    static func kanalMitNamen(_ name: String) -> RundgangStelle {
        RundgangStelle(absicht: "Kanal „\(name)“ in der Kanal-Pille", kennung: Bedienkennung.kanalPraefix, anfang: true, beschriftung: name)
    }

    // MARK: Format anlegen

    static let neuesFormat = RundgangStelle(absicht: "Eingang „Neues Format“ (Tab Dreh)", kennung: Bedienkennung.neuesFormat)
    static let formatNameFeld = RundgangStelle(absicht: "Feld Name des Formats", kennung: Bedienkennung.formatName)
    static let formatKuerzelFeld = RundgangStelle(absicht: "Feld Kürzel des Formats", kennung: Bedienkennung.formatKuerzel)
    static let formatAnlegen = RundgangStelle(absicht: "Knopf „Format anlegen“", kennung: Bedienkennung.formatAnlegen)

    // MARK: Neues Video

    static let neuesVideo = RundgangStelle(absicht: "„Neues Video“ (Tab Dreh)", kennung: Bedienkennung.drehTab("neu"))
    static let losfilmen = RundgangStelle(absicht: "„Losfilmen“ (Blatt Neues Video)", kennung: Bedienkennung.drehTab("losfilmen"))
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

    /// Ein Video in einer Liste (Dreh, Archiv, Kanal, Rhythmus), erkannt am Titel im vorgelesenen Text.
    static func video(_ titel: String) -> RundgangStelle {
        RundgangStelle(absicht: "Video „\(titel)“ in der Liste", kennung: Bedienkennung.videoPraefix, anfang: true, beschriftung: titel)
    }
    /// Das losgefilmte Video: Es heißt nach Tag und Uhrzeit („Video 24.12. 14:05“, Kern: `Losfilmen`).
    static let videoLosgefilmt = RundgangStelle(
        absicht: "Das losgefilmte Video („Video T.M. HH:MM“) in der Liste", kennung: Bedienkennung.videoPraefix, anfang: true,
        muster: "(?s).*Video [0-9]{1,2}\\.[0-9]{1,2}\\. [0-9]{1,2}:[0-9]{2}.*")
    /// Irgendein Video in einer Liste.
    static let irgendeinVideo = RundgangStelle(
        absicht: "Ein Video in der Liste", kennung: Bedienkennung.videoPraefix, anfang: true)

    // MARK: Video-Seite

    static let videoDrehen = RundgangStelle(absicht: "„Drehen“ (Video-Seite)", kennung: Bedienkennung.videoSeite("drehen"))
    static let videoSchneiden = RundgangStelle(absicht: "„Schneiden“ (Video-Seite)", kennung: Bedienkennung.videoSeite("schneiden"))
    static let videoPlan = RundgangStelle(absicht: "Der Plan (Video-Seite)", kennung: Bedienkennung.videoSeite("plan"))
    static let videoPlanErstellen = RundgangStelle(
        absicht: "„Plan erstellen“ (Video-Seite)", kennung: Bedienkennung.videoSeite("plan_erstellen"))

    // MARK: Plan erstellen (Claude, hier der nachgebaute Server)

    static let planThemaFeld = RundgangStelle(absicht: "Feld „Worum geht's?“", kennung: Bedienkennung.planErstellen("thema"))
    static let planHaupt = RundgangStelle(
        absicht: "Hauptknopf (Planen lassen / Vorschlag ansehen)", kennung: Bedienkennung.planErstellen("haupt"))
    static let planTrotzdem = RundgangStelle(
        absicht: "„Trotzdem planen lassen“", kennung: Bedienkennung.planErstellen("trotzdem"))
    static let planSelbstSchreiben = RundgangStelle(
        absicht: "„Selbst schreiben“ (Plan erstellen)", kennung: Bedienkennung.planErstellen("selbst_schreiben"))
    static let planVorschlag = RundgangStelle(
        absicht: "Der Vorschlag von Claude (lesbar wie ein Plan)", kennung: Bedienkennung.planErstellen("vorschlag"))
    static let planAnnehmen = RundgangStelle(absicht: "„Annehmen“ (Vorschlag)", kennung: Bedienkennung.planErstellen("annehmen"))
    static let planAnnehmenJa = RundgangStelle(
        absicht: "Bestätigung „Annehmen“", kennung: Bedienkennung.planErstellen("annehmen_ja"))
    static let planStand = RundgangStelle(absicht: "Stand „Plan erstellen“", kennung: Bedienkennung.planErstellen("stand"))

    // MARK: Plan-Seite (von Hand)

    static let planNeueZeile = RundgangStelle(absicht: "Leere Zeile am Ende (Plan-Seite)", kennung: Bedienkennung.planSeite("neue_zeile"))
    static let planFertig = RundgangStelle(absicht: "„Fertig“ (Plan-Seite)", kennung: Bedienkennung.planSeite("fertig"))
    static let planClaude = RundgangStelle(absicht: "„Claude planen lassen“ (Plan-Seite)", kennung: Bedienkennung.planSeite("claude"))
    static let planVorschlagEingang = RundgangStelle(
        absicht: "Eingang zum Vorschlag (Plan-Seite)", kennung: Bedienkennung.planSeite("vorschlag"))
    /// Ein Stück auf der Plan-Seite (Kennung mit der Nummer des Stücks).
    static let planStueck = RundgangStelle(absicht: "Ein Stück (Plan-Seite)", kennung: Bedienkennung.planSeite("stueck_"), anfang: true)

    // MARK: Film-Seite (Dreh und Schnitt)

    /// Unsichtbar: „läuft|gestoppt|bereit · Stück n · Take n“ im Wert.
    static let filmStand = RundgangStelle(absicht: "Stand der Film-Seite", kennung: Bedienkennung.film("stand"))
    static let filmSchliessen = RundgangStelle(absicht: "Zurück (Film-Seite)", kennung: Bedienkennung.film("schliessen"))
    static let filmModusDreh = RundgangStelle(absicht: "Schalter „Dreh“", kennung: Bedienkennung.film("modus_dreh"))
    static let filmModusSchnitt = RundgangStelle(absicht: "Schalter „Schnitt“", kennung: Bedienkennung.film("modus_schnitt"))
    /// Der große Knopf je Lage (Kern: `FilmMitte`).
    static let filmAufnahme = RundgangStelle(absicht: "Großer Knopf „Aufnahme“", kennung: Bedienkennung.film("mitte_aufnahme"))
    static let filmStopp = RundgangStelle(absicht: "Großer Knopf „Stopp“", kennung: Bedienkennung.film("mitte_stopp"))
    static let filmKameraStartet = RundgangStelle(
        absicht: "Großer Knopf „Kamera startet“", kennung: Bedienkennung.film("mitte_kameraStartet"))
    /// Ein Knopf der Leiste (Kern: `FilmKnopf`).
    static let filmNochmal = RundgangStelle(absicht: "Knopf „Nochmal“ (Leiste)", kennung: Bedienkennung.film("knopf_nochmal"))
    /// Jedes Stück der Timeline (auch Kapitel); beim Plan steht im Namen „, gedreht“ oder „, offen“.
    static let filmStueck = RundgangStelle(absicht: "Ein Stück (Film-Seite)", kennung: Bedienkennung.film("stueck"))
    static let filmStueckOffen = RundgangStelle(
        absicht: "Ein offenes Stück (Film-Seite)", kennung: Bedienkennung.film("stueck"), beschriftung: ", offen")
    static let filmTimeline = RundgangStelle(absicht: "Timeline (Film-Seite)", kennung: Bedienkennung.film("timeline"))
    /// RG3, unsichtbar: alle Stücke, auch die außerhalb des Ausschnitts („Stücke 3 · gewählt 1,2,3 · gedreht 3“, Kern
    /// `FilmReihe.stueckWort`). Die Timeline zeichnet nur, was zu sehen ist; zählen nur über diesen Wert.
    static let filmReiheStand = RundgangStelle(absicht: "Stücke der Film-Seite (Wert)", kennung: Bedienkennung.film("reihe_stand"))
    /// Losfilmen: „Neu“ am Ende der Stück-Reihe (nächstes Stück anfangen).
    static let filmNeu = RundgangStelle(absicht: "„Neu“ (Stück-Reihe beim Losfilmen)", kennung: Bedienkennung.film("neu"))
    static let filmReihe = RundgangStelle(absicht: "Stück-Reihe beim Losfilmen", kennung: Bedienkennung.film("reihe"))
    /// Die beiden Griffe (Kern: `DrehGriff`, 0 = unter dem Bild, 1 = zwischen Timeline und Info-Zone).
    static let griffBild = RundgangStelle(absicht: "Griff unter dem Bild", kennung: Bedienkennung.film("griff_0"))
    static let griffTimeline = RundgangStelle(absicht: "Griff unter der Timeline", kennung: Bedienkennung.film("griff_1"))
    /// Die rote Zeit im Bild: antippen merkt die Stelle, lange drücken fragt nach dem Beenden.
    static let filmFahne = RundgangStelle(absicht: "Fähnchen im Bild (Stelle merken)", kennung: Bedienkennung.film("fahne"))
    /// Das Take-Feld in der Info-Zone und was es statt des Textes zeigt.
    static let filmTakes = RundgangStelle(absicht: "Take-Feld", kennung: Bedienkennung.film("takes"))
    static let filmTakeListe = RundgangStelle(absicht: "Liste der Takes", kennung: Bedienkennung.film("take_liste"))
    static let filmTakesLeer = RundgangStelle(absicht: "„Noch kein Take“", kennung: Bedienkennung.film("takes_leer"))
    /// Der Text zum Ablesen; zwei Finger machen ihn größer, der Wert sagt wie groß („120 Prozent“).
    static let filmText = RundgangStelle(absicht: "Text (Film-Seite)", kennung: Bedienkennung.film("text"))
    static let filmTextGroesse = RundgangStelle(absicht: "Textgröße (Wert)", kennung: Bedienkennung.film("text_groesse"))
    /// Ohne Plan: das Feld eines Stichworts, ab 1.
    static func filmStichwort(_ nummer: Int) -> RundgangStelle {
        RundgangStelle(absicht: "Stichwort \(nummer)", kennung: Bedienkennung.film("stichwort_" + String(nummer)))
    }
    static let filmWenden = RundgangStelle(absicht: "Kamera vorn/hinten (Bild)", kennung: Bedienkennung.film("wenden"))
    static let kameraZeichen = RundgangStelle(absicht: "Kamera-Zeichen (Bild)", kennung: Bedienkennung.aufnahme("kamera_zeichen"))
    static let kameraBlatt = RundgangStelle(absicht: "Kamera-Blatt", kennung: Bedienkennung.aufnahme("kamera_blatt"))
    static let kameraBlattZu = RundgangStelle(absicht: "„Fertig“ im Kamera-Blatt", kennung: Bedienkennung.aufnahme("kamera_blatt_zu"))

    // MARK: Schnitt und Film sichern

    static let schnittZeit = RundgangStelle(absicht: "Zeit über der Timeline (Schnitt)", kennung: Bedienkennung.schneiden("zeit"))
    static let schnittAbspielen = RundgangStelle(absicht: "„Abspielen“ (Schnitt)", kennung: Bedienkennung.schneiden("abspielen"))
    static let schnittFilm = RundgangStelle(absicht: "Der Film (Schnitt)", kennung: Bedienkennung.schneiden("film"))
    /// Ein Stück der Schnitt-Timeline (Kennung mit der Stelle; Wert „Take 2 · 0:05 · …“).
    static let schnittStueck = RundgangStelle(
        absicht: "Ein Stück (Schnitt)", kennung: Bedienkennung.schneiden("stueck_"), anfang: true)
    static func schnittStueck(_ stelle: Int) -> RundgangStelle {
        RundgangStelle(absicht: "Stück \(stelle + 1) (Schnitt)", kennung: Bedienkennung.schneiden("stueck_" + String(stelle)))
    }
    /// Auftrag AS: Wert eines Stücks ohne Bild (App: `SchneidenInhalt.fehltWort`, hier als Text, weil der Test nur Kennungen kennt).
    static let aufnahmeFehlt = "Aufnahme fehlt"
    static let kanteEnde = RundgangStelle(absicht: "Griff am Ende des Stücks (Schnitt)", kennung: Bedienkennung.schneiden("kante_ende"))
    static let trennen = RundgangStelle(absicht: "„Trennen“ (Schnitt)", kennung: Bedienkennung.schneiden("trennen"))
    static let entfernen = RundgangStelle(absicht: "„Entfernen“ (Schnitt)", kennung: Bedienkennung.schneiden("entfernen"))
    /// Die Schnittstelle hinter einem Stück (ab 0). Neben einem gewählten Stück steht keine.
    static func schnittNaht(_ stelle: Int) -> RundgangStelle {
        RundgangStelle(absicht: "Schnittstelle \(stelle + 1) (Schnitt)", kennung: Bedienkennung.schneiden("naht_" + String(stelle)))
    }
    static let uebergangBlende = RundgangStelle(absicht: "Übergang „Blende“", kennung: Bedienkennung.schneiden("uebergang_blende"))
    /// Der Regler unter den Übergängen; der Wert sagt die Dauer („0,5 s“).
    static let uebergangDauer = RundgangStelle(absicht: "Dauer des Übergangs", kennung: Bedienkennung.schneiden("dauer"))
    static let takesListe = RundgangStelle(absicht: "„Liste“ bei den Takes", kennung: Bedienkennung.schneiden("takes_liste"))
    static let takesRaster = RundgangStelle(absicht: "„Raster“ bei den Takes", kennung: Bedienkennung.schneiden("takes_raster"))
    /// Die Takes stehen direkt unter dem gewählten Stück.
    static let schnittTake = RundgangStelle(absicht: "Ein Take (Schnitt)", kennung: Bedienkennung.schneiden("take_"), anfang: true)
    static let filmSichern = RundgangStelle(absicht: "Knopf „Film sichern“", kennung: Bedienkennung.schneiden("sichern"))
    static let filmInFotos = RundgangStelle(absicht: "„In Fotos ansehen“ (Film gesichert)", kennung: Bedienkennung.filmSichern("fotos"))
    static let filmSichernNochmal = RundgangStelle(
        absicht: "„Nochmal“ (Film sichern ging schief)", kennung: Bedienkennung.filmSichern("nochmal"))

    // MARK: Schalter (Auftrag SI: jeder mindestens 10-mal schnell umgeschaltet)

    /// Ein Schalter ist eine Gruppe von Plätzen mit gleichem Anfang der Kennung (`SchalterPlatz.kennung`).
    static func schalter(_ name: String, _ anfang: String) -> RundgangStelle {
        RundgangStelle(absicht: "Schalter " + name, kennung: anfang, anfang: true)
    }
    static let schalterFilmModus = schalter("Dreh | Schnitt (Film-Seite)", Bedienkennung.film("modus_"))
    static let schalterKameraAufloesung = schalter("Auflösung (Kamera-Blatt)", Bedienkennung.aufnahme("kamera_aufloesung_"))
    static let schalterSchnittTakes = schalter("Liste | Raster (Takes im Schnitt)", Bedienkennung.schneiden("takes_"))
    static let schalterRhythmusAnsicht = schalter("Heute | Kalender (Dashboard)", Bedienkennung.rhythmus("ansicht_"))
    /// Zwei Schalter mit gleichen Kennungen (`rhythmus_zeitraum_woche`): Woche | Monat in „Heute“ und Woche | Monat | Jahr im
    /// Kalender. Sie stehen nie zugleich da; Weg 4 schaltet erst den einen, dann nach „Kalender“ den anderen.
    static let schalterRhythmusZeitraum = schalter("Zeitraum (Rhythmus, Heute und Kalender)", Bedienkennung.rhythmusZeitraum(""))
    static let schalterDrehAnsicht = schalter("Woche | Monat (Tab Dreh)", Bedienkennung.drehTab("ansicht_"))
    static let schalterDiagrammZeitraum = schalter("Zeitraum (Diagramm)", Bedienkennung.zeitraum(""))
    static let schalterVerlaufWert = schalter("Aufrufe | Follower (Diagramm)", Bedienkennung.verlaufWert(""))
    /// Was auf den Tabs zu sehen sein kann (Weg 4 schaltet dort alle, die gerade da sind).
    static let schalterTabs = [
        schalterRhythmusAnsicht, schalterRhythmusZeitraum, schalterDrehAnsicht,
    ]
    /// Die Schalter auf der Seite Verlauf (Auftrag UE: `schalterImVerlauf`).
    static let schalterVerlauf = [schalterVerlaufWert, schalterDiagrammZeitraum]
    /// Alle Schalter, die der Rundgang erreichen soll (der Bericht nennt, welche er nicht erreicht hat).
    static let alleSchalter = [schalterFilmModus, schalterKameraAufloesung, schalterSchnittTakes]
        + schalterTabs + schalterVerlauf
    /// Schalter, zu denen der Rundgang keinen Weg geht (Blätter zum Ändern, Plan-Editor, Plan-Seiten, Zeilen im Kamera-Blatt);
    /// sie stehen im Bericht als offen.
    static let schalterOhneWeg = [
        "Ändern-Blätter (4)", "Plan-Editor (2)", "Plan-Seiten", "Kamera-Blatt: vorn/hinten und die übrigen Zeilen",
        // `AppZustand.archivArten`: Die App kennt noch keine Clips und Sounds, und mit nur einer Art zeigt das Archiv keinen Schalter.
        "Archiv: Videos | Clips | Sounds (kommt erst, wenn es Clips oder Sounds gibt)",
    ]

    // MARK: Dashboard: Rhythmus

    static let verlaufKnopf = RundgangStelle(absicht: "„Verlauf“ (Zahlen im Dashboard)", kennung: Bedienkennung.verlaufKnopf)
    static let rhythmusReihe = RundgangStelle(
        absicht: "Eine Reihe im Rhythmus (Dashboard)", kennung: Bedienkennung.rhythmus("reihe_"), anfang: true)
    static let rhythmusNeu = RundgangStelle(
        absicht: "„Neues Video“ in der offenen Rhythmus-Reihe", kennung: Bedienkennung.rhythmus("neu_"), anfang: true)

    // MARK: Wege zurück (in dieser Reihenfolge versucht)

    static let zurueck = [
        RundgangStelle(absicht: "✕ im ⓘ-Fenster", kennung: Bedienkennung.infoZu),
        RundgangStelle(absicht: "Abbrechen (Bestätigung)", kennung: Bedienkennung.bestaetigungAbbrechen),
        RundgangStelle(absicht: "✕ im Blatt", kennung: Bedienkennung.blattSchliessen),
        RundgangStelle(absicht: "Fläche neben der Kanal-Pille", kennung: Bedienkennung.kanalZu),
        RundgangStelle(absicht: "„Fertig“ im Kamera-Blatt", kennung: Bedienkennung.aufnahme("kamera_blatt_zu")),
        // Während der Aufnahme gibt es oben kein Zurück: erst Stopp.
        filmStopp,
        RundgangStelle(absicht: "Zurück (Film-Seite)", kennung: Bedienkennung.film("schliessen")),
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
