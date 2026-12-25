import Foundation
import Testing
@testable import DrehKern

/// Auftrag D4: die Seite eines Videos (Verlauf des Stands, der eine Knopf, Zahlen je Post) und die letzten Videos.
/// Jeder Test geht über `Bestand`; erwartet wird, was aus den Eingaben des Tests folgt oder was der Kern selbst liefert.
@Suite("Design Runde 5: Verlauf des Stands, Handlung, Zahlen je Post, letzte Videos")
struct DesignRunde5Tests {
    typealias H = BestandHilfen
    static let jetzt = Zeitpunkt(millisekunden: 1_800_000_000_000)

    static func bestand(
        _ video: Video, plan: Plan? = nil, drehs: [DrehMitEreignissen] = [], blaetter: [PostBlatt] = [], laeufe: [PostLauf] = []
    ) -> VideoBestand? {
        Bestand(videos: [video], plaene: plan.map { [$0] } ?? [], drehs: drehs, blaetter: blaetter, laeufe: laeufe)[video.id]
    }

    static func schritte(_ eintrag: VideoBestand, plan: Plan? = nil, drehs: [DrehMitEreignissen] = []) -> [VerlaufSchritt] {
        VideoVerlauf.schritte(bestand: eintrag, plan: plan, drehs: drehs.map(\.dreh), jetzt: jetzt)
    }

    // MARK: Verlauf

    @Test("Es gibt immer fünf Schritte in fester Reihenfolge, höchstens einer ist dran")
    func fuenfSchritte() throws {
        let video = H.video("Neu")
        let eintrag = try #require(Self.bestand(video))
        let liste = Self.schritte(eintrag)
        #expect(liste.map(\.stufe) == VerlaufStufe.allCases)
        #expect(liste.filter(\.istDran).count == 1)
    }

    @Test("Ein Video ohne Plan: nichts erreicht, Geplant ist dran, ohne Zeiten; der Knopf heißt Planen (Auftrag WG)")
    func nurEineIdee() throws {
        let video = H.video("Idee")
        let eintrag = try #require(Self.bestand(video))
        let liste = Self.schritte(eintrag)
        #expect(liste.allSatisfy { !$0.erreicht })
        #expect(liste.first?.istDran == true)
        #expect(liste.allSatisfy { $0.zeit == nil && $0.zeitText == nil })
        #expect(VideoVerlauf.handlung(bestand: eintrag) == .planen)
    }

    @Test("Drei Teile, einer gedreht: Geplant erreicht mit Tag, Gedreht ist dran mit „x von y Teilen“")
    func einTeilGedreht() throws {
        let video = H.video("Drei Teile")
        let hook = H.sprechen("Hook")
        let teile = [hook, H.sprechen("Mitte"), H.sprechen("Schluss")]
        let plan = H.plan(video, teile)
        let dreh = H.dreh(video, aufnahmen: [(hook, .gut)])
        let eintrag = try #require(Self.bestand(video, plan: plan, drehs: [dreh]))
        let liste = Self.schritte(eintrag, plan: plan, drehs: [dreh])
        let geplant = try #require(liste.first { $0.stufe == .geplant })
        let gedreht = try #require(liste.first { $0.stufe == .gedreht })
        #expect(geplant.erreicht)
        #expect(geplant.zeit == video.angelegtAm)
        #expect(geplant.zeitText == Zahlen.zeitText(video.angelegtAm, jetzt: Self.jetzt))
        #expect(!gedreht.erreicht)
        #expect(gedreht.istDran)
        #expect(gedreht.zeit == nil)
        let gedrehtAnzahl = eintrag.teileMitBrauchbaremTake.count
        let erwartetZusatz = "\(gedrehtAnzahl) von \(teile.count) Teilen"
        #expect(gedreht.zusatz == erwartetZusatz)
        #expect(VideoVerlauf.handlung(bestand: eintrag) == .drehen)
    }

    @Test("B-Roll zählt bei „x von y Teilen“ nicht mit")
    func bRollZaehltNicht() throws {
        let video = H.video("Mit B-Roll")
        let hook = H.sprechen("Hook")
        let plan = H.plan(video, [hook, H.sprechen("Mitte"), H.bRoll("Strand")])
        let dreh = H.dreh(video, aufnahmen: [(hook, .gut)])
        let eintrag = try #require(Self.bestand(video, plan: plan, drehs: [dreh]))
        let gedreht = try #require(Self.schritte(eintrag, plan: plan, drehs: [dreh]).first { $0.stufe == .gedreht })
        let zuDrehen = plan.alleTeile.filter { $0.art != .bRoll }.count
        let erwartetZusatz = "1 von \(zuDrehen) Teilen"
        #expect(gedreht.zusatz == erwartetZusatz)
    }

    @Test("Alles gedreht: Gedreht erreicht mit dem Tag des Drehs, Im Schnitt ist dran, der Knopf heißt Schneiden")
    func alleGedreht() throws {
        let video = H.video("Alles")
        let hook = H.sprechen("Hook")
        let mitte = H.sprechen("Mitte")
        let plan = H.plan(video, [hook, mitte])
        let dreh = H.dreh(video, aufnahmen: [(hook, .gut), (mitte, .gut)])
        let eintrag = try #require(Self.bestand(video, plan: plan, drehs: [dreh]))
        let liste = Self.schritte(eintrag, plan: plan, drehs: [dreh])
        let gedreht = try #require(liste.first { $0.stufe == .gedreht })
        let schnitt = try #require(liste.first { $0.stufe == .imSchnitt })
        #expect(gedreht.erreicht)
        let drehZeit: Zeitpunkt = dreh.dreh.ende ?? dreh.dreh.start
        let erwartetZusatz = "\(plan.alleTeile.count) Teile"
        #expect(gedreht.zeit == drehZeit)
        #expect(gedreht.zusatz == erwartetZusatz)
        #expect(schnitt.istDran)
        #expect(VideoVerlauf.handlung(bestand: eintrag) == .schneiden)
    }

    @Test("Ein Dreh eines anderen Videos gibt dem Schritt „Gedreht“ keinen Tag")
    func fremderDreh() throws {
        let video = H.video("Eigenes")
        let fremd = H.video("Fremdes")
        let hook = H.sprechen("Hook")
        let plan = H.plan(video, [hook])
        let eigenerDreh = H.dreh(video, aufnahmen: [(hook, .gut)])
        let fremderDreh = H.dreh(fremd, aufnahmen: [(H.sprechen("Anderes"), .gut)])
        let eintrag = try #require(Self.bestand(video, plan: plan, drehs: [eigenerDreh]))
        let liste = VideoVerlauf.schritte(
            bestand: eintrag, plan: plan, drehs: [fremderDreh.dreh], jetzt: Self.jetzt)
        let gedreht = try #require(liste.first { $0.stufe == .gedreht })
        #expect(gedreht.erreicht)
        #expect(gedreht.zeit == nil)
    }

    @Test("Übergeben: Im Schnitt erreicht mit dem Tag der Übergabe; der Knopf heißt weiter Schneiden")
    func uebergeben() throws {
        var video = H.video("Übergeben")
        let tag = Zeitpunkt(millisekunden: 1_799_000_000_000)
        video.zumSchnittUebergebenAm = tag
        let eintrag = try #require(Self.bestand(video))
        let liste = Self.schritte(eintrag)
        let schnitt = try #require(liste.first { $0.stufe == .imSchnitt })
        #expect(schnitt.erreicht)
        #expect(schnitt.zeit == tag)
        #expect(schnitt.zeitText == Zahlen.zeitText(tag, jetzt: Self.jetzt))
        #expect(liste.first { $0.stufe == .fertig }?.istDran == true)
        #expect(VideoVerlauf.handlung(bestand: eintrag) == .schneiden)
    }

    @Test("Eine fertige Datei: Fertig erreicht, der Knopf heißt Ansehen, auch wenn ein Post wartet")
    func fertigUndWartet() throws {
        var video = H.video("Datei")
        video.zumSchnittUebergebenAm = Zeitpunkt(millisekunden: 1_799_000_000_000)
        let blatt = H.blatt(video, mitDatei: true)
        let fertig = try #require(Self.bestand(video, blaetter: [blatt]))
        #expect(fertig.bildStand == .fertig)
        #expect(Self.schritte(fertig).first { $0.stufe == .fertig }?.erreicht == true)
        #expect(VideoVerlauf.handlung(bestand: fertig) == .ansehen)

        let lauf = H.lauf(video, .wartetAufPC)
        let wartet = try #require(Self.bestand(video, blaetter: [blatt], laeufe: [lauf]))
        #expect(wartet.bildStand == .wartet)
        #expect(VideoVerlauf.handlung(bestand: wartet) == .ansehen)
    }

    @Test("Online: alle Schritte erreicht, keiner dran, der Tag ist der erste Post, der Knopf heißt Ansehen")
    func online() throws {
        let post = K.post(.youtube, "2026-12-01T10:00:00.000Z")
        let spaeter = K.post(.instagram, "2026-12-03T10:00:00.000Z")
        var video = H.video("Online")
        video.posts = [spaeter, post]
        let eintrag = try #require(Self.bestand(video))
        let liste = Self.schritte(eintrag)
        #expect(liste.allSatisfy { $0.erreicht })
        #expect(liste.allSatisfy { !$0.istDran })
        #expect(liste.last?.zeit == post.zeit)
        #expect(VideoVerlauf.handlung(bestand: eintrag) == .ansehen)
    }

    @Test("Ein Video, das aus einem anderen stammt und keine eigene Datei hat, hat keinen großen Knopf")
    func ausAnderemVideo() throws {
        let video = H.video("Short")
        let eintrag = try #require(Self.bestand(video))
        #expect(VideoVerlauf.handlung(bestand: eintrag, stammtAusAnderemVideo: true) == nil)
    }

    // MARK: Zahlen je Post

    @Test("Ein Post bekommt die Aufrufe des Videos; bei mehreren steht je Post „–“, früheste Zeit zuerst")
    func postZeilen() {
        let erster = K.post(.youtube, "2026-12-01T10:00:00.000Z")
        let zweiter = K.post(.instagram, "2026-12-03T10:00:00.000Z")
        let einzeln = K.video("Einzeln", posts: [erster])
        let mehrere = K.video("Mehrere", posts: [zweiter, erster])
        let aufrufe = 1234
        let eine = VideoVerlauf.postZeilen(video: einzeln, aufrufeGesamt: aufrufe, jetzt: Self.jetzt)
        #expect(eine.count == 1)
        #expect(eine.first?.aufrufeText == ZahlenText.kurz(aufrufe))
        #expect(eine.first?.kuerzel == erster.plattform.kuerzel)
        let zwei = VideoVerlauf.postZeilen(video: mehrere, aufrufeGesamt: aufrufe, jetzt: Self.jetzt)
        #expect(zwei.map(\.plattform) == [erster.plattform, zweiter.plattform])
        #expect(zwei.allSatisfy { $0.aufrufeText == ZahlenText.fehlt })
        let ohneZahl = VideoVerlauf.postZeilen(video: einzeln, aufrufeGesamt: nil, jetzt: Self.jetzt)
        #expect(ohneZahl.first?.aufrufeText == ZahlenText.fehlt)
        #expect(VideoVerlauf.postZeilen(video: K.video("Ohne"), aufrufeGesamt: aufrufe, jetzt: Self.jetzt).isEmpty)
    }

    // MARK: Letzte Videos

    @Test("Die letzten Videos: höchstens `anzahlLetzte`, das neueste zuerst, wie der Verlauf")
    func letzteVideos() {
        var videos: [Video] = []
        for stelle in 1...6 {
            videos.append(K.video("v\(stelle)", posts: [K.post(.youtube, "2026-12-0\(stelle)T10:00:00.000Z")]))
        }
        videos.append(K.video("offen", termin: "2026-12-12"))
        let letzte = VideoVerlauf.letzte(videos: videos)
        let erwartet = Verlauf.eintraege(videos: videos).prefix(VideoVerlauf.anzahlLetzte)
        #expect(letzte.count == VideoVerlauf.anzahlLetzte)
        #expect(letzte.map(\.video.id) == erwartet.map(\.video.id))
        #expect(letzte.first?.video.titel == "v6")
    }

    @Test("Die letzten Videos folgen dem Plattform-Filter, und ohne Videos ist die Liste leer")
    func letzteMitFilter() {
        let yt = K.video("yt", posts: [K.post(.youtube, "2026-12-01T10:00:00.000Z")])
        let ig = K.video("ig", art: .short, posts: [K.post(.instagram, "2026-12-02T10:00:00.000Z")])
        #expect(VideoVerlauf.letzte(videos: [yt, ig], plattform: .instagram).map(\.video.titel) == ["ig"])
        #expect(VideoVerlauf.letzte(videos: []).isEmpty)
    }

    @Test("Das beste Video: die meisten bekannten Aufrufe unter den Videos, die online sind")
    func bestesVideo() throws {
        let wenig = K.video("wenig", posts: [K.post(.youtube, "2026-12-01T10:00:00.000Z")])
        let viel = K.video("viel", posts: [K.post(.youtube, "2026-12-02T10:00:00.000Z")])
        let offen = K.video("offen", termin: "2026-12-12")
        let aufrufe: [Kennung: Int] = [wenig.id: 100, viel.id: 900, offen.id: 5000]
        let bestes = try #require(VideoVerlauf.bestes(videos: [wenig, viel, offen], aufrufe: aufrufe))
        #expect(bestes.video.id == viel.id)
        #expect(bestes.aufrufe == aufrufe[viel.id])
    }

    @Test("Das beste Video: ohne bekannte Aufrufe oder ohne Online-Video gibt es keins, bei Gleichstand gewinnt die kleinere Kennung")
    func bestesVideoGrenzen() throws {
        let eins = K.video("eins", posts: [K.post(.youtube, "2026-12-01T10:00:00.000Z")])
        let zwei = K.video("zwei", posts: [K.post(.youtube, "2026-12-02T10:00:00.000Z")])
        #expect(VideoVerlauf.bestes(videos: [eins, zwei], aufrufe: [:]) == nil)
        #expect(VideoVerlauf.bestes(videos: [], aufrufe: [:]) == nil)
        let gleich = try #require(VideoVerlauf.bestes(videos: [eins, zwei], aufrufe: [eins.id: 7, zwei.id: 7]))
        let kleinere = eins.id < zwei.id ? eins.id : zwei.id
        #expect(gleich.video.id == kleinere)
    }

    @Test("Die Angabe im Raster nennt Aufrufe und Tag aus dem Kern; ohne Aufrufe steht „–“")
    func kurzeZahlen() {
        let video = K.video("yt", posts: [K.post(.youtube, "2026-12-01T10:00:00.000Z")])
        let eintrag = VerlaufEintrag(video: video, zeit: video.ersterPost ?? Self.jetzt)
        let mit = VideoVerlauf.kurzeZahlen(eintrag: eintrag, aufrufe: 1234, jetzt: Self.jetzt)
        let tag = Zahlen.zeitText(eintrag.zeit, jetzt: Self.jetzt)
        #expect(mit.contains(ZahlenText.kurz(1234)))
        #expect(mit.contains(tag))
        let ohne = VideoVerlauf.kurzeZahlen(eintrag: eintrag, aufrufe: nil, jetzt: Self.jetzt)
        #expect(ohne.hasPrefix(ZahlenText.fehlt))
    }

    // MARK: Teile und Material

    @Test("Die Teile des Plans stehen in Reihenfolge; ein gedrehter Teil hat ein Zeichen, ein noch nicht gedrehter keins")
    func teileZeilen() throws {
        let video = H.video("Teile")
        let hook = H.sprechen("Hook")
        let mitte = H.sprechen("Mitte")
        let plan = H.plan(video, [hook, mitte])
        let dreh = H.dreh(video, aufnahmen: [(hook, .gut)])
        let zeilen = VideoVerlauf.teileZeilen(plan: plan, video: video, drehs: [dreh])
        #expect(zeilen.map(\.id) == plan.alleTeile.map(\.id))
        let ersterTeil = try #require(zeilen.first)
        let zweiterTeil = try #require(zeilen.last)
        #expect(ersterTeil.zeichen == TakeAbleitung.teile([dreh], teilIds: [hook.id]).first?.zeichen)
        #expect(ersterTeil.takes >= 1)
        #expect(zweiterTeil.zeichen == nil)
        #expect(zweiterTeil.takes == 0)
        #expect(VideoVerlauf.teileZeilen(plan: nil, video: video, drehs: [dreh]).isEmpty)
    }

    @Test("Das Material zählt nur Drehs dieses Videos; ohne Dreh gibt es keinen Text")
    func material() {
        let video = H.video("Material")
        let anderes = H.video("Anderes")
        let teil = H.sprechen("Hook")
        let dreh = H.dreh(video, aufnahmen: [(teil, .gut)])
        let fremd = H.dreh(anderes, aufnahmen: [(teil, .gut)])
        let eigenes = VideoVerlauf.material(video: video, drehs: [dreh, fremd])
        #expect(eigenes.drehs == 1)
        #expect(eigenes.takes == TakeAbleitung.takes([dreh]).count)
        #expect(eigenes.text != nil)
        let leer = VideoVerlauf.material(video: video, drehs: [fremd])
        #expect(leer.drehs == 0)
        #expect(leer.text == nil)
    }

    @Test("Verlauf-Zeiträume haben lange Texte für die Seite Verlauf")
    func verlaufZeitraumLangeTexte() {
        #expect(VerlaufZeitraum.tage7.langTitel == "7 Tage")
        #expect(VerlaufZeitraum.tage30.langTitel == "30 Tage")
        #expect(VerlaufZeitraum.jahr.langTitel == "1 Jahr")
        #expect(VerlaufZeitraum.alles.langTitel == "Alles")
        #expect(VerlaufZeitraum.tage30.ueberschrift == "Letzte 30 Tage")
        let ueberschriften: Set<String> = Set(VerlaufZeitraum.allCases.map { $0.ueberschrift })
        #expect(ueberschriften.count == VerlaufZeitraum.allCases.count, "Jeder Zeitraum hat eine eigene Überschrift")
    }
}
