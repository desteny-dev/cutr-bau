import Foundation

/// Eine Dauer als Text. Nur hier wird aus Millisekunden eine Dauer-Anzeige (Regel 34, Prüfung FP1 M7).
/// Uhrzeiten („18:00“) sind keine Dauer und stehen bei `Ortszeit`.
public enum DauerText {
    /// „m:ss“, ab einer Stunde „h:mm:ss“; auf ganze Sekunden gerundet (halbe aufwärts), negativ zählt als 0.
    /// Beispiele: 59 600 ms → „1:00“, 399 500 ms → „6:40“, 3 700 000 ms → „1:01:40“.
    public static func uhr(ms: Int) -> String {
        uhr(sekunden: (max(0, ms) + 500) / 1000)
    }

    /// Wie `uhr(ms:)`, aus ganzen Sekunden (wer anders runden muss, rechnet die Sekunden selbst).
    public static func uhr(sekunden: Int) -> String {
        let gesamt = max(0, sekunden)
        let s = gesamt % 60
        let m = (gesamt / 60) % 60
        let h = gesamt / 3600
        if h > 0 {
            return String(h) + ":" + Ziffern.text(m, 2) + ":" + Ziffern.text(s, 2)
        }
        return String(m) + ":" + Ziffern.text(s, 2)
    }

    /// „0:31,2“: mit Zehnteln, für alles, was gerade mit dem Finger eingestellt wird. Gerundet wie `uhr(ms:)`.
    public static func uhrZehntel(ms: Int) -> String {
        let zehntel = (max(0, ms) + 50) / 100
        return uhr(sekunden: zehntel / 10) + "," + String(zehntel % 10)
    }

    /// Eine Abweichung mit Vorzeichen (Konzept DA 2.10): „+1:00“, „−1:00“ (echtes Minuszeichen), „± 0“, wenn sie auf ganze Sekunden
    /// gerundet null ist. Gerundet wie `uhr(ms:)` (halbe aufwärts, nach dem Betrag).
    public static func abweichung(ms: Int) -> String {
        let sekunden = (abs(ms) + 500) / 1000
        if sekunden == 0 { return "± 0" }
        return (ms > 0 ? "+" : "\u{2212}") + uhr(sekunden: sekunden)
    }

    /// „23 s“: ganze Sekunden (halbe aufwärts), negativ zählt als 0. Für kurze Stücke wie einen Take.
    public static func sekunden(ms: Int) -> String {
        String((max(0, ms) + 500) / 1000) + " s"
    }

    /// „0 h 52“, „2 h 10“ (Minuten immer zweistellig), z. B. wie lange Akku oder Speicher reichen.
    public static func stundenMinuten(minuten: Int) -> String {
        let m = max(0, minuten)
        return String(m / 60) + " h " + Ziffern.text(m % 60, 2)
    }
}
