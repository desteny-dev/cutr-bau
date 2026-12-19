import Foundation

/// Eine Zeile auf Start: ein Format (oder „Einzeln“) mit „erledigt / Ziel“.
public struct TaktZeile: Hashable, Sendable {
    /// Das Format; nil = „Einzeln“ (Videos ohne Format).
    public var formatId: Kennung?
    public var name: String
    public var erledigt: Int
    public var ziel: Int
    public var zeitraum: Zeitraum
    /// Beginn des Zeitraums (eingeschlossen).
    public var von: Zeitpunkt
    /// Ende des Zeitraums (ausgeschlossen).
    public var bis: Zeitpunkt

    public init(formatId: Kennung?, name: String, erledigt: Int, ziel: Int, zeitraum: Zeitraum, von: Zeitpunkt, bis: Zeitpunkt) {
        self.formatId = formatId
        self.name = name
        self.erledigt = erledigt
        self.ziel = ziel
        self.zeitraum = zeitraum
        self.von = von
        self.bis = bis
    }

    /// Text wie auf Start: „2 / 3“.
    public var text: String { "\(erledigt) / \(ziel)" }

    /// Höchstens so viele Kugeln zeigt eine Zeile; bei größerem Ziel bleibt es bei Text und Balken (Auftrag D9).
    public static let hoechstensKugeln = 10

    /// Die Kugeln der Zeile (Auftrag D9: statt „2 von 3“): eine je Video des Ziels, in Reihenfolge;
    /// true = erledigt (gefüllt), false = offen (leer). nil, wenn das Ziel 0 ist oder mehr als `hoechstensKugeln`.
    public var kugeln: [Bool]? {
        guard ziel > 0, ziel <= Self.hoechstensKugeln else { return nil }
        let voll = min(max(erledigt, 0), ziel)
        return (0..<ziel).map { $0 < voll }
    }

    /// Erledigte Videos über dem Ziel („+1“ hinter den Kugeln); 0, wenn das Ziel nicht überschritten ist.
    public var mehrAlsZiel: Int { max(0, erledigt - max(ziel, 0)) }
}

/// Der Takt: je Format, wie viele Videos im laufenden Zeitraum online gegangen sind.
public enum Takt {
    /// Zeitzone, wenn nichts anderes angegeben ist.
    public static let standardZeitzone: TimeZone = TimeZone(identifier: "Europe/Vienna") ?? TimeZone(secondsFromGMT: 0)!

    /// Name der Zeile für Videos ohne Format.
    public static let nameEinzeln = "Einzeln"

    /// Je Format des Kanals eine Zeile (in der Reihenfolge von `formate`), danach „Einzeln“, wenn der Kanal dafür ein Ziel hat.
    /// Erledigt = Videos des Formats ohne Original (Shorts zählen nicht), deren erster Post im Zeitraum liegt.
    /// Mit `plattform` zählt nur der erste Post auf dieser Plattform (Filter auf Start, Auftrag D2).
    /// Videos und Formate im Papierkorb zählen nicht.
    public static func zeilen(
        kanal: Kanal,
        formate: [Format],
        videos: [Video],
        jetzt: Zeitpunkt,
        zeitzone: TimeZone = standardZeitzone,
        plattform: Plattform? = nil
    ) -> [TaktZeile] {
        let videosDesKanals = videos.ohnePapierkorb.filter { $0.kanalId == kanal.id && $0.originalId == nil }
        var zeilen: [TaktZeile] = []
        for format in formate.ohnePapierkorb where format.kanalId == kanal.id {
            zeilen.append(zeile(
                formatId: format.id, name: format.name, ziel: format.taktZiel,
                videos: videosDesKanals, jetzt: jetzt, zeitzone: zeitzone, plattform: plattform))
        }
        if let ziel = kanal.taktEinzeln {
            zeilen.append(zeile(
                formatId: nil, name: nameEinzeln, ziel: ziel,
                videos: videosDesKanals, jetzt: jetzt, zeitzone: zeitzone, plattform: plattform))
        }
        return zeilen
    }

    /// Der laufende Zeitraum um `jetzt`: Woche (Montag 00:00 bis Montag 00:00) oder Monat, in der Zeitzone.
    public static func zeitraum(_ zeitraum: Zeitraum, um jetzt: Zeitpunkt, zeitzone: TimeZone = standardZeitzone) -> (von: Zeitpunkt, bis: Zeitpunkt) {
        let heute = Kalendertag(zeitpunkt: jetzt, zeitzone: zeitzone)
        switch zeitraum {
        case .woche:
            return (heute.montag.beginn(in: zeitzone), heute.montag.plus(tage: 7).beginn(in: zeitzone))
        case .monat:
            return (heute.monatsErster.beginn(in: zeitzone), heute.monatsErster.plus(monate: 1).beginn(in: zeitzone))
        }
    }

    private static func zeile(
        formatId: Kennung?,
        name: String,
        ziel: TaktZiel,
        videos: [Video],
        jetzt: Zeitpunkt,
        zeitzone: TimeZone,
        plattform: Plattform?
    ) -> TaktZeile {
        let (von, bis) = zeitraum(ziel.zeitraum, um: jetzt, zeitzone: zeitzone)
        let erledigt = videos.filter { video in
            guard video.formatId == formatId, let erster = video.ersterPost(auf: plattform) else { return false }
            return erster >= von && erster < bis
        }.count
        return TaktZeile(
            formatId: formatId, name: name, erledigt: erledigt, ziel: ziel.anzahl,
            zeitraum: ziel.zeitraum, von: von, bis: bis)
    }
}
