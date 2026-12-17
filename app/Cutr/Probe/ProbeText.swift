import Foundation
import DrehKern

/// Der Probe-Text (`probetext_en.txt`, englisch, ca. 250 Wörter) in Sätzen, und was der Simulator daraus „spricht“.
enum ProbeText {
    static let sprache = "en"

    /// Der Text aus dem App-Paket; leer, wenn die Datei fehlt.
    static func laden(bundle: Bundle = .main) -> String {
        guard let url = bundle.url(forResource: "probetext_en", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return text
    }

    /// Die Sätze des Textes (Regel des Kerns: `Normalisieren.saetze`).
    static func saetze(_ text: String) -> [String] {
        Normalisieren.saetze(text)
    }

    /// Der Text als ein Teil für das Mitlesen des Kerns.
    static func teile(saetze: [String]) -> [TeilText] {
        [TeilText(teilId: Kennung(), nummer: 1, saetze: saetze)]
    }

    /// Wie lange der Simulator je Wort „spricht“ (ms). 200 ms: nach 4 s steht der zweite Satz des Probe-Textes an.
    static let simulatorMsJeWort = 200

    /// Die Wörter, die der Test-Zuhörer im Simulator liefert: alle Wörter der Sätze, eins nach dem anderen.
    static func simulatorWoerter(saetze: [String], msJeWort: Int = simulatorMsJeWort) -> [Wort] {
        var liste: [Wort] = []
        var jetzt = 0
        for satz in saetze {
            for stueck in satz.split(whereSeparator: { $0.isWhitespace }) {
                liste.append(Wort(wort: String(stueck), vonMs: jetzt, bisMs: jetzt + msJeWort))
                jetzt += msJeWort
            }
        }
        return liste
    }
}
