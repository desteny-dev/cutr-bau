import Foundation
import Testing
@testable import DrehKern

// Auftrag DA01: Daten-Format für den dynamischen Dreh. Jede neue Art wird geschrieben, gelesen und kommt gleich zurück;
// das Beispiel in beispiele/dreh/dynamisch.* und beispiele/dynamisch/ ist lesbar; die alten Arten und Formen bleiben unverändert.
// Erwartete Werte kommen aus den Bausteinen oder aus dem Beispiel selbst, nicht aus Kopf-Rechnungen.

@Suite("Dynamischer Dreh: Daten-Format (DA01)")
struct DynamischerDrehTests {
    static let dreh = Kennung(text: "7b8897ec-d32f-4af6-867d-85a60efdd951")!
    static let regie = Kennung(text: "f9fe8674-97ad-494c-8e22-dd98d59742d2")!
    static let kamera = Kennung(text: "ec4b8e32-6d70-4f39-9a0c-0b6a4f0d3d11")!
    static let bereichA = Kennung(text: "4ed0ea81-281c-40f7-9c78-51ecf8933c00")!
    static let bereichB = Kennung(text: "49836a28-5638-46fa-b223-f2074c5062e0")!
    static let take1 = Kennung(text: "85f6fae6-3e1f-442f-ab81-cd13970c3ca4")!
    static let take2 = Kennung(text: "0b1c6c4e-6d1e-4a5c-8f0e-2f2a6f0a7a10")!
    static let pruef1 = Kennung(text: "1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d")!
    static let pruef2 = Kennung(text: "2b3c4d5e-6f70-4b8c-9dae-1f2a3b4c5d6e")!

    static let beispielOrdner: URL = Beispiele.ordner.deletingLastPathComponent()

    /// Ein Satz, ein Take, ein Prüf-Stück je Gruppe: genug, um jedes Feld zu treffen.
    static func inhalt() -> TakesErkannt {
        let satz = TakeSatz(satz: 0, vonMs: 10_200, bisMs: 14_800, abdeckung: 100)
        let take = ErkannterTake(takeId: take1, bereichId: bereichA, vonMs: 9_950, bisMs: 15_050, saetze: [satz], abdeckung: 100, ganz: true)
        let unklar = PruefStueck(pruefId: pruef1, vonMs: 20_000, bisMs: 22_000, grund: .zuWenigErkannt, vorschlag: [bereichB])
        let sonst = PruefStueck(pruefId: pruef2, vonMs: 30_000, bisMs: 30_400, grund: .sehrKurz)
        return TakesErkannt(clip: 1, takes: [take], pruefen: [unklar, sonst])
    }

    /// Je neue Art ein Ereignis mit dem Inhalt, den es tragen soll.
    static func beispieleJeArt() -> [(Ereignis, DynamischesEreignis)] {
        let inhalt = inhalt()
        let kameraStueck = TakeKamera(takeId: take1, geraetId: kamera, vonMs: 12_000, bisMs: 14_000)
        let ganzerTake = TakeKamera(takeId: take1, geraetId: kamera)
        let zuordnung = PruefLoesung.gehoertZu(bereichId: bereichB, takeId: take2)
        var liste: [(Ereignis, DynamischesEreignis)] = []
        let start = Ereignis.aufnahmeStart(drehId: dreh, regieId: regie, zeitMs: 0, bereichId: bereichA)
        liste.append((start, DynamischesEreignis.aufnahmeStart(bereichId: bereichA)))
        let erkannt = Ereignis.takesErkannt(drehId: dreh, regieId: regie, zeitMs: 41_200, inhalt: inhalt)
        liste.append((erkannt, DynamischesEreignis.takesErkannt(inhalt)))
        let grenzen = Ereignis.takeGrenzen(drehId: dreh, regieId: regie, zeitMs: 50_000, takeId: take1, vonMs: 9_000, bisMs: 16_000)
        liste.append((grenzen, DynamischesEreignis.takeGrenzen(takeId: take1, vonMs: 9_000, bisMs: 16_000)))
        let verworfen = Ereignis.takeVerworfen(drehId: dreh, regieId: regie, zeitMs: 51_000, takeId: take1, verworfen: true)
        liste.append((verworfen, DynamischesEreignis.takeVerworfen(takeId: take1, verworfen: true)))
        let geloest = Ereignis.pruefenGeloest(drehId: dreh, regieId: regie, zeitMs: 52_000, pruefId: pruef1, loesung: zuordnung)
        liste.append((geloest, DynamischesEreignis.pruefenGeloest(pruefId: pruef1, loesung: zuordnung)))
        let weg = Ereignis.pruefenGeloest(drehId: dreh, regieId: regie, zeitMs: 53_000, pruefId: pruef2, loesung: PruefLoesung.weg)
        liste.append((weg, DynamischesEreignis.pruefenGeloest(pruefId: pruef2, loesung: PruefLoesung.weg)))
        let kameraGanz = Ereignis.takeKamera(drehId: dreh, regieId: regie, zeitMs: 54_000, inhalt: ganzerTake)
        liste.append((kameraGanz, DynamischesEreignis.takeKamera(ganzerTake)))
        let kameraTeil = Ereignis.takeKamera(drehId: dreh, regieId: regie, zeitMs: 55_000, inhalt: kameraStueck)
        liste.append((kameraTeil, DynamischesEreignis.takeKamera(kameraStueck)))
        let bester = Ereignis.besterTake(drehId: dreh, regieId: regie, zeitMs: 56_000, takeId: take1, bereichId: bereichA)
        liste.append((bester, DynamischesEreignis.besterTake(takeId: take1, bereichId: bereichA)))
        return liste
    }

    static func hinUndZurueck(_ e: Ereignis) throws -> Ereignis {
        let zeile = try EreignisDatei.zeile(e)
        let gelesen = try EreignisDatei.lesen(zeile)
        #expect(gelesen.kaputteZeilen == 0)
        #expect(gelesen.ereignisse.count == 1)
        return try #require(gelesen.ereignisse.first)
    }

    // MARK: Neue Arten: schreiben, lesen, gleich zurück

    @Test("Jede neue Art kommt nach Schreiben und Lesen gleich zurück und wird ohne Mangel gelesen")
    func hinUndZurueckJeArt() throws {
        for (ereignis, erwartet) in Self.beispieleJeArt() {
            let zurueck = try Self.hinUndZurueck(ereignis)
            #expect(zurueck == ereignis, "\(ereignis.art.rawValue)")
            #expect(zurueck.dynamisch == erwartet, "\(ereignis.art.rawValue)")
            #expect(zurueck.maengel.isEmpty, "\(ereignis.art.rawValue): \(zurueck.maengel)")
        }
    }

    @Test("Die Namen der neuen Arten sind die des Daten-Formats")
    func artNamen() {
        #expect(EreignisArt.takesErkannt.rawValue == "takes_erkannt")
        #expect(EreignisArt.takeGrenzen.rawValue == "take_grenzen")
        #expect(EreignisArt.takeVerworfen.rawValue == "take_verworfen")
        #expect(EreignisArt.pruefenGeloest.rawValue == "pruefen_geloest")
        #expect(EreignisArt.takeKamera.rawValue == "take_kamera")
        #expect(DrehArt.dynamisch.rawValue == "dynamisch")
    }

    @Test("Zahlen im Ereignis sind Ganzzahlen, die Kennungen klein geschrieben")
    func schreibweise() throws {
        let text = try #require(String(data: try EreignisDatei.zeile(.takesErkannt(drehId: Self.dreh, regieId: Self.regie, zeitMs: 1, inhalt: Self.inhalt())),
                                       encoding: .utf8))
        #expect(text.contains("\"clip\":1"))
        #expect(text.contains("\"take_id\":\"" + Self.take1.text + "\""))
        #expect(!text.contains("."), "keine Kommazahlen im Ereignis")
    }

    @Test("Prüf-Gründe: Gruppe und Mindestzahl der Vorschläge")
    func pruefGruende() {
        #expect(PruefGrund.zweiStellen.gruppe == .unklar)
        #expect(PruefGrund.zuWenigErkannt.gruppe == .unklar)
        #expect(PruefGrund.bereichOhneText.gruppe == .unklar)
        #expect(PruefGrund.nichtImText.gruppe == .sonstGesagt)
        #expect(PruefGrund.sehrKurz.gruppe == .sonstGesagt)
        #expect(PruefGrund.zweiStellen.mindestVorschlaege == 2)
        #expect(PruefGrund.zuWenigErkannt.mindestVorschlaege == 1)
        #expect(PruefGrund.sehrKurz.mindestVorschlaege == 0)
        #expect(PruefGrund.grenzeFehlt.gruppe == .unklar)
        #expect(PruefGrund.grenzeFehlt.mindestVorschlaege == 1)
        #expect(PruefGrund.allCases.count == 6)
    }

    // MARK: Streng gelesen

    @Test("Fehlerhafter Inhalt: dynamisch ist nil und maengel nennt etwas")
    func fehlerhafterInhalt() {
        func ereignis(_ art: EreignisArt, _ daten: [String: JSONWert]) -> Ereignis {
            Ereignis(drehId: Self.dreh, geraetId: Self.regie, zeitMs: 0, art: art, daten: daten)
        }
        let take = Self.take1.text
        let schlechteTakes: JSONWert = .liste([.objekt([
            DatenSchluessel.takeId: .text(take), DatenSchluessel.bereichId: .text(Self.bereichA.text),
            DatenSchluessel.vonMs: .ganzzahl(0), DatenSchluessel.bisMs: .ganzzahl(10),
            DatenSchluessel.saetze: .liste([]), DatenSchluessel.abdeckung: .ganzzahl(101), DatenSchluessel.ganz: .wahrheit(true),
        ])])
        let zweiStellenMitEinem: JSONWert = .liste([.objekt([
            DatenSchluessel.pruefId: .text(Self.pruef1.text), DatenSchluessel.vonMs: .ganzzahl(0), DatenSchluessel.bisMs: .ganzzahl(10),
            DatenSchluessel.grund: .text(PruefGrund.zweiStellen.rawValue), DatenSchluessel.vorschlag: .liste([.text(Self.bereichA.text)]),
        ])])
        let faelle: [Ereignis] = [
            ereignis(.takesErkannt, [DatenSchluessel.clip: .ganzzahl(0), DatenSchluessel.takes: .liste([]), DatenSchluessel.pruefen: .liste([])]),
            ereignis(.takesErkannt, [DatenSchluessel.clip: .ganzzahl(1), DatenSchluessel.takes: schlechteTakes, DatenSchluessel.pruefen: .liste([])]),
            ereignis(.takesErkannt, [DatenSchluessel.clip: .ganzzahl(1), DatenSchluessel.takes: .liste([]), DatenSchluessel.pruefen: zweiStellenMitEinem]),
            ereignis(.takeGrenzen, [DatenSchluessel.vonMs: .ganzzahl(0), DatenSchluessel.bisMs: .ganzzahl(10)]),
            ereignis(.takeVerworfen, [DatenSchluessel.takeId: .text(take)]),
            ereignis(.pruefenGeloest, [DatenSchluessel.pruefId: .text(Self.pruef1.text), DatenSchluessel.loesung: .text(DatenSchluessel.loesungGehoertZu)]),
            ereignis(.pruefenGeloest, [DatenSchluessel.pruefId: .text(Self.pruef1.text), DatenSchluessel.loesung: .text("unbekannt")]),
            ereignis(.takeKamera, [DatenSchluessel.takeId: .text(take)]),
            ereignis(.takeKamera, [DatenSchluessel.takeId: .text(take), DatenSchluessel.geraetId: .text(Self.kamera.text), DatenSchluessel.vonMs: .ganzzahl(5)]),
            ereignis(.besterTake, [DatenSchluessel.takeId: .text(take)]),
        ]
        for f in faelle {
            #expect(f.dynamisch == nil, "\(f.art.rawValue)")
            #expect(!f.maengel.isEmpty, "\(f.art.rawValue)")
        }
    }

    // MARK: Alt bleibt, wie es war

    @Test("Der bester_take der alten Form (nur Teil) bleibt gültig und ist kein dynamisches Ereignis")
    func besterTakeAlteForm() {
        let alt = Ereignis(drehId: Self.dreh, geraetId: Self.regie, zeitMs: 5, art: .besterTake, daten: [
            DatenSchluessel.teilId: .text(Self.bereichA.text),
            DatenSchluessel.takeVonMs: .ganzzahl(1000),
        ])
        #expect(alt.maengel.isEmpty)
        #expect(alt.dynamisch == nil)
        #expect(alt.teilId == Self.bereichA)
    }

    @Test("aufnahme_start ohne Bereich (alle alten Drehs) bleibt gültig")
    func aufnahmeStartOhneBereich() {
        let alt = Ereignis(drehId: Self.dreh, geraetId: Self.regie, zeitMs: 0, art: .aufnahmeStart)
        #expect(alt.maengel.isEmpty)
        #expect(alt.dynamisch == nil)
        #expect(alt.aufnahmeBereichId == nil)
        let neu = Ereignis.aufnahmeStart(drehId: Self.dreh, regieId: Self.regie, zeitMs: 0, bereichId: Self.bereichA)
        #expect(neu.aufnahmeBereichId == Self.bereichA)
    }

    @Test("Die alten Dreh-Arten heißen weiter wie zuvor und die alten Beispiele lesen sich unverändert")
    func alteDrehArten() throws {
        let alt = ["teil_fuer_teil", "in_einem_durch", "nachdrehen", "frei"]
        let alle = DrehArt.allCases.map(\.rawValue)
        for name in alt { #expect(alle.contains(name), "\(name)") }
        #expect(alle.count == alt.count + 1)
        for name in ["teil_fuer_teil", "in_einem_durch", "nachdrehen"] {
            let dreh = try DrehBeispiele.dreh(name)
            #expect(dreh.art.rawValue == name)
            #expect(dreh.maengel.isEmpty)
            for e in try DrehBeispiele.ereignisse(name) {
                #expect(e.dynamisch == nil, "\(name): \(e.art.rawValue)")
                #expect(e.maengel.isEmpty, "\(name): \(e.art.rawValue)")
            }
        }
    }

    // MARK: Dreh der Art dynamisch

    @Test("Der Beispiel-Dreh ist dynamisch, ohne Teile, mit Video, und kommt gleich zurück")
    func drehBeispiel() throws {
        let dreh = try DrehBeispiele.dreh("dynamisch")
        #expect(dreh.art == .dynamisch)
        #expect(dreh.teilIds.isEmpty)
        #expect(dreh.videoId != nil)
        #expect(dreh.maengel.isEmpty)
        let zurueck = try Kodierung.lesen(Dreh.self, aus: Kodierung.schreiben(dreh))
        #expect(zurueck == dreh)
    }

    @Test("Ein dynamischer Dreh mit Teilen oder ohne Video hat Mängel")
    func drehMaengel() throws {
        var dreh = try DrehBeispiele.dreh("dynamisch")
        dreh.teilIds = [Self.bereichA]
        #expect(dreh.maengel.contains { $0.pfad == "teil_ids" })
        dreh.teilIds = []
        dreh.videoId = nil
        #expect(dreh.maengel.contains { $0.pfad == "video_id" })
    }

    // MARK: Beispiel-Daten

    @Test("Die Ereignisse des Beispiels lesen sich ohne Mangel, jedes neue Ereignis hat seinen Inhalt")
    func beispielEreignisse() throws {
        let ereignisse = try DrehBeispiele.ereignisse("dynamisch")
        #expect(!ereignisse.isEmpty)
        let datei = try DrehBeispiele.datei("dynamisch")
        #expect(try EreignisDatei.lesen(datei).uebersprungen == 0)
        var neueArten = Set<EreignisArt>()
        for e in ereignisse {
            #expect(e.maengel.isEmpty, "\(e.art.rawValue): \(e.maengel)")
            let neu: Set<EreignisArt> = [.takesErkannt, .takeGrenzen, .takeVerworfen, .pruefenGeloest, .takeKamera, .grenze, .takeBewertet]
            if neu.contains(e.art) {
                #expect(e.dynamisch != nil, "\(e.art.rawValue)")
                neueArten.insert(e.art)
            }
            // Hin und zurück: dieselbe Zeile ergibt dasselbe Ereignis.
            #expect(try Self.hinUndZurueck(e) == e)
        }
        #expect(neueArten == [.takesErkannt, .takeGrenzen, .takeVerworfen, .pruefenGeloest, .takeKamera, .grenze, .takeBewertet])
    }

    @Test("Das Beispiel zeigt Takes, ein Prüf-Stück je Gruppe und Bereiche, die im Plan stehen")
    func beispielInhalt() throws {
        let ereignisse = try DrehBeispiele.ereignisse("dynamisch")
        let plan = try Kodierung.lesen(Plan.self, aus: Data(contentsOf: Self.beispielOrdner.appendingPathComponent("dynamisch/plan/rakete.json")))
        var bereiche = Set<Kennung>()
        for kapitel in plan.abschnitte {
            for szene in kapitel.teile {
                bereiche.insert(szene.id)
                for a in szene.abschnitte ?? [] { bereiche.insert(a.id) }
            }
        }
        var erkannte: [TakesErkannt] = []
        for e in ereignisse {
            if case .takesErkannt(let t)? = e.dynamisch { erkannte.append(t) }
            if let b = e.aufnahmeBereichId { #expect(bereiche.contains(b)) }
        }
        #expect(erkannte.count == 3)
        #expect(erkannte.map(\.clip) == [1, 2, 3])
        for t in erkannte {
            for take in t.takes { #expect(bereiche.contains(take.bereichId)) }
            for p in t.pruefen { for v in p.vorschlag { #expect(bereiche.contains(v)) } }
        }
        let gruppen = Set(erkannte.flatMap(\.pruefen).map { $0.grund.gruppe })
        #expect(gruppen == [.unklar, .sonstGesagt])
        #expect(erkannte.flatMap(\.takes).contains { $0.ganz == true })
    }

    @Test("Plan und Video des Beispiels: Abschnitte mit Kamera-Wunsch kommen gleich zurück")
    func beispielPlan() throws {
        let daten = try Data(contentsOf: Self.beispielOrdner.appendingPathComponent("dynamisch/plan/rakete.json"))
        let plan = try Kodierung.lesen(Plan.self, aus: daten)
        #expect(plan.maengel.isEmpty)
        let zurueck = try Kodierung.lesen(Plan.self, aus: Kodierung.schreiben(plan))
        #expect(zurueck == plan)
        let szene = try #require(plan.abschnitte.first?.teile.first)
        let abschnitte = try #require(szene.abschnitte)
        #expect(abschnitte.count == 2)
        #expect(szene.kameraWunsch != nil)
        #expect(abschnitte.contains { $0.kameraWunsch != nil })
        #expect(abschnitte.contains { $0.kameraWunsch == nil })
        let video = try Kodierung.lesen(Video.self, aus: Data(contentsOf: Self.beispielOrdner.appendingPathComponent("dynamisch/video/rakete.json")))
        #expect(video.maengel.isEmpty)
        #expect(plan.videoId == video.id)
        let dreh = try DrehBeispiele.dreh("dynamisch")
        #expect(dreh.videoId == video.id)
    }

    @Test("Ein Abschnitt vor dem ersten Satz ist ein Mangel des Plans")
    func abschnittVorErstemSatz() throws {
        var plan = try Kodierung.lesen(Plan.self, aus: Data(contentsOf: Self.beispielOrdner.appendingPathComponent("dynamisch/plan/rakete.json")))
        plan.abschnitte[0].teile[0].abschnitte?.append(TeilAbschnitt(abSatz: -1))
        #expect(plan.maengel.contains { $0.pfad.hasSuffix("/ab_satz") })
    }

    // DA02: Für die Art `dynamisch` liest die Ableitung jetzt die Belegung (Tests in `BelegungTests`). Dieser Test prüft darum
    // dieselben Ereignisse in einem Dreh alter Art: Dort bleiben die neuen Ereignisse ohne Wirkung.
    @Test("Die Ableitung der alten Dreh-Arten übergeht die neuen Ereignisse")
    func alteAbleitungUebergehtNeues() throws {
        var mit = try DrehBeispiele.mitEreignissen("dynamisch")
        mit.dreh.art = .teilFuerTeil
        let ohneNeues = DrehMitEreignissen(dreh: mit.dreh, ereignisse: mit.ereignisse.filter { e in
            ![.takesErkannt, .takeGrenzen, .takeVerworfen, .pruefenGeloest, .takeKamera, .grenze, .takeBewertet].contains(e.art)
        })
        #expect(TakeAbleitung.takes(mit) == TakeAbleitung.takes(ohneNeues))
    }
}
