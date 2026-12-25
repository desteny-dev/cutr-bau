import QuartzCore
import DrehKern

/// Auftrag TL: Misst, ob eine Geste ruckelt. `BildZaehler.beginnt("Zoom Kamera")` beim ersten Finger, `BildZaehler.endet()`, wenn die
/// Bewegung steht. Danach steht im Protokoll eine Zeile wie `[bild] Zoom Kamera: 58 B/s, 2 ausgelassen, längstes 24 ms`.
///
/// Gemessen wird am Haupt-Faden: Ist er beschäftigt, fällt der Takt aus, und genau das sieht man als Ruckeln. Es läuft immer nur eine
/// Messung; beginnt eine zweite, schließt sie die erste ab.
@MainActor
enum BildZaehler {
    private static var laeuft: Lauf?

    /// Was gerade gemessen wird: So beendet jeder nur seine eigene Messung.
    static var jetzt: String? { laeuft?.name }

    static func beginnt(_ name: String) {
        endet()
        laeuft = Lauf(name: name)
    }

    /// Beendet die Messung und schreibt die Zeile. Der Text kommt zusätzlich zurück (für Tests); nil, wenn nichts lief oder es zu
    /// kurz war.
    @discardableResult
    static func endet() -> String? {
        guard let lauf = laeuft else { return nil }
        laeuft = nil
        lauf.halt()
        guard let text = lauf.messung.text else { return nil }
        let zeile = "\(lauf.name): \(text)"
        Protokoll.schreib("bild", zeile)
        return zeile
    }

    @MainActor
    private final class Lauf: NSObject {
        let name: String
        private(set) var messung = BildMessung()
        private var takt: CADisplayLink?

        init(name: String) {
            self.name = name
            super.init()
            // `.common`: Der Takt läuft auch, während ein Finger scrollt.
            let takt = CADisplayLink(target: self, selector: #selector(bild(_:)))
            // 60 ist das Maß der Vorgabe; ohne Wunsch wechselt der Takt am iPhone mit 120 Bildern je nach Last.
            takt.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
            takt.add(to: .main, forMode: .common)
            self.takt = takt
        }

        func halt() {
            takt?.invalidate()
            takt = nil
        }

        @objc private func bild(_ takt: CADisplayLink) {
            messung.bild(beiMs: takt.timestamp * 1000, taktMs: (takt.targetTimestamp - takt.timestamp) * 1000)
        }
    }
}
