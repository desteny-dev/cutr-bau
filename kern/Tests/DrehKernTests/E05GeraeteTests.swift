import Foundation
import Testing
@testable import DrehKern

// Auftrag E05: die Seite „Geräte“ im Kern (Regie: `GeraeteRegie`, Kamera: `GeraeteKamera`), zusammen über `TestLeitung`
// (Netz im Speicher), `TestKamera` und Uhren von Hand. Eine Regie, eine Kamera.
//
// Zustände: niemand gekoppelt · koppeln läuft · verbunden · getrennt · wieder da; dazu der Neustart beider Apps.
// Zeit: Die Uhren laufen nur, wenn der Test sie weiterstellt (`vor`); jeder Schritt ruft `tick()` und wartet, bis alle Meldungen
// verarbeitet sind (`ruhe`). Erwartete Zahlen stehen fest im Test oder kommen aus dem Code (Takt, Gültigkeit des Codes).

/// Merkt sich, was die Regie sich merken lassen will (so, wie die App es speichert).
actor GedaechtnisSammler {
    private var stand: [Geraet] = []

    func setzen(_ neu: [Geraet]) { stand = neu }
    func lesen() -> [Geraet] { stand }
}

/// Eine Regie und eine Kamera in einem Netz, mit Uhren von Hand. Beide Apps lassen sich beenden und neu starten.
final class GeraeteSpiel: @unchecked Sendable {
    static let ordner = URL(fileURLWithPath: "/tmp/cutr-geraete-test", isDirectory: true)
    static let regieName = "iPhone 16 Pro"
    static let kameraName = "iPhone 18 Pro Max"

    let netz = TestFunknetz()
    let leitungsUhr = TestLeitungsUhr()
    let regieUhr = HandUhr(100_000)
    let kameraUhr = HandUhr(140_000)
    let regieBund = SpeicherBund()
    let kameraBund = SpeicherBund()
    let gedaechtnis = GedaechtnisSammler()
    let testKamera: TestKamera

    private(set) var regieLeitung: TestLeitung?
    private(set) var regie: GeraeteRegie?
    private(set) var kameraLeitung: TestLeitung?
    private(set) var kamera: GeraeteKamera?

    init() {
        testKamera = TestKamera(ordner: GeraeteSpiel.ordner, uhrMs: kameraUhr.uhr)
    }

    /// Startet die App der Regie (mit dem, was sie sich gemerkt hat).
    func regieStarten() async throws {
        let leitung = TestLeitung(netz: netz, rolle: .regie, id: Kopplung.regie, name: GeraeteSpiel.regieName,
                                  krypto: TestKrypto(seed: 11), bund: regieBund, uhr: leitungsUhr)
        let sammler = gedaechtnis
        let gemerkt = await sammler.lesen()
        let uhr = leitungsUhr
        let r = GeraeteRegie(leitung: leitung, name: GeraeteSpiel.regieName, gedaechtnis: gemerkt, uhrMs: regieUhr.uhr,
                             leitungsUhrMs: { uhr.jetztMs }, eigenerZustand: { GeraeteSpiel.regieZustand },
                             merken: { neu in await sammler.setzen(neu) })
        regieLeitung = leitung
        regie = r
        try await r.starten()
        await ruhe()
    }

    /// Startet die App der Kamera (die Schlüssel bleiben im Bund, wie im Schlüsselbund des iPhones).
    func kameraStarten() async {
        let leitung = TestLeitung(netz: netz, rolle: .kamera, id: Kopplung.b, name: GeraeteSpiel.kameraName,
                                  krypto: TestKrypto(seed: 22), bund: kameraBund, uhr: leitungsUhr)
        let k = GeraeteKamera(leitung: leitung, kamera: testKamera,
                              hallo: Hallo(name: GeraeteSpiel.kameraName, geraetArt: .iphone, appVersion: "0.1 (1)"),
                              uhrMs: kameraUhr.uhr, zeitpunkt: { Zeitpunkt(millisekunden: 1_765_000_000_000) })
        kameraLeitung = leitung
        kamera = k
        await k.starten()
        await ruhe()
    }

    func regieBeenden() async {
        await regie?.schliessen()
        regie = nil
        await ruhe()
    }

    func kameraBeenden() async {
        await kamera?.schliessen()
        kamera = nil
        await ruhe()
    }

    static let regieZustand = GeraetZustand(akkuProzent: 64, laedt: false, speicherFreiBytes: 30_000_000_000,
                                            reichtMinuten: 200, hitze: .normal, lage: .quer, kameraBereit: true,
                                            nimmtAuf: false)

    /// Regie und Kamera laufen; die Kamera hat den Code vom Bildschirm der Regie eingegeben, beide sind verbunden.
    static func gekoppelt() async throws -> GeraeteSpiel {
        let s = GeraeteSpiel()
        try await s.regieStarten()
        await s.kameraStarten()
        try await s.koppeln()
        return s
    }

    /// Der Weg des Nutzers: „Gerät koppeln“ auf der Regie, den gezeigten Code auf der Kamera eingeben.
    func koppeln() async throws {
        await regie?.koppelnBeginnen()
        let code = try #require(await regieAnsicht()?.codeText)
        await kamera?.koppeln(code: code)
        await ruhe()
        await vor(2500)
    }

    // MARK: Zeit

    func ruhe() async {
        var still = 0
        for _ in 0..<3000 {
            if await istRuhig() {
                still += 1
                if still >= 5 { return }
            } else {
                still = 0
            }
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
    }

    private func istRuhig() async -> Bool {
        if let r = regie, let l = regieLeitung {
            let fertig = await r.verarbeiteteMeldungen()
            if fertig != l.meldungsProtokoll().count { return false }
            let frei = await r.sendetNichts()
            if !frei { return false }
        }
        if let k = kamera, let l = kameraLeitung {
            if k.verteilteMeldungen() != l.meldungsProtokoll().count { return false }
            let ruhig = await k.ruhig()
            if !ruhig { return false }
        }
        return true
    }

    func vor(_ ms: Int, schritt: Int = 250) async {
        var rest = ms
        while rest > 0 {
            let s = min(schritt, rest)
            rest -= s
            regieUhr.weiter(s)
            kameraUhr.weiter(s)
            leitungsUhr.vor(s)
            await regie?.tick()
            await kamera?.tick()
            await ruhe()
        }
    }

    // MARK: Lesen

    func regieAnsicht() async -> GeraeteAnsicht? { await regie?.ansicht() }

    func kameraAnsicht() async -> GeraeteKameraAnsicht? { await kamera?.ansicht() }

    /// Die Zeile der Kamera auf der Regie.
    func zeile() async -> GeraeteZeile? {
        let a = await regie?.ansicht()
        return a?.zeilen.first { $0.id == Kopplung.b }
    }
}

@Suite("Seite Geräte (E05)")
struct E05GeraeteTests {

    // MARK: Niemand gekoppelt

    @Test("Niemand gekoppelt: die Regie zeigt nur sich selbst, die Kamera sucht und findet die Regie")
    func niemandGekoppelt() async throws {
        let s = GeraeteSpiel()
        await s.kameraStarten()
        let suchend = try #require(await s.kameraAnsicht())
        #expect(suchend.stand == .sucht)
        #expect(suchend.codeEingabe)
        #expect(suchend.regieName == nil)
        #expect(suchend.buchstabe == nil)

        try await s.regieStarten()
        let a = try #require(await s.regieAnsicht())
        #expect(a.stand == .niemandGekoppelt)
        #expect(a.zeilen.count == 1)
        #expect(a.zeilen.first?.verbindung == .regie)
        #expect(a.zeilen.first?.verbindungText == KopplungsSaetze.regie)
        #expect(a.zeilen.first?.akkuText != AufnahmeSaetze.keinWert)
        #expect(a.kameras.isEmpty)
        #expect(a.codeText == nil)
        #expect(a.codeRestSekunden == nil)

        let k = try #require(await s.kameraAnsicht())
        #expect(k.stand == .regieGefunden)
        #expect(k.regieName == GeraeteSpiel.regieName)
        #expect(k.codeEingabe)
        #expect(k.akkuText != AufnahmeSaetze.keinWert)
    }

    // MARK: Koppeln läuft

    @Test("Koppeln läuft: ein Code mit 6 Ziffern und seinen Sekunden; er läuft ab, dann ist wieder niemand gekoppelt")
    func koppelnLaeuft() async throws {
        let s = GeraeteSpiel()
        try await s.regieStarten()
        await s.regie?.koppelnBeginnen()
        let a = try #require(await s.regieAnsicht())
        #expect(a.stand == .koppelnLaeuft)
        let text = try #require(a.codeText)
        #expect(text.count == 7)
        #expect(text.filter { $0.isNumber }.count == 6)
        #expect(a.codeRestSekunden == KoppelTor.gueltigMs / 1000)

        let vorher = try #require(a.codeRestSekunden)
        await s.vor(1000)
        let nachher = try #require(await s.regieAnsicht()?.codeRestSekunden)
        #expect(vorher - nachher == 1)

        await s.vor(KoppelTor.gueltigMs, schritt: 5000)
        let ab = try #require(await s.regieAnsicht())
        #expect(ab.stand == .niemandGekoppelt)
        #expect(ab.codeText == nil)
    }

    @Test("Abbrechen schließt den Code: der gezeigte gilt nicht mehr")
    func koppelnAbbrechen() async throws {
        let s = GeraeteSpiel()
        try await s.regieStarten()
        await s.kameraStarten()
        await s.regie?.koppelnBeginnen()
        let code = try #require(await s.regieAnsicht()?.codeText)
        await s.regie?.koppelnAbbrechen()
        let a = try #require(await s.regieAnsicht())
        #expect(a.stand == .niemandGekoppelt)
        #expect(a.codeText == nil)

        await s.kamera?.koppeln(code: code)
        await s.ruhe()
        await s.vor(1000)
        let k = try #require(await s.kameraAnsicht())
        #expect(k.stand == .regieGefunden)
        #expect(k.hinweis == KopplungsSaetze.koppelnAbgelehnt(.falsch))
        let r = try #require(await s.regieAnsicht())
        #expect(r.kameras.isEmpty)
    }

    @Test("Falscher Code: die Kamera sagt warum und bleibt beim Code-Feld")
    func falscherCode() async throws {
        let s = GeraeteSpiel()
        try await s.regieStarten()
        await s.kameraStarten()

        await s.kamera?.koppeln(code: "12")
        let kurz = try #require(await s.kameraAnsicht())
        #expect(kurz.hinweis == GeraeteSaetze.codeSechsZiffern)

        await s.regie?.koppelnBeginnen()
        let richtig = try #require(await s.regieAnsicht()?.codeText).filter { $0.isNumber }
        let letzte = try #require(richtig.last?.wholeNumberValue)
        let falsch = String(richtig.dropLast()) + String((letzte + 1) % 10)
        await s.kamera?.koppeln(code: falsch)
        await s.ruhe()
        await s.vor(500)
        let k = try #require(await s.kameraAnsicht())
        #expect(k.stand == .regieGefunden)
        #expect(k.codeEingabe)
        #expect(k.hinweis == KopplungsSaetze.koppelnAbgelehnt(.falsch))
        let r = try #require(await s.regieAnsicht())
        #expect(r.kameras.isEmpty)
    }

    // MARK: Verbunden

    @Test("Verbunden: die Kamera steht mit Buchstabe, Akku und Speicher auf der Regie, die Kamera kennt ihren Buchstaben")
    func verbunden() async throws {
        let s = try await GeraeteSpiel.gekoppelt()
        let a = try #require(await s.regieAnsicht())
        #expect(a.stand == .geraete)
        #expect(a.codeText == nil)
        #expect(a.zeilen.count == 2)
        #expect(a.zeilen.first?.verbindung == .regie)

        let z = try #require(await s.zeile())
        #expect(z.verbindung == .verbunden)
        #expect(z.verbindungText == AufnahmeSaetze.verbunden)
        #expect(z.geraetName == GeraeteSpiel.kameraName)
        #expect(z.akkuText != AufnahmeSaetze.keinWert)
        #expect(z.speicherText != AufnahmeSaetze.keinWert)
        #expect(z.hatWarnung == false)
        #expect(z.name.hasPrefix(z.buchstabe.rawValue))

        let k = try #require(await s.kameraAnsicht())
        #expect(k.stand == .verbunden)
        #expect(k.buchstabe == z.buchstabe)
        #expect(k.name == z.name)
        #expect(k.codeEingabe == false)
        #expect(k.hinweis == nil)
        #expect(k.standText == GeraeteSaetze.kameraStand(.verbunden, regie: GeraeteSpiel.regieName))

        // Die Regie lässt sich die Kamera merken (für den nächsten Start).
        let gemerkt = await s.gedaechtnis.lesen()
        #expect(gemerkt.contains { $0.id == Kopplung.b && $0.buchstabe == z.buchstabe })
    }

    @Test("Akku der Kamera ändert sich: die Regie zeigt den neuen Wert")
    func akkuAendertSich() async throws {
        let s = try await GeraeteSpiel.gekoppelt()
        let vorher = try #require(await s.zeile()).akkuText
        var z = await s.testKamera.zustand()
        z.akkuProzent = z.akkuProzent > 50 ? 12 : 88
        await s.testKamera.zustandSetzen(z)
        await s.vor(KopplungTakt.zustandAlleMs + 500)
        let nachher = try #require(await s.zeile()).akkuText
        #expect(nachher != vorher)
        #expect(nachher.hasPrefix(String(z.akkuProzent) + " %"))
    }

    // MARK: Getrennt und wieder da

    @Test("Getrennt und wieder da: nach 5 s Stille „nicht erreichbar“ mit Warnung, nach der Rückkehr „wieder da“, dann „verbunden“")
    func getrenntUndWiederDa() async throws {
        let s = try await GeraeteSpiel.gekoppelt()
        let buchstabe = try #require(await s.zeile()).buchstabe

        s.netz.abreissen()
        await s.ruhe()
        await s.vor(6000)
        let weg = try #require(await s.zeile())
        #expect(weg.verbindung == .getrennt)
        #expect(weg.verbindungText == AufnahmeSaetze.nichtErreichbar)
        #expect(weg.hatWarnung)
        #expect(weg.buchstabe == buchstabe)
        let kWeg = try #require(await s.kameraAnsicht())
        #expect(kWeg.stand == .getrennt)
        #expect(kWeg.buchstabe == buchstabe)
        #expect(kWeg.standText == KopplungsSaetze.keineVerbindung)

        s.netz.wiederherstellen()
        await s.ruhe()
        await s.vor(1000)
        let da = try #require(await s.zeile())
        #expect(da.verbindung == .wiederDa)
        #expect(da.verbindungText == GeraeteSaetze.verbindung(.wiederDa))
        #expect(da.buchstabe == buchstabe)
        let kDa = try #require(await s.kameraAnsicht())
        #expect(kDa.stand == .wiederDa)

        await s.vor(GeraeteTakt.wiederDaZeigenMs, schritt: 1000)
        let spaeter = try #require(await s.zeile())
        #expect(spaeter.verbindung == .verbunden)
        let kSpaeter = try #require(await s.kameraAnsicht())
        #expect(kSpaeter.stand == .verbunden)
    }

    // MARK: Neustart

    @Test("Kamera-App neu gestartet: verbindet sich ohne Code und behält ihren Buchstaben")
    func kameraNeustart() async throws {
        let s = try await GeraeteSpiel.gekoppelt()
        let buchstabe = try #require(await s.zeile()).buchstabe

        await s.kameraBeenden()
        await s.kameraStarten()
        let gleich = try #require(await s.kameraAnsicht())
        #expect(gleich.codeEingabe == false)

        await s.vor(3000)
        let k = try #require(await s.kameraAnsicht())
        #expect(k.stand == .verbunden)
        #expect(k.buchstabe == buchstabe)
        #expect(k.codeEingabe == false)
        let a = try #require(await s.regieAnsicht())
        #expect(a.kameras.count == 1)
        #expect(a.codeText == nil)
        let z = try #require(await s.zeile())
        #expect(z.buchstabe == buchstabe)
        #expect(z.verbindung == .verbunden || z.verbindung == .wiederDa)
    }

    @Test("Kamera-App startet, solange die Regie noch nicht da ist: sie verbindet sich, sobald die Regie erscheint")
    func kameraVorRegie() async throws {
        let s = try await GeraeteSpiel.gekoppelt()
        let buchstabe = try #require(await s.zeile()).buchstabe
        await s.kameraBeenden()
        await s.regieBeenden()

        await s.kameraStarten()
        await s.vor(GeraeteTakt.verbindenAlleMs + 500)
        let wartet = try #require(await s.kameraAnsicht())
        #expect(wartet.stand == .verbindet)
        #expect(wartet.codeEingabe == false)

        try await s.regieStarten()
        await s.vor(3000)
        let k = try #require(await s.kameraAnsicht())
        #expect(k.stand == .verbunden)
        #expect(k.buchstabe == buchstabe)
        let z = try #require(await s.zeile())
        #expect(z.buchstabe == buchstabe)
    }

    @Test("Regie-App neu gestartet: die Kamera steht sofort mit ihrem Buchstaben da (getrennt), dann „wieder da“")
    func regieNeustart() async throws {
        let s = try await GeraeteSpiel.gekoppelt()
        let buchstabe = try #require(await s.zeile()).buchstabe

        await s.regieBeenden()
        s.netz.abreissen()
        await s.ruhe()
        let kWeg = try #require(await s.kameraAnsicht())
        #expect(kWeg.stand == .getrennt)

        try await s.regieStarten()
        let a = try #require(await s.regieAnsicht())
        #expect(a.stand == .geraete)
        let weg = try #require(await s.zeile())
        #expect(weg.verbindung == .getrennt)
        #expect(weg.buchstabe == buchstabe)

        s.netz.wiederherstellen()
        await s.ruhe()
        await s.vor(1500)
        let da = try #require(await s.zeile())
        #expect(da.verbindung == .wiederDa)
        #expect(da.buchstabe == buchstabe)
        let k = try #require(await s.kameraAnsicht())
        #expect(k.stand == .wiederDa)
        #expect(k.buchstabe == buchstabe)
    }

    // MARK: Bausteine

    @Test("Regie-Ablauf mit bekannten Kameras: sie stehen in der Liste, nicht da, mit ihrem gemerkten Buchstaben")
    func ablaufMitBekannten() throws {
        let gemerkt = [Geraet(id: Kopplung.c, name: "iPhone 13 Pro Max", rolle: .kamera, buchstabe: .c, platz: "weit")]
        let ablauf = RegieAblauf(eigeneId: Kopplung.regie, name: GeraeteSpiel.regieName, drehId: GeraeteRegie.drehId,
                                 gedaechtnis: gemerkt, bekannteKameras: [Kopplung.c, Kopplung.b], jetztMs: 5000)
        #expect(ablauf.kameraIds == [Kopplung.c])
        #expect(ablauf.istDa(Kopplung.c) == false)
        #expect(ablauf.buchstabe(Kopplung.c) == .c)
        #expect(ablauf.anzeige(Kopplung.c) != nil)
        #expect(ablauf.jetztMs == 5000)
        let eintrag = try #require(ablauf.liste.first { $0.id == Kopplung.c })
        #expect(eintrag.platz == "weit")
    }

    @Test("Verteiler: zwei Zweige bekommen dieselben Meldungen; abhängen beendet nur einen; ein später Zweig sieht frühere nicht")
    func verteiler() async throws {
        let netz = TestFunknetz()
        let uhr = TestLeitungsUhr()
        let regie = TestLeitung(netz: netz, rolle: .regie, id: Kopplung.regie, name: GeraeteSpiel.regieName,
                                krypto: TestKrypto(seed: 11), uhr: uhr)
        let kamera = TestLeitung(netz: netz, rolle: .kamera, id: Kopplung.b, name: GeraeteSpiel.kameraName,
                                 krypto: TestKrypto(seed: 22), uhr: uhr)
        let v = LeitungsVerteiler(kamera)
        let eins = v.zweig()
        let zwei = v.zweig()
        #expect(eins.eigeneId == Kopplung.b)

        try await regie.anzeigen(name: GeraeteSpiel.regieName)
        try await eins.suchen()
        var i1 = eins.meldungen.makeAsyncIterator()
        var i2 = zwei.meldungen.makeAsyncIterator()
        let m1 = await i1.next()
        let m2 = await i2.next()
        #expect(m1 == m2)
        if case .gefunden(let g)? = m1 {
            #expect(g.id == Kopplung.regie)
        } else {
            Issue.record("erwartet: gefunden")
        }

        let spaet = v.zweig()
        #expect(spaet.zugestellt() == 0)
        #expect(v.verteilt() >= 1)

        eins.abhaengen()
        let nachAbhaengen = await i1.next()
        #expect(nachAbhaengen == nil)

        await regie.stoppen()
        let m3 = await i2.next()
        if case .verschwunden(let g)? = m3 {
            #expect(g.id == Kopplung.regie)
        } else {
            Issue.record("erwartet: verschwunden")
        }
        #expect(zwei.zugestellt() == 2)
        #expect(spaet.zugestellt() == 1)
    }

    @Test("Sätze: Code in zwei Dreiergruppen, Restzeit als Minuten und Sekunden")
    func saetze() {
        #expect(GeraeteSaetze.codeText("123456") == "123 456")
        #expect(GeraeteSaetze.restText(sekunden: 105) == "noch 1:45")
        #expect(GeraeteSaetze.restText(sekunden: 9) == "noch 0:09")
        #expect(GeraeteSaetze.verbindung(.getrennt) == AufnahmeSaetze.nichtErreichbar)
    }
}
