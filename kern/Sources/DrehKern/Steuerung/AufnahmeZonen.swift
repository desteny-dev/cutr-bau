import Foundation

// Auftrag D10, Aufnahme (Aussehen): die drei Bereich-Pillen im Kopf (Kapitel, Szene, Abschnitt) als Farbfamilie, die Größen der
// drei Zonen (Video, Timeline, Text) mit zwei Ziehgriffen und Mindestgrößen, und das Menü „Weitere Optionen“. Die Oberfläche
// rechnet nichts: sie zeichnet, was hier steht.

// MARK: - Farbstufen je Ebene

/// Wie die Pillen der drei Ebenen ihre Farbe tragen. Zwei Wege, beide im Katalog (D10: „wo zwei Wege gleich gut sind, beide zeigen“).
public enum EbenenFassung: String, Hashable, Sendable, CaseIterable {
    /// Familie: alle drei gefüllt in der Farbe des Kapitels, von kräftig (Kapitel) zu zart (Abschnitt).
    case familie
    /// Klarer: Kapitel gefüllt, Szene nur ein Rand in der Farbe, Abschnitt nur Text mit einem Farbpunkt.
    case klar

    public var wort: String {
        switch self {
        case .familie: return "Familie"
        case .klar: return "Klar"
        }
    }
}

/// Wie eine Pille einer Ebene gezeichnet wird.
public struct EbenenStil: Hashable, Sendable {
    /// Anteil der Kapitel-Farbe in der Füllung in Prozent (0 = keine Füllung, nur Grund).
    public var fuellProzent: Int
    /// Ein Rand in der Farbe des Kapitels.
    public var randInFarbe: Bool
    /// Ein Farbpunkt vor dem Text.
    public var punkt: Bool
    /// Der Text ist kräftig (Kapitel) oder normal.
    public var kraeftig: Bool
}

public enum EbenenFarbe {
    /// Anteile der Fassung „Familie“ in Prozent: Kapitel, Szene, Abschnitt. `werkzeug/kontrast.mjs` liest diese Zeile.
    public static let familieProzent = [45, 30, 18]
    /// Anteil des gefüllten Kapitels in der Fassung „Klar“ in Prozent. `werkzeug/kontrast.mjs` liest diese Zeile.
    public static let klarKapitelProzent = 45

    /// Der Stil einer Ebene in einer Fassung.
    public static func stil(_ ebene: PlanEbene, fassung: EbenenFassung) -> EbenenStil {
        switch fassung {
        case .familie:
            let stelle: Int
            switch ebene {
            case .kapitel: stelle = 0
            case .szene: stelle = 1
            case .abschnitt: stelle = 2
            }
            return EbenenStil(fuellProzent: familieProzent[stelle], randInFarbe: false, punkt: false, kraeftig: ebene == .kapitel)
        case .klar:
            switch ebene {
            case .kapitel: return EbenenStil(fuellProzent: klarKapitelProzent, randInFarbe: false, punkt: false, kraeftig: true)
            case .szene: return EbenenStil(fuellProzent: 0, randInFarbe: true, punkt: false, kraeftig: false)
            case .abschnitt: return EbenenStil(fuellProzent: 0, randInFarbe: false, punkt: true, kraeftig: false)
            }
        }
    }

    /// Die Fassung, die die App zeigt (die andere steht im Katalog zum Vergleich).
    public static let gewaehlt: EbenenFassung = .familie
}

/// Eine Pille im Kopf der Aufnahme.
public struct AufnahmeKopfPille: Hashable, Sendable {
    public var ebene: PlanEbene
    public var name: String
    /// Ton 1–5 des Kapitels.
    public var farbe: Int
    public var stil: EbenenStil
}

/// Der Kopf der Aufnahme (D10): drei Pillen (Kapitel, Szene, Abschnitt; der Abschnitt nur, wenn es ihn gibt) und der Take als
/// kleine Zusatzinfo daneben.
public struct AufnahmeKopf: Hashable, Sendable {
    public var pillen: [AufnahmeKopfPille]
    /// „Take 2“; nil, wenn es keinen gibt.
    public var takeText: String?

    /// Der Kopf aus den Stellen am Zeiger. Leer, wenn der Zeiger nirgends steht.
    public static func bauen(
        _ stellen: AufnahmeStellenTimeline, takeNummer: Int?, fassung: EbenenFassung = EbenenFarbe.gewaehlt
    ) -> AufnahmeKopf {
        var pillen: [AufnahmeKopfPille] = []
        for stelle in [stellen.aktivesKapitel, stellen.aktiveSzene, stellen.aktiverAbschnitt] {
            guard let stelle else { continue }
            pillen.append(AufnahmeKopfPille(
                ebene: stelle.ebene, name: stelle.name, farbe: stelle.knoten.farbe,
                stil: EbenenFarbe.stil(stelle.ebene, fassung: fassung)))
        }
        let take = pillen.isEmpty ? nil : takeNummer.map { "Take " + String($0) }
        return AufnahmeKopf(pillen: pillen, takeText: take)
    }

    /// So wird der Kopf vorgelesen (wie der bisherige Titel): „SpaceX · Elon · Abschnitt 2 · Take 2“.
    public var vorlesen: String {
        (pillen.map(\.name) + (takeText.map { [$0] } ?? [])).joined(separator: " · ")
    }
}

// MARK: - Zonen der Aufnahme

/// Ein Ziehgriff zwischen zwei Zonen.
public enum AufnahmeGriff: String, Hashable, Sendable, CaseIterable {
    /// Zwischen Video (Kameras) und Timeline.
    case videoTimeline
    /// Zwischen Timeline und Text.
    case timelineText
}

/// Die Höhen der drei Zonen (pt). Der Text bekommt den Rest; zwischen den Zonen liegt kein Leerraum außer den Griffen.
public struct AufnahmeZonen: Hashable, Sendable {
    public var video: Double
    public var timeline: Double
    public var text: Double

    /// Mindestgrößen (pt): Video ein Streifen Kameras, Timeline der Kopf und zwei Ebenen, Text zwei Zeilen.
    public static let mindestVideo = 120.0
    public static let mindestTimeline = 88.0
    public static let mindestText = 96.0
    /// Ohne Timeline (Probe ohne Plan) gibt es nur den Griff Video|Text.
    public static let ohneTimeline = 0.0

    public var gesamt: Double { video + timeline + text }

    /// Die Größen, wenn `gross` der große Bereich ist (Tipp auf einen Bereich, Start = Kameras): Anteile wie
    /// `AufnahmeBereich.anteile`, danach auf die Mindestgrößen geklemmt. Ziehen geht danach über `gezogen`.
    public static func start(gesamt: Double, mitTimeline: Bool = true, gross: AufnahmeBereich = .kameras) -> AufnahmeZonen {
        let anteile = AufnahmeBereich.anteile(gross: gross, mitTimeline: mitTimeline)
        let video = gesamt * Double(anteile.kameras) / 1000
        let timeline = mitTimeline ? gesamt * Double(anteile.timeline) / 1000 : ohneTimeline
        return geklemmt(video: video, timeline: timeline, gesamt: gesamt, mitTimeline: mitTimeline)
    }

    /// Ein Griff wird um `um` pt gezogen (positiv = nach unten). Zuerst wird der Nachbar kleiner; ist er am kleinsten, schiebt der
    /// Griff den nächsten Griff vor sich her und nimmt dem übernächsten Bereich den Platz (24.12.: vorher blieb er stehen).
    /// Keine Zone wird kleiner als ihre Mindestgröße, die Summe bleibt gleich. Gerechnet wird immer ab dem Beginn des Zugs: Zieht
    /// man zurück, steht alles wieder wie vorher.
    public func gezogen(_ griff: AufnahmeGriff, um: Double, mitTimeline: Bool = true) -> AufnahmeZonen {
        let summe = gesamt
        guard mitTimeline else {
            return Self.geklemmt(video: video + um, timeline: Self.ohneTimeline, gesamt: summe, mitTimeline: false)
        }
        // Die zwei Grenzen von oben: unter dem Video und unter der Timeline.
        var oben = video
        var unten = video + timeline
        switch griff {
        case .videoTimeline:
            oben = min(max(oben + um, Self.mindestVideo), summe - Self.mindestText - Self.mindestTimeline)
            unten = max(unten, oben + Self.mindestTimeline)
        case .timelineText:
            unten = min(max(unten + um, Self.mindestVideo + Self.mindestTimeline), summe - Self.mindestText)
            oben = min(oben, unten - Self.mindestTimeline)
        }
        return Self.geklemmt(video: oben, timeline: unten - oben, gesamt: summe, mitTimeline: true)
    }

    /// Klemmt Video und Timeline so, dass alle drei mindestens ihre Mindestgröße haben (soweit die Höhe reicht); der Text ist
    /// der Rest. Reicht die Höhe nicht für alle Mindestgrößen, werden sie im gleichen Verhältnis verkleinert.
    static func geklemmt(video: Double, timeline: Double, gesamt: Double, mitTimeline: Bool) -> AufnahmeZonen {
        let minT = mitTimeline ? mindestTimeline : 0
        let mindest = mindestVideo + minT + mindestText
        if gesamt <= mindest {
            let faktor = gesamt > 0 ? gesamt / mindest : 0
            let v = mindestVideo * faktor
            let t = minT * faktor
            return AufnahmeZonen(video: v, timeline: t, text: max(0, gesamt - v - t))
        }
        let v = min(max(video, mindestVideo), gesamt - minT - mindestText)
        let t = mitTimeline ? min(max(timeline, minT), gesamt - v - mindestText) : 0
        return AufnahmeZonen(video: v, timeline: t, text: gesamt - v - t)
    }
}

// MARK: - Menü „Weitere Optionen“

/// Ein Teil des Menüs „Weitere Optionen“ der Aufnahme (die Pille oben rechts im Video). D10: Nur was während eines Drehs einen
/// echten Zweck hat, in der Reihenfolge, in der man es braucht. Weggelassen (Begründung im Bericht D10): Auflösung, Bildrate und
/// Objektiv (stellt man vor dem Dreh unter Geräte ein; mitten im Dreh passen sonst die Takes nicht zusammen), Ton-Pegel (die App
/// misst ihn noch nicht), Text-Tempo (der Text folgt der Stimme), Erkennung an/aus (ohne Erkennung gibt es keine Takes),
/// Merken-Liste (steht schon als „Merken“ im Kopf).
public enum AufnahmeMenueTeil: String, Hashable, Sendable, CaseIterable {
    /// Warnungen einer Kamera (Akku, Speicher, Wärme, Verbindung) – nur, wenn es eine gibt; dann ganz oben, weil sie den Take
    /// gefährden.
    case warnungen
    /// Welche Kameras im Video zu sehen sind.
    case kameras
    /// Vordere oder hintere Kamera des iPhones (Dreh-Seite, E04; nur vor dem Start eines Drehs).
    case kameraSeite
    /// Bildhilfen (Schärfe, Zebra, Gitter).
    case bildHilfen
    /// Sprech-Art: ganzer Text zum Ablesen oder nur Stichworte (`Sprechtext.gezeigt`).
    case sprechArt
    /// Die Daten aller Kameras in Ruhe nachsehen – unten, weil man sie selten braucht.
    case kameraDaten
    /// G1 (A5): Was nur die Hör-Probe wählt (Sprache, Ton für die Erkennung, Dauer); steht im Menü statt über dem Text.
    case probe
    /// Den Dreh beenden und zurück zur Video-Seite.
    case beenden

    public var titel: String {
        switch self {
        case .warnungen: return "Achtung"
        case .kameras: return "Kameras"
        case .kameraSeite: return "Kamera"
        case .bildHilfen: return "Bildhilfen"
        case .sprechArt: return "Text"
        case .kameraDaten: return "Kamera-Daten"
        case .probe: return "Probe"
        case .beenden: return "Dreh beenden"
        }
    }

    /// Warum der Teil im Menü steht (für den Bericht und die Prüfung).
    public var zweck: String {
        switch self {
        case .warnungen: return "Eine Kamera gefährdet den Take (Akku, Speicher, Wärme, Verbindung)."
        case .kameras: return "Wählen, welche Bilder zu sehen sind."
        case .kameraSeite: return "Vordere oder hintere Kamera wählen, bevor der Dreh beginnt."
        case .bildHilfen: return "Schärfe, Belichtung und gerades Bild prüfen."
        case .sprechArt: return "Zwischen Ablesen und freiem Sprechen wechseln, ohne den Dreh zu verlassen."
        case .kameraDaten: return "Zustand aller Kameras nachsehen."
        case .probe: return "Sprache, Ton für die Erkennung und Dauer der Hör-Probe wählen."
        case .beenden: return "Fertig oder Pause: zurück zur Video-Seite, die Takes bleiben."
        }
    }

    /// Die Teile in Reihenfolge. Warnungen nur, wenn es eine gibt; Kameras nur, wenn mehr als eine verbunden ist (mit einer
    /// gibt es nichts zu wählen); Text nur, wenn die Aufnahme Text zeigt (mit Plan).
    public static func teile(hatWarnung: Bool, kameraAnzahl: Int, mitText: Bool = true) -> [AufnahmeMenueTeil] {
        var liste: [AufnahmeMenueTeil] = []
        if hatWarnung { liste.append(.warnungen) }
        if kameraAnzahl > 1 { liste.append(.kameras) }
        liste.append(.bildHilfen)
        if mitText { liste.append(.sprechArt) }
        if kameraAnzahl > 0 { liste.append(.kameraDaten) }
        liste.append(.beenden)
        return liste
    }

    /// Die Teile auf der Dreh-Seite (E04, ein iPhone): nur, was dort wirklich wirkt. Warnungen nur, wenn es eine gibt; die Kamera
    /// vorn/hinten nur, solange sie sich wechseln lässt (`DrehSeite.kameraWechselMoeglich`); Text (Ablesen/Frei, Größe) und
    /// Dreh beenden immer. G1 (A7): Die Bildhilfen (Schärfe, Zebra, Gitter) wirken jetzt auf dem Bild und stehen darum auch hier.
    /// Auftrag E07: Mit mehr als einem Gerät (Regie und gekoppelte Kameras) kommen „Kameras“ (wessen Bild zu sehen ist) und
    /// „Kamera-Daten“ (Akku, Speicher, Verbindung aller Geräte) dazu.
    /// G1 (A5): Dieselbe Seite zeigt die Hör-Probe (`probe`); deren Wahl steht dann im Teil „Probe“ unter dem Text.
    /// Auftrag KE: Hat die Seite das Kamera-Blatt (`kameraBlatt`), stehen Kamera vorn/hinten und Bildhilfen dort und nicht hier.
    public static func imDreh(hatWarnung: Bool, kameraWechsel: Bool, kameraAnzahl: Int = 1, probe: Bool = false,
                              kameraBlatt: Bool = false) -> [AufnahmeMenueTeil] {
        var liste: [AufnahmeMenueTeil] = []
        if hatWarnung { liste.append(.warnungen) }
        if kameraAnzahl > 1 { liste.append(.kameras) }
        if kameraWechsel && !kameraBlatt { liste.append(.kameraSeite) }
        if !kameraBlatt { liste.append(.bildHilfen) }
        liste.append(.sprechArt)
        if probe { liste.append(.probe) }
        if kameraAnzahl > 1 { liste.append(.kameraDaten) }
        liste.append(.beenden)
        return liste
    }
}
