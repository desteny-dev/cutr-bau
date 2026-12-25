import Foundation
import Testing
@testable import DrehKern

// Auftrag SI: „Film sichern“ klappt immer, wenn es Bilder gibt; Abspielen im Schnitt beginnt nach dem Öffnen am Anfang.
// Die Zahlen kommen aus dem Lauf von Build 18 (Weg 2): drei Aufnahmen, je Datei 6 s (das Testvideo des Simulators), im Schnitt
// 0:04, 0:07 und 0:05 lang. Das zweite Stück will mehr, als seine Datei hat.

enum SIHilfe {
    static let dateiMs = 6_000

    static func stueck(_ name: String?, filmVonMs: Int, dauerMs: Int, vonMs: Int = 0, mitTon: Bool = true) -> FilmStueck {
        let stelle = name.map { DateiStelle(dateiname: $0, vonMs: vonMs, bisMs: vonMs + dauerMs) }
        return FilmStueck(teilId: Kennung(), abschnittId: Kennung(), kamera: .d, filmVonMs: filmVonMs,
                          filmBisMs: filmVonMs + dauerMs, bild: stelle, ton: mitTon ? stelle : nil)
    }

    /// Weg 2 aus Build 18: 4 s, 7 s, 5 s hintereinander.
    static let laengen = [4_000, 7_000, 5_000]

    static func wegZwei() -> Film {
        var stuecke: [FilmStueck] = []
        var an = 0
        for (i, laenge) in laengen.enumerated() {
            stuecke.append(stueck("Clip_00\(i + 1).mov", filmVonMs: an, dauerMs: laenge))
            an += laenge
        }
        return Film(dauerMs: an, stuecke: stuecke)
    }

    static var alleDateien: [String: Int] {
        ["Clip_001.mov": dateiMs, "Clip_002.mov": dateiMs, "Clip_003.mov": dateiMs]
    }

    /// Lückenlos: Jeder Teil beginnt, wo der vorige endet, keiner ist 0 ms lang, und zusammen sind sie so lang wie der Film.
    static func lueckenlos(_ teile: [SpurTeil], filmMs: Int) -> Bool {
        var stand = 0
        for teil in teile {
            guard teil.anMs == stand, teil.dauerMs > 0 else { return false }
            stand = teil.anMs + teil.dauerMs
        }
        return stand == filmMs
    }
}

@Suite("Film sichern: Länge begrenzen (SI)")
struct SILaengeTests {
    typealias H = SIHilfe

    @Test("Ein Stück verlangt nie mehr Bilder, als seine Datei hat: der Rest bleibt schwarz, der Film so lang wie im Schnitt")
    func wegZwei() {
        let film = H.wegZwei()
        let plan = film.spurPlan(.bild, dateiMs: H.alleDateien)
        let a = H.laengen[0]
        let b = H.laengen[1]
        let c = H.laengen[2]
        #expect(plan == [
            .datei(DateiStelle(dateiname: "Clip_001.mov", vonMs: 0, bisMs: a), anMs: 0),
            .datei(DateiStelle(dateiname: "Clip_002.mov", vonMs: 0, bisMs: H.dateiMs), anMs: a),
            .leer(anMs: a + H.dateiMs, dauerMs: b - H.dateiMs),
            .datei(DateiStelle(dateiname: "Clip_003.mov", vonMs: 0, bisMs: c), anMs: a + b),
        ])
        #expect(H.lueckenlos(plan, filmMs: film.dauerMs))
        for teil in plan {
            if case .datei(let stelle, _) = teil { #expect(stelle.bisMs <= H.dateiMs) }
        }
    }

    @Test("Dateien ohne Ton (Testvideo): die Ton-Spur hat keine Datei, nur eine leere Stelle über den ganzen Film")
    func ohneTon() {
        let film = H.wegZwei()
        let plan = film.spurPlan(.ton, dateiMs: [:])
        #expect(plan == [.leer(anMs: 0, dauerMs: film.dauerMs)])
        #expect(!plan.contains { $0.istDatei })
    }

    @Test("Passt jedes Stück in seine Datei, gibt es keine leere Stelle")
    func passtGanz() {
        let film = Film(dauerMs: 9_000, stuecke: [
            H.stueck("A.mov", filmVonMs: 0, dauerMs: 3_000, vonMs: 1_000),
            H.stueck("B.mov", filmVonMs: 3_000, dauerMs: 6_000),
        ])
        let plan = film.spurPlan(.bild, dateiMs: ["A.mov": 4_000, "B.mov": 6_000])
        #expect(!plan.contains { !$0.istDatei })
        #expect(plan.count == 2)
        #expect(H.lueckenlos(plan, filmMs: film.dauerMs))
    }

    @Test("Beginnt die Stelle erst am Ende der Datei oder dahinter, gibt das Stück keine Datei, nur eine leere Stelle")
    func ganzDahinter() {
        let amEnde = Film(dauerMs: 2_000, stuecke: [H.stueck("A.mov", filmVonMs: 0, dauerMs: 2_000, vonMs: H.dateiMs)])
        #expect(amEnde.spurPlan(.bild, dateiMs: ["A.mov": H.dateiMs]) == [.leer(anMs: 0, dauerMs: 2_000)])
        let dahinter = Film(dauerMs: 2_000, stuecke: [H.stueck("A.mov", filmVonMs: 0, dauerMs: 2_000, vonMs: H.dateiMs + 500)])
        #expect(dahinter.spurPlan(.bild, dateiMs: ["A.mov": H.dateiMs]) == [.leer(anMs: 0, dauerMs: 2_000)])
    }

    @Test("Fehlende Datei und Stück ohne Bild: leere Stelle, so lang wie vorgesehen")
    func fehlt() {
        let film = Film(dauerMs: 7_000, stuecke: [
            H.stueck("A.mov", filmVonMs: 0, dauerMs: 2_000),
            H.stueck(nil, filmVonMs: 2_000, dauerMs: 2_000),
            H.stueck("B.mov", filmVonMs: 4_000, dauerMs: 3_000),
        ])
        let plan = film.spurPlan(.bild, dateiMs: ["A.mov": H.dateiMs])
        #expect(plan == [
            .datei(DateiStelle(dateiname: "A.mov", vonMs: 0, bisMs: 2_000), anMs: 0),
            .leer(anMs: 2_000, dauerMs: 5_000),
        ])
        #expect(H.lueckenlos(plan, filmMs: film.dauerMs))
    }

    @Test("Ein Stück hinter dem Ende des Films wird abgeschnitten; überlappende Stücke beginnen, wo das vorige endet")
    func endeUndUeberlappung() {
        let film = Film(dauerMs: 5_000, stuecke: [
            H.stueck("A.mov", filmVonMs: 0, dauerMs: 3_000),
            H.stueck("B.mov", filmVonMs: 2_000, dauerMs: 4_000, vonMs: 1_000),
        ])
        let plan = film.spurPlan(.bild, dateiMs: ["A.mov": H.dateiMs, "B.mov": H.dateiMs])
        let ueberlapp = 3_000 - 2_000
        #expect(plan == [
            .datei(DateiStelle(dateiname: "A.mov", vonMs: 0, bisMs: 3_000), anMs: 0),
            .datei(DateiStelle(dateiname: "B.mov", vonMs: 1_000 + ueberlapp, bisMs: 1_000 + (5_000 - 2_000)), anMs: 3_000),
        ])
        #expect(H.lueckenlos(plan, filmMs: film.dauerMs))
    }

    @Test("Leerer Film: kein Teil")
    func leer() {
        #expect(Film.leer.spurPlan(.bild, dateiMs: [:]).isEmpty)
    }

    @Test("begrenzt: nie vor den Anfang, nie hinter das Ende der Datei; nichts übrig = nil")
    func begrenzt() {
        let s = DateiStelle(dateiname: "A.mov", vonMs: -200, bisMs: 7_000)
        #expect(s.begrenzt(dateiMs: H.dateiMs) == DateiStelle(dateiname: "A.mov", vonMs: 0, bisMs: H.dateiMs))
        #expect(DateiStelle(dateiname: "A.mov", vonMs: 1_000, bisMs: 2_000).begrenzt(dateiMs: H.dateiMs)
            == DateiStelle(dateiname: "A.mov", vonMs: 1_000, bisMs: 2_000))
        #expect(DateiStelle(dateiname: "A.mov", vonMs: H.dateiMs, bisMs: 7_000).begrenzt(dateiMs: H.dateiMs) == nil)
        #expect(DateiStelle(dateiname: "A.mov", vonMs: 0, bisMs: 1_000).begrenzt(dateiMs: 0) == nil)
    }

    @Test("Protokoll: je Stück Datei, gewünschte Stelle und Länge der Datei")
    func zeilen() {
        let film = Film(dauerMs: 9_000, stuecke: [
            H.stueck("A.mov", filmVonMs: 0, dauerMs: 7_000),
            H.stueck(nil, filmVonMs: 7_000, dauerMs: 1_000),
            H.stueck("B.mov", filmVonMs: 8_000, dauerMs: 1_000),
        ])
        #expect(film.stueckZeilen(dateiMs: ["A.mov": H.dateiMs]) == [
            "1: A.mov ab 0 ms, 7000 ms gewünscht, Datei 6000 ms",
            "2: ohne Bild, 1000 ms",
            "3: B.mov ab 0 ms, 1000 ms gewünscht, Datei fehlt",
        ])
    }

    @Test("Länge in Fotos: ein paar Bilder Abweichung passen, eine Sekunde nicht")
    func laengeInFotos() {
        #expect(GesichertLaenge.passt(gesichertMs: 16_000, filmMs: 16_000))
        #expect(GesichertLaenge.passt(gesichertMs: 16_000 + GesichertLaenge.spielraumMs, filmMs: 16_000))
        #expect(GesichertLaenge.passt(gesichertMs: 16_000 - GesichertLaenge.spielraumMs, filmMs: 16_000))
        #expect(!GesichertLaenge.passt(gesichertMs: 15_000, filmMs: 16_000))
        #expect(!GesichertLaenge.passt(gesichertMs: 18_000, filmMs: 16_000))
    }
}

@Suite("Film sichern: Format-Wahl (SI)")
struct SIFormatTests {
    @Test("HEVC zuerst, wenn das Gerät es kann; sonst nur H.264")
    func reihenfolge() {
        #expect(SicherFormat.reihenfolge(hevcGeht: true) == [.hevc, .h264])
        #expect(SicherFormat.reihenfolge(hevcGeht: false) == [.h264])
    }

    @Test("H.264 ist immer zuletzt dran, jedes Format nur einmal")
    func h264Zuletzt() {
        for geht in [true, false] {
            let r = SicherFormat.reihenfolge(hevcGeht: geht)
            #expect(r.last == .h264)
            #expect(Set(r).count == r.count)
        }
    }

    @Test("Namen für das Protokoll")
    func namen() {
        #expect(SicherFormat.hevc.name == "HEVC")
        #expect(SicherFormat.h264.name == "H.264")
    }
}

@Suite("Abspielen ab Anfang (SI)")
struct SIAbspielenTests {
    typealias H = SIHilfe

    @Test("Seit dem Öffnen nichts bewegt: vom Anfang, auch wenn der Zeiger in der Mitte steht")
    func nichtsBewegt() {
        let film = H.wegZwei()
        #expect(film.abspielStart(zeigerMs: film.dauerMs / 2, bewegt: false) == 0)
        #expect(film.abspielStart(zeigerMs: 0, bewegt: false) == 0)
    }

    @Test("Danach ab dem Zeiger")
    func abZeiger() {
        let film = H.wegZwei()
        let zeiger = H.laengen[0] + 1_234
        #expect(film.abspielStart(zeigerMs: zeiger, bewegt: true) == zeiger)
    }

    @Test("Am Ende des Films (und dahinter) wieder vom Anfang")
    func amEnde() {
        let film = H.wegZwei()
        #expect(film.abspielStart(zeigerMs: film.dauerMs, bewegt: true) == 0)
        #expect(film.abspielStart(zeigerMs: film.dauerMs + 500, bewegt: true) == 0)
        #expect(film.abspielStart(zeigerMs: film.dauerMs - 1, bewegt: true) == film.dauerMs - 1)
    }

    @Test("Vor dem Anfang und leerer Film: vom Anfang")
    func randfaelle() {
        #expect(H.wegZwei().abspielStart(zeigerMs: -300, bewegt: true) == 0)
        #expect(Film.leer.abspielStart(zeigerMs: 100, bewegt: true) == 0)
    }
}
