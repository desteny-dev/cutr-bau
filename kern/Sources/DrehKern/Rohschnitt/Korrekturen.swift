import Foundation

// Auftrag S24: was die Seiten zum Korrigieren brauchen (Klartext, wählbare Kameras, Takes, nächster Rand).
// Die Seiten rechnen nichts selbst; alles hier.

/// Eine Korrektur eines Teils mit ihrem Satz für die Liste.
public struct KorrekturZeile: Hashable, Sendable {
    public var korrektur: Korrektur
    /// Klartext, z. B. „Kamera C“, „Ende 0,5 s früher“, „B-Roll: Stempel-Detail“.
    public var text: String
    /// false = eine neuere Korrektur derselben Art (bei Overlay-Text: derselben Zugabe) gilt statt dieser.
    public var gilt: Bool

    public init(korrektur: Korrektur, text: String, gilt: Bool) {
        self.korrektur = korrektur
        self.text = text
        self.gilt = gilt
    }
}

/// Eine Kamera zur Wahl für ein Stück.
public struct KameraWahl: Hashable, Sendable {
    public var buchstabe: KameraBuchstabe
    /// Hat diese Kamera das Stück aufgenommen? Ohne Bild ist sie nicht wählbar.
    public var hatBild: Bool
    /// Ist sie jetzt gewählt?
    public var gewaehlt: Bool

    public init(buchstabe: KameraBuchstabe, hatBild: Bool, gewaehlt: Bool) {
        self.buchstabe = buchstabe
        self.hatBild = hatBild
        self.gewaehlt = gewaehlt
    }
}

/// Ein Take eines Teils zur Wahl.
public struct TakeWahl: Hashable, Sendable {
    public var drehId: Kennung
    /// Nummer je Teil über alle Drehs (wie `Take.nummer`).
    public var nummer: Int
    public var dauerMs: Int
    public var urteil: TakeUrteil?
    /// Ist er jetzt im Rohschnitt?
    public var gewaehlt: Bool

    public init(drehId: Kennung, nummer: Int, dauerMs: Int, urteil: TakeUrteil?, gewaehlt: Bool) {
        self.drehId = drehId
        self.nummer = nummer
        self.dauerMs = dauerMs
        self.urteil = urteil
        self.gewaehlt = gewaehlt
    }
}

/// Welcher Rand eines Stücks.
public enum RandSeite: String, Hashable, Sendable, CaseIterable {
    case anfang
    case ende
}

/// Ein Rand eines Stücks im Film (zum Verschieben mit einer Schnitt-Korrektur).
public struct Rand: Hashable, Sendable {
    public var teilId: Kennung
    public var seite: RandSeite
    /// Stelle im Film (ms ab 0).
    public var filmMs: Int
    /// z. B. „Ende von Teil 5“ (Nummer im ganzen Plan ab 1).
    public var text: String

    public init(teilId: Kennung, seite: RandSeite, filmMs: Int, text: String) {
        self.teilId = teilId
        self.seite = seite
        self.filmMs = filmMs
        self.text = text
    }
}

/// Hilfen für das Korrigieren des Rohschnitts.
public enum SchnittKorrekturen {
    // MARK: Klartext

    /// Der Satz zu einer Korrektur. `material` für die Namen von B-Roll und Sounds (fehlt einer: nur die Art).
    public static func klartext(_ k: Korrektur, material: [Material] = []) -> String {
        func materialName(_ id: Kennung?) -> String? {
            guard let id else { return nil }
            return material.first { $0.id == id }?.name
        }
        switch k.art {
        case .kamera:
            return "Kamera " + (k.kamera?.rawValue ?? "?")
        case .take:
            return "Take " + (k.takeNummer.map { String($0) } ?? "?")
        case .schnitt:
            var teile: [String] = []
            if let a = k.anfangMs, a != 0 { teile.append("Anfang " + verschiebung(a)) }
            if let z = k.endeMs, z != 0 { teile.append("Ende " + verschiebung(z)) }
            return teile.isEmpty ? "Schnitt wie vorher" : teile.joined(separator: ", ")
        case .overlayText:
            return "Overlay: „" + (k.text ?? "") + "“"
        case .bRoll:
            if k.aktion == .entfernen { return "B-Roll entfernt" }
            return materialName(k.materialId).map { "B-Roll: " + $0 } ?? "B-Roll"
        case .sound:
            return materialName(k.materialId).map { "Sound: " + $0 } ?? "Sound"
        case .effekt:
            return "Effekt: " + (k.name ?? "")
        case .uebergang:
            return "Übergang: " + (k.name ?? "")
        case .kritzelei:
            return "Kritzelei"
        case .auslassen:
            switch k.zustand {
            case .vorschlag?: return "Stelle raus (Vorschlag)"
            case .abgelehnt?: return "Stelle bleibt"
            case .gilt?, nil: return "Stelle raus"
            }
        case .trennen:
            return "Getrennt"
        case .entfernen:
            return "Stück entfernt"
        case .rand:
            return "Kante gezogen"
        case .ton:
            return k.stumm == true ? "Ton stumm" : "Lautstärke " + String(k.lautstaerke ?? 100) + " %"
        }
    }

    /// „0,5 s früher“, „1 s später“ (negativ = früher).
    static func verschiebung(_ ms: Int) -> String {
        sekunden(abs(ms)) + (ms < 0 ? " früher" : " später")
    }

    /// „0,5 s“, „1 s“, „1,5 s“ (auf Zehntel abgeschnitten).
    static func sekunden(_ ms: Int) -> String {
        let ganz = ms / 1000
        let zehntel = ms % 1000 / 100
        return zehntel == 0 ? "\(ganz) s" : "\(ganz),\(zehntel) s"
    }

    /// Die Korrekturen eines Teils (ohne zurückgenommene), zuerst angelegt zuerst, mit Klartext.
    public static func zeilen(teil: Kennung, in dokument: SchnittDokument, material: [Material] = []) -> [KorrekturZeile] {
        let alle = dokument.wirksameKorrekturen.filter { $0.teilId == teil && $0.art != .auslassen }
        return alle.enumerated().map { paar -> KorrekturZeile in
            let (i, k) = paar
            let spaeter = alle[(i + 1)...]
            let ueberholt: Bool
            switch k.art {
            case .kamera, .take, .schnitt:
                ueberholt = spaeter.contains { $0.art == k.art }
            case .uebergang, .ton, .rand:
                ueberholt = spaeter.contains { $0.art == k.art && $0.stueckId == k.stueckId }
            case .overlayText:
                ueberholt = spaeter.contains { $0.art == .overlayText && $0.dazuId == k.dazuId }
            case .bRoll, .sound, .effekt, .kritzelei, .auslassen, .trennen, .entfernen:
                ueberholt = false
            }
            return KorrekturZeile(korrektur: k, text: klartext(k, material: material), gilt: !ueberholt)
        }
    }

    // MARK: Kameras und Takes

    /// Die Kameras, die es bei diesem Video gibt (A bis D, je einmal), mit „hat Bild“ für dieses Stück.
    public static func kameras(stueck: RohschnittStueck, geraete: [Geraet]) -> [KameraWahl] {
        let da = Set(geraete.map(\.buchstabe))
        let mitBild = Set(stueck.bild.map(\.kamera))
        return KameraBuchstabe.allCases.filter { da.contains($0) }.map { b in
            KameraWahl(buchstabe: b,
                       hatBild: mitBild.contains(b) || (b == stueck.kamera.buchstabe && stueck.kamera.geraetId != nil),
                       gewaehlt: b == stueck.kamera.buchstabe)
        }
    }

    /// Alle Takes eines Teils über alle Drehs (älteste zuerst), mit dem, der jetzt im Rohschnitt ist.
    public static func takes(teil: Kennung, drehs: [DrehMitEreignissen], rohschnitt: Rohschnitt) -> [TakeWahl] {
        let jetzt = rohschnitt.stuecke.first { $0.teilId == teil }?.take
        let takes = TakeAbleitung.teile(drehs, teilIds: [teil]).first?.takes ?? []
        return takes.map { t in
            TakeWahl(drehId: t.drehId, nummer: t.nummer, dauerMs: t.dauerMs, urteil: t.urteil,
                     gewaehlt: jetzt?.drehId == t.drehId && jetzt?.nummer == t.nummer)
        }
    }

    // MARK: Nächster Rand

    /// Der Rand (Anfang oder Ende eines Stücks), der einer Stelle im Film am nächsten liegt – im Stück an dieser
    /// Stelle. Genau in der Mitte: der Anfang. Ohne Stücke: `nil`.
    public static func naechsterRand(filmMs: Int, rohschnitt: Rohschnitt, plan: Plan) -> Rand? {
        guard let letztes = rohschnitt.stuecke.last else { return nil }
        let stueck = rohschnitt.stuecke.first(where: { filmMs >= $0.filmVonMs && filmMs < $0.filmBisMs })
            ?? (filmMs < 0 ? rohschnitt.stuecke[0] : letztes)
        let seite: RandSeite = filmMs - stueck.filmVonMs <= stueck.filmBisMs - filmMs ? .anfang : .ende
        let nummer = (plan.alleTeile.firstIndex(where: { $0.id == stueck.teilId }) ?? 0) + 1
        return Rand(teilId: stueck.teilId, seite: seite,
                    filmMs: seite == .anfang ? stueck.filmVonMs : stueck.filmBisMs,
                    text: (seite == .anfang ? "Anfang" : "Ende") + " von Teil \(nummer)")
    }

    // MARK: Abgleich

    /// Der Schritt, der eine Korrektur speichert: Gibt es noch kein Schnitt-Dokument, legt er es mit ihr an.
    public static func schritt(_ korrektur: Korrektur, video: Kennung, vorhanden: SchnittDokument?,
                               neueKennung: Kennung = Kennung(), id: Kennung = Kennung()) -> Schritt {
        guard vorhanden != nil else {
            return Schritt(id: id, .schnittAnlegen(SchnittDokument.neu(video: video, id: neueKennung).mitKorrektur(korrektur)))
        }
        return Schritt(id: id, .korrekturHinzufuegen(video: video, korrektur: korrektur))
    }

    /// Der Schritt für „Rückgängig“: nimmt die zuletzt angelegte Korrektur zurück. Ohne Korrektur: `nil`.
    public static func rueckgaengig(_ dokument: SchnittDokument, id: Kennung = Kennung()) -> Schritt? {
        guard let letzte = dokument.letzteKorrektur else { return nil }
        return Schritt(id: id, .korrekturZuruecknehmen(video: dokument.videoId, korrektur: letzte.id))
    }
}
