import Foundation

// Auftrag KB: Plätze und Maße der Bedienung im Kamerabild und im Kamera-Blatt, die beim Bedienen dazukommen (der Zoom-Wert über der
// Kapsel, der Name einer Hilfe, das Lineal, die Wahl in einer Zeile). Die festen Plätze stehen in `DrehAufteilung`.

// MARK: - Im Bild

extension DrehBildPlaetze {
    private static let schildHoehe = 32.0
    private static let schildLuft = 4.0

    /// Beim feinen Ziehen steht der Wert über der Kapsel (der Finger verdeckt sie), über den Buchstaben der Kameras, wenn die dort sind.
    public var zoomWert: BildRechteck {
        let breite = 72.0
        var oben = zoom.y
        if let kameras, kameras.unten <= zoom.y + 0.01 { oben = kameras.y }
        return BildRechteck(x: zoom.mitteX - breite / 2, y: oben - Self.schildLuft - Self.schildHoehe, breite: breite, hoehe: Self.schildHoehe)
    }

    /// Der Name, der beim Tippen auf eine Hilfe kurz links neben ihr steht. Ist dort der Schalter Dreh | Schnitt, eine Zeile tiefer.
    /// - Parameter nummer: Platz in `AufnahmeBildHilfe.imBild`.
    public func hilfeName(_ nummer: Int) -> BildRechteck {
        guard hilfen.indices.contains(nummer) else { return BildRechteck(x: zoom.x, y: zoom.y, breite: 0, hoehe: 0) }
        let rechts = (hilfen.map { $0.x }.min() ?? 0) - Self.schildLuft
        let y = hilfen[nummer].mitteY - Self.schildHoehe / 2
        let voll = 112.0
        let bisSchalter = rechts - schalter.rechts - Self.schildLuft
        let nebenSchalter = y < schalter.unten && y + Self.schildHoehe > schalter.y
        if nebenSchalter, bisSchalter < 48 || nummer > 0 {
            return BildRechteck(x: rechts - voll, y: schalter.unten + Self.schildLuft, breite: voll, hoehe: Self.schildHoehe)
        }
        // „Gitter“ ist kurz und passt neben den Schalter.
        let breite = nebenSchalter ? min(64, bisSchalter) : voll
        return BildRechteck(x: rechts - breite, y: y, breite: breite, hoehe: Self.schildHoehe)
    }
}

extension DrehAufteilung {
    /// Das Kamera-Blatt: unter dem Bild bis zum unteren Rand des Bildschirms, in voller Breite. So bleibt das Bild frei (Soll-Bild 4).
    public func kameraBlatt(schirmHoehe: Double) -> BildRechteck {
        let oben = buehne.unten + 14
        return BildRechteck(x: 0, y: oben, breite: buehne.x * 2 + buehne.breite, hoehe: max(0, schirmHoehe - oben))
    }
}

// MARK: - Zoom fein ziehen

/// Ein Strich im Lineal der Zoom-Kapsel.
public struct ZoomStrich: Hashable, Sendable {
    /// Ab der linken Kante der Kapsel.
    public var x: Double
    /// Hier liegt eine der Zahlen.
    public var gross: Bool
}

extension ZoomAnsicht {
    /// Das Lineal beim Ziehen: der Wert in der Mitte, es wandert mit dem Finger. Zehn Striche je Verdopplung.
    public func striche(breite: Double) -> [ZoomStrich] {
        guard anzeige > 0, von > 0, bis >= von, breite > 0 else { return [] }
        let jeStrich = KameraRegel.ziehenJeVerdopplung / 10
        func platz(_ zahl: Double) -> Double { breite / 2 + KameraRegel.ziehenJeVerdopplung * log2(zahl / anzeige) }
        let grosse = stufen.filter { $0.anzeige >= von * 0.99 && $0.anzeige <= bis * 1.01 }.map { platz($0.anzeige) }
        let erster = Int((log2(von) * 10).rounded(.up))
        let letzter = Int((log2(bis) * 10).rounded(.down))
        var alle = grosse.map { ZoomStrich(x: $0, gross: true) }
        if erster <= letzter {
            for zehntel in erster...letzter {
                let x = platz(pow(2, Double(zehntel) / 10))
                if !grosse.contains(where: { abs($0 - x) < jeStrich * 0.6 }) { alle.append(ZoomStrich(x: x, gross: false)) }
            }
        }
        return alle.filter { $0.x >= 0 && $0.x <= breite }.sorted { $0.x < $1.x }
    }

    /// Ist der Zoom zwischen zwei Bewegungen des Fingers an einer der Zahlen vorbei oder darauf gekommen (dann tippt das iPhone kurz)?
    public func ueberStufe(von alt: Double, nach neu: Double) -> Bool {
        guard alt != neu else { return false }
        return stufen.contains { stufe in
            let vorher = alt - stufe.anzeige, nachher = neu - stufe.anzeige
            return abs(vorher) > 0.001 && (abs(nachher) <= 0.001 || (vorher < 0) != (nachher < 0))
        }
    }

    /// Die Zahl unter dem Finger: gleich breite Felder über die ganze Kapsel.
    public func stufe(bei x: Double, breite: Double) -> ZoomStufe? {
        guard !stufen.isEmpty, breite > 0 else { return nil }
        let platz = Int(x / breite * Double(stufen.count))
        return stufen[min(max(platz, 0), stufen.count - 1)]
    }
}

// MARK: - Kamera-Blatt

extension KameraRegler {
    /// So viele Abstände hat das Lineal; jeder zehnte Strich ist groß.
    public static let teile = 40

    /// Gezogen um `weg` Punkte auf einem Lineal der Breite `breite`. Die Helligkeit geht von Strich zu Strich (je 0,1), der Rest stufenlos.
    public func gezogen(von start: Double, weg: Double, breite: Double) -> Double {
        guard breite > 0 else { return start }
        return gerastet(start + weg / breite)
    }

    /// Ein Schritt mit VoiceOver.
    public func schritt(mehr: Bool) -> Double {
        let weite = (art == .korrektur ? 1.0 : 2.0) / Double(Self.teile)
        return gerastet(anteil + (mehr ? weite : -weite))
    }

    /// Der Strich, an dem der Wert steht (wechselt er, tippt das iPhone kurz).
    public static func strich(_ anteil: Double) -> Int { Int((anteil * Double(teile)).rounded()) }

    private func gerastet(_ roh: Double) -> Double {
        let x = min(max(roh, 0), 1)
        return art == .korrektur ? Double(Self.strich(x)) / Double(Self.teile) : x
    }
}

/// Ein Platz in der Wahl einer Zeile mit Automatik.
public enum KameraSegment: Hashable, Sendable {
    case automatisch
    case regler(KameraReglerArt)
}

extension KameraBlattZeile {
    /// „Automatisch | ISO | Zeit“: nur, wenn diese Kamera etwas von Hand kann oder gerade etwas gehalten ist.
    public var segmente: [KameraSegment] {
        guard let automatisch else { return [] }
        let hand = regler.filter { $0.art.vonHand }.map { KameraSegment.regler($0.art) }
        return hand.isEmpty && automatisch.gewaehlt ? [] : [.automatisch] + hand
    }

    /// Welcher Platz gewählt ist. `wunsch` ist der Regler, den man zuletzt angetippt hat. nil: Der Wert ist gehalten (langer Druck im Bild).
    public func segment(wunsch: KameraReglerArt?) -> KameraSegment? {
        if let wunsch, segmente.contains(.regler(wunsch)) { return .regler(wunsch) }
        if automatisch?.gewaehlt == true { return .automatisch }
        return regler.first { $0.art.vonHand && $0.gilt }.map { .regler($0.art) }
    }

    /// Der eine Regler, der offen steht: der gewählte, sonst die Helligkeit.
    public func offenerRegler(wunsch: KameraReglerArt?) -> KameraRegler? {
        if case .regler(let art)? = segment(wunsch: wunsch) { return regler.first { $0.art == art } }
        return regler.first { !$0.art.vonHand }
    }

    /// Nicht mehr so, wie die Kamera es selbst täte (der Wert steht dann in Gelb).
    public var vonHand: Bool { automatisch != nil && wert != KameraRegel.automatischWort }

    /// Was gleich in der Zeile zu wählen ist, höchstens drei Plätze von `angebote`; der Rest steht hinter „…“. Das Gewählte ist immer
    /// dabei, bei der Bildrate zuerst die üblichen.
    public var kurzeWahl: [Int] {
        guard angebote.count > 3 else { return Array(angebote.indices) }
        let ueblich = feld == .bildrate ? ["25", "24", "50", "30"] : []
        let zuerst = ueblich.compactMap { wort in angebote.firstIndex { $0.wort == wort } }
        var wahl: [Int] = [gewaehltIndex]
        for platz in zuerst + Array(angebote.indices) where wahl.count < 3 && !wahl.contains(platz) { wahl.append(platz) }
        return wahl.sorted()
    }

    /// Lässt sich aufklappen: Es gibt einen Regler, eine Wahl mit Automatik oder mehr Werte, als in der Zeile stehen.
    public func aufklappbar(inZeile: Bool) -> Bool {
        guard waehlbar else { return false }
        if inZeile { return kurzeWahl.count < angebote.count }
        return !regler.isEmpty || !segmente.isEmpty || angebote.count > 1
    }
}
