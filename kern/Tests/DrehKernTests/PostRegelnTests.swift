import Foundation
import Testing
@testable import DrehKern

/// FS4: die zwei Regeln zum Post-Blatt („fest“ und „schon online“) und das Zurücknehmen der Freigabe.
/// Kern und Server lesen dieselbe Tabelle, `schema/post_regeln.json`; der Server-Test steht in server/test/postlauf.test.mjs.
/// Hier: jede Zeile der Tabelle geht im Kern genauso aus wie dort.
enum PostRegeln {
    struct Zustandszeile: Decodable {
        let aktiv: Bool
        let abgeschlossen: Bool
        let da: Bool
    }

    struct FehlerDa: Decodable {
        let mitNeuemVersuch: Bool
        let artNeuVerbinden: Bool

        enum CodingKeys: String, CodingKey {
            case mitNeuemVersuch = "mit_neuem_versuch"
            case artNeuVerbinden = "art_neu_verbinden"
        }
    }

    struct Eintrag: Decodable {
        let plattform: String
        let zustand: String
        let fehlerArt: String?
        let neuerVersuch: Bool?
        let version: String?
        let lauf: String?

        enum CodingKeys: String, CodingKey {
            case lauf
            case plattform
            case zustand
            case fehlerArt = "fehler_art"
            case neuerVersuch = "neuer_versuch"
            case version
        }
    }

    struct Fall: Decodable {
        let name: String
        let freigegeben: Bool?
        let eingeschaltet: [String]
        let laeufe: [Eintrag]
        let fest: Bool
        let schonDa: [String]

        enum CodingKeys: String, CodingKey {
            case name
            case freigegeben
            case eingeschaltet
            case laeufe
            case fest
            case schonDa = "schon_da"
        }
    }

    struct Stand: Decodable {
        let freigegeben: Bool
        let fest: Bool
        let titel: String
    }

    struct Ablauf: Decodable {
        let titelVorher: String
        let titelNachher: String
        let nachZuruecknehmen: Stand
        let nachAendern: Stand
        let nachZweiterFreigabe: Stand

        enum CodingKeys: String, CodingKey {
            case titelVorher = "titel_vorher"
            case titelNachher = "titel_nachher"
            case nachZuruecknehmen = "nach_zuruecknehmen"
            case nachAendern = "nach_aendern"
            case nachZweiterFreigabe = "nach_zweiter_freigabe"
        }
    }

    struct Tabelle: Decodable {
        let zustaende: [String: Zustandszeile]
        let fehlerDa: FehlerDa
        let ablaufZuruecknehmen: Ablauf
        let faelle: [Fall]

        enum CodingKeys: String, CodingKey {
            case zustaende
            case fehlerDa = "fehler_da"
            case ablaufZuruecknehmen = "ablauf_zuruecknehmen"
            case faelle
        }
    }

    static func tabelle() throws -> Tabelle {
        let datei = Posten.repo.appendingPathComponent("schema").appendingPathComponent("post_regeln.json")
        return try JSONDecoder().decode(Tabelle.self, from: Data(contentsOf: datei))
    }

    static func plattformen(_ namen: [String]) throws -> [Plattform] {
        var liste: [Plattform] = []
        for name in namen {
            liste.append(try #require(Plattform(rawValue: name)))
        }
        return liste
    }

    /// Das Blatt eines Falls: Version 3, freigegeben (wenn der Fall nichts anderes sagt), mit Datei.
    static func blatt(_ fall: Fall, datei: Datei) throws -> PostBlatt {
        var blatt = Posten.blatt(try plattformen(fall.eingeschaltet), datei: datei)
        blatt.version = 3
        if fall.freigegeben != false { blatt.freigegebenAm = Posten.z("2026-12-09T12:00:00.000Z") }
        return blatt
    }

    /// Die Läufe eines Falls, der älteste zuerst; je später, desto größer `geaendertAm`.
    static func laeufe(_ fall: Fall, blatt: PostBlatt) throws -> [PostLauf] {
        var liste: [PostLauf] = []
        var minuten = 0
        var kennungen: [String: Kennung] = [:]
        for eintrag in fall.laeufe {
            minuten += 1
            let plattform = try #require(Plattform(rawValue: eintrag.plattform))
            let zustand = try #require(PostZustand(rawValue: eintrag.zustand))
            let version: Int = eintrag.version == "frueher" ? blatt.version - 1 : blatt.version
            let ms: Int = 1_800_000_000_000 + minuten * 60_000
            // Gleicher Wert im Feld `lauf` = derselbe Lauf (gleiche Kennung), eine spätere Fassung.
            var kennung = Kennung()
            if let name = eintrag.lauf {
                kennung = kennungen[name] ?? kennung
                kennungen[name] = kennung
            }
            var lauf = PostLauf(
                id: kennung, videoId: blatt.videoId, postblattId: blatt.id, postblattVersion: version,
                plattform: plattform, zustand: zustand, geaendertAm: Zeitpunkt(millisekunden: ms))
            if let art = eintrag.fehlerArt {
                let fehlerArt = try #require(PostFehlerArt(rawValue: art))
                lauf.fehler = PostFehler(art: fehlerArt, satz: "Erfundener Fehler.")
            }
            if eintrag.neuerVersuch == true { lauf.naechsterVersuchAm = Zeitpunkt(millisekunden: 1_800_100_000_000) }
            liste.append(lauf)
        }
        return liste
    }
}

@Suite("Post-Regeln: fest, schon online und Zurücknehmen gegen schema/post_regeln.json")
struct PostRegelnTests {
    let jetzt = Day13.jetzt
    let wien = Day13.wien

    @Test("Die Zustände der Tabelle sind genau die des Kerns, mit denselben Merkmalen")
    func zustaendeGleich() throws {
        let tabelle = try PostRegeln.tabelle()
        let imKern = Set(PostZustand.allCases.map(\.rawValue))
        #expect(Set(tabelle.zustaende.keys) == imKern)
        for zustand in PostZustand.allCases {
            let zeile = try #require(tabelle.zustaende[zustand.rawValue])
            #expect(zeile.aktiv == zustand.istAktiv, "aktiv: \(zustand.rawValue)")
            #expect(zeile.abgeschlossen == zustand.istAbgeschlossen, "abgeschlossen: \(zustand.rawValue)")
            #expect(zeile.da == zustand.zaehltAlsDa, "da: \(zustand.rawValue)")
            if zustand != .fehler {
                let lauf = PostLauf(videoId: Kennung(), plattform: .youtube, zustand: zustand, geaendertAm: jetzt)
                #expect(lauf.haeltVideoDa == zeile.da, "haeltVideoDa: \(zustand.rawValue)")
            }
        }
    }

    @Test("Ein Fehler hält das Video nur mit neuem Versuch oder als „neu verbinden“ da, wie in der Tabelle")
    func fehlerDaGleich() throws {
        let flaggen = try PostRegeln.tabelle().fehlerDa
        var abgelehnt = PostLauf(videoId: Kennung(), plattform: .youtube, zustand: .fehler, geaendertAm: jetzt)
        abgelehnt.fehler = PostFehler(art: .abgelehnt, satz: "Erfundener Fehler.")
        #expect(!abgelehnt.haeltVideoDa)
        var mitVersuch = abgelehnt
        mitVersuch.fehler = PostFehler(art: .voruebergehend, satz: "Erfundener Fehler.")
        mitVersuch.naechsterVersuchAm = jetzt
        #expect(mitVersuch.haeltVideoDa == flaggen.mitNeuemVersuch)
        var verbinden = abgelehnt
        verbinden.fehler = PostFehler(art: .neuVerbinden, satz: "Erfundener Fehler.")
        #expect(verbinden.haeltVideoDa == flaggen.artNeuVerbinden)
    }

    @Test("Jeder Fall der Tabelle: fest und schon da gehen im Kern aus wie am Server")
    func faelleGleich() throws {
        let tabelle = try PostRegeln.tabelle()
        #expect(!tabelle.faelle.isEmpty)
        let datei = Posten.datei()
        let grenzen = try Posten.grenzen()
        let verbindungen = Posten.verbunden([.youtube, .instagram])
        for fall in tabelle.faelle {
            let blatt = try PostRegeln.blatt(fall, datei: datei)
            let laeufe = try PostRegeln.laeufe(fall, blatt: blatt)
            let erwarteteDa = try PostRegeln.plattformen(fall.schonDa)

            #expect(PostFreigabe.istFest(blatt, laeufe: laeufe) == fall.fest, "fest: \(fall.name)")
            #expect(PostFreigabe.schonDa(blatt, laeufe: laeufe) == erwarteteDa, "schon da: \(fall.name)")

            // Was daraus folgt: Zurücknehmen und Ändern gehen genau dann, wenn das Blatt nicht fest ist.
            let zurueck = PostFreigabe.zuruecknehmen(blatt, laeufe: laeufe)
            let geaendert = PostFreigabe.aendern(blatt, .titel("Anders"), laeufe: laeufe, jetzt: jetzt, zeitzone: wien)
            if fall.fest {
                #expect(zurueck == .failure(.fest), "zurücknehmen: \(fall.name)")
                #expect(geaendert == .failure(.fest), "ändern: \(fall.name)")
            } else {
                #expect(try zurueck.get().freigegebenAm == nil, "zurücknehmen: \(fall.name)")
                #expect(try geaendert.get().freigegebenAm == nil, "ändern: \(fall.name)")
            }

            // Freigeben: fest → .fest; sonst lehnt es genau die Plattformen „schon da“ ab.
            let frei = PostFreigabe.freigeben(
                blatt, art: .short, datei: datei, verbindungen: verbindungen, grenzen: grenzen,
                laeufe: laeufe, jetzt: jetzt, zeitzone: wien)
            if fall.fest {
                #expect(frei == .failure(.fest), "freigeben: \(fall.name)")
            } else if erwarteteDa.isEmpty {
                #expect(try frei.get().freigegebenAm == jetzt, "freigeben: \(fall.name)")
            } else {
                #expect(frei == .failure(.schonOnline(erwarteteDa)), "freigeben: \(fall.name)")
            }
        }
    }

    @Test("Freigeben → App weg → Zurücknehmen → Ändern → wieder Freigeben: derselbe Ausgang wie am Server")
    func zuruecknehmenOhneLauf() throws {
        let ablauf = try PostRegeln.tabelle().ablaufZuruecknehmen
        let datei = Posten.datei()
        let grenzen = try Posten.grenzen()
        let verbindungen = Posten.verbunden([.youtube])
        func freigeben(_ blatt: PostBlatt) -> Result<PostBlatt, BlattFehler> {
            PostFreigabe.freigeben(
                blatt, art: .short, datei: datei, verbindungen: verbindungen, grenzen: grenzen,
                laeufe: [], jetzt: jetzt, zeitzone: wien)
        }
        func stand(_ blatt: PostBlatt) -> PostRegeln.Stand {
            PostRegeln.Stand(freigegeben: blatt.freigegebenAm != nil, fest: PostFreigabe.istFest(blatt, laeufe: []), titel: blatt.titel)
        }

        // Freigeben; die App ist weg, ein Post-Lauf wird nie angelegt (laeufe bleibt leer).
        let entwurf = Posten.blatt([.youtube], titel: ablauf.titelVorher, datei: datei)
        let frei = try freigeben(entwurf).get()
        #expect(frei.freigegebenAm == jetzt)
        #expect(!PostFreigabe.istFest(frei, laeufe: []))

        // Zurücknehmen.
        let zurueck = try PostFreigabe.zuruecknehmen(frei, laeufe: []).get()
        #expect(stand(zurueck) == ablauf.nachZuruecknehmen)

        // Ändern.
        let geaendert = try PostFreigabe.aendern(zurueck, .titel(ablauf.titelNachher), laeufe: [], jetzt: jetzt, zeitzone: wien).get()
        #expect(stand(geaendert) == ablauf.nachAendern)

        // Noch einmal freigeben.
        let nochmal = try freigeben(geaendert).get()
        #expect(stand(nochmal) == ablauf.nachZweiterFreigabe)

        // Ändern ohne vorher zurückzunehmen geht ebenfalls: es ist dasselbe Zurücknehmen.
        let direkt = try PostFreigabe.aendern(frei, .titel(ablauf.titelNachher), laeufe: [], jetzt: jetzt, zeitzone: wien).get()
        #expect(stand(direkt) == ablauf.nachAendern)
    }

    @Test("Läuft ein Post, hält er das Blatt fest: zurücknehmen geht erst nach dem Absagen")
    func zuruecknehmenMitLauf() throws {
        let datei = Posten.datei()
        var blatt = Posten.blatt([.youtube], datei: datei)
        blatt.version = 3
        blatt.freigegebenAm = jetzt
        var lauf = PostLauf(
            videoId: blatt.videoId, postblattId: blatt.id, postblattVersion: blatt.version,
            plattform: .youtube, zustand: .laedt, geaendertAm: Posten.z("2026-12-09T12:05:00.000Z"))
        #expect(PostFreigabe.zuruecknehmen(blatt, laeufe: [lauf]) == .failure(.fest))
        lauf.zustand = .abgesagt
        lauf.geaendertAm = Posten.z("2026-12-09T12:10:00.000Z")
        #expect(try PostFreigabe.zuruecknehmen(blatt, laeufe: [lauf]).get().freigegebenAm == nil)
        // Ein Entwurf bleibt, wie er ist.
        var entwurf = blatt
        entwurf.freigegebenAm = nil
        #expect(try PostFreigabe.zuruecknehmen(entwurf, laeufe: []).get() == entwurf)
    }

    @Test("Schon online zählt auch einen laufenden und einen geplanten Post (nicht nur online)")
    func schonOnlineLaufendUndGeplant() throws {
        let datei = Posten.datei()
        let grenzen = try Posten.grenzen()
        let verbindungen = Posten.verbunden([.youtube, .instagram, .tiktok])
        var entwurf = Posten.blatt([.youtube, .instagram], datei: datei)
        entwurf.version = 3
        // Läufe einer früheren Freigabe: YouTube lädt gerade, Instagram ist geplant (zählt nicht als online, wartet aber auf den Zeitpunkt).
        let laufend = PostLauf(
            videoId: entwurf.videoId, postblattId: entwurf.id, postblattVersion: 2,
            plattform: .youtube, zustand: .laedt, geaendertAm: Posten.z("2026-12-09T12:05:00.000Z"))
        let geplant = PostLauf(
            videoId: entwurf.videoId, postblattId: entwurf.id, postblattVersion: 2,
            plattform: .instagram, zustand: .freigegeben, geaendertAm: Posten.z("2026-12-09T12:06:00.000Z"))
        let laeufe = [laufend, geplant]
        #expect(PostFreigabe.schonDa(entwurf, laeufe: laeufe) == [.youtube, .instagram])
        let ergebnis = PostFreigabe.freigeben(
            entwurf, art: .short, datei: datei, verbindungen: verbindungen, grenzen: grenzen,
            laeufe: laeufe, jetzt: jetzt, zeitzone: wien)
        #expect(ergebnis == .failure(.schonOnline([.youtube, .instagram])))
        #expect(BlattFehler.schonOnline([.youtube]).satz == "Auf YouTube ist das Video schon online.")

        // Nur das Laufende: Instagram darf noch hinaus.
        var nurInstagram = entwurf
        nurInstagram.plattformen[0].an = false
        #expect(PostFreigabe.schonDa(nurInstagram, laeufe: [laufend]).isEmpty)
        #expect(try PostFreigabe.freigeben(
            nurInstagram, art: .short, datei: datei, verbindungen: verbindungen, grenzen: grenzen,
            laeufe: [laufend], jetzt: jetzt, zeitzone: wien).get().freigegebenAm == jetzt)

        // Ändern eines (nicht festen) freigegebenen Blatts schaltet die Plattformen aus, auf denen das Video schon da ist.
        var frei = entwurf
        frei.freigegebenAm = jetzt
        let geaendert = try PostFreigabe.aendern(frei, .titel("Anders"), laeufe: laeufe, jetzt: jetzt, zeitzone: wien).get()
        #expect(geaendert.freigegebenAm == nil)
        #expect(geaendert.eingeschaltet.isEmpty)
    }
}

extension PostRegeln.Stand: Equatable {}
