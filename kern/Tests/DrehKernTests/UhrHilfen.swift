import Foundation
@testable import DrehKern

/// Nachgestellte Uhr eines Kamera-Geräts: fester Versatz und festes Auseinanderlaufen (Millionstel).
struct SimUhr {
    var versatz: Double
    var driftMillionstel: Double

    /// Wahre Geräte-Uhr zur Regie-Zeit.
    func geraet(_ regie: Double) -> Double { regie + versatz + driftMillionstel * 1e-6 * regie }
    /// Wahre Regie-Zeit zur Geräte-Uhr.
    func regie(_ geraet: Double) -> Double { (geraet - versatz) / (1 + driftMillionstel * 1e-6) }
}

/// Fester Zufall (immer dieselbe Folge je Startwert).
struct FesterZufall {
    var zustand: UInt64
    init(_ start: UInt64) { zustand = start &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407 }
    /// Zahl in [0, 1).
    mutating func zahl() -> Double {
        zustand = zustand &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(zustand >> 11) / Double(UInt64(1) << 53)
    }
}

/// Nachgestellte Leitung: Hinweg und Rückweg mit eigener Grund-Laufzeit und Schwankung, selten ein Ausreißer.
struct SimLeitung {
    var hinMs: Double = 3
    var zurueckMs: Double = 9
    var schwankungMs: Double = 20
    /// Anteil der Messungen mit 200 ms Verzögerung auf dem Hinweg.
    var ausreisser: Double = 0
}

enum UhrSim {
    /// Eine Messung zur Regie-Zeit `regieMs`; Uhren zeigen ganze ms (abgeschnitten).
    static func messung(_ uhr: SimUhr, regieMs: Int, hin: Double, zurueck: Double, imGeraet: Double = 0.5) -> UhrMessung {
        let r = Double(regieMs)
        return UhrMessung(
            t0: regieMs,
            t1: Int(uhr.geraet(r + hin).rounded(.down)),
            t2: Int(uhr.geraet(r + hin + imGeraet).rounded(.down)),
            t3: Int((r + hin + imGeraet + zurueck).rounded(.down)))
    }

    /// Messungen wie im Dreh: vor dem Start (ab −60 s) jede Sekunde, danach alle 10 s bis `bisMs`.
    /// Was in `luecke` fällt (Gerät weg), wird nicht gemessen.
    static func messungen(_ uhr: SimUhr, _ leitung: SimLeitung = SimLeitung(), start: UInt64 = 1,
                          vonMs: Int = -60_000, bisMs: Int = 1_800_000, luecke: ClosedRange<Int>? = nil) -> [UhrMessung] {
        var zufall = FesterZufall(start)
        var ergebnis: [UhrMessung] = []
        var r = vonMs
        while r <= bisMs {
            var hin = leitung.hinMs + zufall.zahl() * leitung.schwankungMs
            let zurueck = leitung.zurueckMs + zufall.zahl() * leitung.schwankungMs
            if zufall.zahl() < leitung.ausreisser { hin += 200 }
            let imGeraet = 0.3 + zufall.zahl() * 0.5
            if luecke?.contains(r) != true {
                ergebnis.append(messung(uhr, regieMs: r, hin: hin, zurueck: zurueck, imGeraet: imGeraet))
            }
            r += r < 0 ? 1000 : 10_000
        }
        return ergebnis
    }

    /// Größte Überschreitung (Fehler − gemeldete Genauigkeit) beim Umrechnen in beide Richtungen,
    /// geprüft jede ~1 s im Bereich. ≤ 0 heißt: der Fehler bleibt immer innerhalb der Genauigkeit.
    static func groessteUeberschreitung(_ verlauf: UhrVerlauf, _ uhr: SimUhr, von: Int, bis: Int) -> Double {
        var schlechteste = -Double.infinity
        var r = von
        while r <= bis {
            // Regie → Gerät
            if let k = verlauf.geraeteZeit(regieMs: r), let g = verlauf.genauigkeit(regieMs: r) {
                schlechteste = max(schlechteste, abs(Double(k) - uhr.geraet(Double(r))) - Double(g))
            } else {
                return .infinity
            }
            // Gerät → Regie
            let kGanz = Int(uhr.geraet(Double(r)).rounded())
            if let rr = verlauf.regieZeit(geraetMs: kGanz), let g = verlauf.genauigkeit(regieMs: rr) {
                schlechteste = max(schlechteste, abs(Double(rr) - uhr.regie(Double(kGanz))) - Double(g))
            } else {
                return .infinity
            }
            r += 997
        }
        return schlechteste
    }
}

/// Feste Kennungen für die Uhren-Tests.
enum UhrKennung {
    static let regie = Kennung(text: "d0000000-0000-4000-8000-00000000000d")!
    static let b = Kennung(text: "b0000000-0000-4000-8000-00000000000b")!
    static let c = Kennung(text: "c0000000-0000-4000-8000-00000000000c")!
    static let sony = Kennung(text: "a0000000-0000-4000-8000-00000000000a")!
    static let dreh = Kennung(text: "e0000000-0000-4000-8000-00000000000e")!

    static func clip(_ geraet: Kennung, _ nummer: Int, startMs: Int, dauerMs: Int,
                     startDrehMs: Int? = nil, genauigkeit: Int? = nil) -> Clip {
        let buchstabe = geraet == regie ? "D" : geraet == b ? "B" : geraet == c ? "C" : "A"
        return Clip(drehId: dreh, geraetId: geraet,
                    dateiname: "D13_L01_\(buchstabe)_\(String(format: "%03d", nummer)).mov",
                    start: Zeitpunkt(millisekunden: startMs), dauerMs: dauerMs,
                    startDrehMs: startDrehMs, uhrGenauigkeitMs: genauigkeit)
    }
}
