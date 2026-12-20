import Foundation

// Auftrag E08: Vorschau-Filme der anderen Kameras. Jede Rechnung dazu steht hier, genau einmal.
//
// Ablauf: Nach dem Stopp macht die Kamera aus dem Clip eine kleine Datei (die App, mit kleiner Auflösung). Der Kern teilt
// deren BYTES in genau so viele Stücke, wie `KopplungTakt.erwarteteStuecke(dauerMs:)` aus der Dauer des Clips ergibt (die Regie
// kennt die Zahl aus dem Clip, ohne dass die Kamera sie schickt). Die Regie legt die Stücke ab; sind alle da, hängt sie sie
// in der Reihenfolge aneinander: das ist wieder genau die Datei der Kamera. Ein Film mit Zeit-Schnitten wäre eine eigene
// Bearbeitung auf beiden Seiten; Bytes brauchen auf der Regie keinen Film-Code und lassen sich Stück für Stück wiederholen.
//
// Die Vorschau hat dieselbe Zeit wie das Original (ms ab dem ersten Bild): `BauPlan` nimmt sie von selbst, sobald
// `Clip.vorschauDateiname` gesetzt ist und die Datei vorhanden ist.

/// Die Regeln für Vorschau-Dateien und ihre Stücke.
public enum VorschauRegel {
    /// So groß darf ein Stück höchstens sein: deutlich unter dem Rahmen (`Rahmen.hoechstBytes`, 4 MiB samt Kopf).
    public static let stueckHoechstBytes = 3 * 1024 * 1024

    /// Endung der Vorschau-Datei.
    public static let endung = "mp4"

    /// Name der Vorschau-Datei zu einem Clip-Namen: „B_001.mov“ → „B_001_vorschau.mp4“. Er liegt neben dem Original,
    /// ohne Ordner (`schema/clip.schema.json`).
    public static func dateiname(zu clipDateiname: String) -> String {
        let name = clipDateiname.split(separator: "/").last.map(String.init) ?? clipDateiname
        var stamm = name
        if let punkt = name.lastIndex(of: "."), punkt != name.startIndex {
            stamm = String(name[name.startIndex..<punkt])
        }
        return stamm + "_vorschau." + endung
    }

    /// Wie viele Stücke zu einem Clip gehören (jedes Stück steht für etwa 6 s Film).
    public static func anzahl(dauerMs: Int) -> Int {
        KopplungTakt.erwarteteStuecke(dauerMs: dauerMs)
    }

    /// Passt eine Datei dieser Größe in `anzahl` Stücke, jedes höchstens `stueckHoechstBytes`? Sonst ist die Vorschau dieses
    /// Clips nicht möglich (die App macht eine kleinere Datei, oder die Vorschau entfällt).
    public static func passt(bytes: Int, anzahl: Int) -> Bool {
        guard anzahl >= 1, bytes >= anzahl else { return false }
        // Das größte Stück ist aufgerundet bytes / anzahl.
        let groesstes = (bytes + anzahl - 1) / anzahl
        return groesstes <= stueckHoechstBytes
    }

    /// Die Bytes von Stück `stueck` (ab 1) einer Datei mit `bytes` Bytes, geteilt in `anzahl` Stücke. Die Bereiche schließen
    /// lückenlos aneinander an und decken die Datei genau ab. nil bei einer Nummer außerhalb von 1…anzahl.
    public static func bereich(stueck: Int, anzahl: Int, bytes: Int) -> Range<Int>? {
        guard anzahl >= 1, bytes >= 0, (1...anzahl).contains(stueck) else { return nil }
        let von = (stueck - 1) * bytes / anzahl
        let bis = stueck * bytes / anzahl
        return von..<bis
    }

    /// Alle Stücke einer Datei (zum Prüfen und für Tests; die App liest die Bereiche einzeln aus der Datei).
    public static func teilen(_ daten: Data, anzahl: Int) -> [Data]? {
        guard anzahl >= 1 else { return nil }
        var stuecke: [Data] = []
        for s in 1...anzahl {
            guard let r = bereich(stueck: s, anzahl: anzahl, bytes: daten.count) else { return nil }
            stuecke.append(daten.subdata(in: (daten.startIndex + r.lowerBound)..<(daten.startIndex + r.upperBound)))
        }
        return stuecke
    }

    /// Die Stücke in der Reihenfolge 1…anzahl aneinanderhängen. nil, wenn eines fehlt.
    public static func zusammensetzen(_ stuecke: [Int: Data], anzahl: Int) -> Data? {
        guard anzahl >= 1 else { return nil }
        var ganz = Data()
        for s in 1...anzahl {
            guard let d = stuecke[s] else { return nil }
            ganz.append(d)
        }
        return ganz
    }
}
