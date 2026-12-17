import Foundation
import Testing
@testable import DrehKern

@Suite("Kopplung: Beispiele und Ereignisse")
struct KopplungBeispielTests {
    typealias K = Kopplung

    static func gespraechZeilen() throws -> [Data] {
        let datei = try Data(contentsOf: K.ordner.appendingPathComponent("nachricht").appendingPathComponent("gespraech.jsonl"))
        return datei.split(separator: UInt8(ascii: "\n")).map { Data($0) }
    }

    @Test("Gespräch (beispiele/kopplung): 20 Nachrichten von hallo bis clip, unverändert zurückgeschrieben")
    func gespraech() throws {
        let zeilen = try Self.gespraechZeilen()
        #expect(zeilen.count == 20)
        let nachrichten = try zeilen.map { try Nachricht.lesen(kopf: $0) }
        #expect(nachrichten.first?.art == .hallo)
        #expect(nachrichten.last?.art == .clip)
        for (zeile, n) in zip(zeilen, nachrichten) {
            let zurueck = try n.kopfJSON()
            #expect(try Kodierung.lesen(JSONWert.self, aus: zurueck) == Kodierung.lesen(JSONWert.self, aus: zeile))
        }
        // nr zählt je Absender ab 1 ohne Lücke.
        for von in Set(nachrichten.map(\.von)) {
            let nummern = nachrichten.filter { $0.von == von }.map(\.nr)
            #expect(nummern == Array(1...nummern.count))
        }
        // Als Rahmen hintereinander, Byte für Byte gelesen: dieselben 20.
        var strom = Data()
        for n in nachrichten { strom.append(try Rahmen.schreiben(n)) }
        var leser = NachrichtenLeser()
        var gelesen: [Nachricht] = []
        for byte in strom { gelesen += try leser.lesen(Data([byte])) }
        #expect(gelesen == nachrichten)
    }

    @Test("Geräte (beispiele/kopplung): gültige Liste, Namen A Totale · B nah · C oben · D vorne")
    func geraete() throws {
        let ordner = K.ordner.appendingPathComponent("geraet")
        let dateien = try FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        let geraete = try dateien.map { try Kodierung.lesen(Geraet.self, aus: Data(contentsOf: $0)) }
        try GeraeteListe.pruefen(geraete)
        #expect(geraete.map(GeraeteListe.anzeigeName) == ["A Totale", "B nah", "C oben", "D vorne"])
        for (datei, g) in zip(dateien, geraete) {
            #expect(try Kodierung.lesen(JSONWert.self, aus: Kodierung.schreiben(g))
                == Kodierung.lesen(JSONWert.self, aus: Data(contentsOf: datei)))
        }
        // Die Regeln ergeben dieselben Buchstaben und Plätze wie die Beispiele.
        let regeln = try K.liste()
        for g in geraete {
            let nachRegel = regeln.first { $0.name == g.name }
            #expect(nachRegel?.buchstabe == g.buchstabe)
            #expect(nachRegel.map(GeraeteListe.anzeigeName) == GeraeteListe.anzeigeName(g))
        }
    }

    @Test("Ereignisse der Kopplung: hin und zurück, Uhr-Stand lesbar")
    func ereignisse() throws {
        let g = Geraet(id: K.b, name: "iPhone 18 Pro Max", rolle: .kamera, buchstabe: .b)
        let stand = UhrStand(versatzMs: 3250, genauigkeitMs: 8)
        let liste = [
            Ereignis.geraetDa(id: K.k(41), drehId: K.dreh, regieId: K.regie, zeitMs: 0, geraet: g),
            Ereignis.uhrGemessen(id: K.k(42), drehId: K.dreh, regieId: K.regie, zeitMs: 900, geraet: K.b, stand: stand),
            Ereignis.kameraGewaehlt(id: K.k(43), drehId: K.dreh, regieId: K.regie, zeitMs: 1000, geraet: K.b),
            Ereignis.geraetWeg(id: K.k(44), drehId: K.dreh, regieId: K.regie, zeitMs: 2000, geraet: K.b),
        ]
        #expect(liste.map(\.art.rawValue) == ["geraet_da", "uhr_gemessen", "kamera_gewaehlt", "geraet_weg"])
        for e in liste {
            #expect(try Kodierung.lesen(Ereignis.self, aus: Kodierung.schreiben(e)) == e)
            #expect(e.betroffenesGeraet == K.b)
            #expect(e.geraetId == K.regie)
        }
        #expect(liste[0].daten[DatenSchluessel.buchstabe] == .text("B"))
        #expect(liste[1].uhrStand == stand)
        #expect(liste[0].uhrStand == nil)
    }

    @Test("Die Ableitung der Takes übergeht die Ereignisse der Kopplung (auch als letztes Ereignis)")
    func takesUebergehen() throws {
        for name in ["teil_fuer_teil", "in_einem_durch", "nachdrehen"] {
            let d = try DrehBeispiele.mitEreignissen(name)
            let ende = d.ereignisse.map(\.zeitMs).max() ?? 0
            let g = Geraet(id: K.b, name: "B", rolle: .kamera, buchstabe: .b)
            var mit = d
            mit.ereignisse.insert(
                .geraetDa(id: K.k(51), drehId: d.dreh.id, regieId: DrehBeispiele.geraet, zeitMs: 0, geraet: g), at: 0)
            mit.ereignisse.insert(
                .uhrGemessen(id: K.k(52), drehId: d.dreh.id, regieId: DrehBeispiele.geraet, zeitMs: 0,
                             geraet: K.b, stand: UhrStand(versatzMs: 3250, genauigkeitMs: 8)), at: 1)
            mit.ereignisse.append(
                .kameraGewaehlt(id: K.k(53), drehId: d.dreh.id, regieId: DrehBeispiele.geraet, zeitMs: ende + 1, geraet: K.b))
            mit.ereignisse.append(
                .geraetWeg(id: K.k(54), drehId: d.dreh.id, regieId: DrehBeispiele.geraet, zeitMs: ende + 600_000, geraet: K.b))
            #expect(TakeAbleitung.takes(mit) == TakeAbleitung.takes(d), "\(name)")
            #expect(TakeAbleitung.teile([mit]) == TakeAbleitung.teile([d]), "\(name)")
        }
    }
}
