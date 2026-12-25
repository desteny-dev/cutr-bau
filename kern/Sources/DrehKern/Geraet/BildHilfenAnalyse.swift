import Foundation

// Auftrag KB: „Schärfe“ (scharfe Kanten leuchten) und „Zu hell“ (Streifen) aus dem Kamerabild.
//
// Vorher verglich die App in jeder Zelle von 80 × 80 Bildpunkten genau einen Bildpunkt mit seinem Nachbarn. Eine Kante traf sie nur
// zufällig, und weil sich auch eine scharfe Kante in 4K über mehrere Bildpunkte verteilt, blieb der Unterschied fast immer unter der
// Schwelle. Jetzt zählt jeder Bildpunkt, und scharf ist nicht „viel Unterschied“, sondern „der Übergang ist kurz“: Der Sprung auf
// kurzer Strecke muss einen großen Teil des ganzen Sprungs ausmachen. Bei einer unscharfen Kante ist er nur ein kleiner Teil,
// egal wie stark der Kontrast ist.
//
// Dieselbe Rechnung läuft in der Kamera, im Katalog über einem Foto und in den Tests.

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
        umgelegt(breite: breite, hoehe: hoehe) { x, y in y * breite + breite - 1 - x }
    }

    /// 90 Grad im Uhrzeigersinn: neue Breite = alte Höhe; Zelle (x, y) neu kommt von (y, alteHoehe − 1 − x) alt.
    private func vierteldrehung() -> BildHilfenMaske {
        umgelegt(breite: hoehe, hoehe: breite) { x, y in (hoehe - 1 - x) * breite + y }
    }

    private func umgelegt(breite nb: Int, hoehe nh: Int, woher: (Int, Int) -> Int) -> BildHilfenMaske {
        guard zellen.count == nb * nh else { return self }
        let neu = zellen.withUnsafeBufferPointer { alt in
            [Bool](unsafeUninitializedCapacity: nb * nh) { ziel, anzahl in
                for y in 0..<nh {
                    for x in 0..<nb { ziel[y * nb + x] = alt[woher(x, y)] }
                }
                anzahl = nb * nh
            }
        }
        return BildHilfenMaske(breite: nb, hoehe: nh, zellen: neu)
    }
}

/// Was ein Kamerabild ergibt, in der Lage des Sensors.
public struct BildHilfenErgebnis: Hashable, Sendable {
    public var zebra: BildHilfenMaske
    public var schaerfe: BildHilfenMaske
}

public enum BildHilfenAnalyse {
    /// So breit wird das Bild zum Rechnen höchstens (4K wird halbiert: das nimmt auch das Rauschen).
    static let rechenBreite = 1920
    /// Bildpunkte des verkleinerten Bildes je Zelle der Maske (1920 → 640 Zellen, feiner als ein Punkt auf dem iPhone).
    static let zelle = 3
    /// Zu hell: ab dieser mittleren Helligkeit (etwa 92 %).
    static let zebraSchwelle = 235
    /// Kleinster Sprung, der als Kante gilt (darunter ist es Rauschen).
    static let kantenSprung = 24
    /// Scharf: Der kurze Sprung ist mindestens dieser Anteil (in Achteln) des ganzen Übergangs.
    static let anteilAchtel = 3
    /// So viele Bildpunkte einer Zelle müssen Kante sein (eine Kante quer durch die Zelle hat drei); weniger ist Rauschen.
    static let treffer = 3
    /// So oft je Sekunde wird ein Bild ausgewertet (die anderen werden übergangen).
    public static let bilderJeSekunde = 15

    /// Wertet die Helligkeits-Ebene aus (ein Byte je Bildpunkt). `vergroesserung` = Zoom in der Linse: Ein vergrößertes Bild hat
    /// auch scharfe Kanten nur breit, darum wächst die Strecke mit.
    public static func auswerten(_ hell: UnsafePointer<UInt8>, breite: Int, hoehe: Int, zeilenBytes: Int,
                                 vergroesserung: Double = 1, zebra: Bool = true, schaerfe: Bool = true) -> BildHilfenErgebnis {
        let k = max(1, (breite + rechenBreite - 1) / rechenBreite)
        let b = breite / k
        let h = hoehe / k
        let spalten = b / zelle
        let zeilen = h / zelle
        let weg = min(6, max(1, Int(vergroesserung.rounded())))
        guard spalten > 0, zeilen > 0, zeilenBytes >= breite, b > 5 * weg, h > 5 * weg, zebra || schaerfe else {
            return BildHilfenErgebnis(zebra: .leer, schaerfe: .leer)
        }
        let klein = UnsafeMutablePointer<UInt8>.allocate(capacity: b * h)
        defer { klein.deallocate() }
        verkleinern(hell, zeilenBytes: zeilenBytes, k: k, nach: klein, breite: b, hoehe: h)

        var ergebnis = BildHilfenErgebnis(zebra: .leer, schaerfe: .leer)
        if zebra {
            ergebnis.zebra = zellen(spalten, zeilen, ab: zebraSchwelle * zelle * zelle) { y, summen in
                let zeile = klein + y * b
                for x in 0..<(spalten * zelle) { summen[x] = zeile[x] }
            }
        }
        if schaerfe {
            ergebnis.schaerfe = zellen(spalten, zeilen, ab: treffer) { y, summen in
                kanten(klein, breite: b, hoehe: h, y: y, weg: weg, nach: summen, anzahl: spalten * zelle)
            }
        }
        return ergebnis
    }

    /// Mittelt k × k Bildpunkte.
    private static func verkleinern(_ q: UnsafePointer<UInt8>, zeilenBytes: Int, k: Int, nach z: UnsafeMutablePointer<UInt8>,
                                    breite: Int, hoehe: Int) {
        for y in 0..<hoehe {
            let ziel = z + y * breite
            let oben = q + y * k * zeilenBytes
            switch k {
            case 1:
                ziel.update(from: oben, count: breite)
            case 2:
                let unten = oben + zeilenBytes
                for x in 0..<breite {
                    let i = x &* 2
                    let summe = UInt16(oben[i]) &+ UInt16(oben[i &+ 1]) &+ UInt16(unten[i]) &+ UInt16(unten[i &+ 1])
                    ziel[x] = UInt8(truncatingIfNeeded: (summe &+ 2) >> 2)
                }
            default:
                for x in 0..<breite {
                    var summe = 0
                    for dy in 0..<k {
                        for dx in 0..<k { summe &+= Int(oben[dy &* zeilenBytes &+ x &* k &+ dx]) }
                    }
                    ziel[x] = UInt8(truncatingIfNeeded: summe / (k * k))
                }
            }
        }
    }

    /// Eine Zeile: 1, wo ein scharfer Übergang nach rechts oder nach unten liegt. Verglichen wird der Sprung über `weg` mit dem
    /// ganzen Übergang über das Fünffache drumherum.
    private static func kanten(_ bild: UnsafeMutablePointer<UInt8>, breite: Int, hoehe: Int, y: Int, weg: Int,
                               nach: UnsafeMutablePointer<UInt8>, anzahl: Int) {
        let rand = 2 * weg
        let bis = min(anzahl, breite - 3 * weg)
        for x in 0..<anzahl { nach[x] = 0 }
        guard bis > rand else { return }
        let zeile = bild + y * breite
        let senkrecht = y >= rand && y + 3 * weg < hoehe
        let schritt = senkrecht ? breite * weg : 0
        let sprung = Int16(kantenSprung)
        let achtel = Int16(anteilAchtel)
        for x in rand..<bis {
            let mitte = zeile + x
            let hier = Int16(mitte[0])
            let kurzX = abs(Int16(mitte[weg]) &- hier)
            let ganzX = abs(Int16(mitte[3 &* weg]) &- Int16(mitte[-2 &* weg]))
            let kurzY = abs(Int16(mitte[schritt]) &- hier)
            let ganzY = abs(Int16(mitte[3 &* schritt]) &- Int16(mitte[-2 &* schritt]))
            let scharfX = (kurzX >= sprung) && (kurzX &* 8 >= ganzX &* achtel)
            let scharfY = (kurzY >= sprung) && (kurzY &* 8 >= ganzY &* achtel)
            nach[x] = scharfX || scharfY ? 1 : 0
        }
    }

    /// Fasst je `zelle` × `zelle` Werte zusammen; an ist eine Zelle, deren Summe `ab` erreicht.
    private static func zellen(_ spalten: Int, _ zeilen: Int, ab: Int,
                               zeile lesen: (Int, UnsafeMutablePointer<UInt8>) -> Void) -> BildHilfenMaske {
        let puffer = UnsafeMutablePointer<UInt8>.allocate(capacity: spalten * zelle)
        let summen = UnsafeMutablePointer<UInt16>.allocate(capacity: spalten)
        defer {
            puffer.deallocate()
            summen.deallocate()
        }
        let grenze = UInt16(ab)
        let an = [Bool](unsafeUninitializedCapacity: spalten * zeilen) { ziel, anzahl in
            for z in 0..<zeilen {
                for s in 0..<spalten { summen[s] = 0 }
                for y in (z * zelle)..<((z + 1) * zelle) {
                    lesen(y, puffer)
                    for s in 0..<spalten {
                        let i = s &* zelle
                        summen[s] &+= UInt16(puffer[i]) &+ UInt16(puffer[i &+ 1]) &+ UInt16(puffer[i &+ 2])
                    }
                }
                for s in 0..<spalten { ziel[z * spalten + s] = summen[s] >= grenze }
            }
            anzahl = spalten * zeilen
        }
        return BildHilfenMaske(breite: spalten, hoehe: zeilen, zellen: an)
    }
}

/// Eine Farbe für das Bild der Hilfen (0 … 255, `deckung` 0 … 1). Die App gibt ihre Farben aus `Werte.swift` herein.
public struct BildHilfenFarbe: Hashable, Sendable {
    public var rot: UInt8
    public var gruen: UInt8
    public var blau: UInt8
    public var deckung: Double

    public init(rot: UInt8, gruen: UInt8, blau: UInt8, deckung: Double = 1) {
        self.rot = rot
        self.gruen = gruen
        self.blau = blau
        self.deckung = deckung
    }

    /// Vier Bytes, mit der Deckung verrechnet (rot zuerst).
    fileprivate var bytes: UInt32 {
        func teil(_ x: UInt8) -> UInt32 { UInt32((Double(x) * deckung).rounded()) }
        return teil(rot) | teil(gruen) << 8 | teil(blau) << 16 | UInt32((255 * deckung).rounded()) << 24
    }
}

/// Das fertige Bild, das über der Vorschau liegt: vier Bytes je Bildpunkt (rot, grün, blau, Deckung; schon verrechnet).
public struct BildHilfenBild: Hashable, Sendable {
    public var breite: Int
    public var hoehe: Int
    public var bytes: [UInt32]

    /// Breite eines Streifens samt Lücke, in Zellen.
    static let streifen = 12

    /// Aus den Masken in der Lage der Vorschau (`BildHilfenStand`); nil = nichts zu zeigen.
    public init?(_ stand: BildHilfenStand, kante: BildHilfenFarbe, zuHell: BildHilfenFarbe) {
        let vorlage = stand.schaerfe.breite > 0 ? stand.schaerfe : stand.zebra
        let b = vorlage.breite
        let h = vorlage.hoehe
        guard b > 2, h > 2 else { return nil }
        let mitKante = stand.schaerfe.zellen.count == b * h
        let mitHell = stand.zebra.zellen.count == b * h
        let kantenBytes = kante.bytes
        let hellBytes = zuHell.bytes
        breite = b
        hoehe = h
        bytes = [UInt32](unsafeUninitializedCapacity: b * h) { ziel, anzahl in
            stand.schaerfe.zellen.withUnsafeBufferPointer { s in
                stand.zebra.zellen.withUnsafeBufferPointer { z in
                    for y in 0..<h {
                        for x in 0..<b {
                            let i = y &* b &+ x
                            var farbe: UInt32 = 0
                            if mitHell, z[i], (x &+ y) % Self.streifen < Self.streifen / 2 { farbe = hellBytes }
                            if mitKante, s[i] { farbe = kantenBytes }
                            ziel[i] = farbe
                        }
                    }
                }
            }
            anzahl = b * h
        }
    }
}
