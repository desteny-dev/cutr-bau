import Foundation

// Auftrag G1 (A7): Zebra (zu hell) und Schärfe-Hilfe (scharfe Kanten) aus dem Kamerabild. Die App liest aus jedem
// Bild der Kamera wenige Helligkeits-Werte (an den Stellen aus `abtastStellen`) und gibt sie hierher; heraus kommt je
// Zelle eines Rasters an oder aus. Die Oberfläche färbt nur die Zellen, die an sind, im Bild-Rechteck (`BildRechteck`).

/// Helligkeit (0 … 255) in einem Raster, Zeile für Zeile von oben links.
public struct LumaRaster: Hashable, Sendable {
    public var breite: Int
    public var hoehe: Int
    public var werte: [UInt8]

    public init(breite: Int, hoehe: Int, werte: [UInt8]) {
        self.breite = breite
        self.hoehe = hoehe
        self.werte = werte
    }

    public func wert(_ x: Int, _ y: Int) -> UInt8 {
        let i = y * breite + x
        return werte.indices.contains(i) ? werte[i] : 0
    }
}

/// Welche Zellen eines Rasters an sind.
public struct BildHilfenMaske: Hashable, Sendable {
    public var breite: Int
    public var hoehe: Int
    public var zellen: [Bool]

    public init(breite: Int, hoehe: Int, zellen: [Bool]) {
        self.breite = breite
        self.hoehe = hoehe
        self.zellen = zellen
    }

    public static let leer = BildHilfenMaske(breite: 0, hoehe: 0, zellen: [])

    public func an(_ x: Int, _ y: Int) -> Bool {
        let i = y * breite + x
        return zellen.indices.contains(i) && zellen[i]
    }

    public var anzahl: Int { zellen.filter { $0 }.count }

    /// Im Uhrzeigersinn gedreht (90, 180, 270 Grad; anderes wird eingerastet), so wie die Vorschau das Bild dreht.
    public func gedreht(grad: Int) -> BildHilfenMaske {
        let w = KameraAusrichtung.einrasten(Double(grad))
        guard w != 0, breite > 0, hoehe > 0 else { return self }
        var neu = self
        for _ in 0..<(w / 90) { neu = neu.vierteldrehung() }
        return neu
    }

    /// Links und rechts getauscht (die Vorschau der Frontkamera ist gespiegelt).
    public func gespiegelt() -> BildHilfenMaske {
        var z = zellen
        for y in 0..<hoehe {
            for x in 0..<breite {
                z[y * breite + x] = an(breite - 1 - x, y)
            }
        }
        return BildHilfenMaske(breite: breite, hoehe: hoehe, zellen: z)
    }

    /// 90 Grad im Uhrzeigersinn: neue Breite = alte Höhe; Zelle (x, y) neu kommt von (y, alteHoehe − 1 − x) alt.
    private func vierteldrehung() -> BildHilfenMaske {
        let nb = hoehe
        let nh = breite
        var z = [Bool](repeating: false, count: nb * nh)
        for y in 0..<nh {
            for x in 0..<nb {
                z[y * nb + x] = an(y, hoehe - 1 - x)
            }
        }
        return BildHilfenMaske(breite: nb, hoehe: nh, zellen: z)
    }
}

/// Die drei Helligkeiten je Zelle: an der Stelle, ein Bildpunkt rechts daneben, ein Bildpunkt darunter.
public struct BildProbe: Hashable, Sendable {
    public var hell: LumaRaster
    public var rechts: LumaRaster
    public var unten: LumaRaster

    public init(hell: LumaRaster, rechts: LumaRaster, unten: LumaRaster) {
        self.hell = hell
        self.rechts = rechts
        self.unten = unten
    }
}

public enum BildHilfenAnalyse {
    /// Raster über dem Kamerabild (quer, wie der Sensor liefert): 48 × 27 Zellen.
    public static let spalten = 48
    public static let zeilen = 27
    /// Zebra: ab dieser Helligkeit (etwa 92 %) gilt eine Stelle als zu hell.
    public static let zebraSchwelle: UInt8 = 235
    /// Schärfe: ab diesem Unterschied zu den Nachbar-Bildpunkten gilt eine Stelle als scharfe Kante.
    public static let schaerfeSchwelle = 40
    /// So oft je Sekunde wird ein Bild ausgewertet (die anderen werden übergangen).
    public static let bilderJeSekunde = 6

    /// Wo im Helligkeits-Speicher der Kamera (eine Ebene, ein Byte je Bildpunkt) die Werte stehen: je Zelle die Stelle
    /// in ihrer Mitte (Zeile für Zeile). Rechts daneben ist `+ 1`, darunter `+ zeilenBytes`; die Stellen lassen dafür Platz.
    public static func abtastStellen(quelleBreite: Int, quelleHoehe: Int, zeilenBytes: Int,
                                     spalten: Int = spalten, zeilen: Int = zeilen) -> [Int] {
        guard quelleBreite > 1, quelleHoehe > 1, spalten > 0, zeilen > 0 else { return [] }
        var liste: [Int] = []
        liste.reserveCapacity(spalten * zeilen)
        for zeile in 0..<zeilen {
            let y = min(quelleHoehe - 2, (2 * zeile + 1) * quelleHoehe / (2 * zeilen))
            for spalte in 0..<spalten {
                let x = min(quelleBreite - 2, (2 * spalte + 1) * quelleBreite / (2 * spalten))
                liste.append(y * zeilenBytes + x)
            }
        }
        return liste
    }

    /// Zellen, die zu hell sind.
    public static func zebra(_ raster: LumaRaster, schwelle: UInt8 = zebraSchwelle) -> BildHilfenMaske {
        BildHilfenMaske(breite: raster.breite, hoehe: raster.hoehe, zellen: raster.werte.map { $0 >= schwelle })
    }

    /// Zellen mit scharfer Kante: der größere Unterschied zum Bildpunkt rechts oder darunter erreicht die Schwelle.
    public static func schaerfe(_ probe: BildProbe, schwelle: Int = schaerfeSchwelle) -> BildHilfenMaske {
        let anzahl = min(probe.hell.werte.count, probe.rechts.werte.count, probe.unten.werte.count)
        var z = [Bool](repeating: false, count: probe.hell.werte.count)
        for i in 0..<anzahl {
            let mitte = Int(probe.hell.werte[i])
            let dx = abs(mitte - Int(probe.rechts.werte[i]))
            let dy = abs(mitte - Int(probe.unten.werte[i]))
            z[i] = max(dx, dy) >= schwelle
        }
        return BildHilfenMaske(breite: probe.hell.breite, hoehe: probe.hell.hoehe, zellen: z)
    }

    /// Das Testbild für den Katalog (ohne Kamera): links ein weicher Verlauf (unscharf, nichts markiert), in der Mitte ein
    /// Schachbrett mit harten Kanten (Schärfe-Hilfe), rechts oben eine fast weiße Fläche (Zebra).
    public static func testbild(spalten: Int = spalten, zeilen: Int = zeilen) -> BildProbe {
        var hell: [UInt8] = []
        var rechts: [UInt8] = []
        var unten: [UInt8] = []
        for y in 0..<zeilen {
            for x in 0..<spalten {
                let drittel = x * 3 / max(1, spalten)
                switch drittel {
                case 0:
                    // weicher Verlauf: Nachbarn fast gleich
                    let v = UInt8(60 + (x * 90) / max(1, spalten / 3))
                    hell.append(v); rechts.append(v &+ 1); unten.append(v)
                case 1:
                    // Schachbrett: harte Kante zum Nachbarn
                    let dunkel = (x / 3 + y / 3) % 2 == 0
                    let v: UInt8 = dunkel ? 50 : 200
                    hell.append(v); rechts.append(dunkel ? 200 : 50); unten.append(v)
                default:
                    // rechts oben fast weiß (Zebra), darunter mittelgrau
                    let v: UInt8 = y < zeilen / 2 ? 245 : 120
                    hell.append(v); rechts.append(v); unten.append(v)
                }
            }
        }
        return BildProbe(hell: LumaRaster(breite: spalten, hoehe: zeilen, werte: hell),
                         rechts: LumaRaster(breite: spalten, hoehe: zeilen, werte: rechts),
                         unten: LumaRaster(breite: spalten, hoehe: zeilen, werte: unten))
    }
}
