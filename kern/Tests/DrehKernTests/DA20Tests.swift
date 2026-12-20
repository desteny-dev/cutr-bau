import Foundation
import Testing
@testable import DrehKern

/// Auftrag DA20: Auslassung und Stille im Rohschnitt. Erfundene Drehs; erwartete Zahlen nur aus dem Auftrag
/// (Beispiel 6,35–8,75 s) oder als Vergleich vorher/nachher.
@Suite("DA20 Auslassung")
struct DA20Tests {
    // MARK: Hilfen

    /// Ein Teil, ein Take von 0 s bis 20 s (wie im Auftrag), nur die Regie D mit einem Clip 0 … 20 s.
    static let plan = RohBau.plan([[RohBau.teil(1)]])
    static let dreh = RohBau.dreh(RohBau.dreh1, [.aufnahmeStart(0), .take(1, 0, 20_000, .gut), .merken(10_000),
                                                 .aufnahmeEnde(20_000)])
    static let clipD = RohBau.clip(RohBau.d, start: 0, dauer: 20_000)

    /// Wörter (Dreh-Zeit = Zeit im Clip, der Clip beginnt bei 0).
    static func transkript(_ woerter: [(Int, Int)]) -> Transkript {
        Transkript(id: RohBau.kennung(7_000), clipId: clipD.id, sprache: "de",
                   woerter: woerter.enumerated().map { i, w in Wort(wort: "Wort\(i)", vonMs: w.0, bisMs: w.1) })
    }

    /// Beispiel des Auftrags: Wörter enden bei 6,2 s und gehen bei 8,9 s weiter.
    static let beispielWoerter = transkript([(200, 3_000), (3_100, 6_200), (8_900, 12_000), (12_100, 19_800)])
    /// Grenze 0,7 s, Rand 0,15 s.
    static let beispielEinstellung = StilleEinstellung(an: true, grenzeMs: 700, randMs: 150)

    static func eingabe(_ woerter: Transkript? = DA20Tests.beispielWoerter,
                        stille: StilleEinstellung = DA20Tests.beispielEinstellung,
                        korrekturen: [Korrektur] = [], weitere: [AuslassungsSpanne] = []) -> RohschnittEingabe {
        RohschnittEingabe(plan: plan, drehs: [dreh], clips: [clipD], geraete: [RohBau.d], korrekturen: korrekturen,
                          stille: stille, transkripte: woerter.map { [$0] } ?? [], weitereAuslassungen: weitere)
    }

    static func rechnen(_ woerter: Transkript? = DA20Tests.beispielWoerter,
                        stille: StilleEinstellung = DA20Tests.beispielEinstellung,
                        korrekturen: [Korrektur] = [], weitere: [AuslassungsSpanne] = []) -> Rohschnitt {
        Rohschnitt.rechnen(eingabe(woerter, stille: stille, korrekturen: korrekturen, weitere: weitere))
    }

    /// Der Rohschnitt ohne jede Auslassung (wie vor DA20).
    static var ohne: Rohschnitt { rechnen(nil, stille: .aus) }

    static func auslassung(_ nr: Int, _ quelle: AuslassenQuelle, _ zustand: AuslassenZustand, von: Int, bis: Int,
                           ersetzt: Kennung? = nil) -> Korrektur {
        .neueAuslassung(dreh: RohBau.dreh1, clip: 1, vonMs: von, bisMs: bis, quelle: quelle, zustand: zustand,
                        ersetzt: ersetzt, am: Zeitpunkt(millisekunden: 1_800_000_000_000 + nr * 1000),
                        id: RohBau.kennung(8_000 + nr))
    }

    /// Für jedes Stück: Länge im Film + Auslassungen = Länge im Dreh; was bleibt, überlappt nicht und liegt im Stück;
    /// der Film ist lückenlos.
    static func summeStimmt(_ r: Rohschnitt) -> Bool {
        var film = 0
        for s in r.stuecke {
            let imDreh = s.drehBisMs - s.drehVonMs
            let zusammen = s.dauerMs + s.ausgelassenMs
            guard zusammen == imDreh, s.filmVonMs == film else { return false }
            var ab = s.drehVonMs
            var behalten = 0
            for b in s.behalten {
                guard b.vonMs >= ab, b.bisMs > b.vonMs, b.bisMs <= s.drehBisMs else { return false }
                ab = b.bisMs
                behalten += b.dauerMs
            }
            guard behalten == s.dauerMs else { return false }
            film = s.filmBisMs
        }
        return film == r.dauerMs
    }

    // MARK: Beispiel des Auftrags

    @Test("Beispiel: Grenze 0,7 s, Rand 0,15 s → Auslassung 6,35–8,75 s, der Film ist 2,4 s kürzer")
    func beispiel() throws {
        let vorher = Self.ohne
        let nachher = Self.rechnen()
        let s = try #require(nachher.stuecke.first)
        #expect(s.auslassungen == [RohschnittAuslassung(vonMs: 6_350, bisMs: 8_750, herkunft: [.stille])])
        let kuerzer = vorher.dauerMs - nachher.dauerMs
        #expect(kuerzer == 2_400)
        #expect(Self.summeStimmt(nachher))
        // Takes und Kamerawahl bleiben gleich.
        let v = try #require(vorher.stuecke.first)
        #expect(s.take == v.take)
        #expect(s.kamera == v.kamera)
        #expect(s.drehVonMs == v.drehVonMs)
        #expect(s.drehBisMs == v.drehBisMs)
        #expect(nachher.unsicher == vorher.unsicher)
    }

    @Test("Beispiel: Merken hinter der Auslassung rückt im Film um die Auslassung nach vorn")
    func merkenVerschoben() throws {
        let vorher = try #require(Self.ohne.marker.first { $0.art == .merken })
        let nachher = try #require(Self.rechnen().marker.first { $0.art == .merken })
        let ruck = vorher.filmMs - nachher.filmMs
        #expect(ruck == 2_400)
    }

    @Test("Beispiel: Bau-Plan und Film haben zwei Stücke mit einem Schnitt, die Datei springt über die Auslassung")
    func bauPlanGeteilt() throws {
        let r = Self.rechnen()
        let plan = BauPlan.bauen(r, clips: [Self.clipD], material: [], vorhandeneDateien: [Self.clipD.dateiname])
        let stuecke = plan.abschnitte.flatMap { $0.stuecke }
        try #require(stuecke.count == 2)
        #expect(stuecke[0].bild.bisMs == 6_350)
        #expect(stuecke[1].bild.vonMs == 8_750)
        #expect(stuecke[1].filmVonMs == stuecke[0].filmBisMs)
        #expect(stuecke[1].filmBisMs == r.dauerMs)
        let ton0 = try #require(stuecke[0].ton)
        let ton1 = try #require(stuecke[1].ton)
        #expect(ton0.bisMs == stuecke[0].bild.bisMs)
        #expect(ton1.vonMs == stuecke[1].bild.vonMs)
        let film = Film.aus(plan)
        #expect(film.schnitte == [stuecke[0].filmBisMs])
        // Ohne Auslassung: ein Stück wie vorher.
        let vorher = BauPlan.bauen(Self.ohne, clips: [Self.clipD], material: [], vorhandeneDateien: [Self.clipD.dateiname])
        #expect(vorher.abschnitte.flatMap { $0.stuecke }.count == 1)
    }

    @Test("FilmBau nimmt Einstellung und Transkripte an; ohne Angabe bleibt der Film wie vorher")
    func filmBau() {
        let ohne = FilmBau.bauen(plan: Self.plan, drehs: [Self.dreh], clips: [Self.clipD], geraete: [RohBau.d],
                                 vorhandeneDateien: [Self.clipD.dateiname])
        let mit = FilmBau.bauen(plan: Self.plan, drehs: [Self.dreh], clips: [Self.clipD], geraete: [RohBau.d],
                                vorhandeneDateien: [Self.clipD.dateiname], stille: Self.beispielEinstellung,
                                transkripte: [Self.beispielWoerter])
        #expect(ohne.rohschnitt == Self.ohne)
        #expect(mit.rohschnitt == Self.rechnen())
        let mehr = mit.film.stuecke.count - ohne.film.stuecke.count
        #expect(mehr == 1)
    }

    // MARK: Ränder

    @Test("Rand am Anfang und Ende des Takes: lange Stille davor und danach fällt bis auf den Rand heraus")
    func randAmTake() throws {
        let woerter = Self.transkript([(3_000, 4_000), (4_100, 6_000)])
        let rand = Self.beispielEinstellung.randMs
        let s = try #require(Self.rechnen(woerter).stuecke.first)
        let v = try #require(Self.ohne.stuecke.first)
        let erwartet = [
            RohschnittAuslassung(vonMs: v.drehVonMs, bisMs: 3_000 - rand, herkunft: [.stille]),
            RohschnittAuslassung(vonMs: 6_000 + rand, bisMs: v.drehBisMs, herkunft: [.stille]),
        ]
        #expect(s.auslassungen == erwartet)
        let behalten = s.behalten
        let bleibt = [DrehSpanne(vonMs: 3_000 - rand, bisMs: 6_000 + rand)]
        #expect(behalten == bleibt)
        #expect(Self.summeStimmt(Self.rechnen(woerter)))
    }

    @Test("Rand: Sprechen bis kurz an den Rand des Takes lässt Anfang und Ende stehen")
    func kurzVorDemRand() throws {
        // Lücken zum Rand kürzer als die Grenze (0,7 s).
        let woerter = Self.transkript([(500, 9_000), (9_200, 19_500)])
        let s = try #require(Self.rechnen(woerter).stuecke.first)
        #expect(s.auslassungen.isEmpty)
        #expect(Self.rechnen(woerter) == Self.ohne)
    }

    @Test("Stille-Regel: Lücke genau so lang wie die Grenze bleibt; Rand nie über das Stück hinaus")
    func grenzeGenau() {
        let e = StilleEinstellung(an: true, grenzeMs: 700, randMs: 150)
        let sprechen = [Sprechstelle(drehId: RohBau.dreh1, vonMs: 1_000, bisMs: 2_000, quelle: .wort),
                        Sprechstelle(drehId: RohBau.dreh1, vonMs: 2_700, bisMs: 3_000, quelle: .wort)]
        let genau = Auslassungen.stille(sprechen, vonMs: 900, bisMs: 3_100, einstellung: e)
        #expect(genau.isEmpty)
        // Ein Wort, das über das Stück hinausreicht, zählt nur im Stück.
        let ueber = [Sprechstelle(drehId: RohBau.dreh1, vonMs: -500, bisMs: 400, quelle: .wort)]
        let stille = Auslassungen.stille(ueber, vonMs: 0, bisMs: 5_000, einstellung: e)
        let danach = [DrehSpanne(vonMs: 400 + e.randMs, bisMs: 5_000)]
        #expect(stille == danach)
        // Ohne Sprechstelle: keine Stille (nichts zu schützen, nichts zu schneiden).
        #expect(Auslassungen.stille([], vonMs: 0, bisMs: 5_000, einstellung: e).isEmpty)
    }

    // MARK: Überlappung

    @Test("Hand und Stille überlappen: eine Auslassung, beide Herkünfte, nichts doppelt abgezogen")
    func handUndStille() throws {
        let hand = Self.auslassung(1, .hand, .gilt, von: 6_000, bis: 7_000)
        let r = Self.rechnen(korrekturen: [hand])
        let s = try #require(r.stuecke.first)
        let stille = try #require(Self.rechnen().stuecke.first?.auslassungen.first)
        #expect(s.auslassungen == [RohschnittAuslassung(vonMs: 6_000, bisMs: stille.bisMs, herkunft: [.stille, .hand],
                                                        korrekturIds: [hand.id])])
        let weg = Self.ohne.dauerMs - r.dauerMs
        let erwartet = stille.bisMs - 6_000
        #expect(weg == erwartet)
        #expect(Self.summeStimmt(r))
    }

    @Test("Zwei Auslassungen von Hand überlappen sich: einmal gezählt; Hand ohne Stille wirkt auch bei Stille aus")
    func handUndHand() throws {
        let eins = Self.auslassung(1, .hand, .gilt, von: 1_000, bis: 3_000)
        let zwei = Self.auslassung(2, .hand, .gilt, von: 2_000, bis: 4_000)
        let r = Self.rechnen(nil, stille: .aus, korrekturen: [eins, zwei])
        let s = try #require(r.stuecke.first)
        #expect(s.auslassungen == [RohschnittAuslassung(vonMs: 1_000, bisMs: 4_000, herkunft: [.hand],
                                                        korrekturIds: [eins.id, zwei.id])])
        let weg = Self.ohne.dauerMs - r.dauerMs
        #expect(weg == 3_000)
        #expect(Self.summeStimmt(r))
    }

    @Test("Auslassung über den Rand des Stücks: nur der Teil im Stück zählt; anderer Dreh zählt nicht")
    func uberDenRand() throws {
        let rand = Self.auslassung(1, .hand, .gilt, von: 18_000, bis: 25_000)
        var fremd = Self.auslassung(2, .hand, .gilt, von: 1_000, bis: 2_000)
        fremd.drehId = RohBau.dreh2
        let r = Self.rechnen(nil, stille: .aus, korrekturen: [rand, fremd])
        let s = try #require(r.stuecke.first)
        #expect(s.auslassungen == [RohschnittAuslassung(vonMs: 18_000, bisMs: s.drehBisMs, herkunft: [.hand],
                                                        korrekturIds: [rand.id])])
        #expect(Self.summeStimmt(r))
    }

    // MARK: Aus

    @Test("Abgeschaltet: der Film wie vorher, auch mit Wörtern")
    func abgeschaltet() {
        let aus = StilleEinstellung(an: false, grenzeMs: 700, randMs: 150)
        #expect(Self.rechnen(stille: aus) == Self.ohne)
        #expect(Self.rechnen(stille: .aus) == Self.ohne)
        // Schalter am Video: aus schlägt die Vorgabe, nil nimmt die Vorgabe.
        let video = Video(kanalId: RohBau.kennung(1), titel: "Probe", stilleAuslassen: false,
                          angelegtAm: Zeitpunkt(millisekunden: 1_800_000_000_000))
        #expect(!StilleEinstellung.fuer(video: video, vorgabeModus: .frei).an)
        var ohneAngabe = video
        ohneAngabe.stilleAuslassen = nil
        #expect(StilleEinstellung.fuer(video: ohneAngabe, vorgabeModus: .frei).an)
        #expect(!StilleEinstellung.fuer(video: ohneAngabe, vorgabeModus: .frei, vorgabeAn: false).an)
    }

    @Test("Ablesen braucht weniger, Frei mehr: die Grenze hängt an der Art zu sprechen (Video vor Vorgabe)")
    func grenzeJeArt() {
        #expect(StilleEinstellung.vorgabe(.ablesen).grenzeMs == Sprechauswertung.schwelleAblesenMs)
        #expect(StilleEinstellung.vorgabe(.frei).grenzeMs == Sprechauswertung.schwelleFreiMs)
        #expect(StilleEinstellung.vorgabe(.frei).randMs == Erkennung.randMs)
        let frei = Video(kanalId: RohBau.kennung(1), titel: "Probe", drehText: .frei,
                         angelegtAm: Zeitpunkt(millisekunden: 1_800_000_000_000))
        #expect(StilleEinstellung.fuer(video: frei, vorgabeModus: .ablesen) == StilleEinstellung.vorgabe(.frei))
        // Eine Pause von 2 s: bei Frei heraus, bei Ablesen nicht.
        let woerter = Self.transkript([(200, 5_000), (7_000, 19_800)])
        let beiFrei = Self.rechnen(woerter, stille: .vorgabe(.frei))
        let beiAblesen = Self.rechnen(woerter, stille: .vorgabe(.ablesen))
        #expect(beiFrei.dauerMs < Self.ohne.dauerMs)
        #expect(beiAblesen == Self.ohne)
    }

    // MARK: KI und Zustand

    @Test("KI-Vorschlag ohne Bestätigung ändert nichts; angenommen wirkt er mit Herkunft KI")
    func kiVorschlag() throws {
        let vorschlag = Self.auslassung(1, .ki, .vorschlag, von: 12_500, bis: 14_000)
        #expect(Self.rechnen(nil, stille: .aus, korrekturen: [vorschlag]) == Self.ohne)
        #expect(Self.rechnen(korrekturen: [vorschlag]) == Self.rechnen())
        let ja = Self.auslassung(2, .ki, .gilt, von: 12_500, bis: 14_000, ersetzt: vorschlag.id)
        let r = Self.rechnen(nil, stille: .aus, korrekturen: [vorschlag, ja])
        let s = try #require(r.stuecke.first)
        #expect(s.auslassungen == [RohschnittAuslassung(vonMs: 12_500, bisMs: 14_000, herkunft: [.ki], korrekturIds: [ja.id])])
        // Abgelehnt: wieder wie vorher.
        let nein = Self.auslassung(3, .ki, .abgelehnt, von: 12_500, bis: 14_000, ersetzt: ja.id)
        #expect(Self.rechnen(nil, stille: .aus, korrekturen: [vorschlag, ja, nein]) == Self.ohne)
    }

    @Test("„abgelehnt“ holt eine gerechnete Stille zurück, auch nur zum Teil")
    func abgelehntHoltZurueck() throws {
        let ganz = Self.auslassung(1, .hand, .abgelehnt, von: 6_000, bis: 9_000)
        #expect(Self.rechnen(korrekturen: [ganz]) == Self.ohne)
        let teil = Self.auslassung(2, .hand, .abgelehnt, von: 6_000, bis: 7_000)
        let s = try #require(Self.rechnen(korrekturen: [teil]).stuecke.first)
        let stille = try #require(Self.rechnen().stuecke.first?.auslassungen.first)
        #expect(s.auslassungen == [RohschnittAuslassung(vonMs: 7_000, bisMs: stille.bisMs, herkunft: [.stille])])
    }

    @Test("Weitere gerechnete Spannen (Nochmal) wirken wie Stille, nur im eigenen Dreh")
    func nochmal() throws {
        let gerechnet = GerechneteAuslassung(clip: 1, vonMs: 14_000, bisMs: 15_000, takeId: RohBau.kennung(9))
        let weitere = [AuslassungsSpanne(gerechnet, drehId: RohBau.dreh1),
                       AuslassungsSpanne(drehId: RohBau.dreh2, vonMs: 1_000, bisMs: 2_000)]
        let r = Self.rechnen(nil, stille: .aus, weitere: weitere)
        let s = try #require(r.stuecke.first)
        #expect(s.auslassungen == [RohschnittAuslassung(vonMs: 14_000, bisMs: 15_000, herkunft: [.nochmal])])
        #expect(Self.summeStimmt(r))
    }

    @Test("Sprechstellen aus der Lautstärke (DA16) zählen wie Wörter, ohne Umbau")
    func lautstaerke() {
        let laut = [Sprechstelle(drehId: RohBau.dreh1, vonMs: 200, bisMs: 6_200, quelle: .lautstaerke),
                    Sprechstelle(drehId: RohBau.dreh1, vonMs: 8_900, bisMs: 19_800, quelle: .lautstaerke)]
        let e = RohschnittEingabe(plan: Self.plan, drehs: [Self.dreh], clips: [Self.clipD], geraete: [RohBau.d],
                                  stille: Self.beispielEinstellung, sprechstellen: laut)
        #expect(Rohschnitt.rechnen(e) == Self.rechnen())
    }

    // MARK: Gespeichertes

    @Test("Alte Videos laden weiter (ohne stille_auslassen), das neue Feld übersteht Hin und Zurück")
    func alteVideos() throws {
        let videos = try Beispiele.alle(Video.self, "video")
        try #require(!videos.isEmpty)
        #expect(videos.allSatisfy { $0.stilleAuslassen == nil })
        var v = videos[0]
        v.stilleAuslassen = false
        let daten = try Kodierung.schreiben(v)
        let text = String(decoding: daten, as: UTF8.self)
        #expect(text.contains("\"stille_auslassen\":false") || text.contains("\"stille_auslassen\" : false"))
        let zurueck = try Kodierung.lesen(Video.self, aus: daten)
        #expect(zurueck == v)
        // Ohne Angabe wird das Feld nicht geschrieben (alte Leser bleiben ungestört).
        let ohne = String(decoding: try Kodierung.schreiben(videos[0]), as: UTF8.self)
        #expect(!ohne.contains("stille_auslassen"))
    }

    @Test("Alter Rohschnitt (ohne auslassungen) lädt; Stück ohne Auslassung schreibt das Feld nicht")
    func alterRohschnitt() throws {
        let alt = try Kodierung.lesen(Rohschnitt.self, aus: RohschnittBeispiel.erwartetDaten())
        try #require(!alt.stuecke.isEmpty)
        #expect(alt.stuecke.allSatisfy { $0.auslassungen.isEmpty })
        let ohne = String(decoding: try Kodierung.schreiben(Self.ohne), as: UTF8.self)
        #expect(!ohne.contains("auslassungen"))
        let mit = Self.rechnen()
        let zurueck = try Kodierung.lesen(Rohschnitt.self, aus: Kodierung.schreiben(mit))
        #expect(zurueck == mit)
    }

    // MARK: Day 13

    /// Der Dreh aus `beispiele/day13/` mit Transkript; Stille nach der Vorgabe des Kontos und dem Video Day 13.
    static func day13(stille: Bool) throws -> Rohschnitt {
        let plan = try Beispiele.lesen(Plan.self, "plan", "day13")
        let dreh = try Beispiele.lesen(Dreh.self, "dreh", "day13_l01")
        let ereignisse = try Beispiele.alle(Ereignis.self, "ereignis")
        let video = try Beispiele.lesen(Video.self, "video", "day13")
        let nutzer = try Beispiele.lesen(Nutzer.self, "nutzer", "konto")
        let einstellung = stille ? StilleEinstellung.fuer(video: video, vorgabeModus: nutzer.drehText) : .aus
        return Rohschnitt.rechnen(RohschnittEingabe(
            plan: plan, drehs: [DrehMitEreignissen(dreh: dreh, ereignisse: ereignisse)],
            clips: try Beispiele.alle(Clip.self, "clip"), geraete: try Beispiele.alle(Geraet.self, "geraet"),
            stille: einstellung, transkripte: try Beispiele.alle(Transkript.self, "transkript")))
    }

    @Test("Day 13: Film vorher und nachher; Summe der Längen stimmt, Takes und Kameras gleich")
    func day13VorherNachher() throws {
        let vorher = try Self.day13(stille: false)
        let nachher = try Self.day13(stille: true)
        try #require(!vorher.stuecke.isEmpty)
        #expect(nachher.dauerMs < vorher.dauerMs)
        #expect(Self.summeStimmt(nachher))
        #expect(Self.summeStimmt(vorher))
        let takesVorher = vorher.stuecke.map { [$0.teilId.text, $0.take.drehId.text, String($0.take.nummer), $0.kamera.buchstabe.rawValue] }
        let takesNachher = nachher.stuecke.map { [$0.teilId.text, $0.take.drehId.text, String($0.take.nummer), $0.kamera.buchstabe.rawValue] }
        #expect(takesVorher == takesNachher)
        let ausgelassen = nachher.stuecke.reduce(0) { $0 + $1.ausgelassenMs }
        let imDreh = nachher.stuecke.reduce(0) { $0 + $1.drehBisMs - $1.drehVonMs }
        let zusammen = nachher.dauerMs + ausgelassen
        #expect(zusammen == imDreh)
        #expect(vorher.dauerMs == imDreh)
        // Zahlen für den Bericht.
        print("DA20 day13 vorher \(vorher.dauerMs) ms, nachher \(nachher.dauerMs) ms, ausgelassen \(ausgelassen) ms, im Dreh \(imDreh) ms")
        for s in nachher.stuecke {
            let spannen = s.auslassungen.map { "\($0.vonMs)-\($0.bisMs) \($0.herkunft.map { $0.rawValue })" }
            print("DA20 day13 Stück \(s.teilId.text.prefix(8)) dreh \(s.drehVonMs)-\(s.drehBisMs) film \(s.filmVonMs)-\(s.filmBisMs) aus \(spannen)")
        }
    }
}
