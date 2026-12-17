import Foundation
import Testing
@testable import DrehKern

@Suite("Kopplung: Nachrichten und Rahmen")
struct NachrichtTests {
    typealias K = Kopplung

    @Test("Jede Art hin und zurück: Rahmen schreiben, Leser liest dieselbe Nachricht", arguments: NachrichtArt.allCases)
    func hinUndZurueck(art: NachrichtArt) throws {
        let n = K.beispiel(art)
        #expect(n.art == art)
        var leser = NachrichtenLeser()
        let gelesen = try leser.lesen(try Rahmen.schreiben(n))
        #expect(gelesen == [n])
        #expect(leser.wartendeBytes == 0)
        // Nur der Kopf (z. B. eine Zeile der Gesprächs-Datei): alles außer dem Anhang.
        var ohneAnhang = n
        ohneAnhang.anhang = Data()
        #expect(try Nachricht.lesen(kopf: try n.kopfJSON()) == ohneAnhang)
    }

    @Test("Kopf: v = 1, Schlüssel sortiert, anhang_bytes nur mit Anhang")
    func kopf() throws {
        let text = String(decoding: try K.beispiel(.uhrFrage).kopfJSON(), as: UTF8.self)
        #expect(text == "{\"art\":\"uhr_frage\",\"daten\":{},\"nr\":7,\"v\":1,"
            + "\"von\":\"00000000-0000-4000-8000-000000000002\",\"zeit_ms\":103340}")
        let bild = String(decoding: try K.beispiel(.standbild).kopfJSON(), as: UTF8.self)
        #expect(bild.hasPrefix("{\"anhang_bytes\":14522,\"art\":\"standbild\","))
    }

    @Test("Rahmen: 4 Bytes Kopf-Länge, höchstwertiges Byte zuerst, dann Kopf, dann Anhang")
    func rahmenAufbau() throws {
        let n = K.beispiel(.vorschauStueck)
        let kopf = try n.kopfJSON()
        let r = try Rahmen.schreiben(n)
        #expect(r.count == 4 + kopf.count + 65_536)
        let laenge = r.prefix(4).reduce(0) { $0 << 8 | Int($1) }
        #expect(laenge == kopf.count)
        #expect(r.subdata(in: 4..<(4 + kopf.count)) == kopf)
        #expect(r.suffix(65_536) == K.bytes(65_536))
    }

    @Test("Leser bekommt alle Arten Byte für Byte")
    func byteFuerByte() throws {
        let alle = NachrichtArt.allCases.map(K.beispiel)
        var strom = Data()
        for n in alle { strom.append(try Rahmen.schreiben(n)) }
        var leser = NachrichtenLeser()
        var gelesen: [Nachricht] = []
        for byte in strom { gelesen += try leser.lesen(Data([byte])) }
        #expect(gelesen == alle)
        #expect(leser.wartendeBytes == 0)
    }

    @Test("Zwei Nachrichten in einem Stück, die dritte halb")
    func zweiInEinemStueck() throws {
        let a = K.beispiel(.hallo)
        let b = K.beispiel(.zustand)
        let c = K.beispiel(.befehl)
        let rc = try Rahmen.schreiben(c)
        var leser = NachrichtenLeser()
        let erstes = try leser.lesen(try Rahmen.schreiben(a) + Rahmen.schreiben(b) + rc.prefix(10))
        #expect(erstes == [a, b])
        #expect(leser.wartendeBytes == 10)
        #expect(try leser.lesen(rc.dropFirst(10)) == [c])
    }

    @Test("Anhang von 300 KB, in Stücken von 4096 Bytes und auf einmal")
    func grosserAnhang() throws {
        let n = Nachricht(von: K.b, nr: 1, zeitMs: 0, inhalt: .standbild(Standbild(breite: 1920, hoehe: 1080)),
                          anhang: K.bytes(300 * 1024))
        let r = try Rahmen.schreiben(n)
        var leser = NachrichtenLeser()
        var gelesen: [Nachricht] = []
        var stelle = 0
        while stelle < r.count {
            let ende = min(stelle + 4096, r.count)
            gelesen += try leser.lesen(r.subdata(in: stelle..<ende))
            stelle = ende
        }
        #expect(gelesen.count == 1)
        #expect(gelesen.first?.anhang.count == 307_200)
        #expect(gelesen.first == n)
        var aufEinmal = NachrichtenLeser()
        #expect(try aufEinmal.lesen(r) == [n])
    }

    @Test("Unbekannte Art wird samt Anhang übersprungen, danach geht es weiter")
    func unbekannteArt() throws {
        let fremd = K.rahmen(
            kopf: "{\"anhang_bytes\":10,\"art\":\"wetter\",\"daten\":{},\"nr\":1,\"v\":1,"
                + "\"von\":\"00000000-0000-4000-8000-000000000002\",\"zeit_ms\":5}",
            anhang: K.bytes(10))
        let danach = K.beispiel(.tschuess)
        var leser = NachrichtenLeser()
        #expect(try leser.lesen(fremd + Rahmen.schreiben(danach)) == [danach])
        #expect(leser.uebersprungen == ["wetter"])
        #expect(leser.fehler == nil)
        let nurKopf = Data("{\"art\":\"wetter\",\"daten\":{},\"nr\":1,\"v\":1,\"von\":\"00000000-0000-4000-8000-000000000002\",\"zeit_ms\":5}".utf8)
        #expect(throws: NachrichtFehler.unbekannteArt("wetter")) { try Nachricht.lesen(kopf: nurKopf) }
    }

    @Test("Andere Version: „Version passt nicht“, der Leser bleibt stehen")
    func falscheVersion() throws {
        let kopf = "{\"art\":\"tschuess\",\"daten\":{},\"nr\":1,\"v\":2,"
            + "\"von\":\"00000000-0000-4000-8000-000000000002\",\"zeit_ms\":5}"
        var leser = NachrichtenLeser()
        #expect(throws: NachrichtFehler.versionPasstNicht(2)) { try leser.lesen(K.rahmen(kopf: kopf)) }
        #expect(leser.fehler == .versionPasstNicht(2))
        #expect(throws: NachrichtFehler.versionPasstNicht(2)) { try leser.lesen(try Rahmen.schreiben(K.beispiel(.hallo))) }
        #expect(throws: NachrichtFehler.versionPasstNicht(2)) { try Nachricht.lesen(kopf: Data(kopf.utf8)) }
        #expect(NachrichtFehler.versionPasstNicht(2).text == "Version passt nicht (2)")
    }

    @Test("Rahmen genau 4 MB geht, 1 Byte mehr ist ein Fehler (Schreiben)")
    func grenzeSchreiben() throws {
        let probe = Nachricht(von: K.b, nr: 1, zeitMs: 0, inhalt: .vorschauStueck(VorschauStueck(clipId: K.k(20), stueck: 1)),
                              anhang: K.bytes(4_000_000))
        let kopfLaenge = try probe.kopfJSON().count
        var genau = probe
        genau.anhang = K.bytes(Rahmen.hoechstBytes - 4 - kopfLaenge)
        #expect(try genau.kopfJSON().count == kopfLaenge)
        let r = try Rahmen.schreiben(genau)
        #expect(r.count == 4_194_304)
        var leser = NachrichtenLeser()
        #expect(try leser.lesen(r) == [genau])
        var zuViel = probe
        zuViel.anhang = K.bytes(Rahmen.hoechstBytes - 4 - kopfLaenge + 1)
        #expect(throws: NachrichtFehler.rahmenZuGross(4_194_305)) { try Rahmen.schreiben(zuViel) }
    }

    @Test("Leser: angekündigter Rahmen über 4 MB ist ein Fehler, bevor die Bytes da sind")
    func grenzeLesen() throws {
        // Kopf-Länge allein zu groß.
        var leser = NachrichtenLeser()
        let laenge = UInt32(Rahmen.hoechstBytes - 4 + 1)
        let vorsatz = Data([UInt8(laenge >> 24), UInt8(laenge >> 16 & 0xFF), UInt8(laenge >> 8 & 0xFF), UInt8(laenge & 0xFF)])
        #expect(throws: NachrichtFehler.rahmenZuGross(4_194_305)) { try leser.lesen(vorsatz) }
        // Kopf klein, aber anhang_bytes zu groß.
        let kopf = "{\"anhang_bytes\":4194304,\"art\":\"standbild\",\"daten\":{\"breite\":1,\"hoehe\":1},\"nr\":1,\"v\":1,"
            + "\"von\":\"00000000-0000-4000-8000-000000000002\",\"zeit_ms\":5}"
        var zweiter = NachrichtenLeser()
        let erwartet = 4 + Data(kopf.utf8).count + 4_194_304
        #expect(throws: NachrichtFehler.rahmenZuGross(erwartet)) { try zweiter.lesen(K.rahmen(kopf: kopf)) }
        #expect(zweiter.wartendeBytes == 0)
    }

    @Test("Unlesbarer Kopf: Leser bleibt stehen")
    func kopfKaputt() throws {
        var leser = NachrichtenLeser()
        #expect(throws: NachrichtFehler.kopfKaputt) { try leser.lesen(K.rahmen(kopf: "kein json")) }
        #expect(leser.fehler == .kopfKaputt)
        #expect(throws: NachrichtFehler.kopfKaputt) { try Nachricht.lesen(kopf: Data("{\"v\":1}".utf8)) }
    }

    @Test("Bekannte Art mit falschen Daten: Rahmen verworfen, die nächste Nachricht kommt an")
    func datenKaputt() throws {
        let kaputt = K.rahmen(kopf: "{\"art\":\"zustand\",\"daten\":{\"laedt\":true},\"nr\":1,\"v\":1,"
            + "\"von\":\"00000000-0000-4000-8000-000000000002\",\"zeit_ms\":5}")
        let gut = K.beispiel(.hallo)
        var leser = NachrichtenLeser()
        leser.dazu(kaputt + (try Rahmen.schreiben(gut)))
        #expect(throws: NachrichtFehler.datenKaputt("zustand")) { try leser.naechste() }
        #expect(try leser.naechste() == gut)
        #expect(leser.fehler == nil)
        let befehl = Data(("{\"art\":\"befehl\",\"daten\":{\"befehl\":\"explodieren\"},\"nr\":1,\"v\":1,"
            + "\"von\":\"00000000-0000-4000-8000-000000000002\",\"zeit_ms\":5}").utf8)
        #expect(throws: NachrichtFehler.datenKaputt("befehl")) { try Nachricht.lesen(kopf: befehl) }
    }

    @Test("Alle Befehle hin und zurück")
    func alleBefehle() throws {
        let befehle: [Befehl] = [.start, .pause, .fortsetzen, .ende, .tonMarke, .liveAn, .liveAus,
                                 .vorbereiten(DrehVorbereiten(videoKuerzel: "S12", drehNummer: 99, drehId: K.dreh, videoArt: .short)!),
                                 .vorschauNachfordern(VorschauNachfordern(clipId: K.k(9), stuecke: [3, 7, 8]))]
        #expect(befehle.map(\.name) == ["start", "pause", "fortsetzen", "ende", "ton_marke", "live_an", "live_aus", "vorbereiten",
                                         "vorschau_nachfordern"])
        for b in befehle {
            let n = Nachricht(von: K.regie, nr: 2, zeitMs: 9, inhalt: .befehl(b))
            #expect(try Nachricht.lesen(kopf: try n.kopfJSON()) == n)
        }
    }

    @Test("Quittung: ok ohne Fehler-Wort, nicht ok mit Fehler-Wort")
    func quittung() throws {
        let ok = Nachricht(von: K.b, nr: 3, zeitMs: 1, inhalt: .quittung(Quittung(zuNr: 8)))
        let text = String(decoding: try ok.kopfJSON(), as: UTF8.self)
        #expect(text.contains("{\"ok\":true,\"zu_nr\":8}"))
        #expect(try Nachricht.lesen(kopf: try ok.kopfJSON()) == ok)
        let ohneWort = Data(("{\"art\":\"quittung\",\"daten\":{\"ok\":false,\"zu_nr\":8},\"nr\":1,\"v\":1,"
            + "\"von\":\"00000000-0000-4000-8000-000000000002\",\"zeit_ms\":5}").utf8)
        guard case .quittung(let q) = try Nachricht.lesen(kopf: ohneWort).inhalt else {
            Issue.record("keine Quittung")
            return
        }
        #expect(!q.ok)
        #expect(q.fehler == "unbekannt")
    }

    @Test("Absender zählt nr ab 1 fortlaufend")
    func absender() {
        var a = Absender(von: K.regie)
        let n1 = a.nachricht(.uhrFrage, zeitMs: 100)
        let n2 = a.nachricht(.uhrFrage, zeitMs: 200)
        let n3 = a.nachricht(.tschuess, zeitMs: 300)
        let nummern: [Int] = [n1.nr, n2.nr, n3.nr]
        #expect(nummern == [1, 2, 3])
        #expect(n3.von == K.regie)
        #expect(a.naechsteNr == 4)
    }
}
