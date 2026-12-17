import Foundation

// Ereignisse der Kopplung im Dreh-Protokoll (Stufe 1, S01): geraet_da, geraet_weg, uhr_gemessen, kamera_gewaehlt.
// Sie stehen im selben Protokoll wie die Dreh-Ereignisse; die Ableitung der Takes übergeht sie.

extension DatenSchluessel {
    /// Das betroffene Gerät (geraet_da, geraet_weg, uhr_gemessen, kamera_gewaehlt).
    /// Nicht verwechseln mit `Ereignis.geraetId`: das Gerät, das das Ereignis schreibt (die Regie).
    public static let geraetId = "geraet_id"
    /// Buchstabe des Geräts (geraet_da).
    public static let buchstabe = "buchstabe"
    /// Versatz der Uhr gegen die Regie in ms (uhr_gemessen).
    public static let versatzMs = "versatz_ms"
    /// Wie genau der Versatz bekannt ist, in ms (uhr_gemessen).
    public static let genauigkeitMs = "genauigkeit_ms"
}

extension Ereignis {
    /// `geraet_da`: ein Gerät ist zum Dreh gekommen.
    public static func geraetDa(id: Kennung = Kennung(), drehId: Kennung, regieId: Kennung, zeitMs: Int,
                                geraet: Geraet) -> Ereignis {
        Ereignis(id: id, drehId: drehId, geraetId: regieId, zeitMs: zeitMs, art: .geraetDa, daten: [
            DatenSchluessel.geraetId: .text(geraet.id.text),
            DatenSchluessel.buchstabe: .text(geraet.buchstabe.rawValue),
        ])
    }

    /// `geraet_weg`: ein Gerät ist gegangen oder nicht mehr erreichbar.
    public static func geraetWeg(id: Kennung = Kennung(), drehId: Kennung, regieId: Kennung, zeitMs: Int,
                                 geraet: Kennung) -> Ereignis {
        Ereignis(id: id, drehId: drehId, geraetId: regieId, zeitMs: zeitMs, art: .geraetWeg, daten: [
            DatenSchluessel.geraetId: .text(geraet.text),
        ])
    }

    /// `uhr_gemessen`: Stand der Uhr eines Geräts (Versatz und Genauigkeit, aus `UhrVerlauf.stand`).
    public static func uhrGemessen(id: Kennung = Kennung(), drehId: Kennung, regieId: Kennung, zeitMs: Int,
                                   geraet: Kennung, stand: UhrStand) -> Ereignis {
        Ereignis(id: id, drehId: drehId, geraetId: regieId, zeitMs: zeitMs, art: .uhrGemessen, daten: [
            DatenSchluessel.geraetId: .text(geraet.text),
            DatenSchluessel.versatzMs: .ganzzahl(stand.versatzMs),
            // FKA, G6: das Daten-Format will genauigkeit_ms ≥ 0.
            DatenSchluessel.genauigkeitMs: .ganzzahl(max(0, stand.genauigkeitMs)),
        ])
    }

    /// `kamera_gewaehlt`: diese Kamera zeigt jetzt das Live-Bild.
    public static func kameraGewaehlt(id: Kennung = Kennung(), drehId: Kennung, regieId: Kennung, zeitMs: Int,
                                      geraet: Kennung) -> Ereignis {
        Ereignis(id: id, drehId: drehId, geraetId: regieId, zeitMs: zeitMs, art: .kameraGewaehlt, daten: [
            DatenSchluessel.geraetId: .text(geraet.text),
        ])
    }

    /// Das betroffene Gerät eines Kopplungs-Ereignisses.
    public var betroffenesGeraet: Kennung? { daten[DatenSchluessel.geraetId]?.kennung }

    /// Der Uhr-Stand eines `uhr_gemessen` (das Gerät steht in `betroffenesGeraet`).
    public var uhrStand: UhrStand? {
        guard art == .uhrGemessen,
              betroffenesGeraet != nil,
              let v = daten[DatenSchluessel.versatzMs]?.ganzzahl,
              let u = daten[DatenSchluessel.genauigkeitMs]?.ganzzahl
        else { return nil }
        return UhrStand(versatzMs: v, genauigkeitMs: u)
    }
}
