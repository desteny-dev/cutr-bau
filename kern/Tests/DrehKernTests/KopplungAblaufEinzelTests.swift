import Foundation
import Testing
@testable import DrehKern

/// Einzelne Regeln von KameraAblauf, RegieAblauf und den gemeinsamen Hilfen, ohne Leitung.
@Suite("Kopplung im Ablauf: einzelne Regeln")
struct KopplungAblaufEinzelTests {
    typealias K = Kopplung

    // MARK: Hilfen

    static let hallo = Hallo(name: "iPhone 18 Pro Max", geraetArt: .iphone, appVersion: "0.2 (31)")
    static let willkommen = NachrichtInhalt.willkommen(Willkommen(buchstabe: .b, platz: "nah", regieId: K.regie))
    static let erstesBild = Zeitpunkt(millisekunden: 1_796_835_600_000)

    static func kamera() -> KameraAblauf {
        KameraAblauf(eigeneId: K.b, regieId: K.regie, hallo: hallo, kennungen: .folge(0xB0), werte: K.gut())
    }

    static func vonRegie(_ nr: Int, _ inhalt: NachrichtInhalt, zeitMs: Int = 0) -> KameraEingabe {
        .nachricht(Nachricht(von: K.regie, nr: nr, zeitMs: zeitMs, inhalt: inhalt))
    }

    static func befehl(_ nr: Int, _ b: Befehl) -> KameraEingabe { vonRegie(nr, .befehl(b)) }

    /// Kamera nach `hallo` (0), `willkommen` (100, nr 1) und `vorbereiten` (200, nr 2); nächster Zustand bei 2100.
    static func bereiteKamera() -> KameraAblauf {
        var k = kamera()
        _ = k.verarbeiten(.zeit, jetztMs: 0)
        _ = k.verarbeiten(vonRegie(1, willkommen), jetztMs: 100)
        _ = k.verarbeiten(befehl(2, .vorbereiten(KopplungSim.vorbereiten)), jetztMs: 200)
        return k
    }

    static func gesendet(_ a: [KameraAufgabe]) -> [Nachricht] {
        var n: [Nachricht] = []
        for x in a {
            if case .senden(_, let m) = x { n.append(m) }
        }
        return n
    }

    static func vorschau(_ a: [KameraAufgabe]) -> [Int] {
        var n: [Int] = []
        for x in a {
            if case .vorschauSenden(_, let m) = x, case .vorschauStueck(let s) = m.inhalt { n.append(s.stueck) }
        }
        return n
    }

    static func quittungen(_ a: [KameraAufgabe]) -> [Quittung] {
        var q: [Quittung] = []
        for n in gesendet(a) {
            if case .quittung(let x) = n.inhalt { q.append(x) }
        }
        return q
    }

    static func gestartet(_ a: [KameraAufgabe]) -> [String] {
        var namen: [String] = []
        for x in a {
            if case .kameraStarten(_, let name) = x { namen.append(name) }
        }
        return namen
    }

    static func stoppt(_ a: [KameraAufgabe]) -> Bool { a.contains(.kameraStoppen) }

    static func regie() -> RegieAblauf {
        RegieAblauf(eigeneId: K.regie, name: "iPhone 16 Pro", drehId: K.dreh, kennungen: .folge(0x0D))
    }

    static func vonB(_ nr: Int, _ inhalt: NachrichtInhalt, zeitMs: Int = 0) -> RegieEingabe {
        .nachricht(Nachricht(von: K.b, nr: nr, zeitMs: zeitMs, inhalt: inhalt))
    }

    static func an(_ a: [RegieAufgabe], _ id: Kennung = K.b) -> [Nachricht] {
        var n: [Nachricht] = []
        for x in a {
            if case .senden(let ziel, let m) = x, ziel == id { n.append(m) }
        }
        return n
    }

    static func befehle(_ a: [RegieAufgabe]) -> [Nachricht] { an(a).filter { $0.inhalt.befehl != nil } }

    static func ereignisse(_ a: [RegieAufgabe]) -> [Ereignis] {
        var e: [Ereignis] = []
        for x in a {
            if case .protokoll(let ereignis) = x { e.append(ereignis) }
        }
        return e
    }

    static func zustand(nimmtAuf: Bool) -> NachrichtInhalt {
        var z = K.gut()
        z.nimmtAuf = nimmtAuf
        return .zustand(z)
    }

    // MARK: Kamera

    @Test("Kamera: „hallo“ jede Sekunde mit derselben nr, bis „willkommen“ kommt; dann Zustand sofort")
    func halloWiederholen() {
        var k = KopplungAblaufEinzelTests.kamera()
        let a0 = KopplungAblaufEinzelTests.gesendet(k.verarbeiten(.zeit, jetztMs: 0))
        #expect(a0.map(\.art) == [.hallo])
        let schritt1 = k.verarbeiten(.zeit, jetztMs: 999)
        #expect(KopplungAblaufEinzelTests.gesendet(schritt1).isEmpty)
        let a1 = KopplungAblaufEinzelTests.gesendet(k.verarbeiten(.zeit, jetztMs: 1000))
        #expect(a1 == a0)
        let a2 = KopplungAblaufEinzelTests.gesendet(k.verarbeiten(.zeit, jetztMs: 2000))
        #expect(a2 == a0)
        let w = KopplungAblaufEinzelTests.gesendet(
            k.verarbeiten(KopplungAblaufEinzelTests.vonRegie(1, KopplungAblaufEinzelTests.willkommen), jetztMs: 2100))
        #expect(w.map(\.art) == [.zustand])
        #expect(k.willkommen?.buchstabe == .b)
        let schritt2 = k.verarbeiten(.zeit, jetztMs: 3000)
        #expect(KopplungAblaufEinzelTests.gesendet(schritt2).isEmpty)
        let schritt3 = k.verarbeiten(.zeit, jetztMs: 4100)
        #expect(KopplungAblaufEinzelTests.gesendet(schritt3).map(\.art) == [.zustand])
    }

    @Test("Kamera: „uhr_frage“ wird sofort beantwortet (Frage-Zeit der Regie, Empfang auf der eigenen Uhr)")
    func uhrFrageSofort() {
        var k = KopplungAblaufEinzelTests.bereiteKamera()
        let a = k.verarbeiten(KopplungAblaufEinzelTests.vonRegie(3, .uhrFrage, zeitMs: 555), jetztMs: 300)
        let n = KopplungAblaufEinzelTests.gesendet(a)
        #expect(n.map(\.inhalt) == [.uhrAntwort(UhrAntwort(zuNr: 3, frageZeitMs: 555, empfangenMs: 300))])
        #expect(n.first?.zeitMs == 300)
    }

    @Test("Kamera: derselbe Start zweimal wirkt einmal, die Quittung geht zweimal; auch nach der Pause kein neuer Start")
    func startDoppelt() {
        typealias T = KopplungAblaufEinzelTests
        var k = T.bereiteKamera()
        let a1 = k.verarbeiten(T.befehl(3, .start), jetztMs: 300)
        #expect(T.gestartet(a1) == ["D13_L01_B_001.mov"])
        #expect(T.quittungen(a1) == [Quittung(zuNr: 3)])
        let a2 = k.verarbeiten(T.befehl(3, .start), jetztMs: 400)
        #expect(T.gestartet(a2).isEmpty)
        #expect(T.quittungen(a2) == [Quittung(zuNr: 3)])

        _ = k.verarbeiten(.eigeneKamera(.gestartet(erstesBildMs: 420, uhrzeit: T.erstesBild)), jetztMs: 420)
        let schritt4 = k.verarbeiten(T.befehl(4, .pause), jetztMs: 1000)
        #expect(T.stoppt(schritt4))
        _ = k.verarbeiten(.eigeneKamera(.gestoppt(dauerMs: 600)), jetztMs: 1100)
        #expect(k.aufnahme == .aus)
        let a3 = k.verarbeiten(T.befehl(3, .start), jetztMs: 1200)
        #expect(T.gestartet(a3).isEmpty)
        #expect(T.quittungen(a3) == [Quittung(zuNr: 3)])
        #expect(!k.nimmtAuf)
        #expect(k.naechsteClipNummer == 2)
    }

    @Test("Kamera: ein älterer Dreh-Befehl wirkt nicht mehr (Weiterdrehen nr 6 vor Pause nr 5)")
    func aelterWirktNicht() {
        typealias T = KopplungAblaufEinzelTests
        var k = T.bereiteKamera()
        let schritt5 = k.verarbeiten(T.befehl(6, .fortsetzen), jetztMs: 300)
        #expect(T.gestartet(schritt5).count == 1)
        let a = k.verarbeiten(T.befehl(5, .pause), jetztMs: 400)
        #expect(!T.stoppt(a))
        #expect(T.quittungen(a) == [Quittung(zuNr: 5)])
        _ = k.verarbeiten(.eigeneKamera(.gestartet(erstesBildMs: 450, uhrzeit: T.erstesBild)), jetztMs: 450)
        #expect(k.nimmtAuf)
        #expect(k.aufnahme == .laeuft(clipId: Kennung(text: "000000b0-0000-4000-8000-000000000001")!,
                                       dateiname: "D13_L01_B_001.mov", erstesBildMs: 450))
    }

    @Test("Kamera: Start ohne „vorbereiten“ → Quittung mit „nicht_vorbereitet“, keine Aufnahme")
    func startOhneVorbereiten() {
        typealias T = KopplungAblaufEinzelTests
        var k = T.kamera()
        _ = k.verarbeiten(.zeit, jetztMs: 0)
        _ = k.verarbeiten(T.vonRegie(1, T.willkommen), jetztMs: 100)
        let a = k.verarbeiten(T.befehl(2, .start), jetztMs: 200)
        #expect(T.gestartet(a).isEmpty)
        #expect(T.quittungen(a) == [Quittung(zuNr: 2, fehler: "nicht_vorbereitet")])
        #expect(!k.nimmtAuf)
    }

    @Test("Kamera: Pause und Weiterdrehen → Clips 001 und 002; Ereignisse und Clip warten der Reihe nach im Ausgang")
    func zweiClipsImAusgang() {
        typealias T = KopplungAblaufEinzelTests
        var k = T.bereiteKamera()
        var namen = T.gestartet(k.verarbeiten(T.befehl(3, .start), jetztMs: 300))
        let s1 = k.verarbeiten(.eigeneKamera(.gestartet(erstesBildMs: 420, uhrzeit: T.erstesBild)), jetztMs: 420)
        // Das Aufnahme-Ereignis geht sofort (Kopf des Ausgangs).
        #expect(T.gesendet(s1).map(\.art) == [.ereignis])
        let schritt6 = k.verarbeiten(T.befehl(4, .pause), jetztMs: 5000)
        #expect(T.stoppt(schritt6))
        _ = k.verarbeiten(.eigeneKamera(.gestoppt(dauerMs: 4600)), jetztMs: 5100)
        namen += T.gestartet(k.verarbeiten(T.befehl(5, .fortsetzen), jetztMs: 6000))
        _ = k.verarbeiten(.eigeneKamera(.gestartet(erstesBildMs: 6100, uhrzeit: T.erstesBild)), jetztMs: 6100)

        #expect(namen == ["D13_L01_B_001.mov", "D13_L01_B_002.mov"])
        #expect(k.ausgang.map(\.art) == [.ereignis, .ereignis, .clip, .ereignis])
        if k.ausgang.count > 2, case .clip(let c) = k.ausgang[2].inhalt {
            #expect(c.dateiname == "D13_L01_B_001.mov")
            #expect(c.dauerMs == 4600)
            #expect(c.drehId == K.dreh)
        } else {
            Issue.record("Clip fehlt im Ausgang")
        }
        // Die Quittung für den Kopf nimmt ihn heraus, eine fremde nr nicht.
        let kopf = k.ausgang.first?.nr ?? -1
        _ = k.verarbeiten(T.vonRegie(10, .quittung(Quittung(zuNr: 999))), jetztMs: 6200)
        #expect(k.ausgang.count == 4)
        _ = k.verarbeiten(T.vonRegie(11, .quittung(Quittung(zuNr: kopf))), jetztMs: 6300)
        #expect(k.ausgang.map(\.art) == [.ereignis, .clip, .ereignis])
    }

    @Test("Kamera: der Kopf des Ausgangs geht bei 0, 300 ms, 1 s, 2 s, 4 s, 6 s; nach 5 s Stille der Regie von vorn")
    func kopfWiederholen() {
        typealias T = KopplungAblaufEinzelTests
        var k = T.bereiteKamera()
        _ = k.verarbeiten(T.befehl(3, .start), jetztMs: 300)
        var zeiten: [Int] = []
        func schritt(_ e: KameraEingabe, _ t: Int) {
            if T.gesendet(k.verarbeiten(e, jetztMs: t)).contains(where: { $0.art == .ereignis }) { zeiten.append(t) }
        }
        schritt(.eigeneKamera(.gestartet(erstesBildMs: 1000, uhrzeit: T.erstesBild)), 1000)
        for t in [1299, 1300, 1999, 2000, 2999, 3000, 4999, 5000, 6999, 7000, 7999] { schritt(.zeit, t) }
        #expect(zeiten == [1000, 1300, 2000, 3000, 5000, 7000])
        // Die Regie war seit 300 still; ihre nächste Nachricht (8000) startet die Wiederholung neu.
        schritt(T.vonRegie(4, .uhrFrage, zeitMs: 8000), 8000)
        schritt(.zeit, 8299)
        schritt(.zeit, 8300)
        #expect(zeiten == [1000, 1300, 2000, 3000, 5000, 7000, 8000, 8300])
    }

    @Test("Kamera: „willkommen“ einer fremden Regie → „tschuess“ an sie; „tschuess“ der eigenen Regie → still")
    func fremdeRegie() {
        typealias T = KopplungAblaufEinzelTests
        var k = T.kamera()
        _ = k.verarbeiten(.zeit, jetztMs: 0)
        let fremd = Nachricht(von: K.fremdesIphone, nr: 1, zeitMs: 0,
                              inhalt: .willkommen(Willkommen(buchstabe: .c, platz: "Tisch", regieId: K.fremdesIphone)))
        let a = k.verarbeiten(.nachricht(fremd), jetztMs: 50)
        var antwort: [Kennung] = []
        for x in a {
            if case .senden(let ziel, let n) = x, n.inhalt == .tschuess { antwort.append(ziel) }
        }
        #expect(antwort == [K.fremdesIphone])
        #expect(k.willkommen == nil)
        let schritt7 = k.verarbeiten(.zeit, jetztMs: 1000)
        #expect(T.gesendet(schritt7).map(\.art) == [.hallo])

        _ = k.verarbeiten(T.vonRegie(1, .tschuess), jetztMs: 1100)
        #expect(k.abgewiesen)
        let schritt8 = k.verarbeiten(.zeit, jetztMs: 2000)
        #expect(schritt8.isEmpty)
        let schritt9 = k.verarbeiten(.zeit, jetztMs: 9000)
        #expect(schritt9.isEmpty)
    }

    @Test("Kamera: Speicher voll stoppt die eigene Aufnahme; Weiterdrehen wird mit „speicher_voll“ quittiert; danach geht es wieder")
    func speicherVoll() {
        typealias T = KopplungAblaufEinzelTests
        var k = T.bereiteKamera()
        _ = k.verarbeiten(T.befehl(3, .start), jetztMs: 300)
        _ = k.verarbeiten(.eigeneKamera(.gestartet(erstesBildMs: 420, uhrzeit: T.erstesBild)), jetztMs: 420)
        let schritt10 = k.verarbeiten(.eigeneKamera(.fehler(.speicherVoll)), jetztMs: 1000)
        #expect(T.stoppt(schritt10))
        #expect(k.zustand.fehler == "speicher_voll")
        _ = k.verarbeiten(.eigeneKamera(.gestoppt(dauerMs: 580)), jetztMs: 1100)
        let a = k.verarbeiten(T.befehl(4, .fortsetzen), jetztMs: 1500)
        #expect(T.gestartet(a).isEmpty)
        #expect(T.quittungen(a) == [Quittung(zuNr: 4, fehler: "speicher_voll")])
        let schritt11 = k.verarbeiten(.eigeneKamera(.fehlerVorbei), jetztMs: 2000)
        #expect(T.gestartet(schritt11).isEmpty)
        #expect(k.zustand.fehler == nil)
        let schritt12 = k.verarbeiten(T.befehl(5, .fortsetzen), jetztMs: 2500)
        #expect(T.gestartet(schritt12) == ["D13_L01_B_002.mov"])
        // Hitze steht nur im Zustand, die Aufnahme läuft weiter.
        _ = k.verarbeiten(.eigeneKamera(.gestartet(erstesBildMs: 2600, uhrzeit: T.erstesBild)), jetztMs: 2600)
        let schritt13 = k.verarbeiten(.eigeneKamera(.fehler(.hitze)), jetztMs: 3000)
        #expect(!T.stoppt(schritt13))
        #expect(k.nimmtAuf)
        #expect(k.zustand.fehler == "hitze")
    }

    @Test("Kamera: Vorschau nur, wenn sonst nichts geht; höchstens 2 unterwegs, ein Platz wird nach 2 s frei")
    func vorschauVorrang() {
        typealias T = KopplungAblaufEinzelTests
        var k = T.bereiteKamera()
        let clip = K.k(20)
        func stueck(_ s: Int, _ t: Int) -> [Int] {
            T.vorschau(k.verarbeiten(.eigeneKamera(.vorschauFertig(VorschauStueck(clipId: clip, stueck: s))), jetztMs: t))
        }
        let s1 = stueck(1, 1500)
        let s2 = stueck(2, 1600)
        let s3 = stueck(3, 1700)
        #expect(s1 == [1])
        #expect(s2 == [2])
        #expect(s3 == [])
        // 3550: Stück 1 ist frei, aber Zustand und Uhr-Antwort gehen vor.
        let a = k.verarbeiten(T.vonRegie(3, .uhrFrage, zeitMs: 3550), jetztMs: 3550)
        #expect(T.gesendet(a).map(\.art) == [.uhrAntwort, .zustand])
        #expect(T.vorschau(a) == [])
        let schritt14 = k.verarbeiten(.zeit, jetztMs: 3560)
        #expect(T.vorschau(schritt14) == [3])
    }

    @Test("Kamera: „vorschau_nachfordern“ schickt fertige Stücke noch einmal, unbekannte nicht")
    func vorschauNochmal() {
        typealias T = KopplungAblaufEinzelTests
        var k = T.bereiteKamera()
        let clip = K.k(20)
        for (s, t) in [(1, 1500), (2, 1600), (3, 1700)] {
            _ = k.verarbeiten(.eigeneKamera(.vorschauFertig(VorschauStueck(clipId: clip, stueck: s))), jetztMs: t)
        }
        // 3600: der fällige Zustand geht vor; 3610: Stück 3 kommt nach.
        let schritt15a = k.verarbeiten(.zeit, jetztMs: 3600)
        #expect(T.gesendet(schritt15a).map(\.art) == [.zustand])
        #expect(T.vorschau(schritt15a) == [])
        let schritt15 = k.verarbeiten(.zeit, jetztMs: 3610)
        #expect(T.vorschau(schritt15) == [3])
        let nach = Befehl.vorschauNachfordern(VorschauNachfordern(clipId: clip, stuecke: [1, 2, 9]))
        let a = k.verarbeiten(T.befehl(3, nach), jetztMs: 6000)
        #expect(T.quittungen(a) == [Quittung(zuNr: 3)])
        #expect(T.vorschau(a) == [])
        let schritt16 = k.verarbeiten(.zeit, jetztMs: 6010)
        #expect(T.vorschau(schritt16) == [1, 2])
        let schritt17 = k.verarbeiten(.zeit, jetztMs: 9000)
        #expect(T.vorschau(schritt17) == [])
    }

    @Test("Kamera: 15 min ohne Regie nimmt sie weiter auf und meldet weiter ihren Zustand")
    func ohneRegie() {
        typealias T = KopplungAblaufEinzelTests
        var k = T.bereiteKamera()
        _ = k.verarbeiten(T.befehl(3, .start), jetztMs: 300)
        _ = k.verarbeiten(.eigeneKamera(.gestartet(erstesBildMs: 420, uhrzeit: T.erstesBild)), jetztMs: 420)
        var gestoppt = false
        for t in stride(from: 1000, through: 900_000, by: 1000) {
            let schritt = k.verarbeiten(.zeit, jetztMs: t)
            if T.stoppt(schritt) { gestoppt = true }
        }
        #expect(!gestoppt)
        #expect(k.nimmtAuf)
        #expect(k.ausgang.count == 1)
        let schritt18 = k.verarbeiten(.zeit, jetztMs: 902_000)
        let zustandDabei = T.gesendet(schritt18).contains(where: { $0.art == .zustand })
        #expect(zustandDabei)
    }

    @Test("Kamera: falsche Version → trennen, Hinweis, danach still")
    func kameraFalscheVersion() {
        var k = KopplungAblaufEinzelTests.kamera()
        let a = k.verarbeiten(.leitungsFehler(von: K.regie, .versionPasstNicht(2)), jetztMs: 0)
        #expect(a == [.trennen(K.regie), .hinweis("Version passt nicht (2) · App auf beiden Geräten aktualisieren")])
        #expect(k.abgewiesen)
        let schritt19 = k.verarbeiten(.zeit, jetztMs: 1000)
        #expect(schritt19.isEmpty)
    }

    // MARK: Regie

    @Test("Regie: „hallo“ → „willkommen“ mit Buchstabe und „Gerät da“; dasselbe „hallo“ noch einmal → nur „willkommen“")
    func regieHallo() {
        typealias T = KopplungAblaufEinzelTests
        var r = T.regie()
        let a = r.verarbeiten(T.vonB(1, .hallo(T.hallo), zeitMs: 50), jetztMs: 0)
        let w = T.an(a).filter { $0.art == .willkommen }
        #expect(w.map(\.inhalt) == [.willkommen(Willkommen(buchstabe: .b, platz: GeraeteListe.vorgabePlatz(.b),
                                                           regieId: K.regie))])
        #expect(T.ereignisse(a).map(\.art) == [.geraetDa])
        #expect(r.buchstabe(K.b) == .b)
        let b = r.verarbeiten(T.vonB(1, .hallo(T.hallo), zeitMs: 50), jetztMs: 300)
        #expect(T.an(b).filter { $0.art == .willkommen }.count == 1)
        #expect(T.ereignisse(b).isEmpty)
        #expect(r.protokoll.filter { $0.art == .geraetDa }.count == 1)
    }

    @Test("Regie: neues „hallo“ derselben Kennung (App neu gestartet) → „vorbereiten“ mit neuer nr, noch einmal „Gerät da“")
    func regieNeustartErkannt() throws {
        typealias T = KopplungAblaufEinzelTests
        var r = T.regie()
        _ = r.verarbeiten(T.vonB(1, .hallo(T.hallo), zeitMs: 50), jetztMs: 0)
        let v = T.befehle(r.verarbeiten(.bedienung(.bereitOeffnen(KopplungSim.vorbereiten)), jetztMs: 100))
        let erste = try #require(v.first)
        _ = r.verarbeiten(T.vonB(2, .quittung(Quittung(zuNr: erste.nr))), jetztMs: 150)
        #expect(r.kamera(K.b)?.vorbereitet == true)

        let a = r.verarbeiten(T.vonB(1, .hallo(T.hallo), zeitMs: 9000), jetztMs: 1000)
        let neu = T.befehle(a)
        #expect(neu.map(\.inhalt) == [.befehl(.vorbereiten(KopplungSim.vorbereiten))])
        #expect(neu.first.map { $0.nr != erste.nr } == true)
        #expect(r.kamera(K.b)?.vorbereitet == false)
        #expect(r.protokoll.filter { $0.art == .geraetDa }.count == 2)
        #expect(r.buchstabe(K.b) == .b)
    }

    @Test("Regie: 5 s ohne Nachricht → „Gerät weg“ mit seit_ms, Anzeige „B nicht erreichbar · nimmt weiter auf“")
    func regieWegNachFuenf() throws {
        typealias T = KopplungAblaufEinzelTests
        var r = T.regie()
        _ = r.verarbeiten(T.vonB(1, .hallo(T.hallo), zeitMs: 50), jetztMs: 0)
        _ = r.verarbeiten(.bedienung(.bereitOeffnen(KopplungSim.vorbereiten)), jetztMs: 1000)
        _ = r.verarbeiten(.bedienung(.drehenStarten(countdownMs: 0)), jetztMs: 1500)
        _ = r.verarbeiten(T.vonB(2, T.zustand(nimmtAuf: true)), jetztMs: 2000)
        let schritt20 = r.verarbeiten(.zeit, jetztMs: 6999)
        #expect(T.ereignisse(schritt20).isEmpty)
        #expect(r.istDa(K.b) == true)
        #expect(r.anzeige(K.b) == nil)
        let schritt21 = r.verarbeiten(.zeit, jetztMs: 7000)
        let weg = try #require(T.ereignisse(schritt21).first)
        #expect(weg.art == .geraetWeg)
        #expect(weg.betroffenesGeraet == K.b)
        #expect(weg.zeitMs == 5500)
        #expect(weg.daten[DatenSchluessel.seitMs]?.ganzzahl == 500)
        #expect(r.istDa(K.b) == false)
        #expect(r.anzeige(K.b) == "B nicht erreichbar · nimmt weiter auf")
        // Solange es weg ist, gehen keine Nachrichten an das Gerät.
        let schritt22 = r.verarbeiten(.zeit, jetztMs: 9000)
        #expect(T.an(schritt22).isEmpty)
    }

    @Test("Regie: ein Befehl ohne Quittung geht bei 0, 300 ms, 1 s, 2 s, 4 s, 6 s, immer mit derselben nr")
    func regieWiederholt() {
        typealias T = KopplungAblaufEinzelTests
        var r = T.regie()
        _ = r.verarbeiten(T.vonB(1, .hallo(T.hallo), zeitMs: 50), jetztMs: 0)
        var zeiten: [Int] = []
        var nummern: Set<Int> = []
        func merken(_ a: [RegieAufgabe], _ t: Int) {
            for n in T.befehle(a) {
                zeiten.append(t)
                nummern.insert(n.nr)
            }
        }
        merken(r.verarbeiten(.bedienung(.bereitOeffnen(KopplungSim.vorbereiten)), jetztMs: 1000), 1000)
        for t in stride(from: 1100, through: 7900, by: 100) {
            // B lebt (Zustand jede Sekunde), quittiert aber nicht.
            let e: RegieEingabe = t % 1000 == 500 ? T.vonB(t, T.zustand(nimmtAuf: false)) : .zeit
            merken(r.verarbeiten(e, jetztMs: t), t)
        }
        #expect(zeiten == [1000, 1300, 2000, 3000, 5000, 7000])
        #expect(nummern.count == 1)
        #expect(r.befehleWiederholt(K.b) == 5)
    }

    @Test("Regie: nach Weg und Wiederkommen geht nur der jetzige Stand (Weiterdrehen), nicht die Pause dazwischen")
    func regieNurJetzigerStand() throws {
        typealias T = KopplungAblaufEinzelTests
        var r = T.regie()
        _ = r.verarbeiten(T.vonB(1, .hallo(T.hallo), zeitMs: 50), jetztMs: 0)
        let schritt23 = r.verarbeiten(.bedienung(.bereitOeffnen(KopplungSim.vorbereiten)), jetztMs: 100)
        let v = try #require(T.befehle(schritt23).first)
        _ = r.verarbeiten(T.vonB(2, .quittung(Quittung(zuNr: v.nr))), jetztMs: 200)
        let schritt24 = r.verarbeiten(.bedienung(.drehenStarten(countdownMs: 0)), jetztMs: 300)
        let s = try #require(T.befehle(schritt24).first)
        #expect(s.inhalt == .befehl(.start))
        _ = r.verarbeiten(T.vonB(3, .quittung(Quittung(zuNr: s.nr))), jetztMs: 350)
        _ = r.verarbeiten(.zeit, jetztMs: 5400)
        #expect(r.istDa(K.b) == false)
        let schritt25 = r.verarbeiten(.bedienung(.pause), jetztMs: 6000)
        #expect(T.befehle(schritt25).isEmpty)
        let schritt26 = r.verarbeiten(.bedienung(.fortsetzen), jetztMs: 7000)
        #expect(T.befehle(schritt26).isEmpty)
        let wieder = r.verarbeiten(T.vonB(4, T.zustand(nimmtAuf: true)), jetztMs: 8000)
        #expect(T.befehle(wieder).map(\.inhalt) == [.befehl(.fortsetzen)])
        #expect(T.ereignisse(wieder).map(\.art) == [.geraetDa])
        #expect(r.istDa(K.b) == true)
    }

    @Test("Regie: Ton-Marke nur an erreichbare Kameras; eine verpasste wird nicht nachgeholt")
    func regieTonMarke() throws {
        typealias T = KopplungAblaufEinzelTests
        var r = T.regie()
        _ = r.verarbeiten(T.vonB(1, .hallo(T.hallo), zeitMs: 50), jetztMs: 0)
        let schritt27 = r.verarbeiten(.bedienung(.bereitOeffnen(KopplungSim.vorbereiten)), jetztMs: 100)
        let v = try #require(T.befehle(schritt27).first)
        _ = r.verarbeiten(T.vonB(2, .quittung(Quittung(zuNr: v.nr))), jetztMs: 200)
        _ = r.verarbeiten(.zeit, jetztMs: 5300)
        #expect(r.istDa(K.b) == false)
        let marke = r.verarbeiten(.bedienung(.tonMarke), jetztMs: 6000)
        #expect(marke.contains(.piep))
        #expect(T.befehle(marke).isEmpty)
        let wieder = r.verarbeiten(T.vonB(3, T.zustand(nimmtAuf: false)), jetztMs: 7000)
        let tonMarkeNochmal = T.befehle(wieder).contains(where: { $0.inhalt == .befehl(.tonMarke) })
        #expect(!tonMarkeNochmal)
        // Jetzt erreichbar: die nächste Ton-Marke geht.
        let zweite = r.verarbeiten(.bedienung(.tonMarke), jetztMs: 7100)
        #expect(T.befehle(zweite).map(\.inhalt) == [.befehl(.tonMarke)])
    }

    @Test("Regie: Dreh-Zeit 0 ist das Ende des Countdowns; die eigene Kamera startet genau dann")
    func regieNullpunkt() {
        var r = KopplungAblaufEinzelTests.regie()
        #expect(r.regieNullMs == nil)
        #expect(r.drehMs(regieMs: 3000) == 0)
        _ = r.verarbeiten(.bedienung(.bereitOeffnen(KopplungSim.vorbereiten)), jetztMs: 1000)
        _ = r.verarbeiten(.bedienung(.drehenStarten(countdownMs: 3000)), jetztMs: 2000)
        #expect(r.regieNullMs == 5000)
        let schritt28 = r.verarbeiten(.zeit, jetztMs: 4999)
        #expect(!schritt28.contains(.kameraStarten))
        let schritt29 = r.verarbeiten(.zeit, jetztMs: 5000)
        #expect(schritt29.contains(.kameraStarten))
        #expect(r.drehMs(regieMs: 7000) == 2000)
        #expect(r.drehMs(regieMs: 4000) == 0)
        // Ein zweites „Drehen starten“ ändert den Nullpunkt nicht.
        _ = r.verarbeiten(.bedienung(.drehenStarten(countdownMs: 3000)), jetztMs: 8000)
        #expect(r.regieNullMs == 5000)
    }

    @Test("Regie: Uhr fragen – nach dem Finden 8 schnelle Fragen (0 … 1400 ms), dann jede Sekunde; nach Wiederkommen wieder 8")
    func regieUhrFragen() {
        typealias T = KopplungAblaufEinzelTests
        var r = T.regie()
        var zeiten: [Int] = []
        func merken(_ a: [RegieAufgabe], _ t: Int) {
            if T.an(a).contains(where: { $0.art == .uhrFrage }) { zeiten.append(t) }
        }
        merken(r.verarbeiten(T.vonB(1, .hallo(T.hallo), zeitMs: 50), jetztMs: 0), 0)
        for t in stride(from: 100, through: 7900, by: 100) { merken(r.verarbeiten(.zeit, jetztMs: t), t) }
        #expect(r.istDa(K.b) == false)
        merken(r.verarbeiten(T.vonB(2, T.zustand(nimmtAuf: false)), jetztMs: 8000), 8000)
        for t in stride(from: 8100, through: 10_000, by: 100) { merken(r.verarbeiten(.zeit, jetztMs: t), t) }
        let schnell: [Int] = Array(stride(from: 0, through: 1400, by: 200))
        let spaeter: [Int] = schnell.map { $0 + 8000 }
        let erwartet: [Int] = schnell + [2400, 3400, 4400] + spaeter
        #expect(zeiten == erwartet)
    }

    @Test("Regie: Uhr-Antwort mit riesigen Zahlen zählt nicht und bringt nichts zum Absturz")
    func regieKaputteUhrAntwort() throws {
        typealias T = KopplungAblaufEinzelTests
        var r = T.regie()
        let a = r.verarbeiten(T.vonB(1, .hallo(T.hallo), zeitMs: 50), jetztMs: 0)
        let frage = try #require(T.an(a).first { $0.art == .uhrFrage })
        let antwort = UhrAntwort(zuNr: frage.nr, frageZeitMs: frage.zeitMs, empfangenMs: Int.max)
        _ = r.verarbeiten(T.vonB(2, .uhrAntwort(antwort), zeitMs: Int.max), jetztMs: 10)
        #expect(r.kamera(K.b)?.gueltigeMessungen == 0)
        #expect(r.uhrStand(K.b) == nil)
        // Eine gute Antwort auf die nächste Frage zählt.
        let b = r.verarbeiten(.zeit, jetztMs: 200)
        let zweite = try #require(T.an(b).first { $0.art == .uhrFrage })
        let gut = UhrAntwort(zuNr: zweite.nr, frageZeitMs: zweite.zeitMs, empfangenMs: 500_204)
        _ = r.verarbeiten(T.vonB(3, .uhrAntwort(gut), zeitMs: 500_205), jetztMs: 210)
        #expect(r.kamera(K.b)?.gueltigeMessungen == 1)
    }

    @Test("Regie: ein Ereignis oder Clip zweimal → einmal gespeichert, zweimal quittiert")
    func regieDoppelt() {
        typealias T = KopplungAblaufEinzelTests
        var r = T.regie()
        _ = r.verarbeiten(T.vonB(1, .hallo(T.hallo), zeitMs: 50), jetztMs: 0)
        let e = Ereignis(id: K.k(30), drehId: K.dreh, geraetId: K.b, zeitMs: 0, art: .tonMarke,
                         daten: [DatenSchluessel.geraetZeitMs: .ganzzahl(5000)])
        let clip = Clip(id: K.k(20), drehId: K.dreh, geraetId: K.b, dateiname: "D13_L01_B_001.mov",
                        start: T.erstesBild, dauerMs: 60_000)
        var quittiert: [Int] = []
        var gespeichert = 0
        for (t, eingabe) in [(100, T.vonB(2, .ereignis(e))), (200, T.vonB(2, .ereignis(e))),
                             (300, T.vonB(3, .clip(clip))), (400, T.vonB(3, .clip(clip)))] {
            let a = r.verarbeiten(eingabe, jetztMs: t)
            for n in T.an(a) {
                if case .quittung(let q) = n.inhalt { quittiert.append(q.zuNr) }
            }
            for x in a {
                if case .clipSpeichern = x { gespeichert += 1 }
            }
        }
        #expect(quittiert == [2, 2, 3, 3])
        #expect(r.protokoll.filter { $0.id == K.k(30) }.count == 1)
        #expect(r.empfangeneClips.map(\.id) == [K.k(20)])
        #expect(gespeichert == 1)
    }

    @Test("Regie: dritte Kamera → „tschuess“ und Hinweis „… kein Platz frei“; falsche Version → trennen und Hinweis")
    func regieAbweisen() {
        typealias T = KopplungAblaufEinzelTests
        var r = T.regie()
        _ = r.verarbeiten(T.vonB(1, .hallo(T.hallo), zeitMs: 50), jetztMs: 0)
        let c = Nachricht(von: K.c, nr: 1, zeitMs: 60, inhalt: .hallo(Hallo(name: "iPhone 13 Pro Max", geraetArt: .iphone,
                                                                            appVersion: "0.2 (31)")))
        _ = r.verarbeiten(.nachricht(c), jetztMs: 10)
        let dritte = Nachricht(von: K.k(5), nr: 1, zeitMs: 70, inhalt: .hallo(Hallo(name: "iPhone 15", geraetArt: .iphone,
                                                                                   appVersion: "0.2 (31)")))
        let a = r.verarbeiten(.nachricht(dritte), jetztMs: 20)
        #expect(T.an(a, K.k(5)).map(\.inhalt) == [.tschuess])
        #expect(a.contains(.hinweis("iPhone 15: kein Platz frei")))
        #expect(r.kameraIds == [K.b, K.c])
        #expect(r.liste.count == 3)

        let v = r.verarbeiten(.leitungsFehler(von: K.c, .versionPasstNicht(2)), jetztMs: 30)
        #expect(v.contains(.trennen(K.c)))
        #expect(v.contains(.hinweis("Version passt nicht (2) · App auf beiden Geräten aktualisieren")))
    }

    // MARK: Gemeinsame Hilfen

    @Test("Wiederholung: 0, 300 ms, 1 s, 2 s, dann alle 2 s")
    func wiederholung() {
        var w = Wiederholung(startMs: 1000)
        var zeiten: [Int] = []
        for _ in 0..<7 {
            zeiten.append(w.faelligMs)
            w.gesendet()
        }
        #expect(zeiten == [1000, 1300, 2000, 3000, 5000, 7000, 9000])
    }

    @Test("Kennungen in Tests: feste Folge mit Präfix")
    func kennungFolge() {
        var q = KennungQuelle.folge(0x0D)
        let erste = q.neu()
        let zweite = q.neu()
        #expect(erste.text == "0000000d-0000-4000-8000-000000000001")
        #expect(zweite.text == "0000000d-0000-4000-8000-000000000002")
        var z = KennungQuelle.zufall
        let x = z.neu()
        let y = z.neu()
        #expect(x != y)
    }

    @Test("Vorschau: fehlende Stücke und erwartete Zahl je Clip-Länge")
    func vorschauRechnung() {
        let ohneClip = VorschauStand(clipId: K.k(20), erwartet: nil, erhalten: [1, 3, 5])
        #expect(ohneClip.fehlende == [2, 4])
        let mitClip = VorschauStand(clipId: K.k(20), erwartet: 6, erhalten: [1, 3, 5])
        #expect(mitClip.fehlende == [2, 4, 6])
        #expect(VorschauStand(clipId: K.k(20)).fehlende == [])
        #expect(KopplungTakt.erwarteteStuecke(dauerMs: 0) == 1)
        #expect(KopplungTakt.erwarteteStuecke(dauerMs: 6000) == 1)
        #expect(KopplungTakt.erwarteteStuecke(dauerMs: 6001) == 2)
        #expect(KopplungTakt.erwarteteStuecke(dauerMs: 60_000) == 10)
    }

    @Test("Protokoll der Kopplung: Zeit gekoppelt, Abrisse (auch offen am Ende), Uhr, Wiederholungen")
    func protokollZusammenfassung() {
        let d = K.dreh
        let r = K.regie
        let b = Geraet(id: K.b, name: "B", rolle: .kamera, buchstabe: .b)
        let c = Geraet(id: K.c, name: "C", rolle: .kamera, buchstabe: .c)
        var weg = Ereignis.geraetWeg(id: K.k(41), drehId: d, regieId: r, zeitMs: 40_000, geraet: K.b)
        weg.daten[DatenSchluessel.seitMs] = .ganzzahl(38_000)
        var wegC = Ereignis.geraetWeg(id: K.k(45), drehId: d, regieId: r, zeitMs: 90_000, geraet: K.c)
        wegC.daten[DatenSchluessel.seitMs] = .ganzzahl(88_000)
        var uhr2 = Ereignis.uhrGemessen(id: K.k(44), drehId: d, regieId: r, zeitMs: 75_000, geraet: K.b,
                                        stand: UhrStand(versatzMs: 500_000, genauigkeitMs: 12))
        uhr2.daten[DatenSchluessel.befehleWiederholt] = .ganzzahl(3)
        let ereignisse = [
            Ereignis.geraetDa(id: K.k(40), drehId: d, regieId: r, zeitMs: 2000, geraet: b),
            Ereignis.geraetDa(id: K.k(46), drehId: d, regieId: r, zeitMs: 0, geraet: c),
            Ereignis.uhrGemessen(id: K.k(42), drehId: d, regieId: r, zeitMs: 10_000, geraet: K.b,
                                 stand: UhrStand(versatzMs: 500_000, genauigkeitMs: 8)),
            weg,
            Ereignis.geraetDa(id: K.k(43), drehId: d, regieId: r, zeitMs: 70_000, geraet: b),
            uhr2,
            wegC,
        ]
        let z = KopplungsProtokoll.zusammenfassung(ereignisse, endeMs: 100_000)
        #expect(z.map(\.geraetId) == [K.b, K.c])
        #expect(z.first == KopplungsZusammenfassung(geraetId: K.b, gekoppeltMs: 66_000, abrisse: 1, laengsterAbrissMs: 32_000,
                                                    schlechtesteGenauigkeitMs: 12, befehleWiederholt: 3))
        #expect(z.last == KopplungsZusammenfassung(geraetId: K.c, gekoppeltMs: 88_000, abrisse: 1, laengsterAbrissMs: 12_000,
                                                   schlechtesteGenauigkeitMs: nil, befehleWiederholt: 0))
        if let zb = z.first, let zc = z.last {
            #expect(KopplungsProtokoll.zeile(zb, name: "B")
                == "B: 1 min 6 s gekoppelt · 1 Abriss, 32 s · Uhr auf 12 ms · 3 Befehle wiederholt")
            #expect(KopplungsProtokoll.zeile(zc, name: "C")
                == "C: 1 min 28 s gekoppelt · 1 Abriss, 12 s · Uhr nicht gemessen · 0 Befehle wiederholt")
        }
        #expect(KopplungsProtokoll.zusammenfassung([]) == [])
    }

    @Test("Protokoll der Kopplung: Dauer als Text")
    func dauerText() {
        #expect(KopplungsProtokoll.dauerText(0) == "0 s")
        #expect(KopplungsProtokoll.dauerText(499) == "0 s")
        #expect(KopplungsProtokoll.dauerText(500) == "1 s")
        #expect(KopplungsProtokoll.dauerText(45_000) == "45 s")
        #expect(KopplungsProtokoll.dauerText(130_000) == "2 min 10 s")
        #expect(KopplungsProtokoll.dauerText(3_720_000) == "1 h 02 min")
        #expect(KopplungsProtokoll.dauerText(-5) == "0 s")
    }
}
