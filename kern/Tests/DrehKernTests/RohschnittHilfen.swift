import Foundation
@testable import DrehKern

/// Kleine erfundene Drehs für die Rohschnitt-Tests (Auftrag S23). Zeiten in ms ab Start des Drehs.
enum RohBau {
    /// Feste Kennung aus einer Zahl.
    static func kennung(_ n: Int) -> Kennung {
        let ziffern = String(n)
        return Kennung(text: "00000000-0000-4000-8000-" + String(repeating: "0", count: 12 - ziffern.count) + ziffern)!
    }

    static let video = kennung(700)
    static let dreh1 = kennung(801)
    static let dreh2 = kennung(802)

    static let a = Geraet(id: kennung(901), name: "Sony A7 IV", rolle: .fremd, buchstabe: .a)
    static let b = Geraet(id: kennung(902), name: "iPhone B", rolle: .kamera, buchstabe: .b, platz: "nah")
    static let c = Geraet(id: kennung(903), name: "iPhone C", rolle: .kamera, buchstabe: .c)
    static let d = Geraet(id: kennung(904), name: "iPhone D", rolle: .regie, buchstabe: .d)
    static let alle = [a, b, c, d]

    // MARK: Plan

    static func teilId(_ n: Int) -> Kennung { kennung(n) }

    static func teil(_ n: Int, wunsch: KameraBuchstabe? = nil, art: TeilArt = .sprechen,
                     titel: String? = nil, dazu: [Dazu] = []) -> Teil {
        Teil(id: kennung(n), titel: titel ?? "Teil \(n)", art: art, text: ["Satz \(n)."],
             kameraWunsch: wunsch, dazu: dazu)
    }

    /// Plan mit Abschnitten (je Liste ein Abschnitt).
    static func plan(_ abschnitte: [[Teil]]) -> Plan {
        Plan(id: kennung(600), videoId: video, abschnitte: abschnitte.enumerated().map { i, teile in
            Abschnitt(id: kennung(500 + i), titel: "Abschnitt \(i + 1)", farbe: i % 5 + 1, zielDauerMs: 60_000, teile: teile)
        })
    }

    static func abschnittId(_ i: Int) -> Kennung { kennung(500 + i) }

    // MARK: Drehs

    enum Schritt {
        case aufnahmeStart(Int)
        case aufnahmeEnde(Int)
        /// Teil, von, bis, Urteil.
        case take(Int, Int, Int, TakeUrteil)
        case merken(Int)
        /// Teil, Zeichen, Zeit.
        case zeichen(Int, TeilZeichen, Int)
        /// Teil, Dreh des Takes, Beginn des Takes, Zeit.
        case bester(Int, Kennung, Int, Int)
        /// Zuordnung „In einem durch“: (Teil, von, bis, sicher), Zeit.
        case zuordnung([(Int, Int, Int, Bool)], Int)
        /// Zuordnung mit erkanntem Text in Prozent: (Teil, von, bis, Abdeckung), alle sicher, Zeit.
        case zuordnungMitAbdeckung([(Int, Int, Int, Int)], Int)
    }

    static func dreh(_ id: Kennung, nummer: Int = 1, art: DrehArt = .teilFuerTeil, teile: [Int] = [],
                     regie: Geraet = RohBau.d, _ schritte: [Schritt]) -> DrehMitEreignissen {
        let dreh = Dreh(id: id, videoId: video, nummer: nummer, art: art, teilIds: teile.map(kennung),
                        start: Zeitpunkt(millisekunden: 1_796_835_600_000 + nummer * 86_400_000))
        var liste: [Ereignis] = []
        func neu(_ zeit: Int, _ art: EreignisArt, _ daten: [String: JSONWert] = [:]) {
            liste.append(Ereignis(id: kennung(100_000 + nummer * 1000 + liste.count), drehId: id, geraetId: regie.id,
                                  zeitMs: zeit, art: art, daten: daten))
        }
        for s in schritte {
            switch s {
            case .aufnahmeStart(let t): neu(t, .aufnahmeStart)
            case .aufnahmeEnde(let t): neu(t, .aufnahmeEnde)
            case .take(let teil, let von, let bis, let urteil):
                neu(von, .takeStart, [DatenSchluessel.teilId: .text(kennung(teil).text)])
                neu(bis, .takeEnde, [DatenSchluessel.teilId: .text(kennung(teil).text),
                                     DatenSchluessel.urteil: .text(urteil.rawValue)])
            case .merken(let t): neu(t, .merken)
            case .zeichen(let teil, let z, let t):
                neu(t, .urteilGesetzt, [DatenSchluessel.teilId: .text(kennung(teil).text),
                                        DatenSchluessel.zeichen: .text(z.rawValue)])
            case .bester(let teil, let drehId, let von, let t):
                neu(t, .besterTake, [DatenSchluessel.teilId: .text(kennung(teil).text),
                                     DatenSchluessel.takeDrehId: .text(drehId.text),
                                     DatenSchluessel.takeVonMs: .ganzzahl(von)])
            case .zuordnung(let takes, let t):
                neu(t, .zuordnungBestaetigt, [DatenSchluessel.takes: .liste(takes.map { teil, von, bis, sicher in
                    TakeVorschlag(teilId: kennung(teil), vonMs: von, bisMs: bis, sicher: sicher).json
                })])
            case .zuordnungMitAbdeckung(let takes, let t):
                neu(t, .zuordnungBestaetigt, [DatenSchluessel.takes: .liste(takes.map { teil, von, bis, prozent in
                    TakeVorschlag(teilId: kennung(teil), vonMs: von, bisMs: bis, sicher: true, abdeckung: prozent).json
                })])
            }
        }
        return DrehMitEreignissen(dreh: dreh, ereignisse: liste)
    }

    // MARK: Clips

    static func clip(_ geraet: Geraet, _ drehId: Kennung = RohBau.dreh1, nr: Int = 1, start: Int?, dauer: Int,
                     genauigkeit: Int? = 0, ziel: ClipZiel = .video) -> Clip {
        let drehNr = drehId == dreh2 ? 2 : 1
        return Clip(id: kennung(200_000 + drehNr * 1000 + nr * 10 + KameraBuchstabe.allCases.firstIndex(of: geraet.buchstabe)!),
                    drehId: drehId, geraetId: geraet.id,
                    dateiname: "D13_L0\(drehNr)_\(geraet.buchstabe.rawValue)_00\(nr).mov",
                    start: Zeitpunkt(millisekunden: 1_796_835_600_000 + (start ?? 0)),
                    dauerMs: dauer, ziel: ziel, startDrehMs: start, uhrGenauigkeitMs: genauigkeit)
    }

    /// Clips, die den ganzen Dreh 1 (0 … 100 s) zeigen, für die genannten Geräte.
    static func ganz(_ geraete: [Geraet], dauer: Int = 100_000) -> [Clip] {
        geraete.map { clip($0, start: 0, dauer: dauer, genauigkeit: $0.rolle == .regie ? 0 : 8) }
    }

    // MARK: Rechnen

    static func rechnen(_ plan: Plan, _ drehs: [DrehMitEreignissen], _ clips: [Clip],
                        geraete: [Geraet] = RohBau.alle, haupt: KameraBuchstabe = .d,
                        ton: KameraBuchstabe = .d) -> Rohschnitt {
        Rohschnitt.rechnen(RohschnittEingabe(plan: plan, drehs: drehs, clips: clips, geraete: geraete,
                                             hauptKamera: haupt, tonGeraet: ton))
    }

    /// Ein Teil, ein Take von 10 s bis 20 s, Clips aller Geräte über den ganzen Dreh.
    static func einTake(wunsch: KameraBuchstabe? = nil, clips: [Clip]? = nil, geraete: [Geraet] = RohBau.alle,
                        haupt: KameraBuchstabe = .d, ton: KameraBuchstabe = .d) -> Rohschnitt {
        rechnen(plan([[teil(1, wunsch: wunsch)]]),
                [dreh(dreh1, [.aufnahmeStart(0), .take(1, 10_000, 20_000, .gut), .aufnahmeEnde(30_000)])],
                clips ?? ganz([b, c, d]), geraete: geraete, haupt: haupt, ton: ton)
    }

    /// Wie `einTake`, aber „In einem durch“ mit erkanntem Text (Abdeckung in Prozent) für den Take 10 s bis 20 s.
    static func einTakeMitAbdeckung(_ prozent: Int, wunsch: KameraBuchstabe? = nil, clips: [Clip]? = nil) -> Rohschnitt {
        rechnen(plan([[teil(1, wunsch: wunsch)]]),
                [dreh(dreh1, art: .inEinemDurch, teile: [1],
                      [.aufnahmeStart(0), .zuordnungMitAbdeckung([(1, 10_000, 20_000, prozent)], 25_000),
                       .aufnahmeEnde(30_000)])],
                clips ?? ganz([b, c, d]))
    }

    /// Mehrere Teile hintereinander, je 10 s, ab 1 s, alle gut.
    static func reihe(_ teile: [Teil], clips: [Clip]? = nil) -> Rohschnitt {
        var schritte: [Schritt] = [.aufnahmeStart(0)]
        for (i, t) in teile.enumerated() {
            schritte.append(.take(nummer(t), 1_000 + i * 10_000, 11_000 + i * 10_000, .gut))
        }
        schritte.append(.aufnahmeEnde(2_000 + teile.count * 10_000))
        return rechnen(plan([teile]), [dreh(dreh1, schritte)],
                       clips ?? ganz([b, c, d], dauer: 3_000 + teile.count * 10_000))
    }

    /// Nummer eines Teils aus `teil(_:)`.
    static func nummer(_ t: Teil) -> Int {
        Int(t.id.text.suffix(12))!
    }

    /// Alle Sätze einer unsicheren Stelle.
    static func saetze(_ r: Rohschnitt) -> [String] {
        r.unsicher.flatMap { $0.gruende.map(\.satz) }
    }
}

/// Das Beispiel `beispiele/rohschnitt/day13_drei_kameras/` (Geräte aus `beispiele/kopplung/geraet/`).
enum RohschnittBeispiel {
    static let ordner: URL = Beispiele.ordner.deletingLastPathComponent()
        .appendingPathComponent("rohschnitt").appendingPathComponent("day13_drei_kameras")
    static let geraetOrdner: URL = Beispiele.ordner.deletingLastPathComponent()
        .appendingPathComponent("kopplung").appendingPathComponent("geraet")

    static func dateien(_ ordner: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func alle<T: Decodable>(_ typ: T.Type, _ ding: String) throws -> [T] {
        try dateien(ordner.appendingPathComponent(ding)).map { try Kodierung.lesen(typ, aus: Data(contentsOf: $0)) }
    }

    static func eingabe() throws -> RohschnittEingabe {
        let plan = try alle(Plan.self, "plan")[0]
        let drehs = try alle(Dreh.self, "dreh").map { dreh in
            let name = "l0\(dreh.nummer).jsonl"
            let daten = try Data(contentsOf: ordner.appendingPathComponent("ereignis").appendingPathComponent(name))
            return DrehMitEreignissen(dreh: dreh, ereignisse: try EreignisDatei.lesen(daten).ereignisse)
        }
        let geraete = try dateien(geraetOrdner).map { try Kodierung.lesen(Geraet.self, aus: Data(contentsOf: $0)) }
        return RohschnittEingabe(plan: plan, drehs: drehs, clips: try alle(Clip.self, "clip"), geraete: geraete)
    }

    static func erwartetDaten() throws -> Data {
        try Data(contentsOf: ordner.appendingPathComponent("rohschnitt").appendingPathComponent("erwartet_rohschnitt.json"))
    }
}
