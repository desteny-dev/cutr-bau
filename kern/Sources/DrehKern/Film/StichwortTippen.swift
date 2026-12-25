import Foundation

/// Auftrag DR: Stichworte direkt auf der Dreh-Seite schreiben (ohne Plan, `plan/soll_dreh/soll_3`). Jede Zeile ist ein Stichwort,
/// Return macht das nächste. Hier steht nur, was aus dem Getippten wird; gespeichert wird im `FreiDrehen`-Weg der App.
public enum StichwortTippen {
    /// Eine Zeile hat jetzt diesen Text: Steckt ein Return darin (getippt oder mit eingefügt), wird sie an ihm geteilt. Leer bleibt
    /// dabei höchstens die Zeile, in der weitergeschrieben wird: Kommt ein zweites Return an, bevor die Schreibmarke umgezogen ist,
    /// entsteht keine zweite leere Zeile.
    /// - Returns: alle Zeilen und die Stelle, an der weitergeschrieben wird.
    public static func getippt(_ zeilen: [String], stelle: Int, text: String) -> (zeilen: [String], stelle: Int) {
        guard zeilen.indices.contains(stelle) else { return (zeilen: zeilen, stelle: stelle) }
        let teile = text.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline }).map { String($0) }
        var neu = zeilen
        neu.replaceSubrange(stelle...stelle, with: teile)
        guard teile.count > 1 else { return (zeilen: neu, stelle: stelle) }
        // Return ganz vorn in einer Zeile: darüber entsteht eine leere, dort geht es weiter.
        let davor = teile.count == 2 && istLeer(teile[0])
        let weiter = davor ? stelle : stelle + teile.count - 1
        let rest = ohneLeere(neu, stelle: weiter)
        return (zeilen: rest.zeilen, stelle: rest.stelle ?? weiter)
    }

    /// Ohne leere Zeilen, außer der, in der geschrieben wird (`stelle`; dahinter = noch keine Zeile, nil = es wird nicht geschrieben).
    public static func ohneLeere(_ zeilen: [String], stelle: Int?) -> (zeilen: [String], stelle: Int?) {
        let bleiben = zeilen.indices.filter { $0 == stelle || !istLeer(zeilen[$0]) }
        let neu = stelle.map { alt in bleiben.filter { $0 < alt }.count }
        return (zeilen: bleiben.map { zeilen[$0] }, stelle: neu)
    }

    /// So viele Zeilen stehen beim Schreiben da: alle und darunter eine leere zum Weiterschreiben, außer es ist schon eine leer.
    public static func gezeigt(_ zeilen: [String]) -> Int {
        zeilen.contains { istLeer($0) } ? zeilen.count : zeilen.count + 1
    }

    private static func istLeer(_ zeile: String) -> Bool { zeile.allSatisfy { $0.isWhitespace } }

    /// Was gespeichert wird: ohne leere Zeilen und ohne Leerraum am Rand.
    public static func fertig(_ zeilen: [String]) -> [String] {
        zeilen.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}
