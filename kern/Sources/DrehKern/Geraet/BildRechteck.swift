import Foundation

// Auftrag G1 (A6): Gitter, Zebra und Schärfe-Hilfe liegen genau auf dem Bild, nicht auf den schwarzen Rändern.
// Die Vorschau zeigt das Bild eingepasst (ganz sichtbar, Seitenverhältnis bleibt); hier steht, wo es auf der Fläche liegt.
// Die Oberfläche zeichnet nur in dieses Rechteck.

/// Ein Rechteck in Punkten der Fläche (Ursprung oben links).
public struct BildRechteck: Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var breite: Double
    public var hoehe: Double

    public init(x: Double, y: Double, breite: Double, hoehe: Double) {
        self.x = x
        self.y = y
        self.breite = breite
        self.hoehe = hoehe
    }

    /// Seitenverhältnis, wenn die Kamera ihr Format noch nicht gemeldet hat (16 : 9, wie 3840 × 2160).
    public static let standardFormat = KameraFormat(
        breite: KameraFormat.zielBreite, hoehe: KameraFormat.zielHoehe, bildrate: KameraFormat.zielBildrate,
        codec: KameraFormat.zielCodec, istZiel: true)

    /// Das Bild (`bildBreite` × `bildHoehe`) eingepasst und mittig auf der Fläche. Ohne Fläche oder ohne Bild: die ganze Fläche.
    public static func einpassen(bildBreite: Double, bildHoehe: Double, flaecheBreite: Double, flaecheHoehe: Double) -> BildRechteck {
        guard bildBreite > 0, bildHoehe > 0, flaecheBreite > 0, flaecheHoehe > 0 else {
            return BildRechteck(x: 0, y: 0, breite: max(0, flaecheBreite), hoehe: max(0, flaecheHoehe))
        }
        let massstab = min(flaecheBreite / bildBreite, flaecheHoehe / bildHoehe)
        let b = bildBreite * massstab
        let h = bildHoehe * massstab
        return BildRechteck(x: (flaecheBreite - b) / 2, y: (flaecheHoehe - h) / 2, breite: b, hoehe: h)
    }

    /// Das Kamerabild eingepasst: `lage` ist die Lage, in der die Vorschau das Bild zeigt (`KameraAusrichtung.lage(winkel:)`),
    /// das Seitenverhältnis kommt aus dem Format der Kamera (nil oder leer = `standardFormat`).
    public static func einpassen(format: KameraFormat?, lage: KameraLage, flaecheBreite: Double, flaecheHoehe: Double) -> BildRechteck {
        let quelle: KameraFormat
        if let format, format.breite > 0, format.hoehe > 0 {
            quelle = format
        } else {
            quelle = standardFormat
        }
        let groesse = AufnahmeVorgabe(lage: lage).bildgroesse(quelle)
        return einpassen(bildBreite: Double(groesse.breite), bildHoehe: Double(groesse.hoehe),
                         flaecheBreite: flaecheBreite, flaecheHoehe: flaecheHoehe)
    }

    /// Die Linien des Drittel-Gitters in Punkten der Fläche: zwei senkrechte (x) und zwei waagrechte (y).
    public var gitterLinien: (senkrecht: [Double], waagrecht: [Double]) {
        ([x + breite / 3, x + breite * 2 / 3], [y + hoehe / 3, y + hoehe * 2 / 3])
    }

    /// Eine Zelle eines Rasters über dem Bild (Spalte, Zeile ab 0), z. B. für die Zellen von Zebra und Schärfe-Hilfe.
    public func zelle(spalte: Int, zeile: Int, spalten: Int, zeilen: Int) -> BildRechteck {
        guard spalten > 0, zeilen > 0 else { return self }
        let b = breite / Double(spalten)
        let h = hoehe / Double(zeilen)
        return BildRechteck(x: x + Double(spalte) * b, y: y + Double(zeile) * h, breite: b, hoehe: h)
    }
}
