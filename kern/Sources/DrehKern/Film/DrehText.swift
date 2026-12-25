import Foundation

// Auftrag DN: Wie der Text unter der Info-Zone steht (`plan/soll_dreh/soll_1` bis `soll_3`). In Ruhe steht die erste sichtbare Zeile
// ganz und mit Abstand unter der Trennlinie, darüber ist nichts zu sehen; weich ausgeblendet wird nur, was gerade durchläuft.
// Dafür gehört der Abstand davor zu jeder Zeile: Rollt die Seite eine Zeile an den oberen Rand, steht ihr Abstand mit da.

public enum DrehText {
    /// So weit steht die oberste Zeile in Ruhe unter der Linie: Text zum Ablesen, Stichworte.
    public static let ruhe = 14.0
    public static let ruheStichwort = 20.0
    /// So breit blendet der Rand aus. Nie breiter als der Abstand in Ruhe, sonst liegt er auf der ersten Zeile.
    public static let kante = 12.0
    /// Zwischen zwei Sätzen; hinter der roten Linie; zwischen zwei Stichworten (wächst mit der Schrift).
    static let zwischen = 8.0
    static let nachLinie = 14.0
    public static let zwischenStichworten = 9.0

    /// Über dem Satz, der dran ist, bleibt der davor stehen, wenn drei große Zeilen Platz haben. `gross`: wie groß er höchstens wird
    /// (im Schnitt nimmt nichts auf, dort bleibt er bei `textJetzt`).
    public static func davorPasst(hoehe: Double, faktor: Double, gross: Double = DrehAufteilung.textAufnahme) -> Bool {
        hoehe >= 5 * gross * faktor
    }

    /// Die Zeile, die in Ruhe oben steht.
    public static func oben(_ text: FilmText, davorPasst: Bool) -> Int { oben(aktiv: text.aktiv, davorPasst: davorPasst) }

    /// Dasselbe für Sätze ohne `FilmText` (der mitlaufende Text im Schnitt).
    public static func oben(aktiv: Int?, davorPasst: Bool) -> Int {
        guard let aktiv else { return 0 }
        return max(0, davorPasst ? aktiv - 1 : aktiv)
    }

    /// Der Abstand über einer Zeile, er gehört zu ihr.
    public static func abstandDavor(_ stelle: Int, in text: FilmText, oben: Int, faktor: Double) -> Double {
        if text.stichworte { return abstandStichwort(stelle, oben: oben, faktor: faktor) }
        if let linie = text.linieNach, stelle == linie + 1, stelle != oben { return nachLinie }
        return abstandDavor(stelle, oben: oben)
    }

    /// Der Abstand über einem Satz, ohne rote Linie und Stichworte.
    public static func abstandDavor(_ stelle: Int, oben: Int) -> Double {
        stelle == 0 || stelle == oben ? ruhe : zwischen
    }

    /// Der freie Platz unter der letzten Zeile: so viel, dass auch sie allein ganz nach oben rollen kann. Mit weniger bliebe das
    /// Rollen vorher stehen, und die Linie schnitte mitten durch eine Zeile.
    public static func untenFrei(hoehe: Double) -> Double {
        max(32, hoehe - ruhe)
    }

    // MARK: Schriftgröße

    /// Das Wort eines Stichworts beginnt so weit rechts von seinem Punkt (wächst mit der Schrift).
    public static let einzugStichwort = 20.0
    /// Kleiner wird die Schrift nicht, auch nicht für ein endlos langes Wort (eine Internet-Adresse): Das bricht dann doch um.
    public static let schriftKleinst = 12.0
    /// Bleibt am Rand frei: die Schreibmarke und was beim Runden verloren geht.
    static let randLuft = 2.0

    /// Die Größe des Soll für eine Zeile: der Satz, der dran ist, groß (während der Aufnahme noch größer), alles andere ruhig.
    public static func sollSchrift(stichworte: Bool, dran: Bool, laeuft: Bool) -> Double {
        if stichworte { return DrehAufteilung.textStichwort }
        if !dran { return DrehAufteilung.textRuhig }
        return laeuft ? DrehAufteilung.textAufnahme : DrehAufteilung.textJetzt
    }

    /// Die Schriftgröße, in der auch das längste Wort in eine Zeile passt: die gewünschte oder die größte, bei der es noch passt.
    /// `messen` sagt, wie breit das breiteste Wort in einer Größe ist (die Schrift des iPhones läuft klein enger als groß, darum
    /// wird in jeder Größe gemessen und nicht hochgerechnet). Wie der Text gemerkt eingestellt ist, bleibt davon unberührt.
    public static func passend(_ gewuenscht: Double, breite: Double, stichworte: Bool, messen: (Double) -> Double) -> Double {
        let platz = breite - randLuft
        guard gewuenscht.isFinite, gewuenscht > schriftKleinst, platz > 0 else { return gewuenscht }
        var punkte = gewuenscht
        for _ in 0..<12 {
            let einzug = stichworte ? einzugStichwort * punkte / DrehAufteilung.textStichwort : 0
            let braucht = messen(punkte) + einzug
            guard braucht.isFinite, braucht > platz else { return punkte }
            punkte *= min(platz / braucht, 0.995)
            if punkte <= schriftKleinst { return schriftKleinst }
        }
        return punkte
    }

    /// Was in einer Zeile stehen muss: die Wörter. Hinter einem Bindestrich zwischen Buchstaben darf die Zeile wechseln.
    public static func woerter(_ zeilen: [String]) -> Set<String> {
        var alle: Set<String> = []
        for zeile in zeilen {
            for wort in zeile.split(whereSeparator: { $0.isWhitespace && $0 != "\u{00A0}" && $0 != "\u{202F}" }) {
                let zeichen = Array(wort)
                var teil = ""
                for (stelle, z) in zeichen.enumerated() {
                    teil.append(z)
                    guard z == "-", stelle > 0, stelle + 1 < zeichen.count else { continue }
                    if zeichen[stelle - 1].isLetter, zeichen[stelle + 1].isLetter {
                        alle.insert(teil)
                        teil = ""
                    }
                }
                if !teil.isEmpty { alle.insert(teil) }
            }
        }
        return alle
    }

    // MARK: Beim Schreiben

    /// Beim Schreiben von Stichworten: die Zeile, die oben steht, damit die Zeile mit der Schreibmarke ganz zu sehen ist und oben
    /// keine angeschnitten wird. Es bleibt so viel davor stehen, wie Platz hat. nil: Die Zeile ist höher als der Platz, dann folgt
    /// das iPhone selbst der Schreibmarke.
    public static func obenBeimSchreiben(stelle: Int, hoehen: [Double], feld: Double, faktor: Double) -> Int? {
        guard hoehen.indices.contains(stelle) else { return 0 }
        var belegt = ruheStichwort + hoehen[stelle]
        guard belegt <= feld else { return nil }
        var oben = stelle
        while oben > 0 {
            belegt += hoehen[oben - 1] + zwischenStichworten * faktor
            // Unter der Schreibmarke blendet der Rand aus.
            guard belegt + kante <= feld else { break }
            oben -= 1
        }
        return oben
    }

    /// Der Abstand über einem Stichwort beim Schreiben.
    public static func abstandStichwort(_ stelle: Int, oben: Int, faktor: Double) -> Double {
        stelle == 0 || stelle == oben ? ruheStichwort : zwischenStichworten * faktor
    }
}
