import Foundation

// Auftrag SN: wo im Schnitt was steht (`plan/soll_schnitt/SCHNITT_SOLL.md`, Bilder s1 bis s6). Bild, Griff, Karte und Leiste kommen aus
// derselben Rechnung wie im Dreh (`DrehAufteilung`), darum springt beim Umschalten nichts. Hier wird nur die Karte aufgeteilt: Übersicht,
// Timeline mit Bildstreifen, zweiter Griff und der Bereich darunter, der allein davon abhängt, was gewählt ist.
//
// Wird es eng, weicht immer in dieser Reihenfolge etwas: der größer gezogene Bildstreifen bis 84 → die Abstände im unteren Bereich → die
// Schrift dort bis zur normalen Größe → der Bildstreifen bis 56. Was dann noch zu lang ist (Text, Takes), rollt in seinem Feld.

/// Was im unteren Bereich steht.
public enum SchnittUnten: Hashable, Sendable {
    /// Nichts ist gewählt: der Film. `sichern`: Die Zeile zum Sichern steht statt Pausen und Text da.
    case nichts(pausen: Bool, sichern: Bool)
    /// Ein Stück mit seinen Werkzeugen und Takes; `kameras`: Es gibt mehrere Kameras zur Wahl.
    case stueck(kameras: Bool)
    /// Eine Kante wird gezogen.
    case kante
    /// Eine Stelle herausnehmen; so hoch sind die Wörter darin.
    case raus(textHoehe: Double)
    /// `dauer`: Der gewählte Übergang hat eine Dauer.
    case uebergang(dauer: Bool)
    case ton
    /// Die Takes groß als Bilder.
    case raster
}

public struct SchnittAufteilung: Hashable, Sendable {
    /// Bild, Zurück, Dreh | Schnitt, Griff, Karte und Leiste: dieselben Plätze wie im Dreh.
    public let dreh: DrehAufteilung
    /// Zeit und Länge unten rechts im Bild.
    public let zeit: BildRechteck
    /// Hier fasst man den Griff unter dem Bild an (über der Karte, damit die Übersicht darunter frei ist).
    public let griffBildTipp: BildRechteck
    /// Der ganze Film in Kapitel-Farben, und wo man seinen Rahmen anfasst.
    public let uebersicht: BildRechteck
    public let uebersichtTipp: BildRechteck
    /// Zeit am Zeiger, Lineal und Bildstreifen.
    public let timeline: BildRechteck
    /// Darin der Bildstreifen (in Punkten des Bildschirms).
    public let streifen: BildRechteck
    public let griffStreifen: BildRechteck
    public let griffStreifenTipp: BildRechteck
    /// Alles unter dem zweiten Griff.
    public let unten: SchnittUntenLage
    public let rueckgaengig: BildRechteck
    public let abspielen: BildRechteck
    public let wiederholen: BildRechteck

    // MARK: Maße der Soll-Bilder

    public static let streifenNormal = 84.0
    public static let streifenMax = 168.0
    static let streifenMin = 56.0
    /// Über dem Streifen (Karte bis Bildstreifen) und darunter bis zum Griff.
    static let ueberStreifen = 70.0
    static let unterStreifen = 20.0
    /// So viel Platz bleibt unten frei, bevor der Streifen größer als 84 sein darf, und so viel immer.
    static let untenBequem = 250.0
    static let untenMin = 176.0
    static let innen = 16.0
    static let uebersichtHoehe = 8.0
    static let tipp = 44.0
    static let schriftHoechstens = 1.45

    /// Wo in der Timeline der Bildstreifen beginnt.
    public static let streifenAb = 34.0

    static func streifenHoehe(karte: Double, wunsch: Double?) -> Double {
        let w = min(max(wunsch ?? streifenNormal, streifenMin), streifenMax)
        let rest = karte - ueberStreifen - unterStreifen
        return max(streifenMin, min(w, max(streifenNormal, rest - untenBequem), rest - untenMin))
    }

    public static func rechnen(_ e: DrehAufteilungEingabe, unten zustand: SchnittUnten) -> SchnittAufteilung {
        let d = DrehAufteilung.rechnen(e)
        let k = d.karte
        let hoch = streifenHoehe(karte: k.hoehe, wunsch: e.griffe.schnitt)
        let timeline = BildRechteck(x: k.x, y: k.y + 36, breite: k.breite, hoehe: streifenAb + hoch + unterStreifen)
        let streifen = BildRechteck(x: k.x, y: k.y + ueberStreifen, breite: k.breite, hoehe: hoch)
        let griff = BildRechteck(x: k.mitteX - 16, y: timeline.unten, breite: 32, hoehe: 4)
        let zeitBreite = min(114 * d.leisteFaktor, d.bild.breite / 2), zeitHoehe = 36 * d.leisteFaktor
        let seite = 84.0
        let platz = BildRechteck(x: k.x, y: timeline.unten, breite: k.breite, hoehe: k.unten - timeline.unten)
        return SchnittAufteilung(
            dreh: d,
            zeit: BildRechteck(x: d.bild.rechts - 12 - zeitBreite, y: d.bild.unten - 14 - zeitHoehe, breite: zeitBreite,
                               hoehe: zeitHoehe),
            griffBildTipp: BildRechteck(x: d.griffBildTipp.x, y: k.y - 2 - tipp, breite: d.griffBildTipp.breite, hoehe: tipp),
            uebersicht: BildRechteck(x: k.x + 12, y: k.y + 16, breite: k.breite - 24, hoehe: uebersichtHoehe),
            uebersichtTipp: BildRechteck(x: k.x, y: k.y - 2, breite: k.breite, hoehe: tipp),
            timeline: timeline, streifen: streifen, griffStreifen: griff,
            griffStreifenTipp: BildRechteck(x: k.mitteX - 60, y: timeline.unten - 16, breite: 120, hoehe: tipp),
            unten: SchnittUntenLage.rechnen(platz, schrift: min(max(e.schrift, 0.82), schriftHoechstens), zustand),
            rueckgaengig: BildRechteck(x: d.leiste.x + 12, y: d.leiste.y + 4, breite: seite, hoehe: d.leiste.hoehe - 8),
            abspielen: d.aufnahme,
            wiederholen: BildRechteck(x: d.leiste.rechts - 12 - seite, y: d.leiste.y + 4, breite: seite, hoehe: d.leiste.hoehe - 8))
    }

    /// Der zweite Griff ist um `um` Punkte gezogen, ab der Aufteilung beim Anfassen.
    public func gezogen(um: Double, griffe: DrehGriffe) -> DrehGriffe {
        guard um.isFinite else { return griffe }
        var neu = griffe
        neu.schnitt = min(max(streifen.hoehe + um, Self.streifenMin), Self.streifenMax)
        return neu
    }
}

/// Der Bereich unter dem zweiten Griff. Was es im jeweiligen Zustand nicht gibt, ist nil.
public struct SchnittUntenLage: Hashable, Sendable {
    /// Der ganze Bereich in der Karte.
    public var platz: BildRechteck
    /// So viel größer als im Soll ist die Schrift hier.
    public var faktor: Double
    /// „6 Stücke · 0:58“.
    public var info: BildRechteck?
    /// Name des Films, des Stücks oder die Überschrift; bei Ton und Raster beginnt sie mit dem Pfeil zurück.
    public var titel: BildRechteck?
    /// Die feinen Linien.
    public var linien: [BildRechteck] = []
    public var pausen: BildRechteck?
    public var sichern: BildRechteck?
    /// Trennen, Stelle raus, Ton, Entfernen: Kreis mit Wort darunter, jede Fläche ein Knopf.
    public var werkzeuge: [BildRechteck] = []
    public var kreis = 54.0
    public var kameras: BildRechteck?
    /// Was rollt, wenn es zu lang ist: der gesprochene Text oder die Takes.
    public var rollt: BildRechteck?
    public var abbrechen: BildRechteck?
    public var bestaetigen: BildRechteck?
    /// Die drei Übergänge: Bild und Wort zusammen sind der Knopf; so hoch ist das Bild.
    public var kacheln: [BildRechteck] = []
    public var kachelBild = 84.0
    public var dauer: BildRechteck?
    public var regler: BildRechteck?
    public var stumm: BildRechteck?

    init(platz: BildRechteck, faktor: Double) {
        self.platz = platz
        self.faktor = faktor
    }

    /// Alles, was man antippt oder zieht.
    public var tippflaechen: [BildRechteck] {
        werkzeuge + kacheln + [pausen, sichern, kameras, abbrechen, bestaetigen, regler, stumm].compactMap { $0 }
    }

    /// Alles, was zu sehen ist.
    public var alle: [BildRechteck] {
        linien + tippflaechen + [info, titel, rollt, dauer].compactMap { $0 }
    }

    /// Eine Zeile von oben nach unten: der Abstand davor (gibt nach, bis `eng`), ihre Höhe (`fest` + `schrift` × Faktor).
    private struct Schritt {
        var frei: Double, eng: Double, fest: Double, schrift: Double
        /// Was sich bei Enge statt der Schrift verkleinert (Kreise, Bilder der Übergänge).
        var dehnbar = 0.0
    }

    static func rechnen(_ p: BildRechteck, schrift: Double, _ zustand: SchnittUnten) -> SchnittUntenLage {
        let schritte: [Schritt]
        /// So hoch muss das rollende Feld am Ende mindestens sein.
        var rollt = 0.0
        let linie = 1.0
        switch zustand {
        case .nichts(let pausen, let sichern):
            var s = [Schritt(frei: 28, eng: 6, fest: 0, schrift: 18), Schritt(frei: 5, eng: 0, fest: 0, schrift: 33),
                     Schritt(frei: 14, eng: 5, fest: linie, schrift: 0)]
            if sichern {
                s.append(Schritt(frei: 17, eng: 8, fest: 12, schrift: 64))
            } else {
                if pausen {
                    s += [Schritt(frei: 5, eng: 2, fest: 44, schrift: 0), Schritt(frei: 9, eng: 2, fest: linie, schrift: 0)]
                }
                rollt = 52
            }
            schritte = s
        case .stueck(let kameras):
            var s = [Schritt(frei: 7, eng: 5, fest: 0, schrift: 30), Schritt(frei: 36, eng: 4, fest: 44, schrift: 0, dehnbar: 10),
                     Schritt(frei: 6, eng: 1, fest: 0, schrift: 18), Schritt(frei: 16, eng: 3, fest: linie, schrift: 0)]
            if kameras { s += [Schritt(frei: 6, eng: 0, fest: 44, schrift: 0), Schritt(frei: 6, eng: 0, fest: linie, schrift: 0)] }
            schritte = s
            rollt = kameras ? 20 : 64
        case .kante:
            schritte = [Schritt(frei: 7, eng: 5, fest: 0, schrift: 30), Schritt(frei: 24, eng: 4, fest: linie, schrift: 0)]
            rollt = 60
        case .raus:
            schritte = [Schritt(frei: 7, eng: 5, fest: 0, schrift: 30), Schritt(frei: 24, eng: 4, fest: linie, schrift: 0)]
            rollt = 128
        case .uebergang(let dauer):
            schritte = [Schritt(frei: 24, eng: 4, fest: 0, schrift: 28), Schritt(frei: 14, eng: 2, fest: 44, schrift: 0, dehnbar: 40),
                        Schritt(frei: 10, eng: 1, fest: 0, schrift: 20)]
                + (dauer ? [Schritt(frei: 22, eng: 1, fest: 0, schrift: 22), Schritt(frei: 3, eng: 0, fest: 44, schrift: 0)] : [])
        case .ton:
            schritte = [Schritt(frei: 24, eng: 0, fest: 44, schrift: 0), Schritt(frei: 14, eng: 4, fest: 44, schrift: 0)]
        case .raster:
            schritte = [Schritt(frei: 20, eng: 0, fest: 44, schrift: 0)]
            rollt = 100
        }
        let unterRand = 6.0
        let da = p.hoehe - unterRand - rollt
        // `weit` 1 = die Abstände vom Soll, 0 = so eng es geht; erst danach wird die Schrift kleiner.
        func hoehe(_ weit: Double, _ f: Double) -> Double {
            var summe = 0.0
            for s in schritte { summe += s.eng + (s.frei - s.eng + s.dehnbar) * weit + s.fest + s.schrift * f }
            return summe
        }
        func groesstes(_ von: Double, _ bis: Double, _ passt: (Double) -> Bool) -> Double {
            if von >= bis || passt(bis) { return max(von, bis) }
            var unten = von, oben = bis
            for _ in 0..<20 {
                let mitte = (unten + oben) / 2
                if passt(mitte) { unten = mitte } else { oben = mitte }
            }
            return unten
        }
        let weit = groesstes(0, 1) { hoehe($0, schrift) <= da }
        let f = weit > 0 ? schrift : groesstes(min(schrift, 1), schrift) { hoehe(0, $0) <= da }

        var lage = SchnittUntenLage(platz: p, faktor: f)
        let x = p.x + SchnittAufteilung.innen, breite = p.breite - 2 * SchnittAufteilung.innen
        var y = p.y
        let zeilen = schritte.map { s -> BildRechteck in
            y += s.eng + (s.frei - s.eng) * weit
            let r = BildRechteck(x: x, y: y, breite: breite, hoehe: s.fest + s.dehnbar * weit + s.schrift * f)
            y = r.unten
            return r
        }
        let rest = BildRechteck(x: p.x, y: y, breite: p.breite, hoehe: p.unten - unterRand - y)
        func spalten(_ anzahl: Int, _ oben: BildRechteck, _ unten: BildRechteck, x: Double, breite: Double, luecke: Double) -> [BildRechteck] {
            let b = (breite - luecke * Double(anzahl - 1)) / Double(anzahl)
            return (0..<anzahl).map {
                BildRechteck(x: x + Double($0) * (b + luecke), y: oben.y, breite: b, hoehe: unten.unten - oben.y)
            }
        }
        switch zustand {
        case .nichts(let pausen, let sichern):
            lage.info = zeilen[0]
            lage.titel = zeilen[1]
            lage.linien = [zeilen[2]]
            if sichern {
                lage.sichern = BildRechteck(x: p.x + 8, y: zeilen[3].y, breite: p.breite - 16, hoehe: zeilen[3].hoehe)
            } else {
                if pausen {
                    lage.pausen = zeilen[3]
                    lage.linien.append(zeilen[4])
                }
                lage.rollt = rest
            }
        case .stueck(let kameras):
            lage.titel = zeilen[0]
            // Mitte der äußeren Kreise 70 vom Rand der Karte, dazwischen gleich weit (Soll).
            let teilung = (p.breite - 139) / 3
            lage.werkzeuge = (0..<4).map {
                BildRechteck(x: p.x + 69.5 + Double($0) * teilung - teilung / 2, y: zeilen[1].y, breite: teilung,
                             hoehe: zeilen[2].unten - zeilen[1].y)
            }
            lage.kreis = zeilen[1].hoehe
            lage.linien = [zeilen[3]]
            if kameras {
                lage.kameras = zeilen[4]
                lage.linien.append(zeilen[5])
            }
            lage.rollt = rest
        case .kante:
            lage.titel = zeilen[0]
            lage.linien = [zeilen[1]]
            lage.rollt = rest
        case .raus(let textHoehe):
            lage.titel = zeilen[0]
            lage.linien = [zeilen[1]]
            let knopf = 44 + 8 * weit, luft = 8 + 8 * weit
            let hoch = min(max(textHoehe, 40), rest.hoehe - knopf - luft - 6)
            lage.rollt = BildRechteck(x: p.x, y: rest.y, breite: p.breite, hoehe: hoch)
            let b = (breite - 16) / 2
            lage.abbrechen = BildRechteck(x: x, y: rest.y + hoch + luft, breite: b, hoehe: knopf)
            lage.bestaetigen = BildRechteck(x: x + b + 16, y: rest.y + hoch + luft, breite: b, hoehe: knopf)
        case .uebergang(let dauer):
            lage.titel = zeilen[0]
            lage.kacheln = spalten(3, zeilen[1], zeilen[2], x: p.x + 12, breite: p.breite - 24, luecke: 14)
            lage.kachelBild = zeilen[1].hoehe
            if dauer {
                lage.dauer = zeilen[3]
                lage.regler = zeilen[4]
            }
        case .ton:
            lage.titel = zeilen[0]
            lage.stumm = BildRechteck(x: x, y: zeilen[1].y, breite: 44, hoehe: 44)
            lage.regler = BildRechteck(x: x + 60, y: zeilen[1].y, breite: breite - 60, hoehe: 44)
        case .raster:
            lage.titel = zeilen[0]
            lage.rollt = rest
        }
        return lage
    }
}
