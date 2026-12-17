import Foundation
import Network
import DrehKern

/// Auf welchem Funkweg die Leitung läuft (Auftrag VG2). Die Wahl steht auf der Probe-Seite „Kopplung“.
enum Funkweg: String, CaseIterable, Sendable {
    /// A: direkt von iPhone zu iPhone (Wi-Fi peer-to-peer über Bonjour, auch ohne gemeinsames WLAN). Standard.
    case direkt = "A"
    /// B: beide im selben WLAN oder im Hotspot eines der beiden (nur die Netz-Schnittstellen, kein Peer-to-Peer).
    case gleichesNetz = "B"

    var titel: String {
        switch self {
        case .direkt: return "A direkt"
        case .gleichesNetz: return "B WLAN / Hotspot"
        }
    }

    /// So steht der Weg in `messung.json` (Feld `funkweg`).
    var messungsWort: String {
        switch self {
        case .direkt: return "direkt"
        case .gleichesNetz: return "gleiches_netz"
        }
    }
}

/// Die echte Leitung zwischen zwei iPhones (Auftrag VG2): Network-Framework, Bonjour, TCP.
/// Die Regie wird mit ihrem Dienst-Namen angezeigt, die Kamera findet sie. Koppeln, Schlüssel und Verschlüsselung
/// macht der `LeitungsMotor` im Kern; diese Datei bewegt nur Bytes und hält die Verbindungen.
///
/// Sprechende Namen: Dienst `_cutr-regie._tcp`, TXT-Felder `id` (Kennung der Regie) und `name`.
/// Funkweg A schaltet `includePeerToPeer` ein, B nicht. Mobilfunk ist immer ausgeschlossen.
/// Nach einem Abriss klopft die Kamera etwa jede Sekunde wieder an, bis es klappt, `trennen`, `vergessen` oder `stoppen` kommt;
/// das Wiederfinden braucht keinen Code.
final class NetzLeitung: Leitung, LeitungsTransport, @unchecked Sendable {
    static let dienstTyp = "_cutr-regie._tcp"
    /// So lange darf ein Verbindungsversuch dauern, bis er als gescheitert zählt.
    static let aufbauGrenzeS = 8.0
    /// So oft versucht die Kamera nach einem Abriss wieder anzuklopfen.
    static let wiederholenNs: UInt64 = 1_000_000_000
    /// Mehr gleichzeitige Verbindungen nimmt die Regie nicht an.
    static let verbindungenMax = 16

    let eigeneId: Kennung
    let rolle: LeitungsRolle
    let funkweg: Funkweg
    let meldungen: AsyncStream<LeitungsMeldung>

    private let motor: LeitungsMotor
    private let fortsetzung: AsyncStream<LeitungsMeldung>.Continuation
    private let warteschlange = DispatchQueue(label: "app.cutr.leitung")
    private let schloss = NSLock()
    private let mitBonjour: Bool

    struct Eintrag {
        var griff: Griff<NWConnection>
        var ausgehend: Bool
        var bereit = false
        var wunsch: Wunsch?
    }

    struct Wunsch: Hashable {
        var id: Kennung
        var strecke: Strecke
    }

    private var eigenerName: String
    private var listener: NWListener?
    private var browser: NWBrowser?
    private var verbindungen: [VerbindungsNr: Eintrag] = [:]
    private var naechsteNr = 0
    private var adressen: [Kennung: NWEndpoint] = [:]
    private var gewuenscht: [Kennung: Set<Strecke>] = [:]
    private var wiederholer: Task<Void, Never>?

    /// - Parameter mitBonjour: aus nur in Tests (Schleife des Geräts, ohne Dienst-Suche).
    init(rolle: LeitungsRolle, eigeneId: Kennung, name: String, funkweg: Funkweg = .direkt,
         krypto: any KoppelKrypto = CryptoKitKrypto(), bund: any SchluesselBund = KeychainBund(),
         jetztMs: @escaping @Sendable () -> Int = GeraetWerte.uhrMs, mitBonjour: Bool = true) {
        let (strom, kanal) = AsyncStream<LeitungsMeldung>.makeStream()
        self.eigeneId = eigeneId
        self.rolle = rolle
        self.funkweg = funkweg
        self.eigenerName = name
        self.mitBonjour = mitBonjour
        self.meldungen = strom
        self.fortsetzung = kanal
        self.motor = LeitungsMotor(eigeneId: eigeneId, eigenerName: name, rolle: rolle, krypto: krypto, bund: bund, jetztMs: jetztMs)
        motor.anschliessen(transport: self, melden: { [weak self] meldung in self?.melden(meldung) })
    }

    deinit {
        fortsetzung.finish()
    }

    private func sperren<T>(_ arbeit: () -> T) -> T {
        schloss.lock()
        defer { schloss.unlock() }
        return arbeit()
    }

    // MARK: Auskunft (für Seite und Tests)

    /// Der Port, auf dem die Regie wartet (erst nach `anzeigen`).
    var port: UInt16? { sperren { listener?.port?.rawValue } }

    /// Das Koppel-Tor der Regie (Zustand und Zähler für die Seite und die Tests).
    var koppelTor: KoppelTor { motor.tor }

    func istVerbunden(mit gegenstelle: Gegenstelle, strecke: Strecke = .befehle) -> Bool {
        motor.istVerbunden(mit: gegenstelle, strecke: strecke)
    }

    /// Nur für Tests und die Schleife des Geräts: eine Regie unter dieser Adresse bekannt machen (ersetzt die Bonjour-Suche).
    func adresseMerken(_ gegenstelle: Gegenstelle, host: String, port: UInt16) {
        guard let nummer = NWEndpoint.Port(rawValue: port) else { return }
        sperren { adressen[gegenstelle.id] = .hostPort(host: NWEndpoint.Host(host), port: nummer) }
        melden(.gefunden(gegenstelle))
    }

    // MARK: Meldungen

    private func melden(_ meldung: LeitungsMeldung) {
        switch meldung {
        case .fehler(let gegen, let text):
            // Ein gescheiterter Wiederhol-Versuch ist kein Ereignis: Die Kamera klopft ohnehin gleich wieder an.
            if text == LeitungsMotor.textAufbauAbgebrochen, rolle == .kamera, let gegen,
               sperren({ gewuenscht[gegen.id] != nil }) {
                return
            }
        case .koppelnAbgelehnt(let gegen, _):
            // Die Regie will nicht (falscher Code, vergessen, gesperrt …): nicht weiter anklopfen.
            if let gegen { sperren { _ = gewuenscht.removeValue(forKey: gegen.id) } }
        default:
            break
        }
        fortsetzung.yield(meldung)
    }

    // MARK: Parameter

    private func parameter() -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true
        // Ein stilles Wegbrechen (Funk weg, Gerät weg) fällt nach etwa 5 s auf.
        tcp.keepaliveIdle = 2
        tcp.keepaliveInterval = 1
        tcp.keepaliveCount = 3
        let parameter = NWParameters(tls: nil, tcp: tcp)
        parameter.includePeerToPeer = (funkweg == .direkt)
        parameter.prohibitedInterfaceTypes = [.cellular]
        return parameter
    }

    // MARK: Transport für den Motor

    func senden(_ daten: Data, ueber nr: VerbindungsNr) {
        guard let griff = sperren({ verbindungen[nr]?.griff }) else { return }
        griff.wert.send(content: daten, completion: .contentProcessed { _ in })
    }

    /// Schließt die Verbindung, nachdem alles Geschickte hinausgegangen ist (sonst ginge eine letzte Ablehnung verloren).
    func schliessen(_ nr: VerbindungsNr) {
        guard let eintrag = sperren({ verbindungen.removeValue(forKey: nr) }) else { return }
        let griff = eintrag.griff
        griff.wert.send(content: nil, contentContext: .finalMessage, isComplete: true,
                        completion: .contentProcessed { _ in griff.wert.cancel() })
        warteschlange.asyncAfter(deadline: .now() + 2) { griff.wert.cancel() }
    }

    // MARK: Leitung: Regie

    func anzeigen(name: String) async throws {
        guard rolle == .regie else { throw LeitungsFehler.falscheRolle }
        motor.setzeName(name)
        let schonDa: Bool = sperren {
            eigenerName = name
            return listener != nil
        }
        if schonDa { return }
        let neu: NWListener
        do {
            neu = try NWListener(using: parameter())
        } catch {
            throw LeitungsFehler.nichtBereit
        }
        if mitBonjour {
            let txt = NWTXTRecord(["id": eigeneId.text, "name": String(name.prefix(60))])
            neu.service = NWListener.Service(name: eigeneId.text, type: Self.dienstTyp, domain: nil, txtRecord: txt)
        }
        neu.newConnectionHandler = { [weak self] verbindung in self?.eingegangen(verbindung) }
        try await bereitWarten(neu)
        sperren { listener = neu }
    }

    /// Wartet, bis der Listener läuft (oder scheitert, oder 10 s vergehen: etwa wenn „Lokales Netz“ nicht erlaubt ist).
    private func bereitWarten(_ neu: NWListener) async throws {
        let griff = Griff(neu)
        try await withCheckedThrowingContinuation { (weiter: CheckedContinuation<Void, any Error>) in
            let einmal = Einmal()
            neu.stateUpdateHandler = { [weak self] zustand in
                switch zustand {
                case .ready:
                    if einmal.erster() { weiter.resume() }
                case .failed(let fehler):
                    if einmal.erster() { weiter.resume(throwing: LeitungsFehler.nichtBereit) }
                    self?.melden(.fehler(nil, "Die Regie ließ sich nicht anzeigen (\(fehler))"))
                case .cancelled:
                    if einmal.erster() { weiter.resume(throwing: LeitungsFehler.nichtBereit) }
                default:
                    break
                }
            }
            warteschlange.asyncAfter(deadline: .now() + 10) {
                if einmal.erster() {
                    griff.wert.cancel()
                    weiter.resume(throwing: LeitungsFehler.nichtBereit)
                }
            }
            neu.start(queue: warteschlange)
        }
    }

    private func eingegangen(_ verbindung: NWConnection) {
        let zuviele: Bool = sperren { verbindungen.count >= Self.verbindungenMax }
        if zuviele {
            verbindung.cancel()
            return
        }
        let nr = naechsteNummer()
        let griff = Griff(verbindung)
        sperren { verbindungen[nr] = Eintrag(griff: griff, ausgehend: false) }
        motor.verbindungKommt(nr: nr)
        verbindung.stateUpdateHandler = { [weak self] zustand in
            switch zustand {
            case .ready: self?.steht(nr, griff)
            case .failed, .cancelled: self?.verloren(nr)
            default: break
            }
        }
        verbindung.start(queue: warteschlange)
    }

    func neuerCode() async throws -> KoppelCode { try motor.neuerCode() }

    // MARK: Leitung: Kamera

    func suchen() async throws {
        guard rolle == .kamera else { throw LeitungsFehler.falscheRolle }
        if sperren({ browser != nil }) { return }
        guard mitBonjour else { return }
        let neu = NWBrowser(for: .bonjourWithTXTRecord(type: Self.dienstTyp, domain: nil), using: parameter())
        neu.browseResultsChangedHandler = { [weak self] _, aenderungen in
            for aenderung in aenderungen {
                switch aenderung {
                case .added(let ergebnis): self?.gesehen(ergebnis)
                case .changed(old: _, new: let ergebnis, flags: _): self?.gesehen(ergebnis)
                case .removed(let ergebnis): self?.weg(ergebnis)
                default: break
                }
            }
        }
        neu.stateUpdateHandler = { [weak self] zustand in
            switch zustand {
            case .failed(let fehler): self?.melden(.fehler(nil, "Die Suche ist ausgefallen (\(fehler))"))
            case .waiting(let fehler): self?.melden(.fehler(nil, "Die Suche wartet (\(fehler)). Ist „Lokales Netz“ für Cutr erlaubt?"))
            default: break
            }
        }
        sperren { browser = neu }
        neu.start(queue: warteschlange)
    }

    private func gegenstelle(aus ergebnis: NWBrowser.Result) -> Gegenstelle? {
        guard case .bonjour(let txt) = ergebnis.metadata,
              let idText = txt["id"], let id = Kennung(text: idText) else { return nil }
        return Gegenstelle(id: id, name: txt["name"] ?? "Regie")
    }

    private func gesehen(_ ergebnis: NWBrowser.Result) {
        guard let g = gegenstelle(aus: ergebnis) else { return }
        sperren { adressen[g.id] = ergebnis.endpoint }
        melden(.gefunden(g))
    }

    private func weg(_ ergebnis: NWBrowser.Result) {
        guard let g = gegenstelle(aus: ergebnis) else { return }
        sperren { _ = adressen.removeValue(forKey: g.id) }
        melden(.verschwunden(g))
    }

    func koppeln(mit gegenstelle: Gegenstelle, code: String, strecke: Strecke) async throws {
        guard rolle == .kamera else { throw LeitungsFehler.falscheRolle }
        guard KoppelCode.istGueltig(code) else { throw LeitungsFehler.codeUngueltig }
        guard let ziel = sperren({ adressen[gegenstelle.id] }) else { throw LeitungsFehler.nichtGefunden }
        let nr = naechsteNummer()
        try motor.vorhabenKoppeln(nr: nr, mit: gegenstelle, strecke: strecke, code: code)
        sperren { _ = gewuenscht[gegenstelle.id, default: []].insert(strecke) }
        anklopfen(nr: nr, ziel: ziel, wunsch: Wunsch(id: gegenstelle.id, strecke: strecke))
        wiederholenStarten()
    }

    func verbinden(mit gegenstelle: Gegenstelle, strecke: Strecke) async throws {
        try wiederfinden(gegenstelle, strecke: strecke)
        wiederholenStarten()
    }

    /// Ein Versuch, ein bekanntes Gerät wiederzufinden. Wirft, wenn es nicht geht (kein Schlüssel, nicht in Sicht).
    private func wiederfinden(_ gegenstelle: Gegenstelle, strecke: Strecke) throws {
        guard rolle == .kamera else { throw LeitungsFehler.falscheRolle }
        guard motor.kenntSchluessel(fuer: gegenstelle) else { throw LeitungsFehler.keinSchluessel }
        guard let ziel = sperren({ adressen[gegenstelle.id] }) else { throw LeitungsFehler.nichtGefunden }
        let nr = naechsteNummer()
        try motor.vorhabenWiederfinden(nr: nr, mit: gegenstelle, strecke: strecke)
        sperren { _ = gewuenscht[gegenstelle.id, default: []].insert(strecke) }
        anklopfen(nr: nr, ziel: ziel, wunsch: Wunsch(id: gegenstelle.id, strecke: strecke))
    }

    private func anklopfen(nr: VerbindungsNr, ziel: NWEndpoint, wunsch: Wunsch) {
        let verbindung = NWConnection(to: ziel, using: parameter())
        let griff = Griff(verbindung)
        sperren { verbindungen[nr] = Eintrag(griff: griff, ausgehend: true, wunsch: wunsch) }
        verbindung.stateUpdateHandler = { [weak self] zustand in
            switch zustand {
            case .ready: self?.steht(nr, griff)
            case .failed, .waiting, .cancelled: self?.verloren(nr)
            default: break
            }
        }
        verbindung.start(queue: warteschlange)
        warteschlange.asyncAfter(deadline: .now() + Self.aufbauGrenzeS) { [weak self] in self?.pruefeAufbau(nr) }
    }

    private func steht(_ nr: VerbindungsNr, _ griff: Griff<NWConnection>) {
        // Erstes „bereit“ einer Verbindung: wahr/falsch = ausgehend (Kamera) oder eingehend (Regie); nil = schon bereit oder weg.
        let ausgehend: Bool? = sperren {
            guard var eintrag = verbindungen[nr], !eintrag.bereit else { return nil }
            eintrag.bereit = true
            verbindungen[nr] = eintrag
            return eintrag.ausgehend
        }
        guard let ausgehend else { return }
        if ausgehend { motor.verbindungSteht(nr: nr) }
        lesen(nr, griff)
    }

    private func pruefeAufbau(_ nr: VerbindungsNr) {
        let haengt: Bool = sperren {
            guard let eintrag = verbindungen[nr] else { return false }
            return !eintrag.bereit
        }
        if haengt { verloren(nr) }
    }

    /// Die Kamera klopft nach einem Abriss oder einem gescheiterten Versuch etwa jede Sekunde wieder an.
    private func wiederholenStarten() {
        sperren {
            guard wiederholer == nil else { return }
            wiederholer = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: NetzLeitung.wiederholenNs)
                    guard let selbst = self, !Task.isCancelled else { return }
                    selbst.wiederholenEinmal()
                }
            }
        }
    }

    private func wiederholenEinmal() {
        let ziele: [Wunsch] = sperren {
            var liste: [Wunsch] = []
            for (id, strecken) in gewuenscht {
                for strecke in strecken.sorted(by: { $0.name < $1.name }) {
                    let laeuft = verbindungen.values.contains { $0.wunsch == Wunsch(id: id, strecke: strecke) }
                    if !laeuft { liste.append(Wunsch(id: id, strecke: strecke)) }
                }
            }
            return liste
        }
        for ziel in ziele {
            let name = motor.gekoppelte().first { $0.id == ziel.id }?.name ?? ""
            let gegen = Gegenstelle(id: ziel.id, name: name)
            if motor.istVerbunden(mit: gegen, strecke: ziel.strecke) { continue }
            _ = try? wiederfinden(gegen, strecke: ziel.strecke)
        }
    }

    // MARK: Empfangen und Verlieren

    private func lesen(_ nr: VerbindungsNr, _ griff: Griff<NWConnection>) {
        griff.wert.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] daten, _, abgeschlossen, fehler in
            guard let selbst = self else { return }
            if let daten, !daten.isEmpty, selbst.sperren({ selbst.verbindungen[nr] != nil }) {
                selbst.motor.empfangen(nr: nr, daten: daten)
            }
            if fehler != nil || abgeschlossen {
                selbst.verloren(nr)
            } else {
                selbst.lesen(nr, griff)
            }
        }
    }

    /// Das Netz hat die Verbindung verloren (oder sie kam nie zustande). Hat die Leitung sie selbst geschlossen,
    /// steht sie nicht mehr in der Tabelle und nichts geschieht.
    private func verloren(_ nr: VerbindungsNr) {
        guard let eintrag = sperren({ verbindungen.removeValue(forKey: nr) }) else { return }
        eintrag.griff.wert.cancel()
        motor.getrennt(nr: nr)
    }

    private func naechsteNummer() -> VerbindungsNr {
        sperren {
            naechsteNr += 1
            return naechsteNr
        }
    }

    // MARK: Leitung: beide

    func senden(_ nachricht: Nachricht, an gegenstelle: Gegenstelle, strecke: Strecke) async throws {
        try motor.senden(nachricht, an: gegenstelle, strecke: strecke)
    }

    func trennen(_ gegenstelle: Gegenstelle, strecke: Strecke) async {
        sperren { _ = gewuenscht[gegenstelle.id]?.remove(strecke) }
        motor.trennen(gegenstelle, strecke: strecke)
    }

    func gekoppelte() async -> [Gegenstelle] { motor.gekoppelte() }

    func vergessen(_ gegenstelle: Gegenstelle) async {
        sperren { _ = gewuenscht.removeValue(forKey: gegenstelle.id) }
        motor.vergessen(gegenstelle)
    }

    func stoppen() async {
        let teile: (NWListener?, NWBrowser?, Task<Void, Never>?) = sperren {
            let alt = (listener, browser, wiederholer)
            listener = nil
            browser = nil
            wiederholer = nil
            gewuenscht.removeAll()
            return alt
        }
        teile.2?.cancel()
        motor.alleTrennen()
        teile.0?.cancel()
        teile.1?.cancel()
    }
}

/// Hält ein Netz-Objekt, damit es in Closures von Network-Rückrufen mitgegeben werden darf.
/// Die Objekte werden nur auf der Warteschlange der Leitung benutzt.
final class Griff<Wert>: @unchecked Sendable {
    let wert: Wert

    init(_ wert: Wert) {
        self.wert = wert
    }
}

/// „Nur einmal“: der erste Aufruf von `erster()` bekommt wahr, alle weiteren falsch (für Fortsetzungen, die nur einmal laufen dürfen).
final class Einmal: @unchecked Sendable {
    private let schloss = NSLock()
    private var benutzt = false

    func erster() -> Bool {
        schloss.lock()
        defer { schloss.unlock() }
        if benutzt { return false }
        benutzt = true
        return true
    }
}
