import Foundation

// Auftrag E05: die Werte der Seite „Geräte“ (Regie: `GeraeteRegie`, Kamera: `GeraeteKamera`).
// Die Seite zeigt nur diese Werte und rechnet nichts: Stand der Seite, Zeilen mit Buchstabe, Akku, Speicher und Verbindung,
// der Code mit seinen Sekunden und die Sätze kommen fertig aus dem Kern.
//
// Regeln:
// - Stand der Seite (Regie): ein Code ist offen → „koppeln läuft“; sonst ohne Kamera → „niemand gekoppelt“; sonst „Geräte“.
// - Verbindung je Zeile: verbunden · verbindet (da, noch kein Zustand) · getrennt (5 s nichts gehört, `RegieAblauf.anzeige`)
//   · wieder da (nach „getrennt“ wieder verbunden, so lange `GeraeteTakt.wiederDaZeigenMs`). Die Regie selbst: „Regie“.
// - Akku, Speicher, Verbindungs-Wort und Warnungen („!“) baut dieselbe Regel wie die Info der Aufnahme
//   (`AufnahmeAnsicht.infoZeile`, `AufnahmeWarnung.pruefen`); die Zeile selbst `KopplungsAnsicht.zeile`.
// - Code: „123 456“; Sekunden bis zum Ablauf auf der Uhr der Leitung (nicht der Uhr des Ablaufs), aufgerundet.

/// Zeiten der Seite „Geräte“.
public enum GeraeteTakt {
    /// So lange heißt ein Gerät nach seiner Rückkehr „wieder da“ (danach „verbunden“).
    public static let wiederDaZeigenMs = 10_000
    /// Die Kamera versucht die gekoppelte Regie so oft ohne Code zu erreichen, bis die erste Verbindung steht
    /// (danach baut die Leitung sie nach einem Abriss selbst wieder auf).
    public static let verbindenAlleMs = 3000
}

/// Stand der Seite „Geräte“ auf der Regie.
public enum GeraeteSeitenStand: String, Hashable, Sendable, CaseIterable {
    /// Noch keine Kamera gekoppelt: die Seite ist der Eingang „Gerät koppeln“.
    case niemandGekoppelt
    /// Ein Code steht auf dem Bildschirm, die Kamera gibt ihn ein.
    case koppelnLaeuft
    /// Mindestens eine Kamera ist gekoppelt.
    case geraete
}

/// Verbindung eines Geräts, wie die Seite „Geräte“ sie zeigt.
public enum GeraeteVerbindung: String, Hashable, Sendable, CaseIterable {
    /// Dieses iPhone selbst (die Regie).
    case regie
    /// Da, hat aber noch keinen Zustand gemeldet.
    case verbindet
    case verbunden
    /// Seit 5 s nichts gehört (oder nach dem Start noch nicht wieder gefunden).
    case getrennt
    /// War getrennt und ist seit kurzem wieder verbunden.
    case wiederDa
}

/// Eine Zeile der Seite „Geräte“ (Regie).
public struct GeraeteZeile: Hashable, Sendable {
    public var id: Kennung
    public var buchstabe: KameraBuchstabe
    /// „B nah“.
    public var name: String
    /// „iPhone 18 Pro Max“.
    public var geraetName: String
    public var verbindung: GeraeteVerbindung
    /// „verbunden“, „wieder da“, „nicht erreichbar“, „verbindet“, „Regie“.
    public var verbindungText: String
    /// „82 %“, „82 % · lädt“, „–“ ohne Meldung.
    public var akkuText: String
    /// „reicht 2 h 10“, „–“ ohne Meldung.
    public var speicherText: String
    /// Verbindung weg, Fehler, Akku knapp, Speicher knapp, zu heiß (fest in dieser Reihenfolge).
    public var warnungen: [AufnahmeWarnung]

    /// Der Buchstabe trägt ein „!“, wenn es mindestens eine Warnung gibt.
    public var hatWarnung: Bool { !warnungen.isEmpty }

    /// Der Satz zum Vorlesen: „B nah · verbunden · 82 % · reicht 2 h 10“.
    public var vorlesen: String {
        var teile = [name, verbindungText]
        if akkuText != AufnahmeSaetze.keinWert { teile.append(akkuText) }
        if speicherText != AufnahmeSaetze.keinWert { teile.append(speicherText) }
        for w in warnungen where w.art != .verbindung { teile.append(w.satz) }
        return teile.joined(separator: " · ")
    }

    public init(id: Kennung, buchstabe: KameraBuchstabe, name: String, geraetName: String, verbindung: GeraeteVerbindung,
                verbindungText: String, akkuText: String, speicherText: String, warnungen: [AufnahmeWarnung] = []) {
        self.id = id
        self.buchstabe = buchstabe
        self.name = name
        self.geraetName = geraetName
        self.verbindung = verbindung
        self.verbindungText = verbindungText
        self.akkuText = akkuText
        self.speicherText = speicherText
        self.warnungen = warnungen
    }
}

/// Alles, was die Seite „Geräte“ auf der Regie zeigt.
public struct GeraeteAnsicht: Hashable, Sendable {
    public var stand: GeraeteSeitenStand
    /// Die Regie (dieses iPhone) zuerst, dann die Kameras in der Reihenfolge der Geräte-Liste.
    public var zeilen: [GeraeteZeile]
    /// Der offene Code als „123 456“; nil = kein Code offen.
    public var codeText: String?
    /// Sekunden, bis der Code abläuft (aufgerundet); nil = kein Code offen.
    public var codeRestSekunden: Int?
    /// Ein Satz für den Nutzer („Nach 5 falschen Codes gesperrt · neuen Code holen“); nil = nichts zu sagen.
    public var hinweis: String?

    public init(stand: GeraeteSeitenStand, zeilen: [GeraeteZeile], codeText: String? = nil, codeRestSekunden: Int? = nil,
                hinweis: String? = nil) {
        self.stand = stand
        self.zeilen = zeilen
        self.codeText = codeText
        self.codeRestSekunden = codeRestSekunden
        self.hinweis = hinweis
    }

    /// Die Kameras (ohne die Regie).
    public var kameras: [GeraeteZeile] { zeilen.filter { $0.verbindung != .regie } }

    /// Baut die Ansicht aus dem Stand des `RegieAblauf`.
    /// - Parameters:
    ///   - code: der offene Code; ein abgelaufener zählt nicht.
    ///   - leitungJetztMs: Uhr der Leitung jetzt (auf ihr läuft `KoppelCode.gueltigBisMs`).
    ///   - jetztMs: Uhr des Ablaufs jetzt (auf ihr stehen die Zeitpunkte in `wiederDaSeit`).
    ///   - wiederDaSeit: je Gerät, seit wann es nach „getrennt“ wieder da ist (Uhr des Ablaufs).
    static func bauen(regie: RegieAblauf, eigenerZustand: GeraetZustand?, code: KoppelCode?, leitungJetztMs: Int, jetztMs: Int,
                      wiederDaSeit: [Kennung: Int], hinweis: String?) -> GeraeteAnsicht {
        var zeilen: [GeraeteZeile] = []
        for g in regie.liste where g.ein && g.rolle != .fremd {
            let k = KopplungsAnsicht.zeile(g, regie: regie, aufnahmeLaeuft: false, eigenerZustand: eigenerZustand)
            let geraet = AufnahmeGeraet(k)
            let info = AufnahmeAnsicht.infoZeile(geraet, kamera: AufnahmeAnsicht.kamera(geraet, gewaehlt: false))
            let verbindung: GeraeteVerbindung
            if k.istRegie {
                verbindung = .regie
            } else {
                switch k.stand {
                case .nichtErreichbar, .nichtErreichbarNimmtAuf:
                    verbindung = .getrennt
                case .verbindet:
                    verbindung = .verbindet
                case .bereit, .nimmtAuf:
                    if let seit = wiederDaSeit[g.id], jetztMs - seit < GeraeteTakt.wiederDaZeigenMs {
                        verbindung = .wiederDa
                    } else {
                        verbindung = .verbunden
                    }
                }
            }
            zeilen.append(GeraeteZeile(id: g.id, buchstabe: g.buchstabe, name: k.name, geraetName: g.name,
                                       verbindung: verbindung, verbindungText: GeraeteSaetze.verbindung(verbindung),
                                       akkuText: info.akkuText, speicherText: info.speicherText, warnungen: info.warnungen))
        }
        let offen = code.flatMap { c in leitungJetztMs < c.gueltigBisMs ? c : nil }
        let stand: GeraeteSeitenStand
        if offen != nil {
            stand = .koppelnLaeuft
        } else if zeilen.contains(where: { $0.verbindung != .regie }) {
            stand = .geraete
        } else {
            stand = .niemandGekoppelt
        }
        var rest: Int?
        if let c = offen { rest = (c.gueltigBisMs - leitungJetztMs + 999) / 1000 }
        return GeraeteAnsicht(stand: stand, zeilen: zeilen, codeText: offen.map { GeraeteSaetze.codeText($0.ziffern) },
                              codeRestSekunden: rest, hinweis: hinweis)
    }
}

/// Stand der Seite „Geräte“, wenn dieses iPhone Kamera ist.
public enum GeraeteKameraStand: String, Hashable, Sendable, CaseIterable {
    /// Nicht gekoppelt, keine Regie in Reichweite.
    case sucht
    /// Nicht gekoppelt, eine Regie ist in Reichweite: den Code eingeben.
    case regieGefunden
    /// Der Code ist unterwegs.
    case koppelt
    /// Gekoppelt, die Verbindung steht noch nicht (nach dem Start).
    case verbindet
    case verbunden
    /// Die Verbindung zur Regie ist abgerissen.
    case getrennt
    /// War getrennt und ist seit kurzem wieder verbunden.
    case wiederDa
}

/// Alles, was die Seite „Geräte“ zeigt, wenn dieses iPhone Kamera ist.
public struct GeraeteKameraAnsicht: Hashable, Sendable {
    public var stand: GeraeteKameraStand
    /// Name der Regie („iPhone 16 Pro“): die gekoppelte, sonst die gefundene; nil = keine.
    public var regieName: String?
    /// Buchstabe von der Regie; nil, solange sie ihn noch nie gesagt hat.
    public var buchstabe: KameraBuchstabe?
    /// „B nah“; nil ohne Buchstabe.
    public var name: String?
    /// Der Satz zum Stand: „Mit iPhone 16 Pro verbunden“, „Keine Verbindung zur Regie“ …
    public var standText: String
    /// Akku und Speicher dieses iPhones („82 %“, „reicht 2 h 10“).
    public var akkuText: String
    public var speicherText: String
    /// Das Code-Feld steht da (nicht gekoppelt, oder die Regie kennt dieses Gerät nicht mehr).
    public var codeEingabe: Bool
    /// Warum etwas nicht ging („Der Code stimmt nicht“); nil = nichts.
    public var hinweis: String?

    public init(stand: GeraeteKameraStand, regieName: String?, buchstabe: KameraBuchstabe?, name: String?, standText: String,
                akkuText: String, speicherText: String, codeEingabe: Bool, hinweis: String?) {
        self.stand = stand
        self.regieName = regieName
        self.buchstabe = buchstabe
        self.name = name
        self.standText = standText
        self.akkuText = akkuText
        self.speicherText = speicherText
        self.codeEingabe = codeEingabe
        self.hinweis = hinweis
    }

    /// Baut die Ansicht der Kamera. Der Stand folgt dieser Reihenfolge: koppelt · (nicht gekoppelt) sucht/regieGefunden
    /// · verbunden/wieder da · getrennt (war schon verbunden) · verbindet.
    static func bauen(gekoppelt: Gegenstelle?, gefunden: [Gegenstelle], koppelt: Bool, verbunden: Bool, jeVerbunden: Bool,
                      wiederDaSeit: Int?, jetztMs: Int, buchstabe: KameraBuchstabe?, platz: String?,
                      eigenerZustand: GeraetZustand?, neuKoppeln: Bool, hinweis: String?) -> GeraeteKameraAnsicht {
        let stand: GeraeteKameraStand
        if koppelt {
            stand = .koppelt
        } else if gekoppelt == nil {
            stand = gefunden.isEmpty ? .sucht : .regieGefunden
        } else if verbunden {
            if let seit = wiederDaSeit, jetztMs - seit < GeraeteTakt.wiederDaZeigenMs {
                stand = .wiederDa
            } else {
                stand = .verbunden
            }
        } else {
            stand = jeVerbunden ? .getrennt : .verbindet
        }
        let regieName = gekoppelt?.name ?? gefunden.first?.name
        var name: String?
        if let b = buchstabe {
            let p = platz?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            name = b.rawValue + " " + (p.isEmpty ? GeraeteListe.vorgabePlatz(b) : p)
        }
        // Akku und Speicher nach derselben Regel wie die Info der Aufnahme (Buchstabe und Stand spielen dafür keine Rolle).
        let selbst = AufnahmeGeraet(buchstabe: buchstabe ?? .b, name: name ?? "", istRegie: false, stand: .bereit,
                                    zustand: eigenerZustand)
        let info = AufnahmeAnsicht.infoZeile(selbst, kamera: AufnahmeAnsicht.kamera(selbst, gewaehlt: false))
        let akku = info.akkuText
        let speicher = info.speicherText
        let eingabe = gekoppelt == nil || neuKoppeln || stand == .koppelt
        return GeraeteKameraAnsicht(stand: stand, regieName: regieName, buchstabe: buchstabe, name: name,
                                    standText: GeraeteSaetze.kameraStand(stand, regie: regieName), akkuText: akku,
                                    speicherText: speicher, codeEingabe: eingabe, hinweis: hinweis)
    }
}

/// Die Sätze der Seite „Geräte“, an einer Stelle.
public enum GeraeteSaetze {
    public static let titel = "Geräte"
    public static let geraetKoppeln = "Gerät koppeln"
    public static let neuerCode = "Neuer Code"
    public static let fertig = "Fertig"
    public static let dieses = "Dieses iPhone"
    public static let istKamera = "Dieses iPhone ist Kamera"
    public static let istRegie = "Dieses iPhone ist Regie"
    public static let koppeln = "Koppeln"
    public static let codeFeld = "Code von der Regie"
    public static let gesperrt = "Nach 5 falschen Codes gesperrt · neuen Code holen"
    public static let codeSechsZiffern = "Der Code hat 6 Ziffern"
    public static let keineRegie = "Keine Regie in Reichweite · beide iPhones im selben WLAN?"
    public static let codeAnleitung = "Auf dem anderen iPhone: Cutr öffnen, „Dieses iPhone ist Kamera“, diesen Code eingeben."

    /// „123 456“.
    public static func codeText(_ ziffern: String) -> String {
        guard ziffern.count == 6 else { return ziffern }
        return String(ziffern.prefix(3)) + " " + String(ziffern.suffix(3))
    }

    /// „noch 1:45“.
    public static func restText(sekunden: Int) -> String {
        let s = max(0, sekunden)
        let rest = s % 60
        return "noch " + String(s / 60) + ":" + (rest < 10 ? "0" : "") + String(rest)
    }

    public static func verbindung(_ v: GeraeteVerbindung) -> String {
        switch v {
        case .regie: return KopplungsSaetze.regie
        case .verbindet: return KopplungsSaetze.verbindet
        case .verbunden: return AufnahmeSaetze.verbunden
        case .getrennt: return AufnahmeSaetze.nichtErreichbar
        case .wiederDa: return "wieder da"
        }
    }

    public static func kameraStand(_ stand: GeraeteKameraStand, regie: String?) -> String {
        let name = regie ?? "der Regie"
        switch stand {
        case .sucht: return "Sucht die Regie"
        case .regieGefunden: return "Regie gefunden: " + name
        case .koppelt: return "Koppelt mit " + name
        case .verbindet: return "Verbindet mit " + name
        case .verbunden: return "Mit " + name + " verbunden"
        case .getrennt: return KopplungsSaetze.keineVerbindung
        case .wiederDa: return "Wieder mit " + name + " verbunden"
        }
    }

    /// Fehler beim Aufruf der Leitung, als Satz (ohne Code oder Schlüssel im Text).
    public static func fehler(_ fehler: Error) -> String {
        guard let f = fehler as? LeitungsFehler else { return "Ging nicht · noch einmal versuchen" }
        switch f {
        case .nichtGefunden: return keineRegie
        case .nichtVerbunden: return KopplungsSaetze.keineVerbindung
        case .keinSchluessel: return KopplungsSaetze.koppelnAbgelehnt(.unbekannt)
        case .codeUngueltig: return codeSechsZiffern
        case .falscheRolle, .nichtBereit: return "Die Verbindung ist noch nicht bereit · noch einmal versuchen"
        case .protokoll: return KopplungsSaetze.koppelnAbgelehnt(.protokoll)
        case .zuGross: return "Ging nicht · noch einmal versuchen"
        }
    }
}
