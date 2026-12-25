import Foundation

// Auftrag SC2: Wo der Zeiger steht und welches Stück gewählt ist (die Seite hält beides nur, sie rechnet nichts). Zeiger und
// Wahl ändern den Film nicht; sie werden nicht gespeichert und sind nicht rückgängig zu machen. Nach jeder Änderung am Film
// passt `angepasst(an:)` sie an die neue Ansicht an.

public struct SchnittWahl: Hashable, Sendable {
    /// Die Stelle im Film (ms), an der der Zeiger steht.
    public private(set) var zeigerMs: Int
    /// Das gewählte Stück (`SchnittAnsichtStueck.id`).
    public private(set) var teil: Kennung?

    public init(zeigerMs: Int = 0, teil: Kennung? = nil) {
        self.zeigerMs = zeigerMs
        self.teil = teil
    }

    /// Am Anfang: der Zeiger vorn, das erste Stück gewählt.
    public static func anfang(in ansicht: SchnittAnsicht) -> SchnittWahl {
        SchnittWahl(zeigerMs: 0, teil: ansicht.stuecke.first?.id)
    }

    /// Der Zeiger auf eine Stelle (im Film gehalten); das Stück dort ist gewählt.
    public func zeiger(_ ms: Int, in ansicht: SchnittAnsicht) -> SchnittWahl {
        let ende = max(0, ansicht.dauerMs - 1)
        let neu = min(max(0, ms), ende)
        return SchnittWahl(zeigerMs: neu, teil: ansicht.stueck(beiMs: neu)?.id ?? teil)
    }

    /// Ein Stück wählen; der Zeiger springt an seinen Anfang, wenn er nicht schon darin steht.
    public func waehle(teil neu: Kennung, in ansicht: SchnittAnsicht) -> SchnittWahl {
        guard let s = ansicht.stueck(teil: neu) else { return self }
        let drin = zeigerMs >= s.filmVonMs && zeigerMs < s.filmBisMs
        return SchnittWahl(zeigerMs: drin ? zeigerMs : s.filmVonMs, teil: neu)
    }

    /// Nach einer Änderung am Film: das gewählte Stück bleibt, wenn es das noch gibt (der Zeiger kommt in es zurück); sonst
    /// gilt das Stück am Zeiger.
    public func angepasst(an ansicht: SchnittAnsicht) -> SchnittWahl {
        let ende = max(0, ansicht.dauerMs - 1)
        let gehalten = SchnittWahl(zeigerMs: min(max(0, zeigerMs), ende), teil: teil)
        if let teil, ansicht.stueck(teil: teil) != nil {
            return gehalten.waehle(teil: teil, in: ansicht)
        }
        return gehalten.zeiger(gehalten.zeigerMs, in: ansicht)
    }

    /// Das gewählte Stück.
    public func stueck(in ansicht: SchnittAnsicht) -> SchnittAnsichtStueck? {
        teil.flatMap { ansicht.stueck(teil: $0) }
    }

    /// Die Kamera, die am Zeiger zu sehen ist (im gewählten Stück).
    public func kameraAmZeiger(in ansicht: SchnittAnsicht) -> KameraBuchstabe? {
        strecke(in: ansicht)?.buchstabe
    }

    /// Nach „Hier teilen“: wo der Teil beginnt, in dem der Zeiger steht (ms im Film); nil = das Stück hat nur einen Teil.
    public func teilAnfangMs(in ansicht: SchnittAnsicht) -> Int? {
        guard let s = stueck(in: ansicht), s.kameras.count > 1 else { return nil }
        return strecke(in: ansicht)?.filmVonMs
    }

    /// Wo die zwei Griffe von „Stelle raus“ zuerst stehen (ms im Film); nil ohne gewähltes Stück.
    public func rausAnfang(in ansicht: SchnittAnsicht) -> (vonMs: Int, bisMs: Int)? {
        teil.flatMap { ansicht.rausAnfang(teil: $0, zeigerMs: zeigerMs) }
    }

    /// Ob „Hier teilen“ am Zeiger geht.
    public func kannTeilen(in ansicht: SchnittAnsicht) -> Bool {
        ansicht.kannTeilen(filmMs: zeigerMs)
    }

    private func strecke(in ansicht: SchnittAnsicht) -> SchnittKameraStrecke? {
        guard let s = stueck(in: ansicht) else { return nil }
        let ms = min(max(zeigerMs, s.filmVonMs), max(s.filmVonMs, s.filmBisMs - 1))
        return s.kameras.first { ms >= $0.filmVonMs && ms < $0.filmBisMs } ?? s.kameras.last
    }
}

extension SchnittAnsicht {
    /// Wie das Stück heißt: „1.3 Flasche zeigen“ (Nummer im Plan und eingegebener Titel); ohne Gliederung der Titel des Teils.
    public func name(teil: Kennung) -> String {
        if let k = lage.knoten(teilId(teil)) { return k.knopfText }
        return stueck(teil: teil)?.name ?? ""
    }

    /// Die Nummer des Stücks im Plan, „1.3“.
    public func kurzname(teil: Kennung) -> String {
        lage.knoten(teilId(teil))?.kurzname ?? ""
    }
}
