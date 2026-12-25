import SwiftUI
import DrehKern

// Auftrag E04: der Dreh eines Videos, mit einem iPhone. Hier wird nur verdrahtet: Die Dreh-Steuerung (`DrehSteuerung`) bekommt
// Kamera und Zuhörer über den Aufnahme-Dienst (`AufnahmeAusruestung`, E03), die Knöpfe gehen über `FilmLeiste.befehl` und
// `DrehSeite.befehl` an sie. Jedes Ereignis geht sofort über den Abgleich in die Ereignis-Datei des Drehs; nach einem Absturz oder
// Neustart findet `DrehSeite.offenerDreh` den Dreh wieder.
//
// Auftrag E07: Ist dieses iPhone Regie und sind Kameras gekoppelt (`GeraeteDienst.drehBeginnen`), läuft der Dreh über die
// `KopplungsSteuerung` (Start, Pause, Ende gehen an alle Kameras; ihre Clips kommen als Einträge an). `steuerung` ist dann deren
// innere Dreh-Steuerung (Text, Merken, Ereignisse). Der Takt tickt den ganzen Dreh über, damit die Kameras auch in der Pause
// ankommen; „Dreh beenden“ wartet, bis alle Kameras `ende` quittiert haben, dann gehört die Leitung wieder der Seite „Geräte“.
//
// Auftrag FP: Der Lauf bedient die Film-Seite (`FilmLaufSeite`). Was gewählt ist, hält die `FilmSitzung` (Kern): Die Aufnahme dreht
// genau die Spanne (`DrehSteuerung.spanneSetzen`), nach dem Stopp rückt sie weiter, „Nochmal“ nimmt das zuletzt Gedrehte neu auf.
// Abspielen zeigt den Take am Zeiger (`FilmSeite.spielTake`) im `FilmSpieler`. Schriftgröße, Kamera, Höhen und Bildhilfen merkt
// sich der Lauf über Neustarts (`FilmMerker`). Ohne Plan wird losgefilmt (Auftrag OP): jede Aufnahme ein Stück.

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
    /// Gibt den laufenden Dreh mit seinen neuesten Ereignissen an die Daten der App: Schnitt, Takes und Video-Seite lesen nur dort.
    var merken: @MainActor (DrehMitEreignissen) -> Void = { _ in }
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
    @ObservationIgnored private let speicher: UserDefaults
    /// Die Seite geht zu (Gerüst).
    @ObservationIgnored var schliessen: () -> Void = {}

    // Für die Seite
    private(set) var ausruestung: AufnahmeAusruestung?
    private(set) var kameraSeite: KameraSeite
    /// Auftrag KE: das Kamera-Blatt der Kamera dieser Seite (wird in `kameraAufbauen` verbunden).
    let kameraBlatt = KameraBlattStand()
    /// Der Stand der Steuerung; nil = noch kein Dreh auf dieser Seite.
    private(set) var stand: DrehSeitenStand?
    private(set) var dreh: Dreh?
    /// Die Ereignisse des laufenden Drehs (neuer als die gespeicherten Drehs der App).
    private(set) var ereignisse: [Ereignis] = []
    /// Ein offener Dreh ist wiedergefunden (oder es gab keinen): Aufnahme geht.
    private(set) var bereit = false
    /// Ein Befehl läuft gerade: Die Knöpfe warten.
    private(set) var beschaeftigt = false
    /// Ablesen oder Frei: gilt im ganzen Dreh (Ereignis am Anfang) und steht am Video (`dreh_text`).
    private(set) var textModus: DrehTextModus
    private(set) var geraetZustand: GeraetZustand?
    /// Der Bereich unter dem Zeiger der Erkennung und die Dreh-Zeit (aus der Steuerung, während der Aufnahme).
    private var zeigerBereich: Kennung?
    private var drehZeitMs = 0
    /// Die Dreh-Zeit, als die laufende Aufnahme begann (für die Zeit in der Info-Zone).
    private var aufnahmeBeginnMs = 0

    /// Auftrag E07: die Punkte [A][B][C] aus der Kopplung (die Regie zuerst); nil = dieses iPhone dreht allein.
    private(set) var kameraGeraete: [AufnahmeGeraet]?

    // Auftrag FP: die Film-Seite
    /// Was gewählt ist (Spanne, Zeiger, Ansehen, zuletzt Gedrehtes).
    private(set) var sitzung: FilmSitzung
    /// Was sich die Seite über Neustarts merkt.
    private(set) var merker: FilmMerker
    /// Was nicht ging: ein kurzer Satz und der Knopf, der es behebt.
    private(set) var problem: FilmProblem?
    private(set) var kameraLage: FilmKameraLage = .startet
    /// Ein Befehl dauert länger als 0,3 s (die Seite zeigt ein Zeichen).
    private(set) var wartet = false
    /// Ohne Plan: Stichworte vom Stift, bevor es ihr Stück gibt (sie kommen mit dem neuen Stück in den Plan).
    private var vorgemerkteStichworte: [String] = []
    /// Auftrag FP2: die Bilder der gedrehten Stücke in der Timeline (je Bereich die Datei-Stelle seines Takes) und der Leser dafür.
    private(set) var bildStellen: [Kennung: DateiStelle] = [:]
    private(set) var bilder: FilmBilder?
    /// Ohne Plan: das zuletzt gelöschte Stück, solange „Rückgängig“ dasteht.
    var loeschHinweis: RueckgaengigEintrag?
    @ObservationIgnored private var bildTakesGelesen: [Kennung: Take]?
    @ObservationIgnored private var bildTask: Task<Void, Never>?
    /// Im Dreh mit Kameras: das Bild dieser Kamera ist gewählt.
    private(set) var bildKamera: KameraBuchstabe?
    /// Der Spieler für den Film am Zeiger.
    let spieler: FilmSpieler
    @ObservationIgnored private var spielTask: Task<Void, Never>?
    /// Der Take, der im Spieler liegt.
    @ObservationIgnored private var geladenerTake: Take?
    /// Was die nächste Aufnahme dreht (aus der Sitzung, beim Tipp auf Aufnahme).
    @ObservationIgnored private var filmStart: SpannenStart?
    @ObservationIgnored private var arbeitNummer = 0
    /// Auftrag WG: Der letzte Hinweis der Steuerung, der schon gezeigt und protokolliert ist.
    @ObservationIgnored private var gezeigterHinweis: String?
    @ObservationIgnored private var schliesst = false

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
         geraete: GeraeteDienst? = nil, losfilmen: Bool = false, speicher: UserDefaults = .standard) {
        self.geraete = geraete
        self.losfilmen = losfilmen
        self.videoId = videoId
        self.plan = plan
        self.tempo = tempo
        self.format = format
        self.abgleich = abgleich
        self.einstellungen = einstellungen
        self.textModus = textModus
        self.umgebung = umgebung
        self.speicher = speicher
        let gemerkt = FilmMerker.lesen(speicher.data(forKey: FilmMerker.speicherSchluessel))
        merker = gemerkt
        kameraSeite = gemerkt.kameraSeite
        spieler = FilmSpieler()
        let filmPlan: Plan? = losfilmen ? nil : plan
        let eigene = umgebung.drehs().filter { $0.dreh.videoId == videoId }
        sitzung = FilmSitzung(plan: filmPlan, tempo: tempo,
                              stand: FilmSeite.takeStand(plan: filmPlan, tempo: tempo, drehs: eigene))
    }

    /// Der Dreh-Lauf zu einem Video; nil im Beispiel-Modus (kein Abgleich, also kein Aufnahme-Dienst).
    /// G2 (A9): Ohne Plan wird nach dem Ersatz-Plan gedreht (Kern: `OhnePlanDrehen`).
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
            jetzt: { zustand.jetzt },
            merken: { zustand.uebernehmen(laufend: $0) })
        return DrehLauf(
            videoId: videoId, plan: plan, tempo: kanal?.tempoWoerterProMinute, format: format, abgleich: abgleich,
            einstellungen: DrehSeite.einstellungen(
                video: video, kanaele: daten.kanaele, formate: daten.formate, videos: daten.videos),
            textModus: zustand.planModus(videoId: videoId), umgebung: umgebung, geraete: zustand.geraete,
            losfilmen: dazu || Losfilmen.filmtLos(plan: gespeichert))
    }

    // MARK: Werte für die Seite (aus dem Kern)

    /// Die Phase der Steuerung; nil = noch kein Dreh.
    var phase: SteuerungsPhase? { steuerung == nil ? nil : stand?.phase }

    /// Mit Plan: Info-Zone, Text, Timeline. Beim Losfilmen: das große Bild und die Reihe der Stücke.
    var mitPlan: Bool { !losfilmen }

    /// Der Plan, wie ihn die Film-Seite sieht; nil beim Losfilmen.
    private var filmPlan: Plan? { losfilmen ? nil : plan }

    /// Die Drehs dieses Videos, der laufende mit seinen neuesten Ereignissen.
    private var eigeneDrehs: [DrehMitEreignissen] {
        var laufend: DrehMitEreignissen?
        if let dreh { laufend = DrehMitEreignissen(dreh: dreh, ereignisse: ereignisse) }
        return DrehSeite.mitLaufendem(umgebung.drehs(), laufend: laufend).filter { $0.dreh.videoId == videoId }
    }

    /// Wie weit jeder Bereich gedreht ist.
    private var takeStand: FilmTakeStand { FilmSeite.takeStand(plan: filmPlan, tempo: tempo, drehs: eigeneDrehs) }

    var schriftStufe: Int { merker.schriftStufe }

    /// Was die Seite zeigt (dieselbe Eingabe zeichnen die Bilder im Katalog); nil, wenn es das Video nicht mehr gibt.
    var eingabe: FilmSeitenEingabe? {
        guard let video = umgebung.video() else { return nil }
        let drehs = eigeneDrehs
        let laeuft = FilmLeiste.laeuft(phase)
        let geraete = geraeteFuerSeite
        var live: FilmLive?
        if laeuft {
            live = FilmLive(bereichId: zeigerBereich, satz: stand?.satz, gelaufenMs: max(0, drehZeitMs - aufnahmeBeginnMs))
        }
        return FilmSeitenEingabe(
            plan: filmPlan, video: video, tempo: tempo,
            stand: FilmSeite.takeStand(plan: filmPlan, tempo: tempo, drehs: drehs), sitzung: sitzung, phase: phase,
            live: live, kamera: bereit || kameraLage == .fehlt ? kameraLage : .startet, problem: problem, geraete: geraete,
            bildKamera: bildKamera, filmDa: Set(geraete.map { $0.buchstabe }), spielt: spieler.laeuft, textModus: textModus,
            freiStuecke: losfilmen ? FilmSeite.losStuecke(plan: plan, takes: TakeAbleitung.takes(drehs)) : [],
            freiStichworte: freiStichworte)
    }

    /// Auftrag FP2: Ohne Plan gehören die Stichworte zum Stück und stehen mit ihm im Plan; vor seiner ersten Aufnahme die vorgemerkten.
    var freiStichworte: [String] {
        guard losfilmen else { return [] }
        if let id = offenesStueck?.teil.id ?? gewaehltesStueck, let teil = plan.alleTeile.first(where: { $0.id == id }) {
            return teil.stichworte
        }
        return vorgemerkteStichworte
    }

    /// Ohne Plan: die Stücke der Timeline (Reihenfolge des Plans, Länge ihres Takes); mit Plan leer.
    private var freiStuecke: [FilmFreiStueck] {
        losfilmen ? FilmSeite.losStuecke(plan: plan, takes: TakeAbleitung.takes(eigeneDrehs)) : []
    }

    /// Die Kameras für die Seite: im Dreh mit Kameras die Punkte der Kopplung, sonst dieses iPhone (für seine Warnungen).
    private var geraeteFuerSeite: [AufnahmeGeraet] {
        if let kameraGeraete { return kameraGeraete }
        return [AufnahmeGeraet(buchstabe: .a, name: "Dieses iPhone", istRegie: true,
                               stand: FilmLeiste.laeuft(phase) ? .nimmtAuf : .bereit, zustand: geraetZustand, bildGewaehlt: true)]
    }

    /// Die Zeilen im Blatt „Takes“: die Takes am Zeiger.
    var takeZeilen: [FilmTakeZeile] {
        FilmSeite.takesAmZeiger(sitzung, takes: TakeAbleitung.takes(eigeneDrehs)).map { take in
            FilmTakeZeile(id: Self.zeilenId(take), titel: FilmSeite.takeTitel(take), dauer: FilmSeite.takeDauer(take),
                          gut: take.urteil == .gut)
        }
    }

    private static func zeilenId(_ take: Take) -> String {
        take.drehId.description + "-" + String(take.clip) + "-" + String(take.vonMs)
    }

    /// Vorn/hinten geht vor jeder Aufnahme (nicht während einer läuft).
    var kameraWechselMoeglich: Bool { DrehSeite.kameraWechselMoeglich(phase: phase) }

    /// DA12: Die Erkennung gibt es im Dreh mit einem iPhone; mit gekoppelten Kameras dreht die Seite wie bisher.
    private var mitKameras: Bool { kopplung != nil || (geraete?.drehMitKameras() ?? false) }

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
                    if offen.art == .dynamisch { await wieder.erkennungSchalten(!losfilmen) }
                }
                dreh = offen
                await auffrischen()
                if let stand { textModus = stand.textModus }
                // Nachtrag 3: Die App wurde beim Drehen beendet; was aufgenommen war, ist behalten, und das wird gesagt.
                problem = FilmProblem.wiederaufgenommen
                Protokoll.schreib("Dreh", "Offener Dreh wiederaufgenommen")
            } catch {
                problem = FilmProblem.aus(error)
            }
        }
        geraetZustand = Self.messen(nimmtAuf: false)
        bereit = true
        vorgemerkteStarten()
        bilderAuffrischen()
    }

    private func kameraAufbauen() async {
        kameraLage = .startet
        do {
            let neu = try Protokoll.arbeit("Kamera bauen") {
                try AufnahmeAusruestung.standard(abgleich: abgleich, format: format, seite: kameraSeite)
            }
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
            kameraLage = .bereit
            problem = nil
            // G1 (A3): Erlaubnis, Sprachpaket und Erkenner jetzt vorbereiten, nicht erst beim Tipp auf Start.
            let zuhoerer = neu.zuhoerer
            let sprache = einstellungen.sprache
            Task.detached { await zuhoerer.vorbereiten(sprache: sprache) }
        } catch {
            kameraLage = .fehlt
            sitzung.vormerkungAufheben()
            problem = FilmProblem.aus(error) ?? FilmProblem.kameraKommtNicht
            Protokoll.schreib("Kamera", "Kamera startet nicht: " + FilmProblem.satz(error))
        }
    }

    /// „Nochmal versuchen“ nach einem Kamera-Fehler: die Kamera neu aufbauen.
    private func kameraNeu() async {
        if let alt = ausruestung { await alt.schliessen() }
        ausruestung = nil
        await kameraAufbauen()
        vorgemerkteStarten()
    }

    /// Wurde Aufnahme getippt, während die Kamera noch startete, beginnt sie jetzt.
    private func vorgemerkteStarten() {
        guard sitzung.vorgemerkt, bereit, kameraLage == .bereit else { return }
        filmKnopf(.aufnahme)
    }

    // MARK: Knöpfe der Film-Seite

    /// Was die nächste Aufnahme dreht: nichts Neues (`keine`), die gewählte Spanne ab dem Zeiger (`neu`), das zuletzt Gedrehte
    /// (`nochmal`).
    private enum SpannenWahl {
        case keine
        case neu
        case nochmal
    }

    /// Der große Knopf: Aufnahme oder Stopp; startet die Kamera noch, wird die Aufnahme vorgemerkt.
    func mitte(_ mitte: FilmMitte) {
        switch FilmSeite.mitteTippen(mitte) {
        case .befehl(let knopf): filmKnopf(knopf)
        case .vormerken: sitzung.vormerken()
        case .vormerkungAufheben: sitzung.vormerkungAufheben()
        }
    }

    /// Ein Knopf der Leiste (Kern: `FilmLeiste.befehl`).
    func filmKnopf(_ knopf: FilmKnopf) {
        switch FilmLeiste.befehl(knopf, phase: phase) {
        case .steuerung:
            if knopf == .aufnahme, kameraLage == .fehlt {
                problem = problem ?? FilmProblem.kameraKommtNicht
                return
            }
            if knopf == .aufnahme, !bereit || kameraLage != .bereit {
                sitzung.vormerken()
                return
            }
            guard let aufnahme = Self.aufnahmeKnopf(knopf) else { return }
            wiedergabeBeenden()
            self.knopf(aufnahme, spanne: knopf == .aufnahme ? .neu : .keine)
        case .nachlaufBeenden:
            arbeit { lauf in
                guard let steuerung = lauf.steuerung else { return }
                do {
                    if let kopplung = lauf.kopplung { _ = try await kopplung.fertig() } else { _ = try await steuerung.fertig() }
                } catch {
                    lauf.problem = FilmProblem.aus(error)
                }
                await lauf.auffrischen()
            }
        case .nochmalLetzte:
            wiedergabeBeenden()
            // Beim Losfilmen filmt „Nochmal“ dasselbe Stück noch einmal (Kern: `Losfilmen.befehl`).
            if losfilmen { self.knopf(.nochmal, spanne: .neu) } else { self.knopf(.start, spanne: .nochmal) }
        case .abspielen:
            abspielen()
        case .anhalten:
            anhalten()
        case .werkzeug, .keiner:
            break
        }
    }

    private static func aufnahmeKnopf(_ knopf: FilmKnopf) -> AufnahmeKnopf? {
        switch knopf {
        case .aufnahme: return .start
        case .stopp: return .stopp
        case .nochmal: return .nochmal
        case .weiter: return .weiter
        default: return nil
        }
    }

    /// Ein Befehl an die Steuerung; die Spanne der Sitzung gilt sofort (der Zeiger springt), die Steuerung bekommt sie vor dem Start.
    private func knopf(_ knopf: AufnahmeKnopf, spanne: SpannenWahl) {
        guard !beschaeftigt else { return }
        switch spanne {
        case .keine:
            break
        case .neu:
            filmStart = sitzung.aufnahmeBeginnt(stand: takeStand)
        case .nochmal:
            guard let start = sitzung.nochmal(stand: takeStand) else { return }
            filmStart = start
        }
        // Auftrag RG2: Die Zeit vom Tipp bis zur Wirkung misst die App selbst (der Bedien-Test liest sie aus dem Protokoll;
        // die Uhr des Tests mäße den langsamen Mac mit).
        let getippt = GeraetWerte.uhrMs()
        Protokoll.bedienung("Knopf \(knopf.rawValue)")
        arbeit { lauf in
            await lauf.knopfAusfuehren(knopf, mitSpanne: spanne != .keine)
            Protokoll.schreib("zeit", "Knopf \(knopf.rawValue) wirkt nach \(GeraetWerte.uhrMs() - getippt) ms")
        }
    }

    /// Eine Arbeit, auf die die Knöpfe warten; dauert sie länger als 0,3 s, zeigt die Seite ein Zeichen.
    private func arbeit(_ tun: @escaping @MainActor (DrehLauf) async -> Void) {
        guard !beschaeftigt else { return }
        beschaeftigt = true
        arbeitNummer &+= 1
        let nummer = arbeitNummer
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard let self, self.beschaeftigt, self.arbeitNummer == nummer else { return }
            self.wartet = true
        }
        Task {
            await tun(self)
            beschaeftigt = false
            wartet = false
        }
    }

    private func knopfAusfuehren(_ knopf: AufnahmeKnopf, mitSpanne: Bool) async {
        // Auftrag OP: Beim Losfilmen legt Start vorher ein neues Stück an; „Nochmal“ in der Pause filmt dasselbe noch einmal.
        let los = losfilmen && !mitKameras ? Losfilmen.befehl(knopf: knopf, phase: phase) : nil
        let befehl = los?.befehl ?? DrehSeite.befehl(knopf: knopf, phase: phase)
        if let los, befehl == .starten || befehl == .neuerDreh {
            guard await stueckVorbereiten(neu: los.neuesStueck) else {
                problem = FilmProblem.nichtGespeichert
                return
            }
        } else if mitSpanne, befehl == .starten, let steuerung, dreh?.art == .dynamisch {
            // Auftrag FP: Die Aufnahme dreht genau die Spanne der Sitzung.
            await steuerung.spanneSetzen(filmStart)
        }
        switch befehl {
        case .neuerDreh:
            await neuerDreh()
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
                problem = nil
            } catch {
                problem = FilmProblem.aus(error)
            }
        }
        await auffrischen()
    }

    /// Ein neuer Dreh: Der bisherige wird beendet, der neue gespeichert, seine Steuerung gebaut und gestartet.
    private func neuerDreh() async {
        guard let ausruestung else { return }
        await bisherigenBeenden()
        let drehs = umgebung.drehs()
        // Auftrag WG: Dreh-Nummern, deren Clip-Dateien schon im Ordner liegen, sind belegt (auch wenn die App den Dreh nach
        // einem Neustart nicht mehr kennt). Die Platte wird abseits des Haupt-Fadens gelesen.
        let ablage = ausruestung.dienst.ablage
        let kuerzel = einstellungen.videoKuerzel
        let belegt = await Task.detached {
            Clipname.belegteDrehNummern(dateinamen: ablage.filmDateien(), videoKuerzel: kuerzel)
        }.value
        // DA12: Mit einem iPhone ist der Dreh dynamisch (Takes entstehen aus Tipps und aus der Erkennung).
        guard let neu = DrehSeite.drehAnlegen(
            videoId: videoId, plan: plan, auswahl: .alles, bisherige: drehs.map { $0.dreh }, start: umgebung.jetzt(),
            dynamisch: DrehSeite.erkennungMoeglich(mitKameras: mitKameras), belegt: belegt) else {
            problem = FilmProblem.nichtsZuDrehen
            return
        }
        guard await umgebung.ausfuehren(Schritt(.drehSpeichern(neu))) == .vorgemerkt else {
            problem = FilmProblem.nichtGespeichert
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
            problem = nil
            if neu.art == .dynamisch, losfilmen {
                await stueckAnSteuerung(neueSteuerung)
            } else if neu.art == .dynamisch {
                // Auftrag FP: genau die Spanne der Sitzung; Takes erkennen ist immer an, wo es geht (Nachtrag 1).
                await neueSteuerung.spanneSetzen(filmStart)
                await neueSteuerung.erkennungSchalten(true)
            }
            _ = try await neueSteuerung.teilStarten()
        } catch {
            problem = FilmProblem.aus(error)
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
        problem = nil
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

    // MARK: Timeline und Ansehen (Auftrag FP)

    /// Mit Plan: Bereich wählen (weitere Tipps lassen ihn wachsen). Ohne Plan: das Stück ansehen; das nächste kommt dahinter.
    func antippen(_ id: Kennung) {
        wiedergabeBeenden()
        if losfilmen {
            // Auftrag FP2: Antippen wählt nur (wie am iPhone); das Bild zeigt den Anfang des Stücks, „Abspielen“ spielt ab.
            sitzung.stueckAntippen(id, stuecke: freiStuecke)
            stueckWaehlen(id)
            bildAmZeiger()
        } else {
            sitzung.antippen(id)
        }
    }

    func strichZiehen(_ strich: SpannenStrich, zuMs ms: Int) {
        wiedergabeBeenden()
        sitzung.strichZiehen(strich, zuMs: ms)
    }

    /// Der Zeiger wird gezogen: Das heißt ansehen; das Bild zeigt den Take genau an der Stelle des Zeigers.
    func zeigerZiehen(zuMs ms: Int) {
        wiedergabeBeenden()
        if losfilmen {
            sitzung.zeigerZiehen(zuMs: ms, stuecke: freiStuecke)
            if let stueck = sitzung.stueck { stueckWaehlen(stueck) }
        } else {
            sitzung.zeigerZiehen(zuMs: ms)
        }
        bildAmZeiger()
    }

    /// Auftrag FP2: Das Bild zeigt (angehalten) den Take an der Stelle des Zeigers (Kern `FilmSeite.spielStelle`).
    private func bildAmZeiger() {
        guard let stelle = FilmSeite.spielStelle(sitzung, takes: TakeAbleitung.takes(eigeneDrehs), stuecke: freiStuecke) else { return }
        // Liegt der Take schon im Spieler, nur springen (beim Ziehen kommt das oft hintereinander).
        if stelle.take == geladenerTake {
            spieler.springen(zuMs: stelle.abMs)
        } else {
            takeSpielen(stelle.take, ab: stelle.abMs, abspielen: false)
        }
    }

    /// Auftrag FP2: der Maßstab der Timeline (zwei Finger); er wird gemerkt und gilt auch im Schnitt.
    func massstabSetzen(_ massstab: SchnittMassstab) { merkerAendern { $0.massstab = massstab } }

    /// Ohne Plan: „Neu“ – zurück zur Kamera, das nächste Stück kommt ans Ende (Auftrag SL: auch die Sitzung wählt keins mehr, damit
    /// der Zeiger am Ende bei „Neu“ steht, Kern `FilmSeite.reihe`).
    func neuesStueck() {
        wiedergabeBeenden()
        stueckWaehlen(nil)
        sitzung.stueckWaehlen(nil)
        sitzung.zurKamera()
    }

    /// Ein Take im Blatt „Takes“: ansehen.
    func takeAnsehen(_ zeile: String) {
        guard let take = FilmSeite.takesAmZeiger(sitzung, takes: TakeAbleitung.takes(eigeneDrehs))
            .first(where: { Self.zeilenId($0) == zeile }) else { return }
        wiedergabeBeenden()
        sitzung.abspielen(filmAmZeiger: true)
        takeSpielen(take)
    }

    func modusWechseln(_ modus: FilmModus) {
        guard !FilmLeiste.laeuft(phase) else { return }
        wiedergabeBeenden()
        sitzung.modusWechseln(modus)
    }

    func infoUmschalten() { sitzung.infoUmschalten() }

    /// Abspielen beginnt am Zeiger (Auftrag FP2, Kern `FilmSeite.spielStelle`): mit Plan der Take dort (liegt dort keiner, das zuletzt
    /// Gedrehte), ohne Plan das Stück unter dem Zeiger ab der Stelle darin. Steht man noch an der Kamera, das gewählte Stück von vorn.
    private func abspielen() {
        wiedergabeBeenden()
        let takes = TakeAbleitung.takes(eigeneDrehs)
        if losfilmen {
            if !sitzung.siehtFilm {
                guard let stueck = sitzung.stueck ?? gewaehltesStueck ?? plan.alleTeile.last?.id else { return }
                sitzung.stueckAntippen(stueck, stuecke: freiStuecke)
            }
        } else {
            let amZeiger = sitzung.bereichAmZeiger.map { takeStand.hatTake($0) } ?? false
            sitzung.abspielen(filmAmZeiger: amZeiger)
        }
        guard let stelle = FilmSeite.spielStelle(sitzung, takes: takes, stuecke: freiStuecke) else { return }
        takeSpielen(stelle.take, ab: stelle.abMs)
    }

    /// Anhalten: Das Bild bleibt stehen, dort beginnt die nächste Aufnahme.
    private func anhalten() {
        spielTask?.cancel()
        spielTask = nil
        spieler.anhalten()
        sitzung.abspielenEndet(beiMs: sitzung.zeigerMs)
    }

    /// Ein Tipp, der etwas anderes will: Der Film hält an (das Bild folgt dann der Sitzung).
    private func wiedergabeBeenden() {
        spielTask?.cancel()
        spielTask = nil
        if spieler.laeuft { spieler.anhalten() }
    }

    /// Legt den Take in den Spieler (die Dateien werden abseits des Haupt-Fadens gelesen), springt an die Stelle `ab` (ms im Take)
    /// und spielt ihn ab.
    private func takeSpielen(_ take: Take?, ab: Int = 0, abspielen: Bool = true) {
        spielTask?.cancel()
        // Nach ✕ nichts mehr laden (der Schnitt meldet seine Stelle noch beim Verlassen).
        guard !schliesst, let take, let drehMit = eigeneDrehs.first(where: { $0.dreh.id == take.drehId }) else {
            spielTask = nil
            return
        }
        let ordner = AufnahmeAusruestung.ordner()
        let spieler = spieler
        spielTask = Task { [weak self] in
            let quelle = await Task.detached(priority: .userInitiated) {
                FilmQuelle.take(take, dreh: drehMit, ordner: ordner)
            }.value
            guard let self, !Task.isCancelled else { return }
            guard let quelle else {
                self.problem = FilmProblem.filmNichtDa
                self.sitzung.zurKamera()
                return
            }
            if self.geladenerTake != take {
                await spieler.laden(quelle)
                self.geladenerTake = take
            }
            guard !Task.isCancelled else { return }
            spieler.springen(zuMs: ab)
            guard abspielen else { return }
            spieler.abspielen()
            await self.wiedergabeBeobachten()
        }
    }

    /// Wartet, bis der Take zu Ende gelaufen ist (läuft er nach 3 s nicht an, gilt er als zu Ende), dann wie am Ende der Spanne.
    private func wiedergabeBeobachten() async {
        var lief = false
        var gewartet = 0
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 100_000_000)
            gewartet += 100
            if spieler.laeuft {
                lief = true
                continue
            }
            if lief || gewartet >= 3000 { break }
        }
        guard !Task.isCancelled else { return }
        sitzung.abspielenEndet(beiMs: sitzung.spielBisMs ?? sitzung.zeigerMs)
    }

    // MARK: Schnitt (Auftrag FP mit SN)

    /// Beim Umschalten in den Schnitt: die Stelle im Film zum Zeiger; nil = am Anfang. Beim Losfilmen über die Stücke (Auftrag FP2).
    func filmStelle(_ film: Film) -> Int? {
        if losfilmen { return FilmBruecke.filmMs(losMs: sitzung.zeigerMs, stuecke: freiStuecke, film: film) }
        return FilmBruecke.filmMs(planMs: sitzung.zeigerMs, plan: plan, tempo: tempo, film: film)
    }

    /// Zurück aus dem Schnitt: Der Zeiger steht an derselben Stelle (im Plan oder in der Reihe der Stücke).
    func schnittVerlassen(_ film: Film, beiMs ms: Int) {
        let stelle = losfilmen
            ? FilmBruecke.losMs(filmMs: ms, stuecke: freiStuecke, film: film)
            : FilmBruecke.planMs(filmMs: ms, plan: plan, tempo: tempo, film: film)
        guard let stelle else { return }
        zeigerZiehen(zuMs: stelle)
    }

    // MARK: Einstellungen der Seite

    /// Ablesen oder Frei: gilt im laufenden Dreh sofort (Ereignis) und bleibt am Video (`dreh_text`).
    func textModusSetzen(_ modus: DrehTextModus) {
        guard modus != textModus else { return }
        textModus = modus
        Task {
            if let steuerung, phase != .fertig {
                do { _ = try await steuerung.textModusWechseln(modus) } catch { problem = FilmProblem.aus(error) }
                await auffrischen()
            }
            if let video = umgebung.video(), let schritt = PlanErstellen.modusSchritt(video: video, modus: modus) {
                _ = await umgebung.ausfuehren(schritt)
            }
        }
    }

    func schriftSetzen(_ stufe: Int) { merkerAendern { $0.schriftStufe = min(max(stufe, 0), 2) } }

    func hoehenSetzen(_ zonen: FilmZonen) { merkerAendern { $0.zonen = zonen } }

    func bildHilfenSetzen(_ hilfen: Set<AufnahmeBildHilfe>) {
        merkerAendern { $0.bildHilfen = hilfen.sorted { $0.rawValue < $1.rawValue } }
    }

    /// Auftrag FP2: Die Stichworte gehören zum gewählten Stück und werden mit dem Plan gespeichert. Gibt es das Stück noch nicht (vor
    /// der ersten Aufnahme), kommen sie mit dem neuen Stück in den Plan.
    func stichworteSetzen(_ zeilen: [String]) {
        guard losfilmen else { return }
        guard offenesStueck == nil, let id = gewaehltesStueck, plan.alleTeile.contains(where: { $0.id == id }) else {
            vorgemerkteStichworte = Losfilmen.stichwortZeilen(zeilen)
            return
        }
        stueckArbeit { lauf in
            guard let gespeichert = await lauf.gespeicherterPlan(),
                  let neu = Losfilmen.stichworte(plan: gespeichert, teil: id, zeilen: zeilen) else { return }
            _ = await lauf.stueckSpeichern(neu.plan, neu.schritt)
        }
    }

    func kameraWaehlen(_ buchstabe: KameraBuchstabe) { bildKamera = buchstabe }

    /// Der Knopf beim Problem: verstanden (weg), nochmal versuchen (die Kamera neu), Einstellungen (öffnet die Seite selbst; danach
    /// kann man es nochmal versuchen).
    func loesung(_ loesung: FilmLoesung) {
        switch loesung {
        case .verstanden:
            problem = nil
        case .nochmalVersuchen:
            problem = nil
            if kameraLage == .fehlt { Task { await kameraNeu() } }
        case .einstellungen:
            if let satz = problem?.satz { problem = FilmProblem(satz: satz, loesung: .nochmalVersuchen) }
        }
    }

    private func merkerAendern(_ aendern: (inout FilmMerker) -> Void) {
        var neu = merker
        aendern(&neu)
        guard neu != merker else { return }
        merker = neu
        speicher.set(neu.daten, forKey: FilmMerker.speicherSchluessel)
    }

    /// Vordere oder hintere Kamera: vor jeder Aufnahme (Kern: `DrehSeite.kameraWechselMoeglich`).
    /// Nachtrag KE: Die Sitzung bleibt; die Kamera tauscht nur ihren Bild-Eingang (Ton, Zuhörer, Dreh-Dienst und Vorschau
    /// bleiben stehen). Der Wechsel sperrt nicht die Seite: Ein Start wartet in der Kamera, bis der Wechsel durch ist.
    func kameraWechseln(_ seite: KameraSeite) {
        guard seite != kameraSeite, kameraWechselMoeglich, !kameraWechselt else { return }
        let vorher = kameraSeite
        kameraSeite = seite
        kameraWechselt = true
        Task {
            defer { kameraWechselt = false }
            guard let ausruestung, kameraLage != .fehlt else {
                // Noch keine Kamera (sie ließ sich nicht vorbereiten): jetzt mit der neuen Seite aufbauen.
                await kameraNeu()
                if kameraLage == .bereit { merkerAendern { $0.kameraSeite = seite } }
                return
            }
            do {
                kameraSeite = try await ausruestung.seiteWechseln(seite)
                merkerAendern { $0.kameraSeite = kameraSeite }
            } catch {
                kameraSeite = vorher
                problem = FilmProblem.aus(error)
            }
        }
    }

    /// Nachtrag KE: Ein Wechsel vorn/hinten läuft (nur der nächste Wechsel wartet darauf).
    @ObservationIgnored private var kameraWechselt = false

    /// ✕: wirkt immer (Nachtrag 3). Läuft eine Aufnahme, wird sie gestoppt und behalten (die Seite hat vorher gefragt); dann Dreh
    /// fertig, Ende eingetragen, Kamera aus, Seite zu. Ein Befehl, der gerade läuft, hält ✕ nicht auf.
    func beenden() {
        guard !schliesst else { return }
        schliesst = true
        wiedergabeBeenden()
        Task {
            await aufnahmeBehalten()
            await aufraeumen()
            schliessen()
        }
    }

    /// Auftrag WG: Die App geht in den Hintergrund (App-Wechsel, Sperren, Anruf): Eine laufende Aufnahme wird gestoppt und mit
    /// ihren Ereignissen in die Daten der App geschrieben; die Seite bleibt offen, danach dreht man weiter. `fertig` ruft die
    /// Seite, sobald das gesichert ist (sie gibt damit die Frist von iOS zurück).
    func hintergrund(fertig: @escaping @MainActor () -> Void) {
        guard !schliesst, FilmLeiste.laeuft(phase) else {
            fertig()
            return
        }
        Protokoll.schreib("Dreh", "App geht in den Hintergrund, Phase \(String(describing: phase)): Aufnahme wird gesichert")
        Task {
            await aufnahmeBehalten()
            await auffrischen()
            Protokoll.schreib("Dreh", "Gesichert, Phase \(phase.map { String(describing: $0) } ?? "–")")
            fertig()
        }
    }

    /// Stoppt eine laufende Aufnahme wie der Stopp-Knopf (Countdown: abbrechen), damit sie gespeichert ist.
    private func aufnahmeBehalten() async {
        guard let steuerung, FilmLeiste.laeuft(phase) else { return }
        // Auftrag WG: Ohne Kameras stoppt `DrehSeite.sichern` bis zum Ende (auch durch den Nachlauf), ohne auf den Takt zu warten.
        guard let kopplung else {
            await DrehSeite.sichern(steuerung)
            return
        }
        do {
            switch FilmLeiste.befehl(.stopp, phase: phase) {
            case .steuerung(let befehl):
                try await DrehSeite.ausfuehren(befehl, an: kopplung)
            case .nachlaufBeenden:
                _ = try await kopplung.fertig()
            default:
                break
            }
        } catch {
            Protokoll.schreib("Dreh", "Stopp beim Schließen ging nicht: " + FilmProblem.satz(error))
        }
    }

    private func aufraeumen() async {
        taktTask?.cancel()
        taktTask = nil
        spielTask?.cancel()
        spielTask = nil
        spieler.anhalten()
        await bisherigenBeenden()
        if let ausruestung { await ausruestung.schliessen() }
    }

    // MARK: Takt

    /// Was die Daten der App von diesem Dreh schon haben (`umgebung.merken`).
    @ObservationIgnored private var gemerkteEreignisse: [Ereignis] = []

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
            drehZeitMs = ansicht.zeitMs
            neu = DrehSeite.dynamischerStand(ansicht, zeigerBereich: zeigerBereich, plan: plan)
        } else {
            let ansicht = await steuerung.ansicht()
            drehZeitMs = ansicht.zeitMs
            neu = DrehSeitenStand(ansicht)
        }
        ereignisse = await steuerung.ereignisse()
        let vorher = stand?.phase
        stand = neu
        // Auftrag WG: Phasenwechsel und Hinweise stehen im Protokoll; ein neuer Hinweis (Kamera startet nicht, Anruf …) wird
        // auf der Film-Seite gezeigt. Vorher blieb er still: Start getippt, nichts lief, und niemand sah warum.
        if vorher != neu.phase {
            Protokoll.schreib("Dreh", "Phase \(vorher.map { String(describing: $0) } ?? "–") → \(String(describing: neu.phase))")
        }
        if let neuesProblem = FilmProblem.ausHinweis(neu.hinweis, vorher: gezeigterHinweis) {
            Protokoll.schreib("Dreh", "Hinweis: " + neuesProblem.satz)
            problem = neuesProblem
        }
        gezeigterHinweis = neu.hinweis
        if neu.phase == .aufnahme, vorher != .aufnahme, vorher != .nachlauf { aufnahmeBeginnMs = drehZeitMs }
        // Auftrag FP: nach dem Stopp rückt die Spanne weiter (die Ereignisse sind schon die neuesten).
        if vorher == .aufnahme || vorher == .nachlauf, !FilmLeiste.laeuft(neu.phase) {
            sitzung.nachStopp(stand: takeStand)
        }
        await offenesStueckPruefen(neu.phase)
        if vorher != neu.phase {
            geraetZustand = Self.messen(nimmtAuf: neu.phase == .aufnahme || neu.phase == .nachlauf)
        }
        // Nach jeder Aufnahme stehen ihre Ereignisse sofort in den Daten der App (25.12., Rundgang: Der Schnitt blieb leer, weil sie
        // erst mit dem nächsten Abgleich ankamen).
        if !FilmLeiste.laeuft(neu.phase), let dreh, ereignisse != gemerkteEreignisse {
            gemerkteEreignisse = ereignisse
            umgebung.merken(DrehMitEreignissen(dreh: dreh, ereignisse: ereignisse))
        }
        // Erst das Ende speichern, dann den Takt anhalten: Der Takt-Task, in dem das hier oft läuft, wird dabei abgebrochen.
        if neu.phase == .fertig { await endeSpeichern() }
        taktAnpassen()
        bilderAuffrischen()
    }

    /// Auftrag FP2: Liest die Bilder der gedrehten Stücke neu, sobald sich ein Take geändert hat (abseits des Haupt-Fadens; nicht
    /// während einer Aufnahme).
    private func bilderAuffrischen() {
        guard !FilmLeiste.laeuft(phase) else { return }
        let drehs = eigeneDrehs
        let takes = FilmSeite.bildTakes(TakeAbleitung.takes(drehs), ohnePlan: losfilmen)
        guard takes != bildTakesGelesen else { return }
        bildTakesGelesen = takes
        let ordner = AufnahmeAusruestung.ordner()
        bildTask?.cancel()
        bildTask = Task { [weak self] in
            let gelesen = await Task.detached(priority: .utility) {
                FilmQuelle.stellen(takes, drehs: drehs, ordner: ordner)
            }.value
            guard let self, !Task.isCancelled, let gelesen else { return }
            self.bildStellen = gelesen.stellen
            if self.bilder == nil { self.bilder = FilmBilder(ordner: gelesen.filme) }
        }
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
            let stueck = Losfilmen.neuesStueck(plan: gespeichert, video: video, nach: gewaehltesStueck,
                                               stichworte: vorgemerkteStichworte)
            offenesStueck = stueck
            plan = stueck.plan
        }
        if let steuerung, dreh?.art == .dynamisch { await stueckAnSteuerung(steuerung) }
        return true
    }

    /// Die Steuerung dreht das Stück der nächsten Aufnahme, ohne Erkennung (die Stücke haben keinen Text zum Ablesen).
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
            vorgemerkteStichworte = []
            for schritt in offen.schritte {
                let ausgang = await umgebung.ausfuehren(schritt)
                guard ausgang == .vorgemerkt else {
                    problem = FilmProblem.nichtGespeichert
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

    /// Auftrag FP2: ein Knopf am gewählten Stück (Kern `FilmStueckKnopf`; „Umbenennen“ fragt die Seite erst nach dem Namen).
    /// Abspielen und Nochmal stehen nur in der Leiste (Auftrag SL).
    func stueckKnopf(_ knopf: FilmStueckKnopf) {
        guard let id = sitzung.stueck ?? gewaehltesStueck else { return }
        switch knopf {
        case .umbenennen:
            break
        case .loeschen:
            wiedergabeBeenden()
            stueckLoeschen(id)
        }
    }

    /// Das gewählte Stück umbenennen.
    func gewaehltesUmbenennen(_ titel: String) {
        guard let id = sitzung.stueck ?? gewaehltesStueck else { return }
        stueckUmbenennen(id, titel: titel)
    }

    /// Ein Stück wurde gezogen und losgelassen, `umMs` weit: Der Kern sagt, an welche Stelle es fällt (`FilmLosReihe.zielStelle`).
    func stueckZiehen(_ teil: Kennung, umMs: Int) {
        let reihe = FilmLosReihe(freiStuecke)
        guard let lage = reihe.lage(teil) else { return }
        stueckVerschieben(teil, zuStelle: reihe.zielStelle(teil, mitteMs: lage.mitteMs + umMs))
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
            let name = gespeichert.alleTeile.first(where: { $0.id == teil })?.titel ?? ""
            guard await lauf.stueckSpeichern(weg.plan, weg.schritt) else { return }
            lauf.geloeschtesStueck = weg
            lauf.loeschHinweis = RueckgaengigEintrag(text: "„" + name + "“ gelöscht")
            if lauf.gewaehltesStueck == teil { lauf.gewaehltesStueck = nil }
            if lauf.sitzung.stueck == teil { lauf.sitzung.stueckWaehlen(nil) }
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
    private func stueckArbeit(_ tun: @escaping @MainActor (DrehLauf) async -> Void) {
        guard offenesStueck == nil else { return }
        arbeit(tun)
    }

    /// Speichert den Schritt und gibt den neuen Plan an die Steuerung (während einer Aufnahme erst vor der nächsten).
    private func stueckSpeichern(_ neu: Plan, _ schritt: Schritt) async -> Bool {
        let ausgang = await umgebung.ausfuehren(schritt)
        guard ausgang == .vorgemerkt else {
            problem = FilmProblem.nichtGespeichert
            return false
        }
        await planSetzen(neu)
        problem = nil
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
