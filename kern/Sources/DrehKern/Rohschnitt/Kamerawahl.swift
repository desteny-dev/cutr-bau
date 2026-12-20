import Foundation

/// Welche Kamera ein Stück zeigt und woher der Ton kommt (FK3A, Prüfung FP3 M4).
/// Eine Stelle für Rohschnitt und Übergabe; beide rufen `Kamerawahl.waehlen` auf und liefern nur, welche Kamera
/// das ganz hat, was sie brauchen (`hat`): der Rohschnitt den Take (die Zugabe kürzt er auf den Clip), die Übergabe
/// das ganze Stück der Regie (alle Spuren sind gleich lang). Ersatz-Reihe, Wunsch „A“ und Ton-Ersatz stehen nur hier.
///
/// - Wunsch B, C oder D: diese Kamera (`plan`). Kein Wunsch oder Wunsch A (Sony, hat keine Uhr): die Haupt-Kamera
///   (`vorgabe`).
/// - Hat die gesuchte Kamera es nicht ganz: die Haupt-Kamera, sonst die erste aus D, B, C, die es ganz hat
///   (`ersatz`). Hat keine eins: die Haupt-Kamera ohne Bild (`keinBild`).
/// - Eine Wahl von Hand (`vonHand`, der Aufrufer hat geprüft, dass die Kamera es hat) gilt immer (`korrektur`).
/// - Ton vom Ton-Gerät; hat es das Stück nicht, kommt der Ton der gewählten Kamera (`tonErsatz`); ohne Bild kein Ton.
public struct Kamerawahl: Hashable, Sendable {
    /// Reihenfolge, in der eine Ersatz-Kamera gesucht wird (nach der Haupt-Kamera).
    public static let ersatzReihe: [KameraBuchstabe] = [.d, .b, .c]
    /// Reihenfolge der Spuren unter der gewählten Kamera (oben → unten). A (Sony) hat keine Uhr und bekommt meist keine.
    public static let spurFolge: [KameraBuchstabe] = ersatzReihe + [KameraBuchstabe.a]

    /// Die Kamera, deren Bild gezeigt wird.
    public var kamera: KameraBuchstabe
    public var grund: KameraGrund
    /// Die Kamera, die der Plan oder die Vorgabe wollte (vor dem Ersatz).
    public var gesucht: KameraBuchstabe
    /// Keine Kamera hat es ganz: `kamera` ist die Haupt-Kamera ohne Bild.
    public var keinBild: Bool
    /// Woher der Ton kommt; `nil` = von nirgends (keine Kamera hat ein Bild).
    public var ton: KameraBuchstabe?
    /// Der Ton kommt von der gewählten Kamera, weil das Ton-Gerät das Stück nicht hat.
    public var tonErsatz: Bool

    /// - Parameters:
    ///   - wunsch: Kamera-Wunsch des Teils.
    ///   - haupt: Haupt-Kamera (Rohschnitt: Einstellung; Übergabe: die Regie).
    ///   - tonGeraet: Kamera, deren Ton gewollt ist.
    ///   - vonHand: Kamera aus einer Korrektur von Hand (nur, wenn sie das Stück hat).
    ///   - hat: Hat die Kamera mit diesem Buchstaben ganz, was der Aufrufer braucht (Take bzw. Stück der Regie)?
    public static func waehlen(
        wunsch: KameraBuchstabe?, haupt: KameraBuchstabe, tonGeraet: KameraBuchstabe,
        vonHand: KameraBuchstabe? = nil, hat: (KameraBuchstabe) -> Bool
    ) -> Kamerawahl {
        var soll = haupt
        if let w = wunsch, w != .a { soll = w }
        var wahl = Kamerawahl(
            kamera: soll, grund: soll == wunsch ? .plan : .vorgabe, gesucht: soll,
            keinBild: false, ton: nil, tonErsatz: false)
        if let hand = vonHand {
            wahl.kamera = hand
            wahl.grund = .korrektur
        } else if !hat(soll) {
            wahl.grund = .ersatz
            let reihe: [KameraBuchstabe] = [haupt] + ersatzReihe
            if let ersatz = reihe.first(where: { $0 != soll && hat($0) }) {
                wahl.kamera = ersatz
            } else {
                wahl.kamera = haupt
                wahl.keinBild = true
            }
        }
        if hat(tonGeraet) {
            wahl.ton = tonGeraet
        } else if !wahl.keinBild {
            wahl.ton = wahl.kamera
            wahl.tonErsatz = true
        }
        return wahl
    }

    /// Das erste Gerät mit diesem Buchstaben, das den Bereich (Dreh-Zeit) ganz aufgenommen hat, mit dem Stück im Clip.
    /// Die eine Stelle für „hat die Kamera es ganz?“: Rohschnitt und Take-Vorschau (DA09) rufen sie auf.
    static func geraetDasGanzHat(
        _ buchstabe: KameraBuchstabe, in geraete: [Geraet], zeit: DrehZeit, vonMs: Int, bisMs: Int
    ) -> (geraet: Geraet, stueck: ClipStueck)? {
        for g in geraete where g.buchstabe == buchstabe {
            if case .ganz(let s) = zeit.stelle(geraetId: g.id, vonMs: vonMs, bisMs: bisMs) { return (geraet: g, stueck: s) }
        }
        return nil
    }
}
