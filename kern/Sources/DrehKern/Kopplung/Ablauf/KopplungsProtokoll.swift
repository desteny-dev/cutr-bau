import Foundation

// Protokoll der Kopplung je Dreh (Stufe 1, S03): eine kurze Zusammenfassung je Kamera-Gerät für die Diagnose,
// nur aus den Ereignissen der Regie (geraet_da, geraet_weg, uhr_gemessen).

/// Zusammenfassung eines Kamera-Geräts über einen Dreh.
public struct KopplungsZusammenfassung: Hashable, Sendable {
    public var geraetId: Kennung
    /// Zeit gekoppelt in ms: vom ersten `geraet_da` bis zum Ende, ohne die Abrisse.
    public var gekoppeltMs: Int
    /// Wie oft das Gerät nicht erreichbar war.
    public var abrisse: Int
    /// Längster Abriss in ms: von der letzten Nachricht (`seit_ms`) bis zum nächsten `geraet_da` (oder zum Ende).
    public var laengsterAbrissMs: Int
    /// Schlechteste gemeldete Genauigkeit der Uhr in ms; nil = nie gemessen.
    public var schlechtesteGenauigkeitMs: Int?
    /// Wie oft die Regie Befehle an das Gerät wiederholen musste (höchster gemeldeter Stand).
    public var befehleWiederholt: Int

    public init(geraetId: Kennung, gekoppeltMs: Int, abrisse: Int, laengsterAbrissMs: Int,
                schlechtesteGenauigkeitMs: Int?, befehleWiederholt: Int) {
        self.geraetId = geraetId
        self.gekoppeltMs = gekoppeltMs
        self.abrisse = abrisse
        self.laengsterAbrissMs = laengsterAbrissMs
        self.schlechtesteGenauigkeitMs = schlechtesteGenauigkeitMs
        self.befehleWiederholt = befehleWiederholt
    }
}

public enum KopplungsProtokoll {
    /// Je Kamera-Gerät eine Zusammenfassung, in der Reihenfolge des ersten `geraet_da`.
    /// `endeMs` = Dreh-Zeit am Ende (ohne Angabe: das späteste Ereignis). Ereignisse in Datei-Reihenfolge.
    public static func zusammenfassung(_ ereignisse: [Ereignis], endeMs: Int? = nil) -> [KopplungsZusammenfassung] {
        let ende = endeMs ?? (ereignisse.map(\.zeitMs).max() ?? 0)
        var reihe: [Kennung] = []
        var stand: [Kennung: Zaehler] = [:]
        for e in ereignisse {
            guard TakeAbleitung.uebergangeneArten.contains(e.art), let g = e.betroffenesGeraet else { continue }
            var z = stand[g] ?? Zaehler()
            if let w = e.daten[DatenSchluessel.befehleWiederholt]?.ganzzahl { z.wiederholt = max(z.wiederholt, w) }
            switch e.art {
            case .geraetDa:
                if z.beginnMs == nil {
                    z.beginnMs = e.zeitMs
                    reihe.append(g)
                }
                if let seit = z.offenSeitMs {
                    z.abrissEnde(e.zeitMs - seit)
                    z.offenSeitMs = nil
                }
            case .geraetWeg:
                guard z.beginnMs != nil, z.offenSeitMs == nil else { break }
                z.abrisse += 1
                z.offenSeitMs = min(e.zeitMs, e.daten[DatenSchluessel.seitMs]?.ganzzahl ?? e.zeitMs)
            case .uhrGemessen:
                if let u = e.uhrStand?.genauigkeitMs { z.genauigkeit = max(z.genauigkeit ?? u, u) }
            default:
                break
            }
            stand[g] = z
        }
        return reihe.compactMap { g -> KopplungsZusammenfassung? in
            guard var z = stand[g], let beginn = z.beginnMs else { return nil }
            if let seit = z.offenSeitMs { z.abrissEnde(max(0, ende - seit)) }
            return KopplungsZusammenfassung(
                geraetId: g, gekoppeltMs: max(0, ende - beginn - z.summeMs), abrisse: z.abrisse,
                laengsterAbrissMs: z.laengsterMs, schlechtesteGenauigkeitMs: z.genauigkeit, befehleWiederholt: z.wiederholt)
        }
    }

    /// Eine Zeile für die Diagnose: „C: 2 min 10 s gekoppelt · 1 Abriss, längster 30 s · Uhr auf 8 ms · 3 Befehle wiederholt“.
    public static func zeile(_ z: KopplungsZusammenfassung, name: String) -> String {
        var teile = [name + ": " + dauerText(z.gekoppeltMs) + " gekoppelt"]
        switch z.abrisse {
        case 0: teile.append("kein Abriss")
        case 1: teile.append("1 Abriss, " + dauerText(z.laengsterAbrissMs))
        default: teile.append("\(z.abrisse) Abrisse, längster " + dauerText(z.laengsterAbrissMs))
        }
        teile.append(z.schlechtesteGenauigkeitMs.map { "Uhr auf \($0) ms" } ?? "Uhr nicht gemessen")
        teile.append(z.befehleWiederholt == 1 ? "1 Befehl wiederholt" : "\(z.befehleWiederholt) Befehle wiederholt")
        return teile.joined(separator: " · ")
    }

    /// „45 s“, „2 min 10 s“, „1 h 02 min“ (Sekunden gerundet).
    static func dauerText(_ ms: Int) -> String {
        let s = (max(0, ms) + 500) / 1000
        if s < 60 { return "\(s) s" }
        if s < 3600 { return "\(s / 60) min \(s % 60) s" }
        let m = (s % 3600) / 60
        return "\(s / 3600) h " + (m < 10 ? "0" : "") + "\(m) min"
    }

    struct Zaehler {
        var beginnMs: Int?
        var offenSeitMs: Int?
        var abrisse = 0
        var summeMs = 0
        var laengsterMs = 0
        var genauigkeit: Int?
        var wiederholt = 0

        mutating func abrissEnde(_ dauer: Int) {
            let d = max(0, dauer)
            summeMs += d
            laengsterMs = max(laengsterMs, d)
        }
    }
}
