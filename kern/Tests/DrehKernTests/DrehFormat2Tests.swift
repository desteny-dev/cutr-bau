import Foundation
import Testing
@testable import DrehKern

// Auftrag DA17: Daten-Format 2 für den dynamischen Dreh. Neu: Ereignisse grenze und take_bewertet, Herkunft am Take,
// Prüf-Grund grenze_fehlt, aufnahme_start mit erkennung und ab_hier, dreh_text am Video, Korrektur auslassen.
// Alles Neue ist wahlweise: alte Daten bleiben lesbar. Erwartete Werte kommen aus den Bausteinen, nicht aus Kopf-Rechnungen.

@Suite("Daten-Format 2 für den dynamischen Dreh (DA17)")
struct DrehFormat2Tests {
    typealias D = DynamischerDrehTests
    typealias K = KorBau

    static func ereignis(_ art: EreignisArt, _ daten: [String: JSONWert]) -> Ereignis {
        Ereignis(drehId: D.dreh, geraetId: D.regie, zeitMs: 0, art: art, daten: daten)
    }

    // MARK: grenze

    @Test("grenze: jeder Tipp kommt nach Schreiben und Lesen gleich zurück")
    func grenzeHinUndZurueck() throws {
        let faelle: [Grenze] = [
            Grenze(tipp: .nochmal),
            Grenze(tipp: .nochmal, bereichId: D.bereichA),
            Grenze(tipp: .weiter, bereichId: D.bereichA),
            Grenze(tipp: .weiter, bereichId: D.bereichA, zielBereichId: D.bereichB),
            Grenze(tipp: .pille, bereichId: D.bereichA, zielBereichId: D.bereichB),
            Grenze(tipp: .pille, zielBereichId: D.bereichB),
        ]
        for inhalt in faelle {
            let e = Ereignis.grenze(drehId: D.dreh, regieId: D.regie, zeitMs: 1_000, inhalt: inhalt)
            let zurueck = try D.hinUndZurueck(e)
            #expect(zurueck == e)
            #expect(zurueck.dynamisch == DynamischesEreignis.grenze(inhalt))
            #expect(zurueck.maengel.isEmpty, "\(zurueck.maengel)")
        }
        #expect(EreignisArt.grenze.rawValue == "grenze")
        #expect(GrenzeTipp.allCases.map(\.rawValue) == ["nochmal", "weiter", "pille"])
    }

    @Test("grenze: kein Tipp, eine Pille ohne Ziel, Nochmal mit Ziel, fremdes Feld, schlechte Kennung sind Mängel")
    func grenzeMaengel() {
        let bereich: JSONWert = .text(D.bereichA.text)
        let faelle: [Ereignis] = [
            Self.ereignis(.grenze, [:]),
            Self.ereignis(.grenze, [DatenSchluessel.tipp: .text("spaeter")]),
            Self.ereignis(.grenze, [DatenSchluessel.tipp: .text("pille")]),
            Self.ereignis(.grenze, [DatenSchluessel.tipp: .text("nochmal"), DatenSchluessel.zielBereichId: bereich]),
            Self.ereignis(.grenze, [DatenSchluessel.tipp: .text("weiter"), DatenSchluessel.bereichId: .text("kein-uuid")]),
        ]
        for f in faelle {
            #expect(f.dynamisch == nil)
            #expect(!f.maengel.isEmpty)
        }
        // Ein fremdes Feld liest sich wie bei den anderen Arten (es wird übergangen), meldet aber einen Mangel.
        let fremd = Self.ereignis(.grenze, [DatenSchluessel.tipp: .text("weiter"), DatenSchluessel.takeId: bereich])
        #expect(!fremd.maengel.isEmpty)
    }

    // MARK: take_bewertet

    @Test("take_bewertet: nur Empfehlung, nur Nutzer und beide kommen gleich zurück, getrennt in zwei Feldern")
    func bewertetHinUndZurueck() throws {
        let regel = TakeEmpfehlung(wert: .gut, quelle: .regel)
        let ki = TakeEmpfehlung(wert: .teilsGut, quelle: .ki)
        let faelle: [TakeBewertet] = [
            TakeBewertet(takeId: D.take1, empfehlung: regel),
            TakeBewertet(takeId: D.take1, nutzer: .schlecht),
            TakeBewertet(takeId: D.take2, empfehlung: ki, nutzer: .gut),
        ]
        for inhalt in faelle {
            let e = Ereignis.takeBewertet(drehId: D.dreh, regieId: D.regie, zeitMs: 2_000, inhalt: inhalt)
            let zurueck = try D.hinUndZurueck(e)
            #expect(zurueck == e)
            #expect(zurueck.dynamisch == DynamischesEreignis.takeBewertet(inhalt))
            #expect(zurueck.maengel.isEmpty, "\(zurueck.maengel)")
            // Zwei getrennte Felder: was nicht gesetzt ist, steht nicht im Ereignis.
            #expect((e.daten[DatenSchluessel.empfehlung] != nil) == (inhalt.empfehlung != nil))
            #expect((e.daten[DatenSchluessel.nutzer] != nil) == (inhalt.nutzer != nil))
        }
        #expect(EreignisArt.takeBewertet.rawValue == "take_bewertet")
        #expect(EmpfehlungQuelle.allCases.map(\.rawValue) == ["regel", "ki"])
    }

    @Test("take_bewertet: die Empfehlung hat nie Einfluss auf die Bewertung des Nutzers")
    func bewertetGetrennt() throws {
        let nutzer = TakeBewertet(takeId: D.take1, nutzer: .gut)
        let danach = TakeBewertet(takeId: D.take1, empfehlung: TakeEmpfehlung(wert: .schlecht, quelle: .ki))
        let a = Ereignis.takeBewertet(drehId: D.dreh, regieId: D.regie, zeitMs: 1, inhalt: nutzer)
        let b = Ereignis.takeBewertet(drehId: D.dreh, regieId: D.regie, zeitMs: 2, inhalt: danach)
        // Die spätere Empfehlung trägt keine Bewertung des Nutzers, die frühere keine Empfehlung: jedes Feld bleibt, wo es steht.
        #expect(try #require(a.dynamisch) == DynamischesEreignis.takeBewertet(nutzer))
        #expect(b.daten[DatenSchluessel.nutzer] == nil)
        #expect(a.daten[DatenSchluessel.empfehlung] == nil)
    }

    @Test("take_bewertet: leer, Empfehlung ohne Quelle, Bewertung des Nutzers mit Quelle, unbekannter Wert sind Mängel")
    func bewertetMaengel() {
        let take: JSONWert = .text(D.take1.text)
        let gutOhneQuelle: JSONWert = .objekt([DatenSchluessel.wert: .text("gut")])
        let gutMitQuelle: JSONWert = .objekt([DatenSchluessel.wert: .text("gut"), DatenSchluessel.quelle: .text("ki")])
        let unbekannt: JSONWert = .objekt([DatenSchluessel.wert: .text("super")])
        let falscheQuelle: JSONWert = .objekt([DatenSchluessel.wert: .text("gut"), DatenSchluessel.quelle: .text("nutzer")])
        let faelle: [Ereignis] = [
            Self.ereignis(.takeBewertet, [DatenSchluessel.takeId: take]),
            Self.ereignis(.takeBewertet, [DatenSchluessel.nutzer: gutOhneQuelle]),
            Self.ereignis(.takeBewertet, [DatenSchluessel.takeId: take, DatenSchluessel.empfehlung: gutOhneQuelle]),
            Self.ereignis(.takeBewertet, [DatenSchluessel.takeId: take, DatenSchluessel.empfehlung: falscheQuelle]),
            Self.ereignis(.takeBewertet, [DatenSchluessel.takeId: take, DatenSchluessel.nutzer: gutMitQuelle]),
            Self.ereignis(.takeBewertet, [DatenSchluessel.takeId: take, DatenSchluessel.nutzer: unbekannt]),
        ]
        for f in faelle {
            #expect(f.dynamisch == nil)
            #expect(!f.maengel.isEmpty)
        }
        let fremd = Self.ereignis(.takeBewertet, [DatenSchluessel.takeId: take, DatenSchluessel.nutzer: gutOhneQuelle,
                                                  DatenSchluessel.bereichId: take])
        #expect(!fremd.maengel.isEmpty)
    }

    // MARK: Herkunft, ohne Erkennung, Grenze fehlt

    @Test("Take: Herkunft knopf, ohne Angabe (alt) die Stimme; der Wert ist der aus den Schlüsseln")
    func herkunft() throws {
        #expect(TakeHerkunft.knopf.rawValue == DatenSchluessel.herkunftKnopf)
        #expect(TakeHerkunft.allCases.map(\.rawValue) == ["stimme", "knopf", "hand"])
        let alt = ErkannterTake(takeId: D.take1, bereichId: D.bereichA, vonMs: 0, bisMs: 10, saetze: [], abdeckung: 100, ganz: true)
        #expect(alt.herkunft == nil)
        #expect(alt.herkunftWirksam == .stimme)
        for h in TakeHerkunft.allCases {
            let take = ErkannterTake(takeId: D.take1, bereichId: D.bereichA, vonMs: 0, bisMs: 10, saetze: [], herkunft: h)
            let e = Ereignis.takesErkannt(drehId: D.dreh, regieId: D.regie, zeitMs: 5,
                                          inhalt: TakesErkannt(clip: 1, takes: [take], pruefen: []))
            let zurueck = try D.hinUndZurueck(e)
            #expect(zurueck.maengel.isEmpty, "\(zurueck.maengel)")
            guard case .takesErkannt(let inhalt)? = zurueck.dynamisch else {
                Issue.record("takes_erkannt nicht gelesen")
                return
            }
            #expect(inhalt.takes.first == take)
            #expect(inhalt.takes.first?.herkunftWirksam == h)
        }
    }

    @Test("Take ohne Erkennung: ohne abdeckung und ganz gültig; nur eines von beiden ist ein Mangel")
    func ohneErkennung() throws {
        let ohne = ErkannterTake(takeId: D.take1, bereichId: D.bereichA, vonMs: 0, bisMs: 10, saetze: [], herkunft: .knopf)
        #expect(ohne.abdeckung == nil)
        #expect(ohne.ganz == nil)
        let e = Ereignis.takesErkannt(drehId: D.dreh, regieId: D.regie, zeitMs: 5, inhalt: TakesErkannt(clip: 1, takes: [ohne], pruefen: []))
        let text = try #require(String(data: try EreignisDatei.zeile(e), encoding: .utf8))
        #expect(!text.contains("abdeckung"))
        #expect(!text.contains("\"ganz\""))
        #expect(try D.hinUndZurueck(e).maengel.isEmpty)
        func take(_ extra: [String: JSONWert]) -> Ereignis {
            var o: [String: JSONWert] = [
                DatenSchluessel.takeId: .text(D.take1.text), DatenSchluessel.bereichId: .text(D.bereichA.text),
                DatenSchluessel.vonMs: .ganzzahl(0), DatenSchluessel.bisMs: .ganzzahl(10), DatenSchluessel.saetze: .liste([]),
            ]
            for (k, v) in extra { o[k] = v }
            return Self.ereignis(.takesErkannt, [DatenSchluessel.clip: .ganzzahl(1), DatenSchluessel.takes: .liste([.objekt(o)]),
                                                 DatenSchluessel.pruefen: .liste([])])
        }
        let nurAbdeckung = take([DatenSchluessel.abdeckung: .ganzzahl(80)])
        let nurGanz = take([DatenSchluessel.ganz: .wahrheit(true)])
        let schlechteHerkunft = take([DatenSchluessel.herkunft: .text("zauber")])
        for f in [nurAbdeckung, nurGanz, schlechteHerkunft] {
            #expect(f.dynamisch == nil)
            #expect(!f.maengel.isEmpty)
        }
        #expect(take([:]).dynamisch != nil)
    }

    @Test("Prüf-Grund grenze_fehlt: Gruppe, Vorschläge, Rundweg")
    func grenzeFehlt() throws {
        #expect(PruefGrund.grenzeFehlt.rawValue == "grenze_fehlt")
        let stueck = PruefStueck(pruefId: D.pruef1, vonMs: 100, bisMs: 900, grund: .grenzeFehlt, vorschlag: [D.bereichB])
        let e = Ereignis.takesErkannt(drehId: D.dreh, regieId: D.regie, zeitMs: 5, inhalt: TakesErkannt(clip: 1, takes: [], pruefen: [stueck]))
        let zurueck = try D.hinUndZurueck(e)
        #expect(zurueck.maengel.isEmpty, "\(zurueck.maengel)")
        #expect(zurueck.dynamisch == DynamischesEreignis.takesErkannt(TakesErkannt(clip: 1, takes: [], pruefen: [stueck])))
        // Ohne Vorschlag: zu wenig, wie bei den anderen Gründen der Gruppe „unklar“.
        let leer = PruefStueck(pruefId: D.pruef1, vonMs: 100, bisMs: 900, grund: .grenzeFehlt, vorschlag: [])
        let schlecht = Ereignis.takesErkannt(drehId: D.dreh, regieId: D.regie, zeitMs: 5, inhalt: TakesErkannt(clip: 1, takes: [], pruefen: [leer]))
        #expect(schlecht.dynamisch == nil)
        #expect(!schlecht.maengel.isEmpty)
    }

    // MARK: aufnahme_start

    @Test("aufnahme_start: erkennung und ab_hier sind wahlweise; ohne sie bleibt das Ereignis wie vorher")
    func aufnahmeStartFelder() throws {
        let alt = Ereignis.aufnahmeStart(drehId: D.dreh, regieId: D.regie, zeitMs: 0, bereichId: D.bereichA)
        #expect(alt.daten.count == 1)
        #expect(alt.aufnahmeErkennung == nil)
        #expect(alt.aufnahmeAbHier == false)
        #expect(alt.dynamisch == DynamischesEreignis.aufnahmeStart(bereichId: D.bereichA))
        let neu = Ereignis.aufnahmeStart(drehId: D.dreh, regieId: D.regie, zeitMs: 0, bereichId: D.bereichA, erkennung: false, abHier: true)
        let zurueck = try D.hinUndZurueck(neu)
        #expect(zurueck == neu)
        #expect(zurueck.aufnahmeErkennung == false)
        #expect(zurueck.aufnahmeAbHier)
        #expect(zurueck.aufnahmeBereichId == D.bereichA)
        #expect(zurueck.maengel.isEmpty)
        let schlecht = Self.ereignis(.aufnahmeStart, [DatenSchluessel.bereichId: .text(D.bereichA.text), DatenSchluessel.erkennung: .text("ja")])
        #expect(!schlecht.maengel.isEmpty)
    }

    // MARK: dreh_text am Video

    @Test("Video: dreh_text ist wahlweise; ohne die Angabe gilt die Vorgabe des Nutzers")
    func drehText() throws {
        let kanal = Kennung()
        let am = Zeitpunkt(millisekunden: 1_800_000_000_000)
        var video = Video(kanalId: kanal, titel: "Test", angelegtAm: am)
        #expect(video.drehText == nil)
        let ohne = String(decoding: try Kodierung.schreiben(video), as: UTF8.self)
        #expect(!ohne.contains("dreh_text"))
        #expect(video.wirksamerDrehText(vorgabe: .ablesen) == .ablesen)
        #expect(video.wirksamerDrehText(vorgabe: .frei) == .frei)
        video.drehText = .frei
        let wort = try #require(try JSONSerialization.jsonObject(with: Kodierung.schreiben(video)) as? [String: Any])
        #expect(wort["dreh_text"] as? String == "frei")
        #expect(try Kodierung.lesen(Video.self, aus: Kodierung.schreiben(video)) == video)
        #expect(video.wirksamerDrehText(vorgabe: .ablesen) == .frei)
        #expect(video.maengel.isEmpty)
    }

    // MARK: auslassen

    static func auslassung(_ nr: Int, quelle: AuslassenQuelle, zustand: AuslassenZustand, von: Int = 4_000, bis: Int = 5_500,
                           ersetzt: Kennung? = nil) -> Korrektur {
        .neueAuslassung(dreh: RohBau.dreh1, clip: 1, vonMs: von, bisMs: bis, quelle: quelle, zustand: zustand, grund: "versprecher",
                        ersetzt: ersetzt, am: K.spaeter(nr), id: K.id(nr))
    }

    @Test("auslassen: Vorschlag, dann angenommen: eine wirksame Auslassung, die gilt")
    func auslassenAngenommen() throws {
        let vorschlag = Self.auslassung(1, quelle: .ki, zustand: .vorschlag)
        let dokument0 = K.dokument([vorschlag])
        #expect(dokument0.wirksameAuslassungen == [vorschlag])
        #expect(dokument0.geltendeAuslassungen.isEmpty)
        let annahme = Self.auslassung(2, quelle: .ki, zustand: .gilt, ersetzt: vorschlag.id)
        let dokument = K.dokument([vorschlag, annahme])
        #expect(dokument.maengel.isEmpty, "\(dokument.maengel)")
        #expect(dokument.wirksameAuslassungen == [annahme])
        #expect(dokument.geltendeAuslassungen == [annahme])
        let zurueck = try Kodierung.lesen(SchnittDokument.self, aus: Kodierung.schreiben(dokument))
        #expect(zurueck == dokument)
    }

    @Test("auslassen: Vorschlag, dann abgelehnt: eine wirksame, aber keine geltende; eine zweite Spanne bleibt daneben")
    func auslassenAbgelehnt() {
        let vorschlag = Self.auslassung(1, quelle: .ki, zustand: .vorschlag)
        let ablehnung = Self.auslassung(2, quelle: .ki, zustand: .abgelehnt, ersetzt: vorschlag.id)
        let andere = Self.auslassung(3, quelle: .hand, zustand: .gilt, von: 9_000, bis: 9_800)
        let dokument = K.dokument([vorschlag, ablehnung, andere])
        #expect(dokument.wirksameAuslassungen == [ablehnung, andere])
        #expect(dokument.geltendeAuslassungen == [andere])
    }

    @Test("auslassen: eine Kette von Änderungen (Vorschlag, gilt, abgelehnt) ergibt die letzte; auch wenn sie auf die erste zeigt")
    func auslassenKette() {
        let eins = Self.auslassung(1, quelle: .ki, zustand: .vorschlag)
        let zwei = Self.auslassung(2, quelle: .ki, zustand: .gilt, ersetzt: eins.id)
        let drei = Self.auslassung(3, quelle: .ki, zustand: .abgelehnt, ersetzt: zwei.id)
        #expect(K.dokument([eins, zwei, drei]).wirksameAuslassungen == [drei])
        let nachErster = Self.auslassung(3, quelle: .ki, zustand: .abgelehnt, ersetzt: eins.id)
        #expect(K.dokument([eins, zwei, nachErster]).wirksameAuslassungen == [nachErster])
    }

    @Test("auslassen: wird die spätere Korrektur zurückgenommen (entfernt), gilt wieder die frühere")
    func auslassenZurueckgenommen() {
        let vorschlag = Self.auslassung(1, quelle: .ki, zustand: .vorschlag)
        let annahme = Self.auslassung(2, quelle: .ki, zustand: .gilt, ersetzt: vorschlag.id)
        var dokument = K.dokument([vorschlag, annahme])
        dokument.entfernt = [annahme.id]
        #expect(dokument.wirksameAuslassungen == [vorschlag])
        #expect(dokument.geltendeAuslassungen.isEmpty)
        dokument.entfernt = [vorschlag.id, annahme.id]
        #expect(dokument.wirksameAuslassungen.isEmpty)
    }

    @Test("auslassen: Mängel (Teil, Spanne, Vorschlag von Hand, Grund, fehlende Felder, fremde Felder)")
    func auslassenMaengel() {
        func maengel(_ k: Korrektur) -> [Mangel] { K.dokument([k]).maengel }
        #expect(maengel(Self.auslassung(1, quelle: .hand, zustand: .gilt)).isEmpty)
        var mitTeil = Self.auslassung(1, quelle: .hand, zustand: .gilt)
        mitTeil.teilId = K.teil1
        #expect(maengel(mitTeil).map(\.pfad) == ["korrekturen/\(mitTeil.id.text)/teil_id"])
        #expect(!maengel(Self.auslassung(1, quelle: .hand, zustand: .gilt, von: 5_000, bis: 5_000)).isEmpty)
        #expect(!maengel(Self.auslassung(1, quelle: .hand, zustand: .gilt, von: 5_000, bis: 4_000)).isEmpty)
        #expect(!maengel(Self.auslassung(1, quelle: .hand, zustand: .vorschlag)).isEmpty)
        var schlechterGrund = Self.auslassung(1, quelle: .hand, zustand: .gilt)
        schlechterGrund.grund = "Zu Lang!"
        #expect(!maengel(schlechterGrund).isEmpty)
        var ohneZustand = Self.auslassung(1, quelle: .hand, zustand: .gilt)
        ohneZustand.zustand = nil
        #expect(!maengel(ohneZustand).isEmpty)
        var fremd = Self.auslassung(1, quelle: .hand, zustand: .gilt)
        fremd.text = "zu viel"
        #expect(!maengel(fremd).isEmpty)
        // Jede andere Art verlangt weiter ihren Teil.
        var ohneTeil = Korrektur.neueKamera(.c, teil: K.teil1, am: K.spaeter(2))
        ohneTeil.teilId = nil
        #expect(!maengel(ohneTeil).isEmpty)
    }

    @Test("auslassen: ein Vorschlag ändert den Rohschnitt nicht, „gilt“ nimmt die Spanne heraus (DA20)")
    func rohschnittUnveraendert() throws {
        let ohne = K.einTake([])
        let vorschlag = Self.auslassung(1, quelle: .ki, zustand: .vorschlag, von: 12_000, bis: 14_000)
        let gilt = Self.auslassung(2, quelle: .hand, zustand: .gilt, von: 15_000, bis: 16_000)
        #expect(K.einTake([vorschlag]) == ohne)
        let mit = K.einTake([vorschlag, gilt])
        let vorher = try #require(ohne.stuecke.first)
        let nachher = try #require(mit.stuecke.first)
        let weg = gilt.bisMs.map { b in b - (gilt.vonMs ?? 0) } ?? 0
        #expect(nachher.dauerMs == vorher.dauerMs - weg)
        let ids = nachher.auslassungen.map { $0.korrekturIds }
        #expect(ids == [[gilt.id]])
        // Im Klartext je Teil taucht die Auslassung nicht auf (sie gehört zu keinem Teil).
        let dokument = K.dokument([vorschlag, gilt])
        let zeilen = SchnittKorrekturen.zeilen(teil: K.teil1, in: dokument)
        #expect(zeilen.isEmpty)
    }

    // MARK: Beispiele

    @Test("Beispiel-Dreh: Tipps, Take aus den Tipps, Grenze fehlt, Bewertungen; Video mit dreh_text")
    func beispielFormat2() throws {
        let ereignisse = try DrehBeispiele.ereignisse("dynamisch")
        var tipps: [GrenzeTipp] = []
        var bewertungen: [TakeBewertet] = []
        var herkuenfte: [TakeHerkunft] = []
        var gruende: [PruefGrund] = []
        var starts: [Ereignis] = []
        for e in ereignisse {
            switch e.dynamisch {
            case .grenze(let g)?: tipps.append(g.tipp)
            case .takeBewertet(let b)?: bewertungen.append(b)
            case .takesErkannt(let t)?:
                for take in t.takes { herkuenfte.append(take.herkunftWirksam) }
                for p in t.pruefen { gruende.append(p.grund) }
            default: break
            }
            if e.art == .aufnahmeStart { starts.append(e) }
        }
        #expect(tipps == [.nochmal, .pille, .weiter])
        #expect(Set(herkuenfte) == [.stimme, .knopf])
        #expect(gruende.contains(.grenzeFehlt))
        #expect(bewertungen.count == 3)
        #expect(bewertungen.contains { $0.empfehlung != nil && $0.nutzer != nil })
        #expect(bewertungen.contains { $0.empfehlung != nil && $0.nutzer == nil })
        #expect(bewertungen.contains { $0.empfehlung == nil && $0.nutzer != nil })
        #expect(starts.count == 3)
        #expect(starts.contains { $0.aufnahmeErkennung == false })
        #expect(starts.contains { $0.aufnahmeAbHier })
        let video = try Kodierung.lesen(Video.self, aus: Data(contentsOf: D.beispielOrdner.appendingPathComponent("dynamisch/video/rakete.json")))
        #expect(video.drehText == .frei)
    }

    @Test("Beispiel-Schnitt mit Auslassungen: lesbar, ohne Mangel, eine geltende, eine abgelehnte")
    func beispielSchnitt() throws {
        let daten = try Data(contentsOf: D.beispielOrdner.appendingPathComponent("dynamisch/schnitt/rakete.json"))
        let dokument = try Kodierung.lesen(SchnittDokument.self, aus: daten)
        #expect(dokument.maengel.isEmpty, "\(dokument.maengel)")
        #expect(try Kodierung.lesen(SchnittDokument.self, aus: Kodierung.schreiben(dokument)) == dokument)
        #expect(dokument.korrekturen.count == 3)
        #expect(dokument.wirksameAuslassungen.count == 2)
        #expect(dokument.geltendeAuslassungen.count == 1)
        #expect(dokument.wirksameAuslassungen.contains { $0.zustand == .abgelehnt && $0.quelle == .hand })
    }

    @Test("Alte Takes und alte Ereignisse der anderen Beispiele sind unverändert lesbar")
    func alteDatenBleiben() throws {
        for name in ["teil_fuer_teil", "in_einem_durch", "nachdrehen"] {
            for e in try DrehBeispiele.ereignisse(name) {
                #expect(e.dynamisch == nil, "\(name): \(e.art.rawValue)")
                #expect(e.maengel.isEmpty, "\(name): \(e.art.rawValue)")
            }
        }
        let alle = try DrehBeispiele.ereignisse("dynamisch")
        var alteTakes = 0
        for e in alle {
            guard case .takesErkannt(let t)? = e.dynamisch else { continue }
            for take in t.takes where take.herkunft == nil {
                alteTakes += 1
                #expect(take.abdeckung != nil)
                #expect(take.herkunftWirksam == .stimme)
            }
        }
        #expect(alteTakes == 4)
    }
}
