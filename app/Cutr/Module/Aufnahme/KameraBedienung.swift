import Foundation
import DrehKern

/// Auftrag KE: Was das Kamera-Blatt mit der Kamera tun kann. Auf dem iPhone die echte Kamera (`EchteKamera`: setzt, liest zurück,
/// merkt je Seite, schreibt jede Kombination und jeden Fehler ins Protokoll), im Simulator und im Katalog eine nachgebaute
/// (`nachgebaut`), die nur nach der Regel des Kerns rechnet. Was angeboten und wie angepasst wird, regelt `KameraRegel`.
struct KameraBedienung: Sendable {
    /// Was die Kamera der jetzigen Seite kann (ändert sich beim Wechsel vorn/hinten).
    var faehigkeiten: @Sendable () -> KameraFaehigkeiten?
    /// Was gerade gilt.
    var anpassung: @Sendable () -> KameraAnpassung?
    /// Eine Wahl aus dem Blatt (`geaendert` gilt zuerst); das Ergebnis ist, was wirklich gilt.
    var einstellen: @Sendable (KameraEinstellung, KameraFeld?) async -> KameraAnpassung?
    /// Ein Tipp zurück zum Standard.
    var standard: @Sendable () async -> KameraAnpassung?
    /// Das Video hat schon Clips mit dieser Bildrate (nil = frei).
    var festeBildrate: @Sendable (Int?) async -> KameraAnpassung?
    /// Bekommt jede neue Einstellung (auch vom Tippen und Zoomen im Bild), auf irgendeinem Faden.
    var melderSetzen: @Sendable ((@Sendable (KameraAnpassung) -> Void)?) -> Void

    static func echt(_ kamera: EchteKamera) -> KameraBedienung {
        KameraBedienung(
            faehigkeiten: { kamera.faehigkeiten },
            anpassung: { kamera.anpassung },
            einstellen: { wunsch, feld in await kamera.einstellen(wunsch, geaendert: feld) },
            standard: { await kamera.standardEinstellen() },
            festeBildrate: { rate in await kamera.festeBildrateSetzen(rate) },
            melderSetzen: { melder in kamera.einstellungMelderSetzen(melder) })
    }

    /// Ohne echte Kamera: rechnet jede Wahl nach der Regel des Kerns aus `faehigkeiten` (Simulator, Katalog).
    /// - Parameter laeuft: ob gerade aufgenommen wird (dann gilt nur, was die Aufnahme nicht beendet).
    static func nachgebaut(_ faehigkeiten: KameraFaehigkeiten, start: KameraEinstellung? = nil,
                           laeuft: @escaping @Sendable () -> Bool = { false }) -> KameraBedienung {
        let stand = NachgebauteKamera(faehigkeiten, start: start)
        return KameraBedienung(
            faehigkeiten: { faehigkeiten },
            anpassung: { stand.jetzt },
            einstellen: { wunsch, feld in stand.einstellen(wunsch, geaendert: feld, laeuft: laeuft()) },
            standard: { stand.zurueck() },
            festeBildrate: { rate in stand.festeBildrate(rate) },
            melderSetzen: { melder in stand.melderSetzen(melder) })
    }
}

/// Der Zustand der nachgebauten Kamera (hinter einer Sperre, weil das Blatt von mehreren Fäden fragt).
private final class NachgebauteKamera: @unchecked Sendable {
    private let faehig: KameraFaehigkeiten
    private let sperre = NSLock()
    private var wert: KameraAnpassung
    private var feste: Int?
    private var melder: (@Sendable (KameraAnpassung) -> Void)?

    init(_ faehig: KameraFaehigkeiten, start: KameraEinstellung?) {
        self.faehig = faehig
        wert = start.map { KameraRegel.anpassen($0, an: faehig) } ?? KameraRegel.standard(faehig)
    }

    var jetzt: KameraAnpassung { sperre.withLock { wert } }

    func melderSetzen(_ neu: (@Sendable (KameraAnpassung) -> Void)?) {
        sperre.withLock { melder = neu }
    }

    func einstellen(_ wunsch: KameraEinstellung, geaendert: KameraFeld?, laeuft: Bool) -> KameraAnpassung {
        let (alt, fest) = sperre.withLock { (wert.einstellung, feste) }
        let erlaubt = KameraRegel.zulassen(wunsch, jetzt: alt, aufnahmeLaeuft: laeuft)
        return setzen(KameraRegel.anpassen(erlaubt, an: faehig, geaendert: geaendert, festeBildrate: laeuft ? nil : fest))
    }

    func zurueck() -> KameraAnpassung {
        setzen(KameraRegel.standard(faehig))
    }

    func festeBildrate(_ rate: Int?) -> KameraAnpassung? {
        let alt: KameraEinstellung = sperre.withLock {
            feste = rate
            return wert.einstellung
        }
        guard let rate, alt.bildrate != rate else { return nil }
        return setzen(KameraRegel.anpassen(alt, an: faehig, festeBildrate: rate))
    }

    private func setzen(_ neu: KameraAnpassung) -> KameraAnpassung {
        let m: (@Sendable (KameraAnpassung) -> Void)? = sperre.withLock {
            wert = neu
            return melder
        }
        m?(neu)
        return neu
    }
}
