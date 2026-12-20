import Foundation

// Auftrag SC1: die Kamera-Spur eines Stücks (Konzept DA 2.9), so weit der Schnitt-Bereich sie braucht.
// Quellen, die spätere gewinnt:
// 1. die Kamera des Stücks aus `Kamerawahl.waehlen` (Wunsch aus dem Plan, Haupt-Kamera, von Hand, Ersatz). „Von Hand“ ist die
//    Korrektur `kamera` oder, wenn es keine gibt, `take_kamera` ohne Zeitraum (ein Tipp auf eine Kamera = der ganze Take);
// 2. `take_kamera` mit Zeitraum (im Schnitt: „Hier teilen“ und „Kamera“ für einen Teil): von–bis diese Kamera.
// Eine Strecke gilt nur, wenn ihre Kamera genau diese Strecke ganz hat (Ersatz-Regel wie bei `Kamerawahl`); sonst bleibt dort,
// was vorher galt. Ein Wunsch ohne Zeitraum löst alle früheren Wünsche des Takes ab. Zeiten sind Dreh-Zeit.

/// Ein Stück der Kamera-Spur: von–bis (Dreh-Zeit) ist diese Kamera zu sehen.
public struct RohschnittKameraStrecke: Codable, Hashable, Sendable {
    public var vonMs: Int
    public var bisMs: Int
    public var buchstabe: KameraBuchstabe
    /// Das Gerät; nil, wenn keine Kamera ein Bild hat.
    public var geraetId: Kennung?
    /// Die Stelle im Clip dieser Kamera für genau diese Strecke; nil ohne Bild.
    public var bild: StelleImClip?

    public var dauerMs: Int { bisMs - vonMs }

    public init(vonMs: Int, bisMs: Int, buchstabe: KameraBuchstabe, geraetId: Kennung?, bild: StelleImClip?) {
        self.vonMs = vonMs
        self.bisMs = bisMs
        self.buchstabe = buchstabe
        self.geraetId = geraetId
        self.bild = bild
    }

    enum CodingKeys: String, CodingKey {
        case vonMs = "von_ms"
        case bisMs = "bis_ms"
        case buchstabe = "kamera"
        case geraetId = "geraet_id"
        case bild
    }
}

public enum KameraSpur {
    /// Die Kamera-Wünsche je Take (feste Kennung) aus `take_kamera` der dynamischen Drehs, in der Reihenfolge, in der sie gelten.
    /// Ein Wunsch ohne Zeitraum gilt für den ganzen Take und löst die früheren ab; er steht darum, wenn es ihn gibt, vorn.
    public static func wuensche(_ drehs: [DrehMitEreignissen]) -> [Kennung: [TakeKamera]] {
        var aus: [Kennung: [TakeKamera]] = [:]
        for d in drehs where d.dreh.art == .dynamisch {
            for e in TakeAbleitung.gueltig(d.ereignisse) {
                guard case .takeKamera(let k)? = e.dynamisch else { continue }
                if k.vonMs == nil || k.bisMs == nil {
                    aus[k.takeId] = [k]
                } else {
                    aus[k.takeId, default: []].append(k)
                }
            }
        }
        return aus
    }

    /// Das Gerät, das von Hand für den ganzen Take gewählt ist (`take_kamera` ohne Zeitraum); nil ohne solchen Wunsch.
    public static func ganzerTake(_ wuensche: [TakeKamera]) -> Kennung? {
        wuensche.first { $0.vonMs == nil || $0.bisMs == nil }?.geraetId
    }

    /// Die Spur über `vonMs`…`bisMs`: lückenlos, geordnet, benachbarte Strecken mit demselben Gerät zusammengelegt.
    /// Leer, wenn überall die Kamera des Stücks (`basis`) zu sehen ist.
    /// - Parameters:
    ///   - basis: die Kamera des Stücks (Buchstabe, Gerät) und ihr Bild für das ganze Stück.
    ///   - wuensche: die Wünsche des Takes (`wuensche(_:)`); nur die mit Zeitraum zählen hier.
    ///   - strecke: Buchstabe und Bild eines Geräts für von–bis, wenn es diese Strecke ganz hat; sonst nil.
    static func rechnen(vonMs: Int, bisMs: Int, basis: RohschnittKameraStrecke, wuensche: [TakeKamera],
                        strecke: (Kennung, Int, Int) -> RohschnittKameraStrecke?) -> [RohschnittKameraStrecke] {
        guard bisMs > vonMs else { return [] }
        struct Abschnitt {
            var vonMs: Int
            var bisMs: Int
            /// nil = die Kamera des Stücks.
            var geraetId: Kennung?
        }
        var spur = [Abschnitt(vonMs: vonMs, bisMs: bisMs, geraetId: nil)]
        for w in wuensche {
            guard let wv = w.vonMs, let wb = w.bisMs else { continue }
            let v = max(wv, vonMs)
            let b = min(wb, bisMs)
            guard b > v, strecke(w.geraetId, v, b) != nil else { continue }
            let gleichBasis = w.geraetId == basis.geraetId
            var neu: [Abschnitt] = []
            for a in spur {
                if a.bisMs <= v || a.vonMs >= b {
                    neu.append(a)
                    continue
                }
                if a.vonMs < v { neu.append(Abschnitt(vonMs: a.vonMs, bisMs: v, geraetId: a.geraetId)) }
                if a.bisMs > b { neu.append(Abschnitt(vonMs: b, bisMs: a.bisMs, geraetId: a.geraetId)) }
            }
            neu.append(Abschnitt(vonMs: v, bisMs: b, geraetId: gleichBasis ? nil : w.geraetId))
            spur = neu.sorted { $0.vonMs < $1.vonMs }
        }
        // Zusammenlegen.
        var gelegt: [Abschnitt] = []
        for a in spur {
            if let letzter = gelegt.last, letzter.geraetId == a.geraetId, letzter.bisMs == a.vonMs {
                gelegt[gelegt.count - 1].bisMs = a.bisMs
            } else {
                gelegt.append(a)
            }
        }
        guard gelegt.count > 1 || gelegt.first?.geraetId != nil else { return [] }
        return gelegt.map { a in
            if let id = a.geraetId, let s = strecke(id, a.vonMs, a.bisMs) { return s }
            var b = basis
            b.vonMs = a.vonMs
            b.bisMs = a.bisMs
            b.bild = basis.bild.map { verschoben($0, vonMs: basis.vonMs, bisMs: basis.bisMs, spanne: DrehSpanne(vonMs: a.vonMs, bisMs: a.bisMs)) }
            return b
        }
    }

    /// Die Stelle im Clip für einen Teil `spanne` einer Strecke `vonMs`…`bisMs` (Dreh-Zeit), nie über die Stelle der Strecke hinaus.
    static func verschoben(_ stelle: StelleImClip, vonMs: Int, bisMs: Int, spanne: DrehSpanne) -> StelleImClip {
        guard spanne.vonMs != vonMs || spanne.bisMs != bisMs else { return stelle }
        var neu = stelle
        neu.vonImClipMs = min(stelle.vonImClipMs + max(spanne.vonMs - vonMs, 0), stelle.bisImClipMs)
        neu.bisImClipMs = min(stelle.vonImClipMs + max(spanne.bisMs - vonMs, 0), stelle.bisImClipMs)
        return neu
    }
}

extension RohschnittStueck {
    /// Die Kamera-Spur des Stücks, immer lückenlos über `drehVonMs`…`drehBisMs`: ohne Wechsel eine Strecke mit der Kamera des Stücks.
    public var kameraStrecken: [RohschnittKameraStrecke] {
        if !kameraSpur.isEmpty { return kameraSpur }
        let bildStelle = kamera.geraetId.flatMap { id in bild.first { $0.geraetId == id } }
        return [RohschnittKameraStrecke(vonMs: drehVonMs, bisMs: drehBisMs, buchstabe: kamera.buchstabe,
                                        geraetId: kamera.geraetId, bild: bildStelle)]
    }
}
