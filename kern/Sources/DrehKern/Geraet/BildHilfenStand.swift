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
    /// Ob für diese Hilfen Bilder der Kamera ausgewertet werden müssen (Zu hell und Schärfe; Gitter und Wasserwaage brauchen keine).
    public static func brauchtBilder(_ aktiv: Set<AufnahmeBildHilfe>) -> Bool {
        aktiv.contains(.zebra) || aktiv.contains(.schaerfe)
    }
}
