import Foundation

/// Text in Zeilen teilen: Zeilenenden `\n` (Linux, Mac, App) und `\r\n` (Windows, PC-Helfer, Übergabe-Ordner) gleich behandeln.
/// Die einzige Stelle dieser Regel (D8F): Wer im Kern Text oder Dateien zeilenweise liest (Ereignisse, Absätze …), geht hierüber.
///
/// Warum nicht `components(separatedBy: "\n")`: Swift zählt `\r\n` als *ein* Zeichen, das nicht gleich `\n` ist. Ein Text mit
/// Windows-Zeilenenden ergab dann nur eine einzige „Zeile“ (und ein Zugriff auf Zeile 3 stürzte ab). Hier wird auf den
/// Unicode-Werten gearbeitet (`\n` = 0x0A, `\r` = 0x0D), nie auf Zeichen.
public enum Zeilen {
    /// Ein einzelnes `\r` (alte Mac-Dateien) zählt nicht als Zeilenende; nur `\n` und `\r\n`.
    static let lf: UInt8 = 0x0A
    static let cr: UInt8 = 0x0D

    /// Der Text mit `\n` als einzigem Zeilenende (`\r\n` → `\n`).
    public static func vereinheitlicht(_ text: String) -> String {
        let bytes = Array(text.utf8)
        guard bytes.contains(cr) else { return text }
        var neu: [UInt8] = []
        neu.reserveCapacity(bytes.count)
        for (stelle, b) in bytes.enumerated() where !(b == cr && stelle + 1 < bytes.count && bytes[stelle + 1] == lf) {
            neu.append(b)
        }
        return String(decoding: neu, as: UTF8.self)
    }

    /// Die Zeilen eines Texts ohne Zeilenende. Ein Text, der mit einem Zeilenende endet, hat keine leere letzte Zeile;
    /// leere Zeilen mitten im Text bleiben (als leere Texte). Der leere Text hat keine Zeilen.
    public static func teilen(_ text: String) -> [String] {
        let gelesen = teilen(daten: Data(text.utf8))
        var zeilen = gelesen.zeilen.map { String(decoding: $0, as: UTF8.self) }
        if !gelesen.rest.isEmpty { zeilen.append(String(decoding: gelesen.rest, as: UTF8.self)) }
        return zeilen
    }

    /// Die Absätze eines Texts: durch Leerzeilen getrennt, ohne Leerraum außen, leere fallen weg.
    public static func absaetze(_ text: String) -> [String] {
        var ergebnis: [String] = []
        var aktuell: [String] = []
        func abschliessen() {
            let absatz = aktuell.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !absatz.isEmpty { ergebnis.append(absatz) }
            aktuell = []
        }
        for zeile in teilen(text) {
            if zeile.trimmingCharacters(in: .whitespaces).isEmpty { abschliessen() } else { aktuell.append(zeile) }
        }
        abschliessen()
        return ergebnis
    }

    /// Die vollständigen Zeilen einer Datei (jede endet mit `\n`, ein `\r` davor wird entfernt) und der Rest danach
    /// (eine Zeile ohne Zeilenende, z. B. abgeschnitten; leer, wenn die Datei mit einem Zeilenende endet).
    public static func teilen(daten: Data) -> (zeilen: [Data], rest: Data) {
        let bytes = [UInt8](daten)
        var zeilen: [Data] = []
        var anfang = 0
        for (stelle, b) in bytes.enumerated() where b == lf {
            var ende = stelle
            if ende > anfang, bytes[ende - 1] == cr { ende -= 1 }
            zeilen.append(Data(bytes[anfang..<ende]))
            anfang = stelle + 1
        }
        return (zeilen, Data(bytes[anfang...]))
    }
}
