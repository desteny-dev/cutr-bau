import Foundation

/// Abdeckung: Anteil der Wörter eines Teils, die in einem Take gesagt wurden (0–100 %).
///
/// Gezählt wird in Wörtern des Texts (getrennt an Leerzeichen; „1150“ ist ein Wort, auch wenn es
/// „eleven fifty“ gesprochen wird). Ein Wort gilt als gesagt, wenn mindestens die Hälfte seiner
/// Marken passend gehört wurde (Ähnlichkeit ≥ 0,7, z. B. „mold“ für „mould“). Abgerundet.
public enum Abdeckung {
    /// Abdeckung der Wörter `woerter` (ein Take) für den Text eines Teils.
    public static func prozent(saetze: [String], woerter: [Wort], sprache: String = "en",
                               regeln: AbgleichRegeln = .standard) -> Int {
        let teil = TeilText(teilId: Kennung(), nummer: 1, saetze: saetze)
        let folge = TextFolge(teile: [teil], sprache: sprache)
        let weg = Nachhinein.weg(folge: folge, woerter: woerter, regeln: regeln)
        let getroffen = Set(weg.filter { $0.trifft }.compactMap { $0.marke })
        return prozent(folge: folge, teil: 0, getroffen: getroffen) ?? 0
    }

    /// Abdeckung eines Teils der Folge aus den getroffenen Marken (nil bei Teil ohne Text).
    static func prozent(folge: TextFolge, teil: Int, getroffen: Set<Int>) -> Int? {
        prozent(folge: folge, marken: folge.teilBereiche[teil], getroffen: getroffen)
    }

    /// Abdeckung eines Satzes eines Teils der Folge (nil, wenn der Satz keine Marken hat). Gleich gezählt wie der ganze Teil.
    static func prozent(folge: TextFolge, teil: Int, satz: Int, getroffen: Set<Int>) -> Int? {
        let bereich = folge.teilBereiche[teil]
        let imSatz = bereich.filter { folge.marken[$0].satz == satz }
        guard let erste = imSatz.first, let letzte = imSatz.last else { return nil }
        return prozent(folge: folge, marken: erste..<(letzte + 1), getroffen: getroffen)
    }

    /// Abdeckung über die Marken `bereich` der Folge (nil, wenn leer).
    static func prozent(folge: TextFolge, marken bereich: Range<Int>, getroffen: Set<Int>) -> Int? {
        guard !bereich.isEmpty else { return nil }
        // Marken je Wort (Satz, Wort im Satz) zählen.
        var jeWort: [Int: (alle: Int, gesagt: Int)] = [:]
        for i in bereich {
            let m = folge.marken[i]
            let schluessel = m.satz * 100_000 + m.wortImSatz
            var z = jeWort[schluessel] ?? (0, 0)
            z.alle += 1
            if getroffen.contains(i) { z.gesagt += 1 }
            jeWort[schluessel] = z
        }
        let gesagt = jeWort.values.filter { $0.gesagt * 2 >= $0.alle && $0.gesagt > 0 }.count
        return gesagt * 100 / jeWort.count
    }
}
