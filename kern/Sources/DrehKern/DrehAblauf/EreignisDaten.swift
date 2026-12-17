import Foundation

// Die Angaben in `Ereignis.daten`, an einer Stelle benannt.
// Ablauf (schreibt) und Ableitung (liest) benutzen nur diese Schlüssel.

/// Schlüssel in `Ereignis.daten`.
public enum DatenSchluessel {
    /// Kennung des Teils (take_start, take_ende, merken, urteil_gesetzt, bester_take).
    public static let teilId = "teil_id"
    /// Urteil eines Takes (take_ende): `gut`, `nochmal`, `abgebrochen`.
    public static let urteil = "urteil"
    /// Text-Modus (text_modus): `ablesen`, `frei`.
    public static let modus = "modus"
    /// Kennungen der Ereignisse, die ein Rückgängig aufhebt (rueckgaengig).
    public static let ereignisIds = "ereignis_ids"
    /// Die Zuordnung als Liste (zuordnung_bestaetigt, zuordnung_geaendert).
    public static let takes = "takes"
    /// Nummer (ab 1) des geänderten Eintrags der Zuordnung (zuordnung_geaendert).
    public static let nummer = "nummer"
    /// Zeichen eines Teils von Hand (urteil_gesetzt): `gut`, `pruefen`, `nachdrehen`.
    public static let zeichen = "zeichen"
    /// Der Dreh des gewählten Takes (bester_take); fehlt er, gilt der Dreh des Ereignisses.
    public static let takeDrehId = "take_dreh_id"
    /// Beginn des gewählten Takes in ms ab Start seines Drehs (bester_take).
    public static let takeVonMs = "take_von_ms"
    /// In einem Eintrag der Zuordnung: Beginn, Ende, sicher ja/nein.
    public static let vonMs = "von_ms"
    public static let bisMs = "bis_ms"
    public static let sicher = "sicher"
    /// In einem Eintrag der Zuordnung: Abdeckung des Texts in Prozent (0–100), fehlt bei Teilen ohne Text.
    public static let abdeckung = "abdeckung"
    /// In einem Eintrag der Zuordnung (wahlweise, VK8): Gründe, warum der Vorschlag unsicher war (`UnsicherGrund`).
    public static let gruende = "gruende"
    /// In einem Eintrag der Zuordnung (wahlweise, VK8): `true` = von Hand verworfen, wird beim Bestätigen kein Take.
    public static let verworfen = "verworfen"
    /// Was ein zuordnung_geaendert getan hat (wahlweise, VK8): `annehmen`, `verschieben`, `grenzen`, `verwerfen`, `zurueckholen`.
    public static let aktion = "aktion"
    /// Beginn des neuen Anlaufs in ms ab Start des Drehs (neustart_erkannt).
    public static let beginnMs = "beginn_ms"
    /// Woher ein Neustart kommt (neustart_erkannt): `knopf` (Von vorn); fehlt er, hat die Stimme ihn erkannt.
    public static let herkunft = "herkunft"
    /// Wert von `herkunft` für „Von vorn“.
    public static let herkunftKnopf = "knopf"
}

/// Urteil eines Takes.
public enum TakeUrteil: String, Codable, Hashable, Sendable, CaseIterable {
    /// „Weiter“ gedrückt.
    case gut
    /// „Nochmal“ gedrückt.
    case nochmal
    /// Durch Pause oder Fertig beendet, ohne Urteil. Zählt wie „nochmal“.
    case abgebrochen
}

/// Zeichen eines Teils nach dem Dreh: ✓ · ? · ✕.
public enum TeilZeichen: String, Codable, Hashable, Sendable, CaseIterable {
    /// ✓ hat einen besten Take.
    case gut
    /// ? nur unsichere, „nochmal“- oder abgebrochene Takes.
    case pruefen
    /// ✕ kein Take oder von Hand verworfen: nachdrehen.
    case nachdrehen

    public var symbol: String {
        switch self {
        case .gut: return "✓"
        case .pruefen: return "?"
        case .nachdrehen: return "✕"
        }
    }
}

/// Ein Take-Vorschlag nach „In einem durch“ (kommt aus Stimme und Knöpfen, Auftrag 10).
public struct TakeVorschlag: Hashable, Sendable {
    public var teilId: Kennung
    /// Beginn und Ende in ms ab Start des Drehs.
    public var vonMs: Int
    public var bisMs: Int
    public var sicher: Bool
    /// Abdeckung des Texts in Prozent (0–100); nil bei Teilen ohne Text und bei Einträgen von Hand.
    public var abdeckung: Int?
    /// Warum der Vorschlag unsicher war (Auftrag VK8); leer bei sicheren und bei Einträgen von Hand. Ein geprüfter
    /// Vorschlag behält seine Gründe nicht: Er ist dann sicher.
    public var gruende: [UnsicherGrund]
    /// Von Hand verworfen (Auftrag VK8): Der Eintrag bleibt in der Liste (zum Zurückholen), wird aber kein Take.
    public var verworfen: Bool

    public init(teilId: Kennung, vonMs: Int, bisMs: Int, sicher: Bool, abdeckung: Int? = nil,
                gruende: [UnsicherGrund] = [], verworfen: Bool = false) {
        self.teilId = teilId
        self.vonMs = vonMs
        self.bisMs = bisMs
        self.sicher = sicher
        self.abdeckung = abdeckung
        self.gruende = gruende
        self.verworfen = verworfen
    }

    var json: JSONWert {
        var o: [String: JSONWert] = [
            DatenSchluessel.teilId: .text(teilId.text),
            DatenSchluessel.vonMs: .ganzzahl(vonMs),
            DatenSchluessel.bisMs: .ganzzahl(bisMs),
            DatenSchluessel.sicher: .wahrheit(sicher),
        ]
        if let abdeckung { o[DatenSchluessel.abdeckung] = .ganzzahl(abdeckung) }
        if !gruende.isEmpty { o[DatenSchluessel.gruende] = .liste(gruende.map { .text($0.rawValue) }) }
        if verworfen { o[DatenSchluessel.verworfen] = .wahrheit(true) }
        return .objekt(o)
    }

    init?(json: JSONWert) {
        guard case .objekt(let o) = json,
              let teil = o[DatenSchluessel.teilId]?.kennung,
              let von = o[DatenSchluessel.vonMs]?.ganzzahl,
              let bis = o[DatenSchluessel.bisMs]?.ganzzahl
        else { return nil }
        let sicher: Bool
        if case .wahrheit(let w)? = o[DatenSchluessel.sicher] { sicher = w } else { sicher = false }
        let verworfen: Bool
        if case .wahrheit(let w)? = o[DatenSchluessel.verworfen] { verworfen = w } else { verworfen = false }
        let gruende = (o[DatenSchluessel.gruende]?.listenWert ?? []).compactMap { $0.textWert.flatMap(UnsicherGrund.init(rawValue:)) }
        self.init(teilId: teil, vonMs: von, bisMs: bis, sicher: sicher, abdeckung: o[DatenSchluessel.abdeckung]?.ganzzahl,
                  gruende: gruende, verworfen: verworfen)
    }
}

extension JSONWert {
    var textWert: String? {
        if case .text(let t) = self { return t }
        return nil
    }

    var ganzzahl: Int? {
        switch self {
        case .ganzzahl(let z): return z
        case .zahl(let z) where z == z.rounded(): return Int(z)
        default: return nil
        }
    }

    var kennung: Kennung? {
        textWert.flatMap { Kennung(text: $0) }
    }

    var listenWert: [JSONWert]? {
        if case .liste(let l) = self { return l }
        return nil
    }
}

extension Ereignis {
    /// Der Teil, zu dem das Ereignis gehört (falls angegeben).
    public var teilId: Kennung? { daten[DatenSchluessel.teilId]?.kennung }

    /// Das Urteil eines take_ende (falls angegeben und bekannt).
    public var urteil: TakeUrteil? { daten[DatenSchluessel.urteil]?.textWert.flatMap(TakeUrteil.init(rawValue:)) }

    /// Das Zeichen eines urteil_gesetzt.
    public var zeichen: TeilZeichen? { daten[DatenSchluessel.zeichen]?.textWert.flatMap(TeilZeichen.init(rawValue:)) }

    /// Die Kennungen, die ein rueckgaengig aufhebt.
    var aufgehobeneIds: [Kennung] {
        (daten[DatenSchluessel.ereignisIds]?.listenWert ?? []).compactMap { $0.kennung }
    }

    /// Beginn des neuen Anlaufs (neustart_erkannt).
    var beginnMs: Int? { daten[DatenSchluessel.beginnMs]?.ganzzahl }

    /// Der Neustart kam vom Knopf „Von vorn“ (nicht von der Stimme).
    var neustartVomKnopf: Bool { daten[DatenSchluessel.herkunft]?.textWert == DatenSchluessel.herkunftKnopf }

    /// Die Liste einer Zuordnung.
    var zuordnung: [TakeVorschlag] {
        (daten[DatenSchluessel.takes]?.listenWert ?? []).compactMap { TakeVorschlag(json: $0) }
    }
}
