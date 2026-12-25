import Foundation
import Testing
@testable import DrehKern

// Auftrag VK1: Der Stand am Bild entsteht von selbst. Jeder Test geht über `Bestand`, also über
// `TakeAbleitung`, `Stand.von` und `BildStand.von` zusammen. Kein Feld wird von Hand gesetzt; die Takes
// entstehen aus Ereignissen eines Test-Drehs. Die erwarteten Werte stehen fest im Test.

/// Erfundene Bausteine für die Tests dieser Datei.
enum BestandHilfen {
    static let geraet = Kennung(text: "00000000-0000-4000-8000-0000000000d1")!
    static let kanal = Kennung(text: "00000000-0000-4000-8000-00000000000a")!
    static let start = Zeitpunkt(millisekunden: 1_800_000_000_000)
    static let heute = Kalendertag(text: "2026-12-10")!

    static func video(_ titel: String, art: VideoArt = .langvideo, originalId: Kennung? = nil) -> Video {
        Video(
            kanalId: kanal, titel: titel, art: art, originalId: originalId,
            angelegtAm: Zeitpunkt(millisekunden: 0))
    }

    /// Ein Plan mit einem Abschnitt, in dem die Teile stehen.
    static func plan(_ video: Video, _ teile: [Teil]) -> Plan {
        Plan(videoId: video.id, abschnitte: [
            Abschnitt(titel: "Alles", farbe: 1, zielDauerMs: 60_000, teile: teile),
        ])
    }

    static func sprechen(_ titel: String) -> Teil {
        Teil(titel: titel, art: .sprechen, text: ["Hallo."])
    }

    static func bRoll(_ titel: String) -> Teil {
        Teil(titel: titel, art: .bRoll, festeDauerMs: 4000)
    }

    static func ereignis(_ dreh: Dreh, _ zeitMs: Int, _ art: EreignisArt, _ daten: [String: JSONWert] = [:]) -> Ereignis {
        Ereignis(drehId: dreh.id, geraetId: geraet, zeitMs: zeitMs, art: art, daten: daten)
    }

    /// Ein Dreh „Teil für Teil“: Jeder Teil wird einmal aufgenommen, 5 s lang, mit dem Urteil dahinter.
    /// Die Ereignisse sind die, die die App beim Drehen schreiben würde (Aufnahme, Take-Start, Take-Ende).
    static func dreh(_ video: Video, nummer: Int = 1, aufnahmen: [(teil: Teil, urteil: TakeUrteil)]) -> DrehMitEreignissen {
        let dreh = Dreh(
            videoId: video.id, nummer: nummer, art: .teilFuerTeil, teilIds: aufnahmen.map { $0.teil.id }, start: start)
        var liste: [Ereignis] = [ereignis(dreh, 0, .aufnahmeStart)]
        var zeit = 1000
        for aufnahme in aufnahmen {
            let teil = JSONWert.text(aufnahme.teil.id.text)
            liste.append(ereignis(dreh, zeit, .takeStart, [DatenSchluessel.teilId: teil]))
            let urteil = JSONWert.text(aufnahme.urteil.rawValue)
            liste.append(ereignis(
                dreh, zeit + 5000, .takeEnde, [DatenSchluessel.teilId: teil, DatenSchluessel.urteil: urteil]))
            zeit += 10_000
        }
        liste.append(ereignis(dreh, zeit, .aufnahmeEnde))
        return DrehMitEreignissen(dreh: dreh, ereignisse: liste)
    }

    /// Der Nutzer setzt das Zeichen eines Teils von Hand („nachdrehen“ = ✕) – ein Ereignis am Ende des Drehs.
    static func verwerfen(_ teil: Teil, in dreh: DrehMitEreignissen) -> DrehMitEreignissen {
        var neu = dreh
        let daten: [String: JSONWert] = [
            DatenSchluessel.teilId: .text(teil.id.text),
            DatenSchluessel.zeichen: .text(TeilZeichen.nachdrehen.rawValue),
        ]
        neu.ereignisse.append(ereignis(dreh.dreh, 500_000, .urteilGesetzt, daten))
        return neu
    }

    static func blatt(_ video: Video, mitDatei: Bool) -> PostBlatt {
        PostBlatt(videoId: video.id, dateiId: mitDatei ? Kennung() : nil, titel: video.titel)
    }

    static func lauf(
        _ video: Video, _ zustand: PostZustand, fehler: PostFehlerArt? = nil, naechsterVersuchInMinuten: Int? = nil
    ) -> PostLauf {
        let jetzt = Zeitpunkt(millisekunden: 1_800_000_100_000)
        var lauf = PostLauf(videoId: video.id, plattform: .youtube, zustand: zustand, geaendertAm: jetzt)
        if let fehler {
            lauf.fehler = PostFehler(art: fehler, satz: "Erfundener Fehler.")
        }
        if let minuten = naechsterVersuchInMinuten {
            lauf.naechsterVersuchAm = Zeitpunkt(millisekunden: jetzt.millisekunden + minuten * 60_000)
        }
        return lauf
    }
}

@Suite("Bestand: der Stand am Bild aus Dokumenten, Ereignissen, Post-Blättern und Post-Läufen")
struct BestandTests {
    typealias H = BestandHilfen

    // MARK: (a) bis (b): Im Schnitt, sobald ein Teil gedreht ist

    @Test("(a) Drei Teile geplant, einer gedreht: Im Schnitt, und als Nächstes kommt weiter Drehen")
    func einTeilGedreht() {
        let video = H.video("Drei Teile")
        let hook = H.sprechen("Hook")
        let mitte = H.sprechen("Mitte")
        let schluss = H.sprechen("Schluss")
        let plan = H.plan(video, [hook, mitte, schluss])

        let vorher = Bestand(videos: [video], plaene: [plan], drehs: [])
        #expect(vorher[video.id]?.stand == .geplant)
        #expect(vorher[video.id]?.bildStand == .geplant)

        let dreh = H.dreh(video, aufnahmen: [(hook, .gut)])
        let nachher = Bestand(videos: [video], plaene: [plan], drehs: [dreh])
        let eintrag = nachher[video.id]
        #expect(eintrag?.stand == .teilsGedreht)
        #expect(eintrag?.bildStand == .imSchnitt)
        #expect(eintrag?.teileMitBrauchbaremTake == Set([hook.id]))

        let weiter = AlsNaechstes.eintraege(
            videos: [video], plaene: [plan], heute: H.heute,
            teileMitBrauchbaremTake: eintrag?.teileMitBrauchbaremTake ?? [])
        #expect(weiter.count == 1)
        #expect(weiter.first?.stand == .teilsGedreht)
        #expect(weiter.first?.schritt == .drehen)
    }

    @Test("Sind alle Teile gedreht, ist das Bild im Schnitt und als Nächstes kommt die Übergabe")
    func alleTeileGedreht() {
        let video = H.video("Alles gedreht")
        let hook = H.sprechen("Hook")
        let mitte = H.sprechen("Mitte")
        let plan = H.plan(video, [hook, mitte])
        let dreh = H.dreh(video, aufnahmen: [(hook, .gut), (mitte, .gut)])
        let eintrag = Bestand(videos: [video], plaene: [plan], drehs: [dreh])[video.id]
        #expect(eintrag?.stand == .gedreht)
        #expect(eintrag?.bildStand == .imSchnitt)
        let weiter = AlsNaechstes.eintraege(
            videos: [video], plaene: [plan], heute: H.heute,
            teileMitBrauchbaremTake: eintrag?.teileMitBrauchbaremTake ?? [])
        #expect(weiter.first?.schritt == .schneiden)
    }

    @Test("(b) Nur ein B-Roll-Teil gedreht: Im Schnitt")
    func nurBRollGedreht() {
        let video = H.video("Mit Bildern")
        let sprechen = H.sprechen("Hook")
        let bRoll = H.bRoll("Werkstatt")
        let plan = H.plan(video, [sprechen, bRoll])
        let dreh = H.dreh(video, aufnahmen: [(bRoll, .gut)])
        let eintrag = Bestand(videos: [video], plaene: [plan], drehs: [dreh])[video.id]
        #expect(eintrag?.stand == .teilsGedreht)
        #expect(eintrag?.bildStand == .imSchnitt)
    }

    @Test("Ein Take, der nicht gut war, zählt nicht: Das Bild bleibt auf Geplant")
    func nochmalZaehltNicht() {
        let video = H.video("Nochmal")
        let hook = H.sprechen("Hook")
        let plan = H.plan(video, [hook])
        let dreh = H.dreh(video, aufnahmen: [(hook, .nochmal)])
        let eintrag = Bestand(videos: [video], plaene: [plan], drehs: [dreh])[video.id]
        #expect(eintrag?.stand == .geplant)
        #expect(eintrag?.bildStand == .geplant)
        #expect(eintrag?.teileMitBrauchbaremTake == Set<Kennung>())
    }

    @Test("Ein Dreh eines anderen Videos oder ein freier Dreh ändert nichts")
    func fremdeDrehs() {
        let video = H.video("Eigenes")
        let anderes = H.video("Anderes")
        let hook = H.sprechen("Hook")
        let plan = H.plan(video, [hook])
        let fremd = H.dreh(anderes, aufnahmen: [(hook, .gut)])
        var frei = H.dreh(anderes, aufnahmen: [(hook, .gut)])
        frei.dreh.videoId = nil
        frei.dreh.art = .frei
        let eintrag = Bestand(videos: [video, anderes], plaene: [plan], drehs: [fremd, frei])[video.id]
        #expect(eintrag?.bildStand == .geplant)
    }

    // MARK: (c) bis (e): Datei und Posts

    @Test("(c) Short ohne eigenen Dreh, ein Post-Blatt hat eine fertige Datei gewählt: Fertig, noch nicht gepostet")
    func shortMitDatei() {
        let lang = H.video("Langvideo")
        let kurz = H.video("Short", art: .short, originalId: lang.id)
        let blatt = H.blatt(kurz, mitDatei: true)
        let eintrag = Bestand(videos: [lang, kurz], plaene: [], drehs: [], blaetter: [blatt])[kurz.id]
        #expect(eintrag?.stand == .idee)
        #expect(eintrag?.bildStand == .fertig)
        #expect(eintrag?.bildStand.wort == "Fertig, noch nicht gepostet")
    }

    @Test("Ein Blatt ohne Datei oder im Papierkorb macht nichts fertig")
    func blattOhneDatei() {
        let video = H.video("Kurz", art: .short)
        let ohne = H.blatt(video, mitDatei: false)
        var korb = H.blatt(video, mitDatei: true)
        korb.geloeschtAm = Zeitpunkt(millisekunden: 5)
        let eintrag = Bestand(videos: [video], plaene: [], drehs: [], blaetter: [ohne, korb])[video.id]
        #expect(eintrag?.bildStand == .geplant)
    }

    @Test("(d) Wie (c), dazu ein Post-Lauf, der auf den PC wartet: Wartet")
    func shortMitLauf() {
        let video = H.video("Short", art: .short)
        let blatt = H.blatt(video, mitDatei: true)
        let lauf = H.lauf(video, .wartetAufPC)
        let eintrag = Bestand(videos: [video], plaene: [], drehs: [], blaetter: [blatt], laeufe: [lauf])[video.id]
        #expect(eintrag?.bildStand == .wartet)
    }

    @Test("(e) Ein Fehler mit neuem Versuch wartet weiter, ein endgültiger Fehler ist wieder Fertig")
    func fehlerLaeufe() {
        let video = H.video("Short", art: .short)
        let blatt = H.blatt(video, mitDatei: true)

        func bild(_ lauf: PostLauf) -> BildStand? {
            Bestand(videos: [video], plaene: [], drehs: [], blaetter: [blatt], laeufe: [lauf])[video.id]?.bildStand
        }
        let mitVersuch = H.lauf(video, .fehler, fehler: .voruebergehend, naechsterVersuchInMinuten: 5)
        let endgueltig = H.lauf(video, .fehler, fehler: .abgelehnt)
        let verbinden = H.lauf(video, .fehler, fehler: .neuVerbinden)
        #expect(bild(mitVersuch) == .wartet)
        #expect(bild(endgueltig) == .fertig)
        #expect(bild(verbinden) == .wartet)
        #expect(bild(H.lauf(video, .inTiktokFertigstellen)) == .wartet)
        #expect(bild(H.lauf(video, .abgesagt)) == .fertig)
    }

    @Test("(e) Ein Lauf, der online ist, zeigt Online, auch wenn der Link noch nicht im Video steht")
    func laufOnlineOhneLink() {
        let video = H.video("Short", art: .short)
        #expect(video.posts.isEmpty)
        let blatt = H.blatt(video, mitDatei: true)
        let lauf = H.lauf(video, .online)
        let eintrag = Bestand(videos: [video], plaene: [], drehs: [], blaetter: [blatt], laeufe: [lauf])[video.id]
        #expect(eintrag?.stand == .idee)
        #expect(eintrag?.bildStand == .online)
    }

    @Test("Ein Lauf eines anderen Videos zählt nicht")
    func fremderLauf() {
        let video = H.video("Eigenes", art: .short)
        let anderes = H.video("Anderes", art: .short)
        let blatt = H.blatt(video, mitDatei: true)
        let lauf = H.lauf(anderes, .online)
        let bestand = Bestand(videos: [video, anderes], plaene: [], drehs: [], blaetter: [blatt], laeufe: [lauf])
        #expect(bestand[video.id]?.bildStand == .fertig)
        #expect(bestand[anderes.id]?.bildStand == .online)
    }

    // MARK: (f) Verworfen

    @Test("(f) Sind alle Takes eines Teils verworfen, ist das Video wieder Geplant")
    func verworfen() {
        let video = H.video("Verworfen")
        let hook = H.sprechen("Hook")
        let plan = H.plan(video, [hook])
        let dreh = H.dreh(video, aufnahmen: [(hook, .gut)])

        let gedreht = Bestand(videos: [video], plaene: [plan], drehs: [dreh])[video.id]
        #expect(gedreht?.stand == .gedreht)
        #expect(gedreht?.bildStand == .imSchnitt)

        let verworfen = H.verwerfen(hook, in: dreh)
        let danach = Bestand(videos: [video], plaene: [plan], drehs: [verworfen])[video.id]
        #expect(danach?.stand == .geplant)
        #expect(danach?.bildStand == .geplant)
        #expect(danach?.teileMitBrauchbaremTake == Set<Kennung>())
    }

    @Test("Wird ein Teil verworfen, ein anderer bleibt gut, ist das Video teils gedreht")
    func einTeilVerworfen() {
        let video = H.video("Halb verworfen")
        let hook = H.sprechen("Hook")
        let mitte = H.sprechen("Mitte")
        let plan = H.plan(video, [hook, mitte])
        let dreh = H.dreh(video, aufnahmen: [(hook, .gut), (mitte, .gut)])
        let verworfen = H.verwerfen(mitte, in: dreh)
        let eintrag = Bestand(videos: [video], plaene: [plan], drehs: [verworfen])[video.id]
        #expect(eintrag?.stand == .teilsGedreht)
        #expect(eintrag?.teileMitBrauchbaremTake == Set([hook.id]))
    }

    // MARK: ein Konto mit allen fünf Ständen

    @Test("Ein Konto aus Dokumenten zeigt alle fünf Stände am Bild; der Papierkorb zählt nicht")
    func kontoMitAllenStaenden() {
        let geplant = H.video("Geplant")
        let imSchnitt = H.video("Im Schnitt")
        let fertig = H.video("Fertig", art: .short)
        let wartet = H.video("Wartet", art: .short)
        var online = H.video("Online", art: .short)
        online.posts = [Post(plattform: .youtube, zeit: Zeitpunkt(millisekunden: 1_800_000_200_000))]
        var korb = H.video("Im Papierkorb")
        korb.geloeschtAm = Zeitpunkt(millisekunden: 7)

        let hook = H.sprechen("Hook")
        let eins = H.sprechen("Eins")
        let zwei = H.sprechen("Zwei")
        let plaene = [H.plan(geplant, [hook]), H.plan(imSchnitt, [eins, zwei])]
        // Von „Im Schnitt“ ist ein Teil gedreht: Es muss nichts übergeben sein.
        let drehs = [H.dreh(imSchnitt, aufnahmen: [(eins, .gut)])]
        let blaetter = [H.blatt(fertig, mitDatei: true), H.blatt(wartet, mitDatei: true)]
        let laeufe = [H.lauf(wartet, .bereit)]

        let bestand = Bestand(
            videos: [geplant, imSchnitt, fertig, wartet, online, korb],
            plaene: plaene, drehs: drehs, blaetter: blaetter, laeufe: laeufe)

        #expect(bestand.videos.count == 5)
        #expect(bestand[korb.id] == nil)
        #expect(bestand[geplant.id]?.bildStand == .geplant)
        #expect(bestand[imSchnitt.id]?.bildStand == .imSchnitt)
        #expect(bestand[fertig.id]?.bildStand == .fertig)
        #expect(bestand[wartet.id]?.bildStand == .wartet)
        #expect(bestand[online.id]?.bildStand == .online)
        let gesehen = Set(bestand.videos.map(\.bildStand))
        #expect(gesehen == Set(BildStand.allCases))
        // Die Reihenfolge der Eingabe bleibt.
        #expect(bestand.videos.map(\.video.titel) == ["Geplant", "Im Schnitt", "Fertig", "Wartet", "Online"])
    }

    @Test("Die Übergabe allein macht ein Video auch ohne Takes zu Im Schnitt")
    func uebergabeAllein() {
        var video = H.video("Übergeben")
        video.zumSchnittUebergebenAm = Zeitpunkt(millisekunden: 1_800_000_300_000)
        let eintrag = Bestand(videos: [video], plaene: [], drehs: [])[video.id]
        #expect(eintrag?.stand == .imSchnitt)
        #expect(eintrag?.bildStand == .imSchnitt)
    }

    @Test("Ein Plan im Papierkorb zählt nicht")
    func planImPapierkorb() {
        let video = H.video("Plan im Korb")
        let hook = H.sprechen("Hook")
        var plan = H.plan(video, [hook])
        plan.geloeschtAm = Zeitpunkt(millisekunden: 9)
        let dreh = H.dreh(video, aufnahmen: [(hook, .gut)])
        let eintrag = Bestand(videos: [video], plaene: [plan], drehs: [dreh])[video.id]
        #expect(eintrag?.stand == .idee)
        #expect(eintrag?.bildStand == .geplant)
    }
}
