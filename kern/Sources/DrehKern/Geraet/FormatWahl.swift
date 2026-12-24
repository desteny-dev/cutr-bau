import Foundation

// Welches Format die Frontkamera nimmt (Auftrag VG1): das mit den meisten Bildpunkten, das die Ziel-Bildrate (25) kann.
// Reine Rechnung ohne AVFoundation, damit sie getestet werden kann; `EchteKamera` füllt sie mit den Formaten des Geräts.
// KE: aus der App in den Kern gezogen; die Wahl nach der Einstellung des Nutzers steht in `KameraRegel`, dies ist der Ersatz ohne Film-Format.

/// Ein Bereich von Bildraten, den ein Format kann.
public struct BildrateBereich: Codable, Hashable, Sendable {
    public var von: Double
    public var bis: Double

    public init(von: Double, bis: Double) {
        self.von = von
        self.bis = bis
    }
}

/// Ein Format der Kamera, wie das Gerät es nennt.
public struct FormatKandidat: Hashable, Sendable {
    public var breite: Int
    public var hoehe: Int
    public var raten: [BildrateBereich]
    /// Quadratischer Sensor: hoch (9:16) und quer (16:9) sind wählbar, ohne das iPhone zu drehen.
    public var ausschnitt = false

    public init(breite: Int, hoehe: Int, raten: [BildrateBereich], ausschnitt: Bool = false) {
        self.breite = breite
        self.hoehe = hoehe
        self.raten = raten
        self.ausschnitt = ausschnitt
    }

    public var langeSeite: Int { max(breite, hoehe) }

    /// Film-Format: 16:9 (hoch oder quer eingebaut) oder ein wählbarer Ausschnitt; höchstens 4K, mindestens Full HD.
    public var istFilm: Bool {
        guard langeSeite >= 1920, langeSeite <= KameraFormat.zielBreite else { return false }
        return ausschnitt || langeSeite * 9 == min(breite, hoehe) * 16
    }

    public var bildpunkte: Int { breite * hoehe }

    public func kann(_ rate: Int) -> Bool {
        let soll = Double(rate)
        return raten.contains { $0.von <= soll && soll <= $0.bis }
    }

    /// Die höchste Rate, die das Format kann.
    public var hoechsteRate: Double { raten.map(\.bis).max() ?? 0 }
}

public enum FormatWahl {
    /// Das beste Film-Format mit der `zielRate`: zuerst die längste Seite (4K vor Full HD), dann eines mit wählbarem Ausschnitt,
    /// bei Gleichstand das erste. Gibt es keines, gilt die alte Regel (`groesste`).
    /// Ursache (24.12.): „die meisten Bildpunkte“ wählte auf neuen iPhones ein Foto-Format (4:3 oder quadratisch) statt 16:9.
    public static func beste(_ kandidaten: [FormatKandidat], zielRate: Int = KameraFormat.zielBildrate) -> (index: Int, bildrate: Int)? {
        var bester: Int?
        for (i, k) in kandidaten.enumerated() where k.istFilm && k.kann(zielRate) {
            guard let b = bester else {
                bester = i
                continue
            }
            let alt = kandidaten[b]
            if k.langeSeite > alt.langeSeite || (k.langeSeite == alt.langeSeite && k.ausschnitt && !alt.ausschnitt) { bester = i }
        }
        if let bester { return (bester, zielRate) }
        return groesste(kandidaten, zielRate: zielRate)
    }

    /// Erst alle, die `zielRate` können (davon das mit den meisten Bildpunkten, bei Gleichstand das erste), sonst das mit den
    /// meisten Bildpunkten überhaupt und die Rate seiner Grenzen, die dem Ziel am nächsten liegt.
    private static func groesste(_ kandidaten: [FormatKandidat], zielRate: Int) -> (index: Int, bildrate: Int)? {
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
    public static func istZiel(breite: Int, hoehe: Int, bildrate: Int, codec: String) -> Bool {
        breite == KameraFormat.zielBreite && hoehe == KameraFormat.zielHoehe
            && bildrate == KameraFormat.zielBildrate && codec == KameraFormat.zielCodec
    }

    /// Was das Gerät vorn kann, kurz für die Anzeige: je Auflösung die höchste Bildrate, größte zuerst, höchstens `anzahl` Zeilen.
    public static func beschreibung(_ kandidaten: [FormatKandidat], anzahl: Int = 4) -> String {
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
public enum BilderRechnung {
    public static func verloren(gezaehlt: Int, dauerS: Double, bildrate: Int) -> Int {
        let erwartet = Int((dauerS * Double(bildrate)).rounded())
        return max(0, erwartet - gezaehlt)
    }
}
