import Foundation

/// Ergebnis des Datei-Vorschlags für ein Video.
public struct DateiAuswahl: Hashable, Sendable {
    /// Erwarteter Name ohne Endung, z. B. `D13` oder `D12_S1`; nil ohne Folge-Plakette.
    public var erwarteterName: String?
    /// Die eine passende Datei; nil, wenn keine oder mehrere passen.
    public var vorschlag: Datei?
    /// Alle Dateien des Kanals (und ohne Kanal), neueste zuerst – für „Andere Datei“.
    public var alle: [Datei]
}

/// Datei-Vorschlag (Auftrag P04, Punkt 5).
public enum DateiVorschlag {
    /// Trennzeichen nach dem erwarteten Namen (`D13_final`, `D13-v2`, `D13 final`, `D13.v2`).
    static let trenner: Set<Character> = ["_", "-", " ", "."]

    /// Erwarteter Name: die Folge-Plakette (`D13`); bei Shorts die Plakette des Originals und die laufende Nummer (`D12_S1`).
    /// Laufende Nummer = Platz unter den Shorts desselben Originals nach Anlage-Zeit (auch die im Papierkorb,
    /// damit sich die Namen schon gerenderter Dateien nie verschieben).
    public static func erwarteterName(video: Video, formate: [Format], videos: [Video]) -> String? {
        var alle = videos
        if !alle.contains(where: { $0.id == video.id }) { alle.append(video) }
        guard let kuerzel = FolgeFarbe.kuerzel(von: video, formate: formate, videos: alle) else { return nil }
        guard let nummer = FolgeFarbe.shortNummer(von: video, videos: alle) else { return kuerzel }
        return kuerzel + "_S" + String(nummer)
    }

    /// Passt die Datei zum erwarteten Namen und zum Bildformat des Videos?
    /// Name ohne Endung, Groß/klein egal: genau der erwartete Name oder er und danach ein Trennzeichen.
    /// Bei einem Langvideo zählt eine Short-Datei (`D13_S1`) nicht.
    public static func passt(_ datei: Datei, erwarteterName: String, art: VideoArt) -> Bool {
        guard datei.bildformat == art.bildformat else { return false }
        let stamm = TextRegel.ohneEndung(datei.name).lowercased()
        let erwartet = erwarteterName.lowercased()
        guard stamm.hasPrefix(erwartet) else { return false }
        let rest = stamm.dropFirst(erwartet.count)
        guard let erstes = rest.first else { return true }
        guard trenner.contains(erstes) else { return false }
        if art != .short, istShortMarke(rest.dropFirst()) { return false }
        return true
    }

    /// Vorschlag nur, wenn genau eine Datei passt; sonst kein Vorschlag. `alle` immer neueste zuerst.
    public static func vorschlagen(video: Video, dateien: [Datei], formate: [Format], videos: [Video]) -> DateiAuswahl {
        let alle = dateien
            .filter { $0.kanalId == nil || $0.kanalId == video.kanalId }
            .sorted { $0.geaendertAm != $1.geaendertAm ? $0.geaendertAm > $1.geaendertAm : $0.name < $1.name }
        let name = erwarteterName(video: video, formate: formate, videos: videos)
        let passende = name.map { erwartet in alle.filter { passt($0, erwarteterName: erwartet, art: video.art) } } ?? []
        return DateiAuswahl(erwarteterName: name, vorschlag: passende.count == 1 ? passende[0] : nil, alle: alle)
    }

    /// Beginnt der Text mit `s` und Ziffern, danach Ende oder Trennzeichen? (klein geschrieben)
    static func istShortMarke(_ text: Substring) -> Bool {
        guard text.first == "s" else { return false }
        let nachS = text.dropFirst()
        let ziffern = nachS.prefix { $0.isASCII && $0.isNumber }
        guard !ziffern.isEmpty else { return false }
        let danach = nachS.dropFirst(ziffern.count)
        return danach.first.map { trenner.contains($0) } ?? true
    }
}
