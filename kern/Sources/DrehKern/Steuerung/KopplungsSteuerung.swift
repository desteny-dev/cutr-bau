import Foundation

// Auftrag VK3: die Kopplungs-Steuerung der Regie. Sie arbeitet wie die `DrehSteuerung` (VK2) für ein iPhone, aber die
// Befehle Start, Pause, Fortsetzen und Ende gehen zusätzlich über den `RegieAblauf` an alle Kameras. Innen steckt eine
// echte `DrehSteuerung`: Sie führt den Dreh, die eigene Kamera und das Mitlesen; die Regeln des Drehs stehen weiter nur dort.
// Der `RegieAblauf` (FK3B) führt die Geräte, die Befehle an sie und die Ereignisse und Clips, die von ihnen kommen.
//
// Zusammenspiel:
// - Die Dreh-Zeit der Steuerung und die des `RegieAblauf` (`regieNullMs`) ist dieselbe: Beim Start setzt die Steuerung
//   den Nullpunkt der inneren Steuerung auf das Ende des Countdowns (`DrehSteuerung.nullUhrSetzen`).
// - Die eigene Kamera der Regie steuert die innere `DrehSteuerung`. Der `RegieAblauf` meldet `kameraStarten` und
//   `kameraStoppen` auch; die Steuerung ignoriert das, damit die Kamera nicht zweimal angeht. Was die Kamera tut, sieht
//   der `RegieAblauf` über `eigeneKamera(.gestartet(…))`, damit der Clip der Regie eine Dreh-Zeit bekommt.
// - Befehle an die Kameras: Start beim ersten Teil, Fortsetzen nach einer Pause, Pause (auch wenn die eigene Kamera von
//   selbst abbricht), Ende, sobald die Aufnahme der Regie endet (auch nach dem Nachlauf, so enden alle Kameras mit ihr).
//   „Weiter“ und „Nochmal“ sind Sache der Regie (Takes); die Kameras nehmen durch.
// - Zeit: wie bei der `DrehSteuerung` gibt es keine eigene Zeitschleife; wer sie bedient, ruft `tick()` regelmäßig auf.
//
// Live-Bild (Auftrag VK9): Die erste Kamera, die sich meldet, ist gewählt (`RegieAblauf.ersteKameraLive`); `liveWaehlen` wechselt.
// Jedes Bild einer Kamera geht an die `bildSenke` der App (Kamera, JPEG-Bytes, Breite, Höhe); die Regeln, was gezeigt wird und
// wie der Zustand heißt, stehen im `RegieAblauf`. Die Bilder kommen über den Bild-Weg der Leitung, die Befehle laufen davon
// unberührt über den Sendeweg.
//
// Neustart der App mitten im Dreh: `wiederaufnehmen` (stellt `DrehAblauf` und `RegieAblauf` aus dem Protokoll her).
//
// Auftrag E07 (Dreh mit den gekoppelten iPhones der Seite „Geräte“): Die Leitung ist dann ein Zweig der Leitung der
// `GeraeteRegie` (`GeraeteRegie.drehBeginnen`). Beim Start kommen die schon gekoppelten Kameras aus dem Gedächtnis gleich in die
// Liste (`RegieAblauf.bekannteDazu`); am Ende gibt `abgeben` den Zweig zurück, ohne die Leitung zu schließen.

/// Die eigene Kamera der Regie, so verpackt, dass die Steuerung erfährt, wann sie startete und stoppte. Die innere
/// `DrehSteuerung` ruft diese Hülle wie eine Kamera; die Hülle merkt sich nur (`EigeneKameraMerker`).
struct EigeneKameraHuelle: Kamera {
    let kamera: any Kamera
    let uhrMs: @Sendable () -> Int
    let merker: EigeneKameraMerker

    func format() async -> KameraFormat {
        await kamera.format()
    }

    func starten(dateiname: String) async throws {
        try await kamera.starten(dateiname: dateiname)
        // Das erste Bild: die Uhr in dem Augenblick, in dem die Kamera „läuft“ sagt.
        merker.gestartet(erstesBildMs: uhrMs())
    }

    func stoppen() async throws -> KameraClip {
        do {
            let clip = try await kamera.stoppen()
            merker.gestoppt(clip)
            return clip
        } catch {
            merker.gestoppt(nil)
            throw error
        }
    }

    func zustand() async -> KameraZustand {
        await kamera.zustand()
    }

    func abbrueche() async -> AsyncStream<KameraAbbruch> {
        await kamera.abbrueche()
    }
}

/// Was die eigene Kamera getan hat, seit die Steuerung zuletzt nachsah.
enum EigeneKameraVorfall: Hashable, Sendable {
    case gestartet(clipId: Kennung, erstesBildMs: Int)
    /// `clip` ist nil, wenn das Stoppen scheiterte.
    case gestoppt(clipId: Kennung, clip: KameraClip?)
}

final class EigeneKameraMerker: @unchecked Sendable {
    private let schloss = NSLock()
    private var kennungen: KennungQuelle
    private var vorfaelle: [EigeneKameraVorfall] = []
    private var laufend: (clipId: Kennung, erstesBildMs: Int)?

    init(kennungen: KennungQuelle) {
        self.kennungen = kennungen
    }

    func gestartet(erstesBildMs: Int) {
        schloss.lock()
        defer { schloss.unlock() }
        let id = kennungen.neu()
        laufend = (clipId: id, erstesBildMs: erstesBildMs)
        vorfaelle.append(.gestartet(clipId: id, erstesBildMs: erstesBildMs))
    }

    func gestoppt(_ clip: KameraClip?) {
        schloss.lock()
        defer { schloss.unlock() }
        guard let l = laufend else { return }
        laufend = nil
        // Kennt die Kamera ihr erstes Bild genauer (`KameraClip.erstesBildMs`), gilt ihre Angabe.
        if let c = clip, c.erstesBildMs > 0, c.erstesBildMs != l.erstesBildMs {
            vorfaelle.append(.gestartet(clipId: l.clipId, erstesBildMs: c.erstesBildMs))
        }
        vorfaelle.append(.gestoppt(clipId: l.clipId, clip: clip))
    }

    func leeren() -> [EigeneKameraVorfall] {
        schloss.lock()
        defer { schloss.unlock() }
        let heraus = vorfaelle
        vorfaelle = []
        return heraus
    }
}

public actor KopplungsSteuerung {
    /// Nimmt neue Ereignisse entgegen (die der Regie wie die der Kameras), sobald sie entstanden sind.
    public typealias Senke = DrehSteuerung.Senke
    /// Nimmt jeden Clip einer Kamera an, sobald er bei der Regie angekommen ist (die App legt ihn ab).
    public typealias ClipSenke = @Sendable (Clip) async -> Void
    /// Nimmt jedes Bild einer Kamera an (Kennung der Kamera, JPEG-Bytes, Breite, Höhe); die App ersetzt das Bild dieser Kamera.
    public typealias BildSenke = @Sendable (Kennung, Data, Int, Int) async -> Void

    private let leitung: any Leitung
    private let kamera: any Kamera
    private let sendeweg: Sendeweg
    private let uhrMs: @Sendable () -> Int
    private let einstellungen: SteuerungsEinstellungen
    private let name: String
    private let senke: Senke?
    private let clipSenke: ClipSenke?
    private let bildSenke: BildSenke?
    /// Auftrag E08: nimmt die Vorschau-Stücke der Kameras an (lebt über das Dreh-Ende hinaus; die App setzt ihn).
    private var vorschauEmpfang: VorschauEmpfang?
    private let merker: EigeneKameraMerker
    private let inner: DrehSteuerung
    /// Beim Neustart steht `vorbereiten` schon im `RegieAblauf`; die Kameras bekommen es mit ihrem neuen `hallo`.
    private let neuGestartet: Bool
    private let vorbereiten: DrehVorbereiten

    private var regie: RegieAblauf
    private var gegenstellen: [Kennung: Gegenstelle] = [:]
    private var letzterBefehl: Befehl?
    private var countdownEndeMs: Int?
    private var hinweisText: String?
    private var eigeneClips: [Clip] = []
    private var meldungsAufgabe: Task<Void, Never>?
    private var tickLaeuft = false
    private var verarbeitet = 0

    private init(inner: DrehSteuerung, regie: RegieAblauf, leitung: any Leitung, kamera: any Kamera, merker: EigeneKameraMerker,
                 uhrMs: @escaping @Sendable () -> Int, einstellungen: SteuerungsEinstellungen, name: String,
                 vorbereiten: DrehVorbereiten, senke: Senke?, clipSenke: ClipSenke?, bildSenke: BildSenke?,
                 letzterBefehl: Befehl?, neuGestartet: Bool, eigeneClips: [Clip]) {
        self.inner = inner
        self.regie = regie
        self.leitung = leitung
        self.kamera = kamera
        self.sendeweg = Sendeweg(leitung: leitung)
        self.merker = merker
        self.uhrMs = uhrMs
        self.einstellungen = einstellungen
        self.name = name
        self.vorbereiten = vorbereiten
        self.senke = senke
        self.clipSenke = clipSenke
        self.bildSenke = bildSenke
        self.letzterBefehl = letzterBefehl
        self.neuGestartet = neuGestartet
        self.eigeneClips = eigeneClips
    }

    /// Ein neuer Dreh mit der Regie und den Kameras, die sich bei ihr melden.
    /// - Parameters:
    ///   - vorbereiten: `vorbereiten` für die Kameras (`DrehVorbereiten.fuer`); seine `drehId` ist die des Drehs (`dreh.id`).
    ///   - name: Name dieses Geräts als Regie (er steht in der Geräte-Liste).
    ///   - gedaechtnis: Geräte früherer Drehs mit Buchstabe und Platz (`RegieAblauf.gemerkteGeraete`).
    ///   - senke: bekommt die Ereignisse der Regie und die der Kameras.
    ///   - clipSenke: bekommt jeden Clip, den eine Kamera liefert.
    public static func neu(dreh: Dreh, plan: Plan, vorbereiten: DrehVorbereiten, name: String, leitung: any Leitung,
                           kamera: any Kamera, zuhoerer: any Zuhoerer, textModus: DrehTextModus = .ablesen,
                           bisherigeTakes: [Kennung: Int] = [:],
                           einstellungen: SteuerungsEinstellungen = SteuerungsEinstellungen(),
                           uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr,
                           kennungen: KennungQuelle = .zufall, gedaechtnis: [Geraet] = [],
                           senke: Senke? = nil, clipSenke: ClipSenke? = nil, bildSenke: BildSenke? = nil,
                           transkriptSenke: DrehSteuerung.TranskriptSenke? = nil) -> KopplungsSteuerung {
        let merker = EigeneKameraMerker(kennungen: kennungen)
        let huelle = EigeneKameraHuelle(kamera: kamera, uhrMs: uhrMs, merker: merker)
        let eigene = mitBuchstabe(einstellungen, eigeneId: leitung.eigeneId, name: name, gedaechtnis: gedaechtnis)
        let inner = DrehSteuerung.neu(dreh: dreh, plan: plan, geraetId: leitung.eigeneId, kamera: huelle, zuhoerer: zuhoerer,
                                      textModus: textModus, bisherigeTakes: bisherigeTakes, einstellungen: eigene,
                                      uhrMs: uhrMs, senke: senke, transkriptSenke: transkriptSenke)
        var regie = RegieAblauf(eigeneId: leitung.eigeneId, name: name, drehId: vorbereiten.drehId, kennungen: kennungen,
                                gedaechtnis: gedaechtnis)
        regie.ersteKameraLive = true
        return KopplungsSteuerung(inner: inner, regie: regie, leitung: leitung, kamera: kamera, merker: merker, uhrMs: uhrMs,
                                  einstellungen: eigene, name: name, vorbereiten: vorbereiten, senke: senke,
                                  clipSenke: clipSenke, bildSenke: bildSenke, letzterBefehl: nil, neuGestartet: false,
                                  eigeneClips: [])
    }

    /// Die App wurde mitten im Dreh neu gestartet: stellt den Dreh (`DrehSteuerung.wiederaufnehmen`) und die Kopplung
    /// (`RegieAblauf(wiederherstellen:…)`) aus dem Protokoll her. Danach ist der Dreh in der Pause (im Nachlauf oder fertig:
    /// fertig); die Kameras melden sich mit `hallo` neu, bekommen `vorbereiten` und den Befehl zum Stand noch einmal und
    /// nehmen dabei, was sie nicht losgeworden sind, noch einmal mit (jedes Ereignis und jeder Clip kommt nur einmal an).
    /// Die Dreh-Zeit läuft auf der Uhr der Regie weiter (`regieNullMs`): Die Zeit, in der die App aus war, zählt mit,
    /// damit die Dreh-Zeit der Kameras stimmt.
    /// - Parameters:
    ///   - ereignisse: alle Ereignisse des Drehs aus der Datei (die der Regie und die der Kameras).
    ///   - eigeneClips: die Clips der eigenen Kamera, die schon abgelegt sind.
    ///   - empfangeneClips: die Clips der Kameras, die schon abgelegt sind.
    ///   - regieNullMs: Ersatz für den Nullpunkt, falls er in den Ereignissen nicht steht.
    ///   - erstesBild: erste Bilder der eigenen Clips auf der Uhr der Regie.
    /// - Returns: die Steuerung und die Ereignisse, die beim Herstellen entstanden (die der Aufrufer an die Datei hängt;
    ///   die `senke` bekommt sie nicht).
    public static func wiederaufnehmen(dreh: Dreh, plan: Plan, vorbereiten: DrehVorbereiten, name: String, leitung: any Leitung,
                                       ereignisse: [Ereignis], kamera: any Kamera, zuhoerer: any Zuhoerer,
                                       textModus: DrehTextModus = .ablesen, bisherigeTakes: [Kennung: Int] = [:],
                                       einstellungen: SteuerungsEinstellungen = SteuerungsEinstellungen(),
                                       uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr,
                                       kennungen: KennungQuelle = .zufall, gedaechtnis: [Geraet] = [],
                                       eigeneClips: [Clip] = [], empfangeneClips: [Clip] = [], regieNullMs: Int? = nil,
                                       erstesBild: [Kennung: Int] = [:], senke: Senke? = nil, clipSenke: ClipSenke? = nil,
                                       bildSenke: BildSenke? = nil, transkripte: [Transkript] = [], transkriptSenke: DrehSteuerung.TranskriptSenke? = nil)
        async -> (steuerung: KopplungsSteuerung, neueEreignisse: [Ereignis]) {
        let merker = EigeneKameraMerker(kennungen: kennungen)
        let huelle = EigeneKameraHuelle(kamera: kamera, uhrMs: uhrMs, merker: merker)
        let eigene = mitBuchstabe(einstellungen, eigeneId: leitung.eigeneId, name: name, gedaechtnis: gedaechtnis)
        let (inner, neueEreignisse) = DrehSteuerung.wiederaufnehmen(
            dreh: dreh, plan: plan, geraetId: leitung.eigeneId, ereignisse: ereignisse, kamera: huelle, zuhoerer: zuhoerer,
            textModus: textModus, bisherigeTakes: bisherigeTakes, einstellungen: eigene, uhrMs: uhrMs, senke: senke,
            transkripte: transkripte, transkriptSenke: transkriptSenke)
        // Den Stand nach dem Herstellen gibt der Dreh-Ablauf vor (er hat eine offene Aufnahme beendet); die Regel, welcher
        // Befehl zu welchem Stand gehört, steht im `RegieAblauf`.
        let stand = await inner.ablaufStand()
        let befehl = RegieAblauf.befehl(fuer: stand.zustand)
        let jetzt = uhrMs()
        var regie = RegieAblauf(wiederherstellen: ereignisse, eigeneId: leitung.eigeneId, name: name,
                                drehId: vorbereiten.drehId, vorbereiten: vorbereiten, zustandBefehl: befehl,
                                empfangeneClips: empfangeneClips, gedaechtnis: gedaechtnis, regieNullMs: regieNullMs,
                                erstesBild: erstesBild, kennungen: kennungen, jetztMs: jetzt)
        regie.ersteKameraLive = true
        if let null = regie.regieNullMs {
            // Dieselbe Dreh-Zeit wie die der Kameras: vom Nullpunkt auf der Uhr der Regie, nicht vom letzten Ereignis.
            await inner.nullUhrSetzen(null)
        }
        let steuerung = KopplungsSteuerung(inner: inner, regie: regie, leitung: leitung, kamera: kamera, merker: merker,
                                           uhrMs: uhrMs, einstellungen: eigene, name: name, vorbereiten: vorbereiten,
                                           senke: senke, clipSenke: clipSenke, bildSenke: bildSenke,
                                           letzterBefehl: befehl, neuGestartet: true, eigeneClips: eigeneClips)
        return (steuerung, neueEreignisse)
    }

    /// Die Einstellungen mit dem Buchstaben, den die Regie in der Geräte-Liste hat (Auftrag E07: D, wenn das Gedächtnis nichts
    /// anderes sagt): Der Name der Clips der eigenen Kamera trägt ihn, wie die Clips der Kameras ihren.
    static func mitBuchstabe(_ einstellungen: SteuerungsEinstellungen, eigeneId: Kennung, name: String,
                             gedaechtnis: [Geraet]) -> SteuerungsEinstellungen {
        let liste = RegieAblauf(eigeneId: eigeneId, name: name, drehId: eigeneId, kennungen: .zufall, gedaechtnis: gedaechtnis).liste
        var neu = einstellungen
        if let regie = liste.first(where: { $0.id == eigeneId }) { neu.geraet = regie.buchstabe }
        return neu
    }

    // MARK: - Starten

    /// Macht die Regie sichtbar, beginnt den Meldungen der Leitung zuzuhören und öffnet „Bereit“ (die Kameras bekommen
    /// `vorbereiten`). Nach einem Neustart (`wiederaufnehmen`) öffnet sie nichts: Die Kameras holen es sich mit ihrem `hallo`.
    public func starten() async throws {
        guard meldungsAufgabe == nil else { return }
        try await leitung.anzeigen(name: name)
        let strom = leitung.meldungen
        meldungsAufgabe = Task { [weak self] in
            for await meldung in strom {
                guard let steuerung = self else { return }
                await steuerung.behandeln(meldung)
            }
        }
        // Auftrag E07: Die schon gekoppelten Kameras, die das Gedächtnis kennt, stehen gleich in der Liste (nicht erreichbar,
        // bis sie sich melden); ohne das hörte die Regie ihre Nachrichten nicht, und sie erführen nie vom neuen Dreh.
        let gekoppelt = await leitung.gekoppelte()
        for g in gekoppelt where gegenstellen[g.id] == nil { gegenstellen[g.id] = g }
        regie.bekannteDazu(gekoppelt.map(\.id), jetztMs: uhrMs())
        if !neuGestartet {
            await regieEingeben(.bedienung(.bereitOeffnen(vorbereiten)))
        }
    }

    /// Hört auf zuzuhören, macht die Leitung zu (App-Ende).
    public func schliessen() async {
        meldungsAufgabe?.cancel()
        meldungsAufgabe = nil
        await inner.schliessen()
        await leitung.stoppen()
    }

    /// Auftrag E07: Der Dreh ist vorbei, die Leitung bleibt offen (sie gehört der `GeraeteRegie`): hört auf zuzuhören, schließt
    /// die innere Steuerung und hängt den eigenen Zweig ab. Vorher `DrehSeite.beenden` (die Kameras bekommen `ende`).
    public func abgeben() async {
        meldungsAufgabe?.cancel()
        meldungsAufgabe = nil
        await inner.schliessen()
        (leitung as? LeitungsZweig)?.abhaengen()
    }

    // MARK: - Lesen

    /// Alles, was die Dreh-Seite der Regie zeigt: die Dreh-Ansicht, jedes Gerät mit seinem Stand und ein Hinweis-Satz.
    public func ansicht() async -> KopplungsAnsicht {
        let drehen = await inner.ansicht()
        let kameraZustand = await kamera.zustand()
        var eigen = KameraWerte.geraetZustand(kameraZustand)
        eigen.nimmtAuf = drehen.aufnahmeLaeuft
        return KopplungsAnsicht.bauen(drehen: drehen, regie: regie, eigenerZustand: eigen, hinweis: hinweisText)
    }

    /// Die innere Dreh-Steuerung (für Zuordnen, Mitlesen, Text-Modus: alles, was nicht die Kameras betrifft).
    public func steuerung() -> DrehSteuerung { inner }

    /// Alle Ereignisse des Drehs: zuerst die der Regie (Aufnahme, Take …), dann die der Kameras und der Kopplung
    /// (`geraet_da`, `geraet_weg`, `aufnahme_start` der Kameras …); jedes nur einmal.
    public func alleEreignisse() async -> [Ereignis] {
        var gesehen = Set<Kennung>()
        var liste: [Ereignis] = []
        let eigene = await inner.ereignisse()
        let kopplung = regie.protokoll
        for e in eigene + kopplung {
            if gesehen.insert(e.id).inserted { liste.append(e) }
        }
        return liste
    }

    /// Alle Clips: die der eigenen Kamera, dann die der anderen Kameras (mit `start_dreh_ms` nach dem Uhr-Stand von jetzt).
    public func clips() -> [Clip] {
        eigeneClips.map { regie.eigenerClip($0) } + regie.clips
    }

    /// Der Stand des `RegieAblauf` zum Nachsehen (Geräte, Uhren, Protokoll).
    public func regieStand() -> RegieAblauf { regie }

    /// Auftrag E08: Wer die Vorschau-Stücke der Kameras annimmt. Die App setzt denselben Empfang hier und auf der Seite „Geräte“
    /// (`GeraeteRegie.vorschauEmpfangSetzen`), damit eine Vorschau, die nach „Dreh beenden“ noch läuft, nicht verloren geht.
    public func vorschauEmpfangSetzen(_ empfang: VorschauEmpfang?) { vorschauEmpfang = empfang }

    /// Auftrag E07: Nach „Dreh beenden“ haben alle Kameras `ende` quittiert (`RegieAblauf.alleBeendet`). Erst dann gibt die Seite
    /// die Leitung ab (`abgeben`); bis dahin tickt sie weiter, damit `ende` auch eine Kamera erreicht, die gerade weg war.
    public func alleBeendet() -> Bool { regie.alleBeendet }

    /// „Bereit“: reicht alles für diesen Dreh (Geräte da, Speicher, Akku)? Der Zustand der eigenen Kamera kommt dazu.
    public func bereit(geplanteDauerMs: Int, videoArt: VideoArt) async -> BereitUrteil {
        var zustaende = regie.zustaende
        let kameraZustand = await kamera.zustand()
        var eigen = KameraWerte.geraetZustand(kameraZustand)
        eigen.nimmtAuf = false
        zustaende[regie.eigeneId] = ZustandMitAlter(zustand: eigen, alterMs: 0)
        return Bereit.pruefen(geraete: regie.geraete, zustaende: zustaende, geplanteDauerMs: geplanteDauerMs,
                              videoArt: videoArt)
    }

    /// Wie viele Meldungen der Leitung schon bearbeitet sind (für Tests, die auf Ruhe warten).
    func verarbeiteteMeldungen() -> Int { verarbeitet }

    /// Nichts mehr zu senden (für Tests, die auf Ruhe warten).
    func sendetNichts() async -> Bool { await sendeweg.ruhig() }

    // MARK: - Bedienen: Live-Bild

    /// Welche Kamera Live-Bild liefert (nil: keine). Die bisherige bekommt `live_aus` und sendet nur noch ein Standbild je Sekunde,
    /// dann bekommt die neue `live_an`; höchstens eine hat Live-Bild.
    public func liveWaehlen(_ geraet: Kennung?) async {
        await regieEingeben(.bedienung(.liveWaehlen(geraet)))
    }

    /// Bild-Zustand einer Kamera: live · verzögert · steht · kein Bild, mit Satz.
    public func bildStand(_ geraet: Kennung) -> LiveBildStand? {
        regie.bildStand(geraet)
    }

    /// Zähler des Live-Bilds der gewählten Kamera (Bilder je Sekunde, Alter, Bytes).
    public func liveZaehler() -> LiveBildZaehler { regie.liveZaehler }

    // MARK: - Bedienen: Geräte

    /// „Bereit“: dem Gerät einen anderen Buchstaben geben (hat ihn ein anderes, tauschen beide). Nur vor dem Start.
    public func buchstabeSetzen(_ geraet: Kennung, _ buchstabe: KameraBuchstabe) async {
        await regieEingeben(.bedienung(.buchstabeSetzen(geraet, buchstabe)))
    }

    /// „Bereit“: dem Gerät ein anderes Platz-Wort geben. Nur vor dem Start.
    public func platzSetzen(_ geraet: Kennung, _ platz: String) async {
        await regieEingeben(.bedienung(.platzSetzen(geraet, platz)))
    }

    // MARK: - Bedienen: Dreh

    /// Teil starten. Aus „bereit“ beginnt der Dreh: Die Kameras starten sofort, die Regie nach dem Countdown (ihre
    /// Dreh-Zeit 0). Aus der Pause geht der Dreh weiter: Alle Kameras bekommen `fortsetzen`.
    @discardableResult
    public func teilStarten() async throws -> [Ereignis] {
        let stand = await inner.ablaufStand()
        let jetzt = uhrMs()
        let countdown = max(0, einstellungen.countdownMs)
        let ersterStart = stand.zustand == .bereit && regie.regieNullMs == nil
        if ersterStart {
            // Der Nullpunkt der Dreh-Zeit liegt schon fest: Ende des Countdowns auf der Uhr der Regie.
            await inner.nullUhrSetzen(jetzt + countdown)
        }
        let neu = try await inner.teilStarten()
        hinweisText = nil
        // Nach einem abgebrochenen Countdown ist der Dreh noch „bereit“, die Kameras haben aber `start` schon bekommen (und
        // `pause` danach): Sie machen mit `fortsetzen` weiter, der Nullpunkt bleibt (Auftrag E07).
        if ersterStart {
            await regieEingeben(.bedienung(.drehenStarten(countdownMs: countdown)), jetztMs: jetzt)
            letzterBefehl = .start
        } else {
            await regieEingeben(.bedienung(.fortsetzen), jetztMs: jetzt)
            letzterBefehl = .fortsetzen
        }
        countdownEndeMs = countdown > 0 ? jetzt + countdown : nil
        await danach()
        return neu
    }

    /// Countdown abbrechen (Auftrag E07): Die Regie bleibt, wo sie war; die Kameras, die mit dem Befehl schon losliefen,
    /// bekommen `pause`.
    public func countdownAbbrechen() async {
        await inner.countdownAbbrechen()
        countdownEndeMs = nil
        if letzterBefehl == .start || letzterBefehl == .fortsetzen {
            await regieEingeben(.bedienung(.pause))
            letzterBefehl = .pause
        }
    }

    @discardableResult
    public func nochmal() async throws -> [Ereignis] {
        let neu = try await inner.nochmal()
        await danach()
        return neu
    }

    @discardableResult
    public func weiter() async throws -> [Ereignis] {
        let neu = try await inner.weiter()
        await danach()
        return neu
    }

    @discardableResult
    public func vonVorn() async throws -> [Ereignis] {
        let neu = try await inner.vonVorn()
        await danach()
        return neu
    }

    @discardableResult
    public func merken() async throws -> [Ereignis] {
        let neu = try await inner.merken()
        await danach()
        return neu
    }

    @discardableResult
    public func rueckgaengig() async throws -> [Ereignis] {
        let neu = try await inner.rueckgaengig()
        await danach()
        return neu
    }

    /// Pause: Auch die Kameras halten an.
    @discardableResult
    public func pause() async throws -> [Ereignis] {
        let neu = try await inner.pause()
        await danach()
        return neu
    }

    /// „Fertig“: Die Aufnahme der Regie endet (im Nachlauf sofort); mit ihr enden alle Kameras (`ende`).
    @discardableResult
    public func fertig() async throws -> [Ereignis] {
        let neu = try await inner.fertig()
        await danach()
        return neu
    }

    /// Wird regelmäßig gerufen (alle 250 ms): beendet den Countdown und den Nachlauf der Regie, gibt der Kopplung die Zeit
    /// (Wiederholungen, 5 s Stille = „nicht erreichbar“) und schickt neue Befehle an die Kameras. Gibt die neuen Ereignisse
    /// der Regie zurück.
    @discardableResult
    public func tick() async -> [Ereignis] {
        guard !tickLaeuft else { return [] }
        tickLaeuft = true
        defer { tickLaeuft = false }
        let neu = await inner.tick()
        await nachInnen()
        await regieEingeben(.zeit)
        await abgleichen()
        return neu
    }

    // MARK: - Innen

    /// Nach jeder Bedienung der inneren Steuerung: Was die eigene Kamera tat, geht an den `RegieAblauf`; der Stand des Drehs
    /// geht als Befehl an die Kameras. Eine Bedienung, die die innere Steuerung ablehnt (Fehler), ändert nichts und kommt
    /// nicht hierher.
    private func danach() async {
        await nachInnen()
        await abgleichen()
    }

    /// Meldet dem `RegieAblauf`, was die eigene Kamera getan hat, und legt den fertigen Clip der Regie an.
    private func nachInnen() async {
        for vorfall in merker.leeren() {
            switch vorfall {
            case .gestartet(let clipId, let erstesBildMs):
                await regieEingeben(.eigeneKamera(.gestartet(clipId: clipId, erstesBildMs: erstesBildMs)))
            case .gestoppt(let clipId, let kameraClip):
                await regieEingeben(.eigeneKamera(.gestoppt))
                guard let k = kameraClip else { continue }
                let clip = Clip(id: clipId, drehId: regie.drehId, geraetId: regie.eigeneId, aufnahme: k)
                let fertig = regie.eigenerClip(clip)
                eigeneClips.append(fertig)
                await clipSenke?(fertig)
            }
        }
    }

    /// Bringt die Kameras auf den Stand des Drehs: Pause, wenn der Dreh in der Pause ist, Ende, wenn die Aufnahme der Regie
    /// zu Ende ist. Während der Countdown läuft, ändert sich nichts (die Kameras haben `start` oder `fortsetzen` schon).
    private func abgleichen() async {
        if let ende = countdownEndeMs {
            if uhrMs() < ende { return }
            countdownEndeMs = nil
        }
        let stand = await inner.ablaufStand()
        switch stand.zustand {
        case .bereit, .laeuft:
            break
        case .pause:
            if letzterBefehl != .pause {
                await regieEingeben(.bedienung(.pause))
                letzterBefehl = .pause
            }
        case .fertig:
            if !stand.aufnahmeOffen, letzterBefehl != .ende {
                await regieEingeben(.bedienung(.ende))
                letzterBefehl = .ende
            }
        }
    }

    private func behandeln(_ meldung: LeitungsMeldung) async {
        switch meldung {
        case .verbunden(let g, _, _, _):
            gegenstellen[g.id] = g
            await regieEingeben(.zeit)
        case .nachricht(let g, _, let n):
            gegenstellen[g.id] = g
            await regieEingeben(.nachricht(n))
        case .abriss(let g, _, _):
            // Der `RegieAblauf` merkt es an der Stille (5 s, dann „nicht erreichbar“); die Strecke baut die Kamera wieder auf.
            gegenstellen[g.id] = g
        case .gefunden, .verschwunden, .gekoppelt, .koppelnAbgelehnt, .regieGesperrt, .vergessen, .fehler:
            break
        }
        verarbeitet += 1
    }

    private func regieEingeben(_ eingabe: RegieEingabe, jetztMs: Int? = nil) async {
        let aufgaben = regie.verarbeiten(eingabe, jetztMs: jetztMs ?? uhrMs())
        await ausfuehren(aufgaben)
    }

    private func gegenstelle(_ id: Kennung) -> Gegenstelle {
        gegenstellen[id] ?? Gegenstelle(id: id, name: "")
    }

    private func ausfuehren(_ aufgaben: [RegieAufgabe]) async {
        for aufgabe in aufgaben {
            switch aufgabe {
            case .senden(let an, let nachricht):
                await sendeweg.senden(nachricht, an: gegenstelle(an))
            case .trennen(let id):
                await leitung.trennen(gegenstelle(id), strecke: .befehle)
            case .kameraStarten, .kameraStoppen:
                // Die eigene Kamera steuert die innere `DrehSteuerung`.
                break
            case .protokoll(let ereignis):
                await senke?([ereignis])
            case .clipSpeichern(let clip):
                await clipSenke?(clip)
                await vorschauEmpfang?.clip(clip)
            case .hinweis(let satz):
                hinweisText = satz
            case .bildZeigen(let geraet, let daten, let breite, let hoehe):
                await bildSenke?(geraet, daten, breite, hoehe)
            case .vorschauSpeichern(let geraet, let stueck, let daten):
                await vorschauEmpfang?.stueck(geraet: geraet, stueck, daten: daten)
            case .piep:
                // Die Ton-Marke ist nicht Teil dieses Auftrags (VK3).
                break
            }
        }
    }
}
