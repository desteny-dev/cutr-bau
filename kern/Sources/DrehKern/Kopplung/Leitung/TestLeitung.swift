import Foundation

// Die Test-Leitung: zwei (oder mehr) Enden im Speicher, mit demselben Motor wie die echte Leitung.
// Alles läuft ohne Zeit und ohne Zufall in fester Reihenfolge: Jede Anfrage an eine `TestLeitung` arbeitet alle
// Zustellungen ab, bevor sie zurückkehrt. Abriss auf Befehl: `TestFunknetz.abreissen()`; die Kamera findet die Regie mit
// `TestFunknetz.wiederherstellen()` wieder (so wie die echte Kamera-Leitung es selbst tut).
// KopplungSim (Test-Ziel) bleibt, wie es ist; sie stellt Regie- und Kamera-Ablauf nach, nicht die Leitung.
//
// Bild-Weg (Auftrag VK9): `bildSenden` ist ein zweiter Weg neben dem geordneten. Er trägt ein Bild nach dem anderen: Solange
// das vorige Bild nach dem eingestellten Durchsatz (Bytes je Sekunde der Test-Uhr) noch „unterwegs“ ist, ist er nicht frei und
// `bildSenden` liefert `false`. Das Bild kommt nach Durchsatz plus Verspätung an (jede Anfrage an eine Leitung und
// `bilderZustellen()` stellen fällige Bilder zu). Wichtige Nachrichten laufen über den Motor und warten nie hinter einem Bild.

/// Eine Uhr in ms, die der Test vorstellt.
public final class TestLeitungsUhr: @unchecked Sendable {
    private let schloss = NSLock()
    private var ms: Int

    public init(startMs: Int = 1_000_000) { ms = startMs }

    public var jetztMs: Int {
        schloss.lock()
        defer { schloss.unlock() }
        return ms
    }

    public func vor(_ ms: Int) {
        schloss.lock()
        defer { schloss.unlock() }
        self.ms += ms
    }
}

/// Das gemeinsame „Netz“ der Test-Leitungen: leitet Bytes weiter, schneidet sie mit, reißt Verbindungen ab.
public final class TestFunknetz: @unchecked Sendable {
    struct Ende: Hashable, Sendable {
        let leitung: Kennung
        let nr: VerbindungsNr
    }

    private enum Zustellung {
        case kommt(Ende)
        case steht(Ende)
        case daten(Ende, Data)
        case getrennt(Ende)
    }

    private let schloss = NSLock()
    private var leitungen: [Kennung: TestLeitung] = [:]
    private var rohre: [Ende: Ende] = [:]
    private var warteschlange: [Zustellung] = []
    private var pumpt = false
    private var naechsteNr = 1
    private var unterbrochen = false
    private var mitschnitt: [Data] = []
    private var letzte: (ende: Ende, daten: Data)?
    private var verfaelschtSenden = false

    public init() {}

    /// Solange gesetzt, ändert das Netz in jedem Paket das letzte Byte (ein Angreifer, der Pakete verfälscht).
    public var verfaelscht: Bool {
        get { sperren { verfaelschtSenden } }
        set { sperren { verfaelschtSenden = newValue } }
    }

    /// Das zuletzt gesendete Paket noch einmal zustellen (ein Angreifer, der Pakete wiederholt).
    public func letztesWiederholen() {
        sperren {
            if let l = letzte { warteschlange.append(.daten(l.ende, l.daten)) }
        }
        abarbeiten()
    }

    private func sperren<T>(_ arbeit: () -> T) -> T {
        schloss.lock()
        defer { schloss.unlock() }
        return arbeit()
    }

    func anmelden(_ leitung: TestLeitung) {
        sperren { leitungen[leitung.eigeneId] = leitung }
    }

    /// Alle Bytes, die über das Netz gingen (was ein Lauscher im Raum sähe), in der Reihenfolge des Sendens.
    public var mitgeschnitten: [Data] { sperren { mitschnitt } }

    /// Alle Bytes zusammen als ein Block (zum Suchen).
    public var mitgeschnittenGesamt: Data { sperren { mitschnitt.reduce(Data()) { $0 + $1 } } }

    /// Ist das Netz gerade „abgerissen“?
    public var istUnterbrochen: Bool { sperren { unterbrochen } }

    func regien() -> [TestLeitung] {
        sperren { leitungen.values.filter { $0.rolle == .regie && $0.istSichtbar }.sorted { $0.eigeneId < $1.eigeneId } }
    }

    func suchende() -> [TestLeitung] {
        sperren { leitungen.values.filter { $0.rolle == .kamera && $0.sucht }.sorted { $0.eigeneId < $1.eigeneId } }
    }

    func regie(mit id: Kennung) -> TestLeitung? {
        sperren {
            guard !unterbrochen, let l = leitungen[id], l.rolle == .regie, l.istSichtbar else { return nil }
            return l
        }
    }

    /// Eine Verbindung von `kamera` zu `regie` anlegen. Gibt die Nummer auf Seiten der Kamera zurück.
    func verbinden(kamera: TestLeitung, regie: TestLeitung) -> VerbindungsNr {
        sperren {
            let nrK = naechsteNr
            let nrR = naechsteNr + 1
            naechsteNr += 2
            let k = Ende(leitung: kamera.eigeneId, nr: nrK)
            let r = Ende(leitung: regie.eigeneId, nr: nrR)
            rohre[k] = r
            rohre[r] = k
            warteschlange.append(.kommt(r))
            warteschlange.append(.steht(k))
            return nrK
        }
    }

    func senden(von ende: Ende, daten: Data) {
        sperren {
            var gesendet = daten
            if verfaelschtSenden, let letztesByte = gesendet.last {
                gesendet.removeLast()
                gesendet.append(letztesByte ^ 0x01)
            }
            mitschnitt.append(gesendet)
            if let gegenueber = rohre[ende] {
                warteschlange.append(.daten(gegenueber, gesendet))
                letzte = (gegenueber, gesendet)
            }
        }
    }

    func schliessen(_ ende: Ende) {
        sperren {
            if let gegenueber = rohre[ende] {
                rohre.removeValue(forKey: ende)
                rohre.removeValue(forKey: gegenueber)
                warteschlange.append(.getrennt(gegenueber))
            }
        }
    }

    /// Alle Verbindungen reißen; solange der Abriss dauert, ist keine Regie zu finden.
    public func abreissen() {
        sperren {
            unterbrochen = true
            for (ende, _) in rohre { warteschlange.append(.getrennt(ende)) }
            rohre.removeAll()
        }
        abarbeiten()
    }

    /// Das Netz ist wieder da. Jede Kamera-Leitung sucht ihre Regien wieder (die sie vorher hatte).
    public func wiederherstellen() {
        let kameras: [TestLeitung] = sperren {
            unterbrochen = false
            return leitungen.values.filter { $0.rolle == .kamera }.sorted { $0.eigeneId < $1.eigeneId }
        }
        for k in kameras { k.wiederVerbinden() }
        abarbeiten()
    }

    /// Alle Zustellungen der Reihe nach ausführen.
    func abarbeiten() {
        let darfLaufen: Bool = sperren {
            if pumpt { return false }
            pumpt = true
            return true
        }
        guard darfLaufen else { return }
        while true {
            let naechste: Zustellung? = sperren {
                if warteschlange.isEmpty {
                    pumpt = false
                    return nil
                }
                return warteschlange.removeFirst()
            }
            guard let z = naechste else { return }
            switch z {
            case .kommt(let e): leitung(e.leitung)?.motor.verbindungKommt(nr: e.nr)
            case .steht(let e): leitung(e.leitung)?.motor.verbindungSteht(nr: e.nr)
            case .daten(let e, let d): leitung(e.leitung)?.motor.empfangen(nr: e.nr, daten: d)
            case .getrennt(let e): leitung(e.leitung)?.motor.getrennt(nr: e.nr)
            }
        }
    }

    func leitung(_ id: Kennung) -> TestLeitung? { sperren { leitungen[id] } }
}

/// Eine Leitung im Speicher. Siehe Kopf der Datei.
public final class TestLeitung: Leitung, LeitungsTransport, @unchecked Sendable {
    public let eigeneId: Kennung
    public let rolle: LeitungsRolle
    public let meldungen: AsyncStream<LeitungsMeldung>
    let motor: LeitungsMotor
    private let fortsetzung: AsyncStream<LeitungsMeldung>.Continuation
    private let netz: TestFunknetz
    private let schloss = NSLock()
    private var name: String
    private var sichtbar = false
    private var suchend = false
    private var aufgezeichnet: [LeitungsMeldung] = []
    /// Strecken, die diese Kamera nach einem Abriss wieder aufbauen soll (bis `trennen` oder `vergessen`).
    private var gewuenscht: [Gegenstelle: Set<Strecke>] = [:]
    private let uhr: TestLeitungsUhr
    // Bild-Weg (VK9)
    private var bildDurchsatz: Int?
    private var bildVerspaetung = 0
    private var bildUnterbrochen = false
    private var bildWegFehltFlag = false
    private var bildFreiAbMs = 0
    private var bildUnterwegs: [(zuMs: Int, an: Gegenstelle, nachricht: Nachricht)] = []
    private var bildGesendet = 0
    private var bildAbgelehnt = 0
    private var bildEmpfangen: [Nachricht] = []

    public init(netz: TestFunknetz, rolle: LeitungsRolle, id: Kennung, name: String, krypto: any KoppelKrypto,
                bund: any SchluesselBund = SpeicherBund(), uhr: TestLeitungsUhr) {
        let (strom, fortsetzung) = AsyncStream<LeitungsMeldung>.makeStream()
        self.eigeneId = id
        self.rolle = rolle
        self.name = name
        self.netz = netz
        self.uhr = uhr
        self.meldungen = strom
        self.fortsetzung = fortsetzung
        self.motor = LeitungsMotor(eigeneId: id, eigenerName: name, rolle: rolle, krypto: krypto, bund: bund,
                                   jetztMs: { uhr.jetztMs })
        motor.anschliessen(transport: self, melden: { [weak self] meldung in self?.melden(meldung) })
        netz.anmelden(self)
    }

    private func sperren<T>(_ arbeit: () -> T) -> T {
        schloss.lock()
        defer { schloss.unlock() }
        return arbeit()
    }

    var istSichtbar: Bool { sperren { sichtbar } }
    var sucht: Bool { sperren { suchend } }

    private func melden(_ meldung: LeitungsMeldung) {
        sperren { aufgezeichnet.append(meldung) }
        fortsetzung.yield(meldung)
    }

    /// Alle bisherigen Meldungen in der Reihenfolge (für Tests, ohne auf den Strom zu warten).
    public func meldungsProtokoll() -> [LeitungsMeldung] { sperren { aufgezeichnet } }

    /// Der Motor, nur zum Nachsehen in Tests (z. B. Zustand des Tors).
    public var koppelTor: KoppelTor { motor.tor }

    public func istVerbunden(mit gegenstelle: Gegenstelle, strecke: Strecke = .befehle) -> Bool {
        motor.istVerbunden(mit: gegenstelle, strecke: strecke)
    }

    // MARK: Transport

    public func senden(_ daten: Data, ueber nr: VerbindungsNr) {
        netz.senden(von: TestFunknetz.Ende(leitung: eigeneId, nr: nr), daten: daten)
    }

    public func schliessen(_ nr: VerbindungsNr) {
        netz.schliessen(TestFunknetz.Ende(leitung: eigeneId, nr: nr))
    }

    // MARK: Leitung

    public func anzeigen(name: String) async throws {
        guard rolle == .regie else { throw LeitungsFehler.falscheRolle }
        sperren {
            self.name = name
            sichtbar = true
        }
        motor.setzeName(name)
        let ich = Gegenstelle(id: eigeneId, name: name)
        for k in netz.suchende() { k.melden(.gefunden(ich)) }
    }

    public func suchen() async throws {
        guard rolle == .kamera else { throw LeitungsFehler.falscheRolle }
        sperren { suchend = true }
        for r in netz.regien() { melden(.gefunden(Gegenstelle(id: r.eigeneId, name: r.sichtbarerName))) }
    }

    var sichtbarerName: String { sperren { name } }

    public func stoppen() async {
        let waren: (Bool, Bool) = sperren {
            let alt = (sichtbar, suchend)
            sichtbar = false
            suchend = false
            gewuenscht.removeAll()
            return alt
        }
        motor.alleTrennen()
        if waren.0 {
            let ich = Gegenstelle(id: eigeneId, name: sichtbarerName)
            for k in netz.suchende() { k.melden(.verschwunden(ich)) }
        }
        netz.abarbeiten()
    }

    public func neuerCode() async throws -> KoppelCode { try motor.neuerCode() }

    public func koppeln(mit gegenstelle: Gegenstelle, code: String, strecke: Strecke) async throws {
        guard rolle == .kamera else { throw LeitungsFehler.falscheRolle }
        guard KoppelCode.istGueltig(code) else { throw LeitungsFehler.codeUngueltig }
        guard let regie = netz.regie(mit: gegenstelle.id) else { throw LeitungsFehler.nichtGefunden }
        let nr = netz.verbinden(kamera: self, regie: regie)
        try motor.vorhabenKoppeln(nr: nr, mit: gegenstelle, strecke: strecke, code: code)
        sperren { gewuenscht[gegenstelle, default: []].insert(strecke) }
        netz.abarbeiten()
    }

    public func verbinden(mit gegenstelle: Gegenstelle, strecke: Strecke) async throws {
        try verbindenSofort(gegenstelle: gegenstelle, strecke: strecke)
        netz.abarbeiten()
    }

    private func verbindenSofort(gegenstelle: Gegenstelle, strecke: Strecke) throws {
        guard rolle == .kamera else { throw LeitungsFehler.falscheRolle }
        guard motor.kenntSchluessel(fuer: gegenstelle) else { throw LeitungsFehler.keinSchluessel }
        guard let regie = netz.regie(mit: gegenstelle.id) else { throw LeitungsFehler.nichtGefunden }
        let nr = netz.verbinden(kamera: self, regie: regie)
        try motor.vorhabenWiederfinden(nr: nr, mit: gegenstelle, strecke: strecke)
        sperren { gewuenscht[gegenstelle, default: []].insert(strecke) }
    }

    /// Vom Netz aufgerufen, wenn es wieder da ist: alle gewünschten Strecken ohne offene Verbindung neu aufbauen.
    func wiederVerbinden() {
        let ziele: [(Gegenstelle, Strecke)] = sperren {
            var liste: [(Gegenstelle, Strecke)] = []
            for (g, strecken) in gewuenscht {
                for s in strecken.sorted(by: { $0.name < $1.name }) { liste.append((g, s)) }
            }
            return liste
        }
        for (g, s) in ziele where !motor.istVerbunden(mit: g, strecke: s) {
            _ = try? verbindenSofort(gegenstelle: g, strecke: s)
        }
    }

    public func senden(_ nachricht: Nachricht, an gegenstelle: Gegenstelle, strecke: Strecke) async throws {
        bilderZustellen()
        try motor.senden(nachricht, an: gegenstelle, strecke: strecke)
        netz.abarbeiten()
    }

    // MARK: Bild-Weg (VK9)

    /// Stellt den Bild-Weg ein: Durchsatz in Bytes je Sekunde (nil = unbegrenzt) und Verspätung in ms, mit der ein Bild nach dem
    /// Senden ankommt (zusätzlich zur Zeit, die es nach dem Durchsatz braucht).
    public func bildWegEinstellen(durchsatzBytesProSekunde: Int?, verspaetungMs: Int = 0) {
        sperren {
            bildDurchsatz = durchsatzBytesProSekunde.map { max(1, $0) }
            bildVerspaetung = max(0, verspaetungMs)
        }
    }

    /// Solange gesetzt, nimmt der Bild-Weg Bilder an (`bildSenden` liefert `true`), aber sie kommen nie an (der Weg ist
    /// unterbrochen, ohne dass der Sender es merkt).
    public var bildWegUnterbrochen: Bool {
        get { sperren { bildUnterbrochen } }
        set { sperren { bildUnterbrochen = newValue } }
    }

    /// Solange gesetzt, gibt es diesen Bild-Weg nicht: `bildSenden` lehnt jedes Bild ab (wie eine Leitung ohne eigenen Bild-Weg).
    public var bildWegFehlt: Bool {
        get { sperren { bildWegFehltFlag } }
        set { sperren { bildWegFehltFlag = newValue } }
    }

    /// Wie viele Bilder der Bild-Weg genommen hat / abgelehnt hat (zum Nachsehen in Tests).
    public var bilderGenommen: Int { sperren { bildGesendet } }
    public var bilderAbgelehnt: Int { sperren { bildAbgelehnt } }
    /// Die Bilder, die bei diesem Ende angekommen sind, in der Reihenfolge des Eintreffens.
    public var bilderAngekommen: [Nachricht] { sperren { bildEmpfangen } }

    public func bildSenden(_ nachricht: Nachricht, an gegenstelle: Gegenstelle) async -> Bool {
        bilderZustellen()
        guard !bildWegFehlt, motor.istVerbunden(mit: gegenstelle, strecke: .befehle) else {
            sperren { bildAbgelehnt += 1 }
            return false
        }
        let jetzt = uhr.jetztMs
        let genommen: Bool = sperren {
            guard jetzt >= bildFreiAbMs else {
                bildAbgelehnt += 1
                return false
            }
            var dauerMs = 0
            if let d = bildDurchsatz { dauerMs = (nachricht.anhang.count * 1000 + d - 1) / d }
            bildFreiAbMs = jetzt + dauerMs
            bildGesendet += 1
            if !bildUnterbrochen {
                bildUnterwegs.append((zuMs: jetzt + dauerMs + bildVerspaetung, an: gegenstelle, nachricht: nachricht))
            }
            return true
        }
        return genommen
    }

    /// Stellt alle Bilder zu, die nach der Test-Uhr angekommen sind.
    public func bilderZustellen() {
        let jetzt = uhr.jetztMs
        let faellig: [(an: Gegenstelle, nachricht: Nachricht)] = sperren {
            let da = bildUnterwegs.filter { $0.zuMs <= jetzt }
            bildUnterwegs.removeAll { $0.zuMs <= jetzt }
            return da.map { (an: $0.an, nachricht: $0.nachricht) }
        }
        guard !faellig.isEmpty else { return }
        let ich = Gegenstelle(id: eigeneId, name: sichtbarerName)
        for b in faellig {
            guard let ziel = netz.leitung(b.an.id), ziel.motor.istVerbunden(mit: ich, strecke: .befehle) else { continue }
            ziel.bildAngekommen(von: ich, b.nachricht)
        }
    }

    private func bildAngekommen(von absender: Gegenstelle, _ nachricht: Nachricht) {
        sperren { bildEmpfangen.append(nachricht) }
        melden(.nachricht(absender, .bilder, nachricht))
    }

    public func trennen(_ gegenstelle: Gegenstelle, strecke: Strecke) async {
        sperren { _ = gewuenscht[gegenstelle]?.remove(strecke) }
        motor.trennen(gegenstelle, strecke: strecke)
        netz.abarbeiten()
    }

    public func gekoppelte() async -> [Gegenstelle] { motor.gekoppelte() }

    public func vergessen(_ gegenstelle: Gegenstelle) async {
        sperren { _ = gewuenscht.removeValue(forKey: gegenstelle) }
        motor.vergessen(gegenstelle)
        netz.abarbeiten()
    }
}
