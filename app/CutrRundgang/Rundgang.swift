import XCTest

/// Der Rundgang (Auftrag RG): bedient die echte App im Simulator wie ein Mensch. Leerer Speicher, keine Beispiel-Daten, kein
/// echter Server (Start-Schalter `-rundgang`, nur im Debug-Bau: örtliches Test-Konto, nachgebauter Server im Speicher). Er tippt,
/// wartet, liest und macht nach jedem Schritt ein Bildschirmfoto. Rot wird er, wenn ein Weg nicht weitergeht, ein Knopf nichts
/// bewirkt oder etwas zu lange dauert.
///
/// Die Wege (Reihenfolge hier: 1, 3a, 2, 3b, 5, 4, damit die Neustarts auf den Daten der Wege davor aufbauen):
/// 1 · Erster Start → Kanal → Format → Video → Plan → drehen → stoppen → Take ansehen → Schneiden → Film sichern (Fotos des Simulators).
/// 2 · Dasselbe ohne Plan: drei Aufnahmen, danach alle drei im Film.
/// 3 · App nach dem Schnitt (3a) und mitten im Dreh (3b) beenden und neu öffnen: alles ist noch da.
/// 4 · Dashboard, Dreh, Archiv, Kanal, Konto: jedes Ziel antippen; es muss etwas tun; von jeder Seite gibt es einen Weg zurück.
/// 5 · Dreh-Seite: jeder Griff in beide Richtungen, Kamera wechseln, Texteinstellungen, Seite verlassen und zurück.
///
/// Ergebnis im Ordner `RUNDGANG_ORDNER` (`app/ci.sh rundgang` setzt `_lauf/rundgang/`): nummerierte Fotos `NNN_wegX_schritt.png`,
/// bei Fehlern `…_baum.txt` (was der Bedien-Test sah) und `rundgang.md` (Weg, Schritt, Dauer, gut/nicht, was fehlte). Ein Weg,
/// der nicht weitergeht, bricht nur sich selbst ab; der nächste Weg beginnt mit einem Neustart der App.
/// Was der Rundgang sucht, steht nur in `RundgangZiele.swift` (Kennungen aus `Bedienkennung`); hier steht nur die Absicht.
@MainActor
final class Rundgang: XCTestCase {

    /// Höchstens so lange (s) läuft der ganze Rundgang: `RUNDGANG_FRIST` aus `app/ci.sh rundgang` (Rest der 12 Minuten), sonst 600.
    /// Danach beginnt kein Weg mehr; `app/ci.sh rundgang` bricht nach 12 Minuten hart ab.
    private var gesamtFrist: TimeInterval {
        let wert = TimeInterval(ProcessInfo.processInfo.environment["RUNDGANG_FRIST"] ?? "") ?? 600
        return min(max(wert, 120), 600)
    }

    private lazy var app = XCUIApplication()
    private lazy var springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private var beginn = Date()
    private var wegNummer = "0"
    private var nummer = 0
    private var zeilen: [RundgangZeile] = []
    private var wege: [RundgangWeg] = []
    /// Ein Satz, den ein gelungener Schritt im Bericht dazuschreibt (z. B. „Plan kam nach 4 s“).
    private var vermerk = ""
    /// Wie viele Takes Weg 2 gesehen hat (für den Neustart mitten im Dreh).
    private var takesNachWeg2 = 0

    func testRundgang() {
        continueAfterFailure = true
        executionTimeAllowance = 660
        beginn = Date()
        schreibeBericht()

        weg("1", "Erster Start bis zum gesicherten Film (mit Plan)", mindestens: 120) { try wegMitPlan() }
        weg("3a", "App nach dem Schnitt beenden und neu öffnen", mindestens: 40) { try wegNeustartNachSchnitt() }
        weg("2", "Ohne Plan: drei Aufnahmen, alle drei im Film", mindestens: 90) { try wegOhnePlan() }
        weg("3b", "App mitten im Dreh beenden und neu öffnen", mindestens: 60) { try wegNeustartImDreh() }
        weg("5", "Dreh-Seite: Griffe, Kamera, Text, verlassen und zurück", mindestens: 60) { try wegDrehSeite() }
        weg("4", "Jedes Ziel tut etwas, jede Seite hat einen Weg zurück", mindestens: 40) { try wegAlleZiele() }

        schreibeBericht()
        for w in wege where !w.gut {
            XCTFail("Weg \(w.nummer) (\(w.titel)): \(w.ergebnis)")
        }
    }

    // MARK: - Weg 1

    private func wegMitPlan() throws {
        try schritt("Erster Start mit leerem Speicher") {
            starte(frisch: true)
            guard warte(30, { self.da(RundgangZiele.email) || self.da(RundgangZiele.tabDashboard) }) else {
                throw fehlt(RundgangZiele.email)
            }
            if da(RundgangZiele.tabDashboard) {
                throw RundgangFehler(
                    gesucht: RundgangZiele.email.beschreibung + " – nach dem Leeren muss die Anmeldung kommen",
                    stattdessen: sichtbar())
            }
        }
        try schritt("Anmelden mit dem Test-Konto") { try anmelden() }
        try schritt("Kanal anlegen") {
            try tippe(RundgangZiele.kanalNeu)
            try schreibe(RundgangZiele.kanalName, in: RundgangZiele.kanalNameFeld)
            try tippe(RundgangZiele.kanalYouTube)
            try tippe(RundgangZiele.kanalAnlegen)
            try warteWeg(RundgangZiele.kanalAnlegen, frist: 15)
        }
        try schritt("Format anlegen") {
            try tabGrundansicht(RundgangZiele.tabDreh)
            if warte(3, { self.da(RundgangZiele.neuesFormat) }) {
                try tippe(RundgangZiele.neuesFormat)
            } else {
                vermerk = "Eingang „Neues Format“ fehlt im Tab Dreh; über „Neues Video“ → „Neues Format“."
                try tippe(RundgangZiele.neuesVideo)
                try tippe(RundgangZiele.feldNeuesFormat)
            }
            try schreibe(RundgangZiele.formatName, in: RundgangZiele.formatNameFeld)
            try schreibe(RundgangZiele.formatKuerzel, in: RundgangZiele.formatKuerzelFeld)
            try tippe(RundgangZiele.formatAnlegen)
            try warteWeg(RundgangZiele.formatAnlegen, frist: 15)
        }
        try schritt("Video anlegen („Erst planen“)") {
            try neuesVideo(RundgangZiele.videoMitPlan, planen: true)
            try warteAuf(RundgangZiele.planThemaFeld, frist: 15)
        }
        // Den Plan von Hand gibt es nicht (berichte/RG_SACKGASSEN.md). Der Schritt bleibt im Bericht rot; der Weg geht mit
        // dem Plan von „Claude“ weiter (der nachgebaute Server spielt Claude).
        try schritt("Plan von Hand schreiben", weich: true) {
            try warteAuf(RundgangZiele.planVonHand, frist: 2)
        }
        try schritt("Plan von Claude (nachgebauter Server)") {
            let start = Date()
            try schreibe(RundgangZiele.planThema, in: RundgangZiele.planThemaFeld)
            try tippe(RundgangZiele.planHaupt)
            try warteAuf(RundgangZiele.planAntwort, frist: 60)
            vermerk = "Antwort nach \(Int(Date().timeIntervalSince(start))) s."
            try tippe(RundgangZiele.planHaupt)
            try warteAuf(RundgangZiele.planKopf, frist: 15)
        }
        try schritt("Zurück zur Video-Seite") { try zurueckBis(RundgangZiele.videoDrehen) }
        try schritt("Drehen öffnen") {
            try tippe(RundgangZiele.videoDrehen)
            try warteStartBereit()
        }
        try schritt("Aufnehmen und stoppen") { try aufnehmen(sekunden: 8) }
        try schritt("Dreh beenden") { try drehBeenden() }
        try schritt("Take ansehen") {
            try zurVideoSeite(RundgangZiele.videoMitPlan)
            try tippe(RundgangZiele.videoTakes, frist: 30)
            try tippe(RundgangZiele.takeZeile, frist: 15)
            guard warte(10, { RundgangZiele.takeVorschau.contains { self.da($0) } }) else {
                throw fehlt(RundgangZiele.takeVorschau[2])
            }
        }
        try schritt("Zurück aus der Vorschau") {
            if da(RundgangZiele.blattZu) { try tippe(RundgangZiele.blattZu) }
            try zurueckBis(RundgangZiele.videoSchneiden)
        }
        try schritt("Schneiden") {
            try tippe(RundgangZiele.videoSchneiden)
            try warteAuf(RundgangZiele.schnittFilm, frist: 30)
        }
        try schritt("Film sichern (Fotos des Simulators)") { try filmSichern() }
    }

    // MARK: - Weg 3a

    private func wegNeustartNachSchnitt() throws {
        try schritt("App beenden und neu öffnen") {
            starte(frisch: false)
            guard warte(30, { self.da(RundgangZiele.tabDashboard) || self.da(RundgangZiele.email) }) else {
                throw fehlt(RundgangZiele.tabDashboard)
            }
            if da(RundgangZiele.email) {
                throw RundgangFehler(gesucht: RundgangZiele.tabDashboard.beschreibung + " ohne neue Anmeldung", stattdessen: sichtbar())
            }
        }
        try schritt("Video mit Plan noch da") { try oeffneVideo(RundgangZiele.videoMitPlan) }
        try schritt("Schnitt und Film noch da") {
            try tippe(RundgangZiele.videoSchneiden, frist: 20)
            try warteAuf(RundgangZiele.schnittFilm, frist: 30)
        }
    }

    // MARK: - Weg 2

    private func wegOhnePlan() throws {
        try schritt("Neues Video „Direkt drehen“") {
            try startBereit()
            try neuesVideo(RundgangZiele.videoOhnePlan, planen: false)
            try warteStartBereit()
        }
        for runde in 1...3 {
            try schritt("Aufnahme \(runde) von 3") { try aufnehmen(sekunden: 3) }
        }
        try schritt("Dreh beenden") { try drehBeenden() }
        try schritt("Video-Seite zeigt Takes und Schneiden") {
            try zurVideoSeite(RundgangZiele.videoOhnePlan)
            try warteAuf(RundgangZiele.videoSchneiden, frist: 20)
        }
        try schritt("Alle drei Takes in der Liste") {
            try tippe(RundgangZiele.videoTakes, frist: 10)
            _ = warte(15) { self.anzahl(RundgangZiele.takeZeile) >= 3 }
            takesNachWeg2 = anzahl(RundgangZiele.takeZeile)
            vermerk = "\(takesNachWeg2) Takes."
            if takesNachWeg2 < 3 {
                throw RundgangFehler(
                    gesucht: "3 × " + RundgangZiele.takeZeile.beschreibung,
                    stattdessen: "\(takesNachWeg2) Takes; " + sichtbar())
            }
            try zurueckBis(RundgangZiele.videoSchneiden)
        }
        try schritt("Alle drei im Film") {
            try tippe(RundgangZiele.videoSchneiden)
            try warteAuf(RundgangZiele.schnittFilm, frist: 30)
            try filmSichern()
        }
    }

    // MARK: - Weg 3b

    private func wegNeustartImDreh() throws {
        try schritt("Dreh öffnen und Aufnahme starten") {
            try startBereit()
            try oeffneVideo(RundgangZiele.videoOhnePlan)
            try tippe(RundgangZiele.videoDrehen)
            try warteStartBereit()
            try tippe(RundgangZiele.drehStart)
            guard warte(15, { self.da(RundgangZiele.drehWeiter) }) else { throw fehlt(RundgangZiele.drehWeiter) }
            Thread.sleep(forTimeInterval: 3)
        }
        try schritt("App mitten in der Aufnahme beenden und neu öffnen") {
            starte(frisch: false)
            guard warte(30, { self.da(RundgangZiele.tabDashboard) || self.da(RundgangZiele.drehStart) }) else {
                throw fehlt(RundgangZiele.tabDashboard)
            }
            if da(RundgangZiele.email) {
                throw RundgangFehler(gesucht: RundgangZiele.tabDashboard.beschreibung + " ohne neue Anmeldung", stattdessen: sichtbar())
            }
            // Öffnet die App wieder auf der Dreh-Seite, ist das in Ordnung; der Rundgang verlässt sie über „Dreh beenden“.
            if warte(2, { self.da(RundgangZiele.optionen) }) {
                vermerk = "Nach dem Neustart stand wieder die Dreh-Seite da."
                try drehBeenden()
            }
        }
        try schritt("Video und Takes noch da") {
            try oeffneVideo(RundgangZiele.videoOhnePlan)
            try tippe(RundgangZiele.videoTakes, frist: 20)
            _ = warte(10) { self.anzahl(RundgangZiele.takeZeile) >= max(1, self.takesNachWeg2) }
            let jetzt = anzahl(RundgangZiele.takeZeile)
            vermerk = "Vorher \(takesNachWeg2) Takes, nach dem Neustart \(jetzt)."
            if jetzt < max(1, takesNachWeg2) {
                throw RundgangFehler(
                    gesucht: "mindestens \(max(1, takesNachWeg2)) × " + RundgangZiele.takeZeile.beschreibung,
                    stattdessen: "\(jetzt) Takes; " + sichtbar())
            }
            try zurueckBis(RundgangZiele.videoDrehen)
        }
        try schritt("Dreh geht nach dem Neustart wieder auf") {
            try tippe(RundgangZiele.videoDrehen)
            try warteStartBereit()
            if da(RundgangZiele.drehMeldung) { vermerk = "Hinweis: " + finde(RundgangZiele.drehMeldung).label }
            try drehBeenden()
        }
    }

    // MARK: - Weg 5

    private func wegDrehSeite() throws {
        try schritt("Dreh-Seite öffnen") {
            try startBereit()
            try neuesVideo(RundgangZiele.videoDrehSeite, planen: false)
            try warteStartBereit()
        }
        for griff in RundgangZiele.griffe {
            try schritt(griff.absicht + ": beide Richtungen", weich: true) { try ziehe(griff) }
        }
        try schritt("Kamera wechseln (hinten, vorn)", weich: true) {
            try oeffneOptionen()
            try waehle(RundgangZiele.kameraHinten)
            try waehle(RundgangZiele.kameraVorn)
        }
        try schritt("Text: Frei, Ablesen, drei Schriftgrößen", weich: true) {
            try oeffneOptionen()
            try waehle(RundgangZiele.textFrei)
            try waehle(RundgangZiele.textAblesen)
            for stufe in [0, 2, 1] { try waehle(RundgangZiele.schrift(stufe)) }
        }
        try schritt("Menü schließen") {
            try oeffneOptionen()
            try tippe(RundgangZiele.optionenZu)
            try warteWeg(RundgangZiele.optionenAnsicht, frist: 5)
        }
        try schritt("Seite verlassen") { try drehBeenden() }
        try schritt("Zurück auf die Dreh-Seite") {
            try zurVideoSeite(RundgangZiele.videoDrehSeite)
            try tippe(RundgangZiele.videoDrehen)
            try warteStartBereit()
            try drehBeenden()
        }
    }

    // MARK: - Weg 4

    private struct RundgangSeite {
        let name: String
        let oeffnen: @MainActor () throws -> Void
    }

    private func wegAlleZiele() throws {
        try schritt("App bereit") { try startBereit() }
        let seiten = [
            RundgangSeite(name: "Dashboard") { try self.tabGrundansicht(RundgangZiele.tabDashboard) },
            RundgangSeite(name: "Dreh") { try self.tabGrundansicht(RundgangZiele.tabDreh) },
            RundgangSeite(name: "Archiv") { try self.tabGrundansicht(RundgangZiele.tabArchiv) },
            RundgangSeite(name: "Kanal") { try self.tabGrundansicht(RundgangZiele.tabKanal) },
            RundgangSeite(name: "Konto") {
                try self.tabGrundansicht(RundgangZiele.tabDashboard)
                try self.tippe(RundgangZiele.konto)
            },
        ]
        for (index, seite) in seiten.enumerated() {
            // Die Zeit, die bleibt, teilt sich auf die Seiten, die noch kommen.
            let budget = (restzeit - 15) / Double(seiten.count - index)
            if budget < 8 {
                try schritt("Seite \(seite.name)", weich: true) {
                    throw RundgangFehler(gesucht: "Zeit für die Seite \(seite.name)", stattdessen: "Rundgang-Frist fast vorbei")
                }
                continue
            }
            try alleZiele(auf: seite, budget: budget)
        }
    }

    /// Tippt jedes Ziel einer Seite an (höchstens 12 und höchstens `budget` Sekunden): Es muss den Bildschirm ändern, und von dort
    /// muss ein Weg zurück führen. Ändert ein Tipp nur die Seite selbst (Umschalter, Filter), gibt es nichts zurückzugehen.
    private func alleZiele(auf seite: RundgangSeite, budget: TimeInterval) throws {
        let ende = Date().addingTimeInterval(budget)
        var ohneWirkung: [String] = []
        var ohneZurueck: [String] = []
        var angetippt = 0
        var nichtGeschafft = 0
        try schritt("Seite \(seite.name) öffnen", weich: true) {
            try seite.oeffnen()
            Thread.sleep(forTimeInterval: 0.8)
        }
        var basis = signatur()
        let ziele = zieleAufDemBildschirm()
        for kennung in ziele.prefix(12) {
            if Date() > ende {
                nichtGeschafft += 1
                continue
            }
            let element = app.descendants(matching: .any).matching(identifier: kennung).firstMatch
            guard element.exists, element.isHittable else { continue }
            element.tap()
            angetippt += 1
            Thread.sleep(forTimeInterval: 0.8)
            erlaubeSystemFragen()
            if app.state != .runningForeground {
                // Ein Link nach außen hat die App verlassen: Das war eine Wirkung; zurück in die App.
                app.activate()
                Thread.sleep(forTimeInterval: 1)
                continue
            }
            let nach = signatur()
            if nach == basis {
                ohneWirkung.append(kennung)
                continue
            }
            switch zurueckZu(basis) {
            case .zurueck:
                break
            case .anOrt:
                basis = signatur()
            case .feststeckend:
                ohneZurueck.append(kennung)
                if !tabsErreichbar() { starte(frisch: false) }
                _ = warte(20) { self.da(RundgangZiele.tabDashboard) }
                try? seite.oeffnen()
                Thread.sleep(forTimeInterval: 0.8)
                basis = signatur()
            }
        }
        try schritt("Seite \(seite.name): jedes Ziel tut etwas", weich: true) {
            vermerk = "\(angetippt) von \(ziele.count) Zielen angetippt" + (nichtGeschafft > 0 ? ", \(nichtGeschafft) aus Zeitgründen nicht." : ".")
            if !ohneWirkung.isEmpty {
                throw RundgangFehler(
                    gesucht: "eine Wirkung nach dem Tipp auf " + ohneWirkung.joined(separator: ", "),
                    stattdessen: "der Bildschirm blieb gleich")
            }
        }
        try schritt("Seite \(seite.name): von jeder Unterseite zurück", weich: true) {
            if !ohneZurueck.isEmpty {
                throw RundgangFehler(
                    gesucht: "einen Weg zurück (✕, Abbrechen, Zurück) nach dem Tipp auf " + ohneZurueck.joined(separator: ", "),
                    stattdessen: "keiner führte zur Seite \(seite.name) zurück")
            }
        }
    }

    private enum RundgangRueckweg { case zurueck, anOrt, feststeckend }

    /// Versucht höchstens viermal, mit einem sichtbaren Weg zurück die Seite mit der `basis` zu erreichen.
    private func zurueckZu(_ basis: Set<String>) -> RundgangRueckweg {
        var versucht = false
        for _ in 0..<4 {
            if signatur() == basis { return .zurueck }
            if let stelle = RundgangZiele.zurueck.first(where: { da($0) }) {
                try? tippe(stelle, frist: 1)
            } else if let knopf = zurueckKnopf() {
                knopf.tap()
            } else if da(RundgangZiele.optionen) {
                // Die Dreh-Seite (ganzer Bildschirm): Ihr Weg zurück ist „Optionen“ → „Dreh beenden“.
                try? drehBeenden()
            } else {
                // Ohne Weg zurück: Blieben die Tabs erreichbar, änderte der Tipp nur die Seite selbst.
                return !versucht && tabsErreichbar() ? .anOrt : .feststeckend
            }
            versucht = true
            Thread.sleep(forTimeInterval: 0.8)
        }
        return signatur() == basis ? .zurueck : .feststeckend
    }

    /// Der Zurück-Knopf oben links in der Navigationsleiste, wenn es einen gibt.
    private func zurueckKnopf() -> XCUIElement? {
        let leiste = app.navigationBars.firstMatch
        guard leiste.exists else { return nil }
        let knopf = leiste.buttons.firstMatch
        guard knopf.exists, knopf.isHittable, knopf.frame.minX < 80 else { return nil }
        return knopf
    }

    private func tabsErreichbar() -> Bool {
        let tab = finde(RundgangZiele.tabDashboard)
        return tab.exists && tab.isHittable
    }

    /// Alle Kennungen auf dem Bildschirm, die wie ein Ziel aussehen (Knopf, Zelle, Link, Schalter), ohne die Ausnahmen.
    private func zieleAufDemBildschirm() -> [String] {
        guard let wurzel = try? app.snapshot() else { return [] }
        let fenster = app.windows.firstMatch.frame
        var gefunden: [String] = []
        sammleZiele(wurzel, fenster: fenster, in: &gefunden)
        return gefunden
    }

    private func sammleZiele(_ knoten: any XCUIElementSnapshot, fenster: CGRect, in gefunden: inout [String]) {
        let arten: [XCUIElement.ElementType] = [.button, .cell, .link, .switch, .toggle]
        let kennung = knoten.identifier
        if arten.contains(knoten.elementType), !kennung.isEmpty, knoten.isEnabled, knoten.frame.intersects(fenster),
           !gefunden.contains(kennung), !RundgangZiele.nichtAntippen.contains(kennung),
           !RundgangZiele.nichtAntippenAnfang.contains(where: { kennung.hasPrefix($0) })
        {
            gefunden.append(kennung)
        }
        for kind in knoten.children { sammleZiele(kind, fenster: fenster, in: &gefunden) }
    }

    /// Was auf dem Bildschirm steht, als Menge: alle Kennungen, die gewählten mit „*“, die Titel der Navigationsleisten.
    private func signatur() -> Set<String> {
        guard let wurzel = try? app.snapshot() else { return [] }
        var menge = Set<String>()
        sammleSignatur(wurzel, in: &menge)
        return menge
    }

    private func sammleSignatur(_ knoten: any XCUIElementSnapshot, in menge: inout Set<String>) {
        if !knoten.identifier.isEmpty {
            menge.insert(knoten.identifier)
            if knoten.isSelected { menge.insert("*" + knoten.identifier) }
        }
        if knoten.elementType == .navigationBar { menge.insert("Titel:" + knoten.identifier) }
        for kind in knoten.children { sammleSignatur(kind, in: &menge) }
    }

    // MARK: - Bausteine der Wege

    private func starte(frisch: Bool) {
        app.terminate()
        app.launchArguments = frisch ? ["-rundgang", "-rundgang-frisch"] : ["-rundgang"]
        app.launch()
    }

    /// Für Wege nach einem Abbruch: Die App läuft, ist angemeldet und zeigt die Tabs; sonst neu starten (und anmelden).
    private func startBereit() throws {
        if app.state == .runningForeground, tabsErreichbar() { return }
        starte(frisch: false)
        guard warte(30, { self.da(RundgangZiele.tabDashboard) || self.da(RundgangZiele.email) }) else {
            throw fehlt(RundgangZiele.tabDashboard)
        }
        if da(RundgangZiele.email) { try anmelden() }
    }

    private func anmelden() throws {
        try schreibe(RundgangZiele.testEmail, in: RundgangZiele.email)
        try tippe(RundgangZiele.anmeldenWeiter)
        try schreibe(RundgangZiele.testCode, in: RundgangZiele.code, frist: 15)
        try tippe(RundgangZiele.anmeldenWeiter)
        try warteAuf(RundgangZiele.tabDashboard, frist: 30)
    }

    /// Ein Tab, zweimal getippt: Der zweite Tipp führt zur Grundansicht des Tabs.
    private func tabGrundansicht(_ tab: RundgangStelle) throws {
        try tippe(tab)
        try tippe(tab)
    }

    private func neuesVideo(_ titel: String, planen: Bool) throws {
        try tabGrundansicht(RundgangZiele.tabDreh)
        try tippe(RundgangZiele.neuesVideo)
        if warte(3, { self.da(RundgangZiele.feldFormat) }) {
            try tippe(RundgangZiele.feldFormat)
        } else {
            vermerk = "Format „\(RundgangZiele.formatName)“ nicht in der Wahl; „Ohne Format“."
            try tippe(RundgangZiele.feldOhneFormat)
        }
        try tippe(planen ? RundgangZiele.erstPlanen : RundgangZiele.direktDrehen)
        try schreibe(titel, in: RundgangZiele.videoTitelFeld, frist: 10)
        try tippe(RundgangZiele.videoAnlegen)
    }

    /// Öffnet die Seite eines Videos: erst im Tab Dreh, dann im Archiv (direkt oder über die Suche), dann im Tab Kanal.
    private func oeffneVideo(_ titel: String) throws {
        let video = RundgangZiele.video(titel)
        for tab in [RundgangZiele.tabDreh, RundgangZiele.tabArchiv, RundgangZiele.tabKanal] {
            try tabGrundansicht(tab)
            if warte(4, { self.da(video) }) {
                try tippe(video)
                try warteAuf(RundgangZiele.videoDrehen, frist: 10)
                return
            }
        }
        throw RundgangFehler(gesucht: video.beschreibung + " in Dreh, Archiv und Kanal", stattdessen: sichtbar())
    }

    /// Steht die Seite des Videos schon da, bleibt es dabei; sonst wird sie geöffnet.
    private func zurVideoSeite(_ titel: String) throws {
        if warte(3, { self.da(RundgangZiele.videoDrehen) && self.app.navigationBars[titel].exists }) { return }
        try oeffneVideo(titel)
    }

    /// Geht über die sichtbaren Wege zurück, bis `ziel` da ist (höchstens viermal).
    private func zurueckBis(_ ziel: RundgangStelle) throws {
        for _ in 0..<4 {
            if warte(1.5, { self.da(ziel) }) { return }
            if let stelle = RundgangZiele.zurueck.first(where: { da($0) }) {
                try tippe(stelle, frist: 1)
            } else if let knopf = zurueckKnopf() {
                knopf.tap()
                Thread.sleep(forTimeInterval: 0.6)
            } else {
                break
            }
        }
        try warteAuf(ziel, frist: 2)
    }

    // MARK: Dreh-Seite

    /// Die Dreh-Seite ist bereit: Start (oder nach einem Durchlauf Nochmal) steht da und lässt sich tippen.
    private func warteStartBereit() throws {
        let bereit = warte(40) {
            let start = self.finde(RundgangZiele.drehStart)
            if start.exists && start.isEnabled { return true }
            return self.da(RundgangZiele.drehNochmal) && !self.da(RundgangZiele.drehStopp)
        }
        if !bereit {
            let gesucht = da(RundgangZiele.drehVorbereiten) ? RundgangZiele.drehVorbereiten.absicht + " – nach 40 s noch immer" : ""
            throw RundgangFehler(gesucht: RundgangZiele.drehStart.beschreibung + " bereit " + gesucht, stattdessen: sichtbar())
        }
    }

    /// Start, warten bis die Aufnahme läuft, `sekunden` aufnehmen, Stopp (falls der Durchlauf nicht schon von selbst endete).
    private func aufnehmen(sekunden: TimeInterval) throws {
        try warteStartBereit()
        if da(RundgangZiele.drehStart) {
            try tippe(RundgangZiele.drehStart)
        } else {
            try tippe(RundgangZiele.drehNochmal)
        }
        // Erst der Countdown (nur Stopp), dann die Aufnahme: Weiter steht nur dort.
        guard warte(15, { self.da(RundgangZiele.drehWeiter) }) else { throw fehlt(RundgangZiele.drehWeiter) }
        Thread.sleep(forTimeInterval: sekunden)
        if da(RundgangZiele.drehStopp) { try tippe(RundgangZiele.drehStopp, frist: 2) }
        let danach = warte(15) {
            !self.da(RundgangZiele.drehStopp) && (self.da(RundgangZiele.drehStart) || self.da(RundgangZiele.drehNochmal))
        }
        if !danach {
            throw RundgangFehler(
                gesucht: "nach Stopp: " + RundgangZiele.drehStart.absicht + " oder " + RundgangZiele.drehNochmal.absicht,
                stattdessen: sichtbar())
        }
    }

    private func oeffneOptionen() throws {
        if da(RundgangZiele.optionenAnsicht) { return }
        try tippe(RundgangZiele.optionen)
        try warteAuf(RundgangZiele.optionenAnsicht, frist: 5)
    }

    private func drehBeenden() throws {
        try oeffneOptionen()
        try tippe(RundgangZiele.drehBeenden)
        try warteWeg(RundgangZiele.optionen, frist: 20)
        try warteAuf(RundgangZiele.tabDreh, frist: 10)
    }

    /// Tippt einen Platz eines Schalters im Menü und prüft, dass er danach gewählt ist.
    private func waehle(_ platz: RundgangStelle) throws {
        try tippe(platz, frist: 5)
        guard warte(4, { self.finde(platz).isSelected }) else {
            throw RundgangFehler(gesucht: platz.beschreibung + " gewählt", stattdessen: "nach dem Tipp nicht gewählt; " + sichtbar())
        }
    }

    /// Zieht einen Griff 80 pt nach unten, dann 160 pt nach oben; er muss beiden Richtungen folgen.
    private func ziehe(_ griff: RundgangStelle) throws {
        let element = try warteAuf(griff, frist: 5)
        for strecke in [80.0, -160.0] {
            let vorher = element.frame.midY
            let start = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.3, thenDragTo: start.withOffset(CGVector(dx: 0, dy: strecke)))
            Thread.sleep(forTimeInterval: 0.6)
            let nachher = element.frame.midY
            let gefolgt = strecke > 0 ? nachher > vorher + 5 : nachher < vorher - 5
            if !gefolgt {
                throw RundgangFehler(
                    gesucht: griff.beschreibung + (strecke > 0 ? " nach unten gezogen" : " nach oben gezogen"),
                    stattdessen: "Lage vorher \(Int(vorher)) pt, nachher \(Int(nachher)) pt")
            }
        }
    }

    // MARK: Film

    private func filmSichern() throws {
        let start = Date()
        try tippe(RundgangZiele.filmSichern)
        let ende = warte(150) { self.da(RundgangZiele.filmInFotos) || self.da(RundgangZiele.filmNochmal) }
        if !ende || da(RundgangZiele.filmNochmal) {
            throw RundgangFehler(gesucht: RundgangZiele.filmInFotos.beschreibung, stattdessen: sichtbar())
        }
        vermerk = "Film nach \(Int(Date().timeIntervalSince(start))) s in Fotos gesichert."
    }

    // MARK: - Suchen, Warten, Tippen

    private func abfrage(_ stelle: RundgangStelle, in basis: XCUIElementQuery) -> XCUIElementQuery {
        var teile = [
            stelle.anfang
                ? NSPredicate(format: "identifier BEGINSWITH %@", stelle.kennung)
                : NSPredicate(format: "identifier == %@", stelle.kennung)
        ]
        if let beschriftung = stelle.beschriftung { teile.append(NSPredicate(format: "label CONTAINS %@", beschriftung)) }
        for ohne in stelle.ohne { teile.append(NSPredicate(format: "identifier != %@", ohne)) }
        return basis.matching(NSCompoundPredicate(andPredicateWithSubpredicates: teile))
    }

    /// Das Element zu einer Stelle: zuerst ein Knopf oder Feld mit dieser Kennung, sonst irgendein Element.
    private func finde(_ stelle: RundgangStelle) -> XCUIElement {
        for basis in [app.buttons, app.textFields] {
            let treffer = abfrage(stelle, in: basis).firstMatch
            if treffer.exists { return treffer }
        }
        return abfrage(stelle, in: app.descendants(matching: .any)).firstMatch
    }

    private func da(_ stelle: RundgangStelle) -> Bool { finde(stelle).exists }

    private func anzahl(_ stelle: RundgangStelle) -> Int {
        abfrage(stelle, in: app.buttons).count
    }

    /// Fragt `bedingung` alle 0,25 s ab, höchstens `frist` Sekunden; beantwortet dabei Fragen des Systems (Rechte).
    private func warte(_ frist: TimeInterval, _ bedingung: () -> Bool) -> Bool {
        let ende = Date().addingTimeInterval(frist)
        var runde = 0
        while Date() < ende {
            if bedingung() { return true }
            runde += 1
            if runde % 8 == 0 { erlaubeSystemFragen() }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return bedingung()
    }

    @discardableResult
    private func warteAuf(_ stelle: RundgangStelle, frist: TimeInterval = 10) throws -> XCUIElement {
        guard warte(frist, { self.da(stelle) }) else { throw fehlt(stelle) }
        return finde(stelle)
    }

    /// Wartet, bis eine Stelle verschwunden ist (Blatt zu, Seite verlassen).
    private func warteWeg(_ stelle: RundgangStelle, frist: TimeInterval) throws {
        guard warte(frist, { !self.da(stelle) }) else {
            throw RundgangFehler(gesucht: "dass " + stelle.beschreibung + " verschwindet", stattdessen: sichtbar())
        }
    }

    private func tippe(_ stelle: RundgangStelle, frist: TimeInterval = 10) throws {
        let element = try warteAuf(stelle, frist: frist)
        _ = warte(3) { element.isHittable }
        // Liegt es unterhalb des Bildschirms (lange Liste), wie ein Mensch nach oben wischen.
        let hoehe = app.windows.firstMatch.frame.height
        for _ in 0..<4 where !element.isHittable && element.frame.minY > hoehe - 60 {
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.5)
        }
        if element.isHittable {
            element.tap()
        } else {
            // Glas oder eine Fläche darüber: auf die Mitte tippen.
            let flaeche = element.frame
            guard !flaeche.isEmpty else { throw fehlt(stelle) }
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: flaeche.midX, dy: flaeche.midY)).tap()
        }
        Thread.sleep(forTimeInterval: 0.4)
    }

    private func schreibe(_ text: String, in feld: RundgangStelle, frist: TimeInterval = 10) throws {
        try tippe(feld, frist: frist)
        if !warte(4, { self.app.keyboards.firstMatch.exists }) {
            vermerk = "Keine Bildschirm-Tastatur sichtbar; getippt wurde trotzdem."
        }
        app.typeText(text)
        Thread.sleep(forTimeInterval: 0.3)
    }

    /// Fragen des Systems (Kamera, Mikrofon, Fotos, lokales Netz) mit „Erlauben“ beantworten; `app/ci.sh rundgang` erteilt die
    /// Rechte vorher, das hier ist der Rückfall.
    private func erlaubeSystemFragen() {
        let frage = springboard.alerts.firstMatch
        guard frage.exists else { return }
        let worte = [
            "Allow", "Erlauben", "OK", "Allow Full Access", "Allow Access to All Photos", "Zugriff auf alle Fotos erlauben",
            "Allow While Using App", "Beim Verwenden der App erlauben",
        ]
        for wort in worte {
            let knopf = frage.buttons[wort]
            if knopf.exists {
                print("CUTR_RUNDGANG Systemfrage „\(frage.label)“ → \(wort)")
                knopf.tap()
                return
            }
        }
    }

    // MARK: - Fehler, Fotos, Bericht

    private func fehlt(_ stelle: RundgangStelle) -> RundgangFehler {
        RundgangFehler(gesucht: stelle.beschreibung, stattdessen: sichtbar())
    }

    /// Was stattdessen auf dem Bildschirm steht: die ersten Kennungen und Texte (für die Fehlermeldung).
    private func sichtbar() -> String {
        if app.state != .runningForeground { return "die App ist nicht im Vordergrund (Zustand \(app.state.rawValue))" }
        var teile: [String] = []
        let frage = springboard.alerts.firstMatch
        if frage.exists { teile.append("Systemfrage „\(frage.label)“") }
        if let wurzel = try? app.snapshot() { sammleSichtbar(wurzel, in: &teile) }
        return teile.isEmpty ? "(nichts erkennbar)" : teile.joined(separator: ", ")
    }

    private func sammleSichtbar(_ knoten: any XCUIElementSnapshot, in teile: inout [String]) {
        guard teile.count < 20 else { return }
        let kennung = knoten.identifier
        let text = String(knoten.label.prefix(40))
        let eintrag: String?
        if !kennung.isEmpty {
            eintrag = text.isEmpty ? kennung : kennung + " „" + text + "“"
        } else if !text.isEmpty, Self.textArten.contains(knoten.elementType) {
            eintrag = "„" + text + "“"
        } else {
            eintrag = nil
        }
        if let eintrag, !teile.contains(eintrag) { teile.append(eintrag) }
        for kind in knoten.children { sammleSichtbar(kind, in: &teile) }
    }

    /// Arten, deren Text auch ohne Kennung in der Fehlermeldung steht.
    private static let textArten: [XCUIElement.ElementType] = [.staticText, .button, .navigationBar]

    private var restzeit: TimeInterval { gesamtFrist - Date().timeIntervalSince(beginn) }

    /// Ein Weg: läuft, bis ein Schritt nicht weitergeht (dann ist der Weg „nicht gut“) oder alle Schritte durch sind.
    private func weg(_ nummer: String, _ titel: String, mindestens: TimeInterval, _ ablauf: () throws -> Void) {
        wegNummer = nummer
        guard restzeit >= mindestens else {
            wege.append(RundgangWeg(nummer: nummer, titel: titel, gut: false, ergebnis: "nicht gelaufen: Rundgang-Frist fast vorbei"))
            schreibeBericht()
            return
        }
        let vorher = zeilen.count
        do {
            try ablauf()
        } catch let abbruch as RundgangAbbruch {
            wege.append(RundgangWeg(nummer: nummer, titel: titel, gut: false, ergebnis: "bricht ab bei „\(abbruch.schritt)“"))
            schreibeBericht()
            return
        } catch {
            wege.append(RundgangWeg(nummer: nummer, titel: titel, gut: false, ergebnis: "bricht ab: \(error)"))
            schreibeBericht()
            return
        }
        let rote = zeilen[vorher...].filter { !$0.gut }.map(\.schritt)
        let ergebnis = rote.isEmpty ? "durch" : "durch, aber nicht gut: " + rote.joined(separator: ", ")
        wege.append(RundgangWeg(nummer: nummer, titel: titel, gut: rote.isEmpty, ergebnis: ergebnis))
        schreibeBericht()
    }

    /// Ein Schritt: tun, Foto, eine Zeile im Bericht. Geht er nicht, bricht der Weg ab (außer `weich`: dann nur vermerkt).
    private func schritt(_ name: String, weich: Bool = false, _ tun: () throws -> Void) throws {
        let start = Date()
        vermerk = ""
        var fehlte = ""
        do {
            try tun()
        } catch let fehler as RundgangFehler {
            fehlte = fehler.text
        } catch let abbruch as RundgangAbbruch {
            fehlte = "Schritt „\(abbruch.schritt)“ ging nicht"
        } catch {
            fehlte = String(describing: error)
        }
        let dauer = Date().timeIntervalSince(start)
        nummer += 1
        let datei = String(format: "%03d", nummer) + "_weg" + wegNummer + "_" + dateiName(name)
        foto(datei)
        if !fehlte.isEmpty { baum(datei) }
        zeilen.append(RundgangZeile(
            nummer: nummer, weg: wegNummer, schritt: name, dauer: dauer, gut: fehlte.isEmpty,
            text: fehlte.isEmpty ? vermerk : fehlte, foto: datei + ".png"))
        print("CUTR_RUNDGANG Weg \(wegNummer) · \(name) · \(String(format: "%.1f", dauer)) s · " + (fehlte.isEmpty ? "gut" : "NICHT: " + fehlte))
        schreibeBericht()
        if !fehlte.isEmpty && !weich { throw RundgangAbbruch(schritt: name) }
    }

    private var ordner: URL {
        let pfad = ProcessInfo.processInfo.environment["RUNDGANG_ORDNER"] ?? ""
        let url = pfad.isEmpty
            ? FileManager.default.temporaryDirectory.appendingPathComponent("rundgang", isDirectory: true)
            : URL(fileURLWithPath: pfad, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func dateiName(_ text: String) -> String {
        let einfach = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "de_DE")).lowercased()
        let erlaubt = einfach.map { $0.isLetter || $0.isNumber ? String($0) : "_" }.joined()
        return String(erlaubt.prefix(48))
    }

    private func foto(_ name: String) {
        let daten = XCUIScreen.main.screenshot().pngRepresentation
        try? daten.write(to: ordner.appendingPathComponent(name + ".png"))
    }

    private func baum(_ name: String) {
        try? app.debugDescription.write(to: ordner.appendingPathComponent(name + "_baum.txt"), atomically: true, encoding: .utf8)
    }

    private func zelle(_ text: String) -> String {
        text.replacingOccurrences(of: "|", with: "/").replacingOccurrences(of: "\n", with: " ")
    }

    /// Schreibt `rundgang.md` neu (nach jedem Schritt, damit auch ein harter Abbruch einen Bericht hinterlässt).
    private func schreibeBericht() {
        var text = "# Rundgang (Auftrag RG)\n\n"
        text += "Lauf seit \(Int(Date().timeIntervalSince(beginn))) s, Frist \(Int(gesamtFrist)) s. "
        text += "Fotos und `_baum.txt` (bei Fehlern) liegen daneben.\n\n"
        text += "## Wege\n\n| Weg | Was | gut? | Ergebnis |\n|---|---|---|---|\n"
        for w in wege {
            text += "| \(w.nummer) | \(zelle(w.titel)) | \(w.gut ? "gut" : "**nicht**") | \(zelle(w.ergebnis)) |\n"
        }
        text += "\n## Schritte\n\n| Nr | Weg | Schritt | Dauer | gut? | was fehlte / Vermerk | Foto |\n|---|---|---|---|---|---|---|\n"
        for z in zeilen {
            text += "| \(z.nummer) | \(z.weg) | \(zelle(z.schritt)) | \(String(format: "%.1f", z.dauer)) s | "
            text += (z.gut ? "gut" : "**nicht**") + " | \(zelle(z.text)) | \(z.foto) |\n"
        }
        try? text.write(to: ordner.appendingPathComponent("rundgang.md"), atomically: true, encoding: .utf8)
    }
}

/// Ein Schritt ging nicht: was gesucht wurde und was stattdessen auf dem Bildschirm stand.
struct RundgangFehler: Error {
    let gesucht: String
    let stattdessen: String
    var text: String { "gesucht: " + gesucht + " · stattdessen: " + stattdessen }
}

/// Ein Schritt ging nicht, der Weg bricht ab.
struct RundgangAbbruch: Error {
    let schritt: String
}

/// Eine Zeile in `rundgang.md`.
struct RundgangZeile {
    let nummer: Int
    let weg: String
    let schritt: String
    let dauer: TimeInterval
    let gut: Bool
    let text: String
    let foto: String
}

/// Ein Weg und wie er ausging.
struct RundgangWeg {
    let nummer: String
    let titel: String
    let gut: Bool
    let ergebnis: String
}
