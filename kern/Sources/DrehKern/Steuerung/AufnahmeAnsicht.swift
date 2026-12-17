import Foundation

// Auftrag D5, Punkt 10: die Werte der Aufnahme-Seite (Variante 1 und 2) und der Probe-Seite.
// Die Seite zeigt nur diese Werte und rechnet nichts: welcher Zustand, welche Zeilen des Texts, welche Knöpfe, welche
// Kamera eine Warnung trägt und was die Info-Ansicht je Kamera sagt, kommt fertig aus dem Kern. Jede Regel steht hier einmal.

/// In welchem der drei Zustände die Aufnahme-Seite ist.
public enum AufnahmeZustand: String, Hashable, Sendable, CaseIterable {
    /// Vor dem Take: bereit machen (Countdown, Pause, noch nichts gestartet).
    case vor
    /// Während des Takes: Live-Bild groß, Text wie Songtext, Knöpfe für das Nötige.
    case waehrend
    /// Nach dem Take: behalten (Weiter) oder noch einmal.
    case nach

    /// Der Zustand zu einer Phase der Dreh-Steuerung. Pause zählt als „vor“: Die Kamera ist aus, man macht sich bereit.
    public init(phase: SteuerungsPhase) {
        switch phase {
        case .bereit, .countdown, .pause: self = .vor
        case .aufnahme: self = .waehrend
        case .nachlauf, .fertig, .alleBestaetigen: self = .nach
        }
    }
}

/// Wie eine Zeile des Texts gezeigt wird: die gerade dran ist groß und fett, die davor blass darüber, die danach darunter.
public enum AufnahmeZeilenRolle: String, Hashable, Sendable, CaseIterable {
    case vorher
    case jetzt
    case danach
}

/// Eine Zeile des Texts (Songtext-Stil).
public struct AufnahmeZeile: Hashable, Sendable {
    /// Stelle im Text des Teils, ab 0.
    public var nummer: Int
    public var text: String
    public var rolle: AufnahmeZeilenRolle

    public init(nummer: Int, text: String, rolle: AufnahmeZeilenRolle) {
        self.nummer = nummer
        self.text = text
        self.rolle = rolle
    }
}

/// Die großen runden Knöpfe der Seite. Jeder hat einen Namen für die Kennung, das Wort und das Symbol-Wort der Seite.
public enum AufnahmeKnopf: String, Hashable, Sendable, CaseIterable {
    case start
    case stopp
    case weiter
    case nochmal
    case vonVorn

    /// Das Wort unter dem Knopf (und der Vorlese-Text).
    public var wort: String {
        switch self {
        case .start: return "Start"
        case .stopp: return "Stopp"
        case .weiter: return "Weiter"
        case .nochmal: return "Nochmal"
        case .vonVorn: return "Von vorn"
        }
    }
}

/// Wie eine Kamera als Punkt dasteht (die Seite wählt daraus die Stand-Farbe).
public enum AufnahmeKameraStand: String, Hashable, Sendable, CaseIterable {
    /// Verbunden, nimmt nicht auf.
    case bereit
    /// Nimmt auf.
    case nimmtAuf
    /// Die Kamera ist da, hat aber noch nichts gemeldet.
    case verbindet
    /// Seit 5 s nichts gehört.
    case weg

    public init(_ stand: KopplungsGeraetStand) {
        switch stand {
        case .verbindet: self = .verbindet
        case .bereit: self = .bereit
        case .nimmtAuf: self = .nimmtAuf
        case .nichtErreichbar, .nichtErreichbarNimmtAuf: self = .weg
        }
    }
}

/// Wovor ein Kamera-Punkt warnt.
public enum AufnahmeWarnungArt: String, Hashable, Sendable, CaseIterable {
    case akku
    case speicher
    case hitze
    case verbindung
    /// Ein Fehler, den das Gerät meldet (Speicher voll, Kamera weg).
    case fehler
}

/// Eine Warnung zu einer Kamera. Sie wird nur gezeigt, wenn es sie gibt (das „!“ am Punkt).
public struct AufnahmeWarnung: Hashable, Sendable {
    public var art: AufnahmeWarnungArt
    /// „Akku knapp“, „Speicher knapp“, „Zu heiß“, „Verbindung weg“, „Speicher voll“.
    public var satz: String

    public init(art: AufnahmeWarnungArt, satz: String) {
        self.art = art
        self.satz = satz
    }

    /// Alle Warnungen eines Geräts, in fester Reihenfolge (Verbindung, Fehler, Akku, Speicher, Hitze).
    /// - Parameters:
    ///   - zustand: was das Gerät zuletzt gemeldet hat (nil: nichts gemeldet, dann gibt es nur die Warnung der Verbindung).
    ///   - stand: wie die Kamera als Punkt dasteht.
    /// Die Grenzen sind die der Bereit-Prüfung (`Bereit.akkuMindestProzent`) und der Steuerung (`speicherWarnBytes`).
    public static func pruefen(zustand: GeraetZustand?, stand: AufnahmeKameraStand) -> [AufnahmeWarnung] {
        var liste: [AufnahmeWarnung] = []
        if stand == .weg {
            liste.append(AufnahmeWarnung(art: .verbindung, satz: AufnahmeSaetze.verbindungWeg))
        }
        guard let z = zustand else { return liste }
        if let wort = z.fehler {
            liste.append(AufnahmeWarnung(art: .fehler, satz: AufnahmeSaetze.fehler(wort)))
        }
        if z.akkuProzent < Bereit.akkuMindestProzent && !z.laedt {
            liste.append(AufnahmeWarnung(art: .akku, satz: AufnahmeSaetze.akkuKnapp))
        }
        if z.speicherFreiBytes < SteuerungsEinstellungen().speicherWarnBytes {
            liste.append(AufnahmeWarnung(art: .speicher, satz: AufnahmeSaetze.speicherKnapp))
        }
        if z.hitze == .heiss {
            liste.append(AufnahmeWarnung(art: .hitze, satz: AufnahmeSaetze.zuHeiss))
        }
        return liste
    }
}

/// Eine Kamera als kleiner Punkt (A, B, C) zum Umschalten des Live-Bilds.
public struct AufnahmeKamera: Hashable, Sendable {
    public var buchstabe: KameraBuchstabe
    /// „B nah“.
    public var name: String
    public var stand: AufnahmeKameraStand
    /// Das Live-Bild zeigt diese Kamera.
    public var gewaehlt: Bool
    public var warnungen: [AufnahmeWarnung]

    /// Der Punkt trägt ein „!“, wenn es mindestens eine Warnung gibt.
    public var hatWarnung: Bool { !warnungen.isEmpty }

    /// Der Satz zum Vorlesen („B · nimmt auf · Akku knapp“).
    public var vorlesen: String {
        var teile: [String] = [buchstabe.rawValue, AufnahmeSaetze.standWort(stand)]
        for warnung in warnungen { teile.append(warnung.satz) }
        return teile.joined(separator: " · ")
    }

    public init(buchstabe: KameraBuchstabe, name: String, stand: AufnahmeKameraStand, gewaehlt: Bool,
                warnungen: [AufnahmeWarnung] = []) {
        self.buchstabe = buchstabe
        self.name = name
        self.stand = stand
        self.gewaehlt = gewaehlt
        self.warnungen = warnungen
    }
}

/// Eine Zeile der Info-Ansicht: alle Werte einer Kamera als Text.
public struct AufnahmeInfoZeile: Hashable, Sendable {
    public var buchstabe: KameraBuchstabe
    public var name: String
    /// „82 %“, „82 % · lädt“, „–“ ohne Meldung.
    public var akkuText: String
    /// „reicht 1 h 05“: so lange Aufnahme passt noch in den freien Speicher; „–“ ohne Meldung.
    public var speicherText: String
    /// „normal“, „warm“, „heiß“; „–“ ohne Meldung.
    public var hitzeText: String
    /// „verbunden“, „Regie“, „verbindet“, „nicht erreichbar“.
    public var verbindungText: String
    public var stand: AufnahmeKameraStand
    public var warnungen: [AufnahmeWarnung]

    public init(buchstabe: KameraBuchstabe, name: String, akkuText: String, speicherText: String, hitzeText: String,
                verbindungText: String, stand: AufnahmeKameraStand, warnungen: [AufnahmeWarnung] = []) {
        self.buchstabe = buchstabe
        self.name = name
        self.akkuText = akkuText
        self.speicherText = speicherText
        self.hitzeText = hitzeText
        self.verbindungText = verbindungText
        self.stand = stand
        self.warnungen = warnungen
    }
}

/// Die Sätze der Aufnahme-Seite, an einer Stelle.
public enum AufnahmeSaetze {
    public static let akkuKnapp = "Akku knapp"
    public static let speicherKnapp = "Speicher knapp"
    public static let zuHeiss = "Zu heiß"
    public static let verbindungWeg = "Verbindung weg"
    public static let keinWert = "–"
    public static let verbunden = "verbunden"
    public static let regie = "Regie"
    public static let verbindet = "verbindet"
    public static let nichtErreichbar = "nicht erreichbar"

    /// „Speicher voll“, „Kamera weg“; ein unbekanntes Wort kommt, wie es ist.
    public static func fehler(_ wort: String) -> String {
        let klar = KopplungsSaetze.fehlerText(wort)
        guard let erster = klar.first else { return klar }
        return String(erster).uppercased() + String(klar.dropFirst())
    }

    /// Das Wort zum Stand einer Kamera.
    public static func standWort(_ stand: AufnahmeKameraStand) -> String {
        switch stand {
        case .bereit: return "bereit"
        case .nimmtAuf: return "nimmt auf"
        case .verbindet: return verbindet
        case .weg: return nichtErreichbar
        }
    }

    public static func hitzeWort(_ hitze: Hitze) -> String {
        switch hitze {
        case .normal: return "normal"
        case .warm: return "warm"
        case .heiss: return "heiß"
        }
    }
}

/// Alles, was die Aufnahme-Seite zeigt. Entsteht in `AufnahmeAnsicht.bauen`.
public struct AufnahmeAnsicht: Hashable, Sendable {
    public var zustand: AufnahmeZustand
    /// „Teil 2 · Take 3“ (leer, solange es keinen Teil und keinen Take gibt).
    public var kopf: String
    /// Die Zeit des Takes „m:ss“ (nur während des Takes); vor dem Take der Rest des Countdowns in Sekunden; sonst nil.
    public var zeitText: String?
    /// Die Zeilen des Texts: wenige, um die Stelle herum (Songtext). Leer, wenn der Teil keinen Text hat.
    public var zeilen: [AufnahmeZeile]
    /// Die großen Knöpfe, von links nach rechts.
    public var knoepfe: [AufnahmeKnopf]
    /// Die Kamera-Punkte (die Regie zuerst, dann nach Buchstabe).
    public var kameras: [AufnahmeKamera]
    /// Die Zeilen der Info-Ansicht, in der Reihenfolge der Punkte.
    public var info: [AufnahmeInfoZeile]
    /// „1:30 aufgenommen · 4 Takes in 3 Teilen“ (für den Zustand „nach“).
    public var bilanzText: String

    /// Mindestens eine Kamera warnt: Dann trägt der Info-Knopf wie ihr Punkt ein „!“.
    public var hatWarnung: Bool { kameras.contains { $0.hatWarnung } }

    /// Der eine Knopf, der den Bildschirm trägt (die Seite zeichnet ihn als Hauptknopf): Start, sonst Stopp, sonst Weiter,
    /// sonst der erste. nil nur ohne Knöpfe.
    public var hauptKnopf: AufnahmeKnopf? {
        for knopf in [AufnahmeKnopf.start, .stopp, .weiter] where knoepfe.contains(knopf) { return knopf }
        return knoepfe.first
    }

    /// Die Kamera, deren Bild gezeigt wird.
    public var gewaehlteKamera: AufnahmeKamera? { kameras.first { $0.gewaehlt } }

    public init(zustand: AufnahmeZustand, kopf: String, zeitText: String?, zeilen: [AufnahmeZeile],
                knoepfe: [AufnahmeKnopf], kameras: [AufnahmeKamera], info: [AufnahmeInfoZeile], bilanzText: String) {
        self.zustand = zustand
        self.kopf = kopf
        self.zeitText = zeitText
        self.zeilen = zeilen
        self.knoepfe = knoepfe
        self.kameras = kameras
        self.info = info
        self.bilanzText = bilanzText
    }

    // MARK: Regeln

    /// Wie viele Zeilen vor der gerade gesprochenen stehen bleiben (blass darüber) und wie viele danach folgen.
    public static let zeilenDavor = 1
    public static let zeilenDanach = 2

    /// „Teil 2 · Take 3“; ohne Teil „Take 3“, ohne Take „Teil 2“, ohne beides leer.
    public static func kopfText(teilNummer: Int?, takeNummer: Int?) -> String {
        var teile: [String] = []
        if let teil = teilNummer { teile.append("Teil " + String(teil)) }
        if let take = takeNummer { teile.append("Take " + String(take)) }
        return teile.joined(separator: " · ")
    }

    /// Die Zeilen des Songtexts: die gerade dran ist `jetzt`, bis zu `davor` Zeilen davor sind `vorher`, bis zu `danach`
    /// Zeilen danach sind `danach`. Ohne gerade Zeile (`aktuell` nil oder außerhalb) stehen die ersten Zeilen als `danach` da.
    public static func zeilen(saetze: [String], aktuell: Int?, davor: Int = AufnahmeAnsicht.zeilenDavor,
                              danach: Int = AufnahmeAnsicht.zeilenDanach) -> [AufnahmeZeile] {
        guard !saetze.isEmpty else { return [] }
        let breite = max(0, davor) + max(0, danach) + 1
        guard let jetzt = aktuell, jetzt >= 0, jetzt < saetze.count else {
            var liste: [AufnahmeZeile] = []
            for nummer in 0..<min(breite, saetze.count) {
                liste.append(AufnahmeZeile(nummer: nummer, text: saetze[nummer], rolle: .danach))
            }
            return liste
        }
        let von = max(0, jetzt - max(0, davor))
        let bis = min(saetze.count - 1, jetzt + max(0, danach))
        var liste: [AufnahmeZeile] = []
        for nummer in von...bis {
            let rolle: AufnahmeZeilenRolle = nummer < jetzt ? .vorher : (nummer == jetzt ? .jetzt : .danach)
            liste.append(AufnahmeZeile(nummer: nummer, text: saetze[nummer], rolle: rolle))
        }
        return liste
    }

    /// Welche Knöpfe in welcher Lage stehen. „Von vorn“ nur, wenn die Steuerung es erlaubt (`vonVornMoeglich`).
    public static func knoepfe(phase: SteuerungsPhase, vonVornMoeglich: Bool) -> [AufnahmeKnopf] {
        switch phase {
        case .bereit, .pause:
            return [.start]
        case .countdown:
            return [.stopp]
        case .aufnahme:
            if vonVornMoeglich { return [.vonVorn, .nochmal, .stopp, .weiter] }
            return [.nochmal, .stopp, .weiter]
        case .nachlauf:
            return [.nochmal, .weiter]
        case .fertig, .alleBestaetigen:
            return [.nochmal]
        }
    }

    /// Der Punkt einer Kamera mit ihren Warnungen.
    static func kamera(_ geraet: AufnahmeGeraet, gewaehlt: Bool) -> AufnahmeKamera {
        let warnungen = AufnahmeWarnung.pruefen(zustand: geraet.zustand, stand: geraet.stand)
        return AufnahmeKamera(buchstabe: geraet.buchstabe, name: geraet.name, stand: geraet.stand, gewaehlt: gewaehlt,
                              warnungen: warnungen)
    }

    /// Die Zeile der Info-Ansicht zu einer Kamera.
    static func infoZeile(_ geraet: AufnahmeGeraet, kamera: AufnahmeKamera) -> AufnahmeInfoZeile {
        var akku = AufnahmeSaetze.keinWert
        var speicher = AufnahmeSaetze.keinWert
        var hitze = AufnahmeSaetze.keinWert
        if let z = geraet.zustand {
            akku = String(z.akkuProzent) + " %" + (z.laedt ? " · lädt" : "")
            speicher = "reicht " + Bereit.dauerText(minuten: z.reichtMinuten)
            hitze = AufnahmeSaetze.hitzeWort(z.hitze)
        }
        let verbindung: String
        switch geraet.stand {
        case .weg: verbindung = AufnahmeSaetze.nichtErreichbar
        case .verbindet: verbindung = AufnahmeSaetze.verbindet
        case .bereit, .nimmtAuf: verbindung = geraet.istRegie ? AufnahmeSaetze.regie : AufnahmeSaetze.verbunden
        }
        return AufnahmeInfoZeile(buchstabe: geraet.buchstabe, name: geraet.name, akkuText: akku, speicherText: speicher,
                                 hitzeText: hitze, verbindungText: verbindung, stand: geraet.stand,
                                 warnungen: kamera.warnungen)
    }

    /// Baut die Ansicht aus den Werten der Kopplungs-Steuerung (Regie mit einer oder mehreren Kameras).
    /// - Parameters:
    ///   - saetze: die Sätze des Teils, der dran ist (leer bei Stichworten, Handlung, Teilen ohne Text).
    ///   - gewaehlt: Buchstabe der Kamera, deren Bild gezeigt wird; nil = die, die das Live-Bild als gewählt meldet, sonst die Regie.
    public static func bauen(kopplung: KopplungsAnsicht, saetze: [String], gewaehlt: KameraBuchstabe? = nil) -> AufnahmeAnsicht {
        let drehen = kopplung.drehen
        return bauen(
            phase: drehen.phase, teilNummer: drehen.teilNummer, takeNummer: drehen.takeNummer, zeitText: drehen.zeitText,
            countdownRestMs: drehen.countdownRestMs, satz: drehen.satz, saetze: saetze,
            vonVornMoeglich: drehen.vonVornMoeglich, bilanzText: drehen.bilanzText,
            geraete: kopplung.geraete.map { AufnahmeGeraet($0) }, gewaehlt: gewaehlt)
    }

    /// Baut die Ansicht aus einzelnen Werten (ein iPhone allein, die Probe-Seite, Beispiele). Die Regeln stehen nur hier.
    public static func bauen(phase: SteuerungsPhase, teilNummer: Int?, takeNummer: Int?, zeitText: String,
                             countdownRestMs: Int?, satz: Int?, saetze: [String], vonVornMoeglich: Bool, bilanzText: String,
                             geraete: [AufnahmeGeraet], gewaehlt: KameraBuchstabe? = nil) -> AufnahmeAnsicht {
        let zustand = AufnahmeZustand(phase: phase)
        let wahl = gewaehltBuchstabe(geraete, wunsch: gewaehlt)
        var kameras: [AufnahmeKamera] = []
        var info: [AufnahmeInfoZeile] = []
        for geraet in geraete {
            let punkt = kamera(geraet, gewaehlt: geraet.buchstabe == wahl)
            kameras.append(punkt)
            info.append(infoZeile(geraet, kamera: punkt))
        }
        var zeit: String?
        switch zustand {
        case .waehrend: zeit = zeitText
        case .vor:
            if let rest = countdownRestMs { zeit = String(max(0, (rest + 999) / 1000)) }
        case .nach: zeit = nil
        }
        let teilSaetze = zustand == .nach ? [] : saetze
        return AufnahmeAnsicht(
            zustand: zustand,
            kopf: kopfText(teilNummer: teilNummer, takeNummer: takeNummer),
            zeitText: zeit,
            zeilen: zeilen(saetze: teilSaetze, aktuell: satz),
            knoepfe: knoepfe(phase: phase, vonVornMoeglich: vonVornMoeglich),
            kameras: kameras,
            info: info,
            bilanzText: bilanzText)
    }

    /// Welcher Buchstabe gewählt ist: der Wunsch, wenn es das Gerät gibt; sonst das Gerät, dessen Live-Bild gewählt ist; sonst die Regie.
    static func gewaehltBuchstabe(_ geraete: [AufnahmeGeraet], wunsch: KameraBuchstabe?) -> KameraBuchstabe? {
        if let wunsch, geraete.contains(where: { $0.buchstabe == wunsch }) { return wunsch }
        if let mitBild = geraete.first(where: { $0.bildGewaehlt }) { return mitBild.buchstabe }
        return geraete.first(where: { $0.istRegie })?.buchstabe ?? geraete.first?.buchstabe
    }
}

/// Ein Gerät, so wie die Aufnahme-Seite es braucht. Entsteht aus einem `KopplungsGeraet` (mehrere Geräte) oder von Hand
/// (ein iPhone allein, die Probe-Seite, Beispiele).
public struct AufnahmeGeraet: Hashable, Sendable {
    public var buchstabe: KameraBuchstabe
    /// „B nah“.
    public var name: String
    public var istRegie: Bool
    public var stand: AufnahmeKameraStand
    /// Letzter Zustand (Akku, Speicher, Hitze …); nil, solange keiner gemeldet wurde.
    public var zustand: GeraetZustand?
    /// Das Live-Bild zeigt dieses Gerät, sagt die Kopplung.
    public var bildGewaehlt: Bool

    public init(buchstabe: KameraBuchstabe, name: String, istRegie: Bool, stand: AufnahmeKameraStand,
                zustand: GeraetZustand?, bildGewaehlt: Bool = false) {
        self.buchstabe = buchstabe
        self.name = name
        self.istRegie = istRegie
        self.stand = stand
        self.zustand = zustand
        self.bildGewaehlt = bildGewaehlt
    }

    public init(_ geraet: KopplungsGeraet) {
        self.init(buchstabe: geraet.buchstabe, name: geraet.name, istRegie: geraet.istRegie,
                  stand: AufnahmeKameraStand(geraet.stand), zustand: geraet.zustand,
                  bildGewaehlt: geraet.bild?.gewaehlt == true)
    }
}
