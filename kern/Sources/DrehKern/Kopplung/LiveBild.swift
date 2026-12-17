import Foundation

// Auftrag VK9: das Live-Bild im Kern. Jonathan steht vor Kamera B und sieht auf der Regie, was B sieht.
// Das Bild ist nur zur Kontrolle: Es darf die Aufnahme, die Befehle und den Uhr-Abgleich nie stören.
//
// Technik (BESCHLOSSEN.md, VK9): Das Live-Bild besteht aus einzelnen JPEG-Bildern (`standbild`), nicht aus einem vom Chip
// kodierten Strom. Jedes Bild steht für sich und darf ohne Folgen ausgelassen werden; die Regie braucht keinen Dekodierer.
// Die Bilder gehen über den zweiten Weg der Leitung (`Leitung.bildSenden`, `Strecke.bilder`), nie über den geordneten Weg der
// Befehle. Es gibt keine Warteschlange für Bilder: Ist der Weg belegt oder wartet eine wichtige Nachricht, ist das Bild weg.
//
// Alle Zahlen und Sätze stehen hier, an einer Stelle (`LiveBildRegeln`, `LiveBildSaetze`). Die Kamera-Seite (`LiveBildKamera`)
// führt der `KameraAblauf`, die Regie-Seite rechnet `LiveBildRegeln.stand` für jede Kamera.

/// Wie viel Live-Bild eine Kamera liefert.
public enum LiveStufe: String, Codable, Hashable, Sendable, CaseIterable {
    /// 480 Punkte breit, 12 Bilder je Sekunde.
    case normal
    /// 320 Punkte breit, 6 Bilder je Sekunde (die Verbindung trägt das normale Bild nicht).
    case sparsam
    /// Ein Standbild je Sekunde (bei Hitze alle 5 s); kein Live-Bild.
    case nurStandbild = "nur_standbild"
    /// Gar kein Bild.
    case aus

    /// Gehört zum Live-Bild (nicht nur Standbild).
    public var istLive: Bool { self == .normal || self == .sparsam }
}

/// Warum eine Kamera das Live-Bild bremst oder abschaltet.
public enum LiveGrund: String, Codable, Hashable, Sendable, CaseIterable {
    case hitze
    case akku
}

/// Die Regeln des Live-Bilds (Auftrag VK9). Zahlen sind geschätzt und werden nach T2b nachgestellt; sie stehen nur hier.
public enum LiveBildRegeln {
    /// Breite des Live-Bilds in Punkten (Stufe normal; auch die der Standbilder).
    public static let breite = 480
    /// Bilder je Sekunde (Stufe normal).
    public static let bilderJeSekunde = 12
    /// Größer darf ein Bild nicht sein (Bytes); größere werden nicht gesendet.
    public static let hoechstBytes = 30_000
    /// Abstand der Standbilder in der Stufe „nur Standbild“ und bei Kameras, die nicht gewählt sind.
    public static let standbildAlleMs = 1_000
    /// Ab diesem Alter (ms) gilt ein Bild als verzögert.
    public static let verzoegertAbMs = 1_000
    /// Seit so vielen ms kein neues Bild: Das Bild „steht“.
    public static let stehtAbMs = 3_000
    /// Stufe sparsam.
    public static let sparsamBreite = 320
    public static let sparsamBilderJeSekunde = 6
    /// Bei Hitze („heiß“) kommt nur alle 5 s ein Standbild.
    public static let hitzeStandbildAlleMs = 5_000
    /// Werden in diesem Zeitraum mehr als die Hälfte der Live-Bilder ausgelassen, geht die Kamera auf sparsam …
    public static let auslassFensterMs = 5_000
    /// … aber nur, wenn es in dem Zeitraum mindestens so viele Bilder gab.
    public static let auslassMindestBilder = 4
    /// Ohne Auslassen so lange (ms): zurück auf normal.
    public static let ruhigZurueckMs = 10_000
    /// Unter diesem Akku-Stand (in Prozent) ohne Ladekabel: kein Bild mehr.
    public static let akkuMindestProzent = 10
    /// Die Meldung „stärker verkleinern“ geht höchstens so oft an die App (ms).
    public static let verkleinernMeldungAlleMs = 1_000

    public static func breite(_ stufe: LiveStufe) -> Int {
        switch stufe {
        case .normal, .nurStandbild: return breite
        case .sparsam: return sparsamBreite
        case .aus: return 0
        }
    }

    /// Kleinster Abstand zwischen zwei Bildern in dieser Stufe (ms); nil = es kommen keine Bilder.
    public static func abstandMs(_ stufe: LiveStufe, grund: LiveGrund?) -> Int? {
        switch stufe {
        case .normal: return 1000 / bilderJeSekunde
        case .sparsam: return 1000 / sparsamBilderJeSekunde
        case .nurStandbild: return grund == .hitze ? hitzeStandbildAlleMs : standbildAlleMs
        case .aus: return nil
        }
    }

    /// Die Stufe, die zu Wunsch, Verbindung, Hitze und Akku passt.
    /// - Hitze „heiß“ → nur Standbild (alle 5 s). Hitze-Fehler (die Kamera gab auf: kritisch) oder Akku unter 10 % ohne
    ///   Ladekabel → aus. Sonst: Live-Bild gewünscht → sparsam oder normal, sonst nur Standbild.
    public static func stufe(wunsch: Bool, sparsam: Bool, hitze: Hitze, fehler: String?, akkuProzent: Int,
                             laedt: Bool) -> (stufe: LiveStufe, grund: LiveGrund?) {
        if fehler == KameraFehler.hitze.rawValue { return (.aus, .hitze) }
        if akkuProzent < akkuMindestProzent, !laedt { return (.aus, .akku) }
        if hitze == .heiss { return (.nurStandbild, .hitze) }
        if wunsch { return (sparsam ? .sparsam : .normal, nil) }
        return (.nurStandbild, nil)
    }

    // MARK: Regie

    /// Der Bild-Zustand einer Kamera aus Sicht der Regie.
    public static func stand(_ lage: LiveBildLage, jetztMs: Int) -> LiveBildStand {
        let stufe = lage.zustand?.liveStufe ?? .nurStandbild
        func ergebnis(_ zustand: LiveBildZustand, grund: LiveKeinBildGrund? = nil, satz: String? = nil) -> LiveBildStand {
            LiveBildStand(zustand: zustand, grund: grund, satz: satz, stufe: stufe, gewaehlt: lage.gewaehlt,
                          alterMs: lage.alterMs, nummer: lage.nummer)
        }
        func keinBild(_ grund: LiveKeinBildGrund) -> LiveBildStand {
            ergebnis(.keinBild, grund: grund, satz: LiveBildSaetze.keinBild(grund, lage.buchstabe))
        }
        guard lage.da else { return keinBild(.nichtVerbunden) }
        guard lage.gewaehlt else {
            return lage.letztesBildMs == nil ? ergebnis(.keinBild, grund: .wartet) : ergebnis(.standbild)
        }
        if let g = lage.zustand?.liveGrund { return keinBild(g == .hitze ? .hitze : .akku) }
        guard let letztes = lage.letztesBildMs else {
            if let seit = lage.liveSeitMs, jetztMs - seit >= stehtAbMs { return keinBild(.kommtNicht) }
            return ergebnis(.keinBild, grund: .wartet)
        }
        let still = max(0, jetztMs - letztes)
        if still >= stehtAbMs {
            return ergebnis(.steht, satz: LiveBildSaetze.steht(lage.buchstabe, sekunden: still / 1000))
        }
        if let alter = lage.alterMs, alter > verzoegertAbMs { return ergebnis(.verzoegert) }
        return ergebnis(.live)
    }
}

/// Was die Regie über eine Kamera und ihr Bild weiß (Eingang für `LiveBildRegeln.stand`).
public struct LiveBildLage: Hashable, Sendable {
    public var buchstabe: KameraBuchstabe
    /// Die Kamera ist die gewählte (die Live-Bild liefern soll).
    public var gewaehlt: Bool
    /// Die Kamera ist erreichbar (nicht 5 s still).
    public var da: Bool
    /// Letzter Zustand der Kamera (mit `liveStufe` und `liveGrund`).
    public var zustand: GeraetZustand?
    /// Regie-Uhr, als das letzte Bild ankam; nil = noch keins.
    public var letztesBildMs: Int?
    /// Alter des letzten Bilds beim Ankommen; nil, wenn es kein `aufnahme_ms` trug oder die Uhr nicht gemessen ist.
    public var alterMs: Int?
    /// Nummer des letzten Bilds.
    public var nummer: Int?
    /// Regie-Uhr, seit die Kamera `live_an` bekam; nil = noch nicht.
    public var liveSeitMs: Int?

    public init(buchstabe: KameraBuchstabe, gewaehlt: Bool, da: Bool, zustand: GeraetZustand?, letztesBildMs: Int?,
                alterMs: Int?, nummer: Int?, liveSeitMs: Int?) {
        self.buchstabe = buchstabe
        self.gewaehlt = gewaehlt
        self.da = da
        self.zustand = zustand
        self.letztesBildMs = letztesBildMs
        self.alterMs = alterMs
        self.nummer = nummer
        self.liveSeitMs = liveSeitMs
    }
}

/// Der Zustand des Bilds einer Kamera.
public enum LiveBildZustand: String, Hashable, Sendable, CaseIterable {
    /// Das Live-Bild kommt frisch.
    case live
    /// Das Live-Bild kommt, ist aber über 1 s alt.
    case verzoegert
    /// Seit 3 s kein neues Bild.
    case steht
    /// Kein Bild; der Grund steht in `LiveBildStand.grund`.
    case keinBild
    /// Kamera, die nicht gewählt ist: ein Standbild je Sekunde.
    case standbild
}

/// Warum kein Bild da ist.
public enum LiveKeinBildGrund: String, Hashable, Sendable, CaseIterable {
    case hitze
    case akku
    case nichtVerbunden
    /// Die Kamera sollte Bilder schicken, aber es kommt keins an (z. B. die Leitung hat keinen Bild-Weg).
    case kommtNicht
    /// Es ist noch zu früh, das zu sagen; kein Satz.
    case wartet
}

/// Bild-Zustand, Satz, Stufe und „ist gewählt“ je Kamera, so wie die Seite sie zeigt.
public struct LiveBildStand: Hashable, Sendable {
    public var zustand: LiveBildZustand
    public var grund: LiveKeinBildGrund?
    /// Der Satz für den Nutzer („Bild von B steht seit 5 s.“, „kein Live-Bild: B ist zu heiß.“); nil = nichts zu sagen.
    public var satz: String?
    /// Die Stufe, die die Kamera meldet (ohne Meldung: nur Standbild).
    public var stufe: LiveStufe
    public var gewaehlt: Bool
    /// Alter des letzten Bilds beim Ankommen (ms); nil = unbekannt.
    public var alterMs: Int?
    public var nummer: Int?

    public init(zustand: LiveBildZustand, grund: LiveKeinBildGrund?, satz: String?, stufe: LiveStufe, gewaehlt: Bool,
                alterMs: Int?, nummer: Int?) {
        self.zustand = zustand
        self.grund = grund
        self.satz = satz
        self.stufe = stufe
        self.gewaehlt = gewaehlt
        self.alterMs = alterMs
        self.nummer = nummer
    }

    /// Vor dem ersten Gerät: kein Bild, nichts zu sagen.
    public static let leer = LiveBildStand(zustand: .keinBild, grund: .wartet, satz: nil, stufe: .nurStandbild,
                                           gewaehlt: false, alterMs: nil, nummer: nil)
}

/// Die Sätze des Live-Bilds, an einer Stelle.
public enum LiveBildSaetze {
    /// „Bild von B steht seit 5 s.“
    public static func steht(_ b: KameraBuchstabe, sekunden: Int) -> String {
        "Bild von \(b.rawValue) steht seit \(sekunden) s."
    }

    /// Der Grund allein: „B ist zu heiß.“, „Akku von B ist fast leer.“, „B ist nicht verbunden.“
    public static func grund(_ g: LiveKeinBildGrund, _ b: KameraBuchstabe) -> String? {
        switch g {
        case .hitze: return "\(b.rawValue) ist zu heiß."
        case .akku: return "Akku von \(b.rawValue) ist fast leer."
        case .nichtVerbunden: return "\(b.rawValue) ist nicht verbunden."
        case .kommtNicht: return "Von \(b.rawValue) kommt kein Bild."
        case .wartet: return nil
        }
    }

    /// Der Satz zu „kein Bild“: „kein Live-Bild: B ist zu heiß.“; nil, solange es zu früh ist.
    public static func keinBild(_ g: LiveKeinBildGrund, _ b: KameraBuchstabe) -> String? {
        grund(g, b).map { "kein Live-Bild: " + $0 }
    }
}

// MARK: - Kamera-Seite

/// Was die App der Kamera-Seite aufträgt: „Bilder liefern, Stufe …“. Kommt aus `KameraAufgabe.liveBild`.
public struct LiveAuftrag: Hashable, Sendable {
    public var stufe: LiveStufe
    /// Warum die Stufe gebremst ist (Hitze, Akku); nil = nichts bremst.
    public var grund: LiveGrund?
    /// So breit soll jedes Bild sein (Punkte); 0 bei „aus“.
    public var breite: Int
    /// Kleinster Abstand zwischen zwei Bildern (ms); nil bei „aus“. Die App darf öfter liefern; der Kern lässt überzählige weg.
    public var abstandMs: Int?
    /// Mehr Bytes darf ein Bild nicht haben.
    public var hoechstBytes: Int
    /// Ein Bild war zu groß: stärker verkleinern (kleinere Breite oder stärker komprimieren).
    public var staerkerVerkleinern: Bool

    /// Live-Bild an (normal oder sparsam).
    public var an: Bool { stufe.istLive }

    public init(stufe: LiveStufe, grund: LiveGrund? = nil, staerkerVerkleinern: Bool = false) {
        self.stufe = stufe
        self.grund = grund
        self.breite = LiveBildRegeln.breite(stufe)
        self.abstandMs = LiveBildRegeln.abstandMs(stufe, grund: grund)
        self.hoechstBytes = LiveBildRegeln.hoechstBytes
        self.staerkerVerkleinern = staerkerVerkleinern
    }
}

/// Was der Kern mit einem fertigen Bild der App tut.
public enum LiveBildEntscheid: Hashable, Sendable {
    /// Senden (mit diesen Angaben im `standbild`).
    case senden(Standbild)
    /// Weglassen (zu früh nach dem vorigen Bild, oder es kommen in dieser Stufe keine).
    case nichts
    /// Zu groß: nicht senden, die App soll stärker verkleinern.
    case zuGross
}

/// Die Kamera-Seite des Live-Bilds: Stufe, Nummer, Auslassen. Reine Rechnung, ohne Zeitschleife: Der `KameraAblauf` ruft sie mit
/// der Zeit seiner Uhr.
public struct LiveBildKamera: Hashable, Sendable {
    struct Versuch: Hashable, Sendable {
        let ms: Int
        var ausgelassen: Bool
    }

    /// Die Regie wünscht Live-Bild (`live_an`).
    public private(set) var wunsch = false
    public private(set) var stufe: LiveStufe = .nurStandbild
    public private(set) var grund: LiveGrund?
    public private(set) var staerkerVerkleinern = false
    public private(set) var zaehler = LiveBildZaehler()
    var sparsam = false
    var sparsamSeitMs = 0
    var naechsteNummer = 1
    var letzteBildMs: Int?
    var versuche: [Versuch] = []
    var letzterVersuchLive = false
    var letzteBytes = 0
    var fensterAbMs: Int?
    var letzteAuslassungMs: Int?
    var letzteVerkleinernMs: Int?
    var stufeSeitMs: Int?

    public init() {}

    /// Der Auftrag an die App für die jetzige Stufe.
    public var auftrag: LiveAuftrag {
        LiveAuftrag(stufe: stufe, grund: grund, staerkerVerkleinern: staerkerVerkleinern)
    }

    /// Was die Kamera im `zustand` meldet: nichts, solange nie Live-Bild verlangt wurde und nichts bremst.
    public var meldung: (stufe: LiveStufe, grund: LiveGrund?)? {
        guard wunsch || grund != nil || stufe != .nurStandbild else { return nil }
        return (stufe, grund)
    }

    public mutating func wunschSetzen(_ an: Bool) {
        if an != wunsch { sparsam = false }
        wunsch = an
    }

    /// Prüft Wunsch, Auslassen, Hitze und Akku neu. Gibt den Auftrag zurück, wenn er der App neu gesagt werden muss
    /// (die Stufe hat sich geändert, oder `erzwingen`).
    public mutating func bewerten(jetztMs: Int, werte: GeraetZustand, fehler: String?, erzwingen: Bool = false) -> LiveAuftrag? {
        if stufeSeitMs == nil { stufeSeitMs = jetztMs }
        if !wunsch { sparsam = false }
        if sparsam, jetztMs - max(letzteAuslassungMs ?? 0, sparsamSeitMs) >= LiveBildRegeln.ruhigZurueckMs { sparsam = false }
        if stufe == .normal, !sparsam, zuVielAusgelassen(jetztMs) {
            sparsam = true
            sparsamSeitMs = jetztMs
        }
        let ziel = LiveBildRegeln.stufe(wunsch: wunsch, sparsam: sparsam, hitze: werte.hitze, fehler: fehler,
                                        akkuProzent: werte.akkuProzent, laedt: werte.laedt)
        let geaendert = ziel.stufe != stufe || ziel.grund != grund
        if geaendert {
            if let seit = stufeSeitMs { zaehler.stufeZeit(stufe, ms: jetztMs - seit) }
            stufe = ziel.stufe
            grund = ziel.grund
            stufeSeitMs = jetztMs
            versuche = []
            fensterAbMs = jetztMs
            letzteBildMs = nil
            staerkerVerkleinern = false
        }
        return geaendert || erzwingen ? auftrag : nil
    }

    /// Mehr als die Hälfte der Live-Bilder der letzten 5 s ausgelassen (und die Stufe gilt schon so lange).
    func zuVielAusgelassen(_ jetztMs: Int) -> Bool {
        guard let ab = fensterAbMs, jetztMs - ab >= LiveBildRegeln.auslassFensterMs else { return false }
        let fenster = versuche.filter { jetztMs - $0.ms <= LiveBildRegeln.auslassFensterMs }
        guard fenster.count >= LiveBildRegeln.auslassMindestBilder else { return false }
        let ausgelassen = fenster.filter(\.ausgelassen).count
        return ausgelassen * 2 > fenster.count
    }

    /// Ein Bild ist fertig: Der Kern entscheidet, ob es gesendet wird (Abstand der Stufe, Größe). Ob der Bild-Weg frei ist und
    /// ob eine wichtige Nachricht wartet, weiß die Steuerung; sie meldet es mit `verworfen`.
    public mutating func bildFertig(groesse: Int, breite: Int, hoehe: Int, aufnahmeMs: Int, jetztMs: Int) -> LiveBildEntscheid {
        guard let abstand = LiveBildRegeln.abstandMs(stufe, grund: grund) else { return .nichts }
        if let letzte = letzteBildMs, jetztMs - letzte < abstand { return .nichts }
        if groesse > LiveBildRegeln.hoechstBytes {
            zaehler.zuGrossZaehlen()
            staerkerVerkleinern = true
            return .zuGross
        }
        let bild = Standbild(breite: breite, hoehe: hoehe, nummer: naechsteNummer, aufnahmeMs: aufnahmeMs, live: stufe.istLive)
        naechsteNummer += 1
        letzteBildMs = jetztMs
        zaehler.versuchtZaehlen(bytes: groesse, jetztMs: jetztMs)
        letzteBytes = groesse
        letzterVersuchLive = stufe.istLive
        if stufe.istLive {
            versuche.removeAll { jetztMs - $0.ms > LiveBildRegeln.auslassFensterMs }
            versuche.append(Versuch(ms: jetztMs, ausgelassen: false))
        }
        return .senden(bild)
    }

    /// Das Bild, das `bildFertig` zum Senden freigab, ging nicht (Bild-Weg belegt, wichtige Nachricht wartet): ausgelassen.
    public mutating func verworfen(jetztMs: Int) {
        zaehler.ausgelassenZaehlen(bytes: letzteBytes)
        letzteBytes = 0
        if letzterVersuchLive, let i = versuche.lastIndex(where: { !$0.ausgelassen }) { versuche[i].ausgelassen = true }
        letzterVersuchLive = false
        if wunsch { letzteAuslassungMs = jetztMs }
    }

    /// Der Auftrag „stärker verkleinern“, aber höchstens einmal je Sekunde; sonst nil.
    public mutating func verkleinernAuftrag(jetztMs: Int) -> LiveAuftrag? {
        if let l = letzteVerkleinernMs, jetztMs - l < LiveBildRegeln.verkleinernMeldungAlleMs { return nil }
        letzteVerkleinernMs = jetztMs
        return auftrag
    }

    /// Der Zähler samt der Zeit der jetzigen Stufe.
    public func zaehlerStand(jetztMs: Int) -> LiveBildZaehler {
        var z = zaehler
        if let seit = stufeSeitMs { z.stufeZeit(stufe, ms: max(0, jetztMs - seit)) }
        return z
    }
}

// MARK: - Zähler

/// Zähler fürs Messen (T2b): Bilder je Sekunde, Alter, ausgelassene Bilder, Bytes je Sekunde, Zeit je Stufe.
/// Auf der Kamera zählt er Versuche, Auslassen und Stufen-Zeit, auf der Regie die gezeigten Bilder mit ihrem Alter.
public struct LiveBildZaehler: Hashable, Sendable {
    public private(set) var versucht = 0
    public private(set) var ausgelassen = 0
    public private(set) var zuGross = 0
    public private(set) var gezeigt = 0
    public private(set) var bytes = 0
    public private(set) var alterSummeMs = 0
    public private(set) var alterAnzahl = 0
    public private(set) var alterSchlechtestMs = 0
    public private(set) var ersteMs: Int?
    public private(set) var letzteMs: Int?
    public private(set) var stufenMs: [LiveStufe: Int] = [:]

    public init() {}

    /// Bilder, die der Bild-Weg genommen hat.
    public var gesendet: Int { versucht - ausgelassen }

    mutating func versuchtZaehlen(bytes: Int, jetztMs: Int) {
        versucht += 1
        self.bytes += bytes
        if ersteMs == nil { ersteMs = jetztMs }
        letzteMs = jetztMs
    }

    mutating func ausgelassenZaehlen(bytes: Int) {
        ausgelassen += 1
        self.bytes -= bytes
    }

    mutating func zuGrossZaehlen() {
        zuGross += 1
    }

    mutating func stufeZeit(_ stufe: LiveStufe, ms: Int) {
        stufenMs[stufe, default: 0] += max(0, ms)
    }

    /// Die Regie zeigt ein Bild.
    mutating func gezeigtZaehlen(bytes: Int, alterMs: Int?, jetztMs: Int) {
        gezeigt += 1
        self.bytes += bytes
        if let a = alterMs {
            alterSummeMs += a
            alterAnzahl += 1
            alterSchlechtestMs = max(alterSchlechtestMs, a)
        }
        if ersteMs == nil { ersteMs = jetztMs }
        letzteMs = jetztMs
    }

    /// Die Messung aus dem Zähler der Regie (gezeigte Bilder, Alter, Bytes) und dem der Kamera (Auslassen, Zeit je Stufe).
    public static func messung(regie: LiveBildZaehler, kamera: LiveBildZaehler) -> LiveBildMessung {
        var je = 0.0
        var bytesJe = 0
        if let erste = regie.ersteMs, let letzte = regie.letzteMs, letzte > erste, regie.gezeigt > 1 {
            let dauer = Double(letzte - erste)
            je = Double(regie.gezeigt - 1) * 1000.0 / dauer
            bytesJe = Int((Double(regie.bytes) * 1000.0 / dauer).rounded())
        }
        let mittel = regie.alterAnzahl > 0 ? regie.alterSummeMs / regie.alterAnzahl : 0
        var stufen: [String: Int] = [:]
        for s in LiveStufe.allCases { stufen[s.rawValue] = kamera.stufenMs[s] ?? 0 }
        return LiveBildMessung(bilderJeSekunde: je, alterMittelMs: mittel, alterSchlechtesterMs: regie.alterSchlechtestMs,
                               ausgelassen: kamera.ausgelassen, bytesJeSekunde: bytesJe, stufenMs: stufen)
    }
}

/// Der Block `live_bild` in `messung.json` (`schema/messung.schema.json`).
public struct LiveBildMessung: Codable, Hashable, Sendable {
    public var bilderJeSekunde: Double
    public var alterMittelMs: Int
    public var alterSchlechtesterMs: Int
    public var ausgelassen: Int
    public var bytesJeSekunde: Int
    /// Zeit je Stufe in ms; Schlüssel `normal`, `sparsam`, `nur_standbild`, `aus`.
    public var stufenMs: [String: Int]

    public init(bilderJeSekunde: Double, alterMittelMs: Int, alterSchlechtesterMs: Int, ausgelassen: Int, bytesJeSekunde: Int,
                stufenMs: [String: Int]) {
        self.bilderJeSekunde = bilderJeSekunde
        self.alterMittelMs = alterMittelMs
        self.alterSchlechtesterMs = alterSchlechtesterMs
        self.ausgelassen = ausgelassen
        self.bytesJeSekunde = bytesJeSekunde
        self.stufenMs = stufenMs
    }

    enum CodingKeys: String, CodingKey {
        case bilderJeSekunde = "bilder_je_sekunde"
        case alterMittelMs = "alter_mittel_ms"
        case alterSchlechtesterMs = "alter_schlechtester_ms"
        case ausgelassen
        case bytesJeSekunde = "bytes_je_sekunde"
        case stufenMs = "stufen_ms"
    }
}
