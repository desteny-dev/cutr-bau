import Foundation
@testable import DrehKern

/// Die drei Beispiel-Drehs in `beispiele/dreh/` (Video und Teile aus `beispiele/day13/`).
enum DrehBeispiele {
    static let ordner: URL = Beispiele.ordner.deletingLastPathComponent().appendingPathComponent("dreh")
    static let geraet = Kennung(text: "f9fe8674-97ad-494c-8e22-dd98d59742d2")!

    static func dreh(_ name: String) throws -> Dreh {
        try Kodierung.lesen(Dreh.self, aus: Data(contentsOf: ordner.appendingPathComponent(name + ".json")))
    }

    static func datei(_ name: String) throws -> Data {
        try Data(contentsOf: ordner.appendingPathComponent(name + ".jsonl"))
    }

    static func ereignisse(_ name: String) throws -> [Ereignis] {
        try EreignisDatei.lesen(datei(name)).ereignisse
    }

    static func mitEreignissen(_ name: String) throws -> DrehMitEreignissen {
        DrehMitEreignissen(dreh: try dreh(name), ereignisse: try ereignisse(name))
    }

    static func plan() throws -> Plan {
        try Beispiele.lesen(Plan.self, "plan", "day13")
    }

    static func ablauf(_ name: String, textModus: DrehTextModus = .ablesen) throws -> DrehAblauf {
        DrehAblauf(dreh: try dreh(name), plan: try plan(), geraetId: geraet, textModus: textModus)
    }

    /// Spielt Eingaben ab (Zeit in Sekunden).
    static func spielen(_ ablauf: inout DrehAblauf, _ schritte: [(Int, DrehEingabe)]) throws {
        for (sekunde, eingabe) in schritte {
            _ = try ablauf.eingabe(eingabe, zeitMs: sekunde * 1000)
        }
    }

    /// Das Beispiel des Auftrags, live durchgespielt.
    static func teilFuerTeilLive() throws -> DrehAblauf {
        var a = try ablauf("teil_fuer_teil")
        try spielen(&a, [
            (0, .starten), (14, .nochmal), (31, .weiter), (52, .weiter), (54, .rueckgaengig),
            (66, .weiter), (70, .merken), (90, .weiter),
        ])
        // Die Kamera stoppt hier gleich mit dem letzten Weiter (wie in der Beispiel-Datei); regulär erst nach dem Nachlauf.
        _ = try a.nachlaufBeenden(zeitMs: 90000)
        return a
    }

    /// Die 7 Take-Vorschläge (Auftrag 10 liefert sie; hier erfunden).
    static func vorschlaege() -> [TakeVorschlag] {
        [
            TakeVorschlag(teilId: TeilId.dreiFehler, vonMs: 2000, bisMs: 19000, sicher: true),
            TakeVorschlag(teilId: TeilId.dreiFehler, vonMs: 21000, bisMs: 64000, sicher: true),
            TakeVorschlag(teilId: TeilId.riss, vonMs: 66000, bisMs: 120_000, sicher: true),
            TakeVorschlag(teilId: TeilId.eigentlich, vonMs: 122_000, bisMs: 180_000, sicher: true),
            TakeVorschlag(teilId: TeilId.eigentlich, vonMs: 185_000, bisMs: 240_000, sicher: true),
            TakeVorschlag(teilId: TeilId.formOfen, vonMs: 242_000, bisMs: 300_000, sicher: false),
            TakeVorschlag(teilId: TeilId.giessen, vonMs: 302_000, bisMs: 370_000, sicher: true),
        ]
    }

    /// „In einem durch“ live bis „Alles bestätigen“ (ohne Zeichen von Hand).
    static func inEinemDurchLive() throws -> DrehAblauf {
        var a = try ablauf("in_einem_durch")
        try spielen(&a, [(0, .starten), (20, .nochmal), (41, .textModus(.frei)), (95, .merken), (372, .fertig)])
        try a.vorschlaegeSetzen(vorschlaege())
        _ = try a.zuordnungBestaetigen(zeitMs: 380_000)
        return a
    }

    /// Fängt einen DrehFehler.
    static func fehler(_ block: () throws -> Void) -> DrehFehler? {
        do {
            try block()
            return nil
        } catch let f as DrehFehler {
            return f
        } catch {
            return nil
        }
    }
}

/// Teile aus `beispiele/day13/plan/day13.json`.
enum TeilId {
    static let hook = Kennung(text: "609f06e9-6380-48d1-a74d-7c91865caa08")!
    static let stand = Kennung(text: "61de3677-892f-4e01-b00d-33064bdc0e80")!
    static let werkstatt = Kennung(text: "4a84f239-d701-4016-9f22-392084df887c")!
    static let dreiFehler = Kennung(text: "2ad089a0-61f0-45d3-bcd5-085a51552fc7")!
    static let riss = Kennung(text: "538c86ee-4728-49aa-a381-e3304b214178")!
    static let eigentlich = Kennung(text: "c2127dba-b722-426a-b8a1-7c37e8ae48cd")!
    static let formOfen = Kennung(text: "2056225b-d24b-4a73-9214-0e4712661689")!
    static let giessen = Kennung(text: "837e59d6-9ed3-4026-ba27-d2cfb057cfe4")!
    static let warten = Kennung(text: "a72dff3f-b8f3-4263-8e06-0ea9240f56a0")!
}

/// Kurzform eines Takes zum Vergleichen (Zeiten in Sekunden).
struct TakeKurz: Hashable, CustomStringConvertible {
    var teil: Kennung
    var von: Int
    var bis: Int
    var urteil: TakeUrteil?
    var nummer: Int

    init(_ teil: Kennung, _ von: Int, _ bis: Int, _ urteil: TakeUrteil?, _ nummer: Int) {
        self.teil = teil
        self.von = von
        self.bis = bis
        self.urteil = urteil
        self.nummer = nummer
    }

    init(_ take: Take) {
        self.init(take.teilId, take.vonMs / 1000, take.bisMs / 1000, take.urteil, take.nummer)
    }

    var description: String { "\(teil.text.prefix(4)) \(von)–\(bis) \(urteil?.rawValue ?? "unsicher") #\(nummer)" }

    static func liste(_ takes: [Take]) -> [TakeKurz] {
        takes.map { TakeKurz($0) }
    }
}

/// Kleine Drehs für einzelne Regeln.
enum KleinerDreh {
    static let geraet = Kennung()

    static func plan(_ zahl: Int) -> Plan {
        PlanBau.plan([PlanBau.abschnitt("A", ziel: 60, (1...zahl).map { PlanBau.sprechen("T\($0)", woerter: 20) })])
    }

    /// Dreh 1 beginnt bei 0, jeder weitere eine Stunde später (Entscheidungen gelten nach echter Zeit).
    static func dreh(_ plan: Plan, nummer: Int = 1, art: DrehArt = .teilFuerTeil, teile: [Kennung]? = nil) -> Dreh {
        Dreh(videoId: plan.videoId, nummer: nummer, art: art, teilIds: teile ?? plan.alleTeile.map { $0.id },
             start: Zeitpunkt(millisekunden: (nummer - 1) * 3_600_000))
    }

    static func ablauf(_ plan: Plan, nummer: Int = 1, art: DrehArt = .teilFuerTeil, teile: [Kennung]? = nil) -> DrehAblauf {
        DrehAblauf(dreh: dreh(plan, nummer: nummer, art: art, teile: teile), plan: plan, geraetId: geraet)
    }

    static func arten(_ ereignisse: [Ereignis]) -> [EreignisArt] {
        ereignisse.map { $0.art }
    }

    static func zeitUndArt(_ ereignisse: [Ereignis]) -> [String] {
        ereignisse.map { "\($0.zeitMs) \($0.art.rawValue)" }
    }
}
