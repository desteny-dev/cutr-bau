import Foundation
import Testing
@testable import DrehKern

/// Auftrag E09: Ändern (Kanal, Format, Video) mit „inzwischen geändert“. Erwartet wird, was aus den Eingaben folgt
/// oder was der Kern selbst liefert (Vorher/Nachher), keine im Kopf gerechneten Zahlen.
@Suite("E09: Ändern und inzwischen geändert")
struct E09Tests {
    private func format() throws -> Format {
        try Day13.laden().format("D")
    }

    private func stand(_ format: Format, version: Int = 3) -> Abgleichstand {
        Abgleichstand(basis: [Basis(version: version, dokument: .format(format).mitVersion(version))])
    }

    private func takt(_ anzahl: Int) -> TaktZiel { TaktZiel(anzahl: anzahl, zeitraum: .woche) }

    private func mitTakt(_ format: Format, _ takt: TaktZiel) -> Format {
        var kopie = format
        kopie.taktZiel = takt
        return kopie
    }

    @Test("Dasselbe Feld: Claude war schneller, meine Änderung wird gemeldet, der Stand des Servers gilt")
    func gleichesFeld() throws {
        let f = try format()
        var s = stand(f)
        let meins = Schritt(.formatAendern(format: f.id, feld: .taktZiel(takt(2))))
        _ = s.vormerken(meins)
        let claude = mitTakt(f, takt(5))
        s.uebernehmen([Basis(version: 4, dokument: .format(claude))], bis: 9, jetzt: Day13.jetzt)
        #expect(s.wartend.isEmpty)
        #expect(s.schlange.nichtUebernommen.count == 1)
        let grund = s.schlange.nichtUebernommen.first?.grund
        #expect(grund == .inzwischenGeaendert(was: "Der Takt", name: f.name))
        #expect(s.ansicht(.format(f.id))?.format?.taktZiel == takt(5))
        let satz = s.schlange.nichtUebernommen.first?.inzwischenSatz
        #expect(satz?.contains(f.name) == true)
        #expect(satz?.hasPrefix("Der Takt") == true)
    }

    @Test("Anderes Feld: Claude ändert den Namen, ich den Takt — mein Takt gilt, keine Meldung")
    func anderesFeld() throws {
        let f = try format()
        var s = stand(f)
        let meins = Schritt(.formatAendern(format: f.id, feld: .taktZiel(takt(2))))
        _ = s.vormerken(meins)
        var claude = f
        claude.name = "Anderer Name"
        s.uebernehmen([Basis(version: 4, dokument: .format(claude))], bis: 9, jetzt: Day13.jetzt)
        #expect(s.wartend.map(\.id) == [meins.id])
        #expect(s.schlange.nichtUebernommen.isEmpty)
        #expect(s.ansicht(.format(f.id))?.format?.taktZiel == takt(2))
        #expect(s.ansicht(.format(f.id))?.format?.name == "Anderer Name")
    }

    @Test("Claude setzt dasselbe, was ich wollte: keine Meldung")
    func gleicherWert() throws {
        let f = try format()
        var s = stand(f)
        _ = s.vormerken(Schritt(.formatAendern(format: f.id, feld: .taktZiel(takt(2)))))
        s.uebernehmen([Basis(version: 4, dokument: .format(mitTakt(f, takt(2))))], bis: 9, jetzt: Day13.jetzt)
        #expect(s.schlange.nichtUebernommen.isEmpty)
    }

    @Test("Der Server meldet 409 (gleichzeitig geändert): dieselbe Regel, der neue Stand wird die Basis")
    func ueberKonflikt() throws {
        let f = try format()
        var s = stand(f)
        _ = s.vormerken(Schritt(.formatAendern(format: f.id, feld: .taktZiel(takt(2)))))
        let naechste = s.naechsteSendung(jetzt: Day13.jetzt)
        let sendung = try #require(naechste)
        s.konflikt(sendung, version: 4, dokument: .format(mitTakt(f, takt(5))), jetzt: Day13.jetzt)
        #expect(s.wartend.isEmpty)
        #expect(s.schlange.nichtUebernommen.map(\.grund) == [.inzwischenGeaendert(was: "Der Takt", name: f.name)])
        #expect(s.basis[.format(f.id)]?.version == 4)
        #expect(s.ansicht(.format(f.id))?.format?.taktZiel == takt(5))
    }

    @Test("409 mit anderem Feld: mein Schritt wird auf den neuen Stand gelegt und geht danach durch")
    func konfliktAnderesFeld() throws {
        let f = try format()
        var s = stand(f)
        _ = s.vormerken(Schritt(.formatAendern(format: f.id, feld: .taktZiel(takt(2)))))
        let naechste = s.naechsteSendung(jetzt: Day13.jetzt)
        let sendung = try #require(naechste)
        var claude = f
        claude.kuerzel = "Z"
        s.konflikt(sendung, version: 4, dokument: .format(claude), jetzt: Day13.jetzt)
        #expect(s.schlange.nichtUebernommen.isEmpty)
        let danach = s.naechsteSendung(jetzt: Day13.jetzt)
        let neu = try #require(danach)
        #expect(neu.basisVersion == 4)
        #expect(neu.dokument.format?.taktZiel == takt(2))
        #expect(neu.dokument.format?.kuerzel == "Z")
    }

    @Test("Zwei Schritte auf dasselbe Feld: beide werden gemeldet, ein Schritt auf ein anderes Feld bleibt")
    func mehrereSchritte() throws {
        let f = try format()
        var s = stand(f)
        _ = s.vormerken(Schritt(.formatAendern(format: f.id, feld: .taktZiel(takt(2)))))
        _ = s.vormerken(Schritt(.formatAendern(format: f.id, feld: .taktZiel(takt(1)))))
        let name = Schritt(.formatAendern(format: f.id, feld: .name("Mein Name")))
        _ = s.vormerken(name)
        s.uebernehmen([Basis(version: 4, dokument: .format(mitTakt(f, takt(5))))], bis: 9, jetzt: Day13.jetzt)
        #expect(s.schlange.nichtUebernommen.count == 2)
        #expect(s.wartend.map(\.id) == [name.id])
        #expect(s.ansicht(.format(f.id))?.format?.name == "Mein Name")
        #expect(s.ansicht(.format(f.id))?.format?.taktZiel == takt(5))
    }

    @Test("Kanal und Video: Sprache, Termin und Sprech-Art melden dasselbe, jedes mit seinem Wort")
    func kanalUndVideo() throws {
        let tag = try Day13.laden()
        let kanal = tag.kanal
        var sk = Abgleichstand(basis: [Basis(version: 2, dokument: .kanal(kanal).mitVersion(2))])
        _ = sk.vormerken(Schritt(.kanalAendern(kanal: kanal.id, feld: .spracheVideos("en"))))
        var kClaude = kanal
        kClaude.spracheVideos = "fr"
        sk.uebernehmen([Basis(version: 3, dokument: .kanal(kClaude))], bis: 5, jetzt: Day13.jetzt)
        #expect(sk.schlange.nichtUebernommen.map(\.grund) == [.inzwischenGeaendert(was: "Die Sprache", name: kanal.name)])

        let video = tag.alleVideos[0]
        var sv = Abgleichstand(basis: [Basis(version: 2, dokument: .video(video).mitVersion(2))])
        let tagEins = Kalendertag(zeitpunkt: Day13.jetzt, zeitzone: Day13.wien)
        _ = sv.vormerken(Schritt(.videoAendern(video: video.id, feld: .termin(tagEins))))
        _ = sv.vormerken(Schritt(.videoAendern(video: video.id, feld: .drehText(.frei))))
        var vClaude = video
        vClaude.termin = tagEins.plus(tage: 3)
        vClaude.drehText = .ablesen
        sv.uebernehmen([Basis(version: 3, dokument: .video(vClaude))], bis: 5, jetzt: Day13.jetzt)
        #expect(sv.schlange.nichtUebernommen.map(\.grund) == [
            .inzwischenGeaendert(was: "Der Termin", name: video.titel),
            .inzwischenGeaendert(was: "Die Sprech-Art", name: video.titel),
        ])
    }

    @Test("Beispiel: Takt von 3 auf 2 — die Zeilen des Kerns zeigen sofort das neue Ziel")
    func taktBeispiel() throws {
        let tag = try Day13.laden()
        var f = tag.format("D")
        f.taktZiel = takt(3)
        var s = stand(f)
        let vorher = Takt.zeilen(kanal: tag.kanal, formate: [try #require(s.ansicht(.format(f.id))?.format)], videos: tag.alleVideos, jetzt: Day13.jetzt)
        #expect(vorher.first { $0.formatId == f.id }?.ziel == 3)
        _ = s.vormerken(Schritt(.formatAendern(format: f.id, feld: .taktZiel(takt(2)))))
        let nachher = Takt.zeilen(kanal: tag.kanal, formate: [try #require(s.ansicht(.format(f.id))?.format)], videos: tag.alleVideos, jetzt: Day13.jetzt)
        #expect(nachher.first { $0.formatId == f.id }?.ziel == 2)
        #expect(nachher.first { $0.formatId == f.id }?.text.hasSuffix("/ 2") == true)
    }

    @Test("Der neue Grund übersteht Speichern und Lesen")
    func grundCodable() throws {
        let f = try format()
        let n = NichtUebernommen(
            schritt: Schritt(.formatAendern(format: f.id, feld: .name("X"))),
            grund: .inzwischenGeaendert(was: "Der Name", name: f.name), am: Day13.jetzt)
        let daten = try Kodierung.schreiben(n)
        #expect(try Kodierung.lesen(NichtUebernommen.self, aus: daten) == n)
    }
}
