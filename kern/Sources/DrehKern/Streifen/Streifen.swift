import Foundation

/// Die drei Zoom-Stufen des Streifens.
public enum StreifenStufe: String, Hashable, Sendable, CaseIterable {
    /// Das ganze Video passt in die Breite; nur Abschnitte.
    case weit
    /// Abschnitte, darunter Teile, darunter Marker: das dichteste Bild.
    case mittel
    /// Ein Abschnitt füllt etwa die Breite; Teile mit Text-Anfang und Kamera-Wunsch.
    case nah

    /// Ab diesem Zoom-Faktor gilt „mittel“.
    public static let schwelleMittel = 1.5
    /// Ab diesem Zoom-Faktor gilt „nah“.
    public static let schwelleNah = 3.0
    /// Kleinster und größter Zoom-Faktor.
    public static let zoomMinimum = 1.0
    public static let zoomMaximum = 40.0

    /// Die Stufe zu einem Zoom-Faktor (1 = ganzes Video = „weit“; ungültige Werte zählen als 1).
    public static func fuer(zoom: Double) -> StreifenStufe {
        let z = begrenzt(zoom)
        if z >= schwelleNah { return .nah }
        if z >= schwelleMittel { return .mittel }
        return .weit
    }

    /// Fester Faktor für die Schalter „Weit · Mittel · Nah“.
    public var faktor: Double {
        switch self {
        case .weit: return 1
        case .mittel: return 2
        case .nah: return 4
        }
    }

    /// Zoom-Faktor in den erlaubten Bereich 1…40 bringen.
    public static func begrenzt(_ zoom: Double) -> Double {
        guard zoom.isFinite else { return zoomMinimum }
        return min(max(zoom, zoomMinimum), zoomMaximum)
    }
}

/// Was ein Rechteck im Streifen ist.
public enum StreifenArt: String, Hashable, Sendable {
    case abschnitt
    case teil
    case marker
}

/// Ein Rechteck im Streifen. Die Oberfläche zeichnet es nur.
public struct StreifenRechteck: Hashable, Sendable {
    public var art: StreifenArt
    /// Kennung des Abschnitts bzw. Teils; bei einem Marker die Kennung seines Teils.
    public var kennung: Kennung
    /// Abschnitt-Nummer ab 1; Teil-Nummer im ganzen Plan ab 1; Marker-Nummer im Teil ab 1.
    public var nummer: Int
    /// Linke Kante in Punkten (0 = linker Rand des sichtbaren Streifens; kann negativ sein oder über die Breite hinausgehen).
    public var x: Double
    public var breite: Double
    /// 0 = Abschnitte, 1 = Teile, 2 = Marker.
    public var zeile: Int
    public var beschriftung: String
    /// Nur bei Abschnitten: Dauer als `m:ss`.
    public var dauerText: String?
    /// Ton 1–5 (die Farbe des Abschnitts, zu dem das Rechteck gehört).
    public var farbNummer: Int
    public var gestrichelt: Bool
    /// Nur bei Teilen: der wirksame Kamera-Wunsch (`PlanErbe.kamera`, auch vom Kapitel oder Video geerbt).
    public var kamera: KameraBuchstabe?
    /// Beginn und Dauer in Millisekunden im Video (bei einem Marker Dauer 0).
    public var startMs: Int
    public var dauerMs: Int

    public var rechts: Double { x + breite }
}

/// Die kleine Übersicht: ganze Länge und der sichtbare Ausschnitt als Anteil.
public struct StreifenUebersicht: Hashable, Sendable {
    public var gesamtMs: Int
    /// Anfang des sichtbaren Ausschnitts, 0…1.
    public var von: Double
    /// Ende des sichtbaren Ausschnitts, 0…1.
    public var bis: Double
}

/// Der fertig gerechnete Streifen.
public struct StreifenAnsicht: Hashable, Sendable {
    public var stufe: StreifenStufe
    public var rechtecke: [StreifenRechteck]
    public var uebersicht: StreifenUebersicht
    /// Breite des sichtbaren Streifens in Punkten (wie angefragt).
    public var breite: Double
    /// Der angewandte Zoom-Faktor (1…40).
    public var zoom: Double
    /// Stelle links in Millisekunden (auf den erlaubten Bereich begrenzt).
    public var linksMs: Int
    /// Rechte Kante des am weitesten rechts liegenden Rechtecks (für das Scrollen).
    public var inhaltBreite: Double

    /// Anzahl der Zeilen, die die Stufe zeigt.
    public var zeilenZahl: Int { stufe == .weit ? 1 : 3 }
}

/// Das Ziel eines Antippens.
public struct StreifenTreffer: Hashable, Sendable {
    /// Die Zeit im Video an dieser Stelle (ms).
    public var zeitMs: Int
    public var rechteck: StreifenRechteck
}

/// Rechnung für den Streifen der Planen-Seite.
public enum Streifen {
    /// Antippbare Rechtecke sind mindestens so breit (Punkte).
    public static let mindestBreite = 44.0
    /// Zeile der Abschnitte, Teile, Marker.
    public static let zeileAbschnitte = 0
    public static let zeileTeile = 1
    public static let zeileMarker = 2

    /// Rechnet den Streifen.
    /// - Parameters:
    ///   - breite: Breite des sichtbaren Streifens in Punkten.
    ///   - zoom: Zoom-Faktor; 1 = ganzes Video in der Breite. Die Stufe ergibt sich daraus (`StreifenStufe.fuer`).
    ///   - linksMs: Zeit (ms), die am linken Rand steht.
    public static func berechnen(
        plan: Plan, tempo: Int?, breite: Double, zoom: Double, linksMs: Int = 0
    ) -> StreifenAnsicht {
        let breite = breite.isFinite ? max(0, breite) : 0
        let zoom = StreifenStufe.begrenzt(zoom)
        let stufe = StreifenStufe.fuer(zoom: zoom)

        // Zeiten
        struct TeilInfo {
            let teil: Teil
            let nummer: Int
            let start: Int
            let dauer: Int
        }
        struct AbschnittInfo {
            let abschnitt: Abschnitt
            let nummer: Int
            let start: Int
            let dauer: Int
            let teile: [TeilInfo]
        }
        var infos: [AbschnittInfo] = []
        var zeit = 0
        var teilNummer = 0
        for (index, abschnitt) in plan.abschnitte.enumerated() {
            let start = zeit
            var teile: [TeilInfo] = []
            for teil in abschnitt.teile {
                teilNummer += 1
                let dauer = PlanRechnung.dauerMs(teil: teil, tempo: tempo)
                teile.append(TeilInfo(teil: teil, nummer: teilNummer, start: zeit, dauer: dauer))
                zeit += dauer
            }
            if abschnitt.teile.isEmpty { zeit += max(0, abschnitt.zielDauerMs) }
            infos.append(AbschnittInfo(
                abschnitt: abschnitt, nummer: index + 1, start: start, dauer: zeit - start, teile: teile))
        }
        let gesamt = zeit

        // Sichtbarer Ausschnitt
        let sichtbarMs = gesamt > 0 ? Int((Double(gesamt) / zoom).rounded(.up)) : 0
        let links = min(max(linksMs, 0), max(0, gesamt - sichtbarMs))
        let uebersicht = StreifenUebersicht(
            gesamtMs: gesamt,
            von: gesamt > 0 ? Double(links) / Double(gesamt) : 0,
            bis: gesamt > 0 ? min(1, (Double(links) + Double(gesamt) / zoom) / Double(gesamt)) : 1)

        guard gesamt > 0 else {
            return StreifenAnsicht(
                stufe: stufe, rechtecke: [], uebersicht: uebersicht, breite: breite, zoom: zoom,
                linksMs: links, inhaltBreite: 0)
        }

        func punkt(_ ms: Int) -> Double { breite * zoom * Double(ms - links) / Double(gesamt) }
        func laenge(_ ms: Int) -> Double { breite * zoom * Double(ms) / Double(gesamt) }

        var rechtecke: [StreifenRechteck] = []

        // Zeile 0: Abschnitte, genau nach Zeit.
        for info in infos {
            rechtecke.append(StreifenRechteck(
                art: .abschnitt, kennung: info.abschnitt.id, nummer: info.nummer,
                x: punkt(info.start), breite: laenge(info.dauer), zeile: zeileAbschnitte,
                beschriftung: info.abschnitt.titel, dauerText: DauerText.uhr(ms: info.dauer),
                farbNummer: info.abschnitt.farbe, gestrichelt: info.teile.isEmpty, kamera: nil,
                startMs: info.start, dauerMs: info.dauer))
        }

        if stufe != .weit {
            // Zeile 1: Teile. Mindestbreite 44; zu schmale Nachbarn werden nach rechts geschoben.
            var teileZeile: [StreifenRechteck] = []
            for info in infos {
                for t in info.teile {
                    let ohneText = t.teil.art == .sprechen && !PlanRechnung.wirdGesprochen(t.teil)
                    let kamera = PlanErbe.kamera(in: plan, stelle: ErbeStelle(kapitel: info.abschnitt, szene: t.teil)).wert
                    teileZeile.append(StreifenRechteck(
                        art: .teil, kennung: t.teil.id, nummer: t.nummer,
                        x: punkt(t.start), breite: laenge(t.dauer), zeile: zeileTeile,
                        beschriftung: stufe == .nah ? textAnfang(t.teil) : t.teil.titel, dauerText: nil,
                        farbNummer: info.abschnitt.farbe, gestrichelt: ohneText, kamera: kamera,
                        startMs: t.start, dauerMs: t.dauer))
                }
            }
            rechtecke.append(contentsOf: schieben(teileZeile))

            // Zeile 2: Marker, in Zeitfolge; ohne Stelle am Beginn des Teils.
            var markerZeile: [StreifenRechteck] = []
            for info in infos {
                for t in info.teile {
                    let geordnet = t.teil.marker.enumerated().sorted { a, b in
                        let sa = min(max(a.element.stelleMs ?? 0, 0), t.dauer)
                        let sb = min(max(b.element.stelleMs ?? 0, 0), t.dauer)
                        return sa != sb ? sa < sb : a.offset < b.offset
                    }
                    for (index, marker) in geordnet {
                        let stelle = min(max(marker.stelleMs ?? 0, 0), t.dauer)
                        markerZeile.append(StreifenRechteck(
                            art: .marker, kennung: t.teil.id, nummer: index + 1,
                            x: punkt(t.start + stelle), breite: mindestBreite, zeile: zeileMarker,
                            beschriftung: marker.text, dauerText: nil,
                            farbNummer: info.abschnitt.farbe, gestrichelt: false, kamera: nil,
                            startMs: t.start + stelle, dauerMs: 0))
                    }
                }
            }
            rechtecke.append(contentsOf: schieben(markerZeile))
        }

        return StreifenAnsicht(
            stufe: stufe, rechtecke: rechtecke, uebersicht: uebersicht, breite: breite, zoom: zoom,
            linksMs: links, inhaltBreite: rechtecke.map(\.rechts).max() ?? 0)
    }

    /// Antippen an der Stelle `x` (Punkte). Ohne `zeile` gilt die Teile-Zeile (in „weit“ die Abschnitte).
    /// Ergibt die Zeit im Video und das getroffene Rechteck; außerhalb von 0…Breite oder neben allen Rechtecken nil.
    /// An der Grenze zweier Rechtecke gewinnt das rechte; der rechte Rand der letzten Rechtecks zählt noch dazu.
    public static func treffer(in ansicht: StreifenAnsicht, x: Double, zeile: Int? = nil) -> StreifenTreffer? {
        guard x.isFinite, x >= 0, x <= ansicht.breite else { return nil }
        let gesucht = zeile ?? (ansicht.stufe == .weit ? zeileAbschnitte : zeileTeile)
        let kandidaten = ansicht.rechtecke.filter { $0.zeile == gesucht && $0.breite > 0 }
        guard !kandidaten.isEmpty else { return nil }
        var getroffen = kandidaten.first { x >= $0.x && x < $0.rechts }
        if getroffen == nil, let letztes = kandidaten.last, x == letztes.rechts { getroffen = letztes }
        guard let rechteck = getroffen else { return nil }
        let anteil = (x - rechteck.x) / rechteck.breite
        let zeit = rechteck.startMs + Int((anteil * Double(rechteck.dauerMs)).rounded())
        let begrenzt = min(max(zeit, rechteck.startMs), rechteck.startMs + rechteck.dauerMs)
        return StreifenTreffer(zeitMs: begrenzt, rechteck: rechteck)
    }

    // MARK: Hilfen

    /// Mindestbreite 44; ein Rechteck beginnt nie vor dem Ende seines Vorgängers. Die Reihenfolge bleibt.
    static func schieben(_ zeile: [StreifenRechteck]) -> [StreifenRechteck] {
        var ergebnis: [StreifenRechteck] = []
        var ende = -Double.infinity
        for var rechteck in zeile {
            rechteck.breite = max(rechteck.breite, mindestBreite)
            rechteck.x = max(rechteck.x, ende)
            ende = rechteck.rechts
            ergebnis.append(rechteck)
        }
        return ergebnis
    }

    /// Anfang des Textes eines Teils (höchstens 40 Zeichen, mit „…“); ohne Text der Titel.
    static func textAnfang(_ teil: Teil) -> String {
        let woerter = teil.text.joined(separator: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        guard !woerter.isEmpty else { return teil.titel }
        guard woerter.count > 40 else { return woerter }
        // Nicht mitten im Wort abschneiden.
        let zeichen = Array(woerter)
        var ende = 40
        if zeichen[ende] != " ", let letzte = zeichen[0..<ende].lastIndex(of: " ") { ende = letzte }
        return String(zeichen[0..<ende]) + "…"
    }
}
