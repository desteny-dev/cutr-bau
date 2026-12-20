import Foundation
import Observation
import UIKit
import DrehKern

// Auftrag E05: der Dienst hinter der Seite „Geräte“. Er hält die Steuerung des Kerns (`GeraeteRegie` oder `GeraeteKamera`) über
// einer echten `NetzLeitung`, ruft alle 250 ms `tick()` und legt die fertigen Ansichten für die Seiten bereit. Er rechnet nichts:
// Stand, Zeilen, Code, Sätze kommen aus dem Kern.
//
// Was er sich merkt (UserDefaults): die Rolle dieses iPhones und die Geräte der Regie (`[Geraet]` als JSON, mit Buchstabe und Platz).
// Die Schlüssel der Kopplung liegen im Schlüsselbund der Leitung (`KeychainBund`), die Kennung des Geräts unter
// `kopplung_geraet_id` (dieselbe wie die Probe „Kopplung“).
//
// Wann er startet (BESCHLOSSEN.md, E05): Als Kamera sofort beim Start der App (sonst findet sie ihre Regie nicht von selbst wieder).
// Als Regie beim Start der App nur, wenn sie schon Geräte kennt; sonst erst, wenn die Seite „Geräte“ aufgeht (so fragt iOS nach dem
// lokalen Netz nicht schon vor der Anmeldung). Die Seite schließt ihn nie; nur ein Wechsel der Rolle schließt die alte Steuerung.
//
// Auftrag E07 (Dreh mit Kameras): Als Kamera nimmt dieses iPhone selbst auf, in seinen eigenen Ordner der Aufnahmen
// (`AufnahmeAusruestung.ordner()`, Filme in `filme/`, Einträge in `clips.jsonl`); der Film geht nie über die Leitung oder den
// Server. Als Regie gibt der Dienst für einen Dreh einen Zweig seiner Leitung an die Dreh-Seite (`drehBeginnen`); die Seite
// „Geräte“ ruht, bis die Dreh-Seite ihn zurückgibt (`drehBeendet`).

/// Die Rolle dieses iPhones auf der Seite „Geräte“.
enum GeraeteRolle: String, Sendable {
    case regie
    case kamera
}

@MainActor
@Observable
final class GeraeteDienst {
    private(set) var rolle: GeraeteRolle
    /// Was die Seite der Regie zeigt.
    private(set) var regieAnsicht: GeraeteAnsicht
    /// Was die Seite der Kamera zeigt.
    private(set) var kameraAnsicht: GeraeteKameraAnsicht
    /// Warum der Start nicht ging (Satz aus dem Kern); nil = alles gut.
    private(set) var startFehler: String?
    /// Der Wechsel der Rolle, 5 s lang rückgängig (das Gerüst zeigt ihn unten über der neuen Wurzel).
    var rueckgaengig: RueckgaengigEintrag?

    @ObservationIgnored private var regie: GeraeteRegie?
    @ObservationIgnored private var kamera: GeraeteKamera?
    /// Auftrag E08: nimmt die Vorschau-Stücke der Kameras an (nur als Regie); lebt über das Ende eines Drehs hinaus.
    @ObservationIgnored private var vorschauEmpfang: VorschauEmpfang?
    @ObservationIgnored private var takt: Task<Void, Never>?
    @ObservationIgnored private var laeuft = false
    @ObservationIgnored private let speicher: UserDefaults
    /// Nur Bilder und Beispiel-Modus: zeigt die gegebenen Ansichten und startet nie eine Leitung.
    @ObservationIgnored private let nurBild: Bool

    static let rolleSchluessel = "geraete_rolle"
    static let gedaechtnisSchluessel = "geraete_gedaechtnis"
    /// So oft fragt der Dienst die Steuerung (Takt des Kerns: „etwa alle 250 ms“).
    static let taktMs = 250

    /// Der Dienst auf dem iPhone: liest die gemerkte Rolle, startet noch nichts.
    init(speicher: UserDefaults = .standard) {
        self.speicher = speicher
        self.nurBild = false
        self.rolle = GeraeteRolle(rawValue: speicher.string(forKey: GeraeteDienst.rolleSchluessel) ?? "") ?? .regie
        self.regieAnsicht = GeraeteDienst.leereRegie
        self.kameraAnsicht = GeraeteDienst.leereKamera
    }

    /// Für Bilder, Tests und den Beispiel-Modus: zeigt nur die gegebenen Ansichten, startet nie eine Leitung.
    init(bild rolle: GeraeteRolle, regie: GeraeteAnsicht? = nil, kamera: GeraeteKameraAnsicht? = nil,
         startFehler: String? = nil) {
        self.speicher = .standard
        self.nurBild = true
        self.rolle = rolle
        self.regieAnsicht = regie ?? GeraeteDienst.leereRegie
        self.kameraAnsicht = kamera ?? GeraeteDienst.leereKamera
        self.startFehler = startFehler
    }

    private static let leereRegie = GeraeteAnsicht(stand: .niemandGekoppelt, zeilen: [])
    private static let leereKamera = GeraeteKameraAnsicht(
        stand: .sucht, regieName: nil, buchstabe: nil, name: nil,
        standText: GeraeteSaetze.kameraStand(.sucht, regie: nil), akkuText: AufnahmeSaetze.keinWert,
        speicherText: AufnahmeSaetze.keinWert, codeEingabe: true, hinweis: nil)

    // MARK: - Starten

    /// Beim Start der App (siehe Kopf der Datei: wann er startet).
    func appStart() async {
        guard !nurBild else { return }
        if rolle == .kamera || !gedaechtnis().isEmpty {
            await starten()
        }
    }

    /// Startet die Steuerung der jetzigen Rolle; läuft sie schon, geschieht nichts.
    func starten() async {
        guard !nurBild, !laeuft else { return }
        laeuft = true
        startFehler = nil
        let id = KopplungAblauf.geraeteKennung(speicher: speicher)
        let name = GeraetWerte.modell()
        let eigeneKamera = GeraeteDienst.eigeneKamera()
        switch rolle {
        case .regie:
            let leitung = NetzLeitung(rolle: .regie, eigeneId: id, name: name)
            let neu = GeraeteRegie(
                leitung: leitung, name: name, gedaechtnis: gedaechtnis(), uhrMs: GeraetWerte.uhrMs,
                leitungsUhrMs: GeraetWerte.uhrMs,
                eigenerZustand: { KameraWerte.geraetZustand(await eigeneKamera.zustand()) },
                merken: { [weak self] geraete in await self?.merken(geraete) })
            do {
                try await neu.starten()
            } catch {
                startFehler = GeraeteSaetze.fehler(error)
                await neu.schliessen()
                laeuft = false
                return
            }
            // Auftrag E08: Die Vorschau-Filme der Kameras nimmt ein Empfang an, der über das Ende eines Drehs hinaus lebt.
            if let ablage = try? AufnahmeAblage(ordner: AufnahmeAusruestung.ordner()) {
                let empfang = VorschauDienst.empfang(ablage: ablage)
                vorschauEmpfang = empfang
                await neu.vorschauEmpfangSetzen(empfang)
            }
            regie = neu
            regieAnsicht = await neu.ansicht()
        case .kamera:
            let leitung = NetzLeitung(rolle: .kamera, eigeneId: id, name: name)
            let art: GeraetArt = UIDevice.current.userInterfaceIdiom == .pad ? .ipad : .iphone
            let aufnahme = GeraeteDienst.kameraAufnahme()
            let ablage = aufnahme.ablage
            let filmOrdner = aufnahme.filmOrdner
            let neu = GeraeteKamera(
                leitung: leitung, kamera: aufnahme.kamera,
                hallo: Hallo(name: name, geraetArt: art, appVersion: AppVersion.text), uhrMs: GeraetWerte.uhrMs,
                vorhandeneDateinamen: { GeraeteDienst.dateinamen(in: filmOrdner) },
                clipSenke: { clip in _ = try? ablage?.clipEintragen(clip) },
                vorschauQuelle: VorschauDienst.quelle(filmOrdner: filmOrdner),
                vorschauClips: { ablage.map { VorschauDienst.clips(ablage: $0) } ?? [] })
            kamera = neu
            await neu.starten()
            await aufnahme.kamera.vorbereiten()
            kameraAnsicht = await neu.ansicht()
        }
        takt = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(GeraeteDienst.taktMs))
                guard let self else { return }
                await self.tick()
            }
        }
    }

    /// Die Kamera dieses iPhones (im Simulator die nachgebaute). Die Regie liest nur Akku und Speicher von ihr.
    private static func eigeneKamera() -> any Kamera {
        #if targetEnvironment(simulator)
        return SimulatorKamera(ordner: ProbeAusruestung.dokumente())
        #else
        return EchteKamera(ordner: ProbeAusruestung.dokumente())
        #endif
    }

    /// Auftrag E07: die Teile, mit denen das Kamera-iPhone selbst aufnimmt. Die Filme liegen im Ordner der Aufnahmen wie beim
    /// Dreh mit einem iPhone (`AufnahmeAusruestung.ordner()`); lässt sich die Ablage nicht anlegen, kommen sie in die Dokumente
    /// (ohne Einträge).
    private static func kameraAufnahme() -> (kamera: BereiteKamera, ablage: AufnahmeAblage?, filmOrdner: URL) {
        let ablage = try? AufnahmeAblage(ordner: AufnahmeAusruestung.ordner())
        let filmOrdner = ablage?.filmOrdner ?? ProbeAusruestung.dokumente()
        #if targetEnvironment(simulator)
        let innen = SimulatorKamera(ordner: filmOrdner)
        let kamera = BereiteKamera(innen: innen, bereitmachen: { try? await AudioSitzung.vorbereitenAbseits() })
        #else
        let innen = EchteKamera(ordner: filmOrdner)
        let kamera = BereiteKamera(innen: innen, bereitmachen: { try await innen.bereitmachen() })
        #endif
        return (kamera, ablage, filmOrdner)
    }

    /// Die Namen der Filme, die schon auf diesem iPhone liegen (nach einem Neustart zählt die Nummer weiter).
    nonisolated private static func dateinamen(in ordner: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: ordner.path)) ?? []
    }

    private func tick() async {
        if let r = regie {
            await r.tick()
            let neu = await r.ansicht()
            if neu != regieAnsicht { regieAnsicht = neu }
        }
        if let k = kamera {
            await k.tick()
            let neu = await k.ansicht()
            if neu != kameraAnsicht { kameraAnsicht = neu }
        }
    }

    // MARK: - Regie

    /// „Gerät koppeln“ und „Neuer Code“: zeigt einen frischen Code (der alte gilt nicht mehr).
    func koppelnBeginnen() async {
        if regie == nil { await starten() }
        guard let r = regie else { return }
        await r.koppelnBeginnen()
        regieAnsicht = await r.ansicht()
    }

    /// „Fertig“: Der Code verschwindet; die gekoppelten Geräte bleiben.
    func koppelnBeenden() async {
        guard let r = regie else { return }
        await r.koppelnAbbrechen()
        regieAnsicht = await r.ansicht()
    }

    // MARK: - Dreh mit Kameras (Auftrag E07)

    /// Was die Dreh-Seite für einen Dreh mit den Kameras bekommt: einen eigenen Zweig der Leitung, den Namen dieses iPhones und
    /// die gemerkten Geräte (Buchstabe, Platz).
    struct DrehLeitung {
        let zweig: LeitungsZweig
        let name: String
        let gedaechtnis: [Geraet]
        /// Auftrag E08: nimmt die Vorschau-Stücke an (derselbe wie bei der Seite „Geräte“).
        let vorschauEmpfang: VorschauEmpfang?
    }

    /// Würde ein Dreh jetzt die Kameras mitnehmen (Kern: `DrehSeite.mitKameras`)? Nur eine Prüfung, ändert nichts.
    func drehMitKameras() -> Bool {
        !nurBild && DrehSeite.mitKameras(istRegie: rolle == .regie, gedaechtnis: gedaechtnis())
    }

    /// Die Kennung dieses iPhones in der Kopplung; im Dreh mit Kameras stehen seine Clips unter ihr (Kern: `AufnahmeDienst`).
    var kennung: Kennung { KopplungAblauf.geraeteKennung(speicher: speicher) }

    /// Ein Dreh beginnt: Ist dieses iPhone Regie und kennt es eine Kamera (Kern: `DrehSeite.mitKameras`), ruht die Seite „Geräte“
    /// und die Dreh-Seite bekommt einen Zweig der Leitung. nil = der Dreh läuft mit diesem iPhone allein.
    func drehBeginnen() async -> DrehLeitung? {
        guard drehMitKameras() else { return nil }
        if regie == nil { await starten() }
        guard let r = regie else { return nil }
        let zweig = await r.drehBeginnen()
        regieAnsicht = await r.ansicht()
        return DrehLeitung(zweig: zweig, name: GeraetWerte.modell(), gedaechtnis: gedaechtnis(), vorschauEmpfang: vorschauEmpfang)
    }

    /// Der Dreh ist vorbei (die Dreh-Seite hat ihren Zweig abgegeben): Die Seite „Geräte“ läuft wieder, mit den Geräten, wie der
    /// Dreh sie sich gemerkt hat.
    func drehBeendet(gedaechtnis neu: [Geraet]) async {
        guard let r = regie else { return }
        if !neu.isEmpty { merken(neu) }
        await r.drehBeendet(gedaechtnis: neu)
        regieAnsicht = await r.ansicht()
    }

    // MARK: - Kamera

    /// „Koppeln“ mit dem Code von der Regie.
    func koppeln(code: String) async {
        guard let k = kamera else { return }
        await k.koppeln(code: code)
        kameraAnsicht = await k.ansicht()
    }

    // MARK: - Rolle

    /// Wechselt die Rolle: Die alte Steuerung wird geschlossen, bevor die neue startet (dieselbe Kennung, derselbe Dienst im
    /// Netz). Die Kopplungen bleiben im Schlüsselbund; ein Wechsel zurück findet sie wieder. 5 s lang rückgängig.
    func rolleWechseln(_ neu: GeraeteRolle, mitRueckgaengig: Bool = true) async {
        guard neu != rolle else { return }
        if nurBild {
            rolle = neu
            return
        }
        takt?.cancel()
        takt = nil
        if let r = regie { await r.schliessen() }
        if let k = kamera { await k.schliessen() }
        regie = nil
        kamera = nil
        vorschauEmpfang = nil
        laeuft = false
        regieAnsicht = GeraeteDienst.leereRegie
        kameraAnsicht = GeraeteDienst.leereKamera
        rolle = neu
        speicher.set(neu.rawValue, forKey: GeraeteDienst.rolleSchluessel)
        if mitRueckgaengig {
            rueckgaengig = RueckgaengigEintrag(text: neu == .kamera ? GeraeteSaetze.istKamera : GeraeteSaetze.istRegie)
        }
        await starten()
    }

    /// „Rückgängig“ nach einem Wechsel der Rolle.
    func rolleZurueck() async {
        await rolleWechseln(rolle == .kamera ? .regie : .kamera, mitRueckgaengig: false)
    }

    // MARK: - Gedächtnis der Regie

    private func merken(_ geraete: [Geraet]) {
        guard !nurBild, let daten = try? JSONEncoder().encode(geraete) else { return }
        speicher.set(daten, forKey: GeraeteDienst.gedaechtnisSchluessel)
    }

    /// Auftrag DA14: die Geräte der Regie, wie sie beim letzten Dreh gemerkt wurden (für die Take-Seiten: Kamera-Zeile).
    func gemerkteGeraete() -> [Geraet] { gedaechtnis() }

    private func gedaechtnis() -> [Geraet] {
        guard let daten = speicher.data(forKey: GeraeteDienst.gedaechtnisSchluessel),
              let geraete = try? JSONDecoder().decode([Geraet].self, from: daten) else { return [] }
        return geraete
    }
}
