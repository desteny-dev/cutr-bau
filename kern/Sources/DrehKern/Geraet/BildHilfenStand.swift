import Foundation

// Auftrag G1 (A6/A7): Was über dem Live-Bild liegt. Die Kamera liefert Helligkeiten in ihrer eigenen Lage (quer, wie der
// Sensor); hier werden daraus die Zellen von Zebra und Schärfe-Hilfe in der Lage der Vorschau (gedreht wie die Vorschau,
// bei der Frontkamera gespiegelt), dazu das Rechteck, in dem das Bild auf der Fläche liegt (`BildRechteck`). Gitter, Zebra
// und Schärfe liegen genau auf diesem Rechteck, nicht auf der ganzen Box. Die Seite zeichnet nur.

public struct BildHilfenStand: Hashable, Sendable {
    /// Das Format der Kamera (Seitenverhältnis); nil = noch nicht gemeldet (`BildRechteck.standardFormat`).
    public var format: KameraFormat?
    /// In welcher Lage die Vorschau das Bild zeigt.
    public var lage: KameraLage
    /// Zu helle Zellen, in der Lage der Vorschau.
    public var zebra: BildHilfenMaske
    /// Zellen mit scharfer Kante, in der Lage der Vorschau.
    public var schaerfe: BildHilfenMaske
    /// Der Satz, wenn die Haltung nicht zum Format passt (`KameraAusrichtung.hinweis`).
    public var hinweis: String?

    public init(format: KameraFormat? = nil, lage: KameraLage, zebra: BildHilfenMaske = .leer,
                schaerfe: BildHilfenMaske = .leer, hinweis: String? = nil) {
        self.format = format
        self.lage = lage
        self.zebra = zebra
        self.schaerfe = schaerfe
        self.hinweis = hinweis
    }

    /// Aus den Masken der Kamera (Lage des Sensors) der Stand für die Vorschau: gedreht um den Winkel der Vorschau,
    /// danach links und rechts getauscht, wenn die Vorschau gespiegelt ist (Frontkamera).
    public static func vorschau(format: KameraFormat?, vorschauWinkel: Int, spiegeln: Bool, zebraRoh: BildHilfenMaske,
                                schaerfeRoh: BildHilfenMaske, hinweis: String?) -> BildHilfenStand {
        let masse = format.flatMap { $0.breite > 0 && $0.hoehe > 0 ? $0 : nil } ?? BildRechteck.standardFormat
        return BildHilfenStand(
            format: format,
            lage: KameraAusrichtung.bildLage(breite: masse.breite, hoehe: masse.hoehe, winkel: vorschauWinkel),
            zebra: fuerVorschau(zebraRoh, winkel: vorschauWinkel, spiegeln: spiegeln),
            schaerfe: fuerVorschau(schaerfeRoh, winkel: vorschauWinkel, spiegeln: spiegeln),
            hinweis: hinweis)
    }

    /// Eine Maske der Kamera in der Lage der Vorschau.
    public static func fuerVorschau(_ maske: BildHilfenMaske, winkel: Int, spiegeln: Bool) -> BildHilfenMaske {
        let gedreht = maske.gedreht(grad: winkel)
        return spiegeln ? gedreht.gespiegelt() : gedreht
    }

    /// Für den Katalog und die Bilder (ohne Kamera): das Testbild des Kerns (`BildHilfenAnalyse.testbild`), ausgewertet wie
    /// ein echtes Bild und gedreht wie die Vorschau in dieser Lage.
    public static func testbild(lage: KameraLage = .hoch) -> BildHilfenStand {
        let probe = BildHilfenAnalyse.testbild()
        return vorschau(
            format: BildRechteck.standardFormat, vorschauWinkel: AufnahmeVorgabe(lage: lage).drehungGrad, spiegeln: false,
            zebraRoh: BildHilfenAnalyse.zebra(probe.hell), schaerfeRoh: BildHilfenAnalyse.schaerfe(probe), hinweis: nil)
    }

    /// Wo das Bild auf einer Fläche liegt (eingepasst, mittig).
    public func bildRechteck(flaecheBreite: Double, flaecheHoehe: Double) -> BildRechteck {
        BildRechteck.einpassen(format: format, lage: lage, flaecheBreite: flaecheBreite, flaecheHoehe: flaecheHoehe)
    }

    /// Die markierten Zellen einer Maske als Rechtecke auf der Fläche (innerhalb von `bild`).
    public static func zellen(_ maske: BildHilfenMaske, in bild: BildRechteck) -> [BildRechteck] {
        var liste: [BildRechteck] = []
        for zeile in 0..<maske.hoehe {
            for spalte in 0..<maske.breite where maske.an(spalte, zeile) {
                liste.append(bild.zelle(spalte: spalte, zeile: zeile, spalten: maske.breite, zeilen: maske.hoehe))
            }
        }
        return liste
    }
}

extension AufnahmeBildHilfe {
    /// Ob für diese Hilfen Bilder der Kamera ausgewertet werden müssen (Zebra und Schärfe; das Gitter braucht keine).
    public static func brauchtBilder(_ aktiv: Set<AufnahmeBildHilfe>) -> Bool {
        aktiv.contains(.zebra) || aktiv.contains(.schaerfe)
    }

    /// Welche Hilfen die Marke im Bild nennt (in der Reihenfolge des Menüs; das Gitter sieht man selbst).
    public static func marke(_ aktiv: Set<AufnahmeBildHilfe>) -> [AufnahmeBildHilfe] {
        allCases.filter { aktiv.contains($0) && $0 != .gitter }
    }
}

extension BildHilfenAnalyse {
    /// Die drei Helligkeiten je Zelle aus dem Helligkeits-Speicher der Kamera: `lesen` liefert das Byte an einer Stelle,
    /// `stellen` kommen aus `abtastStellen`. Rechts daneben ist `+ 1`, darunter `+ zeilenBytes`.
    public static func probe(stellen: [Int], zeilenBytes: Int, spalten: Int = spalten, zeilen: Int = zeilen,
                             lesen: (Int) -> UInt8) -> BildProbe {
        var hell: [UInt8] = []
        var rechts: [UInt8] = []
        var unten: [UInt8] = []
        hell.reserveCapacity(stellen.count)
        rechts.reserveCapacity(stellen.count)
        unten.reserveCapacity(stellen.count)
        for stelle in stellen {
            hell.append(lesen(stelle))
            rechts.append(lesen(stelle + 1))
            unten.append(lesen(stelle + zeilenBytes))
        }
        let anzahl = stellen.count == spalten * zeilen
        let b = anzahl ? spalten : stellen.count
        let h = anzahl ? zeilen : 1
        return BildProbe(hell: LumaRaster(breite: b, hoehe: h, werte: hell),
                         rechts: LumaRaster(breite: b, hoehe: h, werte: rechts),
                         unten: LumaRaster(breite: b, hoehe: h, werte: unten))
    }
}
