import Foundation

/// Auftrag DR: Stichworte direkt auf der Dreh-Seite schreiben (ohne Plan, `plan/soll_dreh/soll_3`). Jede Zeile ist ein Stichwort,
/// Return macht das nächste. Hier steht nur, was aus dem Getippten wird; gespeichert wird im `FreiDrehen`-Weg der App.
public enum StichwortTippen {
    /// Eine Zeile hat jetzt diesen Text: Steckt ein Return darin (getippt oder mit eingefügt), wird sie an ihm geteilt.
    /// - Returns: alle Zeilen und die Stelle, an der weitergeschrieben wird.
    public static func getippt(_ zeilen: [String], stelle: Int, text: String) -> (zeilen: [String], stelle: Int) {
        guard zeilen.indices.contains(stelle) else { return (zeilen: zeilen, stelle: stelle) }
        let teile = text.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline }).map { String($0) }
        var neu = zeilen
        neu.replaceSubrange(stelle...stelle, with: teile)
        return (zeilen: neu, stelle: stelle + teile.count - 1)
    }

    /// Was gespeichert wird: ohne leere Zeilen und ohne Leerraum am Rand.
    public static func fertig(_ zeilen: [String]) -> [String] {
        zeilen.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}
