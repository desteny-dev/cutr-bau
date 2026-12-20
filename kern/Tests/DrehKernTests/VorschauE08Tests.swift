import Foundation
import Testing
@testable import DrehKern

// Auftrag E08: Vorschau-Filme der anderen Kameras. Stücke (Teilung, Zusammensetzen), Empfang bei der Regie, Lücken und
// Nachfordern, Abbruch (Datei nicht zu machen, Kamera neu gestartet, Dreh-Ende, Abriss) und ein Lauf mit einem 5-Minuten-Clip.
// Erwartete Zahlen kommen aus dem Code selbst (`VorschauRegel.anzahl`) oder stehen fest im Test.

/// Ablage im Speicher (statt Dateien der App).
actor SpeicherVorschauAblage {
    var teile: [Kennung: [Int: Data]] = [:]
    var dateien: [String: Data] = [:]
    var aufgeraeumt: [Kennung] = []

    nonisolated func ablage() -> VorschauAblage {
        VorschauAblage(
            teilSchreiben: { id, nr, d in await self.schreiben(id, nr, d) },
            teile: { id in await self.nummern(id) },
            teilLesen: { id, nr in await self.lesen(id, nr) },
            dateiSchreiben: { name, d in await self.datei(name, d) },
            dateiDa: { name in await self.dateien[name] != nil },
            teileLoeschen: { id in await self.loeschen(id) })
    }

    func schreiben(_ id: Kennung, _ nr: Int, _ d: Data) -> Bool {
        teile[id, default: [:]][nr] = d
        return true
    }
    func nummern(_ id: Kennung) -> Set<Int> { Set(teile[id, default: [:]].keys) }
    func lesen(_ id: Kennung, _ nr: Int) -> Data? { teile[id]?[nr] }
    func datei(_ name: String, _ d: Data) -> Bool {
        dateien[name] = d
        return true
    }
    func loeschen(_ id: Kennung) {
        teile[id] = nil
        aufgeraeumt.append(id)
    }
    func datei(_ name: String) -> Data? { dateien[name] }
    func teileZahl(_ id: Kennung) -> Int { teile[id]?.count ?? 0 }
}

actor FertigSammler {
    var clips: [Clip] = []
    func dazu(_ c: Clip) { clips.append(c) }
}

/// Die Vorschau-Dateien einer Kamera im Speicher: Inhalt hängt vom Clip ab, die Größe ist fest.
actor SpeicherVorschauQuelle {
    let bytes: Int
    /// So oft soll `machen` scheitern, bevor es klappt (Int.max = nie).
    var scheitern: Int
    var gemacht: Set<Kennung> = []
    var versuche = 0

    init(bytes: Int = 200_000, scheitern: Int = 0) {
        self.bytes = bytes
        self.scheitern = scheitern
    }

    static func inhalt(_ clip: Clip, _ bytes: Int) -> Data {
        let d = Kopplung.bytes(bytes)
        let salz = UInt8(truncatingIfNeeded: clip.dateiname.utf8.reduce(0) { $0 &+ Int($1) })
        return Data(d.map { $0 &+ salz })
    }

    nonisolated func quelle() -> VorschauQuelle {
        VorschauQuelle(vorhanden: { c in await self.da(c) }, machen: { c in await self.mache(c) },
                       lesen: { c, r in await self.lese(c, r) })
    }

    func da(_ c: Clip) -> Int? { gemacht.contains(c.id) ? bytes : nil }
    func mache(_ c: Clip) -> Int? {
        versuche += 1
        if scheitern > 0 {
            scheitern -= 1
            return nil
        }
        gemacht.insert(c.id)
        return bytes
    }
    func lese(_ c: Clip, _ r: Range<Int>) -> Data? {
        guard gemacht.contains(c.id) else { return nil }
        return SpeicherVorschauQuelle.inhalt(c, bytes).subdata(in: r)
    }
}

@Suite("Vorschau-Filme (E08)")
struct VorschauE08Tests {
    typealias K = Kopplung
    typealias T = KopplungAblaufEinzelTests

    static func clip(_ n: Int, dauerMs: Int, geraet: Kennung = K.b) -> Clip {
        Clip(id: K.k(n), drehId: K.dreh, geraetId: geraet, dateiname: "D13_L01_B_00\(n).mov",
             start: Zeitpunkt(millisekunden: 1_796_835_600_000), dauerMs: dauerMs)
    }

    // MARK: Stücke

    @Test("Stücke: Bereiche schließen lückenlos an, zusammengesetzt ist die Datei byte-gleich, Größen weichen höchstens um 1 ab")
    func stueckeTeilen() {
        for (bytes, anzahl) in [(1000, 1), (1000, 7), (7, 7), (3_000_001, 50), (10_000_000, 3), (123_457, 20)] {
            let daten = K.bytes(bytes)
            let teile = VorschauRegel.teilen(daten, anzahl: anzahl)
            #expect(teile?.count == anzahl)
            let ganz = (teile ?? []).reduce(into: Data()) { $0.append($1) }
            #expect(ganz == daten)
            let groessen = (teile ?? []).map(\.count)
            let spanne = (groessen.max() ?? 0) - (groessen.min() ?? 0)
            #expect(spanne <= 1)
            var ende = 0
            for s in 1...anzahl {
                let r = VorschauRegel.bereich(stueck: s, anzahl: anzahl, bytes: bytes)
                #expect(r?.lowerBound == ende)
                ende = r?.upperBound ?? -1
            }
            #expect(ende == bytes)
        }
        #expect(VorschauRegel.bereich(stueck: 0, anzahl: 5, bytes: 100) == nil)
        #expect(VorschauRegel.bereich(stueck: 6, anzahl: 5, bytes: 100) == nil)
        #expect(VorschauRegel.teilen(Data(), anzahl: 0) == nil)
    }

    @Test("Stücke: die Zahl folgt der Dauer des Clips (jede 6 s ein Stück, mindestens eins)")
    func stueckeZahl() {
        #expect(VorschauRegel.anzahl(dauerMs: 0) == 1)
        #expect(VorschauRegel.anzahl(dauerMs: 6000) == 1)
        #expect(VorschauRegel.anzahl(dauerMs: 6001) == 2)
        #expect(VorschauRegel.anzahl(dauerMs: 300_000) == 50)
        #expect(VorschauRegel.anzahl(dauerMs: 123_456) == KopplungTakt.erwarteteStuecke(dauerMs: 123_456))
    }

    @Test("Stücke: ein Stück bleibt unter dem Rahmen; zu große oder zu kleine Dateien gehen nicht")
    func stueckePasst() {
        let hoechst = VorschauRegel.stueckHoechstBytes
        #expect(hoechst + 1024 < Rahmen.hoechstBytes)
        #expect(VorschauRegel.passt(bytes: hoechst * 50, anzahl: 50))
        #expect(!VorschauRegel.passt(bytes: hoechst * 50 + 1, anzahl: 50))
        #expect(!VorschauRegel.passt(bytes: 0, anzahl: 1))
        #expect(!VorschauRegel.passt(bytes: 4, anzahl: 5))
        #expect(VorschauRegel.passt(bytes: 5, anzahl: 5))
        #expect(!VorschauRegel.passt(bytes: 100, anzahl: 0))
    }

    @Test("Name der Vorschau-Datei: neben dem Original, ohne Ordner, Endung mp4")
    func dateiname() {
        #expect(VorschauRegel.dateiname(zu: "D13_L01_B_001.mov") == "D13_L01_B_001_vorschau.mp4")
        #expect(VorschauRegel.dateiname(zu: "ohne") == "ohne_vorschau.mp4")
        #expect(VorschauRegel.dateiname(zu: "a/b/C_002.mov") == "C_002_vorschau.mp4")
        #expect(!VorschauRegel.dateiname(zu: "a/b/C_002.mov").contains("/"))
    }

    // MARK: Empfang

    @Test("Empfang: alle Stücke (in beliebiger Reihenfolge) ergeben die Datei byte-gleich; vorher liegt nichts unter dem Namen")
    func empfangFertig() async {
        let speicher = SpeicherVorschauAblage()
        let sammler = FertigSammler()
        let empfang = VorschauEmpfang(ablage: speicher.ablage(), fertig: { c in await sammler.dazu(c) })
        let c = VorschauE08Tests.clip(20, dauerMs: 30_000)
        let n = VorschauRegel.anzahl(dauerMs: c.dauerMs)
        let daten = K.bytes(10_000)
        let teile = VorschauRegel.teilen(daten, anzahl: n) ?? []
        await empfang.clip(c)
        let name = VorschauRegel.dateiname(zu: c.dateiname)
        for s in (1...n).reversed() {
            let vorherFertig = await empfang.istFertig(c.id)
            #expect(!vorherFertig)
            let datei = await speicher.datei(name)
            #expect(datei == nil)
            await empfang.stueck(geraet: K.b, VorschauStueck(clipId: c.id, stueck: s), daten: teile[s - 1])
        }
        let fertig = await empfang.istFertig(c.id)
        #expect(fertig)
        let datei = await speicher.datei(name)
        #expect(datei == daten)
        let clips = await sammler.clips
        #expect(clips.count == 1)
        #expect(clips.first?.vorschauDateiname == name)
        #expect(clips.first?.id == c.id)
        let rest = await speicher.teileZahl(c.id)
        #expect(rest == 0)
    }

    @Test("Empfang: Stücke vor dem Clip warten; der Clip, der später kommt (oder aus der Ablage gesucht wird), schließt ab")
    func empfangClipSpaet() async {
        let c = VorschauE08Tests.clip(21, dauerMs: 12_000)
        let n = VorschauRegel.anzahl(dauerMs: c.dauerMs)
        let teile = VorschauRegel.teilen(K.bytes(5000), anzahl: n) ?? []

        let speicher = SpeicherVorschauAblage()
        let sammler = FertigSammler()
        let empfang = VorschauEmpfang(ablage: speicher.ablage(), fertig: { x in await sammler.dazu(x) })
        for s in 1...n { await empfang.stueck(geraet: K.b, VorschauStueck(clipId: c.id, stueck: s), daten: teile[s - 1]) }
        let davor = await empfang.istFertig(c.id)
        #expect(!davor)
        await empfang.clip(c)
        let danach = await empfang.istFertig(c.id)
        #expect(danach)

        let speicher2 = SpeicherVorschauAblage()
        let sammler2 = FertigSammler()
        let empfang2 = VorschauEmpfang(ablage: speicher2.ablage(), clipSuchen: { id in id == c.id ? c : nil },
                                       fertig: { x in await sammler2.dazu(x) })
        for s in 1...n { await empfang2.stueck(geraet: K.b, VorschauStueck(clipId: c.id, stueck: s), daten: teile[s - 1]) }
        let gesucht = await empfang2.istFertig(c.id)
        #expect(gesucht)
        let n2 = await sammler2.clips.count
        #expect(n2 == 1)
    }

    @Test("Empfang: leere Stücke, Nummern über der erwarteten Zahl und doppelte Stücke zählen nicht falsch")
    func empfangIgnoriert() async {
        let speicher = SpeicherVorschauAblage()
        let sammler = FertigSammler()
        let empfang = VorschauEmpfang(ablage: speicher.ablage(), fertig: { x in await sammler.dazu(x) })
        let c = VorschauE08Tests.clip(22, dauerMs: 12_000)
        let n = VorschauRegel.anzahl(dauerMs: c.dauerMs)
        let teile = VorschauRegel.teilen(K.bytes(900), anzahl: n) ?? []
        await empfang.clip(c)
        await empfang.stueck(geraet: K.b, VorschauStueck(clipId: c.id, stueck: 1), daten: Data())
        await empfang.stueck(geraet: K.b, VorschauStueck(clipId: c.id, stueck: n + 1), daten: K.bytes(10))
        await empfang.stueck(geraet: K.b, VorschauStueck(clipId: c.id, stueck: 0), daten: K.bytes(10))
        let stand = await empfang.staende()
        #expect(stand[K.b]?.first?.erhalten == [])
        for s in 1...n {
            await empfang.stueck(geraet: K.b, VorschauStueck(clipId: c.id, stueck: s), daten: teile[s - 1])
            await empfang.stueck(geraet: K.b, VorschauStueck(clipId: c.id, stueck: s), daten: teile[s - 1])
        }
        let zahl = await sammler.clips.count
        #expect(zahl == 1)
    }

    @Test("Empfang: der Stand je Kamera (erwartet, erhalten) geht an die Seite „Geräte“; fertige Vorschauen zählen vollständig")
    func empfangStaende() async {
        let speicher = SpeicherVorschauAblage()
        let empfang = VorschauEmpfang(ablage: speicher.ablage())
        let c = VorschauE08Tests.clip(23, dauerMs: 60_000)
        let n = VorschauRegel.anzahl(dauerMs: c.dauerMs)
        await empfang.clip(c)
        await empfang.stueck(geraet: K.b, VorschauStueck(clipId: c.id, stueck: 2), daten: K.bytes(10))
        await empfang.stueck(geraet: K.b, VorschauStueck(clipId: c.id, stueck: 5), daten: K.bytes(10))
        let teil = await empfang.staende()
        #expect(teil[K.b]?.first?.erwartet == n)
        #expect(teil[K.b]?.first?.erhalten == [2, 5])
        #expect(teil[K.b]?.first?.fehlende.count == n - 2)
    }

    // MARK: Ablauf der Regie: Lücken, Nachfordern, Abbruch

    /// Eine Regie mit erreichbarer Kamera B: Zeit und Nachrichten-Nummern laufen mit.
    struct Lauf {
        var r = T.regie()
        var nr = 1
        var t = 0

        /// Kamera B ist da, vorbereitet und meldet ihren Zustand.
        init() {
            _ = r.verarbeiten(T.vonB(1, .hallo(T.hallo), zeitMs: 50), jetztMs: 0)
            let v = r.verarbeiten(.bedienung(.bereitOeffnen(KopplungSim.vorbereiten)), jetztMs: 100)
            if let befehl = T.befehle(v).first {
                nr += 1
                _ = r.verarbeiten(T.vonB(nr, .quittung(Quittung(zuNr: befehl.nr))), jetztMs: 200)
            }
            t = 200
            _ = schritt(100)
        }

        /// Von B kommt `inhalt`.
        @discardableResult
        mutating func vonB(_ inhalt: NachrichtInhalt) -> [RegieAufgabe] {
            nr += 1
            return r.verarbeiten(T.vonB(nr, inhalt, zeitMs: t), jetztMs: t)
        }

        /// `ms` später: B meldet seinen Zustand (bleibt erreichbar), dann tickt die Regie.
        mutating func schritt(_ ms: Int) -> [RegieAufgabe] {
            t += ms
            nr += 1
            let a = r.verarbeiten(T.vonB(nr, T.zustand(nimmtAuf: false), zeitMs: t), jetztMs: t)
            return a + r.verarbeiten(.zeit, jetztMs: t)
        }
    }

    static func nachgefordert(_ a: [RegieAufgabe]) -> [(nr: Int, befehl: VorschauNachfordern)] {
        var liste: [(nr: Int, befehl: VorschauNachfordern)] = []
        for n in T.befehle(a) {
            if case .befehl(.vorschauNachfordern(let v)) = n.inhalt { liste.append((n.nr, v)) }
        }
        return liste
    }

    @Test("Nachfordern: mehr als 20 fehlende Stücke gehen in mehreren Befehlen, 20 je Befehl, der Reihe nach")
    func nachfordernViele() {
        var l = Lauf()
        let c = VorschauE08Tests.clip(40, dauerMs: 300_000)
        l.vonB(.clip(c))
        let n = VorschauRegel.anzahl(dauerMs: c.dauerMs)
        #expect(n > KopplungTakt.nachfordernHoechstens * 2)
        var erhalten = Set<Int>()
        var runden: [[Int]] = []
        for _ in 0..<30 where erhalten.count < n {
            let a = l.schritt(2500)
            for (nummer, b) in VorschauE08Tests.nachgefordert(a) {
                #expect(b.clipId == c.id)
                runden.append(b.stuecke)
                l.vonB(.quittung(Quittung(zuNr: nummer)))
                for s in b.stuecke {
                    l.vonB(.vorschauStueck(VorschauStueck(clipId: c.id, stueck: s)))
                    erhalten.insert(s)
                }
            }
        }
        #expect(erhalten.count == n)
        #expect(runden.count >= 3)
        #expect(runden.first == Array(1...KopplungTakt.nachfordernHoechstens))
        let zuLang = runden.filter { $0.count > KopplungTakt.nachfordernHoechstens }
        #expect(zuLang.isEmpty)
        // Danach ist nichts mehr nachzufordern.
        var weitere = 0
        for _ in 0..<5 { weitere += VorschauE08Tests.nachgefordert(l.schritt(2500)).count }
        #expect(weitere == 0)
    }

    @Test("Abbruch: sagt die Kamera „vorschau_fehlt“, fordert die Regie nicht mehr nach und zeigt es")
    func nachfordernAufgegeben() {
        var l = Lauf()
        let c = VorschauE08Tests.clip(41, dauerMs: 30_000)
        l.vonB(.clip(c))
        var erste: [(nr: Int, befehl: VorschauNachfordern)] = []
        for _ in 0..<4 where erste.isEmpty { erste = VorschauE08Tests.nachgefordert(l.schritt(2500)) }
        #expect(erste.count == 1)
        #expect(erste.first?.befehl.clipId == c.id)
        let vorher = l.r.vorschauText(K.b)
        #expect(vorher != "Vorschau von B nicht möglich")
        l.vonB(.quittung(Quittung(zuNr: erste.first?.nr ?? -1, fehler: Fehlerwort.vorschauFehlt)))
        var spaeter = 0
        for _ in 0..<30 { spaeter += VorschauE08Tests.nachgefordert(l.schritt(2500)).count }
        #expect(spaeter == 0)
        #expect(l.r.vorschauText(K.b) == "Vorschau von B nicht möglich")
    }

    @Test("Abbruch: eine Quittung ohne Fehlerwort gibt die Vorschau nicht auf")
    func nachfordernWeiter() {
        var l = Lauf()
        let c = VorschauE08Tests.clip(42, dauerMs: 30_000)
        l.vonB(.clip(c))
        var erste: [(nr: Int, befehl: VorschauNachfordern)] = []
        for _ in 0..<4 where erste.isEmpty { erste = VorschauE08Tests.nachgefordert(l.schritt(2500)) }
        l.vonB(.quittung(Quittung(zuNr: erste.first?.nr ?? -1)))
        var zweite: [(nr: Int, befehl: VorschauNachfordern)] = []
        for _ in 0..<4 where zweite.isEmpty { zweite = VorschauE08Tests.nachgefordert(l.schritt(2500)) }
        #expect(zweite.count == 1)
        #expect(l.r.vorschauText(K.b) != "Vorschau von B nicht möglich")
    }

    @Test("Dreh-Ende: der neue Ablauf der Seite „Geräte“ übernimmt den Stand und fordert weiter nach")
    func staendeUebernehmen() {
        // Der Ablauf des Drehs kennt den Clip und die Stücke 1 und 3.
        var alt = Lauf()
        let c = VorschauE08Tests.clip(43, dauerMs: 30_000)
        alt.vonB(.clip(c))
        alt.vonB(.vorschauStueck(VorschauStueck(clipId: c.id, stueck: 1)))
        alt.vonB(.vorschauStueck(VorschauStueck(clipId: c.id, stueck: 3)))
        let stand = alt.r.vorschauStaende
        #expect(stand[K.b]?.first?.erhalten == [1, 3])

        // Ein frischer Ablauf kennt nichts: nichts nachzufordern. Mit dem Stand fordert er die Lücken.
        var neu = Lauf()
        var leer = 0
        for _ in 0..<4 { leer += VorschauE08Tests.nachgefordert(neu.schritt(2500)).count }
        #expect(leer == 0)
        neu.r.vorschauUebernehmen(stand)
        let n = VorschauRegel.anzahl(dauerMs: c.dauerMs)
        var mit: [(nr: Int, befehl: VorschauNachfordern)] = []
        for _ in 0..<4 where mit.isEmpty { mit = VorschauE08Tests.nachgefordert(neu.schritt(2500)) }
        let erwartet = (1...n).filter { $0 != 1 && $0 != 3 }
        #expect(mit.first?.befehl.stuecke == erwartet)
        // Eine Kamera, die der neue Ablauf nicht kennt, wird übergangen.
        neu.r.vorschauUebernehmen([K.k(77): [VorschauStand(clipId: K.k(78), erwartet: 4)]])
        #expect(neu.r.vorschauText(K.k(77)) == nil)
    }

    // MARK: Kamera: Abbruch

    @Test("Kamera: nachgefordert wird nur, was sie hat; aufgegeben oder unbekannt heißt „vorschau_fehlt“")
    func kameraAufgegeben() {
        var k = T.bereiteKamera()
        let hat = K.k(20)
        let weg = K.k(21)
        let unbekannt = K.k(22)
        func clipIds(_ a: [KameraAufgabe]) -> [Kennung] {
            var ids: [Kennung] = []
            for x in a {
                if case .vorschauSenden(_, let m) = x, case .vorschauStueck(let st) = m.inhalt { ids.append(st.clipId) }
            }
            return ids
        }
        // Wie im Test „Vorschau noch einmal“: drei fertige Stücke eines Clips, danach gibt die Kamera den zweiten Clip auf.
        for (s, t) in [(1, 1500), (2, 1600), (3, 1700)] {
            _ = k.verarbeiten(.eigeneKamera(.vorschauFertig(VorschauStueck(clipId: hat, stueck: s))), jetztMs: t)
        }
        _ = k.verarbeiten(.eigeneKamera(.vorschauFertig(VorschauStueck(clipId: weg, stueck: 1))), jetztMs: 1800)
        _ = k.verarbeiten(.eigeneKamera(.vorschauAufgegeben(weg)), jetztMs: 1900)
        for t in [3600, 3610, 3620, 3630, 3640, 3650] { _ = k.verarbeiten(.zeit, jetztMs: t) }

        let nachHat = Befehl.vorschauNachfordern(VorschauNachfordern(clipId: hat, stuecke: [1, 2]))
        let q1 = T.quittungen(k.verarbeiten(T.befehl(3, nachHat), jetztMs: 6000))
        #expect(q1 == [Quittung(zuNr: 3)])
        var gesendet = clipIds(k.verarbeiten(.zeit, jetztMs: 6010))
        #expect(gesendet.contains(hat))

        let nachWeg = Befehl.vorschauNachfordern(VorschauNachfordern(clipId: weg, stuecke: [1]))
        let q2 = T.quittungen(k.verarbeiten(T.befehl(4, nachWeg), jetztMs: 6100))
        #expect(q2 == [Quittung(zuNr: 4, fehler: Fehlerwort.vorschauFehlt)])
        let nachUnbekannt = Befehl.vorschauNachfordern(VorschauNachfordern(clipId: unbekannt, stuecke: [1]))
        let q3 = T.quittungen(k.verarbeiten(T.befehl(5, nachUnbekannt), jetztMs: 6200))
        #expect(q3 == [Quittung(zuNr: 5, fehler: Fehlerwort.vorschauFehlt)])
        // Aufgegebene und unbekannte Stücke werden nicht (mehr) gesendet.
        gesendet = []
        for t in stride(from: 7000, through: 30_000, by: 500) { gesendet += clipIds(k.verarbeiten(.zeit, jetztMs: t)) }
        let fremde = gesendet.filter { $0 == weg || $0 == unbekannt }
        #expect(fremde.isEmpty)
    }
}
