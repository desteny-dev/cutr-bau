import Foundation

// Auftrag WG: Steht der Haupt-Faden still, sagt das Protokoll, wo man war und was zuletzt geschah. Vorher stand dort nur
// „[haupt-faden] stand 6181 ms“ (Rundgang Build 16): Welche Seite offen war und welcher Tipp davor kam, ließ sich nicht sagen.
// Außerdem zählte die Messung Zeit mit, in der die App gar nicht aktiv war (im Hintergrund, unter einer Frage des Systems); solche
// Zeilen heißen jetzt „nicht aktiv“ und zählen nicht als Stillstand.

/// Was um einen Stillstand herum geschah. Die App hält es fest; der Kern macht daraus die Zeile.
public struct StillstandUmstand: Hashable, Sendable {
    /// Die Seite, die offen war (`Stillstand.seite`); nil = unbekannt.
    public var seite: String?
    /// Die letzte Bedienung („Tipp bei 120,640“, „Knopf start“); nil = noch keine.
    public var bedienung: String?
    /// Wie lange vor dem Beginn des Stillstands die Bedienung war (ms); kleiner als 0 = sie kam erst während der Messung an (der
    /// Haupt-Faden nahm den Tipp an und blieb dann stehen).
    public var bedienungVorMs: Int?
    /// Benannte Arbeiten, die während des Stillstands auf dem Haupt-Faden liefen (in der Reihenfolge, in der sie gesehen wurden).
    public var arbeiten: [String]
    /// Die App war während der Messung nicht durchgehend aktiv (Hintergrund, Frage des Systems).
    public var nichtAktiv: Bool

    public init(
        seite: String? = nil, bedienung: String? = nil, bedienungVorMs: Int? = nil, arbeiten: [String] = [], nichtAktiv: Bool = false
    ) {
        self.seite = seite
        self.bedienung = bedienung
        self.bedienungVorMs = bedienungVorMs
        self.arbeiten = arbeiten
        self.nichtAktiv = nichtAktiv
    }
}

public enum Stillstand {
    /// So lange darf der Haupt-Faden stehen, ohne dass es im Protokoll steht (ms).
    public static let grenzeMs = 400
    /// Ab so langer Zeit war die App im Hintergrund, nicht blockiert (ms).
    public static let hoechstensMs = 60_000
    /// Eine benannte Arbeit auf dem Haupt-Faden, die länger dauert, bekommt eine eigene Zeile (ms).
    public static let arbeitGrenzeMs = 100

    /// Die Zeile für das Protokoll (Bereich „haupt-faden“); nil = nichts zu schreiben. Eine echte Zeile beginnt mit „stand N ms“
    /// (der Rundgang liest die Zahl dort), eine Messung, in der die App nicht aktiv war, mit „nicht aktiv N ms“.
    public static func zeile(dauerMs: Int, umstand: StillstandUmstand) -> String? {
        guard dauerMs > grenzeMs, dauerMs < hoechstensMs else { return nil }
        var teile = [umstand.nichtAktiv ? "nicht aktiv \(dauerMs) ms" : "stand \(dauerMs) ms"]
        teile.append("Seite " + (umstand.seite ?? "?"))
        if let bedienung = umstand.bedienung {
            switch umstand.bedienungVorMs {
            case .some(let vor) where vor < 0: teile.append("zuletzt " + bedienung + " (im Stillstand)")
            case .some(let vor): teile.append("zuletzt " + bedienung + " vor \(vor) ms")
            case nil: teile.append("zuletzt " + bedienung)
            }
        } else {
            teile.append("noch keine Bedienung")
        }
        if !umstand.arbeiten.isEmpty {
            teile.append("dabei " + umstand.arbeiten.joined(separator: ", "))
        }
        return teile.joined(separator: " · ")
    }

    /// Der Name einer Seite für das Protokoll: der Tab, die Seiten darüber und die Film-Seite, wenn sie offen ist. Werte in
    /// Klammern (Kennungen, Namen) fallen weg: Das Protokoll enthält nie Inhalte.
    /// - Parameters:
    ///   - ort: der Tab (oder ein Stand wie „anmelden“).
    ///   - tiefe: die Seiten, die über dem Tab offen sind, von unten nach oben.
    ///   - film: die Film-Seite mit ihrem Modus („dreh“, „schnitt“); nil = zu.
    public static func seite(ort: String, tiefe: [String] = [], film: String? = nil) -> String {
        var teile = [ohneWerte(ort)] + tiefe.map(ohneWerte)
        if let film { teile.append("Film " + ohneWerte(film)) }
        return teile.joined(separator: " › ")
    }

    /// „video(Kennung(…))“ → „video“; „Ziel.konto“ → „konto“.
    static func ohneWerte(_ text: String) -> String {
        let name = String(text.prefix { $0 != "(" })
        return name.split(separator: ".").last.map(String.init) ?? name
    }

    /// Die Arbeiten, die während eines Stillstands gesehen wurden: jede einmal, in der Reihenfolge des ersten Sehens.
    public static func gesehen(_ liste: [String]) -> [String] {
        var schon = Set<String>()
        return liste.filter { schon.insert($0).inserted }
    }

    /// War die App während der Messung nicht durchgehend aktiv? Ja, wenn sie bei der Frage oder bei der Antwort nicht aktiv war
    /// oder sie dazwischen verlassen wurde (der Zähler der Wechsel weg von „aktiv“ ist gestiegen).
    public static func nichtAktiv(aktivBeiFrage: Bool, aktivBeiAntwort: Bool, verlassenBeiFrage: Int, verlassenBeiAntwort: Int) -> Bool {
        !aktivBeiFrage || !aktivBeiAntwort || verlassenBeiAntwort != verlassenBeiFrage
    }
}
