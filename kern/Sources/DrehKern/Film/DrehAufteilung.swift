import Foundation

// Auftrag DR: wo auf der Dreh-Seite was steht (`plan/soll_dreh/DREH_SOLL.md`, Bilder soll_1, 2, 3 und 5). Jeder Platz wird hier
// gerechnet und nirgends sonst; die Ansicht zeichnet genau in diese Rechtecke und nimmt genau diese Schriftgrößen. Darum gilt der Test
// „nichts überlappt“ (`DrehAufteilungTests`) auch für das, was man sieht.
//
// Von oben: das Bild (immer so breit wie die Seite, im Soll genau im Seitenverhältnis des Videos), ein Griff, die Karte mit Timeline,
// zweitem Griff, Info-Zone und Text, ganz unten die Leiste. Wird es eng (große Schrift, kleines iPhone, hoch gefilmt), weicht immer in dieser Reihenfolge etwas:
// hoch gefilmtes Bild auf die Höhe eines quer gefilmten → die Zeile „Neu“ → die Timeline bis zu ihrer Mindesthöhe → die Schrift der
// Info-Zone bis zur normalen Größe → die Kapitel-Zeile → das Bild bis zu seiner Mindesthöhe → die Schrift des Texts bis zur normalen
// Größe. Zwei Zeilen Text bleiben.
//
// Auftrag DN: Ein niedriges Bild wird nie schmaler, sonst ragten seine Knöpfe hinaus (die untere Reihe braucht 346 Punkte). Es wird oben
// und unten beschnitten: `bild` ist die Box, die man sieht, `bildInhalt` das ganze Bild dahinter.

extension BildRechteck {
    public var rechts: Double { x + breite }
    public var unten: Double { y + hoehe }
    public var mitteX: Double { x + breite / 2 }
    public var mitteY: Double { y + hoehe / 2 }

    /// Liegen zwei Rechtecke übereinander? Sich berühren zählt nicht.
    public func ueberschneidet(_ anderes: BildRechteck) -> Bool {
        x < anderes.rechts - 0.01 && anderes.x < rechts - 0.01 && y < anderes.unten - 0.01 && anderes.y < unten - 0.01
    }

    /// Liegt das andere ganz darin?
    public func umfasst(_ anderes: BildRechteck) -> Bool {
        anderes.x >= x - 0.01 && anderes.rechts <= rechts + 0.01 && anderes.y >= y - 0.01 && anderes.unten <= unten + 0.01
    }
}

/// Was die beiden Griffe eingestellt haben (gemerkt über Neustarts, `FilmMerker`).
public struct DrehGriffe: Hashable, Sendable, Codable {
    /// Wie groß das Bild ist: 1 = so groß es geht, 0 = am kleinsten.
    public var bild: Double
    /// Die Höhe der Timeline in Punkten; nil = wie im Soll.
    public var timeline: Double?
    /// Die Höhe des Bildstreifens im Schnitt; nil = wie im Soll.
    public var schnitt: Double?

    public init(bild: Double = 1, timeline: Double? = nil, schnitt: Double? = nil) {
        self.bild = bild.isFinite ? min(max(bild, 0), 1) : 1
        self.timeline = timeline.flatMap { $0.isFinite ? $0 : nil }
        self.schnitt = schnitt.flatMap { $0.isFinite ? $0 : nil }
    }
}

/// Die beiden Griffe der Seite.
public enum DrehGriff: Int, Hashable, Sendable, CaseIterable {
    /// Unter dem Bild.
    case bild
    /// Unter der Timeline.
    case timeline
}

/// Was die Aufteilung wissen muss.
public struct DrehAufteilungEingabe: Hashable, Sendable {
    /// Der ganze Bildschirm und was oben und unten frei bleibt (Kamera-Insel, Strich unten).
    public var breite: Double
    public var hoehe: Double
    public var obenFrei: Double
    public var untenFrei: Double
    /// Die Schriftgröße aus den Einstellungen des iPhones: 1 = normal (`DrehAufteilung.schriftFaktor`).
    public var schrift: Double
    /// Breite durch Höhe des Videos.
    public var verhaeltnis: Double
    public var griffe: DrehGriffe
    public var mitPlan: Bool
    public var laeuft: Bool
    /// An dieser Stelle ist etwas neu (die Zeile „Neu“).
    public var hatNeu: Bool
    /// Statt des Texts stehen die Takes da.
    public var takesOffen: Bool
    /// Wie viele Kameras zur Wahl stehen (0 und 1: keine Wahl).
    public var kameras: Int
    /// So hoch steht die Tastatur; 0 = keine.
    public var tastatur: Double

    public init(breite: Double, hoehe: Double, obenFrei: Double, untenFrei: Double, schrift: Double = 1, verhaeltnis: Double = 16.0 / 9.0,
                griffe: DrehGriffe = DrehGriffe(), mitPlan: Bool = true, laeuft: Bool = false, hatNeu: Bool = false,
                takesOffen: Bool = false, kameras: Int = 1, tastatur: Double = 0) {
        self.breite = breite
        self.hoehe = hoehe
        self.obenFrei = obenFrei
        self.untenFrei = untenFrei
        self.schrift = schrift
        self.verhaeltnis = verhaeltnis
        self.griffe = griffe
        self.mitPlan = mitPlan
        self.laeuft = laeuft
        self.hatNeu = hatNeu
        self.takesOffen = takesOffen
        self.kameras = kameras
        self.tastatur = tastatur
    }
}

/// Die Plätze auf dem Bild. Jeder ist eine Tippfläche (mindestens 44 × 44); was man sieht, sitzt mittig darin und ist oft kleiner.
/// Zurück, Fähnchen, Schalter und die rote Zeit zeichnet die Dreh-Seite, Bildhilfen, Wenden, Zoom und Werte `BildBedienung`.
public struct DrehBildPlaetze: Hashable, Sendable {
    /// Oben links: Zurück, während der Aufnahme das Fähnchen.
    public var zurueck: BildRechteck
    /// Oben in der Mitte: Dreh | Schnitt.
    public var schalter: BildRechteck
    /// An derselben Stelle: die laufende Zeit.
    public var zeit: BildRechteck
    /// Oben rechts untereinander: Gitter, Waage, Zebra, Schärfe (auf niedrigen Bildern zwei Spalten).
    public var hilfen: [BildRechteck]
    /// Oben rechts im Schnitt: „Film sichern“, spiegelgleich zu Zurück. Dort stehen im Dreh die Bildhilfen, darum nicht in `alle`.
    public var sichern: BildRechteck
    /// Unten links: vorn oder hinten.
    public var wenden: BildRechteck
    /// Mehr als eine Kamera: ihre Buchstaben, statt Wenden; nil bei einer.
    public var kameras: BildRechteck?
    public var zoom: BildRechteck
    public var werte: BildRechteck
    /// Unter Zurück: Warnungen (Akku, Speicher, Wärme).
    public var warnungen: BildRechteck

    /// Alles, was man antippen kann oder lesen muss und gleichzeitig da ist.
    public var alle: [BildRechteck] {
        [zurueck, schalter, zoom, werte, warnungen] + hilfen + [kameras ?? wenden]
    }
}

/// Alle Plätze der Dreh-Seite in Punkten des ganzen Bildschirms.
public struct DrehAufteilung: Hashable, Sendable {
    /// Die Bild-Box: immer die volle Breite. Darin stehen die Knöpfe.
    public var bild: BildRechteck
    /// Das ganze Bild im Seitenverhältnis des Videos, mittig hinter der Box. Es füllt sie ganz; was übersteht, wird abgeschnitten.
    public var bildInhalt: BildRechteck
    public var imBild: DrehBildPlaetze
    /// Die Karte unter dem Bild.
    public var karte: BildRechteck
    /// Die Timeline mit Zeit am Zeiger und Lineal; nil, solange die Tastatur offen ist. Ihre oberen 20 Punkte zeigen nur die Zeit; bis dort
    /// reicht die Tippfläche des Griffs darüber.
    public var timeline: BildRechteck?
    /// Die Striche der beiden Griffe (man fasst sie in `griffBildTipp`, `griffTimelineTipp` an).
    public var griffBild: BildRechteck
    public var griffBildTipp: BildRechteck
    public var griffTimeline: BildRechteck?
    /// nil während der Aufnahme (die Timeline ist dann flach) und mit Tastatur.
    public var griffTimelineTipp: BildRechteck?
    /// Klein: das Kapitel, ohne Plan die Zahl der Stücke; nil, wenn der Platz nicht reicht.
    public var kapitelZeile: BildRechteck?
    /// Groß: der Name der Stelle, immer eine Zeile.
    public var nameZeile: BildRechteck
    /// Abschnitte, Art, Dauer; nil ohne Plan.
    public var detailZeile: BildRechteck?
    /// „Neu“; nil, wenn nichts neu ist oder der Platz nicht reicht.
    public var neuZeile: BildRechteck?
    public var takeFeld: BildRechteck
    /// Die Linie unter der Info-Zone.
    public var trennung: BildRechteck
    /// Text, Stichworte oder Takes.
    public var text: BildRechteck
    public var leiste: BildRechteck
    /// Der große Knopf in der Mitte der Leiste.
    public var aufnahme: BildRechteck
    public var leisteLinks: BildRechteck
    public var leisteRechts: BildRechteck

    /// Schrift der Info-Zone (Name, Kapitel, Abschnitte) mal so viel.
    public var infoFaktor: Double
    /// Schrift und Größe des Take-Felds mal so viel.
    public var takeFaktor: Double
    /// Schrift des Texts mal so viel (dazu kommt, was zwei Finger eingestellt haben).
    public var textFaktor: Double
    /// Schrift in der Leiste mal so viel.
    public var leisteFaktor: Double
    /// So hoch ist eine Zeile in der Liste der Takes.
    public var takeZeile: Double
    /// Größer wird das Bild nicht.
    public var bildMax: Double
    public var bildMin: Double

    // MARK: Feste Maße (Soll-Bilder, 440 × 956)

    /// Rand der Seite, der Karte und des Bildes.
    static let rand = 8.0
    /// Das Bild beginnt so weit über dem sicheren Rand.
    static let bildUeberRand = 4.0
    /// Zwischen Bild und Karte; in der Mitte der Strich des Griffs.
    static let luecke = 18.0
    static let strichBreite = 32.0
    static let strichHoehe = 4.0
    static let karteInnen = 16.0
    static let timelineInnen = 12.0
    static let timelineOben = 2.0
    static let leisteBreite = 372.0
    static let leisteHoehe = 64.0
    static let leisteUnten = 16.0
    static let tipp = 44.0

    /// Die Höhe der Timeline im Soll: mit Plan, ohne Plan, während der Aufnahme (flach).
    public static let timelineMitPlan = 146.0
    public static let timelineOhnePlan = 116.0
    public static let timelineFlach = 73.0
    /// Kleiner macht sie weder der Griff noch große Schrift.
    static let timelineMinMitPlan = 110.0
    static let timelineMinOhnePlan = 96.0
    static let timelineMax = 300.0

    /// Die Schrift der Info-Zone wächst höchstens so weit mit (der Name bleibt eine Zeile).
    static let infoHoechstens = 1.6
    static let takeHoechstens = 1.25
    static let textHoechstens = 1.9
    static let leisteHoechstens = 1.2

    /// Die Textgrößen des Soll in Punkten (bei Faktor 1) und die Höhe einer Zeile.
    public static let textRuhig = 17.0
    public static let textJetzt = 25.0
    public static let textAufnahme = 33.0
    public static let textStichwort = 22.0
    /// Höhe einer Zeile durch ihre Schriftgröße.
    static let zeileJeGroesse = 1.32

    /// Die Schriftgröße der Einstellungen als Faktor: Apples Größen für normalen Text (17 = normal), kleinste bis größte.
    public static func schriftFaktor(stufe: Int) -> Double {
        let groessen = [14.0, 15, 16, 17, 19, 21, 23, 28, 33, 40, 47, 53]
        return groessen[min(max(stufe, 0), groessen.count - 1)] / 17
    }
    /// Die Stufe der normalen Schrift.
    public static let normaleSchriftStufe = 3
    public static let groessteSchriftStufe = 11

    // MARK: Rechnen

    /// Was bei Enge nachgibt. Es hängt nicht davon ab, ob gerade aufgenommen wird, was am Zeiger neu ist oder ob die Takes offen sind:
    /// So steht das Bild beim Drehen, Stoppen und Schieben still.
    private struct Wahl {
        var bild: Double
        var timeline: Double
        var infoFaktor: Double
        var kapitel: Bool
        var neu: Bool
        var textFaktor: Double

        /// Zwei Zeilen Text: eine groß, eine ruhig, dazu der Abstand zur Linie.
        var textMin: Double { karteInnen + zweiZeilen * textFaktor }
    }

    private static let zweiZeilen = (textAufnahme + textRuhig) * zeileJeGroesse

    public static func rechnen(_ e: DrehAufteilungEingabe) -> DrehAufteilung { rechnen(e, bildHoechstens: .infinity) }

    /// `bildHoechstens`: Der Schnitt braucht auf einem kleinen iPhone mehr Platz unter dem Bild (`SchnittAufteilung`); im Dreh ohne Wirkung.
    static func rechnen(_ e: DrehAufteilungEingabe, bildHoechstens: Double) -> DrehAufteilung {
        let schrift = e.schrift.isFinite && e.schrift > 0 ? e.schrift : 1
        let verhaeltnis = e.verhaeltnis.isFinite && e.verhaeltnis > 0.1 ? e.verhaeltnis : 16.0 / 9.0
        let innenBreite = max(0, e.breite - 2 * rand)
        let oben = max(e.obenFrei - bildUeberRand, rand)
        let leisteBreite = min(Self.leisteBreite, e.breite - 2 * karteInnen)
        let leiste = BildRechteck(x: (e.breite - leisteBreite) / 2, y: e.hoehe - e.untenFrei - leisteUnten - leisteHoehe,
                                  breite: leisteBreite, hoehe: leisteHoehe)
        let karteUnten = leiste.y - karteInnen
        let bildMin = mindestBild(breite: innenBreite, kameras: e.kameras)

        let timelineMin = e.mitPlan ? timelineMinMitPlan : timelineMinOhnePlan
        let timelineSoll = e.mitPlan ? timelineMitPlan : timelineOhnePlan
        var wahl = Wahl(bild: innenBreite / verhaeltnis, timeline: min(max(e.griffe.timeline ?? timelineSoll, timelineMin), timelineMax),
                        infoFaktor: min(schrift, infoHoechstens), kapitel: true, neu: e.mitPlan, textFaktor: min(schrift, textHoechstens))
        func fehlt() -> Double {
            let info = infoHoehe(faktor: wahl.infoFaktor, kapitel: wahl.kapitel, neu: wahl.neu, mitPlan: e.mitPlan)
            let belegt = oben + wahl.bild + luecke + timelineOben + wahl.timeline + 2 * griffAbstand + info
            return wahl.textMin - (karteUnten - belegt)
        }
        // Hoch gefilmt: das Bild höchstens so hoch, dass alles andere ganz Platz hat, aber nie niedriger als ein quer gefilmtes.
        let querHoehe = innenBreite * 9 / 16
        if wahl.bild > querHoehe, fehlt() > 0 { wahl.bild = max(querHoehe, wahl.bild - fehlt()) }
        let bildMax = max(bildMin, wahl.bild)
        wahl.bild = bildMin + (bildMax - bildMin) * DrehGriffe(bild: e.griffe.bild).bild
        if fehlt() > 0 { wahl.neu = false }
        if fehlt() > 0 { wahl.timeline = max(timelineMin, wahl.timeline - fehlt()) }
        while fehlt() > 0, wahl.infoFaktor > 1 { wahl.infoFaktor = max(1, wahl.infoFaktor - 0.05) }
        if fehlt() > 0 { wahl.kapitel = false }
        if fehlt() > 0 { wahl.bild = max(bildMin, wahl.bild - fehlt()) }
        if fehlt() > 0, wahl.textFaktor > 1 { wahl.textFaktor = max(1, wahl.textFaktor - fehlt() / zweiZeilen) }
        wahl.bild = min(wahl.bild, bildHoechstens)

        return bauen(e, wahl: wahl, verhaeltnis: verhaeltnis, oben: oben, leiste: leiste, karteUnten: karteUnten,
                     leisteFaktor: min(schrift, leisteHoechstens), bildMin: bildMin, bildMax: bildMax)
    }

    /// Vom Ende der Timeline zum Strich des Griffs und von dort zur Info-Zone.
    private static let griffAbstand = 10.0

    /// Die Zeilen der Info-Zone (bei Faktor 1): Kapitel, Name, Abschnitte, „Neu“, je Beginn und Höhe.
    private static let kapitelHoehe = 29.0
    private static let nameHoehe = 34.0
    private static let detailOben = 41.0
    private static let detailHoehe = 28.0
    private static let neuOben = 78.0
    private static let neuHoehe = 24.0
    private static let infoLuft = 5.0
    private static let takeBreite = 88.0
    private static let takeHoehe = 78.0

    /// Wo das Take-Feld in der Info-Zone beginnt.
    private static func takeOben(kapitel: Bool, mitPlan: Bool) -> Double { kapitel && mitPlan ? 12 : 4 }

    private static func infoHoehe(faktor f: Double, kapitel: Bool, neu: Bool, mitPlan: Bool) -> Double {
        let vorName = kapitel ? kapitelHoehe : 0
        let zeilen: Double
        if !mitPlan {
            zeilen = vorName + nameHoehe
        } else if neu {
            zeilen = vorName + neuOben + neuHoehe
        } else {
            zeilen = vorName + detailOben + detailHoehe
        }
        let feld = takeOben(kapitel: kapitel, mitPlan: mitPlan) + takeHoehe * min(f, takeHoechstens) + (mitPlan ? 11 : 13)
        return max(zeilen * f, feld) + infoLuft
    }

    /// Niedriger wird das Bild nicht: Bildhilfen in zwei Spalten, darunter Zoom und Werte, bei vielen Kameras deren Buchstaben dazwischen.
    static func mindestBild(breite: Double, kameras: Int) -> Double {
        let zeilen = buchstabenEigeneZeile(breite: breite, kameras: kameras) ? 3.0 : 2.0
        return bildInnen + zeilen * tipp + tipp + 2 * 8 + (zeilen > 2 ? 8 : 0)
    }

    /// Eine Tippfläche (44) beginnt so weit im Bild; der Kreis (36) steht dann 12 vom Rand.
    private static let bildInnen = 8.0
    private static let schalterBreite = 156.0
    private static let zeitBreite = 100.0
    private static let zoomBreite = 156.0
    private static let werteBreite = 122.0
    private static let buchstabeBreite = 42.0

    private static func buchstabenBreite(_ kameras: Int) -> Double { Double(kameras) * buchstabeBreite + 4 }

    private static func zoomLinks(breite: Double) -> Double {
        min((breite - zoomBreite) / 2, breite - bildInnen - werteBreite - 8 - zoomBreite)
    }

    /// Passen die Buchstaben der Kameras nicht neben den Zoom, stehen sie eine Zeile darüber.
    private static func buchstabenEigeneZeile(breite: Double, kameras: Int) -> Bool {
        kameras > 1 && bildInnen + buchstabenBreite(kameras) > zoomLinks(breite: breite) - 4
    }

    private static func imBild(_ b: BildRechteck, kameras: Int) -> DrehBildPlaetze {
        let oben = b.y + bildInnen
        let untenZeile = b.unten - 10 - tipp
        let rechtsAussen = b.rechts - bildInnen
        // Vier untereinander, wenn sie über der unteren Zeile Platz haben, sonst zwei Spalten.
        let eineSpalte = oben + 4 * tipp <= untenZeile
        let hilfen = (0..<4).map { nummer -> BildRechteck in
            let spalte = eineSpalte ? 0 : 1 - nummer % 2
            let zeile = eineSpalte ? nummer : nummer / 2
            return BildRechteck(x: rechtsAussen - tipp * Double(spalte + 1), y: oben + tipp * Double(zeile), breite: tipp, hoehe: tipp)
        }
        let hilfenLinks = hilfen.map { $0.x }.min() ?? rechtsAussen
        let eigeneZeile = buchstabenEigeneZeile(breite: b.breite, kameras: kameras)
        var wahl: BildRechteck?
        if kameras > 1 {
            wahl = BildRechteck(x: b.x + bildInnen, y: eigeneZeile ? untenZeile - 4 - tipp : untenZeile,
                                breite: buchstabenBreite(kameras), hoehe: tipp)
        }
        let warnungOben = oben + tipp + 4
        let warnungUnten = eigeneZeile ? untenZeile - 4 - tipp : untenZeile
        return DrehBildPlaetze(
            zurueck: BildRechteck(x: b.x + bildInnen, y: oben, breite: tipp, hoehe: tipp),
            schalter: BildRechteck(x: b.mitteX - schalterBreite / 2, y: oben, breite: schalterBreite, hoehe: tipp),
            zeit: BildRechteck(x: b.mitteX - zeitBreite / 2, y: oben, breite: zeitBreite, hoehe: tipp),
            hilfen: hilfen,
            sichern: BildRechteck(x: rechtsAussen - tipp, y: oben, breite: tipp, hoehe: tipp),
            wenden: BildRechteck(x: b.x + bildInnen, y: untenZeile, breite: tipp, hoehe: tipp),
            kameras: wahl,
            zoom: BildRechteck(x: b.x + zoomLinks(breite: b.breite), y: untenZeile, breite: zoomBreite, hoehe: tipp),
            werte: BildRechteck(x: rechtsAussen - werteBreite, y: untenZeile, breite: werteBreite, hoehe: tipp),
            warnungen: BildRechteck(x: b.x + bildInnen, y: warnungOben, breite: max(0, hilfenLinks - 8 - b.x - bildInnen),
                                    hoehe: max(0, warnungUnten - 4 - warnungOben)))
    }

    private static func bauen(_ e: DrehAufteilungEingabe, wahl: Wahl, verhaeltnis: Double, oben: Double, leiste: BildRechteck,
                              karteUnten: Double, leisteFaktor: Double, bildMin: Double, bildMax: Double) -> DrehAufteilung {
        let tastatur = max(0, e.tastatur)
        let schreibt = tastatur > 0
        let neu = wahl.neu && e.hatNeu && !e.laeuft && !e.takesOffen && !schreibt
        let f = wahl.infoFaktor
        let info = infoHoehe(faktor: f, kapitel: wahl.kapitel, neu: neu, mitPlan: e.mitPlan)
        // Beim Schreiben endet die Karte über der Tastatur; reicht es nicht für zwei Zeilen, wird das Bild kleiner.
        let unten = schreibt ? min(karteUnten, e.hoehe - tastatur - rand) : karteUnten
        var bildHoehe = wahl.bild
        if schreibt {
            let frei = unten - (oben + bildHoehe + luecke + griffAbstand + info)
            if frei < wahl.textMin { bildHoehe = max(bildMin, bildHoehe - (wahl.textMin - frei)) }
        }
        let bild = BildRechteck(x: rand, y: oben, breite: max(0, e.breite - 2 * rand), hoehe: bildHoehe)
        // Höher als das Bild ist die Box nur mit vielen Kameras auf einem kleinen iPhone; dann steht links und rechts etwas über.
        let inhaltBreite = max(bild.breite, bildHoehe * verhaeltnis)
        let inhaltHoehe = inhaltBreite / verhaeltnis
        let bildInhalt = BildRechteck(x: bild.mitteX - inhaltBreite / 2, y: bild.mitteY - inhaltHoehe / 2, breite: inhaltBreite,
                                      hoehe: inhaltHoehe)
        let karteOben = bild.unten + luecke
        let karte = BildRechteck(x: rand, y: karteOben, breite: bild.breite, hoehe: max(0, unten - karteOben))
        let mitte = e.breite / 2
        func strich(_ y: Double) -> BildRechteck {
            BildRechteck(x: mitte - strichBreite / 2, y: y, breite: strichBreite, hoehe: strichHoehe)
        }

        var timeline: BildRechteck?
        var griffTimeline: BildRechteck?
        var infoOben = karteOben + griffAbstand
        if !schreibt {
            let platz = BildRechteck(x: rand + timelineInnen, y: karteOben + timelineOben, breite: max(0, karte.breite - 2 * timelineInnen),
                                     hoehe: e.laeuft ? timelineFlach : wahl.timeline)
            timeline = platz
            let griff = strich(platz.unten + (e.laeuft ? 6 : griffAbstand))
            griffTimeline = griff
            infoOben = griff.y + griffAbstand
        }

        let links = karte.x + karteInnen
        let takeFaktor = min(f, takeHoechstens)
        let feld = BildRechteck(x: karte.rechts - timelineInnen - takeBreite * takeFaktor,
                                y: infoOben + takeOben(kapitel: wahl.kapitel, mitPlan: e.mitPlan),
                                breite: takeBreite * takeFaktor, hoehe: takeHoehe * takeFaktor)
        var griffTipp: BildRechteck?
        if !e.laeuft, let timeline {
            // Auf dem kleinen iPhone reicht ein großes Take-Feld fast bis zur Mitte: Die Tippfläche des Griffs endet davor.
            let breite = min(griffTippBreite, 2 * (feld.x - mitte))
            griffTipp = BildRechteck(x: mitte - breite / 2, y: timeline.unten, breite: breite, hoehe: tipp)
        }
        let zeileBreite = max(0, feld.x - 12 - links)
        func zeile(_ von: Double, _ hoehe: Double, breite: Double) -> BildRechteck {
            BildRechteck(x: links, y: infoOben + von * f, breite: breite, hoehe: hoehe * f)
        }
        let vorName = wahl.kapitel ? kapitelHoehe : 0
        let trennung = BildRechteck(x: links, y: infoOben + info, breite: karte.breite - 2 * karteInnen, hoehe: 2)
        let text = BildRechteck(x: links, y: trennung.unten, breite: trennung.breite, hoehe: max(0, unten - trennung.unten))
        let knopf = leiste.hoehe
        let seitenBreite = 80.0
        return DrehAufteilung(
            bild: bild, bildInhalt: bildInhalt, imBild: imBild(bild, kameras: e.kameras), karte: karte, timeline: timeline,
            griffBild: strich(bild.unten + luecke / 2),
            griffBildTipp: BildRechteck(x: mitte - griffTippBreite / 2, y: bild.unten - 10, breite: griffTippBreite, hoehe: tipp),
            griffTimeline: griffTimeline, griffTimelineTipp: griffTipp,
            kapitelZeile: wahl.kapitel ? zeile(0, 24, breite: zeileBreite) : nil,
            nameZeile: zeile(vorName, nameHoehe, breite: zeileBreite),
            detailZeile: e.mitPlan ? zeile(vorName + detailOben, detailHoehe, breite: zeileBreite) : nil,
            neuZeile: neu ? zeile(vorName + neuOben, neuHoehe, breite: trennung.breite) : nil,
            takeFeld: feld, trennung: trennung, text: text, leiste: leiste,
            aufnahme: BildRechteck(x: leiste.mitteX - knopf / 2, y: leiste.y, breite: knopf, hoehe: knopf),
            leisteLinks: BildRechteck(x: leiste.x + 12, y: leiste.y + 4, breite: seitenBreite, hoehe: leiste.hoehe - 8),
            leisteRechts: BildRechteck(x: leiste.rechts - 12 - seitenBreite, y: leiste.y + 4, breite: seitenBreite, hoehe: leiste.hoehe - 8),
            infoFaktor: f, takeFaktor: takeFaktor, textFaktor: wahl.textFaktor, leisteFaktor: leisteFaktor, takeZeile: 72 * f,
            bildMax: bildMax, bildMin: bildMin)
    }

    private static let griffTippBreite = 120.0

    // MARK: Griffe

    /// Ein Griff ist um `um` Punkte gezogen (positiv = nach unten), gerechnet ab der Aufteilung beim Anfassen. Zieht man zurück, steht
    /// alles wieder wie vorher.
    public func gezogen(_ griff: DrehGriff, um: Double, griffe: DrehGriffe) -> DrehGriffe {
        guard um.isFinite else { return griffe }
        var neu = griffe
        switch griff {
        case .bild:
            guard bildMax > bildMin else { return griffe }
            neu.bild = (min(max(bild.hoehe + um, bildMin), bildMax) - bildMin) / (bildMax - bildMin)
        case .timeline:
            guard let timeline else { return griffe }
            neu.timeline = min(max(timeline.hoehe + um, Self.timelineMinOhnePlan), Self.timelineMax)
        }
        return DrehGriffe(bild: neu.bild, timeline: neu.timeline, schnitt: neu.schnitt)
    }
}
