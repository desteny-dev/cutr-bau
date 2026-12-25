import Foundation

// Auftrag TL (Soll-Bilder `soll_1` bereit, `soll_2` flach bei der Aufnahme, `soll_3` ohne Plan; Aussehen in `design/VORGABE.md`): wo auf der
// Timeline was liegt und was ein Finger trifft. Eine Einheit = ein Punkt, x ab dem linken Rand, y ab der Oberkante. Was zu sehen ist,
// sagt `TimelineAusschnitt`. Die App zeichnet genau diese Rechtecke und fragt für jeden Finger hier nach; sie rechnet nichts selbst.

/// Ein waagrechtes Band der Timeline.
public struct TimelineBand: Hashable, Sendable {
    public var y: Double
    public var hoehe: Double
    public var ende: Double { y + hoehe }

    public init(y: Double, hoehe: Double) {
        self.y = y
        self.hoehe = hoehe
    }
}

/// Wie die Timeline gerade aussieht.
public enum TimelineArt: String, Hashable, Sendable, CaseIterable {
    /// Lineal, drei Reihen in Farbe, rote Striche mit Griffen.
    case bereit
    /// Bei der Aufnahme: drei schmale Reihen, kein Lineal, keine Griffe.
    case flach
    /// Ohne Plan: eine Reihe Bilder und das nächste, noch leere Stück.
    case ohnePlan
}

/// Rechts auf einem Stück: fertig oder angefangen.
public enum TimelineZeichen: String, Hashable, Sendable {
    case haken
    case punkt
}

/// Ein Stück, wie es auf dem Bildschirm liegt.
public struct TimelineStueckLage: Hashable, Sendable {
    public var stueck: FilmReiheStueck
    public var zeile: Int
    /// Die farbige Fläche (kann links und rechts über den Rand hinausgehen).
    public var flaeche: BildRechteck
    /// Wo die Schrift beginnt und wie viel Platz sie hat; der Name bleibt am linken Rand stehen, solange das Stück zu sehen ist.
    public var schriftX: Double
    public var schriftPlatz: Double
    public var zeichen: TimelineZeichen?
}

/// Ein Strich des Lineals mit seiner Zeit.
public struct LinealStrich: Hashable, Sendable {
    public var ms: Int
    public var x: Double
}

/// Was ein Tipp trifft.
public enum TimelineTreffer: Hashable, Sendable {
    case stueck(Kennung)
    /// Das nächste, leere Stück (ohne Plan).
    case neu
    /// Das Lineal: diese Stelle im Film ansehen.
    case stelle(ms: Int)
    case leer
}

/// Was ein Finger anfasst, der nicht schiebt.
public enum TimelineGriff: Hashable, Sendable {
    case strich(SpannenStrich)
    case zeiger
}

public struct TimelineLage: Hashable, Sendable {
    public internal(set) var art: TimelineArt
    public internal(set) var breite: Double
    public internal(set) var hoehe: Double
    /// Die Zeit am Zeiger.
    public internal(set) var kapsel: TimelineBand
    /// Lineal; nil, wenn die Timeline flach ist.
    public internal(set) var lineal: TimelineBand?
    /// Die Reihen von oben (Kapitel, Szenen, Abschnitte; ohne Plan eine).
    public internal(set) var reihen: [TimelineBand]
    /// Der Strich des Zeigers.
    public internal(set) var zeiger: TimelineBand
    /// Die senkrechten roten Striche; ihr waagrechter Balken liegt an der Oberkante.
    public internal(set) var striche: TimelineBand
    /// Die roten Griffe unter den Reihen; nil bei der Aufnahme und ohne Plan.
    public internal(set) var griffe: TimelineBand?
    /// Die Schrift-Einstellung des iPhones: 1 = normal (`DrehAufteilung.schriftFaktor`).
    public let schrift: Double

    // MARK: Maße der Soll-Bilder

    /// So weit laufen die Ränder weich aus.
    public static let weich = 20.0
    /// Darunter ist die Timeline flach (die Aufnahme gibt ihr weniger Höhe).
    public static let flachUnter = 90.0
    /// Mindestmaß einer Tippfläche.
    public static let tippBreite = 44.0
    public static let kapselHoehe = 20.0
    /// Seitenrand der Zeit in ihrer Kapsel (beide Seiten zusammen).
    public static let kapselLuft = 14.0
    public static let zeigerBreite = 2.5
    public static let strichBreite = 3.0
    public static let griffBreite = 18.0
    public static let linealHoehe = 18.0
    public static let linealStrich = 12.0
    /// Abstand der Zeit vom Strich des Lineals.
    public static let linealSchriftLuft = 3.0
    /// Ein Stück ist links und rechts so viel schmaler als seine Zeit (zusammen die Lücke zum Nachbarn).
    public static let stueckLuft = 1.0
    /// Schmaler wird kein Stück gezeichnet.
    public static let stueckMindestens = 3.0
    public static let stueckRadius = 9.0
    /// Ab dieser Reihen-Höhe steht etwas auf den Stücken.
    public static let schriftAbHoehe = 15.0
    /// Schriftgrößen der Soll-Bilder: Namen, Zeit am Zeiger, Lineal, Nummer des nächsten Stücks.
    static let nameSchrift = 13.0
    static let kapselSchrift = 12.0
    static let linealSchrift = 11.0
    static let nummerSchrift = 20.0
    /// Kleiner wird keine Zeit und kein Name, nur weil die Schrift-Einstellung klein ist.
    static let kleinsteSchrift = 11.0
    /// So viel der Höhe, in der sie steht, darf eine Schrift einnehmen; darüber stieße sie oben und unten an.
    static let schriftAnteil = 0.66
    public static let schriftVorne = 8.0
    /// Ohne Plan: so groß wird ein kurzer Film höchstens gezeigt (Punkte je Sekunde), so breit ist das nächste leere Stück und so weit
    /// steht es hinter dem Zeiger.
    public static let losPunkteJeSekunde = 16.4
    public static let neuBreite = 92.0
    public static let neuAbstand = 3.0
    public static let kachelRadius = 10.0
    /// Ohne Plan: So breit muss ein Stück im Schnitt sein, damit beim Öffnen alle zu sehen sind (die Nummer hat gerade Platz).
    static let kachelMindestens = 32.0
    /// So weit vorn steht die Spanne, wenn die Timeline aufgeht (Anteil der Breite).
    static let spanneBei = 13.0 / 60
    /// Mitte bis Mitte von zwei Griffen mindestens.
    static let griffAbstand = 20.0
    /// Neben einem schmalen Stück trifft ein Finger es noch.
    static let trefferLuft = 12.0

    // MARK: Aufteilung

    /// Höhen der Reihen im Soll-Bild: bereit und flach.
    private static func soll(_ stelle: Int, von anzahl: Int, flach: Bool) -> Double {
        if flach { return 9 }
        return anzahl > 1 && stelle == 0 ? 24 : 28
    }

    /// `reihen`: wie viele Zeilen `FilmReihe` hat. Die festen Teile behalten ihr Maß, die Reihen teilen sich den Rest. Ist die
    /// Timeline niedriger als im Soll-Bild (kleines iPhone), geben zuerst die Abstände nach, damit die Namen lesbar bleiben.
    public init(breite: Double, hoehe: Double, reihen anzahl: Int, mitPlan: Bool, schrift: Double = 1) {
        let b = max(0, breite)
        let h = max(0, hoehe)
        let flach = h < Self.flachUnter
        let n = max(1, anzahl)
        self.breite = b
        self.hoehe = h
        self.schrift = max(0, schrift)
        // 0 = Platz wie im Soll-Bild, 1 = so eng, wie es wird.
        let eng = flach || !mitPlan ? 0 : min(max((DrehAufteilung.timelineMitPlan - h) / 36, 0), 1)
        kapsel = TimelineBand(y: mitPlan && !flach ? 6 - 2 * eng : 4, hoehe: Self.kapselHoehe)
        guard mitPlan else {
            art = .ohnePlan
            let oben = flach ? 30.0 : 38.0
            let kachel = TimelineBand(y: oben, hoehe: max(0, h - oben - (flach ? 8 : 16)))
            lineal = flach ? nil : TimelineBand(y: 12, hoehe: Self.linealHoehe)
            reihen = [kachel]
            zeiger = TimelineBand(y: kapsel.ende, hoehe: max(0, kachel.ende + 8 - kapsel.ende))
            striche = zeiger
            griffe = nil
            return
        }
        art = flach ? .flach : .bereit
        let oben = flach ? 30.0 : 32 - 3 * eng
        let unten = flach ? 8.0 : 26 - 2 * eng
        let luecke = flach ? 4.0 : 5 - 2 * eng
        let wunsch = (0..<n).map { Self.soll($0, von: n, flach: flach) }
        let platz = max(0, h - oben - unten - luecke * Double(n - 1))
        let mass = platz / wunsch.reduce(0, +)
        var baender: [TimelineBand] = []
        var y = oben
        for w in wunsch {
            baender.append(TimelineBand(y: y, hoehe: w * mass))
            y += w * mass + luecke
        }
        let ende = baender[n - 1].ende
        reihen = baender
        lineal = flach ? nil : TimelineBand(y: 8, hoehe: Self.linealHoehe)
        zeiger = TimelineBand(y: kapsel.ende, hoehe: ende + 6 - kapsel.ende)
        // Der rote Balken liegt knapp über den Reihen, unter der Zeit am Zeiger.
        striche = TimelineBand(y: oben - 5, hoehe: ende + 6 - (oben - 5))
        griffe = flach ? nil : TimelineBand(y: ende + unten - 22, hoehe: 22)
    }

    // MARK: Schrift

    /// Eine Schrift wächst mit der Einstellung des iPhones, aber nur, solange sie in ihre Höhe passt: Nichts läuft übereinander.
    private func groesse(_ soll: Double, in hoehe: Double) -> Double {
        min(max(soll * schrift, Self.kleinsteSchrift), hoehe * Self.schriftAnteil)
    }

    /// Die Namen in dieser Reihe.
    public func nameGroesse(zeile: Int) -> Double {
        reihen.indices.contains(zeile) ? groesse(Self.nameSchrift, in: reihen[zeile].hoehe) : 0
    }
    /// Die Zeit am Zeiger.
    public var kapselGroesse: Double { groesse(Self.kapselSchrift, in: kapsel.hoehe) }
    /// Die Zeiten am Lineal.
    public var linealGroesse: Double { groesse(Self.linealSchrift, in: Self.linealHoehe) }
    /// Ohne Plan: die Nummer des nächsten Stücks.
    public var nummerGroesse: Double { groesse(Self.nummerSchrift, in: (reihen.first?.hoehe ?? 0) * 0.75) }

    // MARK: Lineal

    /// Der Abstand der Zeiten: der kleinste runde Schritt, bei dem sich zwei Zeiten nicht drängen.
    public static func linealSchrittMs(punkteJeSekunde: Double) -> Int {
        let stufen = [1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 1800]
        let sekunden = stufen.first { Double($0) * punkteJeSekunde >= 44 } ?? 3600
        return sekunden * 1000
    }

    /// Die Striche, die zu sehen sind; sie enden mit dem Film.
    public func linealStriche(_ a: TimelineAusschnitt) -> [LinealStrich] {
        guard lineal != nil, a.gesamtMs > 0, a.punkteJeSekunde > 0 else { return [] }
        let schritt = Self.linealSchrittMs(punkteJeSekunde: a.punkteJeSekunde)
        // Eine Zeit, deren Strich gerade links hinausging, ist noch zu sehen.
        let von = max(0, a.ms(beiX: -Self.tippBreite))
        let bis = min(Double(a.gesamtMs), a.sichtbarBisMs)
        guard bis >= von else { return [] }
        var ms = Int((von / Double(schritt)).rounded(.up)) * schritt
        var liste: [LinealStrich] = []
        while Double(ms) <= bis {
            liste.append(LinealStrich(ms: ms, x: a.x(ms: Double(ms))))
            ms += schritt
        }
        return liste
    }

    /// Steht diese Zeit frei? Liegt die Kapsel des Zeigers darüber, fällt sie weg (wie im Kalender neben „jetzt“).
    public static func linealSchriftFrei(x: Double, breite: Double, kapsel: BildRechteck?) -> Bool {
        guard let k = kapsel else { return true }
        let von = x + linealSchriftLuft
        return von + breite + 4 <= k.x || von - 4 >= k.x + k.breite
    }

    // MARK: Stücke

    /// Die sichtbaren Stücke mit Fläche, Platz für die Schrift und Zeichen.
    public func stuecke(_ zeilen: [[FilmReiheStueck]], _ a: TimelineAusschnitt) -> [TimelineStueckLage] {
        var liste: [TimelineStueckLage] = []
        for (nummer, zeile) in zeilen.enumerated() where nummer < reihen.count {
            let band = reihen[nummer]
            for s in zeile {
                let von = a.x(ms: Double(s.vonMs)) + Self.stueckLuft
                let bis = a.x(ms: Double(s.bisMs)) - Self.stueckLuft
                guard bis > 0, von < breite, bis - von >= Self.stueckMindestens else { continue }
                let links = max(von, 0)
                let rechts = min(bis, breite)
                let hoch = band.hoehe >= Self.schriftAbHoehe && art != .ohnePlan
                var zeichen: TimelineZeichen?
                if hoch, rechts - links > 26, bis <= breite {
                    zeichen = s.gedreht ? .haken : (s.angefangen ? .punkt : nil)
                }
                let platz = hoch ? max(0, rechts - links - (zeichen == nil ? 14 : 30)) : 0
                liste.append(TimelineStueckLage(
                    stueck: s, zeile: nummer, flaeche: BildRechteck(x: von, y: band.y, breite: bis - von, hoehe: band.hoehe),
                    schriftX: links + Self.schriftVorne, schriftPlatz: platz, zeichen: zeichen))
            }
        }
        return liste
    }

    /// Was auf dem Stück steht, je nachdem was hineinpasst: der ganze Name, der kurze oder nichts. Abschnitte heißen nur „b“.
    /// `breite` misst eine Schrift (die App kennt die Buchstaben).
    public static func schrift(_ s: FilmReiheStueck, platz: Double, breite: (String) -> Double) -> String? {
        guard platz > 0 else { return nil }
        if s.ebene != .abschnitt {
            let lang = s.kurz + " " + s.name
            if breite(lang) <= platz { return lang }
        }
        return breite(s.kurz) <= platz ? s.kurz : nil
    }

    /// Ohne Plan: das nächste, leere Stück hinter dem Ende.
    public func neu(_ a: TimelineAusschnitt) -> BildRechteck? {
        guard art == .ohnePlan, let band = reihen.first else { return nil }
        let x = a.x(ms: Double(a.gesamtMs)) + Self.neuAbstand
        guard x < breite, x + Self.neuBreite > 0 else { return nil }
        return BildRechteck(x: x, y: band.y, breite: Self.neuBreite, hoehe: band.hoehe)
    }

    // MARK: Zeiger und Striche

    /// Die Kapsel mit der Zeit, immer ganz im Bild; nil, wenn der Zeiger nicht zu sehen ist.
    public func kapsel(zeigerX x: Double, schriftBreite: Double) -> BildRechteck? {
        guard x >= -1, x <= breite + 1 else { return nil }
        let b = schriftBreite + Self.kapselLuft
        return BildRechteck(x: min(max(x - b / 2, 0), max(0, breite - b)), y: kapsel.y, breite: b, hoehe: kapsel.hoehe)
    }

    /// Wo ein Griff liegt. Stehen die Striche eng, rücken die Griffe auseinander, bis sich keiner überdeckt; ist der Strich nicht zu
    /// sehen, gibt es keinen Griff.
    public func griff(_ strich: SpannenStrich, vonX: Double, bisX: Double) -> BildRechteck? {
        guard let band = griffe else { return nil }
        let x = strich == .von ? vonX : bisX
        guard x >= -1, x <= breite + 1 else { return nil }
        let schub = max(0, (Self.griffAbstand - (bisX - vonX)) / 2)
        let mitte = strich == .von ? vonX - schub : bisX + schub
        return BildRechteck(x: mitte - Self.griffBreite / 2, y: band.y, breite: Self.griffBreite, hoehe: band.hoehe)
    }

    /// Was ein Finger bei `x, y` anfasst: unten einen roten Griff (44 breit; zwischen zwei engen Griffen zählt der nähere), oben den
    /// Zeiger. Sonst nil: Dann schiebt der Finger die Timeline. Eine Spanne ohne x gibt es ohne Plan.
    public func griff(x: Double, y: Double, zeigerX: Double, spanneX: (von: Double, bis: Double)?) -> TimelineGriff? {
        let halb = Self.tippBreite / 2
        if let band = griffe, let spanneX {
            // Die Fläche reicht ein Stück in die unterste Reihe, damit sie hoch genug ist.
            if y >= band.ende - Self.tippBreite + 4 {
                let nah = SpannenStrich.allCases.compactMap { strich -> (SpannenStrich, Double)? in
                    guard let r = griff(strich, vonX: spanneX.von, bisX: spanneX.bis) else { return nil }
                    let weg = abs(r.x + r.breite / 2 - x)
                    return weg <= halb ? (strich, weg) : nil
                }
                if let naechster = nah.min(by: { $0.1 < $1.1 }) { return .strich(naechster.0) }
            }
        }
        if abs(x - zeigerX) <= halb, y < (reihen.first?.y ?? 0) + 10 { return .zeiger }
        return nil
    }

    /// Die Fläche des Zeigers für VoiceOver, 44 breit; steht er außerhalb, bleibt sie am Rand, damit man ihn immer findet.
    public func zeigerFlaeche(x: Double) -> BildRechteck {
        let links = min(max(x - Self.tippBreite / 2, 0), max(0, breite - Self.tippBreite))
        return BildRechteck(x: links, y: zeiger.y, breite: Self.tippBreite, hoehe: zeiger.hoehe)
    }

    // MARK: Treffer

    /// Was ein Tipp trifft: Die Höhe bestimmt die Reihe (Kapitel, Szene, Abschnitt), x das Stück. Über den Reihen liegt das Lineal.
    /// Zwischen zwei Reihen zählt die nähere, neben einem schmalen Stück das nächste.
    public func treffer(x: Double, y: Double, reihe: FilmReihe, _ a: TimelineAusschnitt) -> TimelineTreffer {
        guard let erste = reihen.first else { return .leer }
        guard y >= erste.y - 2 else {
            let ms = a.ms(beiX: x)
            guard ms >= 0, ms <= Double(a.gesamtMs), a.gesamtMs > 0 else { return .leer }
            return .stelle(ms: Int(ms.rounded()))
        }
        if reihe.neu, let r = neu(a), x >= r.x - Self.neuAbstand { return .neu }
        func abstand(_ b: TimelineBand) -> Double { max(b.y - y, y - b.ende, 0) }
        let nummer = reihen.indices.min { abstand(reihen[$0]) < abstand(reihen[$1]) } ?? 0
        guard nummer < reihe.zeilen.count else { return .leer }
        var beste: (Kennung, Double)?
        for s in reihe.zeilen[nummer] {
            let weg = max(a.x(ms: Double(s.vonMs)) - x, x - a.x(ms: Double(s.bisMs)), 0)
            if weg <= Self.trefferLuft, weg < (beste?.1 ?? .infinity) { beste = (s.id, weg) }
        }
        return beste.map { .stueck($0.0) } ?? .leer
    }

    // MARK: Ausschnitt

    /// Der Ausschnitt, mit dem diese Timeline beginnt: der ganze Film zwischen den weichen Rändern.
    public func ganz(gesamtMs: Int) -> TimelineAusschnitt {
        let los = art == .ohnePlan
        return TimelineAusschnitt(
            gesamtMs: gesamtMs, breitePt: breite, randVorPt: Self.weich,
            randNachPt: los ? Self.weich + Self.neuAbstand + Self.neuBreite : Self.weich,
            groesstPunkte: SchnittMassstab.groesst, ganzHoechstens: los ? Self.losPunkteJeSekunde : nil)
    }

    /// Womit die Timeline aufgeht: möglichst viel vom Film (Auftrag SL), aber höchstens eine Minute auf 400 Punkten und nie näher als
    /// beim letzten Mal. Die Spanne steht links im Bild, davor ein wenig Film (`soll_1`); ohne Plan steht das Ende rechts, und passen
    /// alle `stuecke` lesbar nebeneinander, sind alle zu sehen.
    public func anfang(gesamtMs: Int, gemerkt: SchnittMassstab, vonMs: Int, bisMs: Int, stuecke: Int = 0) -> TimelineAusschnitt {
        let alles = ganz(gesamtMs: gesamtMs)
        let frei = breite - alles.randVorPt - alles.randNachPt
        if art == .ohnePlan, stuecke > 0, Double(stuecke) * Self.kachelMindestens <= frei { return alles }
        let punkte = min(gemerkt.punkteJeSekunde, max(alles.minPunkte, SchnittMassstab.startKleinst))
        let x = art == .ohnePlan ? breite - alles.randNachPt : breite * Self.spanneBei
        return alles.haltend(ms: Double(vonMs), beiX: x, punkte: punkte)
            .gerueckt(zuVonMs: vonMs, bisMs: bisMs, luftPt: Self.tippBreite)
    }
}

extension TimelineLage {
    /// Ein festes Fenster um das, was zu sehen ist: Es beginnt immer bei einem Vielfachen der halben Breite und ist anderthalb Breiten
    /// lang. Beim Schieben bleibt es darum lange dasselbe, und fertige Bilder wandern nur, statt neu gebaut zu werden.
    public func fenster(_ a: TimelineAusschnitt) -> (lage: TimelineLage, ausschnitt: TimelineAusschnitt) {
        let halb = max(breite / 2, 1)
        var fest = a
        fest.versatzPt = (a.versatzPt / halb).rounded(.down) * halb
        fest.breitePt = halb * 3
        var lang = self
        lang.breite = halb * 3
        return (lang, fest)
    }
}

extension TimelineAusschnitt {
    /// Die Spanne hat sich geändert: Passt sie ins Bild, ist sie danach ganz zu sehen. Sonst zählt der Strich, der sich bewegt hat;
    /// haben sich beide bewegt, steht der Anfang links.
    public func zeigtSpanne(vonMs von: Int, bisMs bis: Int, vorherVonMs: Int?, vorherBisMs: Int?, luftPt: Double) -> TimelineAusschnitt {
        let passt = breite(vonMs: von, bisMs: bis) <= breitePt - 2 * luftPt
        if passt || (von != vorherVonMs && bis != vorherBisMs) { return gerueckt(zuVonMs: von, bisMs: bis, luftPt: luftPt) }
        let stelle = bis != vorherBisMs ? bis : von
        return gerueckt(zuVonMs: stelle, bisMs: stelle, luftPt: luftPt)
    }
}

/// Auftrag TL: Die Seite meldet den Zeiger nur ab und zu. Dazwischen gleitet er; ein großer Sprung (oder zurück) steht sofort. Während
/// der Aufnahme kommt nur, ab wo er läuft und bis wohin: ohne erkannte Wörter der Anfang der Spanne, sonst der Anfang des Satzes, an dem
/// die Stimme ist. Dann läuft er mit der Uhr weiter und wartet am Ende auf die Stimme.
/// Auftrag DN: Solange er läuft, geht er nie zurück. Ist die Stimme weiter, holt er weich auf; ist sie dahinter, wartet er auf sie.
public struct ZeigerGleiten: Hashable, Sendable {
    /// So weit reicht ein Schritt, der gleitet, und so lange dauert er.
    public static let schrittHoechstensMs = 1_200
    public static let dauerMs = 280.0
    /// So lange gleitet dieser hier (der Film-Spieler meldet öfter als die Aufnahme).
    public let dauer: Double

    public private(set) var vonMs: Double
    public private(set) var zielMs: Int
    /// So weit läuft er von `zielMs` aus mit der Uhr; nil = er bleibt dort.
    public private(set) var laeuftBisMs: Int?
    /// Der wievielte Anlauf das ist: Ein neuer beginnt auch im selben Satz wieder vorn.
    public private(set) var anlauf = 0
    private var seitMs = 0.0
    /// So weit war er schon: Dahinter geht er nicht zurück.
    private var mindestensMs = 0.0
    /// „Bewegung reduzieren“: Er gleitet nicht, sondern rückt jede Sekunde weiter.
    private var stufig = false

    public init(ms: Int, dauer: Double = ZeigerGleiten.dauerMs) {
        self.dauer = max(1, dauer)
        vonMs = Double(ms)
        zielMs = ms
    }

    /// Der Zeiger soll jetzt bei `ms` stehen; `uhr` = Uhr in ms.
    public mutating func zu(_ ms: Int, uhr: Double, gleitet: Bool, laeuftBis: Int? = nil, anlauf neuerAnlauf: Int = 0,
                            stufig neuStufig: Bool = false) {
        stufig = neuStufig
        guard ms != zielMs || laeuftBis != laeuftBisMs || neuerAnlauf != anlauf else { return }
        let jetzt = stelle(uhr: uhr)
        if neuerAnlauf == anlauf, laeuftBisMs != nil, laeuftBis != nil {
            // Er läuft und läuft weiter. Bleibt der Anfang derselbe, läuft auch die Uhr weiter; sonst zählt sie ab hier.
            mindestensMs = jetzt
            laeuftBisMs = laeuftBis
            guard ms != zielMs else { return }
            vonMs = gleitet && Double(ms) > jetzt ? jetzt : Double(ms)
            zielMs = ms
            seitMs = uhr
            return
        }
        mindestensMs = 0
        let schritt = Double(ms) - jetzt
        let nah = schritt <= Double(Self.schrittHoechstensMs)
        vonMs = gleitet && schritt > 0 && nah ? jetzt : Double(ms)
        zielMs = ms
        laeuftBisMs = laeuftBis
        anlauf = neuerAnlauf
        seitMs = uhr
    }

    public func stelle(uhr: Double) -> Double {
        let anteil = min(max((uhr - seitMs) / dauer, 0), 1)
        return max(mindestensMs, vonMs + (Double(zielMs) + gelaufen(uhr: uhr) - vonMs) * anteil)
    }

    public func fertig(uhr: Double) -> Bool {
        guard laufweite > 0 else { return vonMs == Double(zielMs) || uhr - seitMs >= dauer }
        return uhr - seitMs >= max(dauer, laufweite)
    }

    private var laufweite: Double { max(0, Double((laeuftBisMs ?? zielMs) - zielMs)) }

    private func gelaufen(uhr: Double) -> Double {
        let ms = max(uhr - seitMs, 0)
        return min(stufig ? (ms / 1_000).rounded(.down) * 1_000 : ms, laufweite)
    }
}

extension FilmReihe {
    /// Auftrag DN: Wo der Zeiger steht, wenn die Uhr seit dem Anfang des Satzes `ms` weiter ist: dieselbe Rechnung wie in der laufenden
    /// App (`ZeigerGleiten`), für Seiten, die nur einen Moment zeigen (Katalog). Läuft keine Aufnahme, bleibt er stehen.
    public func zeiger(nachMs ms: Int) -> Int {
        var gleiten = ZeigerGleiten(ms: zeigerMs)
        gleiten.zu(zeigerMs, uhr: 0, gleitet: false, laeuftBis: laeuftBisMs, anlauf: anlauf)
        return Int(gleiten.stelle(uhr: Double(max(0, ms))).rounded())
    }
}
