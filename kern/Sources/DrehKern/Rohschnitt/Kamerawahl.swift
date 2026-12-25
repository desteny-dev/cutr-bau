import Foundation

/// Welche Kamera ein Stück zeigt und woher der Ton kommt (FK3A, Prüfung FP3 M4).
/// Eine Stelle für Rohschnitt und Übergabe; beide rufen `Kamerawahl.waehlen` auf und liefern nur, welche Kamera
/// das ganz hat, was sie brauchen (`hat`): der Rohschnitt den Take (die Zugabe kürzt er auf den Clip), die Übergabe
/// das ganze Stück der Regie (alle Spuren sind gleich lang). Ersatz-Reihe, Wunsch „A“ und Ton-Ersatz stehen nur hier.
///
/// - Wunsch B, C oder D: diese Kamera (`plan`). Kein Wunsch oder Wunsch A (Sony, hat keine Uhr): die Haupt-Kamera
///   (`vorgabe`).
/// - Hat die gesuchte Kamera es nicht ganz: die Haupt-Kamera, sonst die erste aus D, B, C, die es ganz hat
///   (`ersatz`). Hat keine es ganz, aber die Regie einen Teil in der Datei des Takes: dieser Teil (`nurTeil`, Auftrag AF).
///   Sonst die Haupt-Kamera ohne Bild (`keinBild`).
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
    /// Keine Kamera hat es: `kamera` ist die Haupt-Kamera ohne Bild.
    public var keinBild: Bool
    /// Auftrag AF: Keine Kamera hat es ganz; gezeigt wird der Teil, den die Datei der Aufnahme hat.
    public var nurTeil: Bool = false
    /// Woher der Ton kommt; `nil` = von nirgends (keine Kamera hat ein Bild).
    public var ton: KameraBuchstabe?
    /// Der Ton kommt von der gewählten Kamera, weil das Ton-Gerät das Stück nicht hat.
    public var tonErsatz: Bool

    /// - Parameters:
    ///   - wunsch: Kamera-Wunsch des Teils.
    ///   - haupt: Haupt-Kamera (Rohschnitt: Einstellung; Übergabe: die Regie).
    ///   - tonGeraet: Kamera, deren Ton gewollt ist.
    ///   - vonHand: Kamera aus einer Korrektur von Hand (nur, wenn sie das Stück hat).
    ///   - teil: Die Kamera, deren Datei zu dieser Aufnahme gehört und wenigstens einen Teil hat (`dateiDesTakes`).
    ///   - hat: Hat die Kamera mit diesem Buchstaben ganz, was der Aufrufer braucht (Take bzw. Stück der Regie)?
    public static func waehlen(
        wunsch: KameraBuchstabe?, haupt: KameraBuchstabe, tonGeraet: KameraBuchstabe,
        vonHand: KameraBuchstabe? = nil, teil: KameraBuchstabe? = nil, hat: (KameraBuchstabe) -> Bool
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
            } else if let teil {
                wahl.kamera = teil
                wahl.nurTeil = true
                if teil == soll { wahl.grund = soll == wunsch ? .plan : .vorgabe }
            } else {
                wahl.kamera = haupt
                wahl.keinBild = true
            }
        }
        if hat(tonGeraet) {
            wahl.ton = tonGeraet
        } else if !wahl.keinBild {
            wahl.ton = wahl.kamera
            wahl.tonErsatz = wahl.kamera != tonGeraet
        }
        return wahl
    }

    /// Auftrag AF: So viel darf der eigenen Datei eines Takes am Rand fehlen, und sie zählt noch als „hat ihn ganz“. Die Kamera
    /// braucht nach dem Tipp einen Moment bis zum ersten Bild, der Take beginnt aber mit dem Tipp; das Stück beginnt dann beim
    /// ersten Bild. Ohne diesen Spielraum fiel ein Bild wegen 1 ms ganz weg („Aufnahme fehlt“, Lauf bau_gh25).
    static let randLueckeMs = 1000

    /// Das erste Gerät mit diesem Buchstaben, das den Take ganz aufgenommen hat, mit dem Stück im Clip. Bei der Regie zählt nur die
    /// Datei dieser Aufnahme (`DrehZeit.regieClip`), mit `randLueckeMs` Spielraum. Die eine Stelle für „hat die Kamera es ganz?“:
    /// Rohschnitt und Take-Vorschau (DA09) rufen sie auf.
    static func geraetDasGanzHat(
        _ buchstabe: KameraBuchstabe, in geraete: [Geraet], zeit: DrehZeit, take: Take
    ) -> (geraet: Geraet, stueck: ClipStueck)? {
        for g in geraete where g.buchstabe == buchstabe {
            if g.id == zeit.regieId, zeit.regieClip(nummer: take.clip) != nil {
                let brauchtMs = take.bisMs - take.vonMs
                if let s = zeit.regieTeil(take: take), brauchtMs - s.dauerImClipMs <= randLueckeMs { return (geraet: g, stueck: s) }
            } else if case .ganz(let s) = zeit.stelle(geraetId: g.id, vonMs: take.vonMs, bisMs: take.bisMs) {
                // Eine Datei der Regie, die zu einer anderen Aufnahme gehört, zählt nie (Auftrag AF).
                if g.id == zeit.regieId, zeit.clip(id: s.clipId)?.aufnahmeId != nil { continue }
                return (geraet: g, stueck: s)
            }
        }
        return nil
    }

    /// Auftrag AF: das Gerät der Regie mit dem Teil des Takes, den die Datei dieser Aufnahme hat (auch wenn mehr fehlt als
    /// `randLueckeMs`). Damit zeigt der Schnitt lieber einen Teil als „Aufnahme fehlt“.
    static func dateiDesTakes(_ take: Take, in geraete: [Geraet], zeit: DrehZeit) -> (geraet: Geraet, stueck: ClipStueck)? {
        guard let g = geraete.first(where: { $0.id == zeit.regieId }), let s = zeit.regieTeil(take: take) else { return nil }
        return (geraet: g, stueck: s)
    }
}
