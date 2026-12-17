import Foundation

// Der Leitungs-Motor: Koppeln, Schlüssel, verschlüsselte Strecken. Ohne Netz: Bytes rein, Bytes raus.
// Beide Fassungen der `Leitung` (TestLeitung im Kern, NetzLeitung in der App) stecken auf ihm.
//
// ── Ablauf Koppeln (Kamera K fragt, Regie R antwortet), alle Pakete als Rahmen [4 Byte Länge][1 Byte Art][Felder] ──
//   1 hallo          K → R   Strecke, Kennung K, Name K, öffentlicher Schlüssel K (frisch), Zufallszahl K
//   2 herausforderung R → K  öffentlicher Schlüssel R (frisch), Zufallszahl R, Kennung R, Name R
//   3 beweis         K → R   tagK = HMAC(pk, "K" | T)
//   4 schluessel     R → K   tagR = HMAC(pk, "R" | T), dazu der lange Schlüssel (32 Byte), versiegelt mit einem aus pk abgeleiteten Schlüssel
//   5 abgelehnt      R → K   Grund (gesperrt, abgelaufen, keinCode, falsch, unbekannt, protokoll)
//   Z  = Schlüssel-Austausch(frisch privat, fremd öffentlich)        (nur die beiden Enden kennen Z)
//   pk = HKDF(Z | Code, Salz = ZufallszahlK | ZufallszahlR)          (der Code geht nur hier ein, nie auf die Leitung)
//   T  = alle Felder des Austauschs (Strecke, Kennungen, Schlüssel, Zufallszahlen), eindeutig verpackt
//   K beweist zuerst: R gibt erst nach einem richtigen Beweis etwas Rechenbares preis. Ein Fremder, der als Kamera
//   anklopft, bekommt nichts zum Ausprobieren am eigenen Rechner, nur höchstens 5 Versuche an der Regie.
// ── Wiederfinden (kein Code) ──
//   6 wiederHallo    K → R   Strecke, Kennung K, Zufallszahl K
//   7 wiederAntwort  R → K   Zufallszahl R, Kennung R, Name R, tagR = HMAC(langerSchlüssel, "wR" | T')
//   8 wiederBeweis   K → R   tagK = HMAC(langerSchlüssel, "wK" | T')
// ── Danach (beide Wege) ──
//   Sitzungs-Schlüssel je Richtung = HKDF(langerSchlüssel, Salz = ZufallszahlK | ZufallszahlR, Info = "…|Strecke|Richtung").
//   9 daten          [versiegelter Rahmen]; Zähler je Richtung (nicht übertragen): Verlust, Wiederholung oder
//                    Vertauschung eines Pakets fällt beim Öffnen auf. Die Strecke steckt im Schlüssel: Pakete
//                    einer Strecke sind auf einer anderen unlesbar.

/// Nummer einer Verbindung im Netz (vom Transport vergeben).
public typealias VerbindungsNr = Int

/// Was der Motor vom Netz braucht: Bytes schicken und eine Verbindung beenden (nach den schon geschickten Bytes).
public protocol LeitungsTransport: AnyObject, Sendable {
    func senden(_ daten: Data, ueber nr: VerbindungsNr)
    func schliessen(_ nr: VerbindungsNr)
}

/// Eine Zeile Rohdaten: [4 Byte Länge von Art+Inhalt][Art][Inhalt].
enum RohRahmen {
    static let kleinstHoechst = 4096

    static func schreiben(art: UInt8, inhalt: Data) -> Data {
        let n = UInt32(inhalt.count + 1)
        var d = Data(capacity: 5 + inhalt.count)
        d.append(UInt8((n >> 24) & 0xFF))
        d.append(UInt8((n >> 16) & 0xFF))
        d.append(UInt8((n >> 8) & 0xFF))
        d.append(UInt8(n & 0xFF))
        d.append(art)
        d.append(inhalt)
        return d
    }
}

/// Liest Rohrahmen aus beliebig zerstückelten Bytes. Vor der Anmeldung sind nur kleine Rahmen erlaubt.
struct RohLeser {
    private var puffer: [UInt8] = []
    private var stelle = 0
    var hoechst = RohRahmen.kleinstHoechst

    mutating func dazu(_ daten: Data) { puffer.append(contentsOf: daten) }

    mutating func naechster() throws -> (art: UInt8, inhalt: Data)? {
        let rest = puffer.count - stelle
        guard rest >= 4 else { return nil }
        var laenge = 0
        for i in 0..<4 { laenge = laenge << 8 | Int(puffer[stelle + i]) }
        guard laenge >= 1, laenge <= hoechst else { throw LeitungsFehler.protokoll }
        guard rest >= 4 + laenge else { return nil }
        let art = puffer[stelle + 4]
        let inhalt = Data(puffer[(stelle + 5)..<(stelle + 4 + laenge)])
        stelle += 4 + laenge
        if stelle == puffer.count {
            puffer.removeAll(keepingCapacity: true)
            stelle = 0
        } else if stelle > 65_536 {
            puffer.removeFirst(stelle)
            stelle = 0
        }
        return (art, inhalt)
    }
}

/// Felder mit Längen verpacken: je Feld 2 Byte Länge, dann die Bytes. Eindeutig, auch für das Prüf-Protokoll T.
enum Felder {
    static func packen(_ felder: [Data]) -> Data {
        var d = Data()
        for f in felder {
            let n = min(f.count, 65_535)
            d.append(UInt8(n >> 8 & 0xFF))
            d.append(UInt8(n & 0xFF))
            d.append(f.prefix(n))
        }
        return d
    }

    static func entpacken(_ daten: Data, anzahl: Int) -> [Data]? {
        let bytes = Array(daten)
        var ergebnis: [Data] = []
        var i = 0
        while i < bytes.count {
            guard i + 2 <= bytes.count else { return nil }
            let n = Int(bytes[i]) << 8 | Int(bytes[i + 1])
            i += 2
            guard i + n <= bytes.count else { return nil }
            ergebnis.append(Data(bytes[i..<(i + n)]))
            i += n
        }
        return ergebnis.count == anzahl ? ergebnis : nil
    }

    static func text(_ s: String, hoechstens: Int = 120) -> Data { Data(String(s.prefix(hoechstens)).utf8) }
}

public final class LeitungsMotor: @unchecked Sendable {
    public let eigeneId: Kennung
    public let rolle: LeitungsRolle
    /// Der Code der Regie (nur auf der Regie benutzt).
    public let tor: KoppelTor

    static let artHallo: UInt8 = 1
    static let artHerausforderung: UInt8 = 2
    static let artBeweis: UInt8 = 3
    static let artSchluessel: UInt8 = 4
    static let artAbgelehnt: UInt8 = 5
    static let artWiederHallo: UInt8 = 6
    static let artWiederAntwort: UInt8 = 7
    static let artWiederBeweis: UInt8 = 8
    static let artDaten: UInt8 = 9
    static let zufallBytes = 16
    /// Text der Meldung `.fehler`, wenn ein Verbindungsversuch ausging, bevor die Strecke offen war. Eine Kamera, die selbst wieder
    /// anklopft, lässt diese Meldung beim Wiederholen weg.
    public static let textAufbauAbgebrochen = "Verbindung beim Aufbau abgebrochen"

    private enum Phase {
        case start
        case wartetAufHerausforderung
        case wartetAufBeweis
        case wartetAufSchluessel
        case wartetAufWiederAntwort
        case wartetAufWiederBeweis
        case offen
    }

    private struct Verbindung {
        var nr: VerbindungsNr
        var ausgehend: Bool
        var phase: Phase = .start
        var strecke: Strecke
        var gegen: Gegenstelle?
        var koppeln = false
        /// Nur die Kamera, nur beim Koppeln; nach der Benutzung gelöscht.
        var code: String?
        var roh = RohLeser()
        var leser = NachrichtenLeser()
        var privat = Data()
        var eigenerOeffentlicher = Data()
        var fremderOeffentlicher = Data()
        var nonceK = Data()
        var nonceR = Data()
        var geteilt = Data()
        var protokollT = Data()
        var pk = Data()
        var langerSchluessel = Data()
        var sendeSchluessel = Data()
        var empfangsSchluessel = Data()
        var sendeZaehler: UInt64 = 0
        var empfangsZaehler: UInt64 = 0
    }

    private enum Aktion {
        case senden(VerbindungsNr, Data)
        case schliessen(VerbindungsNr)
        case melden(LeitungsMeldung)
    }

    private let krypto: any KoppelKrypto
    private let bund: any SchluesselBund
    private let jetztMs: @Sendable () -> Int
    private let schloss = NSLock()
    private var eigenerName: String
    private var verbindungen: [VerbindungsNr: Verbindung] = [:]
    private weak var transport: (any LeitungsTransport)?
    private var senke: (@Sendable (LeitungsMeldung) -> Void)?

    public init(eigeneId: Kennung, eigenerName: String, rolle: LeitungsRolle, krypto: any KoppelKrypto,
                bund: any SchluesselBund, jetztMs: @escaping @Sendable () -> Int) {
        self.eigeneId = eigeneId
        self.eigenerName = eigenerName
        self.rolle = rolle
        self.krypto = krypto
        self.bund = bund
        self.jetztMs = jetztMs
        self.tor = KoppelTor(krypto: krypto, jetztMs: jetztMs)
    }

    /// Transport und Meldungs-Senke anschließen (einmal, gleich nach dem Anlegen).
    public func anschliessen(transport: any LeitungsTransport, melden: @escaping @Sendable (LeitungsMeldung) -> Void) {
        sperren {
            self.transport = transport
            self.senke = melden
        }
    }

    public func setzeName(_ name: String) { sperren { eigenerName = name } }

    // MARK: Anfragen von der Leitung

    /// Alle Geräte, mit denen gekoppelt wurde.
    public func gekoppelte() -> [Gegenstelle] {
        bund.alle().map { Gegenstelle(id: $0.id, name: $0.name) }
    }

    /// Gibt es einen Schlüssel zu diesem Gerät (wurde schon gekoppelt)?
    public func kenntSchluessel(fuer gegenstelle: Gegenstelle) -> Bool {
        bund.laden(fuer: gegenstelle.id) != nil
    }

    public func neuerCode() throws -> KoppelCode {
        guard rolle == .regie else { throw LeitungsFehler.falscheRolle }
        return tor.neuerCode()
    }

    /// Kamera: Die nächste Verbindung `nr` soll koppeln. Gleich danach `verbindungSteht(nr)`.
    public func vorhabenKoppeln(nr: VerbindungsNr, mit gegenstelle: Gegenstelle, strecke: Strecke, code: String) throws {
        guard rolle == .kamera else { throw LeitungsFehler.falscheRolle }
        guard KoppelCode.istGueltig(code) else { throw LeitungsFehler.codeUngueltig }
        sperren {
            var v = Verbindung(nr: nr, ausgehend: true, strecke: strecke)
            v.gegen = gegenstelle
            v.koppeln = true
            v.code = code
            verbindungen[nr] = v
        }
    }

    /// Kamera: Die nächste Verbindung `nr` soll ein bekanntes Gerät wiederfinden. Wirft `.keinSchluessel`, wenn es keinen Schlüssel gibt.
    public func vorhabenWiederfinden(nr: VerbindungsNr, mit gegenstelle: Gegenstelle, strecke: Strecke) throws {
        guard rolle == .kamera else { throw LeitungsFehler.falscheRolle }
        guard bund.laden(fuer: gegenstelle.id) != nil else { throw LeitungsFehler.keinSchluessel }
        sperren {
            var v = Verbindung(nr: nr, ausgehend: true, strecke: strecke)
            v.gegen = gegenstelle
            verbindungen[nr] = v
        }
    }

    /// Eine Nachricht auf der offenen Strecke senden.
    public func senden(_ nachricht: Nachricht, an gegenstelle: Gegenstelle, strecke: Strecke) throws {
        let aktionen: [Aktion] = try sperren {
            guard let nr = verbindungen.values.first(where: {
                $0.phase == .offen && $0.gegen?.id == gegenstelle.id && $0.strecke == strecke
            })?.nr, var v = verbindungen[nr] else { throw LeitungsFehler.nichtVerbunden }
            let klartext: Data
            do { klartext = try Rahmen.schreiben(nachricht) } catch { throw LeitungsFehler.zuGross }
            let chiffre = try krypto.versiegeln(schluessel: v.sendeSchluessel, zaehler: v.sendeZaehler,
                                                zusatz: zusatz(ausgehend: v.ausgehend), klartext: klartext)
            v.sendeZaehler += 1
            verbindungen[nr] = v
            return [.senden(nr, RohRahmen.schreiben(art: Self.artDaten, inhalt: chiffre))]
        }
        ausfuehren(aktionen)
    }

    public func istVerbunden(mit gegenstelle: Gegenstelle, strecke: Strecke) -> Bool {
        sperren {
            verbindungen.values.contains { $0.phase == .offen && $0.gegen?.id == gegenstelle.id && $0.strecke == strecke }
        }
    }

    /// Eine Strecke schließen, ohne Abriss-Meldung.
    public func trennen(_ gegenstelle: Gegenstelle, strecke: Strecke) {
        let aktionen: [Aktion] = sperren {
            let nummern = verbindungen.values.filter { $0.gegen?.id == gegenstelle.id && $0.strecke == strecke }.map(\.nr)
            for nr in nummern { verbindungen.removeValue(forKey: nr) }
            return nummern.map { .schliessen($0) }
        }
        ausfuehren(aktionen)
    }

    /// Alle Verbindungen schließen, ohne Abriss-Meldung.
    public func alleTrennen() {
        let aktionen: [Aktion] = sperren {
            let nummern = Array(verbindungen.keys)
            verbindungen.removeAll()
            return nummern.map { .schliessen($0) }
        }
        ausfuehren(aktionen)
    }

    /// Den Schlüssel löschen und alle Strecken zu dem Gerät schließen.
    public func vergessen(_ gegenstelle: Gegenstelle) {
        bund.loeschen(fuer: gegenstelle.id)
        var aktionen: [Aktion] = sperren {
            let nummern = verbindungen.values.filter { $0.gegen?.id == gegenstelle.id }.map(\.nr)
            for nr in nummern { verbindungen.removeValue(forKey: nr) }
            return nummern.map { .schliessen($0) }
        }
        aktionen.append(.melden(.vergessen(gegenstelle)))
        ausfuehren(aktionen)
    }

    // MARK: Vom Transport

    /// Auf der Regie: eine Verbindung ist eingegangen.
    public func verbindungKommt(nr: VerbindungsNr) {
        sperren {
            verbindungen[nr] = Verbindung(nr: nr, ausgehend: false, strecke: .befehle)
        }
    }

    /// Auf der Kamera: die Verbindung `nr` steht (Netz-Ebene); jetzt beginnt Koppeln oder Wiederfinden.
    public func verbindungSteht(nr: VerbindungsNr) {
        let aktionen: [Aktion] = sperren {
            guard var v = verbindungen[nr], v.ausgehend, v.phase == .start else { return [] }
            v.nonceK = krypto.zufall(Self.zufallBytes)
            let eigeneKennung = Felder.text(eigeneId.text)
            let ergebnis: [Aktion]
            if v.koppeln {
                let paar = krypto.schluesselpaar()
                v.privat = paar.privat
                v.eigenerOeffentlicher = paar.oeffentlich
                let inhalt = Felder.packen([Felder.text(v.strecke.name), eigeneKennung, Felder.text(eigenerName),
                                            paar.oeffentlich, v.nonceK])
                v.phase = .wartetAufHerausforderung
                ergebnis = [.senden(nr, RohRahmen.schreiben(art: Self.artHallo, inhalt: inhalt))]
            } else {
                let inhalt = Felder.packen([Felder.text(v.strecke.name), eigeneKennung, v.nonceK])
                v.phase = .wartetAufWiederAntwort
                ergebnis = [.senden(nr, RohRahmen.schreiben(art: Self.artWiederHallo, inhalt: inhalt))]
            }
            verbindungen[nr] = v
            return ergebnis
        }
        ausfuehren(aktionen)
    }

    /// Bytes sind angekommen.
    public func empfangen(nr: VerbindungsNr, daten: Data) {
        let aktionen: [Aktion] = sperren {
            guard var v = verbindungen[nr] else { return [] }
            var ergebnisse: [Aktion] = []
            v.roh.dazu(daten)
            var weiter = true
            while weiter {
                do {
                    guard let rahmen = try v.roh.naechster() else { break }
                    if try verarbeiten(art: rahmen.art, inhalt: rahmen.inhalt, v: &v, aktionen: &ergebnisse) {
                        weiter = false
                    }
                } catch {
                    ergebnisse.append(contentsOf: beenden(&v, text: "Leitung bricht ab: unerwartete Daten", ablehnung: .protokoll))
                    weiter = false
                }
            }
            if beendet.remove(nr) != nil {
                verbindungen.removeValue(forKey: nr)
            } else {
                verbindungen[nr] = v
            }
            return ergebnisse
        }
        ausfuehren(aktionen)
    }

    /// Das Netz hat die Verbindung verloren (nicht: wir haben sie geschlossen).
    public func getrennt(nr: VerbindungsNr) {
        let aktionen: [Aktion] = sperren {
            guard let v = verbindungen.removeValue(forKey: nr) else { return [] }
            if v.phase == .offen, let g = v.gegen {
                return [.melden(.abriss(g, v.strecke, zeitMs: jetztMs()))]
            }
            if v.koppeln { return [.melden(.koppelnAbgelehnt(v.gegen, .abgebrochen))] }
            if v.ausgehend { return [.melden(.fehler(v.gegen, Self.textAufbauAbgebrochen))] }
            return []
        }
        ausfuehren(aktionen)
    }

    // MARK: Innen

    /// Verbindungen, die in diesem Durchgang beendet wurden und danach aus der Tabelle gelöscht werden.
    private var beendet: Set<VerbindungsNr> = []

    private func sperren<T>(_ arbeit: () throws -> T) rethrows -> T {
        schloss.lock()
        defer { schloss.unlock() }
        return try arbeit()
    }

    private func ausfuehren(_ aktionen: [Aktion]) {
        guard !aktionen.isEmpty else { return }
        let t: (any LeitungsTransport)? = sperren { transport }
        let s: (@Sendable (LeitungsMeldung) -> Void)? = sperren { senke }
        for aktion in aktionen {
            switch aktion {
            case .senden(let nr, let daten): t?.senden(daten, ueber: nr)
            case .schliessen(let nr): t?.schliessen(nr)
            case .melden(let meldung): s?(meldung)
            }
        }
    }

    private func zusatz(ausgehend: Bool) -> Data {
        // Eine Kamera (ausgehend) sendet Richtung 1, die Regie Richtung 2. Die Richtung steckt im Zusatz des Pakets.
        Data([Self.artDaten, ausgehend ? 1 : 2])
    }

    private func abgelehnt(_ v: Verbindung, _ grund: KoppelAblehnung) -> Aktion {
        .senden(v.nr, RohRahmen.schreiben(art: Self.artAbgelehnt, inhalt: Felder.packen([Felder.text(grund.rawValue)])))
    }

    /// Eine Verbindung beenden: Text melden, Verbindung schließen, aus der Tabelle nehmen.
    private func beenden(_ v: inout Verbindung, text: String, ablehnung: KoppelAblehnung?) -> [Aktion] {
        var aktionen: [Aktion] = []
        if v.phase == .offen, let g = v.gegen {
            aktionen.append(.melden(.fehler(g, text)))
            aktionen.append(.melden(.abriss(g, v.strecke, zeitMs: jetztMs())))
        } else if let a = ablehnung {
            aktionen.append(.melden(.koppelnAbgelehnt(v.gegen, a)))
        } else {
            aktionen.append(.melden(.fehler(v.gegen, text)))
        }
        aktionen.append(.schliessen(v.nr))
        beendet.insert(v.nr)
        return aktionen
    }

    private func koppelSchluessel(geteilt: Data, code: String, v: Verbindung) -> Data {
        var geheim = geteilt
        geheim.append(Data(code.utf8))
        return krypto.ableiten(geheim: geheim, salz: v.nonceK + v.nonceR, info: Data("cutr-koppeln-v1".utf8), laenge: 32)
    }

    private func beweis(_ schluessel: Data, _ marke: String, _ t: Data) -> Data {
        krypto.hmac(schluessel: schluessel, daten: Data(marke.utf8) + t)
    }

    private func siegelSchluessel(_ pk: Data) -> Data {
        krypto.ableiten(geheim: pk, salz: Data(), info: Data("cutr-koppeln-siegel-v1".utf8), laenge: 32)
    }

    /// Sitzungs-Schlüssel je Richtung aus dem langen Schlüssel dieses Geräts und der Strecke.
    private func sitzungEroeffnen(_ v: inout Verbindung) {
        let salz = v.nonceK + v.nonceR
        let hin = krypto.ableiten(geheim: v.langerSchluessel, salz: salz,
                                  info: Data("cutr-sitzung-v1|\(v.strecke.name)|kamera-zu-regie".utf8), laenge: 32)
        let zurueck = krypto.ableiten(geheim: v.langerSchluessel, salz: salz,
                                      info: Data("cutr-sitzung-v1|\(v.strecke.name)|regie-zu-kamera".utf8), laenge: 32)
        v.sendeSchluessel = v.ausgehend ? hin : zurueck
        v.empfangsSchluessel = v.ausgehend ? zurueck : hin
        v.sendeZaehler = 0
        v.empfangsZaehler = 0
        v.phase = .offen
        v.roh.hoechst = Rahmen.hoechstBytes + 256
        v.langerSchluessel = Data()
        v.pk = Data()
        v.privat = Data()
        v.geteilt = Data()
        v.code = nil
    }

    /// Eine neue offene Strecke: eine ältere auf derselben Strecke zum selben Gerät wird stumm geschlossen.
    private func aelteresSchliessen(neu v: Verbindung) -> [Aktion] {
        guard let g = v.gegen else { return [] }
        let alte = verbindungen.values.filter { $0.nr != v.nr && $0.gegen?.id == g.id && $0.strecke == v.strecke && $0.phase == .offen }
        var aktionen: [Aktion] = []
        for a in alte {
            verbindungen.removeValue(forKey: a.nr)
            aktionen.append(.schliessen(a.nr))
        }
        return aktionen
    }

    /// Gibt wahr zurück, wenn die Verbindung damit beendet ist.
    private func verarbeiten(art: UInt8, inhalt: Data, v: inout Verbindung, aktionen: inout [Aktion]) throws -> Bool {
        if art == Self.artAbgelehnt, v.ausgehend, v.phase != .offen {
            let feld = Felder.entpacken(inhalt, anzahl: 1)
            let grund = feld.flatMap { String(data: $0[0], encoding: .utf8) }.flatMap { KoppelAblehnung(rawValue: $0) } ?? .protokoll
            aktionen.append(.melden(.koppelnAbgelehnt(v.gegen, grund)))
            aktionen.append(.schliessen(v.nr))
            beendet.insert(v.nr)
            return true
        }
        switch (v.phase, art) {
        case (.start, Self.artHallo) where !v.ausgehend && rolle == .regie:
            return try regieHallo(inhalt, &v, &aktionen)
        case (.start, Self.artWiederHallo) where !v.ausgehend && rolle == .regie:
            return try regieWiederHallo(inhalt, &v, &aktionen)
        case (.wartetAufHerausforderung, Self.artHerausforderung) where v.ausgehend:
            try kameraHerausforderung(inhalt, &v, &aktionen)
            return false
        case (.wartetAufBeweis, Self.artBeweis) where !v.ausgehend:
            return try regieBeweis(inhalt, &v, &aktionen)
        case (.wartetAufSchluessel, Self.artSchluessel) where v.ausgehend:
            return try kameraSchluessel(inhalt, &v, &aktionen)
        case (.wartetAufWiederAntwort, Self.artWiederAntwort) where v.ausgehend:
            return try kameraWiederAntwort(inhalt, &v, &aktionen)
        case (.wartetAufWiederBeweis, Self.artWiederBeweis) where !v.ausgehend:
            return try regieWiederBeweis(inhalt, &v, &aktionen)
        case (.offen, Self.artDaten):
            return try datenEmpfangen(inhalt, &v, &aktionen)
        default:
            throw LeitungsFehler.protokoll
        }
    }

    private func regieHallo(_ inhalt: Data, _ v: inout Verbindung, _ aktionen: inout [Aktion]) throws -> Bool {
        guard let f = Felder.entpacken(inhalt, anzahl: 5),
              let streckenName = String(data: f[0], encoding: .utf8), !streckenName.isEmpty,
              let idText = String(data: f[1], encoding: .utf8), let idK = Kennung(text: idText),
              let name = String(data: f[2], encoding: .utf8),
              f[4].count == Self.zufallBytes, !f[3].isEmpty else { throw LeitungsFehler.protokoll }
        v.strecke = Strecke(streckenName)
        v.gegen = Gegenstelle(id: idK, name: name)
        let bereit = tor.bereit()
        if let grund = bereit.ablehnung {
            aktionen.append(abgelehnt(v, grund))
            aktionen.append(.melden(.koppelnAbgelehnt(v.gegen, grund)))
            aktionen.append(.schliessen(v.nr))
            beendet.insert(v.nr)
            return true
        }
        v.fremderOeffentlicher = f[3]
        v.nonceK = f[4]
        let paar = krypto.schluesselpaar()
        v.privat = paar.privat
        v.eigenerOeffentlicher = paar.oeffentlich
        v.nonceR = krypto.zufall(Self.zufallBytes)
        v.geteilt = try krypto.gemeinsam(privat: paar.privat, fremderOeffentlicher: f[3])
        v.protokollT = Felder.packen([Felder.text(v.strecke.name), Felder.text(idK.text), Felder.text(eigeneId.text),
                                      f[3], paar.oeffentlich, v.nonceK, v.nonceR])
        let antwort = Felder.packen([paar.oeffentlich, v.nonceR, Felder.text(eigeneId.text), Felder.text(eigenerName)])
        aktionen.append(.senden(v.nr, RohRahmen.schreiben(art: Self.artHerausforderung, inhalt: antwort)))
        v.phase = .wartetAufBeweis
        return false
    }

    private func kameraHerausforderung(_ inhalt: Data, _ v: inout Verbindung, _ aktionen: inout [Aktion]) throws {
        guard let f = Felder.entpacken(inhalt, anzahl: 4),
              let idText = String(data: f[2], encoding: .utf8), let idR = Kennung(text: idText),
              let name = String(data: f[3], encoding: .utf8),
              f[1].count == Self.zufallBytes, !f[0].isEmpty, let code = v.code,
              let ziel = v.gegen, ziel.id == idR else { throw LeitungsFehler.protokoll }
        v.fremderOeffentlicher = f[0]
        v.nonceR = f[1]
        v.gegen = Gegenstelle(id: idR, name: name)
        v.geteilt = try krypto.gemeinsam(privat: v.privat, fremderOeffentlicher: f[0])
        v.protokollT = Felder.packen([Felder.text(v.strecke.name), Felder.text(eigeneId.text), Felder.text(idR.text),
                                      v.eigenerOeffentlicher, f[0], v.nonceK, v.nonceR])
        let pk = koppelSchluessel(geteilt: v.geteilt, code: code, v: v)
        let tagK = beweis(pk, "K", v.protokollT)
        v.pk = pk
        v.code = nil
        aktionen.append(.senden(v.nr, RohRahmen.schreiben(art: Self.artBeweis, inhalt: Felder.packen([tagK]))))
        v.phase = .wartetAufSchluessel
    }

    private func regieBeweis(_ inhalt: Data, _ v: inout Verbindung, _ aktionen: inout [Aktion]) throws -> Bool {
        guard let f = Felder.entpacken(inhalt, anzahl: 1), let gegen = v.gegen else { throw LeitungsFehler.protokoll }
        let erhalten = f[0]
        var richtigerPk = Data()
        let t = v.protokollT
        let geteilt = v.geteilt
        let nonces = v.nonceK + v.nonceR
        let ergebnis = tor.versuch { code in
            var geheim = geteilt
            geheim.append(Data(code.utf8))
            let pk = krypto.ableiten(geheim: geheim, salz: nonces, info: Data("cutr-koppeln-v1".utf8), laenge: 32)
            let erwartet = beweis(pk, "K", t)
            if KonstanteZeit.gleich(erwartet, erhalten) {
                richtigerPk = pk
                return true
            }
            return false
        }
        guard ergebnis == .richtig else {
            if let grund = ergebnis.ablehnung { aktionen.append(abgelehnt(v, grund)) }
            aktionen.append(.melden(.koppelnAbgelehnt(gegen, ergebnis.ablehnung ?? .protokoll)))
            if ergebnis == .jetztGesperrt { aktionen.append(.melden(.regieGesperrt(zeitMs: jetztMs()))) }
            aktionen.append(.schliessen(v.nr))
            beendet.insert(v.nr)
            return true
        }
        let lang = krypto.zufall(32)
        let versiegelt = try krypto.versiegeln(schluessel: siegelSchluessel(richtigerPk), zaehler: 0, zusatz: t, klartext: lang)
        let tagR = beweis(richtigerPk, "R", t)
        bund.speichern(GespeicherteKopplung(id: gegen.id, name: gegen.name, schluessel: lang))
        aktionen.append(.senden(v.nr, RohRahmen.schreiben(art: Self.artSchluessel, inhalt: Felder.packen([tagR, versiegelt]))))
        v.langerSchluessel = lang
        aktionen.append(contentsOf: aelteresSchliessen(neu: v))
        sitzungEroeffnen(&v)
        aktionen.append(.melden(.gekoppelt(gegen)))
        aktionen.append(.melden(.verbunden(gegen, v.strecke, wiedergefunden: false, zeitMs: jetztMs())))
        return false
    }

    private func kameraSchluessel(_ inhalt: Data, _ v: inout Verbindung, _ aktionen: inout [Aktion]) throws -> Bool {
        guard let f = Felder.entpacken(inhalt, anzahl: 2), let gegen = v.gegen else { throw LeitungsFehler.protokoll }
        let pk = v.pk
        guard KonstanteZeit.gleich(beweis(pk, "R", v.protokollT), f[0]) else { throw LeitungsFehler.protokoll }
        let lang = try krypto.oeffnen(schluessel: siegelSchluessel(pk), zaehler: 0, zusatz: v.protokollT, chiffre: f[1])
        guard lang.count == 32 else { throw LeitungsFehler.protokoll }
        bund.speichern(GespeicherteKopplung(id: gegen.id, name: gegen.name, schluessel: lang))
        v.langerSchluessel = lang
        aktionen.append(contentsOf: aelteresSchliessen(neu: v))
        sitzungEroeffnen(&v)
        aktionen.append(.melden(.gekoppelt(gegen)))
        aktionen.append(.melden(.verbunden(gegen, v.strecke, wiedergefunden: false, zeitMs: jetztMs())))
        return false
    }

    private func regieWiederHallo(_ inhalt: Data, _ v: inout Verbindung, _ aktionen: inout [Aktion]) throws -> Bool {
        guard let f = Felder.entpacken(inhalt, anzahl: 3),
              let streckenName = String(data: f[0], encoding: .utf8), !streckenName.isEmpty,
              let idText = String(data: f[1], encoding: .utf8), let idK = Kennung(text: idText),
              f[2].count == Self.zufallBytes else { throw LeitungsFehler.protokoll }
        v.strecke = Strecke(streckenName)
        guard let kopplung = bund.laden(fuer: idK) else {
            v.gegen = Gegenstelle(id: idK, name: "")
            aktionen.append(abgelehnt(v, .unbekannt))
            aktionen.append(.melden(.koppelnAbgelehnt(v.gegen, .unbekannt)))
            aktionen.append(.schliessen(v.nr))
            beendet.insert(v.nr)
            return true
        }
        v.gegen = Gegenstelle(id: idK, name: kopplung.name)
        v.nonceK = f[2]
        v.nonceR = krypto.zufall(Self.zufallBytes)
        v.langerSchluessel = kopplung.schluessel
        v.protokollT = Felder.packen([Felder.text(v.strecke.name), Felder.text(idK.text), Felder.text(eigeneId.text),
                                      v.nonceK, v.nonceR])
        let tagR = beweis(kopplung.schluessel, "wR", v.protokollT)
        let antwort = Felder.packen([v.nonceR, Felder.text(eigeneId.text), Felder.text(eigenerName), tagR])
        aktionen.append(.senden(v.nr, RohRahmen.schreiben(art: Self.artWiederAntwort, inhalt: antwort)))
        v.phase = .wartetAufWiederBeweis
        return false
    }

    private func kameraWiederAntwort(_ inhalt: Data, _ v: inout Verbindung, _ aktionen: inout [Aktion]) throws -> Bool {
        guard let f = Felder.entpacken(inhalt, anzahl: 4),
              let idText = String(data: f[1], encoding: .utf8), let idR = Kennung(text: idText),
              let ziel = v.gegen, ziel.id == idR, f[0].count == Self.zufallBytes,
              let kopplung = bund.laden(fuer: idR) else { throw LeitungsFehler.protokoll }
        v.nonceR = f[0]
        v.protokollT = Felder.packen([Felder.text(v.strecke.name), Felder.text(eigeneId.text), Felder.text(idR.text),
                                      v.nonceK, v.nonceR])
        guard KonstanteZeit.gleich(beweis(kopplung.schluessel, "wR", v.protokollT), f[3]) else { throw LeitungsFehler.protokoll }
        let tagK = beweis(kopplung.schluessel, "wK", v.protokollT)
        aktionen.append(.senden(v.nr, RohRahmen.schreiben(art: Self.artWiederBeweis, inhalt: Felder.packen([tagK]))))
        v.langerSchluessel = kopplung.schluessel
        let gegen = Gegenstelle(id: idR, name: kopplung.name)
        v.gegen = gegen
        aktionen.append(contentsOf: aelteresSchliessen(neu: v))
        sitzungEroeffnen(&v)
        aktionen.append(.melden(.verbunden(gegen, v.strecke, wiedergefunden: true, zeitMs: jetztMs())))
        return false
    }

    private func regieWiederBeweis(_ inhalt: Data, _ v: inout Verbindung, _ aktionen: inout [Aktion]) throws -> Bool {
        guard let f = Felder.entpacken(inhalt, anzahl: 1), let gegen = v.gegen else { throw LeitungsFehler.protokoll }
        let erwartet = beweis(v.langerSchluessel, "wK", v.protokollT)
        guard KonstanteZeit.gleich(erwartet, f[0]) else { throw LeitungsFehler.protokoll }
        aktionen.append(contentsOf: aelteresSchliessen(neu: v))
        sitzungEroeffnen(&v)
        aktionen.append(.melden(.verbunden(gegen, v.strecke, wiedergefunden: true, zeitMs: jetztMs())))
        return false
    }

    private func datenEmpfangen(_ chiffre: Data, _ v: inout Verbindung, _ aktionen: inout [Aktion]) throws -> Bool {
        guard let gegen = v.gegen else { throw LeitungsFehler.protokoll }
        // Der Sender der Gegenseite ist die andere Richtung als wir.
        let klartext = try krypto.oeffnen(schluessel: v.empfangsSchluessel, zaehler: v.empfangsZaehler,
                                          zusatz: zusatz(ausgehend: !v.ausgehend), chiffre: chiffre)
        v.empfangsZaehler += 1
        let nachrichten = try v.leser.lesen(klartext)
        for n in nachrichten { aktionen.append(.melden(.nachricht(gegen, v.strecke, n))) }
        return false
    }
}
