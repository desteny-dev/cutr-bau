import SwiftUI
import DrehKern

// Auftrag E04: der Dreh eines Videos auf der Aufnahme-Seite, mit einem iPhone. Hier wird nur verdrahtet: Die Dreh-Steuerung
// (`DrehSteuerung`) bekommt Kamera und Zuhörer über den Aufnahme-Dienst (`AufnahmeAusruestung`, E03), die Knöpfe der Seite
// gehen über `DrehSeite.befehl` an sie, und was die Seite zeigt, kommt aus `DrehSeite` (Kern). Jedes Ereignis geht sofort über
// den Abgleich in die Ereignis-Datei des Drehs; nach einem Absturz oder Neustart findet `DrehSeite.offenerDreh` den Dreh wieder.
//
// Auftrag E07: Ist dieses iPhone Regie und sind Kameras gekoppelt (`GeraeteDienst.drehBeginnen`), läuft der Dreh über die
// `KopplungsSteuerung` (Start, Pause, Ende gehen an alle Kameras; ihre Clips kommen als Einträge an). `steuerung` ist dann deren
// innere Dreh-Steuerung (Text, Merken, Ereignisse). Der Takt tickt den ganzen Dreh über, damit die Kameras auch in der Pause
// ankommen; „Dreh beenden“ wartet, bis alle Kameras `ende` quittiert haben, dann gehört die Leitung wieder der Seite „Geräte“.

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
    /// Auftrag OP: Beim Losfilmen wächst der Plan mit jeder Aufnahme (ein neues Stück).
    private(set) var plan: Plan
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
    /// Auftrag KE: das Kamera-Blatt der Kamera dieser Seite (wird in `kameraAufbauen` verbunden).
    let kameraBlatt = KameraBlattStand()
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
    /// DA12: „Takes von selbst erkennen“ (Standard: an beim Ablesen, aus bei Frei, bis der Nutzer es selbst schaltet).
    private(set) var erkennung: ErkennungsSchalter
    /// DA12: der Ablauf, die laufende Erkennung und der Bereich unter dem Zeiger des dynamischen Drehs (aus der Steuerung) und die
    /// Dreh-Zeit; daraus baut der Kern die freie Timeline.
    private var dynamischerAblauf: DrehAblauf?
    private var laufenderStand: LaufenderStand?
    private var zeigerBereich: Kennung?
    private var drehZeitMs = 0

    /// Auftrag E07: die Punkte [A][B][C] aus der Kopplung (die Regie zuerst); nil = dieses iPhone dreht allein.
    private(set) var kameraGeraete: [AufnahmeGeraet]?

    @ObservationIgnored private var steuerung: DrehSteuerung?
    @ObservationIgnored private var taktTask: Task<Void, Never>?
    /// Auftrag E07: die Seite „Geräte“ (gibt die Leitung für den Dreh mit Kameras); nil = nur allein drehen.
    @ObservationIgnored private let geraete: GeraeteDienst?
    /// Auftrag E07: die Kopplungs-Steuerung, wenn der Dreh die Kameras mitnimmt.
    @ObservationIgnored private var kopplung: KopplungsSteuerung?

    /// Auftrag OP: Jede Aufnahme wird ein eigenes Stück im Plan (Video ohne Plan oder „Stück dazufilmen“; mit einem iPhone).
    let losfilmen: Bool
    /// Auftrag OP: Hinter diesem Stück kommt das nächste (nil = am Ende); nach einer Aufnahme ist es ihr Stück („Nochmal“ filmt es).
    private(set) var gewaehltesStueck: Kennung?
    /// Auftrag OP: das zuletzt gelöschte Stück (für „Rückgängig“).
    private(set) var geloeschtesStueck: StueckGeloescht?
    /// Auftrag OP: das Stück der Aufnahme, die gerade beginnt. Gespeichert wird es erst, wenn wirklich aufgenommen wird.
    @ObservationIgnored private var offenesStueck: NeuesStueck?

    init(videoId: Kennung, plan: Plan, tempo: Int?, format: Format?, abgleich: AbgleichDienst,
         einstellungen: SteuerungsEinstellungen, textModus: DrehTextModus, umgebung: DrehUmgebung,
         geraete: GeraeteDienst? = nil, losfilmen: Bool = false) {
        self.geraete = geraete
        self.losfilmen = losfilmen
        self.videoId = videoId
        self.plan = plan
        self.tempo = tempo
        self.format = format
        self.abgleich = abgleich
        self.einstellungen = einstellungen
        self.textModus = textModus
        self.erkennung = ErkennungsSchalter(textModus: textModus)
        self.umgebung = umgebung
    }

    /// Der Dreh-Lauf zu einem Video; nil im Beispiel-Modus (kein Abgleich, also kein Aufnahme-Dienst).
    /// G2 (A9): Ohne Plan wird nach dem Ersatz-Plan gedreht (Kern: `OhnePlanDrehen`), die Seite zeigt dann den Titel statt Text.
    /// Auftrag OP: Ohne Plan, mit einem gewachsenen Plan (`Losfilmen.filmtLos`) oder mit `dazu` („Stück dazufilmen“) wird losgefilmt: Jede Aufnahme wird ein Stück (`Losfilmen`).
    static func machen(videoId: Kennung, zustand: AppZustand, dazu: Bool = false) -> DrehLauf? {
        guard let anmeldung = zustand.anmeldung, let abgleich = anmeldung.takt?.dienst,
              let video = zustand.daten.videos.first(where: { $0.id == videoId }) else { return nil }
        let gespeichert = zustand.plan(von: video)
        let plan = OhnePlanDrehen.planFuerDreh(gespeichert: gespeichert, video: video)
        let daten = zustand.daten
        let kanal = daten.kanaele.first { $0.id == video.kanalId }
        let format = daten.formate.first { $0.id == video.formatId }
        let umgebung = DrehUmgebung(
            drehs: { zustand.daten.drehs },
            video: { zustand.daten.videos.first { $0.id == videoId } },
            ausfuehren: { schritt in await anmeldung.ausfuehren(schritt) },
            jetzt: { zustand.jetzt })
        let lauf = DrehLauf(
            videoId: videoId, plan: plan, tempo: kanal?.tempoWoerterProMinute, format: format, abgleich: abgleich,
            einstellungen: DrehSeite.einstellungen(
                video: video, kanaele: daten.kanaele, formate: daten.formate, videos: daten.videos),
            textModus: zustand.planModus(videoId: videoId), umgebung: umgebung, geraete: zustand.geraete,
            losfilmen: dazu || Losfilmen.filmtLos(plan: gespeichert))
        if OhnePlanDrehen.istOhnePlan(gespeichert: gespeichert) {
            lauf.freiZeile = OhnePlanDrehen.zeile(videoTitel: video.titel)
        }
        return lauf
    }

    /// G2 (A9): Gesetzt, wenn das Video keinen Plan hat: die Zeile (Titel des Videos oder „frei“), die statt des Texts steht.
    private(set) var freiZeile: String?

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
        var neu = DrehSeitenEingabe(
            stand: phase == nil ? nil : stand, plan: plan, tempo: tempo, takes: takes, startAuswahl: startAuswahl,
            textModus: textModus, schriftStufe: schriftStufe, kameraSeite: kameraSeite, geraetZustand: geraetZustand,
            meldung: meldung, beschaeftigt: beschaeftigt, kameraBereit: ausruestung != nil, geraete: kameraGeraete,
            timeline: freieTimeline, erkennungAn: erkennung.an, erkennungSichtbar: erkennungSichtbar, freiZeile: freiZeile)
        neu.bildHilfen = ausruestung?.vorschau.bildHilfen
        // Auftrag KE: Das Blatt erst, wenn die Kamera ihre Fähigkeiten kennt; bis dahin bleibt das Menü wie bisher.
        neu.kameraBlatt = kameraBlatt.ansicht == nil ? nil : kameraBlatt
        return neu
    }

    /// DA12: Die Erkennung gibt es im Dreh mit einem iPhone; mit gekoppelten Kameras dreht die Seite wie bisher.
    private var mitKameras: Bool { kopplung != nil || (geraete?.drehMitKameras() ?? false) }

    var erkennungSichtbar: Bool { DrehSeite.erkennungMoeglich(mitKameras: mitKameras) }

    /// DA12: Die freie Timeline mit dem laufenden Dreh an seiner Stelle (Kern); nil im Dreh mit Kameras.
    private var freieTimeline: DrehTimelineStand? {
        guard erkennungSichtbar else { return nil }
        return DrehSeite.timelineStand(
            plan: plan, tempo: tempo, drehs: umgebung.drehs(), laufend: dynamischerAblauf, stand: laufenderStand,
            zeigerBereich: zeigerBereich, jetztMs: drehZeitMs, aufnahmeLaeuft: phase == .aufnahme)
    }

    /// Die Auswahl an der Pille beim Öffnen: die des wiedergefundenen Drehs, sonst alles.
    var startAuswahl: AufnahmeAuswahl {
        guard let dreh else { return .alles }
        return DrehSeite.auswahl(dreh: dreh, plan: plan, ereignisse: ereignisse)
    }

    var kameraWechselMoeglich: Bool { DrehSeite.kameraWechselMoeglich(phase: phase) }

    /// Der Satz über den Knöpfen vor dem Start (Fehler oder Hinweis der Steuerung).
    var meldung: String? { DrehKern.DrehSeite.meldung(fehler: fehler, stand: stand) }

    // MARK: Öffnen

    /// Kamera vorbereiten und einen offenen Dreh dieses Videos wiederfinden (nach App-Ende oder Absturz: Phase Pause).
    func oeffnen() async {
        guard !bereit, ausruestung == nil else { return }
        await kameraAufbauen()
        let drehs = umgebung.drehs()
        // Im Dreh mit Kameras steht die Regie unter der Kennung ihrer Leitung (Kern: `AufnahmeDienst`, E07).
        let mitKameras = geraete?.drehMitKameras() ?? false
        let kennung = mitKameras ? (geraete?.kennung ?? ausruestung?.dienst.geraetId) : ausruestung?.dienst.geraetId
        if let ausruestung, let kennung,
           let offen = DrehSeite.offenerDreh(videoId: videoId, drehs: drehs, plan: plan, geraetId: kennung) {
            do {
                if mitKameras, let leitung = await geraete?.drehBeginnen() {
                    try await kameraDrehWiederaufnehmen(offen, leitung: leitung, ausruestung: ausruestung, drehs: drehs)
                } else {
                    let wieder = try await DrehSeite.steuerungWiederaufnehmen(
                        dienst: ausruestung.dienst, dreh: offen, plan: plan, drehs: drehs, einstellungen: einstellungen)
                    steuerung = wieder
                    if offen.art == .dynamisch { await wieder.erkennungSchalten(erkennung.an && !losfilmen) }
                }
                dreh = offen
                await auffrischen()
                if let stand {
                    textModus = stand.textModus
                    erkennung.textModusGewechselt(textModus)
                    await erkennungAnSteuerung()
                }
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
            // Auftrag KE: Das Blatt hört schon vor dem Vorbereiten zu; danach liest es alles und legt die Bildrate fest, die
            // die Clips des Videos schon haben.
            let ablage = neu.dienst.ablage
            kameraBlatt.verbinden(neu.kamera, festeBildrateLesen: { [weak self] in
                guard let self else { return nil }
                var drehs = self.umgebung.drehs().map { $0.dreh.id }
                if let id = self.dreh?.id, !drehs.contains(id) { drehs.append(id) }
                let liste = drehs
                return await Task.detached { ablage.festeBildrate(drehs: liste) }.value
            })
            try await neu.bereitmachen()
            kameraBlatt.kameraBereit()
            fehler = nil
            // G1 (A3): Erlaubnis, Sprachpaket und Erkenner jetzt vorbereiten, nicht erst beim Tipp auf Start.
            let zuhoerer = neu.zuhoerer
            let sprache = einstellungen.sprache
            Task.detached { await zuhoerer.vorbereiten(sprache: sprache) }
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
        // Auftrag OP: Beim Losfilmen legt Start vorher ein neues Stück an; „Nochmal“ in der Pause filmt dasselbe noch einmal.
        let los = losfilmen && !mitKameras ? Losfilmen.befehl(knopf: knopf, phase: phase) : nil
        let befehl = los?.befehl ?? DrehSeite.befehl(knopf: knopf, phase: phase)
        if let los, befehl == .starten || befehl == .neuerDreh {
            guard await stueckVorbereiten(neu: los.neuesStueck) else {
                fehler = DrehSeite.nichtGespeichert
                return
            }
        }
        switch befehl {
        case .neuerDreh:
            await neuerDreh(los == nil ? wahl : .alles)
        case .schliessen:
            await aufraeumen()
            schliessen()
            return
        case .keiner:
            break
        case .starten, .countdownAbbrechen, .pause, .nochmal, .weiter:
            guard let steuerung else { return }
            do {
                if let kopplung {
                    try await DrehSeite.ausfuehren(befehl, an: kopplung)
                } else {
                    try await DrehSeite.ausfuehren(befehl, an: steuerung)
                }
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
        // DA12: Mit einem iPhone ist der Dreh dynamisch (Takes entstehen aus Tipps und, wenn an, aus der Erkennung).
        guard let neu = DrehSeite.drehAnlegen(
            videoId: videoId, plan: plan, auswahl: wahl, bisherige: drehs.map(\.dreh), start: umgebung.jetzt(),
            dynamisch: DrehSeite.erkennungMoeglich(mitKameras: mitKameras)) else {
            fehler = DrehSeite.nichtsZuDrehen
            return
        }
        guard await umgebung.ausfuehren(Schritt(.drehSpeichern(neu))) == .vorgemerkt else {
            fehler = DrehSeite.nichtGespeichert
            return
        }
        do {
            if let leitung = await geraete?.drehBeginnen() {
                try await kameraDrehAnlegen(neu, leitung: leitung, ausruestung: ausruestung)
                return
            }
            let neueSteuerung = try await DrehSeite.steuerungAnlegen(
                dienst: ausruestung.dienst, dreh: neu, plan: plan, textModus: textModus, drehs: umgebung.drehs(),
                einstellungen: einstellungen)
            steuerung = neueSteuerung
            dreh = neu
            ereignisse = []
            fehler = nil
            if neu.art == .dynamisch, losfilmen {
                await stueckAnSteuerung(neueSteuerung)
            } else if neu.art == .dynamisch {
                let start = DrehSeite.start(auswahl: wahl, plan: plan)
                await neueSteuerung.startSetzen(bereichId: start.bereichId, abHier: start.abHier)
                await neueSteuerung.erkennungSchalten(erkennung.an)
            }
            _ = try await neueSteuerung.teilStarten()
        } catch {
            fehler = ProbeAblauf.text(error)
        }
    }

    // MARK: Dreh mit Kameras (Auftrag E07)

    /// Art des Videos (für die Clip-Namen der Kameras).
    private var videoArt: VideoArt { umgebung.video()?.art ?? .langvideo }

    /// Ein neuer Dreh mit den Kameras. Er startet von selbst, sobald alle Kameras erreichbar sind; fehlt nach kurzer Zeit noch
    /// eine, bleibt er bereit, und die Seite zeigt, welche fehlt (Kern: `DrehSeite.nachAnlegen`).
    private func kameraDrehAnlegen(_ neu: Dreh, leitung: GeraeteDienst.DrehLeitung,
                                   ausruestung: AufnahmeAusruestung) async throws {
        let k: KopplungsSteuerung
        do {
            k = try await DrehSeite.steuerungAnlegen(
                dienst: ausruestung.dienst, dreh: neu, plan: plan, textModus: textModus, drehs: umgebung.drehs(),
                einstellungen: einstellungen, mitKameras: leitung.zweig, videoArt: videoArt, name: leitung.name,
                gedaechtnis: leitung.gedaechtnis)
        } catch {
            await leitungZurueck(leitung)
            throw error
        }
        kopplung = k
        await k.vorschauEmpfangSetzen(leitung.vorschauEmpfang)
        steuerung = await k.steuerung()
        dreh = neu
        ereignisse = []
        fehler = nil
        var gewartet = 0
        while true {
            let ansicht = await k.ansicht()
            let befehl = DrehSeite.nachAnlegen(alleErreichbar: ansicht.alleErreichbar, gewartetMs: gewartet)
            if befehl == .starten {
                _ = try await k.teilStarten()
                return
            }
            if befehl != nil { return }
            await auffrischen()
            try? await Task.sleep(nanoseconds: UInt64(GeraeteDienst.taktMs) * 1_000_000)
            gewartet += GeraeteDienst.taktMs
            _ = await k.tick()
        }
    }

    /// Der Dreh mit Kameras nach App-Ende oder Absturz der Regie: Phase Pause, die Kameras melden sich neu.
    private func kameraDrehWiederaufnehmen(_ offen: Dreh, leitung: GeraeteDienst.DrehLeitung, ausruestung: AufnahmeAusruestung,
                                           drehs: [DrehMitEreignissen]) async throws {
        do {
            let k = try await DrehSeite.steuerungWiederaufnehmen(
                dienst: ausruestung.dienst, dreh: offen, plan: plan, drehs: drehs, einstellungen: einstellungen,
                mitKameras: leitung.zweig, videoArt: videoArt, name: leitung.name, gedaechtnis: leitung.gedaechtnis)
            kopplung = k
            await k.vorschauEmpfangSetzen(leitung.vorschauEmpfang)
            steuerung = await k.steuerung()
        } catch {
            await leitungZurueck(leitung)
            throw error
        }
    }

    /// Der Dreh mit Kameras kam nicht zustande: Die Leitung gehört wieder der Seite „Geräte“.
    private func leitungZurueck(_ leitung: GeraeteDienst.DrehLeitung) async {
        leitung.zweig.abhaengen()
        await geraete?.drehBeendet(gedaechtnis: [])
    }

    /// „Dreh beenden“ mit Kameras: Die Kameras bekommen `ende`; der Takt läuft weiter, bis alle es quittiert haben (höchstens
    /// `DrehSeite.endeWartenMs`). Danach gibt die Seite ihren Zweig ab, und die Seite „Geräte“ läuft wieder.
    private func kameraDrehBeenden(_ k: KopplungsSteuerung) async {
        await DrehSeite.beenden(k)
        var gewartet = 0
        while gewartet < DrehSeite.endeWartenMs {
            if await k.alleBeendet() { break }
            try? await Task.sleep(nanoseconds: UInt64(GeraeteDienst.taktMs) * 1_000_000)
            gewartet += GeraeteDienst.taktMs
            _ = await k.tick()
        }
        let gemerkt = await k.regieStand().gemerkteGeraete
        ereignisse = await k.steuerung().ereignisse()
        await endeSpeichern()
        await k.abgeben()
        kopplung = nil
        kameraGeraete = nil
        await geraete?.drehBeendet(gedaechtnis: gemerkt)
    }

    /// Beendet den Dreh dieser Seite (falls er noch läuft), trägt sein Ende ein und hört nicht mehr auf ihn.
    private func bisherigenBeenden() async {
        guard let alt = steuerung else { return }
        if let k = kopplung {
            await kameraDrehBeenden(k)
        } else {
            await DrehSeite.beenden(alt)
            ereignisse = await alt.ereignisse()
            await endeSpeichern()
            await alt.schliessen()
        }
        steuerung = nil
        stand = nil
        dynamischerAblauf = nil
        laufenderStand = nil
        zeigerBereich = nil
        drehZeitMs = 0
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
        let kopplung = kopplung
        Task {
            do {
                if let kopplung { _ = try await kopplung.merken() } else { _ = try await steuerung.merken() }
            } catch { fehler = ProbeAblauf.text(error) }
            await auffrischen()
        }
    }

    // MARK: Optionen

    /// Ablesen oder Frei: gilt im laufenden Dreh sofort (Ereignis) und bleibt am Video (`dreh_text`).
    func textModusSetzen(_ modus: DrehTextModus) {
        guard modus != textModus else { return }
        textModus = modus
        erkennung.textModusGewechselt(modus)
        Task {
            await erkennungAnSteuerung()
            if let steuerung, phase != .fertig {
                do { _ = try await steuerung.textModusWechseln(modus) } catch { fehler = ProbeAblauf.text(error) }
                await auffrischen()
            }
            if let video = umgebung.video(), let schritt = PlanErstellen.modusSchritt(video: video, modus: modus) {
                _ = await umgebung.ausfuehren(schritt)
            }
        }
    }

    /// DA12: „Takes von selbst erkennen“ an oder aus. Es gilt ab der nächsten Aufnahme (Kern: `DrehSteuerung.erkennungSchalten`).
    func erkennungSetzen(_ an: Bool) {
        guard erkennungSichtbar, an != erkennung.an else { return }
        erkennung.setzen(an)
        Task { await erkennungAnSteuerung() }
    }

    /// Gibt den Schalter an die Steuerung des dynamischen Drehs weiter.
    private func erkennungAnSteuerung() async {
        // Auftrag OP: Beim Losfilmen bleibt die Erkennung aus: Die Takes entstehen aus den Tipps, die Stücke haben keinen Text zum Ablesen.
        guard let steuerung, dreh?.art == .dynamisch, !losfilmen else { return }
        await steuerung.erkennungSchalten(erkennung.an)
    }

    /// DA12: Ein Tipp auf eine Pille während der Aufnahme: Es geht dort weiter (die Steuerung setzt den Zeiger). Vor dem Start wählt
    /// die Seite selbst die Szene, mit der es beginnt.
    func pille(_ pille: GrossePille) {
        guard let steuerung, dreh?.art == .dynamisch, phase == .aufnahme,
              let id = DrehSeite.szeneId(pille: pille, plan: plan) else { return }
        Task {
            do { _ = try await steuerung.pille(id) } catch { fehler = ProbeAblauf.text(error) }
            await auffrischen()
        }
    }

    /// Vordere oder hintere Kamera: nur vor dem Start eines Drehs (Kern: `DrehSeite.kameraWechselMoeglich`).
    /// Nachtrag KE: Die Sitzung bleibt; die Kamera tauscht nur ihren Bild-Eingang (Ton, Zuhörer, Dreh-Dienst und Vorschau
    /// bleiben stehen). Der Wechsel sperrt nicht die Seite: Ein Start wartet in der Kamera, bis der Wechsel durch ist.
    func kameraWechseln(_ seite: KameraSeite) {
        guard seite != kameraSeite, kameraWechselMoeglich, !beschaeftigt, !kameraWechselt else { return }
        let vorher = kameraSeite
        kameraSeite = seite
        kameraWechselt = true
        Task {
            defer { kameraWechselt = false }
            guard let ausruestung else {
                // Noch keine Kamera (sie ließ sich nicht vorbereiten): jetzt mit der neuen Seite aufbauen.
                await kameraAufbauen()
                return
            }
            do {
                kameraSeite = try await ausruestung.seiteWechseln(seite)
                fehler = nil
            } catch {
                kameraSeite = vorher
                fehler = ProbeAblauf.text(error)
            }
        }
    }

    /// Nachtrag KE: Ein Wechsel vorn/hinten läuft (nur der nächste Wechsel wartet darauf).
    @ObservationIgnored private var kameraWechselt = false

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
            offenesStueck = nil
            taktAnpassen()
            return
        }
        let neu: DrehSeitenStand
        if let kopplung {
            let ansicht = await kopplung.ansicht()
            neu = DrehSeitenStand(ansicht)
            let punkte = ansicht.geraete.map { AufnahmeGeraet($0) }
            if punkte != kameraGeraete { kameraGeraete = punkte }
        } else if dreh?.art == .dynamisch {
            // DA12: Im dynamischen Dreh kennt die Steuerung keinen Teil; Nummer und Text liefert die Szene unter dem Zeiger.
            let ansicht = await steuerung.ansicht()
            zeigerBereich = await steuerung.bereichZeiger()
            laufenderStand = await steuerung.laufenderStand()
            dynamischerAblauf = await steuerung.ablaufStand()
            drehZeitMs = ansicht.zeitMs
            neu = DrehSeite.dynamischerStand(ansicht, zeigerBereich: zeigerBereich, plan: plan)
        } else {
            neu = DrehSeitenStand(await steuerung.ansicht())
        }
        ereignisse = await steuerung.ereignisse()
        let vorher = stand?.phase
        stand = neu
        await offenesStueckPruefen(neu.phase)
        if vorher != neu.phase {
            geraetZustand = Self.messen(nimmtAuf: neu.phase == .aufnahme || neu.phase == .nachlauf)
        }
        // Erst das Ende speichern, dann den Takt anhalten: Der Takt-Task, in dem das hier oft läuft, wird dabei abgebrochen.
        if neu.phase == .fertig { await endeSpeichern() }
        taktAnpassen()
    }

    private func taktAnpassen() {
        // Mit Kameras tickt der Takt immer: Meldungen, Wiederkehr und `ende` kommen auch in „bereit“, Pause und danach an.
        let laeuft = kopplung != nil
            || (stand.map { $0.phase == .countdown || $0.phase == .aufnahme || $0.phase == .nachlauf } ?? false)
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
        if let kopplung {
            _ = await kopplung.tick()
        } else {
            _ = await steuerung.tick()
        }
        await auffrischen()
    }

    // MARK: Stücke (Auftrag OP: Losfilmen)

    /// Der Plan, wie er jetzt gespeichert ist (der Abgleich kann ihn inzwischen umgeformt oder benannt haben); nil = kein Plan.
    private func gespeicherterPlan() async -> Plan? {
        guard let gespeichert = await abgleich.dokument(.plan(video: videoId))?.plan, gespeichert.geloeschtAm == nil else { return nil }
        return gespeichert
    }

    /// Vor dem Start einer Aufnahme: ein neues Stück (hinter dem gewählten oder am Ende) oder, bei „Nochmal“, dasselbe Stück wie
    /// zuletzt. Die Steuerung bekommt den Plan und dreht genau dieses Stück. false = es gibt das Video nicht mehr.
    private func stueckVorbereiten(neu: Bool) async -> Bool {
        guard let video = umgebung.video() else { return false }
        let gespeichert = await gespeicherterPlan()
        offenesStueck = nil
        if !neu, let id = gewaehltesStueck, gespeichert?.alleTeile.contains(where: { $0.id == id }) == true {
            plan = OhnePlanDrehen.planFuerDreh(gespeichert: gespeichert, video: video)
        } else {
            let stueck = Losfilmen.neuesStueck(plan: gespeichert, video: video, nach: gewaehltesStueck)
            offenesStueck = stueck
            plan = stueck.plan
        }
        if let steuerung, dreh?.art == .dynamisch { await stueckAnSteuerung(steuerung) }
        return true
    }

    /// Die Steuerung dreht das Stück der nächsten Aufnahme, ohne Erkennung (sie gilt ab der nächsten Aufnahme).
    private func stueckAnSteuerung(_ steuerung: DrehSteuerung) async {
        guard let id = offenesStueck?.teil.id ?? gewaehltesStueck else { return }
        await steuerung.planErsetzen(plan)
        await steuerung.spanneSetzen(SpannenStart(bereichId: id))
        await steuerung.erkennungSchalten(false)
    }

    /// Das neue Stück wird gespeichert, sobald wirklich aufgenommen wird; bricht der Countdown ab, fällt es wieder weg.
    private func offenesStueckPruefen(_ phase: SteuerungsPhase) async {
        guard let offen = offenesStueck, phase != .countdown else { return }
        offenesStueck = nil
        if phase == .aufnahme || phase == .nachlauf {
            gewaehltesStueck = offen.teil.id
            for schritt in offen.schritte {
                let ausgang = await umgebung.ausfuehren(schritt)
                guard ausgang == .vorgemerkt else {
                    fehler = DrehSeite.nichtGespeichert
                    return
                }
            }
            return
        }
        guard let video = umgebung.video() else { return }
        let gespeichert = await gespeicherterPlan()
        await planSetzen(OhnePlanDrehen.planFuerDreh(gespeichert: gespeichert, video: video))
    }

    private func planSetzen(_ neu: Plan) async {
        plan = neu
        if let steuerung, dreh?.art == .dynamisch { await steuerung.planErsetzen(neu) }
    }

    /// Hinter diesem Stück kommt das nächste; nil = am Ende.
    func stueckWaehlen(_ teil: Kennung?) {
        gewaehltesStueck = teil
    }

    /// Ein Stück umbenennen (leerer Name: nichts passiert).
    func stueckUmbenennen(_ teil: Kennung, titel: String) {
        stueckArbeit { lauf in
            guard let gespeichert = await lauf.gespeicherterPlan(),
                  let neu = Losfilmen.umbenennen(plan: gespeichert, teil: teil, titel: titel) else { return }
            _ = await lauf.stueckSpeichern(neu.plan, neu.schritt)
        }
    }

    /// Ein Stück an eine andere Stelle schieben (0 = an den Anfang; gezählt über alle Stücke).
    func stueckVerschieben(_ teil: Kennung, zuStelle: Int) {
        stueckArbeit { lauf in
            guard let gespeichert = await lauf.gespeicherterPlan(),
                  let neu = Losfilmen.verschieben(plan: gespeichert, teil: teil, zuStelle: zuStelle) else { return }
            _ = await lauf.stueckSpeichern(neu.plan, neu.schritt)
        }
    }

    /// Ein Stück löschen (nicht während einer Aufnahme). „Rückgängig“ holt es mit seinen Takes zurück (`stueckZurueckholen`).
    func stueckLoeschen(_ teil: Kennung) {
        guard phase != .aufnahme, phase != .nachlauf else { return }
        stueckArbeit { lauf in
            guard let gespeichert = await lauf.gespeicherterPlan(),
                  let weg = Losfilmen.loeschen(plan: gespeichert, teil: teil) else { return }
            guard await lauf.stueckSpeichern(weg.plan, weg.schritt) else { return }
            lauf.geloeschtesStueck = weg
            if lauf.gewaehltesStueck == teil { lauf.gewaehltesStueck = nil }
        }
    }

    /// „Rückgängig“ nach dem Löschen.
    func stueckZurueckholen() {
        guard let weg = geloeschtesStueck else { return }
        stueckArbeit { lauf in
            guard let gespeichert = await lauf.gespeicherterPlan(),
                  let neu = Losfilmen.zurueckholen(plan: gespeichert, geloescht: weg) else { return }
            guard await lauf.stueckSpeichern(neu.plan, neu.schritt) else { return }
            lauf.geloeschtesStueck = nil
        }
    }

    /// Eine Änderung an den Stücken; die Knöpfe warten so lange. Nicht, solange ein neues Stück auf seine erste Aufnahme wartet.
    private func stueckArbeit(_ arbeit: @escaping @MainActor (DrehLauf) async -> Void) {
        guard !beschaeftigt, offenesStueck == nil else { return }
        beschaeftigt = true
        Task {
            await arbeit(self)
            beschaeftigt = false
        }
    }

    /// Speichert den Schritt und gibt den neuen Plan an die Steuerung (während einer Aufnahme erst vor der nächsten).
    private func stueckSpeichern(_ neu: Plan, _ schritt: Schritt) async -> Bool {
        let ausgang = await umgebung.ausfuehren(schritt)
        guard ausgang == .vorgemerkt else {
            fehler = DrehSeite.nichtGespeichert
            return false
        }
        await planSetzen(neu)
        fehler = nil
        return true
    }

    // MARK: Gerät

    /// Akku, Speicher und Wärme dieses iPhones als Zustand für die Warnungen; nil, wenn das Gerät nichts sagt (Simulator).
    private static func messen(nimmtAuf: Bool) -> GeraetZustand? {
        let akku = GeraetWerte.akku()
        if akku.prozent == 0 { return nil }
        let messung = KameraZustand(
            akkuProzent: akku.prozent, laedt: akku.laedt, speicherFreiBytes: GeraetWerte.speicherFreiGemerkt(),
            hitze: GeraetWerte.hitzeJetzt(), verloreneBilder: 0, nimmtAuf: nimmtAuf)
        return KameraWerte.geraetZustand(messung, lage: .quer, kameraBereit: true)
    }
}
