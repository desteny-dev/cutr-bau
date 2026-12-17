import Foundation
import Testing
@testable import DrehKern

@Suite("Kopplung: Bereit-Regeln")
struct BereitTests {
    typealias K = Kopplung
    static let dreissigMinuten = 30 * 60_000

    /// Rechenbeispiel-Liste mit gemessenen Uhren (B 8 ms, C 12 ms).
    static func liste(uhrB: Int? = 8, uhrC: Int? = 12) throws -> [Geraet] {
        var l = try K.liste()
        for i in l.indices {
            if l[i].id == K.b { l[i].uhrGenauigkeitMs = uhrB }
            if l[i].id == K.c { l[i].uhrGenauigkeitMs = uhrC }
        }
        return l
    }

    static func zustaende(b: GeraetZustand = K.gut(), c: GeraetZustand = K.gut(), d: GeraetZustand = K.gut(),
                          alterC: Int = 1500) -> [Kennung: ZustandMitAlter] {
        [K.b: ZustandMitAlter(zustand: b, alterMs: 1500),
         K.c: ZustandMitAlter(zustand: c, alterMs: alterC),
         K.regie: ZustandMitAlter(zustand: d, alterMs: 0)]
    }

    static func urteil(_ liste: [Geraet], _ z: [Kennung: ZustandMitAlter], art: VideoArt = .langvideo) -> BereitUrteil {
        Bereit.pruefen(geraete: liste, zustaende: z, geplanteDauerMs: dreissigMinuten, videoArt: art)
    }

    static func zeile(_ u: BereitUrteil, _ id: Kennung) -> BereitZeile? { u.zeilen.first { $0.geraetId == id } }

    @Test("Rechenbeispiel: C mit 64 % und 0 h 52 bei 30 min geplant – „Bereit mit 1 Hinweis“")
    func rechenbeispiel() throws {
        let u = Self.urteil(try Self.liste(), Self.zustaende(c: K.gut(akku: 64, reicht: 52)))
        #expect(u.zeilen.map(\.name) == ["A Totale", "B nah", "C oben", "D vorne"])
        let c = try #require(Self.zeile(u, K.c))
        #expect(c.text == "64 % · reicht 0 h 52")
        #expect(c.stufe == .warnung)
        #expect(c.hinweise == ["Speicher reicht 0 h 52 · nötig 1 h 00"])
        #expect(Self.zeile(u, K.b)?.text == "80 % · reicht 2 h 10")
        #expect(Self.zeile(u, K.b)?.stufe == .gut)
        #expect(Self.zeile(u, K.sony)?.text == "kein Bild · von Hand starten · Ton-Marke: Piep")
        #expect(u.uhren == "Uhren: auf 12 ms genau")
        #expect(u.uhrenStufe == .gut)
        #expect(u.gesamt == "Bereit mit 1 Hinweis")
        #expect(u.gesamtStufe == .warnung)
        #expect(u.hinweisAnzahl == 1)
        #expect(u.startErlaubt)
    }

    @Test("Rechenbeispiel: 5 s ohne Zustand von C – „C fehlt – ohne C starten?“; C ausgeschaltet – Start geht")
    func rechenbeispielFehlt() throws {
        let liste = try Self.liste()
        let u = Self.urteil(liste, Self.zustaende(c: K.gut(akku: 64, reicht: 52), alterC: 5000))
        #expect(u.gesamt == "C fehlt – ohne C starten?")
        #expect(u.gesamtStufe == .fehlt)
        #expect(u.fehlend == [K.c])
        #expect(!u.startErlaubt)
        #expect(Self.zeile(u, K.c)?.hinweise == ["C nicht erreichbar"])
        let ohneC = Self.urteil(try GeraeteListe.einSetzen(liste, geraet: K.c, ein: false),
                                Self.zustaende(c: K.gut(akku: 64, reicht: 52), alterC: 5000))
        #expect(ohneC.zeilen.map(\.name) == ["A Totale", "B nah", "D vorne"])
        #expect(ohneC.gesamt == "Alles bereit")
        #expect(ohneC.startErlaubt)
    }

    @Test("Erreichbar: Zustand 4999 ms alt gilt noch, 5000 ms nicht; kein Zustand = nicht erreichbar")
    func grenzeErreichbar() throws {
        let liste = try Self.liste()
        #expect(Self.zeile(Self.urteil(liste, Self.zustaende(alterC: 4999)), K.c)?.stufe == .gut)
        #expect(Self.zeile(Self.urteil(liste, Self.zustaende(alterC: 5000)), K.c)?.stufe == .fehlt)
        var ohne = Self.zustaende()
        ohne[K.c] = nil
        let u = Self.urteil(liste, ohne)
        #expect(Self.zeile(u, K.c)?.text == "nicht erreichbar")
        #expect(u.fehlend == [K.c])
    }

    @Test("Akku: 20 % ohne Warnung, 19 % mit; 19 % am Kabel ohne")
    func grenzeAkku() throws {
        let liste = try Self.liste()
        #expect(Self.zeile(Self.urteil(liste, Self.zustaende(b: K.gut(akku: 20))), K.b)?.hinweise == [])
        let u = Self.urteil(liste, Self.zustaende(b: K.gut(akku: 19)))
        #expect(Self.zeile(u, K.b)?.hinweise == ["Akku unter 20 %"])
        #expect(Self.zeile(u, K.b)?.text == "19 % · reicht 2 h 10")
        #expect(Self.zeile(Self.urteil(liste, Self.zustaende(b: K.gut(akku: 19, laedt: true))), K.b)?.hinweise == [])
    }

    @Test("Speicher: reicht genau Dauer × 2 = ohne Warnung, 1 Minute weniger = Warnung")
    func grenzeSpeicher() throws {
        let liste = try Self.liste()
        #expect(Self.zeile(Self.urteil(liste, Self.zustaende(b: K.gut(reicht: 60))), K.b)?.hinweise == [])
        #expect(Self.zeile(Self.urteil(liste, Self.zustaende(b: K.gut(reicht: 59))), K.b)?.hinweise
            == ["Speicher reicht 0 h 59 · nötig 1 h 00"])
    }

    @Test("Hitze: warm ohne Warnung, heiß mit")
    func hitze() throws {
        let liste = try Self.liste()
        #expect(Self.zeile(Self.urteil(liste, Self.zustaende(b: K.gut(hitze: .warm))), K.b)?.hinweise == [])
        #expect(Self.zeile(Self.urteil(liste, Self.zustaende(d: K.gut(hitze: .heiss))), K.regie)?.hinweise == ["heiß"])
    }

    @Test("Uhr: 20 ms gut, 21 ms „Uhr ungenau“, 40 ms noch ungenau, 41 ms „Schnitt über Ton-Marke“")
    func grenzeUhr() throws {
        let z = Self.zustaende()
        func hinweise(_ ms: Int?) throws -> [String]? { Self.zeile(Self.urteil(try Self.liste(uhrB: ms), z), K.b)?.hinweise }
        #expect(try hinweise(20) == [])
        #expect(try hinweise(21) == ["Uhr ungenau"])
        #expect(try hinweise(40) == ["Uhr ungenau"])
        #expect(try hinweise(41) == ["Schnitt über Ton-Marke"])
        #expect(try hinweise(nil) == ["Schnitt über Ton-Marke"])
    }

    @Test("Uhren-Zeile: schlechtester Wert; 20 ms gut, 21 ms Warnung; nicht gemessen; ohne Kamera keine")
    func uhrenZeile() throws {
        let z = Self.zustaende()
        let gut = Self.urteil(try Self.liste(uhrB: 20, uhrC: 3), z)
        #expect(gut.uhren == "Uhren: auf 20 ms genau")
        #expect(gut.uhrenStufe == .gut)
        let ungenau = Self.urteil(try Self.liste(uhrB: 21, uhrC: 3), z)
        #expect(ungenau.uhren == "Uhren: auf 21 ms genau")
        #expect(ungenau.uhrenStufe == .warnung)
        let offen = Self.urteil(try Self.liste(uhrB: 8, uhrC: nil), z)
        #expect(offen.uhren == "Uhren: nicht gemessen")
        #expect(offen.uhrenStufe == .warnung)
        let nurRegie = Self.urteil(try Self.liste().filter { $0.rolle != .kamera }, z)
        #expect(nurRegie.uhren == nil)
        #expect(nurRegie.gesamt == "Alles bereit")
    }

    @Test("Lage: Langvideo verlangt quer, Short hochkant, Bild nichts")
    func lage() throws {
        let liste = try Self.liste()
        let hoch = Self.zustaende(b: K.gut(lage: .hochkant))
        #expect(Self.zeile(Self.urteil(liste, hoch), K.b)?.hinweise == ["B liegt hochkant · Video ist quer"])
        let quer = Self.zustaende(b: K.gut(lage: .hochkant), c: K.gut(lage: .quer), d: K.gut(lage: .hochkant))
        #expect(Self.zeile(Self.urteil(liste, quer, art: .short), K.c)?.hinweise == ["C liegt quer · Video ist hochkant"])
        #expect(Self.zeile(Self.urteil(liste, quer, art: .short), K.b)?.hinweise == [])
        #expect(Self.zeile(Self.urteil(liste, hoch, art: .bild), K.b)?.hinweise == [])
    }

    @Test("Kamera nicht bereit = fehlt; zwei fehlen: „B und C fehlen – ohne B und C starten?“")
    func zweiFehlen() throws {
        let u = Self.urteil(try Self.liste(), Self.zustaende(b: K.gut(bereit: false), alterC: 7000))
        #expect(Self.zeile(u, K.b)?.hinweise == ["Kamera nicht bereit"])
        #expect(Self.zeile(u, K.b)?.stufe == .fehlt)
        #expect(u.gesamt == "B und C fehlen – ohne B und C starten?")
        #expect(u.fehlend == [K.b, K.c])
    }

    @Test("Mehrere Hinweise: „Bereit mit 3 Hinweisen“; alles gut: „Alles bereit“")
    func mehrereHinweise() throws {
        let liste = try Self.liste()
        let u = Self.urteil(liste, Self.zustaende(b: K.gut(akku: 10, hitze: .heiss), c: K.gut(akku: 64, reicht: 52)))
        #expect(u.gesamt == "Bereit mit 3 Hinweisen")
        #expect(u.hinweisAnzahl == 3)
        #expect(Self.urteil(liste, Self.zustaende()).gesamt == "Alles bereit")
        #expect(Self.urteil(liste, Self.zustaende()).gesamtStufe == .gut)
    }

    @Test("Dauer-Text: Minuten zweistellig, angefangene Minuten zählen voll")
    func dauerText() {
        #expect(Bereit.dauerText(minuten: 52) == "0 h 52")
        #expect(Bereit.dauerText(minuten: 130) == "2 h 10")
        #expect(Bereit.dauerText(minuten: 5) == "0 h 05")
        #expect(Bereit.dauerText(ms: 60_001) == "0 h 02")
        #expect(Bereit.aufzaehlung(["B", "C", "D"]) == "B, C und D")
    }
}
