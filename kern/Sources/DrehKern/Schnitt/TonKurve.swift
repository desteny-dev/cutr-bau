import Foundation

// Auftrag SN: die weißen Balken unten auf jedem Stück des Film-Streifens. Sie zeigen den echten Ton der Aufnahme (`Pegel`), an der Stelle,
// an der er im Film zu hören ist: Herausgenommenes fehlt, leiser gestellte Stücke haben kleinere Balken, stumme ganz kleine.

public struct TonKurve: Hashable, Sendable {
    /// Ein Wert je so viele ms Film.
    static let schrittMs = 40
    /// Abstand und Breite der Balken, kleinster und größter Balken (Soll-Bild).
    public static let abstand = 4.0
    public static let balkenBreite = 2.0
    static let klein = 3.0
    static let gross = 12.0
    /// Mitte der Balken über der Unterkante des Streifens.
    public static let vomBoden = 14.0
    /// Leiser als das ist der kleinste Balken, lauter als das der größte (dBFS).
    static let leiseDb = -52.0
    static let lautDb = -14.0

    /// 0 = still, 255 = laut; Zeit 0 = Anfang des Stücks im Film.
    let werte: [UInt8]

    /// `pegel` gehört zum Clip des Tons (`roh.ton`).
    public init(pegel: Pegel, stueck s: RohschnittStueck) {
        guard let ton = s.ton, pegel.schrittMs > 0, !pegel.werte.isEmpty else {
            werte = []
            return
        }
        // Der Kern läuft die behaltenen Strecken der Reihe nach ab, jeden Schritt einmal: Auch eine Stunde Film ist schnell gerechnet.
        var liste: [UInt8] = []
        liste.reserveCapacity(s.dauerMs / Self.schrittMs + 1)
        var lautester = -200.0
        var film = 0
        var grenze = Self.schrittMs
        for strecke in s.behalten {
            var dreh = strecke.vonMs
            while dreh < strecke.bisMs {
                let i = (dreh - s.drehVonMs + ton.vonImClipMs) / pegel.schrittMs
                if pegel.werte.indices.contains(i) { lautester = max(lautester, pegel.db(i)) }
                dreh += pegel.schrittMs
                film += pegel.schrittMs
                if film >= grenze {
                    liste.append(Self.stufe(lautester))
                    lautester = -200
                    grenze += Self.schrittMs
                }
            }
        }
        werte = liste
    }

    private static func stufe(_ db: Double) -> UInt8 {
        UInt8(min(max((db - leiseDb) / (lautDb - leiseDb), 0), 1) * 255)
    }

    /// Die Balken, die von `vonX` bis `bisX` zu sehen sind: Mitte und Höhe. Sie hängen am Anfang des Stücks und wandern darum mit ihm.
    /// - Parameter links: x des Anfangs des Stücks.
    public func balken(links: Double, rechts: Double, punkteJeSekunde: Double, vonX: Double, bisX: Double, lautstaerke: Int,
                       stumm: Bool) -> [(x: Double, hoehe: Double)] {
        guard !werte.isEmpty, punkteJeSekunde > 0 else { return [] }
        let rand = 5.0
        let erster = max(0, Int(((vonX - links - rand) / Self.abstand).rounded(.up)))
        let letzter = Int(((min(bisX, rechts - rand) - links - rand) / Self.abstand).rounded(.down))
        guard letzter >= erster else { return [] }
        let anteil = stumm ? 0 : Double(min(max(lautstaerke, 0), 100)) / 100
        let jeBalkenMs = Self.abstand / punkteJeSekunde * 1000
        var aus: [(x: Double, hoehe: Double)] = []
        aus.reserveCapacity(letzter - erster + 1)
        for k in erster...letzter {
            let mitte = rand + Double(k) * Self.abstand
            let vonMs = mitte / punkteJeSekunde * 1000 - jeBalkenMs / 2
            let a = min(max(Int(vonMs / Double(Self.schrittMs)), 0), werte.count - 1)
            let b = min(max(Int((vonMs + jeBalkenMs) / Double(Self.schrittMs)), a), werte.count - 1)
            let spitze = werte[a...b].max() ?? 0
            aus.append((links + mitte, Self.klein + (Self.gross - Self.klein) * Double(spitze) / 255 * anteil))
        }
        return aus
    }
}
