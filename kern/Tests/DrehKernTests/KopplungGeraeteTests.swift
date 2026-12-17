import Foundation
import Testing
@testable import DrehKern

@Suite("Kopplung: Geräte-Liste und Rollen")
struct KopplungGeraeteTests {
    typealias K = Kopplung

    @Test("Rechenbeispiel: Regie D vorne, 18 Pro Max B nah, 13 Pro Max C oben, Sony A Totale")
    func rechenbeispielBuchstaben() throws {
        let l = try K.liste()
        #expect(l.map(\.buchstabe) == [.d, .b, .c, .a])
        #expect(l.map(GeraeteListe.anzeigeName) == ["D vorne", "B nah", "C oben", "A Totale"])
        #expect(K.geraet(l, K.b)?.name == "iPhone 18 Pro Max")
        #expect(K.geraet(l, K.c)?.name == "iPhone 13 Pro Max")
        try GeraeteListe.pruefen(l)
    }

    @Test("Kameras vor der Regie: B, C, dann die Regie D")
    func kamerasZuerst() throws {
        var l = try GeraeteListe.hinzufuegen([], id: K.b, name: "B", rolle: .kamera)
        l = try GeraeteListe.hinzufuegen(l, id: K.c, name: "C", rolle: .kamera)
        l = try GeraeteListe.hinzufuegen(l, id: K.regie, name: "R", rolle: .regie)
        #expect(l.map(\.buchstabe) == [.b, .c, .d])
    }

    @Test("Ist D vergeben, nimmt die Regie den ersten freien aus B, C, D")
    func regieOhneD() throws {
        var l = try GeraeteListe.hinzufuegen([], id: K.b, name: "B", rolle: .kamera)
        l = try GeraeteListe.buchstabeSetzen(l, geraet: K.b, auf: .d)
        l = try GeraeteListe.hinzufuegen(l, id: K.regie, name: "R", rolle: .regie)
        #expect(K.geraet(l, K.regie)?.buchstabe == .b)
        #expect(K.geraet(l, K.regie)?.platz == "nah")
        try GeraeteListe.pruefen(l)
    }

    @Test("Drei Kameras belegen B, C, D: für die Regie ist kein Buchstabe frei")
    func keinBuchstabeFuerRegie() throws {
        var l: [Geraet] = []
        for n in 2...4 { l = try GeraeteListe.hinzufuegen(l, id: K.k(n), name: "K\(n)", rolle: .kamera) }
        #expect(l.map(\.buchstabe) == [.b, .c, .d])
        #expect(throws: GeraeteFehler.keinBuchstabeFrei) {
            try GeraeteListe.hinzufuegen(l, id: K.k(5), name: "R", rolle: .regie)
        }
        #expect(throws: GeraeteFehler.keinBuchstabeFrei) {
            try GeraeteListe.hinzufuegen(l, id: K.k(5), name: "K", rolle: .kamera)
        }
    }

    @Test("Höchstens 4 Geräte, eine Regie, eine Sony, jedes Gerät einmal")
    func hinzufuegenFehler() throws {
        let l = try K.liste()
        #expect(throws: GeraeteFehler.zuVieleGeraete) {
            try GeraeteListe.hinzufuegen(l, id: K.fremdesIphone, name: "X", rolle: .kamera)
        }
        let ohneSony = Array(l.prefix(3))
        #expect(throws: GeraeteFehler.mehrereRegien) {
            try GeraeteListe.hinzufuegen(ohneSony, id: K.fremdesIphone, name: "X", rolle: .regie)
        }
        let mitSony = try GeraeteListe.hinzufuegen([], id: K.sony, name: "Sony", rolle: .fremd)
        #expect(throws: GeraeteFehler.buchstabeDoppelt(.a)) {
            try GeraeteListe.hinzufuegen(mitSony, id: K.fremdesIphone, name: "Sony 2", rolle: .fremd)
        }
        #expect(throws: GeraeteFehler.geraetSchonDa(K.b)) {
            try GeraeteListe.hinzufuegen(ohneSony, id: K.b, name: "B nochmal", rolle: .kamera)
        }
    }

    @Test("Prüfen: keine Regie, zwei Regien, Buchstabe doppelt, zu viele")
    func pruefenFehler() throws {
        let l = try K.liste()
        let ohneRegie = l.filter { $0.rolle != .regie }
        #expect(throws: GeraeteFehler.keineRegie) { try GeraeteListe.pruefen(ohneRegie) }
        var zweiRegien = l
        zweiRegien[1].rolle = .regie
        #expect(throws: GeraeteFehler.mehrereRegien) { try GeraeteListe.pruefen(zweiRegien) }
        var doppelt = l
        doppelt[2].buchstabe = .b
        #expect(throws: GeraeteFehler.buchstabeDoppelt(.b)) { try GeraeteListe.pruefen(doppelt) }
        let fuenf = l + [Geraet(id: K.fremdesIphone, name: "X", rolle: .kamera, buchstabe: .c)]
        #expect(throws: GeraeteFehler.zuVieleGeraete) { try GeraeteListe.pruefen(fuenf) }
        #expect(throws: GeraeteFehler.geraetSchonDa(K.b)) { try GeraeteListe.pruefen([l[0], l[1], l[1]]) }
    }

    @Test("A gehört der Sony: Kamera auf A und Sony auf B sind Fehler")
    func aNurFuerFremd() throws {
        let l = try K.liste()
        var kameraAufA = l.filter { $0.rolle != .fremd }
        kameraAufA[1].buchstabe = .a
        #expect(throws: GeraeteFehler.aNurFuerFremd) { try GeraeteListe.pruefen(kameraAufA) }
        #expect(throws: GeraeteFehler.aNurFuerFremd) { try GeraeteListe.buchstabeSetzen(l, geraet: K.b, auf: .a) }
        #expect(throws: GeraeteFehler.aNurFuerFremd) { try GeraeteListe.buchstabeSetzen(l, geraet: K.sony, auf: .b) }
    }

    @Test("Tauschen: B und C wechseln, der Platz folgt dem Buchstaben")
    func tauschen() throws {
        let l = try GeraeteListe.buchstabeSetzen(try K.liste(), geraet: K.b, auf: .c)
        #expect(K.geraet(l, K.b).map(GeraeteListe.anzeigeName) == "C oben")
        #expect(K.geraet(l, K.c).map(GeraeteListe.anzeigeName) == "B nah")
        try GeraeteListe.pruefen(l)
    }

    @Test("Tauschen: ein eigenes Wort für den Platz bleibt am Gerät")
    func tauschenEigenesWort() throws {
        var l = try GeraeteListe.platzSetzen(try K.liste(), geraet: K.b, platz: "Tisch")
        l = try GeraeteListe.buchstabeSetzen(l, geraet: K.b, auf: .c)
        #expect(K.geraet(l, K.b).map(GeraeteListe.anzeigeName) == "C Tisch")
        #expect(K.geraet(l, K.c).map(GeraeteListe.anzeigeName) == "B nah")
    }

    @Test("Tauschen mit der Regie geht; auf denselben Buchstaben ändert nichts")
    func tauschenMitRegie() throws {
        let l = try K.liste()
        let neu = try GeraeteListe.buchstabeSetzen(l, geraet: K.regie, auf: .b)
        #expect(K.geraet(neu, K.regie)?.buchstabe == .b)
        #expect(K.geraet(neu, K.b)?.buchstabe == .d)
        try GeraeteListe.pruefen(neu)
        #expect(try GeraeteListe.buchstabeSetzen(l, geraet: K.c, auf: .c) == l)
    }

    @Test("Unbekanntes Gerät: tauschen, ausschalten, entfernen, Platz setzen")
    func unbekannt() throws {
        let l = try K.liste()
        let x = K.fremdesIphone
        #expect(throws: GeraeteFehler.unbekanntesGeraet(x)) { try GeraeteListe.buchstabeSetzen(l, geraet: x, auf: .b) }
        #expect(throws: GeraeteFehler.unbekanntesGeraet(x)) { try GeraeteListe.einSetzen(l, geraet: x, ein: false) }
        #expect(throws: GeraeteFehler.unbekanntesGeraet(x)) { try GeraeteListe.entfernen(l, geraet: x) }
        #expect(throws: GeraeteFehler.unbekanntesGeraet(x)) { try GeraeteListe.platzSetzen(l, geraet: x, platz: "nah") }
    }

    @Test("Ausschalten: Gerät bleibt in der Liste; die Regie bleibt an")
    func ausschalten() throws {
        let l = try K.liste()
        let aus = try GeraeteListe.einSetzen(l, geraet: K.c, ein: false)
        #expect(aus.count == 4)
        #expect(K.geraet(aus, K.c)?.ein == false)
        try GeraeteListe.pruefen(aus)
        #expect(try GeraeteListe.einSetzen(aus, geraet: K.c, ein: true) == l)
        #expect(throws: GeraeteFehler.regieBleibt) { try GeraeteListe.einSetzen(l, geraet: K.regie, ein: false) }
        #expect(try GeraeteListe.einSetzen(l, geraet: K.regie, ein: true) == l)
    }

    @Test("Entfernen: Buchstabe wird frei; die Regie lässt sich nicht entfernen")
    func entfernen() throws {
        let l = try GeraeteListe.entfernen(try K.liste(), geraet: K.b)
        #expect(l.count == 3)
        let neu = try GeraeteListe.hinzufuegen(l, id: K.fremdesIphone, name: "iPhone 15", rolle: .kamera)
        #expect(K.geraet(neu, K.fremdesIphone).map(GeraeteListe.anzeigeName) == "B nah")
        #expect(throws: GeraeteFehler.regieBleibt) { try GeraeteListe.entfernen(l, geraet: K.regie) }
    }

    @Test("Platz: 8 Zeichen gehen, 9 nicht; leer ist ein Fehler; Rand-Leerraum fällt weg")
    func platzGrenze() throws {
        let l = try K.liste()
        let acht = try GeraeteListe.platzSetzen(l, geraet: K.b, platz: "seitlich")
        #expect(K.geraet(acht, K.b).map(GeraeteListe.anzeigeName) == "B seitlich")
        #expect(throws: GeraeteFehler.platzZuLang("seitlich2")) {
            try GeraeteListe.platzSetzen(l, geraet: K.b, platz: "seitlich2")
        }
        #expect(throws: GeraeteFehler.platzLeer) { try GeraeteListe.platzSetzen(l, geraet: K.b, platz: "  ") }
        let rand = try GeraeteListe.platzSetzen(l, geraet: K.b, platz: " Tür ")
        #expect(K.geraet(rand, K.b)?.platz == "Tür")
        var zuLang = l
        zuLang[1].platz = "neben dem Tisch"
        #expect(throws: GeraeteFehler.platzZuLang("neben dem Tisch")) { try GeraeteListe.pruefen(zuLang) }
    }

    @Test("Anzeige-Name ohne eigenen Platz: Vorgabe des Buchstabens")
    func anzeigeNameVorgabe() {
        let g = Geraet(id: K.c, name: "iPhone 13 Pro Max", rolle: .kamera, buchstabe: .c)
        #expect(g.platz == nil)
        #expect(GeraeteListe.anzeigeName(g) == "C oben")
        #expect(KameraBuchstabe.allCases.map(GeraeteListe.vorgabePlatz) == ["Totale", "nah", "oben", "vorne"])
    }

    @Test("Gerät mit platz und uhr_genauigkeit_ms: hin und zurück; ohne sie fehlen die Felder")
    func geraetJSON() throws {
        let g = Geraet(id: K.b, name: "iPhone 18 Pro Max", rolle: .kamera, buchstabe: .b, uhrVersatzMs: 3250,
                       platz: "nah", uhrGenauigkeitMs: 8)
        let json = try Kodierung.schreiben(g)
        let text = String(decoding: json, as: UTF8.self)
        #expect(text.contains("\"uhr_genauigkeit_ms\""))
        #expect(text.contains("\"platz\""))
        #expect(try Kodierung.lesen(Geraet.self, aus: json) == g)
        let ohne = Geraet(id: K.b, name: "iPhone 18 Pro Max", rolle: .kamera, buchstabe: .b)
        let ohneText = String(decoding: try Kodierung.schreiben(ohne), as: UTF8.self)
        #expect(!ohneText.contains("platz"))
        #expect(!ohneText.contains("uhr_genauigkeit_ms"))
    }
}
