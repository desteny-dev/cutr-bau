import Foundation

/// Auftrag TL: Wie flüssig war eine Bewegung? Zählt die Bilder, die der Bildschirm während einer Geste wirklich zeigte. Die Uhr und den
/// Takt gibt die App herein (`BildZaehler`), hier steht nur die Rechnung und der Text der Protokoll-Zeile.
public struct BildMessung: Hashable, Sendable {
    /// Gezeigte Bilder nach dem ersten.
    public private(set) var bilder = 0
    /// Bilder, die der Bildschirm gezeigt hätte, wäre die App rechtzeitig fertig gewesen.
    public private(set) var ausgelassen = 0
    /// Der längste Abstand zweier Bilder.
    public private(set) var laengstesMs = 0.0
    private var anfangMs: Double?
    private var letztesMs: Double?

    public init() {}

    /// Ein Bild erschien bei `ms`; der Bildschirm zeigt alle `taktMs` eines (bei 60 je Sekunde 16,7).
    public mutating func bild(beiMs ms: Double, taktMs: Double) {
        defer { letztesMs = ms }
        guard let vorher = letztesMs else {
            anfangMs = ms
            return
        }
        let abstand = ms - vorher
        guard abstand > 0 else { return }
        bilder += 1
        laengstesMs = max(laengstesMs, abstand)
        if taktMs > 0 { ausgelassen += max(0, Int((abstand / taktMs).rounded()) - 1) }
    }

    public var dauerMs: Double {
        guard let anfangMs, let letztesMs else { return 0 }
        return max(0, letztesMs - anfangMs)
    }

    public var jeSekunde: Int {
        dauerMs > 0 ? Int((Double(bilder) * 1000 / dauerMs).rounded()) : 0
    }

    /// „58 B/s, 2 ausgelassen, längstes 24 ms“; nil, wenn die Bewegung zu kurz war, um etwas zu sagen.
    public var text: String? {
        guard bilder >= Self.bilderMindestens else { return nil }
        return "\(jeSekunde) B/s, \(ausgelassen) ausgelassen, längstes \(Int(laengstesMs.rounded())) ms"
    }

    public static let bilderMindestens = 3
}
