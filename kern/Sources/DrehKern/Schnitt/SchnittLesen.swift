import Foundation

// Auftrag SC2: was die Schnitt-Seite über ein Stück liest und als Satz zeigt. Die Seite rechnet nichts: ob die Aufnahme fehlt,
// welche Kameras nacheinander zu sehen sind und wie die Zeile unter dem Stück lautet, kommt von hier.

extension SchnittAnsicht {
    /// Die Aufnahme des Stücks liegt (zum Teil) nicht auf diesem iPhone: dort bleibt der Film schwarz.
    public func fehlt(teil: Kennung) -> Bool {
        film.stuecke.contains { $0.teilId == teil && $0.fehlt }
    }

    /// Die Bewertung des Takes im Stück: deine, sonst die Empfehlung; nil, wenn es keine gibt.
    public func bewertung(teil: Kennung) -> TakeBewertung? {
        guard let id = stueck(teil: teil)?.takeId else { return nil }
        return lage.takeBlick(id)?.wirksam
    }

    /// Das Zeichen der Bewertung (◆ deine, ◇ Empfehlung); nil, wenn es keine gibt.
    public func bewertungZeichen(teil: Kennung) -> String? {
        bewertung(teil: teil)?.zeichen
    }

    /// Die Zeile unter dem gewählten Stück: „Take 3 · 0:05 · Kam. D → B · Harter Schnitt“.
    public func stueckZeile(teil: Kennung) -> String {
        guard let s = stueck(teil: teil) else { return "" }
        return s.zeile
    }
}

extension SchnittAnsichtStueck {
    /// Die Kameras nacheinander, ohne Wiederholung hintereinander: D, B, D.
    public var kameraFolge: [KameraBuchstabe] {
        var folge: [KameraBuchstabe] = []
        for k in kameras where folge.last != k.buchstabe { folge.append(k.buchstabe) }
        return folge
    }

    /// „Take 3 · 0:05 · Kam. D → B · Harter Schnitt“.
    public var zeile: String {
        var teile: [String] = ["Take " + String(takeNummer), DauerText.uhr(ms: dauerMs)]
        if !kameraFolge.isEmpty {
            teile.append("Kam. " + kameraFolge.map { $0.rawValue }.joined(separator: " \u{2192} "))
        }
        teile.append(uebergangText)
        return teile.joined(separator: " \u{00B7} ")
    }
}
