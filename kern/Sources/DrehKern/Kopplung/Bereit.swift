import Foundation

// Regeln für „Bereit“ vor dem Dreh mit mehreren Geräten (Stufe 1, S01).
// Eingabe: Geräte-Liste (mit Uhr-Genauigkeit je Gerät), letzter Zustand je Gerät mit Alter, geplante Dauer, Art des Videos.
// Ausgabe: je eingeschaltetem Gerät eine Zeile, eine Zeile für alle Uhren, ein Gesamt-Urteil.
//
// Warnung (Starten erlaubt):
// - Akku unter 20 % und lädt nicht
// - Speicher reicht für weniger als geplante Dauer × 2
// - Hitze „heiß“
// - Uhr ungenauer als 20 ms: „Uhr ungenau“; ungenauer als 40 ms oder nicht gemessen: „Schnitt über Ton-Marke“
//   (nur Kamera-Geräte: die Regie ist der Maßstab, die Sony läuft über die Ton-Marke)
// - Lage passt nicht zur Art (Langvideo quer, Short hochkant; Bild ohne Regel): „B liegt hochkant · Video ist quer“
// Fehlt (Starten erst, wenn das Gerät ausgeschaltet = ausdrücklich weggelassen ist):
// - seit 5 s kein Zustand: „C nicht erreichbar“
// - Kamera nicht bereit
// Ausgeschaltete Geräte (`ein = false`) bekommen keine Zeile und zählen nicht.

/// Stufe einer Bereit-Zeile.
public enum BereitStufe: String, Codable, Hashable, Sendable, CaseIterable {
    case gut
    case warnung
    case fehlt
}

/// Der letzte Zustand eines Geräts und wie alt er ist.
public struct ZustandMitAlter: Hashable, Sendable {
    public var zustand: GeraetZustand
    /// Wie lange der Zustand schon da ist, in ms.
    public var alterMs: Int

    public init(zustand: GeraetZustand, alterMs: Int) {
        self.zustand = zustand
        self.alterMs = alterMs
    }
}

/// Eine Zeile je Gerät.
public struct BereitZeile: Hashable, Sendable {
    public var geraetId: Kennung
    /// Anzeige-Name, z. B. „C oben“.
    public var name: String
    /// Grundzeile, z. B. „64 % · reicht 0 h 52“.
    public var text: String
    public var stufe: BereitStufe
    /// Was nicht passt, je ein kurzer Text (leer bei Stufe gut).
    public var hinweise: [String]
}

/// Ergebnis der Bereit-Regeln.
public struct BereitUrteil: Hashable, Sendable {
    public var zeilen: [BereitZeile]
    /// „Uhren: auf 8 ms genau“ (schlechtester Wert der eingeschalteten Kamera-iPhones); nil ohne Kamera-iPhone.
    public var uhren: String?
    public var uhrenStufe: BereitStufe?
    /// „Alles bereit“ · „Bereit mit n Hinweisen“ · „C fehlt – ohne C starten?“
    public var gesamt: String
    public var gesamtStufe: BereitStufe
    /// Zahl der Hinweise aller Geräte mit Stufe Warnung.
    public var hinweisAnzahl: Int
    /// Geräte mit Stufe fehlt (nach Buchstabe).
    public var fehlend: [Kennung]
    /// Starten geht, wenn nichts fehlt (Warnungen sind erlaubt).
    public var startErlaubt: Bool { fehlend.isEmpty }
}

/// Regeln für „Bereit“.
public enum Bereit {
    /// Akku unter diesem Wert (und lädt nicht) = Warnung.
    public static let akkuMindestProzent = 20
    /// Speicher muss für geplante Dauer × diesen Faktor reichen.
    public static let speicherFaktor = 2
    /// Uhr ungenauer als dies = „Uhr ungenau“.
    public static let uhrGutBisMs = 20
    /// Uhr ungenauer als dies (oder nicht gemessen) = „Schnitt über Ton-Marke“.
    public static let uhrTonMarkeAbMs = 40
    /// So alt darf der letzte Zustand höchstens sein; ab hier „nicht erreichbar“.
    public static let nichtErreichbarAbMs = 5000

    public static let sonyText = "kein Bild · von Hand starten · Ton-Marke: Piep"

    public static func pruefen(
        geraete: [Geraet],
        zustaende: [Kennung: ZustandMitAlter],
        geplanteDauerMs: Int,
        videoArt: VideoArt
    ) -> BereitUrteil {
        let aktiv = geraete.filter(\.ein).sorted { $0.buchstabe.rawValue < $1.buchstabe.rawValue }
        var zeilen: [BereitZeile] = []
        for g in aktiv {
            zeilen.append(zeile(g, zustaende[g.id], geplanteDauerMs: geplanteDauerMs, videoArt: videoArt))
        }

        // Uhren: schlechtester Wert der eingeschalteten Kamera-iPhones.
        let kameras = aktiv.filter { $0.rolle == .kamera }
        var uhren: String?
        var uhrenStufe: BereitStufe?
        if !kameras.isEmpty {
            let werte = kameras.map(\.uhrGenauigkeitMs)
            if werte.contains(where: { $0 == nil }) {
                uhren = "Uhren: nicht gemessen"
                uhrenStufe = .warnung
            } else {
                let schlechteste = werte.compactMap { $0 }.max() ?? 0
                // Über 40 ms legt die Ton-Marke die Stelle im Schnitt fest, nicht die Uhren (FP2 G6).
                uhren = schlechteste > uhrTonMarkeAbMs
                    ? "Uhren: auf \(schlechteste) ms genau · Schnitt über Ton-Marke"
                    : "Uhren: auf \(schlechteste) ms genau"
                uhrenStufe = schlechteste > uhrGutBisMs ? .warnung : .gut
            }
        }

        let fehlendeZeilen = zeilen.filter { $0.stufe == .fehlt }
        let hinweisAnzahl = zeilen.filter { $0.stufe == .warnung }.reduce(0) { $0 + $1.hinweise.count }
        let gesamt: String
        let gesamtStufe: BereitStufe
        if !fehlendeZeilen.isEmpty {
            let liste = aufzaehlung(fehlendeZeilen.compactMap { z in aktiv.first { $0.id == z.geraetId }?.buchstabe.rawValue })
            gesamt = "\(liste) \(fehlendeZeilen.count == 1 ? "fehlt" : "fehlen") – ohne \(liste) starten?"
            gesamtStufe = .fehlt
        } else if hinweisAnzahl > 0 {
            gesamt = "Bereit mit \(hinweisAnzahl) \(hinweisAnzahl == 1 ? "Hinweis" : "Hinweisen")"
            gesamtStufe = .warnung
        } else {
            gesamt = "Alles bereit"
            gesamtStufe = .gut
        }
        return BereitUrteil(
            zeilen: zeilen, uhren: uhren, uhrenStufe: uhrenStufe, gesamt: gesamt, gesamtStufe: gesamtStufe,
            hinweisAnzahl: hinweisAnzahl, fehlend: fehlendeZeilen.map(\.geraetId))
    }

    static func zeile(_ g: Geraet, _ z: ZustandMitAlter?, geplanteDauerMs: Int, videoArt: VideoArt) -> BereitZeile {
        let name = GeraeteListe.anzeigeName(g)
        let b = g.buchstabe.rawValue
        if g.rolle == .fremd {
            return BereitZeile(geraetId: g.id, name: name, text: sonyText, stufe: .gut, hinweise: [])
        }
        guard let z else {
            return BereitZeile(geraetId: g.id, name: name, text: "nicht erreichbar", stufe: .fehlt,
                               hinweise: ["\(b) nicht erreichbar"])
        }
        let s = z.zustand
        let text = "\(s.akkuProzent) % · reicht \(dauerText(minuten: s.reichtMinuten))"
        guard z.alterMs < nichtErreichbarAbMs else {
            return BereitZeile(geraetId: g.id, name: name, text: text, stufe: .fehlt, hinweise: ["\(b) nicht erreichbar"])
        }
        var fehlt: [String] = []
        var warnungen: [String] = []
        if !s.kameraBereit { fehlt.append("Kamera nicht bereit") }
        if s.akkuProzent < akkuMindestProzent && !s.laedt { warnungen.append("Akku unter \(akkuMindestProzent) %") }
        let noetigMs = geplanteDauerMs * speicherFaktor
        if s.reichtMinuten * 60_000 < noetigMs {
            warnungen.append("Speicher reicht \(dauerText(minuten: s.reichtMinuten)) · nötig \(dauerText(ms: noetigMs))")
        }
        if s.hitze == .heiss { warnungen.append("heiß") }
        if g.rolle == .kamera {
            if let u = g.uhrGenauigkeitMs, u <= uhrTonMarkeAbMs {
                if u > uhrGutBisMs { warnungen.append("Uhr ungenau") }
            } else {
                warnungen.append("Schnitt über Ton-Marke")
            }
        }
        if let soll = erwarteteLage(videoArt), s.lage != soll {
            warnungen.append("\(b) liegt \(s.lage.rawValue) · Video ist \(soll.rawValue)")
        }
        let stufe: BereitStufe = !fehlt.isEmpty ? .fehlt : (warnungen.isEmpty ? .gut : .warnung)
        return BereitZeile(geraetId: g.id, name: name, text: text, stufe: stufe, hinweise: fehlt + warnungen)
    }

    /// Lage, die die Art des Videos verlangt (Bild: keine).
    public static func erwarteteLage(_ art: VideoArt) -> Lage? {
        switch art.bildformat {
        case .quer: return .quer
        case .hoch: return .hochkant
        case .quadratisch: return nil
        }
    }

    /// „0 h 52“, „2 h 10“ (Minuten immer zweistellig).
    public static func dauerText(minuten: Int) -> String {
        DauerText.stundenMinuten(minuten: minuten)
    }

    /// Wie `dauerText(minuten:)`, aus ms (angefangene Minuten zählen voll).
    static func dauerText(ms: Int) -> String {
        dauerText(minuten: (max(0, ms) + 59_999) / 60_000)
    }

    /// „C“, „B und C“, „B, C und D“.
    static func aufzaehlung(_ teile: [String]) -> String {
        guard teile.count > 1 else { return teile.first ?? "" }
        return teile.dropLast().joined(separator: ", ") + " und " + teile[teile.count - 1]
    }
}
