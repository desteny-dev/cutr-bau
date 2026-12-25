import Foundation

// Auftrag KB: der Zoom, wie ihn das Bild zeigt. Überall zählt die Anzeige („0,5 · 1 · 2 · 5“), nicht der Faktor des Geräts: Ein
// Verbund aus drei Linsen steht bei Anzeige 1 auf Geräte-Zoom 2, die Weitwinkel-Linse allein auf 1. Hier stehen die Zahlen in der
// Kapsel, die Grenzen, die Umrechnung, der weiche Sprung und das feine Ziehen – nirgends sonst.

/// Eine Zahl in der Zoom-Kapsel.
public struct ZoomStufe: Hashable, Sendable {
    /// Wohin ein Tippen springt (Anzeige).
    public var anzeige: Double
    public var gewaehlt: Bool
    /// „0,5“, „2“; bei der gewählten der wirkliche Wert mit Zeichen („1×“, „1,3×“).
    public var wort: String
}

/// Was die Zoom-Kapsel zeigt. Klein und eigen, damit beim Ziehen nur sie neu gezeichnet wird.
public struct ZoomAnsicht: Hashable, Sendable {
    public var anzeige: Double
    public var von: Double
    public var bis: Double
    public var stufen: [ZoomStufe]

    public init(anzeige: Double, von: Double, bis: Double, stufen: [ZoomStufe]) {
        self.anzeige = anzeige
        self.von = von
        self.bis = bis
        self.stufen = stufen
    }

    public var wort: String { KameraRegel.faktorWort(anzeige) }

    /// Mehr als eine Zahl oder etwas zum Ziehen; sonst wäre die Kapsel ohne Wirkung.
    public var brauchbar: Bool { bis > von * 1.01 || stufen.count > 1 }

    /// Dieselbe Kapsel bei einer anderen Anzeige (die Zahlen bleiben, das Gewählte rückt nach).
    public func bei(_ neu: Double) -> ZoomAnsicht {
        ZoomAnsicht(anzeige: neu, von: von, bis: bis, stufen: KameraRegel.stufen(stufen.map(\.anzeige), bei: neu))
    }
}

/// Wohin ein Tippen auf eine Zahl führt.
public enum ZoomSprung: Hashable, Sendable {
    /// Dasselbe Gerät fährt weich dorthin.
    case gleiten(anzeige: Double)
    /// Ein anderes Gerät (nur ohne Verbund oder von Hand, nie während der Aufnahme).
    case linse(KameraEinstellung)
}

extension KameraRegel {
    /// Ein weicher Sprung dauert so lange (Sekunden), egal wie weit.
    public static let sprungDauerS = 0.35
    /// Fingerweg (Punkte), der beim feinen Ziehen den Zoom verdoppelt.
    public static let ziehenJeVerdopplung = 90.0

    /// Was das Bild zeigt: Faktor der Linse mal Zoom in der Linse.
    public static func anzeige(_ e: KameraEinstellung, _ f: KameraFaehigkeiten) -> Double {
        linsenFaktor(e.linse, f) * e.zoom
    }

    /// Was die Anzeige bei Zoom 1 dieses Geräts sagt.
    public static func faktor(_ g: LinsenFaehigkeit, _ f: KameraFaehigkeiten) -> Double {
        if let faktor = g.faktor, faktor > 0 { return faktor }
        return g.verbund.map { $0.map { linsenFaktor($0, f) }.min() ?? 1 } ?? linsenFaktor(g.linse, f)
    }

    /// Von–bis der Anzeige auf einem Gerät.
    public static func zoomBereich(_ g: LinsenFaehigkeit, _ f: KameraFaehigkeiten) -> (von: Double, bis: Double) {
        let faktor = faktor(g, f)
        return (faktor, faktor * max(1, g.zoomBis))
    }

    /// Der Faktor für das Gerät (`videoZoomFactor`) zu einer Anzeige, in seinen Grenzen.
    public static func geraeteZoom(anzeige: Double, _ g: LinsenFaehigkeit, _ f: KameraFaehigkeiten) -> Double {
        klemmen(anzeige / faktor(g, f), 1, max(1, g.zoomBis))
    }

    /// Die Linse, die zu einer Anzeige passt: die engste, die noch genug zeigt.
    public static func linse(fuer anzeige: Double, _ f: KameraFaehigkeiten, aus: [KameraLinse]? = nil) -> KameraLinse? {
        let passende = f.einzelne.filter { aus?.contains($0.linse) ?? true }.map { (art: $0.linse, faktor: faktor($0, f)) }
        let genug = passende.filter { $0.faktor <= anzeige + 0.01 }
        return genug.max { $0.faktor < $1.faktor }?.art ?? passende.min { $0.faktor < $1.faktor }?.art
    }

    /// Linse und Zoom der Einstellung für eine Anzeige auf einem Gerät (geklemmt).
    static func zoomIn(_ g: LinsenFaehigkeit, anzeige: Double, _ f: KameraFaehigkeiten) -> (KameraLinse, Double) {
        let geklemmt = faktor(g, f) * geraeteZoom(anzeige: anzeige, g, f)
        guard let verbund = g.verbund, let art = linse(fuer: geklemmt, f, aus: verbund) else {
            return (g.linse, geraeteZoom(anzeige: anzeige, g, f))
        }
        return (art, geklemmt / linsenFaktor(art, f))
    }

    /// Zoom auf eine Anzeige, ohne das Gerät zu wechseln. Nur klemmen und umrechnen (die Geste ruft das viele Male je Sekunde).
    public static func zoomen(_ a: KameraAnpassung, auf anzeige: Double, _ f: KameraFaehigkeiten) -> KameraAnpassung {
        guard let g = f.geraet(a) else { return a }
        var neu = a
        (neu.einstellung.linse, neu.einstellung.zoom) = zoomIn(g, anzeige: anzeige, f)
        return neu
    }

    /// Feines Ziehen: jeder gleiche Weg ist derselbe Faktor. Nach links wird es enger, wie am Rad von Apples Kamera.
    public static func gezogen(von start: Double, weg: Double, _ z: ZoomAnsicht) -> Double {
        let ziel = klemmen(start * pow(2, -weg / ziehenJeVerdopplung), z.von, z.bis)
        // Stufenlos, damit nichts springt; nur ganz nahe an einer Zahl rastet es ein.
        for stufe in z.stufen where abs(log2(ziel / stufe.anzeige)) < 0.025 { return stufe.anzeige }
        return ziel
    }

    /// Geschwindigkeit für `ramp(toVideoZoomFactor:withRate:)`: Verdopplungen je Sekunde.
    public static func sprungRate(von: Double, nach: Double) -> Double {
        guard von > 0, nach > 0 else { return 1 }
        return max(0.5, abs(log2(nach / von)) / sprungDauerS)
    }

    /// Größte Anzeige: das Dreifache der engsten Linse, mindestens 10 (weiter ist das Bild nur noch vergrößert).
    public static func zoomHoechstens(engste faktor: Double) -> Double { max(10, faktor * 3) }

    /// Die Kapsel, wie sie jetzt steht: nur Zahlen, die dieses Gerät erreicht; ohne laufende Aufnahme auch die der anderen Linsen.
    public static func zoomAnsicht(_ a: KameraAnpassung, _ f: KameraFaehigkeiten, aufnahmeLaeuft: Bool) -> ZoomAnsicht {
        guard let g = f.geraet(a) else { return ZoomAnsicht(anzeige: 1, von: 1, bis: 1, stufen: []) }
        let hier = zoomBereich(g, f)
        let faktoren = f.einzelne.map { faktor($0, f) }
        var zahlen = [1.0, 2.0]
        if let weit = faktoren.min(), weit < 0.8 { zahlen.insert(weit, at: 0) }
        if let eng = faktoren.max(), eng > 2.2 { zahlen.append(eng) }
        let andere = aufnahmeLaeuft ? [] : f.einzelne.map { zoomBereich($0, f) }
        let erreichbar = zahlen.filter { zahl in
            ([hier] + andere).contains { $0.von <= zahl + 0.01 && zahl <= $0.bis + 0.01 }
        }
        let anzeige = anzeige(a.einstellung, f)
        return ZoomAnsicht(anzeige: anzeige, von: hier.von, bis: hier.bis, stufen: stufen(erreichbar, bei: anzeige))
    }

    /// Gewählt ist die größte Zahl, die nicht über der Anzeige liegt.
    static func stufen(_ zahlen: [Double], bei anzeige: Double) -> [ZoomStufe] {
        let platz = zahlen.lastIndex { $0 <= anzeige + 0.01 } ?? 0
        return zahlen.enumerated().map { i, zahl in
            let wort = faktorWort(i == platz ? anzeige : zahl)
            return ZoomStufe(anzeige: zahl, gewaehlt: i == platz, wort: i == platz ? wort : String(wort.dropLast()))
        }
    }

    /// Tippen auf eine Zahl.
    public static func springen(auf anzeige: Double, _ a: KameraAnpassung, _ f: KameraFaehigkeiten,
                                aufnahmeLaeuft: Bool) -> ZoomSprung {
        guard !aufnahmeLaeuft, let g = f.geraet(a), !g.istVerbund, let art = linse(fuer: anzeige, f), art != g.linse else {
            return .gleiten(anzeige: anzeige)
        }
        var e = a.einstellung
        e.linse = art
        e.zoom = max(1, anzeige / linsenFaktor(art, f))
        return .linse(e)
    }
}
