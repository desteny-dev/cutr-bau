import XCTest

/// Vorführung (Aufträge D1 bis D3): bedient die App mit den erfundenen Beispiel-Daten, damit `app/ci.sh video`
/// die Bewegungen aufnehmen kann: Kanal-Pille wächst aus sich heraus · Hälfte „Follower“ (Linie) · Verlauf-Seite von rechts ·
/// Plattform-Filter · Tab Kanal mit Plattform-Wahl · langes Drücken hebt ein Format hervor (und wieder auf) ·
/// Archiv als Liste · Dreh: „Neues Video“ öffnen.
/// `app/ci.sh video` stoppt die Aufnahme spätestens nach 28 s.
///
/// Damit der Ablauf in die Zeit passt, sucht die Vorführung alle Stellen schon vor der Aufnahme (sie öffnet
/// dafür einmal die Kanal-Pille, die Seite Verlauf, die Seite eines Formats und besucht jeden Tab; dabei tippt sie auch die
/// Stellen an, die die Aufnahme nicht mehr schafft: Hälfte „Aufrufe“, Zeitraum, Liste/Raster der Vorschau) und tippt dann
/// nur noch auf Punkte. Ein Tipp kostet trotzdem etwa 1,6 s, weil der Bedien-Test nach jedem Tipp wartet, bis die App ruht;
/// darum höchstens 14 Tipps und fast keine Pausen.
///
/// Nach der Aufnahme legt sie echte Bildschirm-Fotos in denselben Ordner: `echt_dreh.png`, `echt_dreh_info.png`,
/// `echt_videos.png`, `echt_format.png`, `echt_kanal.png`, `echt_verlauf.png`, `echt_dashboard_instagram.png`,
/// `echt_dashboard.png`, `echt_dashboard_unten.png`, `echt_kanal_offen.png` (zum Vergleich mit den Bildern des Bilder-Tests).
///
/// Kein Prüf-Test: Fehlt ein Element, steht `CUTR_VORFUEHRUNG fehlt: <kennung>` im Log und in `fehlt.txt`,
/// und der Ablauf geht weiter (über die Beschriftung oder einen Ersatz-Punkt, vermerkt in `ersatz.txt`).
/// Die Kennungen stehen nur in `Bedienkennung` (`app/Cutr/Oberflaeche/Baukasten/Bedienkennung.swift`); die App setzt sie,
/// die Vorführung sucht mit denselben Namen. `baum_*.txt` zeigt, was der Bedien-Test auf dem Bildschirm sieht.
///
/// Zusammenspiel mit `app/ci.sh video` über leere Dateien im Ordner `VIDEO_ORDNER`:
/// `start` (die App steht, bitte aufnehmen) → `aufnahme` (die Aufnahme läuft) → `ende` (bitte stoppen).
@MainActor
final class Vorfuehrung: XCTestCase {

    func testAblauf() {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-beispiel"]
        app.launch()

        if !app.buttons.matching(identifier: Bedienkennung.tabDashboard).firstMatch.waitForExistence(timeout: 30) {
            melde("tab_dashboard (Start der App)")
        }
        pause(1.0)
        fenster = app.windows.firstMatch.frame

        // Alle Stellen vor der Aufnahme suchen; in der Aufnahme wird nur noch auf Punkte getippt.
        // Die Kennungen kommen aus `Bedienkennung` (dieselbe Datei wie in der App). Findet die Suche eine Kennung nicht,
        // steht sie in `fehlt.txt`; dann sucht die Vorführung über die Beschriftung, zuletzt über einen Ersatz-Punkt
        // (steht dann in `ersatz.txt`), damit das Video die Bewegung trotzdem zeigt.
        let tabDashboard = stelle(Bedienkennung.tabDashboard, in: app)
        let tabVideos = stelle(Bedienkennung.tabVideos, in: app)
        let tabDreh = stelle(Bedienkennung.tabDreh, in: app)
        let tabKanal = stelle(Bedienkennung.tabKanal, in: app)
        let kanalWahl = stelle(Bedienkennung.kanalWahl, in: app)
        baum(app, "baum_dashboard")
        let filterInstagram = stelle(
            Bedienkennung.plattformInstagram, in: app, beschriftung: "Instagram", ersatz: CGVector(dx: 0.46, dy: 0.195))
        let filterGesamt = stelle(
            Bedienkennung.plattformGesamt, in: app, beschriftung: "Gesamt", ersatz: CGVector(dx: 0.14, dy: 0.195))
        let verlaufKnopf = stelle(Bedienkennung.verlaufKnopf, in: app, ersatz: CGVector(dx: 0.93, dy: 0.235))

        // Die Kanal-Pille einmal durchspielen: Kanäle suchen, DESTENY wählen, die Pille wieder öffnen und Nathan suchen
        // (Nathan steht erst in der Liste, wenn DESTENY gewählt ist), zurück zu Nathan.
        tippe(kanalWahl, in: app, danach: 0.6)
        // Die Kanäle in der Pille haben Kennungen aus ihrer Kennung (nicht aus dem Namen): Es steht immer nur der andere Kanal dort.
        let anderer = [app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", Bedienkennung.kanalPraefix))]
        let desteny = stelle("kanal_eintrag_<Kennung> (DESTENY)", in: app, abfragen: anderer)
        _ = stelle(Bedienkennung.kanalHinzufuegen, in: app)
        tippe(desteny, in: app, danach: 0.8)
        tippe(kanalWahl, in: app, danach: 0.6)
        let nathan = stelle("kanal_eintrag_<Kennung> (Nathan)", in: app, abfragen: anderer)
        tippe(nathan, in: app, danach: 0.8)

        // Dashboard: die Seite Verlauf von rechts (Knopf in der Ecke der Zahlen-Box), ihr Zeitraum, zurück.
        tippe(verlaufKnopf, in: app, danach: 0.8)
        baum(app, "baum_verlauf")
        let zeitraum = stelle(Bedienkennung.zeitraum30Tage, in: app, beschriftung: "30 T", ersatz: CGVector(dx: 0.37, dy: 0.2))
        let zurueck = stelle(
            "zurueck", in: app, abfragen: [app.navigationBars.buttons], ersatz: CGVector(dx: 0.09, dy: 0.09))
        tippe(zeitraum, in: app, danach: 0.6)
        foto("echt_verlauf")
        tippe(zurueck, in: app, danach: 0.8)

        // Archiv: Wo stehen Liste und Raster? Dann Dreh: die erste Zeile der Format-Übersicht öffnet die Seite des Formats.
        tippe(tabVideos, in: app, danach: 0.8)
        baum(app, "baum_archiv")
        // D10: ein Umschalter Liste/Kacheln oben neben der Suche; erster Tipp zeigt die Liste, zweiter wieder die Kacheln.
        let videosListe = stelle(Bedienkennung.archivDarstellung, in: app, ersatz: CGVector(dx: 0.9, dy: 0.12))
        let videosRaster = videosListe
        tippe(tabDreh, in: app, danach: 0.8)
        let kachel = stelle(
            "dreh_tab_format_<Name> (Zeile)", in: app,
            abfragen: [app.descendants(matching: .any).matching(
                NSPredicate(format: "identifier BEGINSWITH %@", Bedienkennung.drehTab("format_")))],
            ersatz: CGVector(dx: 0.5, dy: 0.6))
        tippe(kachel, in: app, danach: 0.8)
        baum(app, "baum_format")
        tippe(zurueck, in: app, danach: 0.8)

        // Kanal: ein Video öffnet seine Seite (Foto), dann Plattform wählen, ein Video lange drücken (das Format wird hervorgehoben), noch einmal (aufgehoben).
        tippe(tabKanal, in: app, danach: 0.8)
        baum(app, "baum_kanal")
        let kanalTikTok = stelle(Bedienkennung.kanalTikTok, in: app, ersatz: CGVector(dx: 0.4, dy: 0.15))
        let kanalInstagram = stelle(Bedienkennung.kanalInstagram, in: app, ersatz: CGVector(dx: 0.3, dy: 0.15))
        tippe(kanalTikTok, in: app, danach: 0.6)
        let video = stelle(
            "video_<Titel> (Feld)", in: app,
            abfragen: [app.descendants(matching: .any).matching(
                NSPredicate(format: "identifier BEGINSWITH %@", Bedienkennung.videoPraefix))],
            ersatz: CGVector(dx: 0.2, dy: 0.5))
        tippe(video, in: app, danach: 0.8)
        baum(app, "baum_video")
        foto("echt_video")
        tippe(zurueck, in: app, danach: 0.8)
        tippe(kanalInstagram, in: app, danach: 0.6)

        // Dreh: Wo stehen das ⓘ, die Formate der Auswahl und die Knöpfe?
        tippe(tabDreh, in: app, danach: 0.8)
        baum(app, "baum_dreh")
        let drehInfo = stelle(
            Bedienkennung.info("dreh"), in: app, beschriftung: "Was die Zeichen bedeuten", ersatz: CGVector(dx: 0.9, dy: 0.25))
        let drehNeu = stelle(Bedienkennung.drehTab("neu"), in: app, beschriftung: "Neues Video", ersatz: CGVector(dx: 0.5, dy: 0.17))
        tippe(tabDashboard, in: app, danach: 0.8)

        marke("start")
        warteAufAufnahme()
        pause(0.2)

        // 1 · Die Kanal-Pille wächst aus sich heraus und schließt sich wieder (2 Tipps).
        tippe(kanalWahl, in: app, danach: 0.5)
        tippe(kanalWahl, in: app, danach: 0.2)

        // 2 · Zahlen: der Knopf in der Ecke der Box öffnet die Seite Verlauf, zurück.
        tippe(verlaufKnopf, in: app, danach: 0.4)
        tippe(zurueck, in: app, danach: 0.2)

        // 3 · Der Plattform-Filter: Instagram. Alle Zahlen und die Listen darunter wechseln mit.
        tippe(filterInstagram, in: app, danach: 0.4)

        // 4 · Tab Kanal: Plattform wählen, ein Video lange drücken (Format hervorgehoben: Rahmen und Leiste unten), aufheben.
        tippe(tabKanal, in: app, danach: 0.1)
        tippe(kanalTikTok, in: app, danach: 0.3)
        if let video {
            punkt(video, in: app).press(forDuration: 0.7)
            pause(0.6)
            punkt(video, in: app).press(forDuration: 0.7)
            pause(0.2)
        }

        // 5 · Videos als Liste.
        tippe(tabVideos, in: app, danach: 0.1)
        tippe(videosListe, in: app, danach: 0.4)

        // 6 · Dreh: „Neues Video“ (das Blatt kommt von unten).
        tippe(tabDreh, in: app, danach: 0.1)
        tippe(drehNeu, in: app, danach: 0.3)

        marke("ende")
        // `app/ci.sh video` stoppt die Aufnahme etwa 1 s nach „ende“; erst danach die Bildschirm-Fotos.
        pause(2.5)

        // Echte Bildschirm-Fotos. „Neues Video“ hat das Blatt geöffnet: schließen (es entsteht nichts).
        tippe(stelle(Bedienkennung.blattSchliessen, in: app), in: app, danach: 0.8)
        foto("echt_dreh")
        tippe(drehInfo, in: app, danach: 0.8)
        foto("echt_dreh_info")
        tippe(stelle(Bedienkennung.infoZu, in: app), in: app, danach: 0.6)
        tippe(tabVideos, in: app, danach: 1.0)
        tippe(videosRaster, in: app, danach: 0.8)
        foto("echt_videos")
        tippe(tabDreh, in: app, danach: 0.8)
        tippe(kachel, in: app, danach: 1.0)
        foto("echt_format")
        tippe(zurueck, in: app, danach: 0.6)
        tippe(tabKanal, in: app, danach: 1.0)
        foto("echt_kanal")
        tippe(tabDashboard, in: app, danach: 0.6)
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        pause(0.8)
        foto("echt_dashboard_instagram")
        tippe(filterGesamt, in: app, danach: 0.8)
        foto("echt_dashboard")
        // Ganz nach unten: Die letzte Zeile muss über der Leiste stehen.
        app.swipeUp(velocity: .fast)
        app.swipeUp(velocity: .fast)
        pause(1.0)
        foto("echt_dashboard_unten")
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        pause(0.8)
        tippe(kanalWahl, in: app, danach: 1.0)
        foto("echt_kanal_offen")
        tippe(kanalWahl, in: app, danach: 0.8)
    }

    // MARK: - Bedienen

    /// Fläche des Fensters (Punkte); für die Ersatz-Punkte.
    private var fenster = CGRect(x: 0, y: 0, width: 440, height: 956)

    private func mitte(_ flaeche: CGRect) -> CGPoint {
        CGPoint(x: flaeche.midX, y: flaeche.midY)
    }

    /// Sucht ein Element und liefert die Mitte seiner Fläche (Punkte auf dem Bildschirm). Nur der erste Treffer zählt.
    /// 1 · über die Kennung (`kennung`, auch als Name in `fehlt.txt`) oder die eigenen `abfragen`,
    /// 2 · fehlt sie nach der Wartezeit: Meldung in `fehlt.txt` und Suche über die Beschriftung eines Knopfs
    ///     (`beschriftung`, mit `enthaelt` als Teilwort),
    /// 3 · fehlt auch die: Ersatz-Punkt (Anteil der Fenstergröße), vermerkt in `ersatz.txt`.
    private func stelle(
        _ kennung: String,
        in app: XCUIApplication,
        abfragen: [XCUIElementQuery]? = nil,
        beschriftung: String? = nil,
        enthaelt: Bool = false,
        ersatz: CGVector? = nil,
        warten: TimeInterval = 1.5
    ) -> CGPoint? {
        let erste: [XCUIElement]
        if let abfragen {
            erste = abfragen.map { $0.firstMatch }
        } else {
            erste = [
                app.buttons.matching(identifier: kennung).firstMatch,
                app.descendants(matching: .any).matching(identifier: kennung).firstMatch,
            ]
        }
        var rest = warten
        while true {
            for element in erste where element.exists {
                return mitte(element.frame)
            }
            if rest <= 0 {
                break
            }
            pause(0.2)
            rest -= 0.2
        }
        melde(kennung)
        if let beschriftung {
            let muster = enthaelt ? "label CONTAINS %@" : "label == %@"
            let knopf = app.buttons.matching(NSPredicate(format: muster, beschriftung)).firstMatch
            if knopf.exists {
                vermerke("\(kennung): gefunden über die Beschriftung „\(beschriftung)“")
                return mitte(knopf.frame)
            }
        }
        if let ersatz {
            let punkt = CGPoint(x: fenster.minX + ersatz.dx * fenster.width, y: fenster.minY + ersatz.dy * fenster.height)
            vermerke("\(kennung): Ersatz-Punkt \(Int(punkt.x)),\(Int(punkt.y)) (\(ersatz.dx), \(ersatz.dy) des Fensters)")
            return punkt
        }
        return nil
    }

    /// Ein Punkt auf dem Bildschirm. Ein Tipp auf den Punkt braucht keine Suche und geht auch, wenn Glas über dem Element liegt.
    private func punkt(_ stelle: CGPoint, in app: XCUIApplication) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
            .withOffset(CGVector(dx: stelle.x, dy: stelle.y))
    }

    private func tippe(_ stelle: CGPoint?, in app: XCUIApplication, danach: TimeInterval) {
        guard let stelle else { return }
        punkt(stelle, in: app).tap()
        pause(danach)
    }

    private func pause(_ sekunden: TimeInterval) {
        Thread.sleep(forTimeInterval: sekunden)
    }

    /// Legt den Baum der Elemente, wie der Bedien-Test ihn sieht, als `<name>.txt` in den Ordner (zur Ursachen-Suche,
    /// wenn die Vorführung etwas nicht findet).
    private func baum(_ app: XCUIApplication, _ name: String) {
        guard let ordner else { return }
        try? app.debugDescription.write(to: ordner.appendingPathComponent(name + ".txt"), atomically: true, encoding: .utf8)
    }

    // MARK: - Zusammenspiel mit app/ci.sh video

    private var ordner: URL? {
        guard let pfad = ProcessInfo.processInfo.environment["VIDEO_ORDNER"], !pfad.isEmpty else { return nil }
        return URL(fileURLWithPath: pfad, isDirectory: true)
    }

    /// Legt eine leere Datei als Zeichen für `app/ci.sh video` ab.
    private func marke(_ name: String) {
        guard let ordner else { return }
        try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        try? Data().write(to: ordner.appendingPathComponent(name))
    }

    /// Legt ein Foto des ganzen Bildschirms (mit Statusbereich) als `<name>.png` in den Ordner.
    private func foto(_ name: String) {
        guard let ordner else { return }
        let daten = XCUIScreen.main.screenshot().pngRepresentation
        try? daten.write(to: ordner.appendingPathComponent(name + ".png"))
    }

    /// Wartet höchstens 20 s, bis `app/ci.sh video` meldet, dass die Aufnahme läuft. Ohne `VIDEO_ORDNER` (in Xcode) gar nicht.
    private func warteAufAufnahme() {
        guard let ordner else { return }
        let datei = ordner.appendingPathComponent("aufnahme").path
        for _ in 0..<200 {
            if FileManager.default.fileExists(atPath: datei) { return }
            pause(0.1)
        }
    }

    /// Ein Element fehlt: ins Log und in `fehlt.txt` schreiben, weitermachen.
    private func melde(_ kennung: String) {
        print("CUTR_VORFUEHRUNG fehlt: \(kennung)")
        haengeAn(kennung, an: "fehlt.txt")
    }

    /// Die Vorführung hat sich anders geholfen (Beschriftung, Ersatz-Punkt): in `ersatz.txt`.
    private func vermerke(_ text: String) {
        print("CUTR_VORFUEHRUNG ersatz: \(text)")
        haengeAn(text, an: "ersatz.txt")
    }

    private func haengeAn(_ zeile: String, an name: String) {
        guard let ordner else { return }
        let datei = ordner.appendingPathComponent(name)
        let bisher = (try? String(contentsOf: datei, encoding: .utf8)) ?? ""
        try? (bisher + zeile + "\n").write(to: datei, atomically: true, encoding: .utf8)
    }
}
