import SwiftUI
import DrehKern

// Auftrag E04: der Dreh eines Videos auf der Aufnahme-Seite, mit einem iPhone. Hier wird nur verdrahtet: Die Dreh-Steuerung
// (`DrehSteuerung`) bekommt Kamera und Zuhörer über den Aufnahme-Dienst (`AufnahmeAusruestung`, E03), die Knöpfe der Seite
// gehen über `DrehSeite.befehl` an sie, und was die Seite zeigt, kommt aus `DrehSeite` (Kern). Jedes Ereignis geht sofort über
// den Abgleich in die Ereignis-Datei des Drehs; nach einem Absturz oder Neustart findet `DrehSeite.offenerDreh` den Dreh wieder.

/// Was der Dreh-Lauf von der App braucht (der Zustand der App bleibt so außerhalb).
struct DrehUmgebung {
    /// Die gespeicherten Drehs aller Videos mit ihren Ereignissen.
    var drehs: @MainActor () -> [DrehMitEreignissen]
    /// Das Video, wie es jetzt gespeichert ist.
    var video: @MainActor () -> Video?
    /// Führt einen Schritt des Kerns aus (Dreh speichern, Sprech-Art am Video).
    var ausfuehren: @MainActor (Schritt) async -> SchrittAusgang
    /// Jetzt (der Kern liest nie die Uhr).
    var jetzt: @MainActor () -> Zeitpunkt
}

@MainActor
@Observable
final class DrehLauf {
    let videoId: Kennung
    let plan: Plan
    /// Wörter je Minute des Kanals.
    let tempo: Int?
    private let format: Format?
    private let abgleich: AbgleichDienst
    private let einstellungen: SteuerungsEinstellungen
    @ObservationIgnored private let umgebung: DrehUmgebung
    /// Die Seite geht zu (Gerüst).
    @ObservationIgnored var schliessen: () -> Void = {}

    // Für die Seite
    private(set) var ausruestung: AufnahmeAusruestung?
    private(set) var kameraSeite: KameraSeite = .vorn
    /// Der Stand der Steuerung; nil = noch kein Dreh auf dieser Seite.
    private(set) var stand: DrehSeitenStand?
    private(set) var dreh: Dreh?
    /// Die Ereignisse des laufenden Drehs (neuer als die gespeicherten Drehs der App).
    private(set) var ereignisse: [Ereignis] = []
    /// Die Seite kann gezeigt werden (Kamera vorbereitet, ein offener Dreh wiedergefunden).
    private(set) var bereit = false
    private(set) var fehler: String?
    /// Ein Befehl läuft gerade: Die Knöpfe warten.
    private(set) var beschaeftigt = false
    /// Ablesen oder Frei: gilt im ganzen Dreh (Ereignis am Anfang) und steht am Video (`dreh_text`).
    private(set) var textModus: DrehTextModus
    /// Schriftgröße in drei Stufen: 0, 1, 2 (`ProbeSeite.schriftGroessen`).
    var schriftStufe = 1
    private(set) var geraetZustand: GeraetZustand?

    @ObservationIgnored private var steuerung: DrehSteuerung?
    @ObservationIgnored private var taktTask: Task<Void, Never>?

    init(videoId: Kennung, plan: Plan, tempo: Int?, format: Format?, abgleich: AbgleichDienst,
         einstellungen: SteuerungsEinstellungen, textModus: DrehTextModus, umgebung: DrehUmgebung) {
        self.videoId = videoId
        self.plan = plan
        self.tempo = tempo
        self.format = format
        self.abgleich = abgleich
        self.einstellungen = einstellungen
        self.textModus = textModus
        self.umgebung = umgebung
    }

    /// Der Dreh-Lauf zu einem Video; nil im Beispiel-Modus (kein Abgleich, also kein Aufnahme-Dienst) oder ohne Plan.
    static func machen(videoId: Kennung, zustand: AppZustand) -> DrehLauf? {
        guard let anmeldung = zustand.anmeldung, let abgleich = anmeldung.takt?.dienst,
              let video = zustand.daten.videos.first(where: { $0.id == videoId }),
              let plan = zustand.plan(von: video) else { return nil }
        let daten = zustand.daten
        let kanal = daten.kanaele.first { $0.id == video.kanalId }
        let format = daten.formate.first { $0.id == video.formatId }
        let umgebung = DrehUmgebung(
            drehs: { zustand.daten.drehs },
            video: { zustand.daten.videos.first { $0.id == videoId } },
            ausfuehren: { schritt in await anmeldung.ausfuehren(schritt) },
            jetzt: { zustand.jetzt })
        return DrehLauf(
            videoId: videoId, plan: plan, tempo: kanal?.tempoWoerterProMinute, format: format, abgleich: abgleich,
            einstellungen: DrehSeite.einstellungen(
                video: video, kanaele: daten.kanaele, formate: daten.formate, videos: daten.videos),
            textModus: zustand.planModus(videoId: videoId), umgebung: umgebung)
    }

    // MARK: Werte für die Seite (aus dem Kern)

    /// Die Phase der Steuerung; nil = noch kein Dreh.
    var phase: SteuerungsPhase? { steuerung == nil ? nil : stand?.phase }

    /// Die Takes je Teil: gespeicherte Drehs und der laufende mit seinen neuesten Ereignissen.
    var takes: [Kennung: [AufnahmeTakeEingabe]] {
        var laufend: DrehMitEreignissen?
        if let dreh { laufend = DrehMitEreignissen(dreh: dreh, ereignisse: ereignisse) }
        return DrehSeite.takes(DrehSeite.mitLaufendem(umgebung.drehs(), laufend: laufend), laufend: stand)
    }

    /// Was die Seite zeigt (dieselbe Eingabe zeichnen die Bilder im Katalog).
    var eingabe: DrehSeitenEingabe {
        DrehSeitenEingabe(
            stand: phase == nil ? nil : stand, plan: plan, tempo: tempo, takes: takes, startAuswahl: startAuswahl,
            textModus: textModus, schriftStufe: schriftStufe, kameraSeite: kameraSeite, geraetZustand: geraetZustand,
            meldung: meldung, beschaeftigt: beschaeftigt, kameraBereit: ausruestung != nil)
    }

    /// Die Auswahl an der Pille beim Öffnen: die des wiedergefundenen Drehs, sonst alles.
    var startAuswahl: AufnahmeAuswahl {
        guard let dreh else { return .alles }
        return DrehSeite.auswahl(dreh: dreh, plan: plan)
    }

    var kameraWechselMoeglich: Bool { DrehSeite.kameraWechselMoeglich(phase: phase) }

    /// Der Satz über den Knöpfen vor dem Start (Fehler oder Hinweis der Steuerung).
    var meldung: String? { DrehSeite.meldung(fehler: fehler, stand: stand) }

    // MARK: Öffnen

    /// Kamera vorbereiten und einen offenen Dreh dieses Videos wiederfinden (nach App-Ende oder Absturz: Phase Pause).
    func oeffnen() async {
        guard !bereit, ausruestung == nil else { return }
        await kameraAufbauen()
        let drehs = umgebung.drehs()
        if let ausruestung,
           let offen = DrehSeite.offenerDreh(videoId: videoId, drehs: drehs, plan: plan, geraetId: ausruestung.dienst.geraetId) {
            do {
                steuerung = try await DrehSeite.steuerungWiederaufnehmen(
                    dienst: ausruestung.dienst, dreh: offen, plan: plan, drehs: drehs, einstellungen: einstellungen)
                dreh = offen
                await auffrischen()
                if let stand { textModus = stand.textModus }
            } catch {
                fehler = ProbeAblauf.text(error)
            }
        }
        geraetZustand = Self.messen(nimmtAuf: false)
        bereit = true
    }

    private func kameraAufbauen() async {
        do {
            let neu = try AufnahmeAusruestung.standard(abgleich: abgleich, format: format, seite: kameraSeite)
            ausruestung = neu
            try await neu.bereitmachen()
            fehler = nil
        } catch {
            fehler = ProbeAblauf.text(error)
        }
    }

    // MARK: Knöpfe

    /// Ein Tipp auf einen Knopf der Seite; `wahl` ist, was gedreht wird (Pille, nach dem Durchlauf die schlechten Teile).
    func knopf(_ knopf: AufnahmeKnopf, wahl: AufnahmeAuswahl) {
        guard !beschaeftigt else { return }
        beschaeftigt = true
        Task {
            await knopfAusfuehren(knopf, wahl: wahl)
            beschaeftigt = false
        }
    }

    private func knopfAusfuehren(_ knopf: AufnahmeKnopf, wahl: AufnahmeAuswahl) async {
        let befehl = DrehSeite.befehl(knopf: knopf, phase: phase)
        switch befehl {
        case .neuerDreh:
            await neuerDreh(wahl)
        case .schliessen:
            await aufraeumen()
            schliessen()
            return
        case .keiner:
            break
        case .starten, .countdownAbbrechen, .pause, .nochmal, .weiter:
            guard let steuerung else { return }
            do {
                try await DrehSeite.ausfuehren(befehl, an: steuerung)
                fehler = nil
            } catch {
                fehler = ProbeAblauf.text(error)
            }
        }
        await auffrischen()
    }

    /// Ein neuer Dreh mit der Auswahl: Der bisherige wird beendet, der neue gespeichert, seine Steuerung gebaut und gestartet.
    private func neuerDreh(_ wahl: AufnahmeAuswahl) async {
        guard let ausruestung else { return }
        await bisherigenBeenden()
        let drehs = umgebung.drehs()
        guard let neu = DrehSeite.drehAnlegen(
            videoId: videoId, plan: plan, auswahl: wahl, bisherige: drehs.map(\.dreh), start: umgebung.jetzt()) else {
            fehler = DrehSeite.nichtsZuDrehen
            return
        }
        guard await umgebung.ausfuehren(Schritt(.drehSpeichern(neu))) == .vorgemerkt else {
            fehler = DrehSeite.nichtGespeichert
            return
        }
        do {
            let neueSteuerung = try await DrehSeite.steuerungAnlegen(
                dienst: ausruestung.dienst, dreh: neu, plan: plan, textModus: textModus, drehs: umgebung.drehs(),
                einstellungen: einstellungen)
            steuerung = neueSteuerung
            dreh = neu
            ereignisse = []
            fehler = nil
            _ = try await neueSteuerung.teilStarten()
        } catch {
            fehler = ProbeAblauf.text(error)
        }
    }

    /// Beendet den Dreh dieser Seite (falls er noch läuft), trägt sein Ende ein und hört nicht mehr auf ihn.
    private func bisherigenBeenden() async {
        guard let alt = steuerung else { return }
        await DrehSeite.beenden(alt)
        ereignisse = await alt.ereignisse()
        await endeSpeichern()
        await alt.schliessen()
        steuerung = nil
        stand = nil
    }

    /// Das Ende des Drehs im Dreh selbst (`Dreh.ende`): So geht er nach einem Neustart nicht wieder auf.
    private func endeSpeichern() async {
        guard var fertig = dreh, fertig.ende == nil else { return }
        fertig.ende = umgebung.jetzt()
        dreh = fertig
        _ = await umgebung.ausfuehren(Schritt(.drehSpeichern(fertig)))
    }

    /// „Merken“ während des Takes: ein Marker an dieser Stelle.
    func merken() {
        guard let steuerung else { return }
        Task {
            do { _ = try await steuerung.merken() } catch { fehler = ProbeAblauf.text(error) }
            await auffrischen()
        }
    }

    // MARK: Optionen

    /// Ablesen oder Frei: gilt im laufenden Dreh sofort (Ereignis) und bleibt am Video (`dreh_text`).
    func textModusSetzen(_ modus: DrehTextModus) {
        guard modus != textModus else { return }
        textModus = modus
        Task {
            if let steuerung, phase != .fertig {
                do { _ = try await steuerung.textModusWechseln(modus) } catch { fehler = ProbeAblauf.text(error) }
                await auffrischen()
            }
            if let video = umgebung.video(), let schritt = PlanErstellen.modusSchritt(video: video, modus: modus) {
                _ = await umgebung.ausfuehren(schritt)
            }
        }
    }

    /// Vordere oder hintere Kamera: nur vor dem Start eines Drehs (Kern: `DrehSeite.kameraWechselMoeglich`). Die Kamera wird
    /// neu aufgebaut.
    func kameraWechseln(_ seite: KameraSeite) {
        guard seite != kameraSeite, kameraWechselMoeglich, !beschaeftigt else { return }
        beschaeftigt = true
        kameraSeite = seite
        Task {
            if let alt = ausruestung { await alt.schliessen() }
            ausruestung = nil
            await kameraAufbauen()
            beschaeftigt = false
        }
    }

    /// „Dreh beenden“: Take abgebrochen, Dreh fertig, Ende eingetragen, Kamera aus, Seite zu.
    func beenden() {
        guard !beschaeftigt else { return }
        beschaeftigt = true
        Task {
            await aufraeumen()
            beschaeftigt = false
            schliessen()
        }
    }

    private func aufraeumen() async {
        taktTask?.cancel()
        taktTask = nil
        await bisherigenBeenden()
        if let ausruestung { await ausruestung.schliessen() }
    }

    // MARK: Takt

    /// Holt den Stand der Steuerung; läuft ein Countdown, ein Take oder der Nachlauf, tickt der Takt alle 250 ms.
    private func auffrischen() async {
        guard let steuerung else {
            stand = nil
            taktAnpassen()
            return
        }
        let neu = DrehSeitenStand(await steuerung.ansicht())
        ereignisse = await steuerung.ereignisse()
        let vorher = stand?.phase
        stand = neu
        if vorher != neu.phase {
            geraetZustand = Self.messen(nimmtAuf: neu.phase == .aufnahme || neu.phase == .nachlauf)
        }
        // Erst das Ende speichern, dann den Takt anhalten: Der Takt-Task, in dem das hier oft läuft, wird dabei abgebrochen.
        if neu.phase == .fertig { await endeSpeichern() }
        taktAnpassen()
    }

    private func taktAnpassen() {
        let laeuft = stand.map { $0.phase == .countdown || $0.phase == .aufnahme || $0.phase == .nachlauf } ?? false
        if !laeuft {
            taktTask?.cancel()
            taktTask = nil
            return
        }
        guard taktTask == nil else { return }
        taktTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard let lauf = self else { return }
                await lauf.takt()
            }
        }
    }

    private func takt() async {
        guard let steuerung, !beschaeftigt else { return }
        _ = await steuerung.tick()
        await auffrischen()
    }

    // MARK: Gerät

    /// Akku, Speicher und Wärme dieses iPhones als Zustand für die Warnungen; nil, wenn das Gerät nichts sagt (Simulator).
    private static func messen(nimmtAuf: Bool) -> GeraetZustand? {
        let akku = GeraetWerte.akku()
        if akku.prozent == 0 { return nil }
        let messung = KameraZustand(
            akkuProzent: akku.prozent, laedt: akku.laedt, speicherFreiBytes: GeraetWerte.speicherFreiBytes(),
            hitze: GeraetWerte.hitzeJetzt(), verloreneBilder: 0, nimmtAuf: nimmtAuf)
        return KameraWerte.geraetZustand(messung, lage: .quer, kameraBereit: true)
    }
}
