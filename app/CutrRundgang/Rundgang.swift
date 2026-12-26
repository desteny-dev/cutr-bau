import AVFoundation
import XCTest

/// Der Rundgang (Aufträge RG, RG2): bedient die echte App im Simulator wie ein Mensch. Leerer Speicher, kein echter Server
/// (Start-Schalter `-rundgang`, nur im Debug-Bau: örtliches Test-Konto, nachgebauter Server im Speicher). Er tippt, wartet auf
/// Zustände, liest Ergebnisse und macht nach jedem Schritt ein Bildschirmfoto. Rot wird er, wenn ein Weg nicht weitergeht, ein
/// Ergebnis nicht stimmt oder etwas zu lange dauert.
///
/// Die Wege (Reihenfolge: 1, 7, 3a, 6, 2, 5, 3b, 4; jeder Weg holt sich seinen Anfang notfalls selbst, Nachtrag 4):
/// 1 · Kanal, Format, Video, drei Zeilen Plan von Hand → drehen, bis alles gedreht ist → Schnitt: ein Stück kürzen, anderen Take
///     wählen → Film sichern (Fotos des Simulators).
/// 2 · Losfilmen: drei Aufnahmen, eine davon mit „Nochmal“ → drei Stücke → Schnitt → sichern.
/// 3 · Neustart nach dem Schnitt (3a) und mitten in der Aufnahme (3b): alles ist noch da.
/// 4 · Dashboard, Dreh, Archiv, Kanal, Konto: jedes Ziel antippen; Rhythmus-Reihe aufklappen und ein Video darin öffnen.
/// 5 · Dreh-Seite: Griffe in beide Richtungen und bis zum Anschlag, Kamera vorn/hinten, Kamera-Blatt, Takes statt Text, Textgröße
///     mit zwei Fingern, die Frage beim Beenden in der Aufnahme.
/// 6 · Plan mit Claude (nachgebauter Server): Vorschlag ansehen, annehmen, danach von Hand ändern.
/// 7 · Auftrag AS: Video A drehen, dann Video B, dann in A noch ein Stück; Neustart: beide zeigen alle Bilder, „Film sichern“.
///
/// Zeiten misst die App selbst (Nachtrag 2): Sie schreibt „[zeit] Knopf start wirkt nach N ms“ und „[haupt-faden] stand N ms“ in
/// ihr Protokoll; der Test gibt ihr beim Start einen festen Pfad mit (`RUNDGANG_PROTOKOLL`, sonst `protokoll.txt` im Ergebnis-Ordner).
/// Grenzen: Start 2 s, Stopp 3 s. Auftrag AS: Stillstände des Haupt-Fadens sind nur ein Hinweis (die meisten kommen vom
/// Test-Rechner und vom Auslesen durch den Test); rot macht nur eigene Arbeit der App über 100 ms (`[arbeit]`) und
/// „Aufnahme fehlt“ im Schnitt nach einer Aufnahme.
///
/// Ergebnis im Ordner `RUNDGANG_ORDNER` (`app/ci.sh rundgang` setzt `_lauf/rundgang/`): nummerierte Fotos `NNN_wegX_schritt.png`,
/// bei Fehlern `…_baum.txt` und `rundgang.md` (Wege, Schritte, Zeiten). Ein Weg, der nicht weitergeht, bricht nur sich selbst ab.
/// Was der Rundgang sucht, steht nur in `RundgangZiele.swift` (Kennungen aus `Bedienkennung`); hier steht nur die Absicht.
@MainActor
final class Rundgang: XCTestCase {

    /// Höchstens so lange (s) läuft der ganze Rundgang: `RUNDGANG_FRIST` aus `app/ci.sh rundgang` (Rest von `RUNDGANG_GRENZE_MIN`), sonst 1800; nie über 2 Stunden.
    private var gesamtFrist: TimeInterval {
        let wert = TimeInterval(ProcessInfo.processInfo.environment["RUNDGANG_FRIST"] ?? "") ?? 1800
        return min(max(wert, 120), 7200)
    }

    private lazy var app = XCUIApplication()
    private lazy var springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private static let schalter = "-rundgang"
    private static let frischSchalter = "-rundgang-frisch"
    private static let vorbereitetSchalter = "-rundgang-vorbereitet"
    /// Auftrag UE: erfundene Kanal-Zahlen, nur für die Seite Verlauf am Ende von Weg 4 (`schalterImVerlauf`).
    private static let zahlenSchalter = "-rundgang-zahlen"

    /// Grenzen in ms (Auftrag RG2).
    /// Der Ersatz-Mac (Intel, ohne Grafik-Hilfe) ist rund fünfmal langsamer. Dort gelten die Zeiten mal `RUNDGANG_FAKTOR`,
    /// sonst bricht jeder Weg an einer Zeit ab, bevor er etwas über die App sagt (Lauf 51821694558).
    private static let faktor = max(1, Int(ProcessInfo.processInfo.environment["RUNDGANG_FAKTOR"] ?? "") ?? 1)
    private static let grenzeStart = 2000 * faktor
    private static let grenzeStopp = 3000 * faktor
    private static let grenzeTipp = 500 * faktor
    /// Auftrag AS: eigene Arbeit der App (Kern `Stillstand.arbeitGrenzeMs`; der Test kennt den Kern nicht).
    private static let grenzeArbeit = 100 * faktor

    private var beginn = Date()
    private var wegNummer = "0"
    private var nummer = 0
    private var zeilen: [RundgangZeile] = []
    private var wege: [RundgangWeg] = []
    private var zeiten: [RundgangZeit] = []
    /// Ein Satz, den ein Schritt im Bericht dazuschreibt (z. B. „Vorschlag nach 4 s“).
    private var vermerk = ""
    /// Der Schnitt am Ende von Weg 1 („Take 2 · 0:05“ je Stück, dazu die Gesamtzeit) und das Video dazu (für Weg 3a).
    private var schnittVorNeustart: [String] = []
    private var videoVorNeustart = RundgangZiele.videoMitPlan
    /// Auftrag SI: der Kanal dieses Videos (Weg 7 wechselt danach in den vorbereiteten Kanal; Weg 3a muss zurück).
    private var kanalVorNeustart = (kennung: "", name: RundgangZiele.kanalName)
    /// Auftrag SI: die Schalter, die der Rundgang schon schnell umgeschaltet hat (ihre Absicht).
    private var schalterGeprueft: Set<String> = []
    /// Hat die App den vorbereiteten Anfang schon bekommen? Dann startet sie ohne `-rundgang-vorbereitet` (sonst käme er doppelt).
    private var anfangGeladen = false

    func testRundgang() {
        continueAfterFailure = true
        executionTimeAllowance = gesamtFrist + 60
        beginn = Date()
        schreibeBericht()

        weg("1", "Mit eigenem Plan bis zum gesicherten Film", mindestens: 300) { try wegMitPlan() }
        weg("7", "Beispiel A/B/A: Video A, Video B, wieder A; Neustart; alle Bilder da, Film sichern", mindestens: 240) {
            try wegABA()
        }
        weg("3a", "Neustart nach dem Schnitt: alles noch da", mindestens: 90) { try wegNeustartNachSchnitt() }
        weg("6", "Plan mit Claude: Vorschlag, annehmen, von Hand ändern", mindestens: 120) { try wegPlanMitClaude() }
        weg("2", "Losfilmen: drei Aufnahmen, eine mit Nochmal, sichern", mindestens: 180) { try wegLosfilmen() }
        weg("5", "Dreh-Seite: Griffe, Kamera, Takes, Textgröße, Beenden in der Aufnahme", mindestens: 150) { try wegDrehSeite() }
        weg("3b", "Neustart mitten in der Aufnahme: alles noch da", mindestens: 90) { try wegNeustartImDreh() }
        weg("4", "Jedes Ziel tut etwas, jede Seite hat einen Weg zurück", mindestens: 120) { try wegAlleZiele() }

        schreibeBericht()
        for w in wege where !w.gut {
            XCTFail("Weg \(w.nummer) (\(w.titel)): \(w.ergebnis)")
        }
    }

    // MARK: - Weg 1: mit eigenem Plan

    private func wegMitPlan() throws {
        try schritt("Erster Start mit leerem Speicher") {
            starte([Self.schalter, Self.frischSchalter])
            guard warte(120, { self.da(RundgangZiele.email) || self.da(RundgangZiele.tabDashboard) }) else {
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
            try tippe(RundgangZiele.kanalNeu, frist: 20)
            try schreibe(RundgangZiele.kanalName, in: RundgangZiele.kanalNameFeld)
            try tippe(RundgangZiele.kanalYouTube)
            try tippe(RundgangZiele.kanalAnlegen)
            try warteWeg(RundgangZiele.kanalAnlegen, frist: 30)
        }
        try schritt("Format anlegen") {
            try tabGrundansicht(RundgangZiele.tabDreh)
            if warte(5, { self.da(RundgangZiele.neuesFormat) }) {
                try tippe(RundgangZiele.neuesFormat)
            } else {
                vermerk = "Eingang „Neues Format“ fehlt im Tab Dreh; über „Neues Video“ → „Neues Format“."
                try tippe(RundgangZiele.neuesVideo)
                try tippe(RundgangZiele.feldNeuesFormat)
            }
            try schreibe(RundgangZiele.formatName, in: RundgangZiele.formatNameFeld)
            // Return im Kürzel legt an (wie ein Mensch); sonst der Knopf.
            try schreibe(RundgangZiele.formatKuerzel, in: RundgangZiele.formatKuerzelFeld)
            try abschliessen(RundgangZiele.formatAnlegen)
        }
        try schritt("Video anlegen („Erst planen“)") {
            try neuesVideo(RundgangZiele.videoMitPlan, planen: true)
        }
        try schritt("Plan von Hand: drei Zeilen") {
            try tippe(RundgangZiele.planSelbstSchreiben, frist: 30)
            try warteAuf(RundgangZiele.planNeueZeile, frist: 20)
            for zeile in RundgangZiele.planZeilen {
                let vorher = planStueckAnzahl()
                try zeileVonHand(zeile)
                guard warte(10, { self.planStueckAnzahl() > vorher }) else {
                    throw RundgangFehler(
                        gesucht: "ein Stück mehr nach der Zeile „\(zeile)“",
                        stattdessen: "\(planStueckAnzahl()) Stücke; " + sichtbar())
                }
            }
            vermerk = "\(planStueckAnzahl()) Stücke im Plan."
        }
        try schritt("Plan fertig, zurück zur Video-Seite") {
            if da(RundgangZiele.planFertig) { try tippe(RundgangZiele.planFertig) }
            try zurueckBis(RundgangZiele.videoDrehen)
        }
        try schritt("Drehen öffnen") {
            try tippe(RundgangZiele.videoDrehen, frist: 15)
            try warteAufnahmeBereit()
        }
        try schritt("Spanne über den ganzen Plan", weich: true) { try spanneUeberAlles() }
        try schritt("Aufnahme über den ganzen Plan") { try aufnahme(sekunden: 9) }
        try schritt("Alles gedreht", weich: true) { try allesGedreht() }
        try schritt("Zweiter Take vom ersten Stück") {
            try waehleErstesStueck()
            vermerk = "Stücke laut App: " + stueckStandText() + "."
            try aufnahme(sekunden: 4)
        }
        try schritt("Schnitt: ein Stück kürzen") { try stueckKuerzen() }
        try schritt("Kein „Aufnahme fehlt“ im Schnitt", weich: true) { try pruefeKeineFehlendeAufnahme() }
        try schritt("Schnitt: anderen Take wählen") { try anderenTakeWaehlen() }
        try schritt("Schalter Liste | Raster bei den Takes 10-mal schnell", weich: true) { try takesUmschalten() }
        // Vor dem Merken: Weg 3a zeigt dann, dass ein getrenntes Stück den Neustart übersteht.
        try schritt("Schnitt: ein Stück trennen", weich: true) { try stueckTrennen(0) }
        schnittVorNeustart = schnittMerkmale()
        videoVorNeustart = RundgangZiele.videoMitPlan
        kanalVorNeustart = (kennung: "", name: RundgangZiele.kanalName)
        try schritt("Film sichern (Fotos des Simulators)") { try filmSichern() }
        try schritt("Film-Seite schließen") { try filmSchliessen() }
    }

    // MARK: - Weg 7: Beispiel A/B/A (Auftrag AS)

    /// Video A drehen, dann Video B (losgefilmt), dann in A noch ein Stück; App beenden und öffnen: Beide zeigen im Schnitt alle
    /// Bilder, „Film sichern“ für A geht. Gleich nach Weg 1, damit ein Fehler in einem späteren Weg „Film sichern“ nicht verhindert;
    /// die Prüfung der Bilder ist weich, damit auch ein Fehler dort „Film sichern“ nicht verhindert.
    private func wegABA() throws {
        let videoA = RundgangZiele.video(RundgangZiele.anfangVideo)
        try schritt("Video A (vorbereitet): eine Aufnahme") {
            try oeffneVorbereitet()
            try tippe(RundgangZiele.videoDrehen, frist: 15)
            try aufnahme(sekunden: 4)
            try filmSchliessen()
        }
        try schritt("Video B (losgefilmt): eine Aufnahme") {
            try startBereit()
            try tabGrundansicht(RundgangZiele.tabDreh)
            try tippe(RundgangZiele.neuesVideo)
            try tippe(RundgangZiele.losfilmen, frist: 10)
            try aufnahme(sekunden: 3)
            try filmSchliessen()
        }
        try schritt("Video A: noch ein Stück") {
            _ = try? kanalWaehlen(kennung: RundgangZiele.anfangKanalKennung, name: RundgangZiele.anfangKanalName)
            try oeffneVideo(videoA)
            try tippe(RundgangZiele.videoDrehen, frist: 15)
            try aufnahme(sekunden: 3)
            try filmSchliessen()
        }
        try schritt("App beenden und neu öffnen") {
            starte(anfangGeladen ? [Self.schalter] : [Self.schalter, Self.vorbereitetSchalter])
            anfangGeladen = true
            try warteTabsOderAnmelden()
        }
        try schritt("Video A: Schnitt öffnen") {
            _ = try? kanalWaehlen(kennung: RundgangZiele.anfangKanalKennung, name: RundgangZiele.anfangKanalName)
            try oeffneVideo(videoA)
            try tippe(RundgangZiele.videoSchneiden, frist: 20)
            try warteAuf(RundgangZiele.schnittStueck(0), frist: 30)
        }
        try schritt("Video A: alle Bilder da", weich: true) {
            _ = warte(5) { self.aufnahmeFehltText() == nil }
            vermerk = schnittWerte().joined(separator: "; ")
            try pruefeKeineFehlendeAufnahme()
        }
        try schritt("Video A: Film sichern (Fotos des Simulators)") { try filmSichern() }
        try schritt("Video B: Schnitt mit allen Bildern") {
            try zurueckBis(RundgangZiele.tabDashboard)
            try oeffneVideo(RundgangZiele.videoLosgefilmt)
            try tippe(RundgangZiele.videoSchneiden, frist: 20)
            try warteAuf(RundgangZiele.schnittStueck(0), frist: 30)
            _ = warte(5) { self.aufnahmeFehltText() == nil }
            vermerk = schnittWerte().joined(separator: "; ")
            try pruefeKeineFehlendeAufnahme()
        }
        try schritt("Zurück zu den Tabs") { try zurueckBis(RundgangZiele.tabDashboard) }
    }

    // MARK: - Weg 3a: Neustart nach dem Schnitt

    private func wegNeustartNachSchnitt() throws {
        if schnittVorNeustart.isEmpty {
            // Weg 1 kam nicht bis zum Schnitt: Anfang über den nachgebauten Server (vorbereitetes Video, eine Aufnahme).
            var fehltDirekt: String?
            try schritt("Anfang ohne Weg 1: vorbereitetes Video, eine Aufnahme, Schnitt merken") {
                try oeffneVorbereitet()
                try tippe(RundgangZiele.videoDrehen, frist: 15)
                try aufnahme(sekunden: 4)
                try tippe(RundgangZiele.filmModusSchnitt)
                try warteAuf(RundgangZiele.schnittStueck(0), frist: 20)
                _ = warte(5) { self.aufnahmeFehltText() == nil }
                fehltDirekt = aufnahmeFehltText()
                schnittVorNeustart = schnittMerkmale()
                videoVorNeustart = RundgangZiele.anfangVideo
                kanalVorNeustart = (kennung: RundgangZiele.anfangKanalKennung, name: RundgangZiele.anfangKanalName)
                try filmSchliessen()
            }
            // Auftrag AS: „Aufnahme fehlt“ direkt nach einer Aufnahme ist immer ein Fehler.
            try schritt("Kein „Aufnahme fehlt“ direkt nach der Aufnahme", weich: true) {
                if let fehltDirekt {
                    throw RundgangFehler(
                        gesucht: "jedes Stück mit Bild (kein „\(RundgangZiele.aufnahmeFehlt)“)", stattdessen: fehltDirekt)
                }
            }
        }
        try schritt("App beenden und neu öffnen") {
            // Hier kommt der vorbereitete Anfang für die Wege danach (6, 5, 3b) dazu, falls die App ihn noch nicht hat.
            starte(anfangGeladen ? [Self.schalter] : [Self.schalter, Self.vorbereitetSchalter])
            anfangGeladen = true
            guard warte(120, { self.da(RundgangZiele.tabDashboard) || self.da(RundgangZiele.email) }) else {
                throw fehlt(RundgangZiele.tabDashboard)
            }
            if da(RundgangZiele.email) {
                throw RundgangFehler(gesucht: RundgangZiele.tabDashboard.beschreibung + " ohne neue Anmeldung", stattdessen: sichtbar())
            }
        }
        try schritt("Video noch da") {
            // Auftrag SI (Foto 029): Nach Weg 7 ist der vorbereitete Kanal gewählt; das Video von Weg 1 liegt im eigenen Kanal.
            try kanalWaehlen(kennung: kanalVorNeustart.kennung, name: kanalVorNeustart.name)
            try oeffneVideo(RundgangZiele.video(videoVorNeustart))
        }
        try schritt("Schnitt öffnen") {
            try tippe(RundgangZiele.videoSchneiden, frist: 20)
            try warteAuf(RundgangZiele.schnittStueck(0), frist: 30)
        }
        try schritt("Kein „Aufnahme fehlt“ nach dem Neustart", weich: true) {
            _ = warte(5) { self.aufnahmeFehltText() == nil }
            try pruefeKeineFehlendeAufnahme()
        }
        try schritt("Schnitt wie vor dem Neustart") {
            let erwartet = schnittVorNeustart
            _ = warte(10) { Self.schnittGleich(vorher: erwartet, jetzt: self.schnittMerkmale()) }
            let jetzt = schnittMerkmale()
            vermerk = jetzt.joined(separator: "; ")
            if jetzt != erwartet { vermerk = "vorher " + erwartet.joined(separator: "; ") + ", jetzt " + vermerk }
            if !Self.schnittGleich(vorher: erwartet, jetzt: jetzt) {
                throw RundgangFehler(
                    gesucht: "Schnitt wie vorher: " + erwartet.joined(separator: "; "),
                    stattdessen: jetzt.joined(separator: "; "))
            }
        }
        try schritt("Zurück zu den Tabs") { try zurueckBis(RundgangZiele.tabDashboard) }
    }

    // MARK: - Weg 6: Plan mit Claude

    private func wegPlanMitClaude() throws {
        try schritt("Vorbereitetes Video öffnen") { try oeffneVorbereitet() }
        var vorher: [String] = []
        try schritt("Plan öffnen, Claude planen lassen") {
            try tippe(RundgangZiele.videoPlan, frist: 15)
            try warteAuf(RundgangZiele.planStueck, frist: 20)
            vorher = planStueckTexte()
            try tippe(RundgangZiele.planClaude, frist: 10)
            if warte(10, { self.da(RundgangZiele.planThemaFeld) }) {
                try schreibe(RundgangZiele.planThema, in: RundgangZiele.planThemaFeld)
            }
            if warte(5, { self.da(RundgangZiele.planHaupt) }) {
                try tippe(RundgangZiele.planHaupt)
            } else {
                try tippe(RundgangZiele.planTrotzdem, frist: 5)
            }
        }
        try schritt("Vorschlag ansehen") {
            let start = Date()
            let kam = warte(90) {
                if self.da(RundgangZiele.planAnnehmen) { return true }
                if self.da(RundgangZiele.planVorschlagEingang) {
                    try? self.tippe(RundgangZiele.planVorschlagEingang, frist: 1)
                } else if self.da(RundgangZiele.planHaupt), self.finde(RundgangZiele.planHaupt).label.contains("Vorschlag") {
                    // Auftrag AS (Foto 022): nur zum Vorschlag. „Plan ansehen“ führte früher auf den alten Plan.
                    try? self.tippe(RundgangZiele.planHaupt, frist: 1)
                }
                return false
            }
            guard kam else {
                // Was „Plan erstellen“ stattdessen zeigt (z. B. „Plan ist da“ ohne Vorschlag) und Claudes Antwort.
                let stand = finde(RundgangZiele.planStand)
                let zeile = stand.exists ? stand.label : "kein Stand"
                throw RundgangFehler(
                    gesucht: RundgangZiele.planAnnehmen.beschreibung, stattdessen: "Stand: " + zeile + " · " + sichtbar())
            }
            vermerk = "Vorschlag nach \(Int(Date().timeIntervalSince(start))) s."
            if !da(RundgangZiele.planVorschlag) { throw fehlt(RundgangZiele.planVorschlag) }
        }
        try schritt("Vorschlag annehmen") {
            try tippe(RundgangZiele.planAnnehmen)
            if warte(3, { self.da(RundgangZiele.planAnnehmenJa) }) { try tippe(RundgangZiele.planAnnehmenJa) }
            try warteWeg(RundgangZiele.planAnnehmen, frist: 20)
            if !warte(5, { self.da(RundgangZiele.planStueck) }) {
                if da(RundgangZiele.videoPlan) { try tippe(RundgangZiele.videoPlan) } else { try zurueckBis(RundgangZiele.planStueck) }
            }
            try warteAuf(RundgangZiele.planStueck, frist: 20)
            _ = warte(10) { self.planStueckTexte() != vorher }
            let nachher = planStueckTexte()
            vermerk = "Vorher \(vorher.count) Stücke, nachher \(nachher.count)."
            if nachher == vorher {
                throw RundgangFehler(gesucht: "der Plan nach dem Annehmen anders als vorher", stattdessen: "gleich: " + nachher.joined(separator: " | "))
            }
        }
        try schritt("Danach von Hand ändern") {
            let vorher = planStueckAnzahl()
            try zeileVonHand(RundgangZiele.zeileVonHand)
            guard warte(10, { self.planStueckAnzahl() > vorher }) else {
                throw RundgangFehler(gesucht: "ein Stück mehr nach der Zeile von Hand", stattdessen: "\(planStueckAnzahl()) Stücke; " + sichtbar())
            }
            if da(RundgangZiele.planFertig) { try tippe(RundgangZiele.planFertig) }
        }
        try schritt("Plan bleibt nach Zurück und wieder Öffnen") {
            let texte = planStueckTexte()
            try zurueckBis(RundgangZiele.videoPlan)
            try tippe(RundgangZiele.videoPlan)
            try warteAuf(RundgangZiele.planStueck, frist: 20)
            _ = warte(5) { self.planStueckTexte() == texte }
            let jetzt = planStueckTexte()
            if jetzt != texte || !jetzt.contains(where: { $0.contains(RundgangZiele.zeileVonHand) }) {
                throw RundgangFehler(
                    gesucht: "derselbe Plan mit „\(RundgangZiele.zeileVonHand)“: " + texte.joined(separator: " | "),
                    stattdessen: jetzt.joined(separator: " | "))
            }
            try zurueckBis(RundgangZiele.videoDrehen)
        }
    }

    // MARK: - Weg 2: Losfilmen

    private func wegLosfilmen() throws {
        try schritt("Losfilmen öffnen") {
            try startBereit()
            try tabGrundansicht(RundgangZiele.tabDreh)
            try tippe(RundgangZiele.neuesVideo)
            try tippe(RundgangZiele.losfilmen, frist: 10)
            try warteAufnahmeBereit()
        }
        try schritt("Aufnahme 1") { try aufnahme(sekunden: 3) }
        try schritt("Aufnahme 2 mit „Nochmal“") {
            try warteAufnahmeBereit()
            try tippeGemessen(RundgangZiele.filmAufnahme, knopf: "start", grenzeMs: Self.grenzeStart)
            try warteAufnahmeLaeuft()
            Thread.sleep(forTimeInterval: 2)
            try tippeGemessen(RundgangZiele.filmNochmal, knopf: "nochmal", grenzeMs: Self.grenzeStart)
            Thread.sleep(forTimeInterval: 0.5)
            try warteAufnahmeLaeuft()
            Thread.sleep(forTimeInterval: 3)
            try stoppen()
        }
        try schritt("Aufnahme 3") { try aufnahme(sekunden: 3) }
        try schritt("Drei Stücke") {
            // RG3: gezählt über den Wert der Seite; die Timeline zeichnet nur, was im Ausschnitt liegt (Mac-Lauf: 2 statt 3).
            _ = warte(15) { (self.stueckStand()?.anzahl ?? 0) >= 3 }
            Thread.sleep(forTimeInterval: 1)
            vermerk = "Stücke laut App: " + stueckStandText() + "."
            guard stueckStand()?.anzahl == 3 else {
                throw RundgangFehler(gesucht: "genau 3 Stücke laut " + RundgangZiele.filmReiheStand.beschreibung, stattdessen: stueckStandText())
            }
        }
        try schritt("Stichworte antippen und schreiben, Return macht das nächste", weich: true) {
            try schreibe("Begrüßung\nWerkstatt zeigen\n\n", in: RundgangZiele.filmStichwort(1), mitReturn: false)
            guard warte(5, { self.wert(RundgangZiele.filmStichwort(2)) == "Werkstatt zeigen" }) else {
                throw RundgangFehler(gesucht: "„Werkstatt zeigen“ als zweites Stichwort",
                                     stattdessen: "„" + wert(RundgangZiele.filmStichwort(2)) + "“; " + sichtbar())
            }
        }
        try schritt("Schnitt mit drei Stücken") {
            try filmSchliessen()
            if !warte(10, { self.da(RundgangZiele.videoSchneiden) }) { try oeffneVideo(RundgangZiele.videoLosgefilmt) }
            try tippe(RundgangZiele.videoSchneiden, frist: 15)
            try warteAuf(RundgangZiele.schnittStueck(0), frist: 30)
            _ = warte(10) { self.schnittWerte().count >= 3 }
            let werte = schnittWerte()
            vermerk = werte.joined(separator: "; ")
            if werte.count != 3 {
                throw RundgangFehler(gesucht: "3 Stücke im Schnitt", stattdessen: "\(werte.count): " + werte.joined(separator: "; "))
            }
        }
        try schritt("Kein „Aufnahme fehlt“ im Schnitt", weich: true) { try pruefeKeineFehlendeAufnahme() }
        // Das Beispiel aus Auftrag SN: das zweite Stück in der Mitte trennen, die hintere Hälfte weg, eine Blende von 0,5 s zwischen
        // die letzten beiden, sichern. `filmSichern` misst den Film in Fotos.
        try schritt("Zweites Stück am Zeiger trennen") { try stueckTrennen(1) }
        try schritt("Hintere Hälfte entfernen") { try stueckEntfernen(2) }
        try schritt("Blende von 0,5 s zwischen den letzten beiden") { try blendeSetzen(naht: 1) }
        try schritt("Vorschau der Blende läuft einmal und hält an", weich: true) { try vorschauHaelt() }
        try schritt("Film sichern (Fotos des Simulators)") { try filmSichern() }
    }

    // MARK: - Weg 5: Dreh-Seite

    private func wegDrehSeite() throws {
        try schritt("Dreh-Seite öffnen (vorbereitetes Video)") {
            try oeffneVorbereitet()
            try tippe(RundgangZiele.videoDrehen, frist: 15)
            try warteAufnahmeBereit()
        }
        try schritt("Schalter Dreh | Schnitt 10-mal schnell", weich: true) {
            try schalterSchnell([RundgangZiele.schalterFilmModus])
            if da(RundgangZiele.filmModusDreh), !gewaehlt(RundgangZiele.filmModusDreh) { try tippe(RundgangZiele.filmModusDreh) }
            try warteAufnahmeBereit(frist: 30)
        }
        try schritt("Griff unter dem Bild: beide Richtungen", weich: true) {
            try zieheBeideRichtungen(RundgangZiele.griffBild, strecken: [-80, 80])
        }
        try schritt("Griff unter der Timeline: beide Richtungen", weich: true) {
            try zieheBeideRichtungen(RundgangZiele.griffTimeline, strecken: [-80, 80])
        }
        try schritt("Griffe bis zum Anschlag", weich: true) {
            try zieheBisAnschlag(RundgangZiele.griffBild, nachUnten: false)
            try zieheBisAnschlag(RundgangZiele.griffTimeline, nachUnten: true)
            try zieheBisAnschlag(RundgangZiele.griffTimeline, nachUnten: false)
            try zieheBisAnschlag(RundgangZiele.griffBild, nachUnten: true)
            // Eine Lage, die nicht die vom Anfang ist (Weg 3b prüft sie nach dem Neustart).
            let griff = try warteAuf(RundgangZiele.griffBild, frist: 3)
            ziehe(griff, um: -150)
        }
        try schritt("Kamera vorn/hinten", weich: true) {
            guard warte(3, { self.da(RundgangZiele.filmWenden) }) else {
                // RG3: Früher hieß der Knopf wegen der Kennung am Bild „film_bild“ und fehlte darum scheinbar. Fehlt er jetzt, zeigt
                // die App ihn wirklich nicht (keine zweite Kamera); der Vermerk nennt, was zu sehen war.
                vermerk = "Knopf fehlt (die App bietet vorn/hinten nicht an); am iPhone prüfen. Zu sehen: " + String(sichtbar().prefix(200))
                return
            }
            try tippe(RundgangZiele.filmWenden)
            try warteAufnahmeBereit(frist: 30)
            try tippe(RundgangZiele.filmWenden)
            try warteAufnahmeBereit(frist: 30)
        }
        try schritt("Kamera-Blatt öffnen und schließen", weich: true) {
            guard warte(3, { self.da(RundgangZiele.kameraZeichen) }) else {
                vermerk = "Kamera-Zeichen fehlt (die App zeigt es nur mit Kamera-Bild); am iPhone prüfen. Zu sehen: " + String(sichtbar().prefix(200))
                return
            }
            try tippe(RundgangZiele.kameraZeichen)
            try warteAuf(RundgangZiele.kameraBlatt, frist: 5)
            // Erst das Blatt schließen, dann einen Fehler beim Umschalten melden (sonst stünde es den Schritten danach im Weg).
            let geschaltet = Result { try schalterSchnell([RundgangZiele.schalterKameraAufloesung]) }
            try tippe(RundgangZiele.kameraBlattZu)
            try warteWeg(RundgangZiele.kameraBlatt, frist: 5)
            try geschaltet.get()
        }
        try schritt("Take-Feld: Takes statt Text und zurück", weich: true) {
            try tippe(RundgangZiele.filmTakes)
            guard warte(5, { self.da(RundgangZiele.filmTakeListe) || self.da(RundgangZiele.filmTakesLeer) }) else {
                throw fehlt(RundgangZiele.filmTakeListe)
            }
            try tippe(RundgangZiele.filmTakes)
            try warteAuf(RundgangZiele.filmText, frist: 5)
        }
        try schritt("Text mit zwei Fingern größer", weich: true) { try textGroesser() }
        try schritt("Fähnchen setzen, stoppen, Stück prüfen") {
            try warteAufnahmeBereit()
            let vorher = stueckStand()?.gedreht ?? 0
            try tippeGemessen(RundgangZiele.filmAufnahme, knopf: "start", grenzeMs: Self.grenzeStart)
            try warteAufnahmeLaeuft()
            Thread.sleep(forTimeInterval: 2)
            try tippe(RundgangZiele.filmFahne, frist: 5)
            Thread.sleep(forTimeInterval: 2)
            guard da(RundgangZiele.filmStopp) else {
                throw RundgangFehler(gesucht: "Aufnahme läuft nach dem Fähnchen weiter", stattdessen: "Stand „\(filmStand())“; " + sichtbar())
            }
            try stoppen()
            guard warte(10, { (self.stueckStand()?.gedreht ?? 0) >= max(1, vorher) }) else {
                throw RundgangFehler(gesucht: "das Stück ist gedreht (vorher \(vorher))", stattdessen: stueckStandText())
            }
            vermerk = "Vorher gedreht: \(vorher). Danach " + stueckStandText() + ", Stand „\(filmStand())“."
        }
    }

    // MARK: - Weg 3b: Neustart mitten in der Aufnahme

    private func wegNeustartImDreh() throws {
        var griffeVorher: (CGFloat, CGFloat) = (0, 0)
        var gedrehtVorher = 0
        var textVorher = ""
        try schritt("Dreh-Seite bereit, Lage merken, Aufnahme starten") {
            if !da(RundgangZiele.filmSchliessen) {
                try oeffneVorbereitet()
                try tippe(RundgangZiele.videoDrehen, frist: 15)
            }
            try warteAufnahmeBereit()
            // Ohne Weg 5 ist der Text noch wie am Anfang: hier größer machen (das muss den Neustart überstehen).
            if textGroesse() == Self.textAmAnfang { try textGroesser() }
            textVorher = textGroesse()
            griffeVorher = try griffLagen()
            gedrehtVorher = stueckStand()?.gedreht ?? 0
            try tippeGemessen(RundgangZiele.filmAufnahme, knopf: "start", grenzeMs: Self.grenzeStart)
            try warteAufnahmeLaeuft()
            Thread.sleep(forTimeInterval: 3)
            vermerk = "Vorher \(gedrehtVorher) gedreht, Griffe bei \(Int(griffeVorher.0)) und \(Int(griffeVorher.1)) pt, Text \(textVorher)."
        }
        try schritt("App mitten in der Aufnahme beenden und neu öffnen") {
            starte([Self.schalter])
            anfangGeladen = true
            let kam = warte(120) {
                self.da(RundgangZiele.tabDashboard) || self.da(RundgangZiele.email) || self.da(RundgangZiele.filmSchliessen)
            }
            guard kam else { throw fehlt(RundgangZiele.tabDashboard) }
            if self.da(RundgangZiele.email) {
                throw RundgangFehler(gesucht: RundgangZiele.tabDashboard.beschreibung + " ohne neue Anmeldung", stattdessen: sichtbar())
            }
        }
        try schritt("Gedrehtes, Höhen und Textgröße noch da") {
            if !da(RundgangZiele.filmSchliessen) {
                try oeffneVorbereitet()
                try tippe(RundgangZiele.videoDrehen, frist: 15)
            }
            try warteAufnahmeBereit()
            // RG3: über den Wert der Seite, auch Stücke außerhalb des Ausschnitts.
            _ = warte(10) { (self.stueckStand()?.gedreht ?? 0) >= gedrehtVorher }
            let gedreht = stueckStand()?.gedreht ?? 0
            let griffe = try griffLagen()
            var fehler: [String] = []
            if gedreht < gedrehtVorher { fehler.append("gedreht vorher \(gedrehtVorher), jetzt \(gedreht)") }
            if abs(griffe.0 - griffeVorher.0) > 20 || abs(griffe.1 - griffeVorher.1) > 20 {
                fehler.append("Griffe vorher \(Int(griffeVorher.0))/\(Int(griffeVorher.1)) pt, jetzt \(Int(griffe.0))/\(Int(griffe.1)) pt")
            }
            let text = textGroesse()
            if text != textVorher { fehler.append("Textgröße vorher „\(textVorher)“, jetzt „\(text)“") }
            vermerk = "Jetzt \(gedreht) gedreht, Griffe bei \(Int(griffe.0)) und \(Int(griffe.1)) pt."
            if !fehler.isEmpty {
                throw RundgangFehler(gesucht: "alles wie vor dem Neustart", stattdessen: fehler.joined(separator: "; "))
            }
        }
        try schritt("Film-Seite schließen") { try filmSchliessen() }
    }

    // MARK: - Weg 4: alle Ziele

    private struct RundgangSeite {
        let name: String
        let oeffnen: @MainActor () throws -> Void
    }

    private func wegAlleZiele() throws {
        try schritt("App bereit") { try startBereit() }
        try schritt("Rhythmus: Reihe aufklappen, Video darin öffnen", weich: true) { try rhythmusVideo() }
        // Zwei Schritte: So zeigt das Foto des ersten das offene Fenster.
        try schritt("Konto: Fehlerbericht teilen, Fenster geht auf", weich: true) { try fehlerberichtTeilen() }
        try schritt("Konto: Teilen-Fenster wieder zu", weich: true) {
            // „Zu“ heißt: Die Konto-Zeile lässt sich wieder antippen, egal wie Apples Fenster heißt.
            guard teilenFensterSchliessen(bis: { !self.teilenFensterOffen() && self.kontoZeileFrei() }) else {
                if !tabsErreichbar() {
                    // Sonst läge das Fenster über allen Seiten, die noch kommen.
                    starte([Self.schalter])
                    _ = warte(120) { self.da(RundgangZiele.tabDashboard) }
                }
                throw RundgangFehler(gesucht: "die Konto-Seite nach dem Schließen", stattdessen: sichtbar())
            }
        }
        // Auftrag UE: Die Seiten mit wenigen Zielen zuerst; was sie übrig lassen, bekommt der Tab Dreh (gut 20 Ziele). Vorher lief es
        // umgekehrt: Dort fehlte die Zeit für 11 Ziele, und am Ende blieben 134 s liegen.
        let seiten = [
            RundgangSeite(name: "Konto") {
                try self.tabGrundansicht(RundgangZiele.tabDashboard)
                try self.tippe(RundgangZiele.konto)
            },
            RundgangSeite(name: "Kanal") { try self.tabGrundansicht(RundgangZiele.tabKanal) },
            RundgangSeite(name: "Archiv") { try self.tabGrundansicht(RundgangZiele.tabArchiv) },
            RundgangSeite(name: "Dashboard") {
                try self.tabGrundansicht(RundgangZiele.tabDashboard)
                try self.offeneReiheZuklappen()
            },
            RundgangSeite(name: "Dreh") { try self.tabGrundansicht(RundgangZiele.tabDreh) },
        ]
        for (index, seite) in seiten.enumerated() {
            // Die Zeit, die bleibt, teilt sich auf die Seiten, die noch kommen.
            // Auftrag SI: Danach kommen noch die Schalter auf den Tabs (`schalterReserve`).
            let budget = (restzeit - 20 - Self.schalterReserve) / Double(seiten.count - index)
            if budget < 15 {
                try schritt("Seite \(seite.name)", weich: true) {
                    throw RundgangFehler(gesucht: "Zeit für die Seite \(seite.name)", stattdessen: "Rundgang-Frist fast vorbei")
                }
                continue
            }
            try alleZiele(auf: seite, budget: budget)
        }
        // Nach den Seiten: Was Weg 4 schon vorher prüfte, behält seine Zeit (Build 16 wurde Weg 4 nicht fertig).
        try schritt("Schalter auf den Tabs je 10-mal schnell", weich: true) { try schalterAufTabs() }
        try schritt("Schalter im Verlauf je 10-mal schnell", weich: true) { try schalterImVerlauf() }
        try schritt("Schalter, die der Rundgang nicht umgeschaltet hat", weich: true) {
            let fehlen = RundgangZiele.alleSchalter.map { $0.absicht }.filter { !self.schalterGeprueft.contains($0) }
            vermerk = "Umgeschaltet: \(schalterGeprueft.count) von \(RundgangZiele.alleSchalter.count). Ohne Weg im Rundgang: "
                + RundgangZiele.schalterOhneWeg.joined(separator: ", ") + "."
            if !fehlen.isEmpty {
                throw RundgangFehler(gesucht: "jeden Schalter 10-mal umgeschaltet", stattdessen: "nicht erreicht: " + fehlen.joined(separator: ", "))
            }
        }
    }

    /// Auftrag DN: Tippt „Fehlerbericht teilen“ und wartet, bis Apples Fenster offen ist; die Dauern kommen aus dem Protokoll der App.
    private func fehlerberichtTeilen() throws {
        try tabGrundansicht(RundgangZiele.tabDashboard)
        try tippe(RundgangZiele.konto)
        let vorher = Set(protokollZeilen("teilen"))
        try tippe(RundgangZiele.kontoFehlerbericht)
        var neu: [String] = []
        /// Hat die App selbst gemeldet, dass das Fenster offen ist?
        func gemeldet() -> Bool {
            neu = protokollZeilen("teilen").filter { !vorher.contains($0) }
            return neu.contains { $0.contains("Fenster offen nach ") }
        }
        // Apples Namen im Fenster können sich ändern: Es gilt auch als offen, wenn die App es meldet und es die Zeile verdeckt.
        guard warte(12, { self.teilenFensterOffen() || (gemeldet() && !self.kontoZeileFrei()) }) else {
            throw fehlt(RundgangZiele.kontoTeilenFenster)
        }
        _ = warte(4) { gemeldet() }
        let texte = neu.map { zeile in zeile.components(separatedBy: "[teilen] ").last ?? zeile }
        vermerk = texte.isEmpty ? "Fenster offen, Dauer nicht im Protokoll." : texte.joined(separator: " · ") + "."
    }

    /// Ist Apples Teilen-Fenster offen? Zuerst die Kennung der App, sonst Apples Liste darin.
    private func teilenFensterOffen() -> Bool {
        da(RundgangZiele.kontoTeilenFenster) || app.otherElements["ActivityListView"].exists
    }

    /// Lässt sich „Fehlerbericht teilen“ antippen? Nein, solange ein Fenster darüber liegt.
    private func kontoZeileFrei() -> Bool {
        let zeile = finde(RundgangZiele.kontoFehlerbericht)
        return zeile.exists && zeile.isHittable
    }

    /// Schließt das Teilen-Fenster wie ein Mensch: ✕, sonst nach unten ziehen, sonst daneben tippen. true = `zu` gilt.
    @discardableResult
    private func teilenFensterSchliessen(bis zu: () -> Bool) -> Bool {
        for versuch in 0..<3 {
            if zu() { return true }
            let kreuze = ["header.closeButton", "Close", "Schließen"].map { app.buttons[$0].firstMatch }
            let bild = app.windows.firstMatch.frame
            let null = app.coordinate(withNormalizedOffset: .zero)
            if versuch == 0, let kreuz = kreuze.first(where: { $0.exists && $0.isHittable }) {
                kreuz.tap()
            } else if versuch < 2 {
                let fenster = finde(RundgangZiele.kontoTeilenFenster)
                let oben: CGFloat = fenster.exists ? max(fenster.frame.minY, 60) : bild.midY
                null.withOffset(CGVector(dx: bild.midX, dy: oben + 12))
                    .press(forDuration: 0.05, thenDragTo: null.withOffset(CGVector(dx: bild.midX, dy: bild.maxY - 20)))
            } else {
                null.withOffset(CGVector(dx: bild.midX, dy: 90)).tap()
            }
            _ = warte(3, zu)
        }
        return zu()
    }

    /// Dashboard: eine Rhythmus-Reihe aufklappen; darunter erscheinen ihre Videos; eines öffnen, dann zurück.
    private func rhythmusVideo() throws {
        try tabGrundansicht(RundgangZiele.tabDashboard)
        try warteAuf(RundgangZiele.rhythmusReihe, frist: 15)
        let reihen = abfrage(RundgangZiele.rhythmusReihe, in: app.buttons).allElementsBoundByIndex
        for reihe in reihen.prefix(3) {
            guard reihe.exists, reihe.isHittable else { continue }
            let dieseReihe = RundgangStelle(absicht: "die offene Rhythmus-Reihe", kennung: reihe.identifier)
            let unten = reihe.frame.maxY
            reihe.tap()
            guard warte(5, { self.da(RundgangZiele.rhythmusNeu) }) else {
                throw RundgangFehler(gesucht: "aufgeklappte Reihe (" + RundgangZiele.rhythmusNeu.beschreibung + ")", stattdessen: sichtbar())
            }
            let videos = abfrage(RundgangZiele.irgendeinVideo, in: app.buttons).allElementsBoundByIndex
                .filter { $0.frame.minY >= unten - 1 && $0.isHittable }
            guard let video = videos.min(by: { $0.frame.minY < $1.frame.minY }) else { continue }
            vermerk = "Video „\(String(video.label.prefix(40)))“."
            video.tap()
            try warteAuf(RundgangZiele.videoDrehen, frist: 15)
            // Auftrag UE: zurück, bis die Reihe selbst wieder antippbar ist. Die Tab-Leiste taugt nicht als Zeichen: Sie bleibt auf der
            // Video-Seite stehen, darum tippte der Test nie auf „Zurück“ (Foto 081).
            try zurueckBis(dieseReihe)
            try offeneReiheZuklappen()
            return
        }
        throw RundgangFehler(gesucht: RundgangZiele.irgendeinVideo.beschreibung + " in einer aufgeklappten Rhythmus-Reihe", stattdessen: sichtbar())
    }

    /// Klappt eine offene Reihe wieder zu: Danach darf nichts mehr aus ihr da sein, auch nicht für die Bedienungshilfe. Blieb sie
    /// offen, sammelte `alleZiele` ihre Videos als Ziele des Dashboards und fand sie nach dem nächsten Zuklappen nicht mehr.
    /// Auftrag UE: Welche Reihe offen ist, sagt die Kennung ihres „Neues Video“ (gleiches Ende wie die der Reihe). Ist keine offen, tut
    /// es nichts; darum ruft es auch jedes Öffnen des Dashboards in Weg 4.
    private func offeneReiheZuklappen() throws {
        let neu = finde(RundgangZiele.rhythmusNeu)
        guard neu.exists else { return }
        let ende = String(neu.identifier.dropFirst(RundgangZiele.rhythmusNeu.kennung.count))
        try tippe(RundgangStelle(absicht: "die offene Rhythmus-Reihe", kennung: RundgangZiele.rhythmusReihe.kennung + ende), frist: 3)
        guard warte(3, { !self.da(RundgangZiele.rhythmusNeu) }) else {
            throw RundgangFehler(gesucht: "zugeklappte Reihe ohne ihre Videos", stattdessen: "noch da: " + RundgangZiele.rhythmusNeu.beschreibung)
        }
    }

    /// Tippt jedes Ziel einer Seite an (höchstens `budget` Sekunden): Es muss den Bildschirm ändern, und von dort muss ein Weg zurück
    /// führen. Ändert ein Tipp nur die Seite selbst (Umschalter, Filter), gibt es nichts zurückzugehen. Ein schon gewähltes Ziel
    /// (z. B. „Heute“) noch einmal anzutippen, ändert nichts und ist kein Fehler.
    /// RG3: Vor jedem Ziel wird die Seite frisch geöffnet und das Ziel neu gesucht. Vorher blieb nach dem ersten Tipp oft ein anderer
    /// Bildschirm stehen (z. B. Konto zu), alle weiteren Ziele fehlten und wurden still übersprungen (Mac-Lauf: 1 von 18, 1 von 3).
    /// Auftrag WG: Neu geöffnet wird nur noch, wenn der Bildschirm nicht sicher wieder der alte ist (Weg 4 wurde in Build 16 nicht
    /// fertig). Ein Umschalter auf der Seite selbst (z. B. Rhythmus „Kalender“) bleibt gemerkt und nahm den Zielen danach ihren Platz
    /// (Foto 044: die Reihen „nicht erreichbar“); darum wird er zurückgeschaltet: ein Klappschalter durch einen zweiten Tipp, eine
    /// Auswahl durch den Tipp auf das, was am Anfang gewählt war.
    private func alleZiele(auf seite: RundgangSeite, budget: TimeInterval) throws {
        let beginnSeite = Date()
        let ende = beginnSeite.addingTimeInterval(budget)
        var ohneWirkung: [String] = []
        var ohneZurueck: [String] = []
        var schonGewaehlt: [String] = []
        var nichtErreicht: [String] = []
        var angetippt = 0
        var nichtGeschafft: [String] = []
        try schritt("Seite \(seite.name) öffnen", weich: true) {
            try seite.oeffnen()
            Thread.sleep(forTimeInterval: 0.8)
        }
        let ziele = zieleAufDemBildschirm()
        let gewaehltAmAnfang = signatur().filter { $0.hasPrefix("*") }.map { String($0.dropFirst()) }
            .filter { !RundgangZiele.nichtAntippen.contains($0) }
        /// Zurück zur Grundansicht der Seite: Blätter schließen, die Seite neu öffnen, Umschalter wie am Anfang.
        func seiteFrisch() -> Bool {
            try? zurueckBis(RundgangZiele.tabDashboard)
            do { try seite.oeffnen() } catch { return false }
            Thread.sleep(forTimeInterval: 0.6)
            umschalterZurueck(gewaehltAmAnfang, jetzt: signatur())
            return true
        }
        var neuOeffnen = false
        for (index, kennung) in ziele.enumerated() {
            if Date() > ende {
                nichtGeschafft = Array(ziele[index...])
                break
            }
            if neuOeffnen {
                neuOeffnen = false
                guard seiteFrisch() else {
                    nichtErreicht.append(kennung + " (Seite ließ sich nicht wieder öffnen)")
                    neuOeffnen = true
                    continue
                }
            }
            var gefunden = erreichbaresZiel(kennung)
            if gefunden == nil, seiteFrisch() {
                // Vielleicht hat ein Tipp davor die Seite verändert: frisch geöffnet noch einmal suchen.
                gefunden = erreichbaresZiel(kennung)
            }
            guard let element = gefunden else {
                nichtErreicht.append(kennung)
                continue
            }
            let basis = signatur()
            let warGewaehlt = element.isSelected
            element.tap()
            angetippt += 1
            Thread.sleep(forTimeInterval: 0.8)
            erlaubeSystemFragen()
            var jetzt = signatur()
            if !warGewaehlt, jetzt == basis {
                // Auftrag DN: Apples Fenster (Teilen) kommen erst nach Sekunden; „ohne Wirkung“ heißt es erst danach.
                _ = warte(8) {
                    guard self.app.state == .runningForeground else { return true }
                    jetzt = self.signatur()
                    return jetzt != basis
                }
            }
            if app.state != .runningForeground {
                // Ein Link nach außen hat die App verlassen: Das war eine Wirkung; zurück in die App.
                app.activate()
                Thread.sleep(forTimeInterval: 1)
                neuOeffnen = true
                continue
            }
            if jetzt == basis {
                if warGewaehlt { schonGewaehlt.append(kennung) } else { ohneWirkung.append(kennung) }
                continue
            }
            switch zurueckZu(basis, jetzt: jetzt) {
            case .zurueck:
                break
            case .anOrt:
                // Nur die Seite selbst hat sich geändert. Auftrag UE: Bei einer Auswahl (Tag, Woche | Monat) hilft kein zweiter Tipp,
                // nur der auf das, was vorher gewählt war; das spart das Neuöffnen der Seite (6 s je Ziel).
                if jetzt.contains("*" + kennung) {
                    umschalterZurueck(gewaehltAmAnfang, jetzt: jetzt)
                    jetzt = signatur()
                }
                // Ein Klappschalter geht mit einem zweiten Tipp zurück.
                if jetzt != basis, element.exists, element.isHittable {
                    element.tap()
                    Thread.sleep(forTimeInterval: 0.8)
                    jetzt = signatur()
                }
                neuOeffnen = jetzt != basis
            case .feststeckend:
                ohneZurueck.append(kennung)
                neuOeffnen = true
                if !tabsErreichbar() {
                    starte([Self.schalter])
                    _ = warte(120) { self.da(RundgangZiele.tabDashboard) }
                }
            }
        }
        try schritt("Seite \(seite.name): jedes Ziel tut etwas", weich: true) {
            let dauer = Int(Date().timeIntervalSince(beginnSeite))
            var teile = ["\(angetippt) von \(ziele.count) Zielen angetippt in \(dauer) s (Frist \(Int(budget)) s)"]
            if !schonGewaehlt.isEmpty { teile.append("schon gewählt (kein Fehler): " + schonGewaehlt.joined(separator: ", ")) }
            vermerk = teile.joined(separator: "; ") + "."
            var fehler: [String] = []
            if !ohneWirkung.isEmpty { fehler.append("keine Wirkung nach " + ohneWirkung.joined(separator: ", ")) }
            if !nichtErreicht.isEmpty { fehler.append("nicht erreichbar: " + nichtErreicht.joined(separator: ", ")) }
            if !nichtGeschafft.isEmpty {
                fehler.append("\(nichtGeschafft.count) Ziele aus Zeitgründen nicht angetippt (\(dauer) s, Frist \(Int(budget)) s): "
                    + nichtGeschafft.joined(separator: ", "))
            }
            if !fehler.isEmpty {
                throw RundgangFehler(gesucht: "eine Wirkung nach dem Tipp auf jedes Ziel", stattdessen: fehler.joined(separator: "; "))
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

    /// Das Element mit dieser Kennung, das man antippen kann. Dieselbe Kennung kann mehrmals im Baum stehen (ein Video im Rhythmus und
    /// im Tab Dreh; die Tabs bleiben im Baum); `firstMatch` fand oft das verdeckte. Liegt es außerhalb des Bildes, wird es hinein
    /// geschoben (`insBild`).
    private func erreichbaresZiel(_ kennung: String) -> XCUIElement? {
        let treffer = app.descendants(matching: .any).matching(identifier: kennung).allElementsBoundByIndex
        if let element = treffer.first(where: { $0.exists && $0.isHittable }) { return element }
        for element in treffer where element.exists && !element.frame.isEmpty {
            if insBild(element, rand: 120) { return element }
        }
        return nil
    }

    /// Auftrag WG: Schiebt ein Element ins Bild wie ein Mensch: Beginnt es weniger als `rand` Punkte über dem unteren Rand (darunter
    /// oder hinter der Tab-Leiste), wird nach oben gewischt; endet es weniger als `rand` unter dem oberen Rand, nach unten. Jedes Mal
    /// um etwa den Abstand zur Mitte, höchstens ein Drittel des Bildschirms, höchstens sechs Mal; bewegt sich nichts, hört es auf.
    /// Liegt es im Bild und ist nur verdeckt (Glas), wird nicht gewischt. Antwort: Kann man es jetzt antippen?
    @discardableResult
    private func insBild(_ element: XCUIElement, rand: CGFloat) -> Bool {
        for _ in 0..<6 {
            guard element.exists else { return false }
            if element.isHittable { return true }
            let fenster = app.windows.firstMatch.frame
            let rahmen = element.frame
            guard !rahmen.isEmpty, !fenster.isEmpty else { return false }
            // Richtung, in die der Finger zieht: nach oben (-1) holt Inhalt von unten herauf, nach unten (+1) von oben herab.
            let richtung: CGFloat
            if rahmen.minY > fenster.maxY - rand {
                richtung = -1
            } else if rahmen.maxY < fenster.minY + rand {
                richtung = 1
            } else {
                return false
            }
            let strecke = min(fenster.height / 3, max(120, abs(rahmen.midY - fenster.midY)))
            let null = app.coordinate(withNormalizedOffset: .zero)
            let von = null.withOffset(CGVector(dx: fenster.midX, dy: fenster.midY - richtung * strecke / 2))
            let bis = null.withOffset(CGVector(dx: fenster.midX, dy: fenster.midY + richtung * strecke / 2))
            von.press(forDuration: 0.05, thenDragTo: bis)
            Thread.sleep(forTimeInterval: 0.4)
            guard element.exists, element.frame != rahmen else { break }
        }
        return element.exists && element.isHittable
    }

    /// Auftrag WG: Schaltet zurück, was am Anfang gewählt war und es jetzt nicht mehr ist (z. B. Rhythmus „Heute“ statt „Kalender“).
    /// `jetzt` ist der Bildschirm von eben (`signatur`): Was darin noch gewählt ist, wird gar nicht erst gesucht.
    private func umschalterZurueck(_ kennungen: [String], jetzt: Set<String>) {
        for kennung in kennungen where !jetzt.contains("*" + kennung) {
            let treffer = app.descendants(matching: .any).matching(identifier: kennung).allElementsBoundByIndex
            guard let element = treffer.first(where: { $0.exists && $0.isHittable }), !element.isSelected else { continue }
            element.tap()
            Thread.sleep(forTimeInterval: 0.6)
        }
    }

    private enum RundgangRueckweg { case zurueck, anOrt, feststeckend }

    /// Der sichtbare Weg zurück (✕, Abbrechen, Stopp …) in einem Bildschirm (`signatur`). Auftrag UE: Vorher fragte der Test jede
    /// Stelle einzeln ab, bis zu 24 Abfragen und gut 6 s nach jedem Tipp (Log des Mac-Laufs); ein Bild des Baums enthält alle.
    private func wegZurueck(in bildschirm: Set<String>) -> RundgangStelle? {
        RundgangZiele.zurueck.first { bildschirm.contains($0.kennung) }
    }

    /// Apples Teilen-Fenster in einem Bildschirm (`signatur`); gleiche Zeichen wie `teilenFensterOffen`.
    private func teilenFensterOffen(in bildschirm: Set<String>) -> Bool {
        bildschirm.contains(RundgangZiele.kontoTeilenFenster.kennung) || bildschirm.contains("ActivityListView")
    }

    /// Versucht höchstens viermal, mit einem sichtbaren Weg zurück die Seite mit der `basis` zu erreichen. `anfang` ist der
    /// Bildschirm von eben (`signatur`).
    private func zurueckZu(_ basis: Set<String>, jetzt anfang: Set<String>) -> RundgangRueckweg {
        var versucht = false
        var jetzt = anfang
        for _ in 0..<4 {
            if jetzt == basis { return .zurueck }
            if teilenFensterOffen(in: jetzt) {
                teilenFensterSchliessen(bis: { !self.teilenFensterOffen() })
            } else if let stelle = wegZurueck(in: jetzt) {
                // Auch die Film-Seite: Zurück; bei laufender Aufnahme erst Stopp (beide in `zurueck`).
                try? tippe(stelle, frist: 1)
            } else if let knopf = zurueckKnopf() {
                knopf.tap()
            } else {
                // Ohne Weg zurück: Blieben die Tabs erreichbar, änderte der Tipp nur die Seite selbst.
                return !versucht && tabsErreichbar() ? .anOrt : .feststeckend
            }
            versucht = true
            Thread.sleep(forTimeInterval: 0.8)
            jetzt = signatur()
        }
        return jetzt == basis ? .zurueck : .feststeckend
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

    // MARK: - Bausteine: Start, Anmelden, Navigation

    private func starte(_ argumente: [String]) {
        app.terminate()
        app.launchArguments = argumente
        // RG3: Die App schreibt ihr Protokoll an diesen festen Ort (nur im Debug-Bau); so ist es ab dem ersten Start lesbar.
        app.launchEnvironment["RUNDGANG_PROTOKOLL"] = protokollPfad
        app.launch()
    }

    /// Wartet nach einem Start auf die Tabs; kommt die Anmeldung, wird angemeldet.
    private func warteTabsOderAnmelden() throws {
        guard warte(120, { self.da(RundgangZiele.tabDashboard) || self.da(RundgangZiele.email) }) else {
            throw fehlt(RundgangZiele.tabDashboard)
        }
        if da(RundgangZiele.email) { try anmelden() }
    }

    /// Für Wege nach einem Abbruch: Die App läuft, ist angemeldet und zeigt die Tabs; sonst neu starten (und anmelden).
    private func startBereit() throws {
        if app.state == .runningForeground, da(RundgangZiele.filmSchliessen) || da(RundgangZiele.filmStopp) {
            try? filmSchliessen()
        }
        if app.state == .runningForeground, tabsErreichbar() { return }
        starte([Self.schalter])
        try warteTabsOderAnmelden()
    }

    /// Return schickt die Felder ab (wie ein Mensch); der Code hat einen Zahlenblock ohne Return.
    private func anmelden() throws {
        try schreibe(RundgangZiele.testEmail, in: RundgangZiele.email)
        if !warte(15, { self.da(RundgangZiele.code) }) { try tippe(RundgangZiele.anmeldenWeiter, frist: 2) }
        try schreibe(RundgangZiele.testCode, in: RundgangZiele.code, frist: 30, mitReturn: false)
        if !warte(10, { self.da(RundgangZiele.tabDashboard) }), da(RundgangZiele.anmeldenWeiter) {
            try tippe(RundgangZiele.anmeldenWeiter, frist: 2)
        }
        try warteAuf(RundgangZiele.tabDashboard, frist: 120)
    }

    /// Ein Tab, zweimal getippt: Der zweite Tipp führt zur Grundansicht des Tabs.
    private func tabGrundansicht(_ tab: RundgangStelle) throws {
        try tippe(tab, frist: 15)
        try tippe(tab)
    }

    /// Neues Video im Tab Dreh; Return im Titel legt an.
    private func neuesVideo(_ titel: String, planen: Bool) throws {
        try tabGrundansicht(RundgangZiele.tabDreh)
        try tippe(RundgangZiele.neuesVideo)
        if warte(5, { self.da(RundgangZiele.feldFormat) }) {
            try tippe(RundgangZiele.feldFormat)
        } else {
            vermerk = "Format „\(RundgangZiele.formatName)“ nicht in der Wahl; „Ohne Format“."
            try tippe(RundgangZiele.feldOhneFormat)
        }
        try tippe(planen ? RundgangZiele.erstPlanen : RundgangZiele.direktDrehen)
        try schreibe(titel, in: RundgangZiele.videoTitelFeld, frist: 10)
        try abschliessen(RundgangZiele.videoAnlegen)
    }

    /// Nach Return: Schließt sich das Blatt nicht von selbst, den Knopf tippen; dann muss er verschwinden.
    private func abschliessen(_ knopf: RundgangStelle) throws {
        if !warte(8, { !self.da(knopf) }) { try tippe(knopf, frist: 2) }
        try warteWeg(knopf, frist: 30)
    }

    /// Öffnet die Seite eines Videos: erst im Tab Dreh, dann im Archiv, dann im Tab Kanal.
    private func oeffneVideo(_ video: RundgangStelle) throws {
        for tab in [RundgangZiele.tabDreh, RundgangZiele.tabArchiv, RundgangZiele.tabKanal] {
            try tabGrundansicht(tab)
            if warte(5, { self.da(video) }) {
                try tippe(video)
                try warteAuf(RundgangZiele.videoDrehen, frist: 15)
                return
            }
        }
        throw RundgangFehler(gesucht: video.beschreibung + " in Dreh, Archiv und Kanal", stattdessen: sichtbar())
    }

    /// Wählt einen Kanal in der Kanal-Pille. Steht er schon da (oder fehlt er in der Liste, weil er gewählt ist), bleibt es so.
    private func kanalWaehlen(kennung: String, name: String) throws {
        try tabGrundansicht(RundgangZiele.tabDashboard)
        let pille = try warteAuf(RundgangZiele.kanalWahl, frist: 10)
        if pille.label.contains(name) { return }
        try tippe(RundgangZiele.kanalWahl)
        let eintrag = RundgangZiele.kanal(kennung: kennung)
        let mitNamen = RundgangZiele.kanalMitNamen(name)
        if warte(5, { self.da(eintrag) }) {
            try tippe(eintrag)
        } else if da(mitNamen) {
            try tippe(mitNamen)
        } else {
            if da(RundgangZiele.kanalZu) { try tippe(RundgangZiele.kanalZu, frist: 1) }
            vermerkDazu("„\(name)“ nicht in der Kanal-Liste (schon gewählt?).")
        }
    }

    /// Das vorbereitete Video (Kanal, Format, Plan vom nachgebauten Server). Fehlt es, kommt es mit einem Neustart.
    private func oeffneVorbereitet() throws {
        try startBereit()
        let video = RundgangZiele.video(RundgangZiele.anfangVideo)
        _ = try? kanalWaehlen(kennung: RundgangZiele.anfangKanalKennung, name: RundgangZiele.anfangKanalName)
        if (try? oeffneVideo(video)) != nil {
            anfangGeladen = true
            return
        }
        vermerkDazu("Vorbereitetes Video fehlte: Neustart mit dem vorbereiteten Anfang.")
        starte([Self.schalter, Self.vorbereitetSchalter])
        anfangGeladen = true
        try warteTabsOderAnmelden()
        _ = try? kanalWaehlen(kennung: RundgangZiele.anfangKanalKennung, name: RundgangZiele.anfangKanalName)
        try oeffneVideo(video)
    }

    /// Geht über die sichtbaren Wege zurück, bis `ziel` da ist (höchstens fünfmal).
    private func zurueckBis(_ ziel: RundgangStelle) throws {
        for _ in 0..<5 {
            if warte(1.5, { self.da(ziel) && self.finde(ziel).isHittable }) { return }
            let jetzt = signatur()
            if teilenFensterOffen(in: jetzt) {
                teilenFensterSchliessen(bis: { !self.teilenFensterOffen() })
            } else if let stelle = wegZurueck(in: jetzt) {
                try tippe(stelle, frist: 1)
            } else if let knopf = zurueckKnopf() {
                knopf.tap()
                Thread.sleep(forTimeInterval: 0.6)
            } else {
                break
            }
        }
        try warteAuf(ziel, frist: 3)
    }

    // MARK: Plan-Seite

    /// Eine Zeile in die leere Zeile am Ende schreiben; Return macht daraus ein Stück, der Fokus bleibt in der leeren Zeile.
    private func zeileVonHand(_ text: String) throws {
        if !app.keyboards.firstMatch.exists {
            try tippe(RundgangZiele.planNeueZeile, frist: 10)
            _ = warte(5) { self.app.keyboards.firstMatch.exists }
        }
        app.typeText(text + "\n")
        Thread.sleep(forTimeInterval: 0.5)
    }

    /// Die Stücke der Plan-Seite: Kennung → Text (die Felder tragen den Text als Wert).
    private func planStueckeNachKennung() -> [String: String] {
        var stuecke: [String: String] = [:]
        for element in abfrage(RundgangZiele.planStueck, in: app.descendants(matching: .any)).allElementsBoundByIndex {
            let kennung = element.identifier
            if stuecke[kennung] == nil || stuecke[kennung] == "" { stuecke[kennung] = element.value as? String ?? "" }
        }
        return stuecke
    }

    private func planStueckAnzahl() -> Int { planStueckeNachKennung().count }

    /// Die Texte der Stücke in der Reihenfolge ihrer Nummer.
    private func planStueckTexte() -> [String] {
        let praefix = RundgangZiele.planStueck.kennung
        return planStueckeNachKennung()
            .sorted { (Int($0.key.dropFirst(praefix.count)) ?? 0) < (Int($1.key.dropFirst(praefix.count)) ?? 0) }
            .map { $0.value }
    }

    // MARK: Film-Seite

    /// Die Dreh-Seite ist bereit: Der große Knopf zeigt „Aufnahme“.
    private func warteAufnahmeBereit(frist: TimeInterval = 60) throws {
        guard warte(frist, { self.da(RundgangZiele.filmAufnahme) }) else {
            let lage = da(RundgangZiele.filmKameraStartet) ? " – nach \(Int(frist)) s noch „Kamera startet“" : ""
            throw RundgangFehler(
                gesucht: RundgangZiele.filmAufnahme.beschreibung + lage, stattdessen: "Stand „\(filmStand())“; " + sichtbar())
        }
    }

    /// Die Aufnahme läuft (nach dem Countdown): Stopp und Nochmal stehen da.
    private func warteAufnahmeLaeuft() throws {
        guard warte(20, { self.da(RundgangZiele.filmStopp) && self.da(RundgangZiele.filmNochmal) }) else {
            throw RundgangFehler(
                gesucht: "laufende Aufnahme (" + RundgangZiele.filmStopp.absicht + " und " + RundgangZiele.filmNochmal.absicht + ")",
                stattdessen: "Stand „\(filmStand())“; " + sichtbar())
        }
    }

    /// Start (gemessen), `sekunden` aufnehmen, Stopp (gemessen).
    private func aufnahme(sekunden: TimeInterval) throws {
        try warteAufnahmeBereit()
        try tippeGemessen(RundgangZiele.filmAufnahme, knopf: "start", grenzeMs: Self.grenzeStart)
        try warteAufnahmeLaeuft()
        Thread.sleep(forTimeInterval: sekunden)
        try stoppen()
    }

    /// Stopp, falls die Aufnahme nicht schon von selbst endete; danach ist der große Knopf kein Stopp mehr.
    /// Im Nachlauf beendet Stopp nur den Nachlauf (ohne Zeit-Zeile); das ist kein Fehler.
    private func stoppen() throws {
        if da(RundgangZiele.filmStopp) {
            try tippeGemessen(RundgangZiele.filmStopp, knopf: "stopp", grenzeMs: Self.grenzeStopp, mussZeile: false)
        }
        guard warte(20, { !self.da(RundgangZiele.filmStopp) }) else {
            throw RundgangFehler(gesucht: "dass die Aufnahme nach Stopp endet", stattdessen: "Stand „\(filmStand())“; " + sichtbar())
        }
    }

    /// „läuft|gestoppt|bereit · Stück n · Take n“ (unsichtbares Element der Film-Seite).
    private func filmStand() -> String {
        wert(RundgangZiele.filmStand)
    }

    private struct FilmStueckLage {
        let label: String
        let frame: CGRect
        let gewaehlt: Bool
        var gedreht: Bool { label.hasSuffix(", gedreht") }
        var offen: Bool { label.hasSuffix(", offen") }
    }

    /// RG3: die Stücke laut App (`film_reihe_stand`, Kern `FilmReihe.stueckWort`), auch die außerhalb des Ausschnitts.
    struct StueckStand: Equatable {
        let anzahl: Int
        /// Die gewählten Stellen ab 1.
        let gewaehlt: [Int]
        let gedreht: Int
        var alleGewaehlt: Bool { anzahl > 0 && gewaehlt == Array(1...anzahl) }
        var allesGedreht: Bool { anzahl > 0 && gedreht == anzahl }

        /// „Stücke 3 · gewählt 1,2,3 · gedreht 3“ (gewählt auch „keins“); nil, wenn der Wert anders aussieht.
        static func lesen(_ wert: String) -> StueckStand? {
            let teile = wert.components(separatedBy: " · ")
            guard teile.count == 3, teile[0].hasPrefix("Stücke "), teile[1].hasPrefix("gewählt "), teile[2].hasPrefix("gedreht "),
                  let anzahl = Int(teile[0].dropFirst("Stücke ".count)), let gedreht = Int(teile[2].dropFirst("gedreht ".count))
            else { return nil }
            let wahl = String(teile[1].dropFirst("gewählt ".count))
            let gewaehlt = wahl == "keins" ? [] : wahl.split(separator: ",").compactMap { Int($0) }
            return StueckStand(anzahl: anzahl, gewaehlt: gewaehlt, gedreht: gedreht)
        }
    }

    private func stueckStand() -> StueckStand? {
        StueckStand.lesen(wert(RundgangZiele.filmReiheStand))
    }

    private func stueckStandText() -> String {
        let wert = wert(RundgangZiele.filmReiheStand)
        return wert.isEmpty ? "kein Wert " + RundgangZiele.filmReiheStand.beschreibung : "„" + wert + "“"
    }

    /// Die Stücke der Timeline (auch Kapitel) aus einem Bild nur der Timeline, nach Zeile und Lage geordnet. Nur was im Ausschnitt
    /// liegt (die Timeline zeichnet nur das); gezählt wird darum über `stueckStand()`.
    private func filmStuecke() -> [FilmStueckLage] {
        let timeline = finde(RundgangZiele.filmTimeline)
        guard timeline.exists, let wurzel = try? timeline.snapshot() else { return [] }
        var liste: [FilmStueckLage] = []
        sammleStuecke(wurzel, in: &liste)
        return liste.sorted { links, rechts in
            if abs(links.frame.minY - rechts.frame.minY) > 2 { return links.frame.minY < rechts.frame.minY }
            return links.frame.minX < rechts.frame.minX
        }
    }

    private func sammleStuecke(_ knoten: any XCUIElementSnapshot, in liste: inout [FilmStueckLage]) {
        if knoten.identifier == RundgangZiele.filmStueck.kennung {
            liste.append(FilmStueckLage(label: knoten.label, frame: knoten.frame, gewaehlt: knoten.isSelected))
            return
        }
        for kind in knoten.children { sammleStuecke(kind, in: &liste) }
    }

    /// Die Zeilen der Timeline: oben die Kapitel, in der letzten Zeile die Stücke.
    private func stueckZeilen(_ liste: [FilmStueckLage]) -> [[FilmStueckLage]] {
        var reihen: [[FilmStueckLage]] = []
        for stueck in liste {
            if let erstes = reihen.last?.first, abs(erstes.frame.minY - stueck.frame.minY) <= 2 {
                reihen[reihen.count - 1].append(stueck)
            } else {
                reihen.append([stueck])
            }
        }
        return reihen
    }

    /// Mit Plan: die Zeile der Szenen (unter der Kapitel-Zeile; darunter stehen höchstens Abschnitte der gewählten Szene).
    private func szenenZeile() -> [FilmStueckLage] {
        let reihen = stueckZeilen(filmStuecke())
        return reihen.count >= 2 ? reihen[1] : reihen.first ?? []
    }

    /// RG3: Tippt den Teil eines Stücks, der wirklich zu sehen ist. Die Timeline ist breiter als der Bildschirm (der Zeiger steht fest
    /// in der Mitte); die Mitte eines langen Stücks liegt oft außerhalb, ein Tipp dort ging ins Leere (Mac-Lauf: „1 von 2“).
    private func tippeSichtbar(_ stueck: FilmStueckLage) throws {
        let timeline = finde(RundgangZiele.filmTimeline)
        // Die Ränder laufen weich aus (Kern `TimelineLage.weich`, 20 pt): dort nicht tippen.
        let fenster = (timeline.exists ? timeline.frame : app.frame).insetBy(dx: 30, dy: 0)
        let teil = stueck.frame.intersection(fenster).intersection(app.frame)
        guard !teil.isNull, teil.width >= 4 else {
            throw RundgangFehler(gesucht: "ein sichtbarer Teil von „\(stueck.label)“", stattdessen: "Rahmen \(stueck.frame)")
        }
        tippeOrt(teil)
    }

    private func tippeOrt(_ rahmen: CGRect) {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: rahmen.midX, dy: rahmen.midY)).tap()
        Thread.sleep(forTimeInterval: 0.5)
    }

    /// Die Spanne über alle Stücke: das Kapitel, wenn es nur eines gibt; sonst das erste Kapitel, dann das letzte (die Spanne wächst).
    /// Geprüft über den Wert der Seite, nicht über das Sichtbare.
    private func spanneUeberAlles() throws {
        let reihen = stueckZeilen(filmStuecke())
        guard let oben = reihen.first, let erstes = oben.first, let letztes = oben.last else { throw fehlt(RundgangZiele.filmStueck) }
        try tippeSichtbar(erstes)
        if oben.count > 1 {
            // Das letzte Kapitel kann erst nach dem ersten Tipp ins Bild rücken (der Zeiger springt an den Anfang der Spanne).
            let neu = stueckZeilen(filmStuecke()).first?.last ?? letztes
            try tippeSichtbar(neu)
        }
        _ = warte(3) { self.stueckStand()?.alleGewaehlt == true }
        let stand = stueckStand()
        vermerk = "Stücke laut App: " + stueckStandText() + "."
        guard let stand, stand.alleGewaehlt else {
            throw RundgangFehler(gesucht: "alle Stücke in der Spanne", stattdessen: stueckStandText())
        }
    }

    /// Wählt genau das erste Stück: das linke sichtbare Stück antippen, bis die App „gewählt 1“ meldet. Ein Tipp setzt den Zeiger an
    /// den Anfang der Spanne; liegt das Stück außerhalb, wächst die Spanne, ein zweiter Tipp macht sie so klein wie das Stück.
    private func waehleErstesStueck() throws {
        for _ in 0..<6 {
            if stueckStand()?.gewaehlt == [1] { return }
            guard let links = szenenZeile().first else { throw fehlt(RundgangZiele.filmStueck) }
            try tippeSichtbar(links)
        }
        guard stueckStand()?.gewaehlt == [1] else {
            throw RundgangFehler(gesucht: "nur das erste Stück gewählt („gewählt 1“)", stattdessen: stueckStandText())
        }
    }

    /// Wartet, bis die App alles als gedreht meldet; sonst bis zu dreimal ein offenes sichtbares Stück antippen und nachdrehen.
    private func allesGedreht() throws {
        for runde in 0...3 {
            if warte(15, { self.stueckStand()?.allesGedreht == true }) {
                vermerk = (runde == 0 ? "Alles mit einer Aufnahme gedreht" : "Alles gedreht nach \(runde) Nachdreh(s)") + ": " + stueckStandText()
                return
            }
            guard runde < 3, let offen = szenenZeile().first(where: { $0.offen }) else { break }
            try tippeSichtbar(offen)
            try aufnahme(sekunden: 9)
        }
        throw RundgangFehler(gesucht: "alle Stücke gedreht", stattdessen: stueckStandText())
    }

    /// Die eingestellte Textgröße („120 Prozent“).
    private func textGroesse() -> String { wert(RundgangZiele.filmTextGroesse) }
    private static let textAmAnfang = "100 Prozent"

    /// Zieht den Text mit zwei Fingern größer; ist er schon am größten, erst kleiner.
    private func textGroesser() throws {
        let vorher = textGroesse()
        let feld = try warteAuf(RundgangZiele.filmText, frist: 5)
        feld.pinch(withScale: 1.4, velocity: 1)
        if !warte(3, { self.textGroesse() != vorher }) { feld.pinch(withScale: 0.7, velocity: -1) }
        guard warte(3, { self.textGroesse() != vorher }) else {
            throw RundgangFehler(gesucht: "eine andere Textgröße nach zwei Fingern", stattdessen: "immer noch „\(vorher)“")
        }
        vermerk = "Textgröße „\(vorher)“ → „\(textGroesse())“."
    }

    /// Schließt die Film-Seite: eine laufende Aufnahme erst stoppen (dabei gibt es kein Zurück), dann Zurück.
    private func filmSchliessen() throws {
        for _ in 0..<2 where da(RundgangZiele.blattZu) { try tippe(RundgangZiele.blattZu, frist: 2) }
        if da(RundgangZiele.filmStopp) { try stoppen() }
        try tippe(RundgangZiele.filmSchliessen, frist: 10)
        try warteWeg(RundgangZiele.filmSchliessen, frist: 20)
    }

    /// Zieht einen Griff in die angegebenen Richtungen; er muss jeder folgen.
    private func zieheBeideRichtungen(_ griff: RundgangStelle, strecken: [CGFloat]) throws {
        let element = try warteAuf(griff, frist: 5)
        for strecke in strecken {
            let vorher = element.frame.midY
            ziehe(element, um: strecke)
            let nachher = element.frame.midY
            let gefolgt = strecke > 0 ? nachher > vorher + 5 : nachher < vorher - 5
            if !gefolgt {
                throw RundgangFehler(
                    gesucht: griff.beschreibung + (strecke > 0 ? " nach unten gezogen" : " nach oben gezogen"),
                    stattdessen: "Lage vorher \(Int(vorher)) pt, nachher \(Int(nachher)) pt")
            }
        }
    }

    /// Zieht einen Griff bis zum Anschlag; ein weiterer Zug darf ihn nicht mehr bewegen, und die Griffe bleiben in ihrer Ordnung.
    private func zieheBisAnschlag(_ griff: RundgangStelle, nachUnten: Bool) throws {
        let element = try warteAuf(griff, frist: 5)
        let hoehe = app.windows.firstMatch.frame.height
        ziehe(element, um: nachUnten ? hoehe : -hoehe)
        let amAnschlag = element.frame.midY
        ziehe(element, um: nachUnten ? 120 : -120)
        let danach = element.frame.midY
        let richtung = nachUnten ? "unten" : "oben"
        if abs(danach - amAnschlag) > 3 {
            throw RundgangFehler(
                gesucht: griff.beschreibung + " bleibt am Anschlag \(richtung) stehen",
                stattdessen: "bewegte sich weiter von \(Int(amAnschlag)) auf \(Int(danach)) pt")
        }
        let (oben, unten) = try griffLagen()
        if !(oben < unten) || danach < 0 || danach > hoehe {
            throw RundgangFehler(
                gesucht: "Griffe in ihrer Ordnung im Fenster nach dem Zug nach \(richtung)",
                stattdessen: "Griff unter dem Bild bei \(Int(oben)) pt, unter der Timeline bei \(Int(unten)) pt")
        }
    }

    /// Ein Zug um `strecke` pt senkrecht; das Ziel bleibt im Fenster.
    private func ziehe(_ element: XCUIElement, um strecke: CGFloat) {
        let rahmen = element.frame
        let hoehe = app.windows.firstMatch.frame.height
        let zielY = min(max(rahmen.midY + strecke, 40), hoehe - 40)
        let ursprung = app.coordinate(withNormalizedOffset: .zero)
        let start = ursprung.withOffset(CGVector(dx: rahmen.midX, dy: rahmen.midY))
        let ziel = ursprung.withOffset(CGVector(dx: rahmen.midX, dy: zielY))
        start.press(forDuration: 0.2, thenDragTo: ziel)
        Thread.sleep(forTimeInterval: 0.6)
    }

    /// Die Lage (Mitte, pt) der beiden Griffe: unter dem Bild, unter der Timeline.
    private func griffLagen() throws -> (CGFloat, CGFloat) {
        let oben = try warteAuf(RundgangZiele.griffBild, frist: 5).frame.midY
        let unten = try warteAuf(RundgangZiele.griffTimeline, frist: 5).frame.midY
        return (oben, unten)
    }

    // MARK: Schnitt

    /// Die Werte der Schnitt-Stücke („Take 2 · 0:05 · …“) in ihrer Reihenfolge.
    private func schnittWerte() -> [String] {
        var werte: [String] = []
        schnittLuecke = nil
        for stelle in 0..<20 {
            let element = finde(RundgangZiele.schnittStueck(stelle))
            guard element.exists else {
                // Auftrag UE: Fehlt eines, obwohl das nächste da ist, liest die App ein Stück nicht vor. Die Liste endet trotzdem hier
                // (die Stellen dahinter wären sonst verschoben), aber der Bericht sagt, woran es liegt.
                if finde(RundgangZiele.schnittStueck(stelle + 1)).exists { schnittLuecke = stelle }
                break
            }
            werte.append(element.value as? String ?? "")
        }
        return werte
    }

    /// Das Stück, das beim letzten Lesen fehlte, obwohl das dahinter da war; nil = keine Lücke.
    private var schnittLuecke: Int?

    /// Was über die Stücke im Bericht steht; eine Lücke wird genannt.
    private func schnittText() -> String {
        let werte = schnittWerte()
        let liste = werte.isEmpty ? "keine Stücke gelesen" : werte.joined(separator: "; ")
        guard let luecke = schnittLuecke else { return liste }
        return liste + "; Stück \(luecke + 1) wird nicht vorgelesen, das dahinter schon (Fehler der App)"
    }

    /// Was nach einem Neustart gleich sein muss: je Stück „Take N · m:ss“, dazu die Zeit des Films.
    private func schnittMerkmale() -> [String] {
        var merkmale = schnittWerte().map { $0.components(separatedBy: " · ").prefix(2).joined(separator: " · ") }
        if let gesamt = Self.zeitenIn(wert(RundgangZiele.schnittFilm)).last {
            merkmale.append("Film \(gesamt) s")
        }
        return merkmale
    }

    /// Auftrag AF: Ist der Schnitt derselbe? Vorgelesen werden nur die Stücke, die die Timeline gerade zeichnet; je nach Rollstand
    /// fehlt eines am Ende (Lauf gh26: vorher zwei, nachher drei Stücke, beide Male 7 s Film). Gleich heißt darum: dieselbe Zeit des
    /// Films, dieselben Stücke, soweit beide Listen reichen, und was die längere mehr hat, füllt genau die Zeit auf, die der
    /// kürzeren zum Film fehlte. Ein wirklich neues Stück macht den Film länger und bleibt rot.
    static func schnittGleich(vorher: [String], jetzt: [String]) -> Bool {
        if vorher == jetzt { return true }
        guard let film = vorher.last, film.hasPrefix("Film "), film == jetzt.last,
              let filmSekunden = Int(film.dropFirst(5).prefix { $0.isNumber }) else { return false }
        let a = Array(vorher.dropLast())
        let b = Array(jetzt.dropLast())
        let kurz = a.count < b.count ? a : b
        let lang = a.count < b.count ? b : a
        guard !kurz.isEmpty, kurz.count < lang.count, Array(lang.prefix(kurz.count)) == kurz else { return false }
        let summeKurz = kurz.reduce(0) { $0 + (zeitenIn($1).first ?? 0) }
        let summeLang = lang.reduce(0) { $0 + (zeitenIn($1).first ?? 0) }
        // Jedes Stück und der Film sind auf ganze Sekunden gerundet (`DauerText.uhr`), also je höchstens eine halbe Sekunde daneben.
        let rest = abs(filmSekunden - summeLang)
        return rest * 2 <= lang.count + 1 && rest < abs(filmSekunden - summeKurz)
    }

    private func gesamtSekunden() -> Int? {
        Self.zeitenIn(wert(RundgangZiele.schnittFilm)).last
    }

    /// Alle Zeiten „m:ss“ in einem Text, in Sekunden.
    static func zeitenIn(_ text: String) -> [Int] {
        guard let muster = try? NSRegularExpression(pattern: "([0-9]+):([0-9]{2})") else { return [] }
        let ns = text as NSString
        return muster.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { treffer -> Int? in
            guard let minuten = Int(ns.substring(with: treffer.range(at: 1))),
                  let sekunden = Int(ns.substring(with: treffer.range(at: 2))) else { return nil }
            return minuten * 60 + sekunden
        }
    }

    /// Die Nummer aus „Take 2 · …“.
    static func takeNummer(_ text: String) -> Int? {
        guard let bereich = text.range(of: "Take ") else { return nil }
        return Int(text[bereich.upperBound...].prefix { $0.isNumber })
    }

    /// Im Schnitt-Modus das längste Stück wählen und sein Ende nach links ziehen: Stück oder Film werden kürzer.
    private func stueckKuerzen() throws {
        try tippe(RundgangZiele.filmModusSchnitt)
        try warteAuf(RundgangZiele.schnittStueck(0), frist: 20)
        let werte = schnittWerte()
        let dauern = werte.map { Self.zeitenIn($0).first ?? 0 }
        guard let laengste = dauern.indices.max(by: { dauern[$0] < dauern[$1] }) else { throw fehlt(RundgangZiele.schnittStueck) }
        let filmVorher = gesamtSekunden()
        try tippe(RundgangZiele.schnittStueck(laengste))
        let kante = try warteAuf(RundgangZiele.kanteEnde, frist: 5)
        // Auftrag SL: Die App rückt das gewählte Stück selbst ins Bild (weich). Der Test schiebt und zoomt nicht, er wartet nur,
        // bis die Kante im Bild ist und still steht (zwei gleiche Lesungen hintereinander). Auftrag TL: Die Finger nimmt eine eigene
        // Fläche über den vorgelesenen Stücken an, darum zählt der Ort und nicht `isHittable`.
        var letzterRahmen = CGRect.null
        let ruhig = warte(5) {
            let rahmen = kante.frame
            defer { letzterRahmen = rahmen }
            return !rahmen.isEmpty && app.frame.contains(rahmen) && rahmen == letzterRahmen
        }
        if !ruhig {
            throw RundgangFehler(gesucht: "die Kante am Ende greifbar im Bild", stattdessen: "Rahmen \(kante.frame)")
        }
        let breite = finde(RundgangZiele.schnittStueck(laengste)).frame.width
        let strecke = max(20, breite * 0.4)
        let start = kante.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.2, thenDragTo: start.withOffset(CGVector(dx: -strecke, dy: 0)))
        let kuerzer = warte(5) {
            let jetzt = Self.zeitenIn(self.wert(RundgangZiele.schnittStueck(laengste))).first ?? Int.max
            if jetzt < dauern[laengste] { return true }
            if let vorher = filmVorher, let film = self.gesamtSekunden(), film < vorher { return true }
            return false
        }
        let nachher = wert(RundgangZiele.schnittStueck(laengste))
        vermerk = "Stück \(laengste + 1): „\(werte[laengste])“ → „\(nachher)“."
        if !kuerzer {
            throw RundgangFehler(gesucht: "Stück \(laengste + 1) kürzer nach dem Zug am Ende", stattdessen: vermerk)
        }
    }

    /// Beim ersten Stück einen anderen Take wählen: Seine Nummer muss sich ändern.
    private func anderenTakeWaehlen() throws {
        try tippe(RundgangZiele.schnittStueck(0))
        let vorher = Self.takeNummer(wert(RundgangZiele.schnittStueck(0)))
        try warteAuf(RundgangZiele.schnittTake, frist: 10)
        let praefix = RundgangZiele.schnittTake.kennung
        var nummern: [Int] = []
        for element in abfrage(RundgangZiele.schnittTake, in: app.descendants(matching: .any)).allElementsBoundByIndex {
            if let zahl = Int(element.identifier.dropFirst(praefix.count)), !nummern.contains(zahl) { nummern.append(zahl) }
        }
        guard let andere = nummern.first(where: { $0 != vorher }) else {
            throw RundgangFehler(gesucht: "einen zweiten Take beim ersten Stück", stattdessen: "Takes: \(nummern)")
        }
        try tippeUnten(RundgangStelle(absicht: "Take \(andere) (Schnitt)", kennung: praefix + String(andere)))
        let gewechselt = warte(5) {
            Self.takeNummer(self.wert(RundgangZiele.schnittStueck(0))) == andere
        }
        vermerk = "Take \(vorher.map { String($0) } ?? "?") → \(andere)."
        if !gewechselt {
            throw RundgangFehler(
                gesucht: "Stück 1 mit Take \(andere)",
                stattdessen: wert(RundgangZiele.schnittStueck(0)))
        }
    }

    /// Tippt etwas im Bereich unter der Timeline an. Liegt es tiefer, rollt der Finger nur dort (`insBild` wischt in der Mitte des
    /// Bildschirms, im Schnitt liegen da der Griff und die Timeline).
    private func tippeUnten(_ stelle: RundgangStelle) throws {
        let element = try warteAuf(stelle, frist: 5)
        for _ in 0..<4 {
            if element.isHittable { break }
            let fenster = app.windows.firstMatch.frame
            let von = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: fenster.midX, dy: fenster.maxY - 80))
            von.press(forDuration: 0.05, thenDragTo: von.withOffset(CGVector(dx: 0, dy: -140)))
            Thread.sleep(forTimeInterval: 0.4)
        }
        guard element.exists, element.isHittable else { throw fehlt(stelle) }
        element.tap()
    }

    /// Auftrag SN: Liste | Raster steht in der Zeile über den Takes, im Raster höher als in der Liste; darum nicht über `schalterSchnell`.
    /// Bei nur einem Take gibt es den Schalter nicht, das erste Stück aus Weg 1 hat zwei.
    private func takesUmschalten() throws {
        var tipps = 0
        for _ in 0..<Self.schalterRunden {
            for ziel in [RundgangZiele.takesRaster, RundgangZiele.takesListe] {
                try tippeUnten(ziel)
                tipps += 1
            }
        }
        guard app.state == .runningForeground, warte(3, { self.gewaehlt(RundgangZiele.takesListe) }) else {
            throw RundgangFehler(gesucht: "„Liste“ gewählt nach \(tipps) schnellen Tipps", stattdessen: sichtbar())
        }
        schalterGeprueft.insert(RundgangZiele.schalterSchnittTakes.absicht)
        vermerk = "\(tipps) Tipps."
    }

    /// Wählt ein Stück, der Zeiger steht dann darin, und trennt es dort: ein Stück mehr, der Film bleibt gleich lang.
    private func stueckTrennen(_ stelle: Int) throws {
        let vorher = schnittWerte()
        let filmVorher = gesamtSekunden()
        try tippe(RundgangZiele.schnittStueck(stelle))
        if !warte(2, { self.finde(RundgangZiele.trennen).exists && self.finde(RundgangZiele.trennen).isEnabled }), vorher.count > 1 {
            // Der Zeiger steht schon im Stück, aber an seinem Rand: über das Stück daneben kommt er in die Mitte.
            try tippe(RundgangZiele.schnittStueck(stelle == 0 ? 1 : stelle - 1))
            try tippe(RundgangZiele.schnittStueck(stelle))
        }
        guard warte(3, { self.finde(RundgangZiele.trennen).exists && self.finde(RundgangZiele.trennen).isEnabled }) else {
            throw RundgangFehler(
                gesucht: "„Trennen“ bereit, Zeiger mitten in Stück \(stelle + 1)",
                stattdessen: "Film \(wert(RundgangZiele.schnittFilm)); " + vorher.joined(separator: "; "))
        }
        try tippe(RundgangZiele.trennen)
        let getrennt = warte(5) { self.schnittWerte().count == vorher.count + 1 }
        vermerk = schnittText()
        if !getrennt || gesamtSekunden() != filmVorher {
            throw RundgangFehler(
                gesucht: "\(vorher.count + 1) Stücke und der Film so lang wie vorher (\(filmVorher ?? -1) s)",
                stattdessen: "Film \(wert(RundgangZiele.schnittFilm)); " + vermerk)
        }
    }

    /// Wählt ein Stück und nimmt es aus dem Film: ein Stück weniger, der Film ist kürzer.
    private func stueckEntfernen(_ stelle: Int) throws {
        let vorher = schnittWerte()
        let filmVorher = gesamtSekunden() ?? 0
        try tippe(RundgangZiele.schnittStueck(stelle))
        try tippe(RundgangZiele.entfernen, frist: 5)
        let weg = warte(5) { self.schnittWerte().count == vorher.count - 1 && (self.gesamtSekunden() ?? Int.max) < filmVorher }
        vermerk = "Film \(filmVorher) s → \(gesamtSekunden() ?? -1) s; " + schnittText()
        if !weg {
            throw RundgangFehler(gesucht: "\(vorher.count - 1) Stücke und einen kürzeren Film", stattdessen: vermerk)
        }
    }

    /// Setzt eine Blende an eine Schnittstelle; ihre Dauer steht danach auf 0,5 s, der Film bleibt gleich lang.
    private func blendeSetzen(naht: Int) throws {
        let filmVorher = gesamtSekunden()
        try tippe(RundgangZiele.schnittNaht(naht), frist: 5)
        try tippe(RundgangZiele.uebergangBlende, frist: 5)
        let gesetzt = warte(5) {
            self.gewaehlt(RundgangZiele.uebergangBlende) && self.wert(RundgangZiele.uebergangDauer) == "0,5 s"
        }
        vermerk = "Dauer „" + wert(RundgangZiele.uebergangDauer) + "“, Film \(gesamtSekunden() ?? -1) s."
        if !gesetzt || gesamtSekunden() != filmVorher {
            throw RundgangFehler(
                gesucht: "eine Blende von 0,5 s und der Film so lang wie vorher (\(filmVorher ?? -1) s)", stattdessen: vermerk)
        }
    }

    /// Auftrag UE: Nach der Wahl spielt die Stelle einmal; danach steht der Film, und der Knopf heißt wieder „Abspielen“.
    /// (Wie weit sie lief, steht im Protokoll: „Vorschau fertig bei …“ oder „Abspielen hängt …“.)
    private func vorschauHaelt() throws {
        let knopf = try warteAuf(RundgangZiele.schnittAbspielen, frist: 5)
        let start = Date()
        let steht = warte(30) { knopf.label == "Abspielen" }
        vermerk = "Knopf „\(knopf.label)“ nach \(Int(Date().timeIntervalSince(start))) s, Film \(wert(RundgangZiele.schnittFilm))."
        if !steht {
            throw RundgangFehler(gesucht: "die Vorschau zu Ende, der Knopf heißt „Abspielen“", stattdessen: vermerk)
        }
    }

    /// Auftrag SI: tippt „Film sichern“ oben rechts, wartet auf „In Fotos ansehen“ und prüft die Länge: Der Wert des Knopfes nennt,
    /// wie lang der Film in Fotos ist und wie lang er im Schnitt war („In Fotos N ms, im Schnitt M ms“). Beide müssen bis auf
    /// `fotosSpielraumMs` gleich sein, und die Schnitt-Länge muss zur Zeit über der Timeline passen (die zeigt nur ganze Sekunden).
    /// Auftrag AF: Darf Cutr Fotos nicht lesen, steht dort „Datei N ms, im Schnitt M ms“. Dann misst der Test den Film selbst nach:
    /// die neue Datei im Fotos-Ordner des Simulators (`filmImFotosOrdner`). Findet er sie nicht, gilt die Datei, die nach Fotos ging.
    private func filmSichern() throws {
        let start = Date()
        // Steht noch das Ergebnis von einem früheren Sichern da, erst weg damit (es geht, sobald man etwas anderes antippt): sonst
        // gälte sein „In Fotos ansehen“ als neues.
        if da(RundgangZiele.filmInFotos) || da(RundgangZiele.filmSichernNochmal) {
            try tippe(RundgangZiele.schnittStueck(0), frist: 3)
            _ = warte(3) { !self.da(RundgangZiele.filmInFotos) && !self.da(RundgangZiele.filmSichernNochmal) }
        }
        let filmSekunden = gesamtSekunden()
        _ = warte(30) { self.da(RundgangZiele.filmSichern) && self.finde(RundgangZiele.filmSichern).isEnabled }
        try tippe(RundgangZiele.filmSichern)
        let ende = warte(150) { self.da(RundgangZiele.filmInFotos) || self.da(RundgangZiele.filmSichernNochmal) }
        if !ende || da(RundgangZiele.filmSichernNochmal) {
            throw RundgangFehler(gesucht: RundgangZiele.filmInFotos.beschreibung, stattdessen: sichtbar())
        }
        let sekunden = Int(Date().timeIntervalSince(start))
        let angabe = wert(RundgangZiele.filmInFotos)
        let laengen = Self.zahlenVorMs(angabe)
        guard laengen.count == 2 else {
            throw RundgangFehler(
                gesucht: "„In Fotos N ms, im Schnitt M ms“ an „In Fotos ansehen“", stattdessen: "„\(angabe)“")
        }
        var gesichert = laengen[0]
        var quelle = "aus Fotos gelesen"
        if !angabe.hasPrefix("In Fotos ") {
            if let gemessen = Self.filmImFotosOrdner(neuerAls: start) {
                gesichert = gemessen
                quelle = "im Fotos-Ordner nachgemessen"
            } else {
                quelle = "Länge der Datei, die nach Fotos ging; Cutr darf Fotos hier nicht lesen"
            }
        }
        let imSchnitt = laengen[1]
        vermerk = "Film nach \(sekunden) s in Fotos: \(gesichert) ms (\(quelle)), im Schnitt \(imSchnitt) ms"
            + (filmSekunden.map { ", Timeline \($0) s." } ?? ".")
        if abs(gesichert - imSchnitt) > Self.fotosSpielraumMs {
            throw RundgangFehler(gesucht: "Film in Fotos so lang wie im Schnitt", stattdessen: vermerk)
        }
        if let filmSekunden, abs(imSchnitt - filmSekunden * 1000) > Self.timelineSpielraumMs {
            throw RundgangFehler(gesucht: "Länge im Schnitt passend zur Zeit über der Timeline", stattdessen: vermerk)
        }
    }

    /// Auftrag AF: die Länge (ms) des neuesten Films, der seit `start` in den Fotos-Ordner des Simulators kam (`RUNDGANG_FOTOS`,
    /// gesetzt von ci.sh). nil, wenn der Ordner nicht bekannt ist oder kein neuer Film darin liegt.
    static func filmImFotosOrdner(neuerAls start: Date) -> Int? {
        let pfad = ProcessInfo.processInfo.environment["RUNDGANG_FOTOS"] ?? ""
        guard !pfad.isEmpty, let liste = FileManager.default.enumerator(
            at: URL(fileURLWithPath: pfad), includingPropertiesForKeys: [.creationDateKey, .contentModificationDateKey]) else { return nil }
        var neueste: (datei: URL, zeit: Date)?
        while let datei = liste.nextObject() as? URL {
            guard ["mov", "mp4", "m4v"].contains(datei.pathExtension.lowercased()),
                  let werte = try? datei.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey]) else { continue }
            let zeit = max(werte.creationDate ?? .distantPast, werte.contentModificationDate ?? .distantPast)
            if zeit >= start, zeit > (neueste?.zeit ?? .distantPast) { neueste = (datei, zeit) }
        }
        guard let neueste else { return nil }
        let dauer = AVURLAsset(url: neueste.datei).duration.seconds
        guard dauer.isFinite, dauer > 0 else { return nil }
        return Int((dauer * 1000).rounded())
    }

    /// Gleich wie `GesichertLaenge.spielraumMs` im Kern (den dieses Ziel nicht einbindet).
    static let fotosSpielraumMs = 250
    /// Die Zeit über der Timeline zeigt ganze Sekunden; dazu ein Bild Spiel.
    static let timelineSpielraumMs = 1100

    /// Alle ganzen Zahlen direkt vor „ ms“ in einem Text („In Fotos 9120 ms, im Schnitt 9133 ms“ → [9120, 9133]).
    static func zahlenVorMs(_ text: String) -> [Int] {
        guard let muster = try? NSRegularExpression(pattern: "([0-9]+) ms") else { return [] }
        let ns = text as NSString
        return muster.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { treffer -> Int? in
            Int(ns.substring(with: treffer.range(at: 1)))
        }
    }

    // MARK: - Schalter (Auftrag SI)

    /// So oft schaltet der Rundgang jeden Schalter um (je Runde einmal auf jeden Platz).
    static let schalterRunden = 10
    /// So viel Zeit (s) hält Weg 4 für die Schalter frei. Auftrag UE, aus dem Log des Mac-Laufs: ein Tipp gut 0,8 s; auf den Tabs 90
    /// Tipps, im Verlauf 60, dazu ein Neustart und die Wege.
    static let schalterReserve: TimeInterval = 170

    /// Build 18 stürzte im Schalter ab (Inhalt des `ForEach` auf dem Faden AsyncRenderer). Darum: jeden der Schalter, der gerade zu
    /// sehen ist, `schalterRunden`-mal schnell durch alle Plätze schalten, ohne Pause dazwischen. Danach muss die App noch vorne
    /// laufen und der zuletzt getippte Platz gewählt sein; zum Schluss steht wieder der Platz vom Anfang. Fehlt ein Schalter, ist
    /// das hier kein Fehler (der Bericht nennt am Ende, welche der Rundgang nie erreicht hat).
    private func schalterSchnell(_ gruppen: [RundgangStelle]) throws {
        var geschafft: [String] = []
        var fehler: [String] = []
        for gruppe in gruppen {
            let plaetze = abfrage(gruppe, in: app.buttons).allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
            var kennungen = plaetze.map { $0.identifier }
            guard kennungen.count >= 2 else { continue }
            let anfang = plaetze.first(where: { $0.isSelected })?.identifier
            // Der gewählte Platz kommt zuletzt dran: So ändert jeder Tipp die Wahl.
            if let anfang, let stelle = kennungen.firstIndex(of: anfang) {
                kennungen.append(kennungen.remove(at: stelle))
            }
            var tipps = 0
            var zuletzt = ""
            runden: for _ in 0..<Self.schalterRunden {
                for kennung in kennungen {
                    let platz = app.buttons.matching(identifier: kennung).firstMatch
                    guard platz.exists, platz.isHittable else { break runden }
                    platz.tap()
                    tipps += 1
                    zuletzt = kennung
                }
            }
            if app.state != .runningForeground {
                throw RundgangFehler(
                    gesucht: "die App vorne nach \(tipps) schnellen Tipps auf " + gruppe.absicht,
                    stattdessen: "App läuft nicht mehr (Absturz?)")
            }
            let letzter = RundgangStelle(absicht: gruppe.absicht, kennung: zuletzt)
            if tipps < Self.schalterRunden * kennungen.count {
                fehler.append("\(gruppe.absicht): nur \(tipps) Tipps, dann war ein Platz weg")
            } else if !warte(3, { self.gewaehlt(letzter) }) {
                fehler.append("\(gruppe.absicht): „\(zuletzt)“ nach dem letzten Tipp nicht gewählt")
            } else {
                geschafft.append("\(gruppe.absicht) \(tipps)×")
                schalterGeprueft.insert(gruppe.absicht)
            }
            if let anfang, anfang != zuletzt {
                let platz = app.buttons.matching(identifier: anfang).firstMatch
                if platz.exists, platz.isHittable { platz.tap() }
            }
        }
        vermerk = (geschafft.isEmpty ? "Kein Schalter zu sehen" : geschafft.joined(separator: ", ")) + "."
        if !fehler.isEmpty {
            throw RundgangFehler(gesucht: "jeden Schalter \(Self.schalterRunden)-mal schnell umgeschaltet", stattdessen: fehler.joined(separator: "; "))
        }
    }

    /// Auf den Tabs: alle Schalter, die da sind; im Dashboard auch die im Kalender (erst nach „Kalender“ zu sehen).
    private func schalterAufTabs() throws {
        if restzeit < 45 {
            throw RundgangFehler(gesucht: "Zeit für die Schalter auf den Tabs", stattdessen: "Rundgang-Frist fast vorbei")
        }
        var fehler: [String] = []
        var gesehen: [String] = []
        // Archiv und Kanal haben keinen Schalter, den es zu sehen gibt (`RundgangZiele.schalterOhneWeg`).
        for tab in [RundgangZiele.tabDashboard, RundgangZiele.tabDreh] {
            try tabGrundansicht(tab)
            do { try schalterSchnell(RundgangZiele.schalterTabs) } catch { fehler.append((error as? RundgangFehler)?.text ?? String(describing: error)) }
            gesehen.append(vermerk)
        }
        try tabGrundansicht(RundgangZiele.tabDashboard)
        let kalender = RundgangStelle(absicht: "Kalender (Dashboard)", kennung: Bedienkennung.rhythmus("ansicht_kalender"))
        let heute = RundgangStelle(absicht: "Heute (Dashboard)", kennung: Bedienkennung.rhythmus("ansicht_heute"))
        if da(kalender), !gewaehlt(kalender) {
            try tippe(kalender, frist: 3)
            do { try schalterSchnell([RundgangZiele.schalterRhythmusZeitraum]) } catch { fehler.append((error as? RundgangFehler)?.text ?? String(describing: error)) }
            gesehen.append(vermerk)
            if da(heute) { try tippe(heute, frist: 3) }
        }
        vermerk = gesehen.joined(separator: " ")
        if !fehler.isEmpty {
            throw RundgangFehler(gesucht: "jeden Schalter auf den Tabs umgeschaltet", stattdessen: fehler.joined(separator: "; "))
        }
    }

    /// Auftrag UE: Aufrufe | Follower und der Zeitraum stehen auf der Seite Verlauf. Deren Knopf gibt es im Dashboard erst, wenn die App
    /// Zahlen hat; die echte App holt noch keine. Darum startet sie hier neu mit erfundenen Zahlen. Kommt als Letztes, damit alle anderen
    /// Wege die App so sehen, wie sie ist.
    private func schalterImVerlauf() throws {
        if restzeit < 60 {
            throw RundgangFehler(gesucht: "Zeit für die Schalter im Verlauf", stattdessen: "Rundgang-Frist fast vorbei")
        }
        starte([Self.schalter, Self.zahlenSchalter])
        try warteTabsOderAnmelden()
        try tabGrundansicht(RundgangZiele.tabDashboard)
        try tippe(RundgangZiele.verlaufKnopf, frist: 15)
        try warteAuf(RundgangZiele.schalterVerlaufWert)
        try schalterSchnell([RundgangZiele.schalterVerlaufWert])
        var umgeschaltet = vermerk
        // Erst danach schieben: Der Zeitraum steht unter dem Diagramm und kann hinter der Tab-Leiste liegen.
        let zeitraum = try warteAuf(RundgangZiele.schalterDiagrammZeitraum)
        insBild(zeitraum, rand: 120)
        try schalterSchnell([RundgangZiele.schalterDiagrammZeitraum])
        umgeschaltet += " " + vermerk
        try zurueckBis(RundgangZiele.verlaufKnopf)
        vermerk = umgeschaltet
    }

    // MARK: - Zeiten aus dem Protokoll der App (Nachtrag 2)

    /// RG3: `RUNDGANG_PROTOKOLL` aus `app/ci.sh rundgang`, sonst `protokoll.txt` im Ergebnis-Ordner. Der Test gibt den Pfad der App
    /// bei jedem Start mit (`starte`); den Daten-Ordner der App muss niemand kennen.
    private var protokollPfad: String {
        let pfad = ProcessInfo.processInfo.environment["RUNDGANG_PROTOKOLL"] ?? ""
        return pfad.isEmpty ? ordner.appendingPathComponent("protokoll.txt").path : pfad
    }

    /// Zum Lesen: der feste Ort; schreibt die App dort nicht (Ordner nicht beschreibbar), ihr Daten-Ordner, wenn `app/ci.sh` ihn kennt.
    private var protokollLesePfad: String? {
        let rueckfall = ProcessInfo.processInfo.environment["RUNDGANG_PROTOKOLL_APP"] ?? ""
        return [protokollPfad, rueckfall].first { !$0.isEmpty && FileManager.default.isReadableFile(atPath: $0) }
    }

    private var protokollDa: Bool { protokollLesePfad != nil }

    /// Die Zeilen eines Bereichs („zeit“, „haupt-faden“). Die Datei wird ab 400 KB gekürzt: neue Zeilen nur über die Menge erkennen.
    private func protokollZeilen(_ bereich: String) -> [String] {
        guard let pfad = protokollLesePfad, let text = try? String(contentsOfFile: pfad, encoding: .utf8) else { return [] }
        let marke = "[" + bereich + "] "
        return text.split(separator: "\n").map { String($0) }.filter { $0.contains(marke) }
    }

    /// „… [zeit] Knopf start wirkt nach 123 ms“ → 123.
    static func wirktNach(_ zeile: String, knopf: String) -> Int? {
        guard let bereich = zeile.range(of: "Knopf " + knopf + " wirkt nach ") else { return nil }
        return Int(zeile[bereich.upperBound...].prefix { $0.isNumber })
    }

    /// „… [haupt-faden] stand 812 ms“ → 812.
    static func hauptFadenMs(_ zeile: String) -> Int? {
        guard let bereich = zeile.range(of: "[haupt-faden] stand ") else { return nil }
        return Int(zeile[bereich.upperBound...].prefix { $0.isNumber })
    }

    /// Auftrag WG: „… stand 812 ms · Seite dreh › video · zuletzt Tipp bei 120,640 vor 35 ms“ → „Seite dreh › video · zuletzt …“;
    /// nil bei Zeilen ohne Umstand (ältere App).
    static func hauptFadenUmstand(_ zeile: String) -> String? {
        guard let bereich = zeile.range(of: "[haupt-faden] stand "), let rest = zeile[bereich.upperBound...].range(of: " ms · ")
        else { return nil }
        return String(zeile[rest.upperBound...])
    }

    /// Tippt einen Knopf der Film-Seite und liest, wie lange er bis zur Wirkung brauchte. Fehlt die Zeile, war der Tipp ohne
    /// Wirkung (oder, mit `mussZeile: false`, ein Weg ohne Messung wie Stopp im Nachlauf).
    private func tippeGemessen(_ stelle: RundgangStelle, knopf: String, grenzeMs: Int, mussZeile: Bool = true) throws {
        let vorher = Set(protokollZeilen("zeit"))
        try tippe(stelle, frist: 5)
        guard protokollDa else {
            zeiten.append(RundgangZeit(weg: wegNummer, was: "Knopf " + knopf, ms: nil, grenzeMs: grenzeMs))
            return
        }
        var ms: Int?
        _ = warte(10) {
            ms = self.protokollZeilen("zeit").filter { !vorher.contains($0) }.compactMap { Self.wirktNach($0, knopf: knopf) }.first
            return ms != nil
        }
        zeiten.append(RundgangZeit(weg: wegNummer, was: "Knopf " + knopf, ms: ms, grenzeMs: grenzeMs))
        guard let ms else {
            if mussZeile {
                throw RundgangFehler(
                    gesucht: "Protokoll-Zeile „Knopf \(knopf) wirkt nach … ms“ nach dem Tipp auf " + stelle.absicht,
                    stattdessen: "keine in 10 s (Tipp ohne Wirkung?); Stand „\(filmStand())“")
            }
            vermerkDazu("Knopf \(knopf) ohne Zeit-Zeile.")
            return
        }
        if ms > grenzeMs {
            throw RundgangFehler(gesucht: "Knopf \(knopf) wirkt in höchstens \(grenzeMs) ms", stattdessen: "\(ms) ms")
        }
    }

    /// Stand der Haupt-Faden während eines Wegs länger als 0,5 s, wartete jeder Tipp in dieser Zeit so lange. Auftrag AS: nur ein
    /// Hinweis im Bericht (die Stillstände kommen meist vom Test-Rechner und vom Auslesen durch den Test), nie rot.
    private func merkeHauptFaden(seit vorher: Set<String>) {
        guard protokollDa else {
            vermerk = "Protokoll der App nicht lesbar: ohne Messung."
            return
        }
        let neu = protokollZeilen("haupt-faden").filter { !vorher.contains($0) }
        // Auftrag WG: Zu jedem Stillstand steht im Bericht, auf welcher Seite er war und was zuletzt getippt wurde.
        var lange: [(ms: Int, umstand: String?)] = []
        for zeile in neu {
            guard let ms = Self.hauptFadenMs(zeile), ms > Self.grenzeTipp else { continue }
            lange.append((ms: ms, umstand: Self.hauptFadenUmstand(zeile)))
        }
        for stillstand in lange {
            zeiten.append(RundgangZeit(
                weg: wegNummer, was: "Haupt-Faden stand", ms: stillstand.ms, grenzeMs: Self.grenzeTipp, hinweis: true))
        }
        vermerk = "Hinweis: \(neu.count) Meldungen über 400 ms, \(lange.count) über \(Self.grenzeTipp) ms."
        if !lange.isEmpty {
            let liste = lange.map { stillstand in
                stillstand.umstand.map { "\(stillstand.ms) ms (\($0))" } ?? "\(stillstand.ms) ms"
            }
            vermerkDazu(liste.joined(separator: "; "))
        }
    }

    /// Auftrag AS: Rot wird ein Weg nur durch eigene Arbeit der App über 100 ms („[arbeit] Name N ms“, die App schreibt die Zeile
    /// erst über `Stillstand.arbeitGrenzeMs`).
    private func pruefeArbeit(seit vorher: Set<String>) throws {
        // RG3: Ohne Protokoll ist nichts gemessen; das ist nicht „gut“.
        guard protokollDa else {
            throw RundgangFehler(gesucht: "Protokoll der App unter " + protokollPfad, stattdessen: "nicht lesbar: ohne Messung")
        }
        var lange: [String] = []
        for zeile in protokollZeilen("arbeit") where !vorher.contains(zeile) {
            guard let ms = Self.arbeitMs(zeile), ms > Self.grenzeArbeit else { continue }
            zeiten.append(RundgangZeit(weg: wegNummer, was: "Arbeit " + Self.arbeitName(zeile), ms: ms, grenzeMs: Self.grenzeArbeit))
            lange.append(Self.arbeitName(zeile) + " \(ms) ms")
        }
        vermerk = "\(lange.count) Arbeiten über \(Self.grenzeArbeit) ms."
        if !lange.isEmpty {
            throw RundgangFehler(
                gesucht: "keine eigene Arbeit der App über \(Self.grenzeArbeit) ms", stattdessen: lange.joined(separator: "; "))
        }
    }

    /// „… [arbeit] Bestand rechnen 230 ms“ → 230.
    static func arbeitMs(_ zeile: String) -> Int? {
        guard zeile.hasSuffix(" ms") else { return nil }
        let ohne = zeile.dropLast(3)
        let ziffern = ohne.reversed().prefix { $0.isNumber }
        return ziffern.isEmpty ? nil : Int(String(ziffern.reversed()))
    }

    /// „… [arbeit] Bestand rechnen 230 ms“ → „Bestand rechnen“.
    static func arbeitName(_ zeile: String) -> String {
        guard let bereich = zeile.range(of: "[arbeit] ") else { return zeile }
        var name = String(zeile[bereich.upperBound...])
        if name.hasSuffix(" ms") { name = String(name.dropLast(3)) }
        while let letztes = name.last, letztes.isNumber { name.removeLast() }
        return name.trimmingCharacters(in: .whitespaces)
    }

    /// Auftrag AS: Steht im Schnitt „Aufnahme fehlt“ (nach einer Aufnahme immer ein Fehler), die Werte der Stücke und der
    /// Befund der App („[schnitt] Bilder fehlen: …“); nil, wenn jedes Stück ein Bild hat.
    private func aufnahmeFehltText() -> String? {
        let werte = schnittWerte()
        guard werte.contains(where: { $0.contains(RundgangZiele.aufnahmeFehlt) }) else { return nil }
        var text = werte.joined(separator: "; ")
        if let befund = protokollZeilen("schnitt").last(where: { $0.contains("Bilder fehlen") }) {
            text += " · Protokoll: " + befund
        }
        return text
    }

    /// Wirft, wenn im Schnitt „Aufnahme fehlt“ steht.
    private func pruefeKeineFehlendeAufnahme() throws {
        if let text = aufnahmeFehltText() {
            throw RundgangFehler(gesucht: "jedes Stück mit Bild (kein „\(RundgangZiele.aufnahmeFehlt)“)", stattdessen: text)
        }
    }

    // MARK: - Suchen, Warten, Tippen

    private func abfrage(_ stelle: RundgangStelle, in basis: XCUIElementQuery) -> XCUIElementQuery {
        var teile = [
            stelle.anfang
                ? NSPredicate(format: "identifier BEGINSWITH %@", stelle.kennung)
                : NSPredicate(format: "identifier == %@", stelle.kennung)
        ]
        if let beschriftung = stelle.beschriftung { teile.append(NSPredicate(format: "label CONTAINS %@", beschriftung)) }
        if let muster = stelle.muster { teile.append(NSPredicate(format: "label MATCHES %@", muster)) }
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

    /// Der vorgelesene Wert einer Stelle, leer, wenn sie fehlt (Eigenschaften eines fehlenden Elements zählen als Testfehler).
    private func wert(_ stelle: RundgangStelle) -> String {
        let element = finde(stelle)
        return element.exists ? element.value as? String ?? "" : ""
    }

    /// Ist die Stelle da und gewählt?
    private func gewaehlt(_ stelle: RundgangStelle) -> Bool {
        let element = finde(stelle)
        return element.exists && element.isSelected
    }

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
        // Liegt es außerhalb des Bildes (lange Liste, oben hinaus geschoben), wie ein Mensch hinein wischen (Auftrag WG: beide
        // Richtungen, in kleinen Schritten statt eines weiten Wischers).
        if !element.isHittable { insBild(element, rand: 60) }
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

    /// Schreibt in ein Feld; Return schließt danach die Tastatur (Nachtrag 3) und schickt das Feld ab, wenn es das kann.
    private func schreibe(_ text: String, in feld: RundgangStelle, frist: TimeInterval = 10, mitReturn: Bool = true) throws {
        try tippe(feld, frist: frist)
        if !warte(5, { self.app.keyboards.firstMatch.exists }) {
            vermerkDazu("Keine Bildschirm-Tastatur sichtbar; getippt wurde trotzdem.")
        }
        app.typeText(mitReturn ? text + "\n" : text)
        Thread.sleep(forTimeInterval: 0.4)
    }

    /// Fragen des Systems (Kamera, Mikrofon, Fotos, lokales Netz, Tastatur-Hinweise) beantworten; `app/ci.sh rundgang` erteilt die
    /// Rechte und schaltet die Hinweise vorher ab, das hier ist der Rückfall.
    private func erlaubeSystemFragen() {
        let frage = springboard.alerts.firstMatch
        guard frage.exists else { return }
        let worte = [
            "Allow", "Erlauben", "OK", "Allow Full Access", "Allow Access to All Photos", "Zugriff auf alle Fotos erlauben",
            "Allow While Using App", "Beim Verwenden der App erlauben", "Continue", "Weiter",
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

    private func vermerkDazu(_ satz: String) {
        vermerk = vermerk.isEmpty ? satz : vermerk + " " + satz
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

    /// Ein Weg: läuft, bis ein Schritt nicht weitergeht (dann ist der Weg „nicht gut“) oder alle Schritte durch sind. Danach
    /// vermerkt er Stillstände des Haupt-Fadens (nur Hinweis) und prüft die eigene Arbeit der App (rot über 100 ms).
    private func weg(_ nummer: String, _ titel: String, mindestens: TimeInterval, _ ablauf: () throws -> Void) {
        wegNummer = nummer
        guard restzeit >= mindestens else {
            wege.append(RundgangWeg(nummer: nummer, titel: titel, gut: false, ergebnis: "nicht gelaufen: Rundgang-Frist fast vorbei"))
            schreibeBericht()
            return
        }
        let vorher = zeilen.count
        let hauptVorher = Set(protokollZeilen("haupt-faden"))
        let arbeitVorher = Set(protokollZeilen("arbeit"))
        var abbruch: String?
        do {
            try ablauf()
        } catch let fehler as RundgangAbbruch {
            abbruch = "bricht ab bei „\(fehler.schritt)“"
        } catch {
            abbruch = "bricht ab: \(error)"
        }
        try? schritt("Stillstände des Haupt-Fadens (nur Hinweis)", weich: true) { merkeHauptFaden(seit: hauptVorher) }
        try? schritt("Keine eigene Arbeit der App über 100 ms", weich: true) { try pruefeArbeit(seit: arbeitVorher) }
        let rote = zeilen[vorher...].filter { !$0.gut }.map { $0.schritt }
        let ergebnis = abbruch ?? (rote.isEmpty ? "durch" : "durch, aber nicht gut: " + rote.joined(separator: ", "))
        wege.append(RundgangWeg(nummer: nummer, titel: titel, gut: abbruch == nil && rote.isEmpty, ergebnis: ergebnis))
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
        var text = "# Rundgang (Aufträge RG, RG2)\n\n"
        text += "Lauf seit \(Int(Date().timeIntervalSince(beginn))) s, Frist \(Int(gesamtFrist)) s. "
        text += "Protokoll der App: " + (protokollDa ? "lesbar" : "nicht lesbar (Zeiten ohne Messung)") + ". "
        text += "Fotos und `_baum.txt` (bei Fehlern) liegen daneben.\n\n"
        text += "## Wege\n\n| Weg | Was | gut? | Ergebnis |\n|---|---|---|---|\n"
        for w in wege {
            text += "| \(w.nummer) | \(zelle(w.titel)) | \(w.gut ? "gut" : "**nicht**") | \(zelle(w.ergebnis)) |\n"
        }
        text += "\n## Zeiten (gemessen in der App)\n\n| Weg | Was | ms | Grenze | gut? |\n|---|---|---|---|---|\n"
        for z in zeiten {
            let gut = z.ms.map { $0 <= z.grenzeMs ? "gut" : (z.hinweis ? "Hinweis" : "**nicht**") } ?? "ohne Messung"
            text += "| \(z.weg) | \(z.was) | \(z.ms.map { String($0) } ?? "–") | \(z.grenzeMs) | \(gut) |\n"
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

/// Eine Zeit aus dem Protokoll der App (nil: nicht gemessen).
struct RundgangZeit {
    let weg: String
    let was: String
    let ms: Int?
    let grenzeMs: Int
    /// Auftrag AS: über der Grenze nur ein Hinweis, nicht rot (Stillstände des Haupt-Fadens).
    var hinweis = false
}
