import Foundation
import DrehKern

// Welches Format die Frontkamera nimmt (Auftrag VG1): das mit den meisten Bildpunkten, das die Ziel-Bildrate (25) kann.
// Reine Rechnung ohne AVFoundation, damit sie getestet werden kann; `EchteKamera` füllt sie mit den Formaten des Geräts.

/// Ein Bereich von Bildraten, den ein Format kann.
struct BildrateBereich: Hashable, Sendable {
    var von: Double
    var bis: Double
}

/// Ein Format der Kamera, wie das Gerät es nennt.
struct FormatKandidat: Hashable, Sendable {
    var breite: Int
    var hoehe: Int
    var raten: [BildrateBereich]

    var bildpunkte: Int { breite * hoehe }

    func kann(_ rate: Int) -> Bool {
        let soll = Double(rate)
        return raten.contains { $0.von <= soll && soll <= $0.bis }
    }

    /// Die höchste Rate, die das Format kann.
    var hoechsteRate: Double { raten.map(\.bis).max() ?? 0 }
}

enum FormatWahl {
    /// Das beste Format und die Bildrate dazu: erst alle, die `zielRate` können (davon das mit den meisten Bildpunkten, bei
    /// Gleichstand das erste), sonst das mit den meisten Bildpunkten überhaupt und die Rate seiner Grenzen, die dem Ziel am nächsten liegt.
    static func beste(_ kandidaten: [FormatKandidat], zielRate: Int = KameraFormat.zielBildrate) -> (index: Int, bildrate: Int)? {
        guard !kandidaten.isEmpty else { return nil }
        var besterIndex: Int?
        for (i, k) in kandidaten.enumerated() where k.kann(zielRate) {
            if let b = besterIndex {
                if k.bildpunkte > kandidaten[b].bildpunkte { besterIndex = i }
            } else {
                besterIndex = i
            }
        }
        if let b = besterIndex { return (b, zielRate) }
        var fallback = 0
        for (i, k) in kandidaten.enumerated() where k.bildpunkte > kandidaten[fallback].bildpunkte {
            fallback = i
        }
        let grenzen = kandidaten[fallback].raten.flatMap { [$0.von, $0.bis] }
        let soll = Double(zielRate)
        let naechste = grenzen.min { abs($0 - soll) < abs($1 - soll) } ?? soll
        return (fallback, max(1, Int(naechste.rounded())))
    }

    /// Ob das gewählte Format das Ziel ist: 4K, 25 Bilder/s, HEVC.
    static func istZiel(breite: Int, hoehe: Int, bildrate: Int, codec: String) -> Bool {
        breite == KameraFormat.zielBreite && hoehe == KameraFormat.zielHoehe
            && bildrate == KameraFormat.zielBildrate && codec == KameraFormat.zielCodec
    }

    /// Was das Gerät vorn kann, kurz für die Anzeige: je Auflösung die höchste Bildrate, größte zuerst, höchstens `anzahl` Zeilen.
    static func beschreibung(_ kandidaten: [FormatKandidat], anzahl: Int = 4) -> String {
        var hoechste: [String: (punkte: Int, rate: Double)] = [:]
        for k in kandidaten {
            let name = "\(k.breite)×\(k.hoehe)"
            let alt = hoechste[name]?.rate ?? 0
            hoechste[name] = (k.bildpunkte, max(alt, k.hoechsteRate))
        }
        let sortiert = hoechste.sorted { $0.value.punkte > $1.value.punkte }
        let zeilen = sortiert.prefix(anzahl).map { "\($0.key) bis \(Int($0.value.rate.rounded())) Bilder/s" }
        return zeilen.joined(separator: "\n")
    }
}

/// Wie viele Bilder fehlen: erwartete Bilder (Dauer mal Bildrate) minus gezählte, nie unter 0.
enum BilderRechnung {
    static func verloren(gezaehlt: Int, dauerS: Double, bildrate: Int) -> Int {
        let erwartet = Int((dauerS * Double(bildrate)).rounded())
        return max(0, erwartet - gezaehlt)
    }
}
