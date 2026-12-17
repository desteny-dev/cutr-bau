import Foundation

/// Was zu einer Film-Zeit läuft („Jetzt aktiv“ beim Schneiden).
public struct JetztAktiv: Hashable, Sendable {
    public var stueck: RohschnittStueck
    /// Stelle des Stücks in `Rohschnitt.stuecke`.
    public var stueckIndex: Int
    /// Nummer des Abschnitts ab 1 und Zahl aller Abschnitte im Plan („2 von 4“).
    public var abschnittNummer: Int
    public var abschnittZahl: Int
    /// Wie lange der Abschnitt ab dieser Zeit noch läuft.
    public var abschnittRestMs: Int
    /// Kamera mit Platz und Grund.
    public var kamera: RohschnittKamera
    public var overlays: [Dazu]
    public var bRolls: [Dazu]
    public var sounds: [Dazu]

    /// „2 von 4“.
    public var abschnittText: String { "\(abschnittNummer) von \(abschnittZahl)" }

    public init(stueck: RohschnittStueck, stueckIndex: Int, abschnittNummer: Int, abschnittZahl: Int,
                abschnittRestMs: Int, kamera: RohschnittKamera, overlays: [Dazu], bRolls: [Dazu], sounds: [Dazu]) {
        self.stueck = stueck
        self.stueckIndex = stueckIndex
        self.abschnittNummer = abschnittNummer
        self.abschnittZahl = abschnittZahl
        self.abschnittRestMs = abschnittRestMs
        self.kamera = kamera
        self.overlays = overlays
        self.bRolls = bRolls
        self.sounds = sounds
    }
}

/// Ein „?“-Punkt unter dem Streifen (höchstens einer je Teil).
public struct FragePunkt: Hashable, Sendable {
    public var teilId: Kennung
    public var filmMs: Int

    public init(teilId: Kennung, filmMs: Int) {
        self.teilId = teilId
        self.filmMs = filmMs
    }
}

/// Fragen an den Rohschnitt. An einer Grenze zwischen zwei Stücken gilt das spätere.
extension Rohschnitt {
    /// Stelle des Stücks, das zur Film-Zeit läuft. Zeiten vor 0 gelten als 0, Zeiten ab dem Ende als letzte ms.
    /// `nil` = keine Stücke.
    public func stueckIndex(filmMs: Int) -> Int? {
        guard !stuecke.isEmpty, dauerMs > 0 else { return nil }
        let t = min(max(filmMs, 0), dauerMs - 1)
        return stuecke.firstIndex { $0.filmVonMs <= t && t < $0.filmBisMs }
            ?? stuecke.lastIndex { $0.filmVonMs <= t }
    }

    /// „Jetzt aktiv“ zur Film-Zeit: Abschnitt („2 von 4“) mit Rest-Dauer, Kamera, Overlay, B-Roll, Sound.
    public func jetztAktiv(filmMs: Int) -> JetztAktiv? {
        guard let i = stueckIndex(filmMs: filmMs) else { return nil }
        let s = stuecke[i]
        let t = min(max(filmMs, 0), dauerMs - 1)
        let a = abschnittIndex(s)
        let ende = a.map { abschnitte[$0].filmBisMs } ?? s.filmBisMs
        return JetztAktiv(
            stueck: s, stueckIndex: i,
            abschnittNummer: (a ?? 0) + 1, abschnittZahl: abschnitte.count,
            abschnittRestMs: ende - t,
            kamera: s.kamera,
            overlays: s.dazu.filter { $0.art == .overlay },
            bRolls: s.dazu.filter { $0.art == .bRoll },
            sounds: s.dazu.filter { $0.art == .sound })
    }

    /// Anfang des Abschnitts, der zur Film-Zeit läuft. `nil` = keine Stücke.
    public func abschnittAnfang(filmMs: Int) -> Int? {
        guard let i = stueckIndex(filmMs: filmMs) else { return nil }
        let s = stuecke[i]
        return abschnittIndex(s).map { abschnitte[$0].filmVonMs } ?? s.filmVonMs
    }

    /// Anfang des vorigen Abschnitts mit Stücken. `nil` = es läuft der erste.
    public func vorigerAbschnittAnfang(filmMs: Int) -> Int? {
        guard let i = stueckIndex(filmMs: filmMs), let a = abschnittIndex(stuecke[i]) else { return nil }
        return abschnitte[..<a].last { $0.dauerMs > 0 }?.filmVonMs
    }

    /// Die nächste unsichere Stelle nach der Film-Zeit. `nil` = keine mehr.
    public func naechsteUnsichere(nachFilmMs filmMs: Int) -> UnsichereStelle? {
        unsicher.first { $0.filmMs > filmMs }
    }

    /// Die „?“-Punkte unter dem Streifen, höchstens einer je Teil.
    public var fragePunkte: [FragePunkt] {
        var gesehen = Set<Kennung>()
        return unsicher.compactMap { u in
            gesehen.insert(u.teilId).inserted ? FragePunkt(teilId: u.teilId, filmMs: u.filmMs) : nil
        }
    }

    /// Zahl der unsicheren Stellen (Kopf: „3 unsicher“).
    public var zahlUnsicher: Int { fragePunkte.count }

    /// „3 unsicher“; `nil`, wenn nichts unsicher ist.
    public var unsicherText: String? {
        zahlUnsicher == 0 ? nil : "\(zahlUnsicher) unsicher"
    }

    private func abschnittIndex(_ s: RohschnittStueck) -> Int? {
        abschnitte.firstIndex { $0.abschnittId == s.abschnittId }
    }
}
