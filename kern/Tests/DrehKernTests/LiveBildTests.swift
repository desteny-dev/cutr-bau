import Foundation
import Testing
@testable import DrehKern

// Auftrag VK9: das Live-Bild im Kern. Die Tests (a) bis (m) des Auftrags stehen hier mit ihrem Buchstaben im Namen; dazu kommen
// Einzeltests der Regeln (`LiveBildRegeln`, `LiveBildKamera`) und der Abriss (n).
//
// Zeit: wie in `KopplungsSteuerungTests`: Alle Uhren laufen nur, wenn der Test sie weiterstellt. Das Live-Bild liefert hier der
// Test: In Schritten von 83 ms (ein Bild je Schritt, so schnell wie die Stufe „normal“ es zulässt) ruft er `bildFertig` der
// Kamera und stellt die Bilder zu, die der Bild-Weg der Test-Leitung nach seinem Durchsatz schon durchgelassen hat.
// Erwartete Zahlen stehen fest im Test oder kommen aus dem Code selbst; Zeiten und Zähler vergleiche ich mit Grenzen.

/// Sammelt die Bilder, die die Regie zeigt (so, wie die App sie bekommt).
actor BildSammler {
    struct Eintrag: Sendable {
        let geraet: Kennung
        let bytes: Int
        let breite: Int
        let hoehe: Int
    }

    private var liste: [Eintrag] = []

    func dazu(_ geraet: Kennung, _ daten: Data, _ breite: Int, _ hoehe: Int) {
        liste.append(Eintrag(geraet: geraet, bytes: daten.count, breite: breite, hoehe: hoehe))
    }

    func lesen() -> [Eintrag] { liste }

    func zahl(_ geraet: Kennung) -> Int { liste.filter { $0.geraet == geraet }.count }
}

/// Sammelt die Aufträge „Bilder liefern, Stufe …“, die der Kern der App einer Kamera gibt.
actor AuftragSammler {
    private var liste: [LiveAuftrag] = []

    func dazu(_ auftrag: LiveAuftrag) { liste.append(auftrag) }

    func lesen() -> [LiveAuftrag] { liste }
}

/// Die kleinste Leitung, die nur die Pflicht erfüllt: keinen eigenen Bild-Weg (die Vorgabe von `bildSenden` gilt).
struct LeitungOhneBildWeg: Leitung {
    let eigeneId: Kennung
    let meldungen: AsyncStream<LeitungsMeldung>

    init(eigeneId: Kennung) {
        self.eigeneId = eigeneId
        self.meldungen = AsyncStream<LeitungsMeldung> { _ in }
    }

    func anzeigen(name: String) async throws {}
    func suchen() async throws {}
    func stoppen() async {}
    func neuerCode() async throws -> KoppelCode { throw LeitungsFehler.nichtGefunden }
    func koppeln(mit gegenstelle: Gegenstelle, code: String, strecke: Strecke) async throws {}
    func verbinden(mit gegenstelle: Gegenstelle, strecke: Strecke) async throws {}
    func senden(_ nachricht: Nachricht, an gegenstelle: Gegenstelle, strecke: Strecke) async throws {}
    func trennen(_ gegenstelle: Gegenstelle, strecke: Strecke) async {}
    func gekoppelte() async -> [Gegenstelle] { [] }
    func vergessen(_ gegenstelle: Gegenstelle) async {}
}

extension KopplungsSpiel {
    static let bildSchrittMs = 83
    static let bildBreite = 480
    static let bildHoehe = 270

    /// `ms` lang liefert die App der Kameras Bilder (je Schritt eins, `bytes` groß); alles andere (Ticks, Zustände) läuft mit.
    func bilderLiefern(_ kameras: [SpielKamera], ms: Int, bytes: Int = 15_000, schritt: Int = KopplungsSpiel.bildSchrittMs) async {
        var rest = ms
        while rest > 0 {
            let s = min(schritt, rest)
            rest -= s
            await vor(s, schritt: s)
            for k in kameras {
                await k.steuerung.bildFertig(daten: Data(count: bytes), breite: KopplungsSpiel.bildBreite,
                                             hoehe: KopplungsSpiel.bildHoehe, aufnahmeMs: k.uhr.lesen())
                k.leitung.bilderZustellen()
            }
            await ruhe()
        }
    }

    /// Dasselbe für eine Kamera.
    func bilderLiefern(_ k: SpielKamera, ms: Int, bytes: Int = 15_000) async {
        await bilderLiefern([k], ms: ms, bytes: bytes)
    }

    /// Die Regie-Zeile einer Kamera: der Bild-Zustand.
    func bildStand(_ id: Kennung) async -> LiveBildStand? {
        let z = await zeile(id)
        return z?.bild
    }

    /// Ein Bild von Hand, das auf dem Bild-Weg von `k` zur Regie geht (mit den Angaben, die der Test vorgibt).
    @discardableResult
    func bildVonHand(_ k: SpielKamera, nummer: Int?, aufnahmeMs: Int?, live: Bool? = nil, bytes: Int = 100) async -> Bool {
        let angaben = Standbild(breite: KopplungsSpiel.bildBreite, hoehe: KopplungsSpiel.bildHoehe, nummer: nummer,
                                aufnahmeMs: aufnahmeMs, live: live)
        let nachricht = Nachricht(von: k.id, nr: 9_000 + (nummer ?? 0), zeitMs: k.uhr.lesen(), inhalt: .standbild(angaben),
                                  anhang: Data(count: bytes))
        let genommen = await k.leitung.bildSenden(nachricht, an: Gegenstelle(id: Kopplung.regie, name: KopplungsSpiel.regieName))
        k.leitung.bilderZustellen()
        await ruhe()
        return genommen
    }

    /// Der Test-Zustand einer Kamera mit diesen Werten (alles andere gesund).
    static func kameraZustand(akku: Int = 80, laedt: Bool = false, hitze: Hitze = .normal) -> KameraZustand {
        KameraZustand(akkuProzent: akku, laedt: laedt, speicherFreiBytes: 40_000_000_000, hitze: hitze, verloreneBilder: 0,
                      nimmtAuf: false)
    }

    /// 10 s Live-Bild von B bei ausreichendem Durchsatz (Test a).
    func zehnSekundenLive() async {
        await bilderLiefern(b, ms: 10_000)
    }

    /// Wie lange (ms) es dauert, bis B nach „Pause“ der Regie nicht mehr aufnimmt, während B Bilder liefert.
    static func stoppDauer(durchsatz: Int?) async throws -> Int {
        let s = try await KopplungsSpiel.gekoppelt()
        s.b.leitung.bildWegEinstellen(durchsatzBytesProSekunde: durchsatz)
        try await s.teilStarten()
        await s.vor(3000)
        await s.bilderLiefern(s.b, ms: 3000)
        try await s.pause()
        var gewartet = 0
        while gewartet < 3000 {
            let laeuft = await s.nimmtAuf(s.b)
            if !laeuft { break }
            await s.bilderLiefern(s.b, ms: KopplungsSpiel.bildSchrittMs)
            gewartet += KopplungsSpiel.bildSchrittMs
        }
        return gewartet
    }
}

@Suite("Live-Bild (VK9)")
struct LiveBildTests {
    typealias Spiel = KopplungsSpiel

    // MARK: (a) Zehn Sekunden Live-Bild

    @Test("(a) 10 s Live-Bild bei genug Durchsatz: rund 120 Bilder, Zustand live, nichts ausgelassen")
    func zehnSekunden() async throws {
        let s = try await Spiel.gekoppelt()
        // Die Regie hat die erste Kamera gewählt und ihr `live_an` gegeben; B hat den Auftrag „normal“ bekommen.
        let auftraege = await s.b.auftraege.lesen()
        #expect(auftraege.last?.stufe == .normal)
        #expect(auftraege.last?.breite == LiveBildRegeln.breite)

        await s.zehnSekundenLive()

        let gezeigt = await s.bildSammler.zahl(Kopplung.b)
        #expect(gezeigt >= 118)
        #expect(gezeigt <= 122)
        let stand = await s.bildStand(Kopplung.b)
        #expect(stand?.zustand == .live)
        #expect(stand?.satz == nil)
        #expect(stand?.gewaehlt == true)
        #expect(stand?.stufe == .normal)
        let zaehler = await s.b.steuerung.liveZaehler()
        #expect(zaehler.ausgelassen == 0)
        #expect(s.b.leitung.bilderAbgelehnt == 0)
        // C ist nicht gewählt und liefert (hier) nichts.
        let keinC = await s.bildSammler.zahl(Kopplung.c)
        #expect(keinC == 0)
        // Jedes gezeigte Bild ist 15 000 Bytes groß und 480 breit.
        let alle = await s.bildSammler.lesen()
        let allePassen = alle.allSatisfy { $0.bytes == 15_000 && $0.breite == 480 && $0.hoehe == 270 }
        #expect(allePassen)
    }

    // MARK: (b) Zu wenig Durchsatz

    @Test("(b) Durchsatz 60 000 B/s: mehr als die Hälfte der Bilder fällt weg, nach 5 s ist die Stufe sparsam")
    func zuWenigDurchsatz() async throws {
        let s = try await Spiel.gekoppelt()
        s.b.leitung.bildWegEinstellen(durchsatzBytesProSekunde: 60_000)
        await s.bilderLiefern(s.b, ms: 6000)

        let zaehler = await s.b.steuerung.liveZaehler()
        #expect(zaehler.ausgelassen > 0)
        let doppelt = zaehler.ausgelassen * 2
        #expect(doppelt > zaehler.versucht)
        let auftrag = await s.b.steuerung.liveAuftrag()
        #expect(auftrag.stufe == .sparsam)
        #expect(auftrag.breite == LiveBildRegeln.sparsamBreite)
        // Die Regie kennt die Stufe und zeigt das Bild trotzdem.
        let stand = await s.bildStand(Kopplung.b)
        #expect(stand?.stufe == .sparsam)
        let gezeigt = await s.bildSammler.zahl(Kopplung.b)
        #expect(gezeigt > 0)
    }

    @Test("(b) Ein Stopp-Befehl kommt bei belastetem Bild-Weg genauso schnell an wie ohne Live-Bild")
    func stoppBleibtSchnell() async throws {
        let kontrolle = try await Spiel.stoppDauer(durchsatz: nil)
        let belastet = try await Spiel.stoppDauer(durchsatz: 60_000)
        #expect(belastet == kontrolle)
        #expect(belastet < 3000)
    }

    // MARK: (c) Wieder genug Durchsatz

    @Test("(c) Wieder genug Durchsatz: nach 10 s ohne Auslassen ist die Stufe wieder normal")
    func zurueckAufNormal() async throws {
        let s = try await Spiel.gekoppelt()
        s.b.leitung.bildWegEinstellen(durchsatzBytesProSekunde: 60_000)
        await s.bilderLiefern(s.b, ms: 6000)
        let sparsam = await s.b.steuerung.liveAuftrag()
        #expect(sparsam.stufe == .sparsam)

        s.b.leitung.bildWegEinstellen(durchsatzBytesProSekunde: nil)
        await s.bilderLiefern(s.b, ms: 5000)
        let nochSparsam = await s.b.steuerung.liveAuftrag()
        #expect(nochSparsam.stufe == .sparsam)

        await s.bilderLiefern(s.b, ms: 5600)
        let normal = await s.b.steuerung.liveAuftrag()
        #expect(normal.stufe == .normal)
        #expect(normal.breite == LiveBildRegeln.breite)
        let aufgetragen = await s.b.auftraege.lesen()
        #expect(aufgetragen.last?.stufe == .normal)
    }

    // MARK: (d) Umschalten

    @Test("(d) Umschalten auf C: B bekommt live_aus (dann ein Standbild je Sekunde), danach C live_an; nie zwei live")
    func umschalten() async throws {
        let s = try await Spiel.gekoppelt()
        await s.bilderLiefern(s.b, ms: 1000)

        await s.regie.liveWaehlen(Kopplung.c)
        await s.ruhe()
        await s.vor(1000)

        // B: nur noch Standbild. C: Live-Bild.
        let aufB = await s.b.auftraege.lesen()
        let aufC = await s.c.auftraege.lesen()
        #expect(aufB.last?.stufe == .nurStandbild)
        #expect(aufC.last?.stufe == .normal)

        // Reihenfolge: das live_aus an B steht vor dem live_an an C (die Regie nummert ihre Nachrichten der Reihe nach).
        var nrAus: Int?
        for m in s.b.leitung.meldungsProtokoll() {
            if case .nachricht(_, _, let n) = m, case .befehl(let befehl) = n.inhalt, befehl == .liveAus { nrAus = n.nr }
        }
        var nrAn: Int?
        for m in s.c.leitung.meldungsProtokoll() {
            if case .nachricht(_, _, let n) = m, case .befehl(let befehl) = n.inhalt, befehl == .liveAn { nrAn = n.nr }
        }
        let aus = try #require(nrAus)
        let an = try #require(nrAn)
        #expect(aus < an)

        // Beide liefern vier Sekunden Bilder: B ein Standbild je Sekunde (nicht live), C zwölf je Sekunde.
        let bVorher = s.regieLeitung.bilderAngekommen.filter { $0.von == Kopplung.b }.count
        let cVorher = await s.bildSammler.zahl(Kopplung.c)
        await s.bilderLiefern([s.b, s.c], ms: 4000)
        let bAlle = s.regieLeitung.bilderAngekommen.filter { $0.von == Kopplung.b }
        let bNeu = Array(bAlle.dropFirst(bVorher))
        #expect(bNeu.count >= 3)
        #expect(bNeu.count <= 4)
        let jedesNichtLive = bNeu.allSatisfy { n in
            if case .standbild(let sb) = n.inhalt { return sb.live == false }
            return false
        }
        #expect(jedesNichtLive)
        let cJetzt = await s.bildSammler.zahl(Kopplung.c)
        let cNeu = cJetzt - cVorher
        #expect(cNeu >= 45)

        let standB = await s.bildStand(Kopplung.b)
        let standC = await s.bildStand(Kopplung.c)
        #expect(standB?.zustand == .standbild)
        #expect(standB?.gewaehlt == false)
        #expect(standC?.zustand == .live)
        #expect(standC?.gewaehlt == true)
        let ansicht = await s.ansicht()
        let gewaehlte = ansicht.geraete.filter { $0.bild?.gewaehlt == true }
        #expect(gewaehlte.count == 1)
        let live = ansicht.geraete.filter { $0.bild?.zustand == .live }
        #expect(live.count == 1)
    }

    // MARK: (e) Hitze

    @Test("(e) Hitze heiß: nur Standbild alle 5 s, Satz „kein Live-Bild: B ist zu heiß.“; wieder normal: das Live-Bild kommt zurück")
    func hitze() async throws {
        let s = try await Spiel.gekoppelt()
        await s.bilderLiefern(s.b, ms: 1000)
        await s.b.kamera.zustandSetzen(Spiel.kameraZustand(hitze: .heiss))
        let basis = s.b.leitung.bilderGenommen
        let basisAngekommen = s.regieLeitung.bilderAngekommen.filter { $0.von == Kopplung.b }.count

        await s.bilderLiefern(s.b, ms: 12_000)
        let auftrag = await s.b.steuerung.liveAuftrag()
        #expect(auftrag.stufe == .nurStandbild)
        #expect(auftrag.grund == .hitze)
        #expect(auftrag.abstandMs == LiveBildRegeln.hitzeStandbildAlleMs)
        let genommen = s.b.leitung.bilderGenommen
        let neueGenommen = genommen - basis
        #expect(neueGenommen == 3)
        let vonB = s.regieLeitung.bilderAngekommen.filter { $0.von == Kopplung.b }
        let neue = vonB.dropFirst(basisAngekommen)
        let zeiten = neue.map { $0.zeitMs }
        #expect(zeiten.count == 3)
        for i in 1..<zeiten.count {
            let abstand = zeiten[i] - zeiten[i - 1]
            #expect(abstand >= 5000)
        }

        let stand = await s.bildStand(Kopplung.b)
        #expect(stand?.zustand == .keinBild)
        #expect(stand?.grund == .hitze)
        #expect(stand?.satz == "kein Live-Bild: B ist zu heiß.")
        #expect(stand?.stufe == .nurStandbild)

        // Wieder normal: Das Live-Bild kommt zurück.
        await s.b.kamera.zustandSetzen(Spiel.kameraZustand(hitze: .normal))
        await s.bilderLiefern(s.b, ms: 3000)
        let wieder = await s.b.steuerung.liveAuftrag()
        #expect(wieder.stufe == .normal)
        #expect(wieder.grund == nil)
        let zurueck = await s.bildStand(Kopplung.b)
        #expect(zurueck?.zustand == .live)
        #expect(zurueck?.satz == nil)
    }

    // MARK: (f) Akku

    @Test("(f) Akku 8 % ohne Ladekabel: kein Live-Bild mit dem Akku-Satz; mit Ladekabel bleibt das Live-Bild")
    func akku() async throws {
        let ohne = try await Spiel.gekoppelt()
        await ohne.bilderLiefern(ohne.b, ms: 1000)
        await ohne.b.kamera.zustandSetzen(Spiel.kameraZustand(akku: 8, laedt: false))
        let vorher = ohne.b.leitung.bilderGenommen
        await ohne.bilderLiefern(ohne.b, ms: 4000)
        let auftrag = await ohne.b.steuerung.liveAuftrag()
        #expect(auftrag.stufe == .aus)
        #expect(auftrag.grund == .akku)
        #expect(auftrag.an == false)
        #expect(ohne.b.leitung.bilderGenommen == vorher)
        let stand = await ohne.bildStand(Kopplung.b)
        #expect(stand?.zustand == .keinBild)
        #expect(stand?.grund == .akku)
        #expect(stand?.satz == "kein Live-Bild: Akku von B ist fast leer.")
        let zeile = await ohne.zeile(Kopplung.b)
        #expect(zeile?.zustand?.liveStufe == .aus)
        #expect(zeile?.zustand?.liveGrund == .akku)

        let mit = try await Spiel.gekoppelt()
        await mit.bilderLiefern(mit.b, ms: 1000)
        await mit.b.kamera.zustandSetzen(Spiel.kameraZustand(akku: 8, laedt: true))
        await mit.bilderLiefern(mit.b, ms: 4000)
        let weiter = await mit.b.steuerung.liveAuftrag()
        #expect(weiter.stufe == .normal)
        let live = await mit.bildStand(Kopplung.b)
        #expect(live?.zustand == .live)
        #expect(live?.satz == nil)
    }

    // MARK: (g) Der Bild-Weg reißt, die Aufnahme nicht

    @Test("(g) Bild-Weg 4 s weg: nach 3 s „Bild von B steht seit 3 s.“, B nimmt weiter auf, danach wieder live")
    func bildWegWeg() async throws {
        let s = try await Spiel.gekoppelt()
        try await s.teilStarten()
        await s.vor(3000)
        await s.bilderLiefern(s.b, ms: 1000)
        let live = await s.bildStand(Kopplung.b)
        #expect(live?.zustand == .live)

        s.b.leitung.bildWegUnterbrochen = true
        await s.bilderLiefern(s.b, ms: 3100)
        let steht = await s.bildStand(Kopplung.b)
        #expect(steht?.zustand == .steht)
        #expect(steht?.satz == "Bild von B steht seit 3 s.")
        let nimmtAuf = await s.nimmtAuf(s.b)
        #expect(nimmtAuf)
        let kb = await s.b.steuerung.ansicht()
        #expect(kb.verbunden)

        await s.bilderLiefern(s.b, ms: 900)
        s.b.leitung.bildWegUnterbrochen = false
        await s.bilderLiefern(s.b, ms: 1000)
        let wieder = await s.bildStand(Kopplung.b)
        #expect(wieder?.zustand == .live)
        #expect(wieder?.satz == nil)
        let weiterAuf = await s.nimmtAuf(s.b)
        #expect(weiterAuf)
    }

    // MARK: (h) Ein altes Bild kommt zu spät

    @Test("(h) Bild 41 nach Bild 42 fällt weg, die Regie zeigt es nicht")
    func zuSpaet() async throws {
        let s = try await Spiel.gekoppelt()
        let jetzt = s.b.uhr.lesen()
        await s.bildVonHand(s.b, nummer: 42, aufnahmeMs: jetzt)
        let nachEins = await s.bildSammler.zahl(Kopplung.b)
        #expect(nachEins == 1)
        await s.bildVonHand(s.b, nummer: 41, aufnahmeMs: jetzt)
        let nachZwei = await s.bildSammler.zahl(Kopplung.b)
        #expect(nachZwei == 1)
        // Dieselbe Nummer noch einmal gilt auch als zu spät; eine höhere kommt durch.
        await s.bildVonHand(s.b, nummer: 42, aufnahmeMs: jetzt)
        let nachDrei = await s.bildSammler.zahl(Kopplung.b)
        #expect(nachDrei == 1)
        await s.bildVonHand(s.b, nummer: 43, aufnahmeMs: jetzt)
        let nachVier = await s.bildSammler.zahl(Kopplung.b)
        #expect(nachVier == 2)
        let stand = await s.bildStand(Kopplung.b)
        #expect(stand?.nummer == 43)
    }

    // MARK: (i) Ein Standbild ohne die neuen Angaben

    @Test("(i) Ein Standbild ohne nummer und aufnahme_ms wird gezeigt, ist live und hat kein Alter")
    func ohneNeueAngaben() async throws {
        let s = try await Spiel.gekoppelt()
        await s.bildVonHand(s.b, nummer: nil, aufnahmeMs: nil)
        await s.bildVonHand(s.b, nummer: nil, aufnahmeMs: nil)
        let gezeigt = await s.bildSammler.zahl(Kopplung.b)
        #expect(gezeigt == 2)
        let stand = await s.bildStand(Kopplung.b)
        #expect(stand?.zustand == .live)
        #expect(stand?.alterMs == nil)
        #expect(stand?.nummer == nil)
    }

    // MARK: (j) Die Uhr der Kamera geht vor

    @Test("(j) Uhr der Kamera 2 s vor: das Alter des Bilds stimmt auf 50 ms")
    func alterBeiUhrVersatz() async throws {
        let s = try await Spiel.gekoppelt(versatzB: 2000)
        let aufgenommen = s.b.uhr.lesen() - 120
        await s.bildVonHand(s.b, nummer: 1, aufnahmeMs: aufgenommen)
        let stand = await s.bildStand(Kopplung.b)
        let alter = try #require(stand?.alterMs)
        #expect(alter >= 70)
        #expect(alter <= 170)
        #expect(stand?.zustand == .live)

        // Ein Bild, das über 1 s alt ist, gilt als verzögert.
        await s.bildVonHand(s.b, nummer: 2, aufnahmeMs: s.b.uhr.lesen() - 1500)
        let spaet = await s.bildStand(Kopplung.b)
        #expect(spaet?.zustand == .verzoegert)
        let spaetAlter = try #require(spaet?.alterMs)
        #expect(spaetAlter >= 1450)
        #expect(spaetAlter <= 1550)
    }

    // MARK: (k) Ein zu großes Bild

    @Test("(k) Ein Bild mit 45 000 Bytes wird nicht gesendet; die App bekommt den Auftrag „stärker verkleinern“")
    func zuGross() async throws {
        let s = try await Spiel.gekoppelt()
        let vorher = s.b.leitung.bilderGenommen
        await s.vor(83, schritt: 83)
        await s.b.steuerung.bildFertig(daten: Data(count: 45_000), breite: 480, hoehe: 270, aufnahmeMs: s.b.uhr.lesen())
        await s.ruhe()
        #expect(s.b.leitung.bilderGenommen == vorher)
        #expect(s.b.leitung.bilderAbgelehnt == 0)
        let auftraege = await s.b.auftraege.lesen()
        #expect(auftraege.last?.staerkerVerkleinern == true)
        let zaehler = await s.b.steuerung.liveZaehler()
        #expect(zaehler.zuGross == 1)
        #expect(zaehler.ausgelassen == 0)

        // Ein Bild in der Größe, die erlaubt ist, geht durch.
        await s.vor(83, schritt: 83)
        await s.b.steuerung.bildFertig(daten: Data(count: LiveBildRegeln.hoechstBytes), breite: 480, hoehe: 270,
                                       aufnahmeMs: s.b.uhr.lesen())
        s.b.leitung.bilderZustellen()
        await s.ruhe()
        let erwartet = vorher + 1
        #expect(s.b.leitung.bilderGenommen == erwartet)
    }

    // MARK: (l) Der Zähler

    @Test("(l) Zähler nach (a): 12,0 ± 0,3 Bilder/s, nichts ausgelassen; die Messung passt zum Schema")
    func zaehlerNachA() async throws {
        let s = try await Spiel.gekoppelt()
        await s.zehnSekundenLive()
        let regie = await s.regie.liveZaehler()
        let kamera = await s.b.steuerung.liveZaehler()
        let messung = LiveBildZaehler.messung(regie: regie, kamera: kamera)
        #expect(messung.bilderJeSekunde >= 11.7)
        #expect(messung.bilderJeSekunde <= 12.3)
        #expect(messung.ausgelassen == 0)
        #expect(messung.alterSchlechtesterMs < 200)
        #expect(messung.alterMittelMs <= messung.alterSchlechtesterMs)
        // 15 000 Bytes je Bild, 12 Bilder je Sekunde: rund 180 000 Bytes je Sekunde.
        #expect(messung.bytesJeSekunde > 170_000)
        #expect(messung.bytesJeSekunde < 190_000)
        // Die Zeit je Stufe: fast alles in „normal“.
        let normal = messung.stufenMs["normal"] ?? 0
        #expect(normal >= 9_000)
        #expect(messung.stufenMs["aus"] == 0)
        #expect(messung.stufenMs.count == LiveStufe.allCases.count)

        try Self.passtZumSchema(messung)
    }

    @Test("(l) Zähler nach (b): Es sind Bilder ausgelassen, die Messung passt zum Schema")
    func zaehlerNachB() async throws {
        let s = try await Spiel.gekoppelt()
        s.b.leitung.bildWegEinstellen(durchsatzBytesProSekunde: 60_000)
        await s.bilderLiefern(s.b, ms: 6000)
        let regie = await s.regie.liveZaehler()
        let kamera = await s.b.steuerung.liveZaehler()
        let messung = LiveBildZaehler.messung(regie: regie, kamera: kamera)
        #expect(messung.ausgelassen > 0)
        #expect(messung.ausgelassen == kamera.ausgelassen)
        let sparsam = messung.stufenMs["sparsam"] ?? 0
        #expect(sparsam > 0)
        #expect(messung.bilderJeSekunde < 12.0)
        try Self.passtZumSchema(messung)
    }

    /// Die Messung hat genau die Felder, die die Probe `schema/proben/richtig/messung__live_bild.json` im Block `live_bild` hat
    /// (und dort prüft `node schema/pruefen.mjs` sie gegen `messung.schema.json`).
    static func passtZumSchema(_ messung: LiveBildMessung) throws {
        let wurzel = Beispiele.ordner.deletingLastPathComponent().deletingLastPathComponent()
        let probe = wurzel.appendingPathComponent("schema").appendingPathComponent("proben")
            .appendingPathComponent("richtig").appendingPathComponent("messung__live_bild.json")
        let probeDaten = try Data(contentsOf: probe)
        let probeWurzel = try #require(try JSONSerialization.jsonObject(with: probeDaten) as? [String: Any])
        let erwartet = try #require(probeWurzel["live_bild"] as? [String: Any])

        let kodierer = JSONEncoder()
        let eigene = try kodierer.encode(messung)
        let eigenesObjekt = try #require(try JSONSerialization.jsonObject(with: eigene) as? [String: Any])
        #expect(Set(eigenesObjekt.keys) == Set(erwartet.keys))
        let erwarteteStufen = try #require(erwartet["stufen_ms"] as? [String: Any])
        let eigeneStufen = try #require(eigenesObjekt["stufen_ms"] as? [String: Any])
        #expect(Set(eigeneStufen.keys) == Set(erwarteteStufen.keys))
        // Zurücklesen ergibt dieselbe Messung.
        let zurueck = try JSONDecoder().decode(LiveBildMessung.self, from: eigene)
        #expect(zurueck == messung)
    }

    // MARK: (m) Eine Leitung ohne eigenen Bild-Weg

    @Test("(m) Leitung ohne Bild-Weg: kein Bild, kein Absturz, der Zustand heißt „kein Bild“, die Aufnahme läuft")
    func ohneBildWeg() async throws {
        let s = try await Spiel.gekoppelt()
        s.b.leitung.bildWegFehlt = true
        try await s.teilStarten()
        await s.vor(3000)
        await s.bilderLiefern(s.b, ms: 4000)

        let gezeigt = await s.bildSammler.zahl(Kopplung.b)
        #expect(gezeigt == 0)
        #expect(s.b.leitung.bilderGenommen == 0)
        #expect(s.b.leitung.bilderAbgelehnt > 0)
        let stand = await s.bildStand(Kopplung.b)
        #expect(stand?.zustand == .keinBild)
        #expect(stand?.grund == .kommtNicht)
        #expect(stand?.satz == "kein Live-Bild: Von B kommt kein Bild.")
        let nimmtAuf = await s.nimmtAuf(s.b)
        #expect(nimmtAuf)
    }

    @Test("(m) Die Vorgabe von Leitung.bildSenden lehnt jedes Bild ab")
    func vorgabeLehntAb() async {
        let leitung = LeitungOhneBildWeg(eigeneId: Kopplung.b)
        let nachricht = Nachricht(von: Kopplung.b, nr: 1, zeitMs: 0,
                                  inhalt: .standbild(Standbild(breite: 480, hoehe: 270, nummer: 1)), anhang: Data(count: 10))
        let genommen = await leitung.bildSenden(nachricht, an: Gegenstelle(id: Kopplung.regie, name: "Regie"))
        #expect(genommen == false)
    }

    // MARK: (n) Die Verbindung reißt

    @Test("(n) Die Verbindung reißt: B nimmt weiter auf; die Regie zeigt „steht“, dann „kein Bild“ (B ist nicht verbunden)")
    func abriss() async throws {
        let s = try await Spiel.gekoppelt()
        try await s.teilStarten()
        await s.vor(3000)
        await s.bilderLiefern(s.b, ms: 1000)
        let live = await s.bildStand(Kopplung.b)
        #expect(live?.zustand == .live)

        s.netz.abreissen()
        await s.ruhe()
        await s.vor(3200)
        let mitte = await s.bildStand(Kopplung.b)
        let nichtMehrLive = mitte?.zustand == .steht || mitte?.zustand == .keinBild
        #expect(nichtMehrLive)
        let nimmtAuf = await s.nimmtAuf(s.b)
        #expect(nimmtAuf)

        await s.vor(3000)
        let spaet = await s.bildStand(Kopplung.b)
        #expect(spaet?.zustand == .keinBild)
        #expect(spaet?.grund == .nichtVerbunden)
        #expect(spaet?.satz == "kein Live-Bild: B ist nicht verbunden.")
        let weiterAuf = await s.nimmtAuf(s.b)
        #expect(weiterAuf)
    }

    // MARK: Die Regeln einzeln

    @Test("Die Stufe aus Wunsch, Hitze und Akku")
    func stufenRegel() {
        func stufe(wunsch: Bool = true, sparsam: Bool = false, hitze: Hitze = .normal, fehler: String? = nil, akku: Int = 80,
                   laedt: Bool = false) -> LiveStufe {
            LiveBildRegeln.stufe(wunsch: wunsch, sparsam: sparsam, hitze: hitze, fehler: fehler, akkuProzent: akku, laedt: laedt).stufe
        }
        func grund(hitze: Hitze = .normal, fehler: String? = nil, akku: Int = 80, laedt: Bool = false) -> LiveGrund? {
            LiveBildRegeln.stufe(wunsch: true, sparsam: false, hitze: hitze, fehler: fehler, akkuProzent: akku, laedt: laedt).grund
        }
        #expect(stufe() == .normal)
        #expect(stufe(sparsam: true) == .sparsam)
        #expect(stufe(wunsch: false) == .nurStandbild)
        #expect(stufe(hitze: .warm) == .normal)
        #expect(stufe(hitze: .heiss) == .nurStandbild)
        #expect(grund(hitze: .heiss) == .hitze)
        #expect(stufe(fehler: KameraFehler.hitze.rawValue) == .aus)
        #expect(grund(fehler: KameraFehler.hitze.rawValue) == .hitze)
        #expect(stufe(akku: 8) == .aus)
        #expect(grund(akku: 8) == .akku)
        #expect(stufe(akku: 8, laedt: true) == .normal)
        #expect(stufe(akku: 10) == .normal)
        #expect(stufe(akku: 9) == .aus)
        #expect(stufe(wunsch: false, akku: 5) == .aus)
    }

    @Test("Der Abstand und die Breite je Stufe")
    func stufenWerte() {
        #expect(LiveBildRegeln.abstandMs(.normal, grund: nil) == 83)
        #expect(LiveBildRegeln.abstandMs(.sparsam, grund: nil) == 166)
        #expect(LiveBildRegeln.abstandMs(.nurStandbild, grund: nil) == 1000)
        #expect(LiveBildRegeln.abstandMs(.nurStandbild, grund: .hitze) == 5000)
        #expect(LiveBildRegeln.abstandMs(.aus, grund: nil) == nil)
        #expect(LiveBildRegeln.breite(.normal) == 480)
        #expect(LiveBildRegeln.breite(.sparsam) == 320)
        #expect(LiveBildRegeln.breite(.aus) == 0)
        #expect(LiveStufe.nurStandbild.rawValue == "nur_standbild")
        #expect(LiveStufe.normal.istLive)
        #expect(LiveStufe.sparsam.istLive)
        #expect(LiveStufe.nurStandbild.istLive == false)
        #expect(LiveStufe.aus.istLive == false)
    }

    @Test("Die Sätze des Live-Bilds")
    func saetze() {
        #expect(LiveBildSaetze.steht(.b, sekunden: 5) == "Bild von B steht seit 5 s.")
        #expect(LiveBildSaetze.grund(.hitze, .b) == "B ist zu heiß.")
        #expect(LiveBildSaetze.grund(.akku, .c) == "Akku von C ist fast leer.")
        #expect(LiveBildSaetze.grund(.nichtVerbunden, .b) == "B ist nicht verbunden.")
        #expect(LiveBildSaetze.grund(.wartet, .b) == nil)
        #expect(LiveBildSaetze.keinBild(.hitze, .b) == "kein Live-Bild: B ist zu heiß.")
        #expect(LiveBildSaetze.keinBild(.wartet, .b) == nil)
    }

    @Test("Der Bild-Zustand der Regie: live, verzögert, steht, kein Bild, Standbild")
    func zustandAusLage() {
        func lage(gewaehlt: Bool = true, da: Bool = true, letztes: Int? = 10_000, alter: Int? = 100,
                  zustand: GeraetZustand? = nil, liveSeit: Int? = 1000) -> LiveBildLage {
            LiveBildLage(buchstabe: .b, gewaehlt: gewaehlt, da: da, zustand: zustand, letztesBildMs: letztes, alterMs: alter,
                         nummer: 7, liveSeitMs: liveSeit)
        }
        #expect(LiveBildRegeln.stand(lage(), jetztMs: 10_200).zustand == .live)
        #expect(LiveBildRegeln.stand(lage(alter: 1000), jetztMs: 10_200).zustand == .live)
        #expect(LiveBildRegeln.stand(lage(alter: 1001), jetztMs: 10_200).zustand == .verzoegert)
        #expect(LiveBildRegeln.stand(lage(), jetztMs: 12_999).zustand == .live)
        let steht = LiveBildRegeln.stand(lage(), jetztMs: 15_000)
        #expect(steht.zustand == .steht)
        #expect(steht.satz == "Bild von B steht seit 5 s.")
        let weg = LiveBildRegeln.stand(lage(da: false), jetztMs: 10_200)
        #expect(weg.zustand == .keinBild)
        #expect(weg.grund == .nichtVerbunden)
        #expect(weg.satz == "kein Live-Bild: B ist nicht verbunden.")
        let still = LiveBildRegeln.stand(lage(gewaehlt: false), jetztMs: 10_200)
        #expect(still.zustand == .standbild)
        #expect(still.gewaehlt == false)
        let ohneBild = LiveBildRegeln.stand(lage(gewaehlt: false, letztes: nil, alter: nil), jetztMs: 10_200)
        #expect(ohneBild.zustand == .keinBild)
        #expect(ohneBild.satz == nil)
        let wartet = LiveBildRegeln.stand(lage(letztes: nil, alter: nil, liveSeit: 9000), jetztMs: 10_200)
        #expect(wartet.zustand == .keinBild)
        #expect(wartet.grund == .wartet)
        #expect(wartet.satz == nil)
        let kommtNicht = LiveBildRegeln.stand(lage(letztes: nil, alter: nil, liveSeit: 6000), jetztMs: 10_200)
        #expect(kommtNicht.grund == .kommtNicht)
        var gebremst = Kopplung.gut(hitze: .heiss)
        gebremst.liveStufe = .nurStandbild
        gebremst.liveGrund = .hitze
        let hitzeStand = LiveBildRegeln.stand(lage(zustand: gebremst), jetztMs: 10_200)
        #expect(hitzeStand.zustand == .keinBild)
        #expect(hitzeStand.satz == "kein Live-Bild: B ist zu heiß.")
        #expect(hitzeStand.stufe == .nurStandbild)
    }

    // MARK: Auslassen und Stufe der Kamera-Seite (ohne Zeitschleife)

    /// Die Kamera-Seite allein: ein Bild je 83 ms, jedes `rhythmus`-te geht durch, die anderen fallen weg (`verworfen`).
    private func lauf(ms: Int, durchgelassen: (Int) -> Bool) -> LiveBildKamera {
        var k = LiveBildKamera()
        k.wunschSetzen(true)
        let werte = Kopplung.gut()
        _ = k.bewerten(jetztMs: 0, werte: werte, fehler: nil)
        var t = 0
        var nr = 0
        while t <= ms {
            _ = k.bewerten(jetztMs: t, werte: werte, fehler: nil)
            let entscheid = k.bildFertig(groesse: 15_000, breite: 480, hoehe: 270, aufnahmeMs: t, jetztMs: t)
            if case .senden = entscheid {
                nr += 1
                if !durchgelassen(nr) { k.verworfen(jetztMs: t) }
            }
            t += 83
        }
        return k
    }

    @Test("Drei von vier Bildern fallen weg (über die Hälfte): nach 5 s ist die Stufe sparsam")
    func dreiViertelWeg() {
        let k = lauf(ms: 5400) { nr in nr % 4 == 0 }
        #expect(k.stufe == .sparsam)
        let doppelt = k.zaehler.ausgelassen * 2
        #expect(doppelt > k.zaehler.versucht)
    }

    @Test("Ein Drittel der Bilder fällt weg (nicht über die Hälfte): die Stufe bleibt normal")
    func einDrittelWeg() {
        let k = lauf(ms: 12_000) { nr in nr % 3 != 0 }
        #expect(k.stufe == .normal)
        #expect(k.zaehler.ausgelassen > 0)
        let doppelt = k.zaehler.ausgelassen * 2
        #expect(doppelt <= k.zaehler.versucht)
    }

    @Test("Nichts fällt weg: die Stufe bleibt normal, und die Nummern zählen lückenlos hoch")
    func nichtsWeg() {
        var k = LiveBildKamera()
        k.wunschSetzen(true)
        let werte = Kopplung.gut()
        _ = k.bewerten(jetztMs: 0, werte: werte, fehler: nil)
        var nummern: [Int] = []
        var t = 0
        while t < 1000 {
            _ = k.bewerten(jetztMs: t, werte: werte, fehler: nil)
            if case .senden(let bild) = k.bildFertig(groesse: 15_000, breite: 480, hoehe: 270, aufnahmeMs: t, jetztMs: t) {
                nummern.append(bild.nummer ?? -1)
                #expect(bild.live == true)
            }
            t += 83
        }
        #expect(k.stufe == .normal)
        #expect(nummern.first == 1)
        let lueckenlos = nummern.enumerated().allSatisfy { $0.element == $0.offset + 1 }
        #expect(lueckenlos)
        // Kommt das Bild früher als der Abstand der Stufe, fällt es weg, ohne zu zählen.
        let zuFrueh = k.bildFertig(groesse: 15_000, breite: 480, hoehe: 270, aufnahmeMs: t, jetztMs: t - 83 + 10)
        #expect(zuFrueh == .nichts)
    }

    @Test("Ein Bild über 30 000 Bytes ist zu groß; die Meldung „stärker verkleinern“ kommt höchstens einmal je Sekunde")
    func zuGrossEinzeln() {
        var k = LiveBildKamera()
        k.wunschSetzen(true)
        _ = k.bewerten(jetztMs: 0, werte: Kopplung.gut(), fehler: nil)
        #expect(k.bildFertig(groesse: 30_001, breite: 480, hoehe: 270, aufnahmeMs: 0, jetztMs: 0) == .zuGross)
        #expect(k.staerkerVerkleinern)
        #expect(k.zaehler.zuGross == 1)
        let erste = k.verkleinernAuftrag(jetztMs: 0)
        #expect(erste?.staerkerVerkleinern == true)
        #expect(k.verkleinernAuftrag(jetztMs: 500) == nil)
        #expect(k.verkleinernAuftrag(jetztMs: 1000)?.staerkerVerkleinern == true)
        var gesendet = false
        if case .senden = k.bildFertig(groesse: 30_000, breite: 480, hoehe: 270, aufnahmeMs: 100, jetztMs: 100) { gesendet = true }
        #expect(gesendet)
    }

    @Test("Ohne Live-Bild-Wunsch meldet die Kamera nichts; die Stufe ist nur Standbild im Abstand von 1 s")
    func ohneWunsch() {
        var k = LiveBildKamera()
        _ = k.bewerten(jetztMs: 0, werte: Kopplung.gut(), fehler: nil)
        #expect(k.meldung == nil)
        #expect(k.stufe == .nurStandbild)
        var erstesLive: Bool?
        if case .senden(let erstes) = k.bildFertig(groesse: 15_000, breite: 480, hoehe: 270, aufnahmeMs: 0, jetztMs: 0) {
            erstesLive = erstes.live
        }
        #expect(erstesLive == false)
        #expect(k.bildFertig(groesse: 15_000, breite: 480, hoehe: 270, aufnahmeMs: 500, jetztMs: 500) == .nichts)
        var nachEinerSekunde = false
        if case .senden = k.bildFertig(groesse: 15_000, breite: 480, hoehe: 270, aufnahmeMs: 1000, jetztMs: 1000) {
            nachEinerSekunde = true
        }
        #expect(nachEinerSekunde)
    }
}
