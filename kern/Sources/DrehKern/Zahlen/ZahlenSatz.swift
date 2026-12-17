import Foundation

/// Ein Stück einer Nebenzeile (Auftrag D6, Punkt 2): Zahlen stehen fett, gleich groß wie die Zeile.
public struct ZahlenSatzTeil: Equatable, Sendable {
    public let text: String
    public let fett: Bool

    public init(text: String, fett: Bool) {
        self.text = text
        self.fett = fett
    }
}

/// Die Regel „die Zahl fett“ für jede Nebenzeile („+429 in 7 Tagen“, „+18 % zur Vorwoche“, „Ø 1.949 am Tag“, „1.200 → 1.230“).
/// Fett ist jedes Wort mit einer Ziffer und ein „%“ direkt dahinter; die Zahl einer Dauer („in 7 Tagen“) und alles andere bleibt normal. Die Oberfläche setzt nur die Stücke
/// zusammen. Die Stücke ergeben aneinandergehängt immer genau die Zeile.
public enum ZahlenSatz {
    public static func teile(_ zeile: String) -> [ZahlenSatzTeil] {
        let woerter = zeile.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        var fettWoerter: [Bool] = []
        for (stelle, wort) in woerter.enumerated() {
            let istDauer = stelle > 0 && woerter[stelle - 1] == "in"
            let hatZiffer = wort.contains { $0.isNumber } && !istDauer
            let prozentNachZahl = wort == "%" && (fettWoerter.last ?? false)
            fettWoerter.append(hatZiffer || prozentNachZahl)
        }
        var teile: [ZahlenSatzTeil] = []
        for (stelle, wort) in woerter.enumerated() {
            let fett = fettWoerter[stelle]
            let abstand = stelle < woerter.count - 1 ? " " : ""
            if let letztes = teile.last, letztes.fett == fett {
                teile[teile.count - 1] = ZahlenSatzTeil(text: letztes.text + wort + abstand, fett: fett)
            } else {
                teile.append(ZahlenSatzTeil(text: wort + abstand, fett: fett))
            }
        }
        return teile
    }
}
