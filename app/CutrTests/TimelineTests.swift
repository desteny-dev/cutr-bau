import SwiftUI
import UIKit
import XCTest
import DrehKern
@testable import Cutr

/// Auftrag TL: die Timeline in einem echten Fenster, mit 40 Abschnitten. Der Test bewegt sie wie ein Finger (`TimelineLauf`, dieselben
/// Aufrufe wie aus `TimelineHuelle`), liest die `[bild]`-Zeile und prüft, dass nichts springt und die Seite beim Bewegen Ruhe hat.
/// Die Bilder je Sekunde gelten für den Simulator; wie flüssig es am iPhone ist, sagt dieselbe Zeile dort im Protokoll.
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

    /// Zeigt die Ansicht in einem eigenen Fenster und gibt die Fläche für die Finger zurück.
    private func zeige(_ ansicht: some View) throws -> (huelle: TimelineHuelle, lauf: TimelineLauf) {
        let szenen = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let szene = try XCTUnwrap(szenen.first, "Die App hat keine Fenster-Szene")
        let neu = UIWindow(windowScene: szene)
        neu.rootViewController = UIHostingController(rootView: ansicht)
        neu.isHidden = false
        fenster = neu
        warte(0.5)
        let huelle = try XCTUnwrap(Self.suche(in: neu), "Keine Timeline im Fenster")
        let lauf = try XCTUnwrap(huelle.lauf)
        XCTAssertTrue(lauf.bereit)
        return (huelle, lauf)
    }

    private static func suche(in ansicht: UIView) -> TimelineHuelle? {
        if let huelle = ansicht as? TimelineHuelle { return huelle }
        for kind in ansicht.subviews {
            if let huelle = suche(in: kind) { return huelle }
        }
        return nil
    }

    private func warte(_ sekunden: Double) {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: sekunden))
    }

    /// Ein Bild lang warten, dann der nächste Schritt des Fingers.
    private func bewege(schritte: Int, _ schritt: (Int) -> Void) {
        for i in 1...schritte {
            schritt(i)
            warte(1.0 / 60)
        }
    }

    /// Schieben mit Schwung: erst mit dem Finger, dann immer langsamer von selbst.
    private func wische(_ lauf: TimelineLauf, um weg: Double) {
        let start = lauf.ausschnitt.versatzPt
        lauf.schiebenBeginnt()
        bewege(schritte: 30) { i in lauf.geschoben(versatz: start + weg * 0.6 * Double(i) / 30) }
        lauf.auslaufBeginnt()
        bewege(schritte: 30) { i in
            let rest = 1 - Double(i) / 30
            lauf.geschoben(versatz: start + weg * (1 - 0.4 * rest * rest))
        }
        lauf.schiebenEndet()
    }

    /// Bilder je Sekunde aus der `[bild]`-Zeile. Die Grenze ist weit: Sie findet eine Timeline, die bei jeder Bewegung alles neu baut,
    /// und stört sich nicht an einem langsamen Mac.
    private func pruefeMessung(_ lauf: TimelineLauf, _ anfang: String) throws {
        let zeile = try XCTUnwrap(lauf.letzteMessung, "Keine [bild]-Zeile")
        print("[bild] \(zeile)")
        XCTAssertTrue(zeile.hasPrefix(anfang + ": "), zeile)
        let zahl = zeile.dropFirst(anfang.count + 2).prefix(while: { $0.isNumber })
        let jeSekunde = try XCTUnwrap(Int(zahl), zeile)
        XCTAssertGreaterThanOrEqual(jeSekunde, 24, zeile)
    }

    // MARK: Tests

    /// Das Beispiel aus dem Auftrag am Stück: wischen, ausgleiten, Szene 2.1 groß ziehen, Abschnitt b antippen, den rechten Strich bis
    /// zum nächsten Satz ziehen.
    func testVierzigAbschnitteWischenVergroessernTippenZiehen() throws {
        let seite = Seite()
        let (huelle, lauf) = try zeige(SeitenAnsicht(seite: seite))
        let reihe = seite.beispiel.reihe()
        XCTAssertEqual(reihe.zeilen[2].count, 40)
        let szene = try XCTUnwrap(reihe.zeilen[1].first { $0.kurz == "2.1" })
        let b = try XCTUnwrap(reihe.zeilen[2].first { $0.kurz == "b" && $0.vonMs > szene.vonMs })

        // Wischen und zurück: Die Seite erfährt nichts, zeichnet sich nicht neu, und am Ende rückt nichts nach.
        let vorher = seite.gezeichnet
        let spanne = seite.beispiel.spanne
        let start = lauf.ausschnitt
        wische(lauf, um: 400)
        try pruefeMessung(lauf, "Schieben Timeline")
        XCTAssertEqual(lauf.ausschnitt.versatzPt, start.versatzPt + 400, accuracy: 0.01)
        warte(0.5)
        XCTAssertEqual(lauf.ausschnitt.versatzPt, start.versatzPt + 400, accuracy: 0.01)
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
        bewege(schritte: 40) { i in
            let finger = x + Double(i) / 2
            lauf.vergroessert(um: 1.02, mitteX: finger)
            XCTAssertEqual(lauf.ausschnitt.x(ms: mitteB), finger, accuracy: 0.5)
        }
        lauf.vergroessernEndet()
        try pruefeMessung(lauf, "Vergrößern Timeline")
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

    /// Im Schnitt läuft der Film unter dem Zeiger in der Mitte: Beim Loslassen stehen Spieler und Maßstab dort, wo die Timeline steht.
    func testSchnittFilmLaeuftUnterDemZeiger() throws {
        let b = SchnittBeispiel.bauen()
        let bearbeitung = SchnittBearbeitung(b.stand)
        let arbeit = SchnittArbeit(
            bearbeitung: bearbeitung, spieler: FilmSpieler(still: bearbeitung.ansicht.film, positionMs: 0), filmOrdner: nil,
            speichern: { _, _ in }, uhr: { SchnittBeispiel.jetzt(0) }, sicherer: nil)
        let ansicht = try XCTUnwrap(arbeit.ansicht)
        let (_, lauf) = try zeige(SchnittTimeline(arbeit: arbeit, ansicht: ansicht).frame(width: 390))
        let vorher = arbeit.zeigerMs
        wische(lauf, um: 60)
        try pruefeMessung(lauf, "Schieben Schnitt")
        warte(0.3)
        XCTAssertGreaterThan(arbeit.zeigerMs, vorher)
        XCTAssertEqual(Double(arbeit.zeigerMs), lauf.ausschnitt.mitteMs, accuracy: 1)

        let mitte = lauf.ausschnitt.breitePt / 2
        lauf.vergroessernBeginnt(mitteX: mitte)
        bewege(schritte: 30) { _ in lauf.vergroessert(um: 1.02, mitteX: mitte) }
        lauf.vergroessernEndet()
        try pruefeMessung(lauf, "Vergrößern Schnitt")
        let gross = lauf.ausschnitt
        warte(0.5)
        XCTAssertEqual(arbeit.massstab.punkteJeSekunde, gross.punkteJeSekunde, accuracy: 0.001)
        XCTAssertEqual(lauf.ausschnitt.versatzPt, gross.versatzPt, accuracy: 1)
    }
}
