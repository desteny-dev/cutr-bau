import SwiftUI
import UIKit
import XCTest
import CryptoKit
import DrehKern
@testable import Cutr

/// Auftrag TL: die Timeline in einem echten Fenster, mit 40 Abschnitten. Der Test bewegt sie wie ein Finger (`TimelineLauf`, dieselben
/// Aufrufe wie aus `TimelineHuelle`), liest die `[bild]`-Zeile und prüft, dass nichts springt und die Seite beim Bewegen Ruhe hat.
///
/// Auftrag DN (Nachtrag): Der Mac im Bau-Dienst hat keine Grafikkarte. Darum bekommt eine leere Fläche dieselbe Geste, und gezählt wird die
/// eigene Rechenzeit am Haupt-Faden je Schritt (Kern `SchrittMessung`). Wie flüssig es am iPhone ist, sagt dieselbe `[bild]`-Zeile dort im
/// Protokoll.
@MainActor
final class TimelineTests: XCTestCase {

    /// Die Seite im Kleinen: hält die Spanne und zählt mit, was die Timeline ihr meldet.
    @MainActor
    @Observable
    final class Seite {
        var beispiel = TimelineBeispiel.vierzig
        @ObservationIgnored var getippt: [Kennung] = []
        @ObservationIgnored var gezogen = 0
        @ObservationIgnored var zeiger = 0
        /// So oft hat sich die Seite gezeichnet.
        @ObservationIgnored var gezeichnet = 0

        var aktionen: FilmSeitenAktionen {
            var a = FilmSeitenAktionen()
            a.antippen = { [weak self] id in
                self?.getippt.append(id)
                self?.beispiel.spanne?.antippen(id)
            }
            a.strich = { [weak self] art, ms in
                self?.gezogen += 1
                self?.beispiel.spanne?.strichZiehen(art, zuMs: ms)
            }
            a.zeiger = { [weak self] _ in self?.zeiger += 1 }
            return a
        }
    }

    private struct SeitenAnsicht: View {
        let seite: Seite

        var body: some View {
            seite.gezeichnet += 1
            return DrehTimeline(reihe: seite.beispiel.reihe(), massstab: SchnittMassstab(), aktionen: seite.aktionen)
                .frame(width: 390, height: 146)
        }
    }

    private var fenster: UIWindow?

    override func tearDown() async throws {
        fenster?.isHidden = true
        fenster?.rootViewController = nil
        fenster = nil
    }

    // MARK: Hilfen

    /// Zeigt die Ansicht in einem eigenen Fenster und gibt die Fläche für die Finger zurück. Ein früheres Fenster geht vorher zu.
    private func zeige(_ ansicht: some View) throws -> (huelle: TimelineHuelle, lauf: TimelineLauf) {
        let szenen = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let szene = try XCTUnwrap(szenen.first, "Die App hat keine Fenster-Szene")
        fenster?.isHidden = true
        fenster?.rootViewController = nil
        let neu = UIWindow(windowScene: szene)
        neu.rootViewController = UIHostingController(rootView: ansicht)
        neu.isHidden = false
        fenster = neu
        warte(0.5)
        let huelle = try XCTUnwrap(Self.suche(TimelineHuelle.self, in: neu), "Keine Timeline im Fenster")
        let lauf = try XCTUnwrap(huelle.lauf)
        XCTAssertTrue(lauf.bereit)
        return (huelle, lauf)
    }

    private static func suche<Art: UIView>(_ art: Art.Type, in ansicht: UIView) -> Art? {
        if let treffer = ansicht as? Art { return treffer }
        for kind in ansicht.subviews {
            if let treffer = suche(art, in: kind) { return treffer }
        }
        return nil
    }

    private func warte(_ sekunden: Double) {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: sekunden))
    }

    /// Ein Bild lang warten, dann der nächste Schritt des Fingers. Zurück kommt die Rechenzeit je Schritt: was der Haupt-Faden vom Finger
    /// bis zum fertigen Bild wirklich gearbeitet hat (SwiftUI, Zeichnen, Übergabe). Warten zählt nicht mit.
    @discardableResult
    private func bewege(schritte: Int, _ schritt: (Int) -> Void) -> [Double] {
        (1...schritte).map { i in
            let vorher = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            schritt(i)
            warte(1.0 / 60)
            return Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - vorher) / 1_000_000
        }
    }

    /// Schieben mit Schwung: erst mit dem Finger, dann immer langsamer von selbst.
    @discardableResult
    private func wische(_ lauf: TimelineLauf, um weg: Double) -> [Double] {
        let start = lauf.ausschnitt.versatzPt
        lauf.schiebenBeginnt()
        let finger = bewege(schritte: 30) { i in lauf.geschoben(versatz: start + weg * 0.6 * Double(i) / 30) }
        lauf.auslaufBeginnt()
        let schwung = bewege(schritte: 30) { i in
            let rest = 1 - Double(i) / 30
            lauf.geschoben(versatz: start + weg * (1 - 0.4 * rest * rest))
        }
        lauf.schiebenEndet()
        return finger + schwung
    }

    /// Zwei Finger, die immer gleich stehen.
    private func zoome(_ lauf: TimelineLauf, schritte: Int) -> [Double] {
        let mitte = lauf.ausschnitt.breitePt / 2
        lauf.vergroessernBeginnt(mitteX: mitte)
        let zeiten = bewege(schritte: schritte) { _ in lauf.vergroessert(um: 1.02, mitteX: mitte) }
        lauf.vergroessernEndet()
        return zeiten
    }

    // MARK: Messen

    /// Was eine Geste gekostet hat.
    private struct Messung {
        let name: String
        let jeSekunde: Int
        let zeit: SchrittMessung
    }

    /// Wie viel länger dieser Rechner braucht als ein iPhone. Beide rechnen dieselbe Aufgabe: die Prüfsumme (SHA-256) über 8 MB mit
    /// `CryptoKit`. Das ist fertiger Code von Apple; er läuft im Test-Bau so schnell wie in der fertigen App und misst darum nur
    /// den Rechner. Annahme, am Gerät noch nicht nachgemessen: Das iPhone 13 Pro Max (A15) schafft etwa 2,3 GB je Sekunde, also 3,6 ms.
    /// Eine Prüfsumme sagt nicht alles über eine Oberfläche: Darum zählt ein langsamer Rechner höchstens dreifach.
    private static let langsamer: Double = {
        let daten = Data(repeating: 0x5A, count: 8 * 1_048_576)
        let proben = (0..<9).map { _ in
            let vorher = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            _ = SHA256.hash(data: daten)
            return Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - vorher) / 1_000_000
        }
        return min(SchrittMessung.langsamer(proben: proben, iPhoneMs: 3.6), 3)
    }()

    /// Liest die `[bild]`-Zeile und schreibt alle Zahlen ins Protokoll, bevor eine Grenze gilt.
    private func messung(_ lauf: TimelineLauf, _ name: String, _ zeiten: [Double]) throws -> Messung {
        let zeile = try XCTUnwrap(lauf.letzteMessung, "Keine [bild]-Zeile")
        XCTAssertTrue(zeile.hasPrefix(name + ": "), zeile)
        let zahl = zeile.dropFirst(name.count + 2).prefix(while: { $0.isNumber })
        let jeSekunde = try XCTUnwrap(Int(zahl), zeile)
        var zeit = SchrittMessung(langsamer: Self.langsamer)
        for ms in zeiten { zeit.schritt(ms: ms) }
        print("[bild] \(zeile)")
        print(String(format: "[rechnen] %@: Mittel %.2f ms, langsamstes Zehntel %.2f ms (dieser Rechner braucht %.2f-mal so lang wie das iPhone)",
                     name, zeit.mittelMs, zeit.zehntelMs, Self.langsamer))
        return Messung(name: name, jeSekunde: jeSekunde, zeit: zeit)
    }

    /// Dieselben Gesten auf einer leeren Fläche: Mehr Bilder je Sekunde schafft dieser Rechner nicht.
    private func leereFlaeche(wie a: TimelineAusschnitt, hoehe: CGFloat) throws -> (schieben: Messung, vergroessern: Messung) {
        let leer = TimelineLauf()
        leer.name = "leere Fläche"
        leer.setze(a)
        let (_, lauf) = try zeige(TimelineFlaeche(lauf: leer, bedienung: TimelineBedienung())
            .frame(width: CGFloat(a.breitePt), height: hoehe))
        let schieben = try messung(lauf, "Schieben leere Fläche", wische(lauf, um: 60))
        return (schieben, try messung(lauf, "Vergrößern leere Fläche", zoome(lauf, schritte: 30)))
    }

    /// Mindestens halb so viele Bilder wie die leere Fläche.
    private func pruefeBilder(_ m: Messung, leer: Messung) {
        XCTAssertGreaterThanOrEqual(2 * m.jeSekunde, leer.jeSekunde, "\(m.name): \(m.jeSekunde) B/s, leer \(leer.jeSekunde) B/s")
    }

    /// Im Mittel 4 ms, im langsamsten Zehntel 8 ms, umgerechnet auf das iPhone.
    private func pruefeRechenzeit(_ m: Messung) {
        XCTAssertTrue(m.zeit.haelt, "\(m.name): Mittel \(m.zeit.mittelMs) ms, langsamstes Zehntel \(m.zeit.zehntelMs) ms")
    }

    // MARK: Tests

    /// Das Beispiel aus dem Auftrag am Stück: wischen, ausgleiten, Szene 2.1 groß ziehen, Abschnitt b antippen, den rechten Strich bis
    /// zum nächsten Satz ziehen.
    func testVierzigAbschnitteWischenVergroessernTippenZiehen() throws {
        let seite = Seite()
        let probe = try zeige(SeitenAnsicht(seite: seite))
        let leer = try leereFlaeche(wie: probe.lauf.ausschnitt, hoehe: 146)
        let (huelle, lauf) = try zeige(SeitenAnsicht(seite: seite))
        let brett = try XCTUnwrap(fenster.flatMap { Self.suche(TimelineBrettAnsicht.self, in: $0) }, "Kein Brett im Fenster")
        let reihe = seite.beispiel.reihe()
        XCTAssertEqual(reihe.zeilen[2].count, 40)
        let szene = try XCTUnwrap(reihe.zeilen[1].first { $0.kurz == "2.1" })
        let b = try XCTUnwrap(reihe.zeilen[2].first { $0.kurz == "b" && $0.vonMs > szene.vonMs })

        // Wischen und zurück: Die Seite erfährt nichts, zeichnet sich nicht neu, und am Ende rückt nichts nach.
        let vorher = seite.gezeichnet
        let spanne = seite.beispiel.spanne
        let start = lauf.ausschnitt
        let gezeigt = brett.gezeigt
        let schieben = try messung(lauf, "Schieben Timeline", wische(lauf, um: 400))
        // Das Brett ist wirklich mitgegangen; sonst wäre die Rechenzeit nichts wert.
        XCTAssertGreaterThanOrEqual(brett.gezeigt - gezeigt, 30)
        XCTAssertEqual(lauf.ausschnitt.versatzPt, start.versatzPt + 400, accuracy: 0.01)
        warte(0.5)
        XCTAssertEqual(lauf.ausschnitt.versatzPt, start.versatzPt + 400, accuracy: 0.01)
        wische(lauf, um: -400)
        warte(0.5)
        XCTAssertEqual(lauf.ausschnitt.versatzPt, start.versatzPt, accuracy: 0.01)
        // Derselbe Weg noch einmal: Alles war schon im Bild, also wird keine Schrift mehr gezeichnet, nur bewegt.
        let schriften = TimelineSchrift.gezeichnet
        wische(lauf, um: 400)
        XCTAssertEqual(TimelineSchrift.gezeichnet, schriften)
        wische(lauf, um: -400)
        warte(0.5)
        XCTAssertEqual(lauf.ausschnitt.versatzPt, start.versatzPt, accuracy: 0.01)
        XCTAssertEqual(seite.gezeichnet, vorher)
        XCTAssertTrue(seite.getippt.isEmpty)
        XCTAssertEqual(seite.zeiger, 0)
        XCTAssertEqual(seite.beispiel.spanne, spanne)

        // Vergrößern: Die Stelle zwischen den Fingern bleibt unter ihnen, auch wenn sie wandern.
        let mitteB = Double(b.vonMs + b.bisMs) / 2
        let x = lauf.ausschnitt.x(ms: mitteB)
        lauf.vergroessernBeginnt(mitteX: x)
        let zeiten = bewege(schritte: 40) { i in
            let finger = x + Double(i) / 2
            lauf.vergroessert(um: 1.02, mitteX: finger)
            XCTAssertEqual(lauf.ausschnitt.x(ms: mitteB), finger, accuracy: 0.5)
        }
        lauf.vergroessernEndet()
        let vergroessern = try messung(lauf, "Vergrößern Timeline", zeiten)
        for (m, ohne) in [(schieben, leer.schieben), (vergroessern, leer.vergroessern)] {
            pruefeBilder(m, leer: ohne)
            pruefeRechenzeit(m)
        }
        XCTAssertGreaterThan(lauf.ausschnitt.punkteJeSekunde, 2 * start.punkteJeSekunde)
        XCTAssertEqual(seite.gezeichnet, vorher)
        let gross = lauf.ausschnitt
        warte(0.5)
        XCTAssertEqual(lauf.ausschnitt, gross)

        // Die Rolle für die Finger steht dort, wo die Zeichnung steht: Der nächste Finger beginnt ohne Sprung.
        let rolle = try XCTUnwrap(huelle.subviews.compactMap { $0 as? UIScrollView }.first)
        XCTAssertEqual(Double(rolle.contentOffset.x), gross.versatzPt - gross.minVersatzPt, accuracy: 1)

        // Antippen wählt genau Abschnitt b.
        huelle.bedienung.tipp(CGPoint(x: lauf.ausschnitt.x(ms: mitteB), y: 102))
        warte(0.6)
        XCTAssertEqual(seite.getippt, [b.id])
        XCTAssertEqual(seite.beispiel.spanne?.vonMs, b.vonMs)
        XCTAssertEqual(seite.beispiel.spanne?.bisMs, b.bisMs)

        // Den rechten Strich bis zum nächsten Satz ziehen. Die Seite erfährt es beim Loslassen, danach springt nichts.
        let satz = try XCTUnwrap(seite.beispiel.spanne?.raster.einheiten.first { $0.vonMs == b.bisMs })
        let von = CGPoint(x: lauf.ausschnitt.x(ms: Double(b.bisMs)), y: 131)
        let nach = CGPoint(x: lauf.ausschnitt.x(ms: Double(satz.bisMs)), y: 131)
        XCTAssertTrue(huelle.bedienung.fasstAn(von))
        let vorZug = seite.gezeichnet
        huelle.bedienung.griff(.beginnt, von)
        bewege(schritte: 20) { i in
            let anteil = CGFloat(i) / 20
            huelle.bedienung.griff(.zieht, CGPoint(x: von.x + (nach.x - von.x) * anteil, y: von.y))
        }
        XCTAssertEqual(seite.gezogen, 0)
        XCTAssertEqual(seite.gezeichnet, vorZug)
        let vorLoslassen = lauf.ausschnitt
        huelle.bedienung.griff(.endet, nach)
        warte(0.5)
        XCTAssertEqual(seite.gezogen, 1)
        XCTAssertEqual(seite.beispiel.spanne?.vonMs, b.vonMs)
        XCTAssertEqual(seite.beispiel.spanne?.bisMs, satz.bisMs)
        XCTAssertEqual(lauf.ausschnitt, vorLoslassen)
        XCTAssertEqual(seite.getippt, [b.id])
    }

    /// Liegt der Strich am Bildschirmrand, läuft die Timeline weiter und der Strich mit.
    func testStrichAmRandLaesstDieTimelineWeiterlaufen() throws {
        let seite = Seite()
        let (huelle, lauf) = try zeige(SeitenAnsicht(seite: seite))
        let bis = try XCTUnwrap(seite.beispiel.spanne?.bisMs)
        let von = CGPoint(x: lauf.ausschnitt.x(ms: Double(bis)), y: 131)
        let start = lauf.ausschnitt.versatzPt
        let rand = CGPoint(x: huelle.bounds.width - 6, y: 131)
        huelle.bedienung.griff(.beginnt, von)
        bewege(schritte: 10) { i in
            huelle.bedienung.griff(.zieht, CGPoint(x: von.x + (rand.x - von.x) * CGFloat(i) / 10, y: 131))
        }
        // Der Finger liegt still am Rand.
        warte(0.8)
        XCTAssertGreaterThan(lauf.ausschnitt.versatzPt, start + 20)
        let stelle = lauf.ausschnitt.ms(beiX: Double(rand.x))
        huelle.bedienung.griff(.endet, rand)
        warte(0.5)
        let neu = try XCTUnwrap(seite.beispiel.spanne?.bisMs)
        // Eingerastet am nächsten Satz: Kein Satz der Beispiele ist länger als vier Sekunden.
        XCTAssertEqual(Double(neu), stelle, accuracy: 4_000)
    }

    // MARK: Schnitt (Auftrag SN)

    /// Der Streifen wie auf der Seite: Er bekommt nach jeder Änderung den neuen Film.
    private struct StreifenAnsicht: View {
        let arbeit: SchnittArbeit
        let lauf = TimelineLauf()
        let lage = TimelineLage.streifen(breite: 390, streifen: 84, schrift: 1)

        var body: some View {
            if let inhalt = arbeit.inhalt { SchnittTimeline(arbeit: arbeit, inhalt: inhalt, lauf: lauf, lage: lage) }
        }
    }

    /// Der Film der Soll-Bilder (58 s, sechs Stücke) mit Bildern und Tonkurve, ohne Dateien.
    private func sollArbeit() -> SchnittArbeit {
        let soll = SchnittSollBeispiel.bauen()
        let bearbeitung = SchnittBearbeitung(soll.stand)
        return SchnittArbeit(
            bearbeitung: bearbeitung, spieler: FilmSpieler(still: bearbeitung.ansicht.film, positionMs: 26_000), filmOrdner: nil,
            speichern: { _, _ in }, uhr: { SchnittBeispiel.jetzt(0) }, sicherer: nil, bilder: KatalogBilder.aufnahme,
            pegel: soll.pegel)
    }

    /// Auftrag UE: Bei der Aufnahme wandert der Zeiger in jedem Bild ein Stück. Die Stücke bleiben dabei liegen; erst wenn sich der
    /// Ausschnitt bewegt, werden sie neu gelegt.
    func testNurDerZeigerWandertDieStueckeBleibenLiegen() throws {
        let (_, lauf) = try zeige(SeitenAnsicht(seite: Seite()))
        let brett = try XCTUnwrap(fenster.flatMap { Self.suche(TimelineBrettAnsicht.self, in: $0) }, "Kein Brett im Fenster")
        let ausschnitt = lauf.ausschnitt
        let gezeigt = brett.gezeigt
        let gelegt = brett.gelegt
        XCTAssertGreaterThan(gelegt, 0)
        lauf.zeiger(Int(lauf.zeigerMs) + 2000, gleitet: true, folgt: false)
        warte(0.8)
        XCTAssertEqual(lauf.ausschnitt, ausschnitt)
        XCTAssertGreaterThan(brett.gezeigt, gezeigt)
        XCTAssertEqual(brett.gelegt, gelegt)
        wische(lauf, um: 60)
        XCTAssertGreaterThan(brett.gelegt, gelegt)
    }

    /// Schieben und Vergrößern im Schnitt sind so ruhig wie im Dreh, mit Bildern und Tonkurve; der Zeiger bleibt am Film.
    func testSchnittSchiebenUndVergroessern() throws {
        let arbeit = sollArbeit()
        let probe = try zeige(StreifenAnsicht(arbeit: arbeit))
        let leer = try leereFlaeche(wie: probe.lauf.ausschnitt, hoehe: probe.huelle.bounds.height)
        let (_, lauf) = try zeige(StreifenAnsicht(arbeit: arbeit))
        let brett = try XCTUnwrap(fenster.flatMap { Self.suche(SchnittBrettAnsicht.self, in: $0) }, "Kein Film-Streifen im Fenster")

        // Der Schnitt geht mit dem ganzen Film auf. Vergrößern: Der Film unter den Fingern bleibt stehen.
        let ganz = lauf.ausschnitt
        let mitte = ganz.breitePt / 2
        let msMitte = ganz.ms(beiX: mitte)
        var gezeigt = brett.gezeigt
        let vergroessern = try messung(lauf, "Vergrößern Schnitt", zoome(lauf, schritte: 60))
        XCTAssertGreaterThanOrEqual(brett.gezeigt - gezeigt, 30)
        XCTAssertGreaterThan(lauf.ausschnitt.punkteJeSekunde, 2 * ganz.punkteJeSekunde)
        XCTAssertEqual(lauf.ausschnitt.x(ms: msMitte), mitte, accuracy: 1)
        let gross = lauf.ausschnitt
        warte(0.5)
        XCTAssertEqual(lauf.ausschnitt, gross)

        // Schieben: Am Ende rückt nichts nach, und der Film bleibt, wo er war.
        gezeigt = brett.gezeigt
        let schieben = try messung(lauf, "Schieben Schnitt", wische(lauf, um: 150))
        XCTAssertGreaterThanOrEqual(brett.gezeigt - gezeigt, 30)
        warte(0.5)
        XCTAssertEqual(lauf.ausschnitt.versatzPt, gross.versatzPt + 150, accuracy: 0.01)
        XCTAssertEqual(arbeit.zeigerMs, 26_000)

        // Derselbe Weg noch einmal: Ebenen, die im Bild bleiben, entstehen nicht neu.
        let gebaut = brett.gebaut
        wische(lauf, um: -20)
        XCTAssertLessThanOrEqual(brett.gebaut - gebaut, 4)

        for (m, ohne) in [(vergroessern, leer.vergroessern), (schieben, leer.schieben)] {
            pruefeBilder(m, leer: ohne)
            pruefeRechenzeit(m)
        }
    }

    /// Die rechte Kante eines gewählten Stücks: Der Finger zieht, der Film ändert sich beim Loslassen, eine Änderung.
    func testSchnittKanteZiehen() throws {
        let arbeit = sollArbeit()
        arbeit.waehle(stueck: SchnittSollBeispiel.b, beiMs: 26_000)
        let (huelle, lauf) = try zeige(StreifenAnsicht(arbeit: arbeit))
        let vorher = try XCTUnwrap(arbeit.ansicht?.stueck(teil: SchnittSollBeispiel.b))
        let y = huelle.bounds.midY
        let von = CGPoint(x: lauf.ausschnitt.x(ms: Double(vorher.filmBisMs)), y: y)
        XCTAssertTrue(huelle.bedienung.fasstAn(von), "Kein Griff an der Kante")
        huelle.bedienung.griff(.beginnt, von)
        XCTAssertTrue(arbeit.kanteAktiv)
        // Die Ansicht geht erst nah heran.
        warte(0.6)
        let zeiten = bewege(schritte: 30) { i in huelle.bedienung.griff(.zieht, CGPoint(x: von.x - CGFloat(i) * 2, y: y)) }
        XCTAssertEqual(arbeit.ansicht?.stueck(teil: SchnittSollBeispiel.b)?.dauerMs, vorher.dauerMs)
        XCTAssertLessThan(arbeit.zug?.umMs ?? 0, 0)
        huelle.bedienung.griff(.endet, CGPoint(x: von.x - 60, y: y))
        // Der neue Film entsteht nach dem Loslassen; auf einem langsamen Mac dauert das länger.
        let frist = Date().addingTimeInterval(10)
        while arbeit.kanteOffen, Date() < frist { warte(0.1) }
        XCTAssertFalse(arbeit.kanteOffen)
        // So heißt die Messung einer Kante: „Kante ziehen“ (`TimelineLauf.ziehenBeginnt`) auf dem Streifen „Schnitt“.
        let kante = try messung(lauf, "Kante ziehen Schnitt", zeiten)
        pruefeRechenzeit(kante)
        let nachher = try XCTUnwrap(arbeit.ansicht?.stueck(teil: SchnittSollBeispiel.b))
        XCTAssertLessThan(nachher.dauerMs, vorher.dauerMs)
        XCTAssertEqual(nachher.filmVonMs, vorher.filmVonMs)
    }
}
