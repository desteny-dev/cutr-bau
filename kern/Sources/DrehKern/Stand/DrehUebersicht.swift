import Foundation

// Der Tab Dreh als Arbeits-Dashboard (Auftrag D5, Punkt 6) und der Rhythmus mit Kalender-Ansicht (Punkt 7).
// Die Oberfläche rechnet nichts: Aufteilung des Rasters, Stand-Zeichen, Verzug, Wochen- und Monatsansicht samt
// verschobener Videos, „zuletzt gedreht“ und die Wahl des Zeitraums kommen von hier. Jede Regel steht nur hier.

// MARK: - Raster der Formate

/// Aufteilung der Formate-Kacheln in Reihen: ausgewogen, nie eine einzelne verlorene Kachel am Rand.
public enum FormateRaster {
    /// So viele Kacheln stehen höchstens in einer Reihe.
    public static let spaltenMax = 3

    /// So viele Kacheln stehen in jeder Reihe: Die Zahl der Reihen ist so klein wie möglich, die Kacheln sind so gleichmäßig
    /// verteilt, dass sich zwei Reihen um höchstens eine Kachel unterscheiden (die längeren stehen oben).
    /// 1 → [1] · 2 → [2] · 3 → [3] · 4 → [2, 2] · 5 → [3, 2] · 6 → [3, 3] · 7 → [3, 2, 2] · 8 → [3, 3, 2] · 9 → [3, 3, 3].
    /// Eine Reihe mit weniger Kacheln steht mittig (das macht die Oberfläche).
    public static func reihen(anzahl: Int) -> [Int] {
        guard anzahl > 0 else { return [] }
        let zeilen = (anzahl + spaltenMax - 1) / spaltenMax
        let basis = anzahl / zeilen
        let rest = anzahl % zeilen
        var reihen: [Int] = []
        for stelle in 0..<zeilen {
            reihen.append(stelle < rest ? basis + 1 : basis)
        }
        return reihen
    }

    /// Die Elemente nach `reihen(anzahl:)` in Reihen geteilt.
    public static func aufteilen<T>(_ elemente: [T]) -> [[T]] {
        var ergebnis: [[T]] = []
        var start = 0
        for laenge in reihen(anzahl: elemente.count) {
            ergebnis.append(Array(elemente[start..<(start + laenge)]))
            start += laenge
        }
        return ergebnis
    }
}

// MARK: - Ring eines Formats

/// Der Ring eines Formats im Tab Dreh (Auftrag D8, Punkt 5): Er füllt sich nach dem Takt, in der Mitte steht „2/3“
/// (`FormatAktivitaet.zahl`). Die Füllung ist die einzige Rechnung dazu und steht nur hier.
public enum FormatRing {
    /// Wie weit der Ring gefüllt ist: erledigt durch Ziel, von 0 (leer) bis 1 (voll). Ohne Ziel (0 oder weniger) bleibt er leer;
    /// ein Format, das sein Ziel übertrifft, hat einen vollen Ring (nicht mehr), und eine negative Zahl zählt als 0.
    public static func fuellung(erledigt: Int, ziel: Int) -> Double {
        guard ziel > 0 else { return 0 }
        let anteil = Double(max(erledigt, 0)) / Double(ziel)
        return min(anteil, 1)
    }
}

// MARK: - Aktivität der Formate

/// Eine Format-Kachel im Raster des Tabs Dreh: Name, Kürzel, Farbe und wie aktiv das Format ist.
public struct FormatAktivitaet: Hashable, Sendable {
    /// Das Format; nil = „Einzeln“ (Videos ohne Format).
    public var formatId: Kennung?
    public var name: String
    public var kuerzel: String
    public var farbe: FormatFarbe
    /// Der Start des letzten Drehs eines Videos dieses Formats; nil = noch nie gedreht.
    public var zuletztGedreht: Zeitpunkt?
    /// „Zuletzt gedreht: heute“, „… gestern“, „… vor 3 Tagen“, „… vor 2 Wochen“; „Noch nicht gedreht“.
    public var zuletztText: String
    /// Videos, die noch nicht online sind.
    public var offen: Int
    /// Videos, die in den letzten 30 Tagen online gegangen sind.
    public var onlineLetzte30: Int
    /// „2 online in 30 Tagen“, „Nichts online in 30 Tagen“.
    public var aktivText: String
    /// Das Format, das zuletzt gedreht wurde (höchstens eines; keins, wenn noch nie gedreht wurde).
    public var istZuletztDran: Bool
    /// Videos dieses Formats, die in dieser Woche (Montag bis Sonntag um heute) online gegangen sind.
    public var dieseWoche: Int
    /// Die eine große Zahl der Übersicht: „2/3“, wenn das Format einen Takt hat (erledigt / Ziel im laufenden Zeitraum),
    /// sonst die Videos dieser Woche („1“, „0“).
    public var zahl: String
    /// Das kleine Wort unter der Zahl: „Woche“ oder „Monat“.
    public var zahlEinheit: String
    /// „Zuletzt dran“ beim Format, das zuletzt gedreht wurde (`istZuletztDran`); sonst nil.
    public var zuletztMarke: String?
    /// Das Bildformat des Formats (seine Vorlage: hoch, quer, quadratisch); nil bei „Einzeln“ (dort gibt es kein festes).
    public var bildformat: Bildformat?
    /// Das Format hat einen Takt (ein Ziel im laufenden Zeitraum): Nur dann füllt sich der Ring.
    public var hatTakt: Bool
    /// Wie weit der Ring gefüllt ist, 0 bis 1 (`FormatRing.fuellung`): erledigt durch Ziel, ohne Takt 0.
    public var fuellung: Double
    /// So wird die Zeile vorgelesen: „60 Days, 2 von 3 in dieser Woche, zuletzt dran“.
    public var vorlesetext: String {
        var teile = [name, zahlVorlesen]
        if let zuletztMarke { teile.append(zuletztMarke.lowercased()) }
        return teile.joined(separator: ", ")
    }
    private var zahlVorlesen: String {
        let wort = zahlEinheit == DrehUebersicht.zahlEinheitMonat ? "diesem Monat" : "dieser Woche"
        if let strich = zahl.firstIndex(of: "/") {
            return String(zahl[zahl.startIndex..<strich]) + " von " + String(zahl[zahl.index(after: strich)...]) + " in " + wort
        }
        return zahl + (zahl == "1" ? " Video" : " Videos") + " in " + wort
    }
}

extension DrehUebersicht {
    /// So weit zurück zählt „online in den letzten Tagen“.
    public static let aktivTage = 30

    /// Die Kacheln der Formate des Kanals in der Reihenfolge von `formate`, dahinter „Einzeln“, wenn es solche Videos gibt.
    /// Papierkorb zählt nicht. „Zuletzt gedreht“ kommt aus den Drehs (`Dreh.start`); Drehs ohne Video (frei) zählen nicht.
    /// - Parameters:
    ///   - takt: die Takt-Zeilen des Kanals (`Takt.zeilen`); hat ein Format dort ein Ziel, zeigt die große Zahl „erledigt/Ziel“.
    ///   - bezug: der gewählte Tag (Auftrag D9: die Ringe gehören zur gewählten Woche); die Zahl ohne Takt zählt die Woche dieses
    ///     Tags. nil = die Woche von heute. „Zuletzt gedreht“ und „online in 30 Tagen“ bleiben immer von heute aus gerechnet.
    public static func aktivitaeten(
        formate: [Format], videos: [Video], drehs: [Dreh], heute: Kalendertag,
        takt: [TaktZeile] = [], zeitzone: TimeZone = Takt.standardZeitzone, bezug: Kalendertag? = nil
    ) -> [FormatAktivitaet] {
        let aktiv = videos.ohnePapierkorb
        let woche = bezug ?? heute
        var liste: [FormatAktivitaet] = []
        for format in formate.ohnePapierkorb {
            liste.append(aktivitaet(
                formatId: format.id, name: format.name, kuerzel: format.kuerzel, farbe: format.farbe,
                bildformat: format.vorlage.bildformat, videos: aktiv, drehs: drehs, heute: heute, woche: woche,
                takt: takt, zeitzone: zeitzone))
        }
        if aktiv.contains(where: { $0.formatId == nil }) {
            liste.append(aktivitaet(
                formatId: nil, name: Formate.nameEinzeln, kuerzel: FolgeFarbe.kuerzelEinzeln, farbe: .grau,
                bildformat: nil, videos: aktiv, drehs: drehs, heute: heute, woche: woche, takt: takt, zeitzone: zeitzone))
        }
        // Das Format mit dem juengsten Dreh ist „zuletzt dran“; bei gleichem Zeitpunkt das erste der Liste.
        var juengste: Int?
        for (stelle, eintrag) in liste.enumerated() {
            guard let zeit = eintrag.zuletztGedreht else { continue }
            if let bisher = juengste, let alt = liste[bisher].zuletztGedreht, alt >= zeit { continue }
            juengste = stelle
        }
        if let juengste {
            liste[juengste].istZuletztDran = true
            liste[juengste].zuletztMarke = zuletztMarke
        }
        return liste
    }

    private static func aktivitaet(
        formatId: Kennung?, name: String, kuerzel: String, farbe: FormatFarbe, bildformat: Bildformat?,
        videos: [Video], drehs: [Dreh], heute: Kalendertag, woche: Kalendertag, takt: [TaktZeile], zeitzone: TimeZone
    ) -> FormatAktivitaet {
        let eigene = videos.filter { $0.formatId == formatId }
        let kennungen = Set(eigene.map(\.id))
        let letzter = drehs.filter { dreh in
            guard let videoId = dreh.videoId else { return false }
            return kennungen.contains(videoId)
        }.map(\.start).max()
        let offen = eigene.filter { $0.posts.isEmpty }.count
        let grenze = heute.plus(tage: 1 - aktivTage)
        var online = 0
        for video in eigene {
            guard let erster = video.ersterPost else { continue }
            let tag = Kalendertag(zeitpunkt: erster, zeitzone: zeitzone)
            if tag >= grenze && tag <= heute { online += 1 }
        }
        let zuletzt: String
        if let letzter {
            zuletzt = "Zuletzt gedreht: " + vorText(Kalendertag(zeitpunkt: letzter, zeitzone: zeitzone), heute: heute)
        } else {
            zuletzt = "Noch nicht gedreht"
        }
        let aktiv = online == 0 ? "Nichts online in 30 Tagen" : String(online) + " online in 30 Tagen"
        let montag = woche.montag
        let sonntag = montag.plus(tage: 6)
        var dieseWoche = 0
        for video in eigene {
            guard let erster = video.ersterPost else { continue }
            let tag = Kalendertag(zeitpunkt: erster, zeitzone: zeitzone)
            if tag >= montag && tag <= sonntag { dieseWoche += 1 }
        }
        var zahl = String(dieseWoche)
        var einheit = zahlEinheitWoche
        var fuellung = 0.0
        var hatTakt = false
        if let zeile = takt.first(where: { $0.formatId == formatId && $0.ziel > 0 }) {
            zahl = String(zeile.erledigt) + "/" + String(zeile.ziel)
            einheit = zeile.zeitraum == .monat ? zahlEinheitMonat : zahlEinheitWoche
            fuellung = FormatRing.fuellung(erledigt: zeile.erledigt, ziel: zeile.ziel)
            hatTakt = true
        }
        return FormatAktivitaet(
            formatId: formatId, name: name, kuerzel: kuerzel, farbe: farbe, zuletztGedreht: letzter,
            zuletztText: zuletzt, offen: offen, onlineLetzte30: online, aktivText: aktiv, istZuletztDran: false,
            dieseWoche: dieseWoche, zahl: zahl, zahlEinheit: einheit, zuletztMarke: nil,
            bildformat: bildformat, hatTakt: hatTakt, fuellung: fuellung)
    }

    /// Das Wort unter der großen Zahl, wenn sie die Videos dieser Woche oder der Takt einer Woche ist.
    public static let zahlEinheitWoche = "Woche"
    /// Das Wort unter der großen Zahl, wenn der Takt des Formats ein Monat ist.
    public static let zahlEinheitMonat = "Monat"
    /// Das kleine Zeichen-Wort beim Format, das zuletzt gedreht wurde.
    public static let zuletztMarke = "Zuletzt dran"

    /// Für welchen Zeitpunkt die Ringe den Takt rechnen (Auftrag D9: die Ringe gehören zur Woche, die oben gewählt ist):
    /// am Tag von heute `jetzt`, an einem anderen gewählten Tag dessen Beginn (er liegt in dessen Woche und dessen Monat).
    /// Ein Format mit Monats-Takt zeigt so den Monat, in dem der gewählte Tag liegt.
    public static func ringZeitpunkt(
        bezug: Kalendertag, heute: Kalendertag, jetzt: Zeitpunkt, zeitzone: TimeZone = Takt.standardZeitzone
    ) -> Zeitpunkt {
        bezug == heute ? jetzt : bezug.beginn(in: zeitzone)
    }

    /// Der Titel der Liste des geöffneten Tags: „Heute, 19. Dezember“, sonst „Freitag, 18. Dezember“.
    public static func tagesTitel(_ tag: Kalendertag, heute: Kalendertag) -> String {
        let vorne = tag == heute ? "Heute" : KalenderText.wochentageLang[tag.wochentag]
        return vorne + ", " + String(tag.tag) + ". " + KalenderText.monat(tag.monat)
    }

    /// „heute“, „gestern“, „vor 3 Tagen“ (bis 13 Tage), „vor 2 Wochen“ (bis 69 Tage), danach „vor 3 Monaten“.
    /// Ein Tag in der Zukunft gilt als heute.
    public static func vorText(_ tag: Kalendertag, heute: Kalendertag) -> String {
        let tage = heute.tagNummer - tag.tagNummer
        if tage <= 0 { return "heute" }
        if tage == 1 { return "gestern" }
        if tage < 14 { return "vor " + String(tage) + " Tagen" }
        if tage < 70 { return "vor " + String(tage / 7) + " Wochen" }
        let monate = tage / 30
        return monate == 1 ? "vor 1 Monat" : "vor " + String(monate) + " Monaten"
    }
}

// MARK: - Ein Video im Streifen und im Kalender

/// Das Zeichen eines Videos im Wochenstreifen, im Monat und in der Liste des Tags (Farben: Werte `StandFarbe`). Fünf Zeichen
/// (Auftrag D9, ersetzt die fünf Stände aus D8): **geplant** grauer Ring · **in Bearbeitung** oranger Ring (früher „im Dreh“ und
/// „im Schnitt“ zusammen) · **fertig** grüner Ring · **online** grüner gefüllter Punkt · **Verzug** roter gefüllter Punkt.
/// **Verzug nur, wenn noch nicht begonnen:** Termin vorbei und das Video steht noch auf „geplant“ (Regel: `DrehUebersicht.imVerzug`).
/// Wer schon begonnen hat, zeigt seinen Stand, auch wenn er spät dran ist. Die Reihenfolge von `allCases` ist die des Ablaufs und
/// damit die der Legende im ⓘ-Pop-up (geplant → in Bearbeitung → fertig → online, dann Verzug).
public enum DrehZeichen: String, Hashable, Sendable, CaseIterable {
    /// Der Termin liegt heute oder später (oder fehlt), es ist noch nichts gedreht.
    case geplant
    /// In Bearbeitung: begonnen (ein Teil gedreht, ganz gedreht oder im Schnitt), noch keine fertige Datei.
    case inBearbeitung = "in_bearbeitung"
    /// Fertig: Die fertige Datei ist da, das Video ist noch nicht online (auch wenn der Post schon wartet).
    case fertig
    /// Online: mindestens ein Post ist online.
    case online
    /// Verzug: Der Termin ist vorbei und es ist noch nichts begonnen.
    case verzug

    /// Das Wort dazu (Vorlesen, Legende und Beschriftung).
    public var wort: String {
        switch self {
        case .geplant: return "Geplant"
        case .inBearbeitung: return "In Bearbeitung"
        case .fertig: return "Fertig"
        case .online: return "Online"
        case .verzug: return "Verzug"
        }
    }

    /// Die kurze Bedeutung im ⓘ-Pop-up (eine Zeile, neben dem Zeichen).
    public var bedeutung: String {
        switch self {
        case .geplant: return "Termin steht, noch nichts gedreht"
        case .inBearbeitung: return "Wird gedreht oder geschnitten"
        case .fertig: return "Datei fertig, noch nicht online"
        case .online: return "Auf mindestens einer Plattform online"
        case .verzug: return "Termin vorbei, noch nicht begonnen"
        }
    }

    /// Das Video ist noch nicht online: Es steht noch etwas aus.
    public var istOffen: Bool {
        switch self {
        case .geplant, .inBearbeitung, .fertig, .verzug: return true
        case .online: return false
        }
    }
}

/// Ein Video an seinem Tag im Tab Dreh.
public struct DrehEintrag: Hashable, Sendable {
    public var video: Video
    public var stand: Stand
    public var zeichen: DrehZeichen
    /// Farbe des Formats; nil bei „Einzeln“ oder unbekanntem Format.
    public var formatFarbe: FormatFarbe?
    /// Folge-Kürzel („D13“); nil ohne Folge.
    public var folge: Plakette?
    /// Name des Formats, ausgeschrieben („60 Days“; D12, Kennzeichnung ohne Kürzel); nil bei „Einzeln“ oder unbekanntem Format.
    public var formatName: String? = nil
    /// Der Tag, an dem das Video steht: bei einem Video online der Tag des ersten Posts, sonst sein Termin.
    public var tag: Kalendertag
    /// Der Tag, an dem es fertig sein sollte (`Video.termin`); nil ohne Termin.
    public var sollTag: Kalendertag?
    /// Tage seit dem Soll-Tag, wenn das Video im Verzug ist (`DrehUebersicht.imVerzug`); sonst 0.
    public var verzugTage: Int
    /// „seit 10 Tagen im Verzug“; nil, wenn das Video nicht im Verzug ist.
    public var verzugSatz: String?
    /// Der ursprüngliche Tag (Termin), wenn das Video an einem anderen Tag gepostet wurde; sonst nil.
    public var verschobenVon: Kalendertag?
    /// R13: die Kennzeichnung der Zeile (Format ausgeschrieben, Folge-Nummer, Bildformat, Ring); entsteht nur in `VideoKennzeile`.
    public var kennzeile: VideoKennzeile
}

extension DrehEintrag {
    /// Das Video ist im Verzug: Der Termin ist vorbei und es ist noch nicht begonnen (`zeichen == .verzug`).
    public var imVerzug: Bool { verzugTage > 0 }

    /// Die Zeile unter dem Titel in der Liste des geöffneten Tags: das Wort des Zeichens („In Bearbeitung“); bei einem Video im
    /// Verzug nur der Satz „Seit 10 Tagen im Verzug“ (in der Hauptansicht steht er nicht, dort zeigt es der rote Punkt);
    /// bei einem verschobenen Video dazu „geplant für 7.12.“.
    public var untertext: String {
        var text = zeichen.wort
        if let verzugSatz { text = verzugSatz.prefix(1).uppercased() + verzugSatz.dropFirst() }
        if let von = verschobenVon { text += " · geplant für " + KalenderText.tagMonat(von) }
        return text
    }

    /// D12 (Rückmeldung 20.12.: „Zustand als Icon statt Text“): die Angabe unter dem Titel ohne das Wort des Zeichens – das
    /// Zeichen vorn in der Zeile zeigt den Stand schon. Bleibt: der Verzug-Satz („Seit 10 Tagen im Verzug“) und bei einem
    /// verschobenen Video „Geplant für 7.12.“. Sonst nil. `untertext` bleibt der ganze Satz (für VoiceOver).
    public var angabe: String? {
        if let verzugSatz { return verzugSatz.prefix(1).uppercased() + verzugSatz.dropFirst() }
        if let von = verschobenVon { return "Geplant für " + KalenderText.tagMonat(von) }
        return nil
    }
}

extension TaktZeile {
    /// Die Videos hinter dieser Zeile des Rhythmus (24.12.: antippbar): zuerst die erledigten des Zeitraums (gezählt wie im Takt),
    /// dann die offenen, die bis zu seinem Ende dran sind, auch überfällige, nach Tag.
    public func videos(in eintraege: [DrehEintrag], plattform: Plattform? = nil, zeitzone: TimeZone = Takt.standardZeitzone) -> [DrehEintrag] {
        let eigene = eintraege.filter { $0.video.formatId == formatId && $0.video.originalId == nil }
        let erledigte = eigene.filter { eintrag in
            guard let erster = eintrag.video.ersterPost(auf: plattform) else { return false }
            return erster >= von && erster < bis
        }
        let ende = Kalendertag(zeitpunkt: bis, zeitzone: zeitzone)
        let offene = eigene.filter { $0.zeichen.istOffen && $0.tag < ende }
        // Auftrag AS: jedes Video nur einmal (die App führt die Liste mit der Kennung des Videos; doppelte Kennungen in einer
        // Liste bringen SwiftUI beim Auf- und Zuklappen durcheinander).
        var gesehen = Set<Kennung>()
        return (erledigte + offene).filter { gesehen.insert($0.video.id).inserted }
    }
}

/// Der Tab Dreh: Wochenstreifen, Monat, Verzug, Aktivität der Formate und die Regeln dazu.
public enum DrehUebersicht {
    /// „seit 1 Tag im Verzug“, „seit 10 Tagen im Verzug“.
    public static func verzugText(tage: Int) -> String {
        tage == 1 ? "seit 1 Tag im Verzug" : "seit " + String(tage) + " Tagen im Verzug"
    }

    /// Im Verzug (Auftrag D9): Der Termin liegt vor heute **und** das Video ist noch nicht begonnen (sein Stand ohne Termin wäre
    /// „geplant“). Ein begonnenes, fertiges oder online gegangenes Video ist nie im Verzug, auch wenn es spät dran ist. Die einzige
    /// Stelle dieser Regel.
    public static func imVerzug(stand: Stand, termin: Kalendertag?, heute: Kalendertag, bildStand: BildStand? = nil) -> Bool {
        guard let termin, termin < heute else { return false }
        return arbeitsZeichen(stand: stand, bildStand: bildStand) == .geplant
    }

    /// Das Zeichen eines Videos: online → online; fertige Datei da (Bild „fertig“ oder „wartet“) → fertig; begonnen (teils
    /// gedreht, gedreht oder im Schnitt) → in Bearbeitung; noch nicht begonnen → Verzug, wenn der Termin vorbei ist
    /// (`imVerzug`), sonst geplant.
    /// - Parameter bildStand: das Bild des Videos (`BildStand.von`); nil = nur der Stand zählt (keine fertige Datei).
    public static func zeichen(
        stand: Stand, termin: Kalendertag?, heute: Kalendertag, bildStand: BildStand? = nil
    ) -> DrehZeichen {
        if imVerzug(stand: stand, termin: termin, heute: heute, bildStand: bildStand) { return .verzug }
        return arbeitsZeichen(stand: stand, bildStand: bildStand)
    }

    /// Das Zeichen nur aus der Arbeit, ohne Termin (nie `.verzug`): „in Bearbeitung“ fasst Dreh und Schnitt zusammen.
    static func arbeitsZeichen(stand: Stand, bildStand: BildStand?) -> DrehZeichen {
        if stand == .online || bildStand == .online { return .online }
        if bildStand == .fertig || bildStand == .wartet { return .fertig }
        switch stand {
        case .teilsGedreht, .gedreht, .imSchnitt: return .inBearbeitung
        case .idee, .geplant, .online: return .geplant
        }
    }

    /// Das Video als Eintrag; nil, wenn es im Papierkorb liegt oder an keinem Tag steht (weder Post noch Termin).
    public static func eintrag(
        video: Video, stand: Stand, bildStand: BildStand? = nil, formate: [Format], videos: [Video], heute: Kalendertag,
        zeitzone: TimeZone = Takt.standardZeitzone
    ) -> DrehEintrag? {
        guard !video.imPapierkorb else { return nil }
        let tag: Kalendertag
        if let erster = video.ersterPost {
            tag = Kalendertag(zeitpunkt: erster, zeitzone: zeitzone)
        } else if let termin = video.termin {
            tag = termin
        } else {
            return nil
        }
        return eintrag(
            video: video, stand: stand, bildStand: bildStand, formate: formate, videos: videos, tag: tag, heute: heute)
    }

    /// Der Eintrag an einem ausdrücklich genannten Tag (bei Videos ohne Termin: heute, siehe `ohneTermin`).
    static func eintrag(
        video: Video, stand: Stand, bildStand: BildStand?, formate: [Format], videos: [Video], tag: Kalendertag,
        heute: Kalendertag
    ) -> DrehEintrag {
        let art = zeichen(stand: stand, termin: video.termin, heute: heute, bildStand: bildStand)
        var verzugTage = 0
        var satz: String?
        if imVerzug(stand: stand, termin: video.termin, heute: heute, bildStand: bildStand), let termin = video.termin {
            verzugTage = heute.tagNummer - termin.tagNummer
            satz = verzugText(tage: verzugTage)
        }
        var verschoben: Kalendertag?
        if stand == .online, let termin = video.termin, termin != tag { verschoben = termin }
        let format = video.formatId.flatMap { id in formate.first { $0.id == id } }
        return DrehEintrag(
            video: video, stand: stand, zeichen: art, formatFarbe: format?.farbe,
            folge: FolgeFarbe.plakette(von: video, formate: formate, videos: videos), formatName: format?.name,
            tag: tag, sollTag: video.termin, verzugTage: verzugTage, verzugSatz: satz, verschobenVon: verschoben,
            kennzeile: VideoKennzeile.von(video: video, zeichen: art, formate: formate, videos: videos))
    }

    /// Alle Videos, die an einem Tag stehen, nach Tag, dann Titel, dann Kennung.
    /// - Parameters:
    ///   - staende: der Stand je Video (aus dem Bestand); fehlt eins, gilt der Stand ohne Plan.
    ///   - bildStaende: das Bild je Video (aus dem Bestand); fehlt eins, gibt es keine fertige Datei.
    public static func eintraege(
        videos: [Video], staende: [Kennung: Stand], bildStaende: [Kennung: BildStand] = [:], formate: [Format],
        heute: Kalendertag, zeitzone: TimeZone = Takt.standardZeitzone
    ) -> [DrehEintrag] {
        var liste: [DrehEintrag] = []
        for video in videos.ohnePapierkorb {
            let stand = staende[video.id] ?? Stand.von(video: video, plan: nil)
            if let eintrag = eintrag(
                video: video, stand: stand, bildStand: bildStaende[video.id], formate: formate, videos: videos,
                heute: heute, zeitzone: zeitzone) {
                liste.append(eintrag)
            }
        }
        return liste.sorted { links, rechts in
            if links.tag != rechts.tag { return links.tag < rechts.tag }
            if links.video.titel != rechts.video.titel { return links.video.titel < rechts.video.titel }
            return links.video.id < rechts.video.id
        }
    }

    /// Die Videos eines Tags.
    public static func eintraege(am tag: Kalendertag, in liste: [DrehEintrag]) -> [DrehEintrag] {
        liste.filter { $0.tag == tag }
    }

    // MARK: Ohne Termin (Auftrag SL)

    /// Wann zuletzt an einem Video gearbeitet wurde: das Späteste aus Anlegen, Übergabe an den Schnitt, Beginn und Ende seiner
    /// Drehs. Ein Video, das eben mit „Losfilmen“ gedreht wurde, ist damit das jüngste.
    public static func zuletztBenutzt(video: Video, drehs: [Dreh]) -> Zeitpunkt {
        var zeiten = [video.angelegtAm]
        if let uebergeben = video.zumSchnittUebergebenAm { zeiten.append(uebergeben) }
        for dreh in drehs where dreh.videoId == video.id {
            zeiten.append(dreh.start)
            if let ende = dreh.ende { zeiten.append(ende) }
        }
        return zeiten.max() ?? video.angelegtAm
    }

    /// Auftrag SL: Die Videos, an denen man weiterarbeiten kann, die aber an keinem Tag stehen – kein Termin, kein Post, nicht im
    /// Papierkorb, noch offen (`DrehZeichen.istOffen`). Das zuletzt benutzte zuerst (`zuletztBenutzt`), bei Gleichstand nach Titel,
    /// dann Kennung. Ihr `tag` ist heute (sie stehen an keinem Tag; die Zeile zeigt keinen Tag).
    public static func ohneTermin(
        videos: [Video], staende: [Kennung: Stand], bildStaende: [Kennung: BildStand] = [:], formate: [Format], drehs: [Dreh],
        heute: Kalendertag
    ) -> [DrehEintrag] {
        var liste: [(eintrag: DrehEintrag, zeit: Zeitpunkt)] = []
        for video in videos.ohnePapierkorb where video.termin == nil && video.posts.isEmpty {
            let stand = staende[video.id] ?? Stand.von(video: video, plan: nil)
            let eintrag = eintrag(
                video: video, stand: stand, bildStand: bildStaende[video.id], formate: formate, videos: videos, tag: heute,
                heute: heute)
            guard eintrag.zeichen.istOffen else { continue }
            liste.append((eintrag, zuletztBenutzt(video: video, drehs: drehs)))
        }
        return liste.sorted { links, rechts in
            if links.zeit != rechts.zeit { return links.zeit > rechts.zeit }
            if links.eintrag.video.titel != rechts.eintrag.video.titel {
                return links.eintrag.video.titel < rechts.eintrag.video.titel
            }
            return links.eintrag.video.id < rechts.eintrag.video.id
        }.map(\.eintrag)
    }

    // MARK: Punkte je Tag

    /// Ein Punkt im Raster eines Tags: das Video und ob er blass steht (ein verschobenes Video an seinem ursprünglichen Tag).
    public struct TagesPunkt: Hashable, Sendable {
        public var eintrag: DrehEintrag
        public var istBlass: Bool
    }

    /// Die Punkte eines Tags (Auftrag D8, Punkt 5). Normal höchstens 2 × 2: bis 4 Videos stehen alle als Punkt, ab 5 stehen oben
    /// 2 Punkte und unten „+N“ (5 → „+3“). Der gewählte Tag zeigt bis zu 3 × 3: bis 9 Videos stehen alle, ab 10 stehen in zwei
    /// Reihen 6 Punkte und in der dritten Reihe „+N“ (10 → „+4“). Allgemein: Das Raster hat `spalten` mal `spalten` Plätze; passt
    /// nicht alles hinein, gehört die letzte Reihe dem „+N“ und davor stehen `spalten` − 1 volle Reihen. Das „+N“ steht immer allein
    /// in einer neuen Reihe. Die Regel ist nur hier (kein Test und keine Seite rechnet sie nach).
    public struct TagesPunkte: Hashable, Sendable {
        /// So viele Punkte stehen in einer Reihe: normal 2, am gewählten Tag 3.
        public static func spalten(gewaehlt: Bool) -> Int { gewaehlt ? 3 : 2 }
        /// So viele Videos haben höchstens als Punkt Platz, ohne dass „+N“ nötig ist (4 und 9).
        public static func ohneMehrMax(gewaehlt: Bool) -> Int { spalten(gewaehlt: gewaehlt) * spalten(gewaehlt: gewaehlt) }
        /// So viele Punkte stehen, wenn „+N“ nötig ist (2 und 6).
        public static func sichtbarMax(gewaehlt: Bool) -> Int { spalten(gewaehlt: gewaehlt) * (spalten(gewaehlt: gewaehlt) - 1) }

        /// So viele Punkte stehen in einer Reihe.
        public var breite: Int
        /// Die Punkte in Reihen (ohne „+N“; das steht darunter in einer eigenen Reihe), in der Reihenfolge des Tags. Hinter den
        /// Videos des Tags stehen, wenn Platz ist und kein „+N“ nötig war, die blassen Punkte verschobener Videos.
        public var reihen: [[TagesPunkt]]
        /// Wie viele Videos des Tags nicht als Punkt stehen; die Zahl des „+N“.
        public var mehr: Int
        /// „+3“; nil ohne weitere.
        public var mehrText: String? { mehr > 0 ? "+" + String(mehr) : nil }
        /// Die Videos des Tags, die als Punkt stehen (ohne die blassen).
        public var sichtbar: [DrehEintrag] { reihen.flatMap { $0 }.filter { !$0.istBlass }.map(\.eintrag) }
        /// Wie viele Reihen zu sehen sind, das „+N“ eingerechnet.
        public var reihenZahl: Int { reihen.count + (mehr > 0 ? 1 : 0) }

        /// Videos im Verzug stehen zuerst (ihr „!“ muss zu sehen sein, auch wenn der Tag voll ist); sonst bleibt die Reihenfolge.
        /// - Parameters:
        ///   - eintraege: die Videos des Tags.
        ///   - verschobene: Videos, die hier geplant waren und an einem anderen Tag gepostet wurden (blass), nur im Monat.
        ///   - gewaehlt: der Tag ist der gewählte (3 × 3 statt 2 × 2).
        public init(_ eintraege: [DrehEintrag], verschobene: [DrehEintrag] = [], gewaehlt: Bool = false) {
            let geordnet = eintraege.filter { $0.imVerzug } + eintraege.filter { !$0.imVerzug }
            let breite = Self.spalten(gewaehlt: gewaehlt)
            let plan = Self.plan(anzahl: geordnet.count, gewaehlt: gewaehlt)
            let eigene = Array(geordnet.prefix(plan.reihen.reduce(0, +)))
            var punkte = eigene.map { TagesPunkt(eintrag: $0, istBlass: false) }
            if plan.mehr == 0 {
                let frei = max(Self.ohneMehrMax(gewaehlt: gewaehlt) - eigene.count, 0)
                punkte += verschobene.prefix(frei).map { TagesPunkt(eintrag: $0, istBlass: true) }
            }
            var ergebnis: [[TagesPunkt]] = []
            var start = 0
            while start < punkte.count {
                ergebnis.append(Array(punkte[start..<min(start + breite, punkte.count)]))
                start += breite
            }
            self.breite = breite
            reihen = ergebnis
            mehr = plan.mehr
        }

        /// Die Regel allein, ohne Videos: wie viele Punkte je Reihe stehen und wie viele fehlen („+N“).
        /// Normal: 0 → [] · 1 → [1] · 2 → [2] · 3 → [2, 1] · 4 → [2, 2] · 5 → [2] und „+3“ · 12 → [2] und „+10“.
        /// Gewählt: 4 → [3, 1] · 9 → [3, 3, 3] · 10 → [3, 3] und „+4“ · 12 → [3, 3] und „+6“.
        public static func plan(anzahl: Int, gewaehlt: Bool = false) -> (reihen: [Int], mehr: Int) {
            guard anzahl > 0 else { return ([], 0) }
            let breite = spalten(gewaehlt: gewaehlt)
            let sichtbar = anzahl <= ohneMehrMax(gewaehlt: gewaehlt) ? anzahl : sichtbarMax(gewaehlt: gewaehlt)
            var reihen = [Int](repeating: breite, count: sichtbar / breite)
            if sichtbar % breite > 0 { reihen.append(sichtbar % breite) }
            return (reihen, anzahl - sichtbar)
        }
    }

    // MARK: Legende

    /// Die Legende im ⓘ-Pop-up des Tabs Dreh (Auftrag D9: nicht mehr in der Hauptansicht): die fünf Zeichen in der Reihenfolge
    /// des Ablaufs, je mit Wort und Bedeutung (`DrehZeichen.wort`, `.bedeutung`).
    public static var legende: [DrehZeichen] { DrehZeichen.allCases }

    // MARK: Wochenstreifen

    /// Der Tag im Wochenstreifen (Montag bis Sonntag).
    public struct TagesFeld: Hashable, Sendable {
        public var tag: Kalendertag
        public var istHeute: Bool
        /// Die Videos dieses Tags.
        public var eintraege: [DrehEintrag]
        /// Nicht nil = der Tag trägt ein Ausrufezeichen: Er hat ein Video im Verzug, oder es ist heute und es gibt ein Video im
        /// Verzug, dessen Soll-Tag vor dieser Woche liegt. Der Wert ist der früheste Soll-Tag unter diesen Videos: Dorthin
        /// springt die Ansicht beim Tippen.
        public var verzugSprung: Kalendertag?
        public var hatVerzug: Bool { verzugSprung != nil }
        /// Zahl des Tags: „10“.
        public var zahl: String { String(tag.tag) }
        /// „Mo“ … „So“.
        public var wochentag: String { KalenderText.wochentage[tag.wochentag] }
        /// Die Punkte dieses Tags in Reihen (Regel: `TagesPunkte`); `gewaehlt`: Der Tag ist der gewählte (bis zu 3 × 3).
        public func punkte(gewaehlt: Bool = false) -> TagesPunkte { TagesPunkte(eintraege, gewaehlt: gewaehlt) }
        /// Das „!“ an der Zahl des Tags: nur für einen älteren Verzug, den heute trägt. Liegt der Verzug an diesem Tag, trägt das
        /// „!“ der Punkt des Videos selbst.
        public var verzugAnDerZahl: Bool { verzugSprung != nil && !eintraege.contains { $0.imVerzug } }
    }

    /// Eine Woche des Streifens.
    public struct Woche: Hashable, Sendable {
        public var kalenderwoche: Int
        /// „KW 50 · 7.–13. Dez.“
        public var kopf: String
        /// „KW 50“ (groß im Kopf).
        public var kwText: String
        /// „7.–13. Dez.“ (klein darunter).
        public var spanneText: String
        /// Genau 7 Tage, Montag zuerst.
        public var tage: [TagesFeld]
    }

    /// Die Woche, in der `bezug` liegt. Ein Video im Verzug steht am Tag seines Termins; liegt der vor dieser Woche, trägt
    /// heute (wenn heute in dieser Woche liegt) das Ausrufezeichen, damit man auch alte Verzüge findet.
    public static func woche(mit bezug: Kalendertag, eintraege liste: [DrehEintrag], heute: Kalendertag) -> Woche {
        let montag = bezug.montag
        let sonntag = montag.plus(tage: 6)
        let verzug = liste.filter { $0.imVerzug }
        let aeltere = verzug.filter { $0.tag < montag }.map(\.tag).min()
        var tage: [TagesFeld] = []
        for versatz in 0..<7 {
            let tag = montag.plus(tage: versatz)
            var sprung = verzug.filter { $0.tag == tag }.map(\.tag).min()
            if tag == heute, heute >= montag, heute <= sonntag, let aeltere {
                sprung = sprung.map { min($0, aeltere) } ?? aeltere
            }
            tage.append(TagesFeld(
                tag: tag, istHeute: tag == heute, eintraege: eintraege(am: tag, in: liste), verzugSprung: sprung))
        }
        let kw = montag.kalenderwoche
        return Woche(
            kalenderwoche: kw.woche,
            kopf: KalenderText.wochenKopf(montag: montag, sonntag: sonntag, kalenderwoche: kw.woche),
            kwText: KalenderText.woche(kw.woche), spanneText: KalenderText.wochenSpanne(montag: montag, sonntag: sonntag),
            tage: tage)
    }

    // MARK: Monat

    /// Der Tag im Kalender des Monats.
    public struct MonatsTag: Hashable, Sendable {
        public var tag: Kalendertag
        public var istHeute: Bool
        public var gehoertZuAnderemMonat: Bool
        /// Die Videos, die an diesem Tag stehen (gepostet oder geplant).
        public var eintraege: [DrehEintrag]
        /// Videos, die hier geplant waren und an einem anderen Tag gepostet wurden: Der Tag zeigt sie blass.
        public var verschobene: [DrehEintrag]
        public var zahl: String { String(tag.tag) }
        /// Die Punkte dieses Tags (Regel: `TagesPunkte`), dahinter wenn Platz ist die blassen der verschobenen Videos.
        public func punkte(gewaehlt: Bool = false) -> TagesPunkte {
            TagesPunkte(eintraege, verschobene: verschobene, gewaehlt: gewaehlt)
        }
        /// So viele Videos sind noch offen (geplant oder in Arbeit), ohne die im Verzug.
        public var geplant: Int { eintraege.filter { $0.zeichen.istOffen && !$0.imVerzug }.count }
        /// So viele Videos sind erledigt (online).
        public var erledigt: Int { eintraege.filter { $0.zeichen == .online }.count }
        /// So viele Videos fehlen (im Verzug).
        public var fehlt: Int { eintraege.filter { $0.imVerzug }.count }
    }

    /// Die sanfte Verbindung vom ursprünglichen Tag zu dem Tag, an dem das Video wirklich gepostet wurde.
    public struct MonatsVerbindung: Hashable, Sendable {
        public var videoId: Kennung
        public var von: Kalendertag
        public var nach: Kalendertag
    }

    public struct Monat: Hashable, Sendable {
        public var jahr: Int
        public var monat: Int
        /// „Dezember 2026“
        public var kopf: String
        /// Die Wochen (4 bis 6), je 7 Tage, Montag zuerst; Tage anderer Monate tragen `gehoertZuAnderemMonat`.
        public var wochen: [[MonatsTag]]
        /// Verbindungen verschobener Videos, deren Anfang oder Ende in diesem Kalender liegt, nach Soll-Tag.
        public var verbindungen: [MonatsVerbindung]
    }

    /// Der Monat, in dem `bezug` liegt.
    public static func monat(mit bezug: Kalendertag, eintraege liste: [DrehEintrag], heute: Kalendertag) -> Monat {
        let erster = bezug.monatsErster
        let letzter = Kalendertag(jahr: bezug.jahr, monat: bezug.monat, tag: bezug.tageImMonat)
        var wochen: [[MonatsTag]] = []
        var montag = erster.montag
        var sichtbar: Set<Kalendertag> = []
        while montag <= letzter {
            var reihe: [MonatsTag] = []
            for versatz in 0..<7 {
                let tag = montag.plus(tage: versatz)
                sichtbar.insert(tag)
                reihe.append(MonatsTag(
                    tag: tag, istHeute: tag == heute,
                    gehoertZuAnderemMonat: tag.monat != bezug.monat || tag.jahr != bezug.jahr,
                    eintraege: eintraege(am: tag, in: liste),
                    verschobene: liste.filter { $0.verschobenVon == tag }))
            }
            wochen.append(reihe)
            montag = montag.plus(tage: 7)
        }
        var verbindungen: [MonatsVerbindung] = []
        for eintrag in liste {
            guard let von = eintrag.verschobenVon else { continue }
            if sichtbar.contains(von) || sichtbar.contains(eintrag.tag) {
                verbindungen.append(MonatsVerbindung(videoId: eintrag.video.id, von: von, nach: eintrag.tag))
            }
        }
        verbindungen.sort { links, rechts in
            if links.von != rechts.von { return links.von < rechts.von }
            return links.videoId < rechts.videoId
        }
        return Monat(
            jahr: bezug.jahr, monat: bezug.monat,
            kopf: KalenderText.monatsKopf(jahr: bezug.jahr, monat: bezug.monat),
            wochen: wochen, verbindungen: verbindungen)
    }
}

// MARK: - Als Nächstes mit Grund

extension KalenderText {
    /// „Montag“ … „Sonntag“ (Index 0 = Montag).
    public static let wochentageLang = [
        "Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag",
    ]
}

extension AlsNaechstes {
    /// Der kurze Satz, warum dieses Video jetzt dran ist: „Termin Donnerstag, noch nicht gedreht“,
    /// „Seit 10 Tagen im Verzug, noch nicht gedreht“, „Ohne Termin, noch nicht geplant“.
    /// Wartet ein Dreh aufs Zuordnen, ist das der Grund (`zuordnenSatz`).
    public static func grund(
        video: Video, stand: Stand, schritt: NaechsterSchritt, heute: Kalendertag, zuordnenSatz: String? = nil
    ) -> String {
        if schritt == .zuordnen { return zuordnenSatz ?? "Ein Dreh wartet aufs Zuordnen." }
        let was = zustandsWort(stand: stand, schritt: schritt)
        guard let termin = video.termin else { return "Ohne Termin, " + was }
        let tage = termin.tagNummer - heute.tagNummer
        if tage < 0 {
            let satz = DrehUebersicht.verzugText(tage: -tage)
            return String(satz.prefix(1)).uppercased() + String(satz.dropFirst()) + ", " + was
        }
        return "Termin " + terminWort(termin, tage: tage) + ", " + was
    }

    /// „heute“, „morgen“, „Donnerstag“ (die nächsten 5 Tage), sonst „24.12.“.
    static func terminWort(_ termin: Kalendertag, tage: Int) -> String {
        switch tage {
        case 0: return "heute"
        case 1: return "morgen"
        case 2...6: return KalenderText.wochentageLang[termin.wochentag]
        default: return KalenderText.tagMonat(termin)
        }
    }

    /// Was am Video noch fehlt, passend zum nächsten Schritt.
    static func zustandsWort(stand: Stand, schritt: NaechsterSchritt) -> String {
        switch schritt {
        case .planen: return "noch nicht geplant"
        case .drehen: return stand == .teilsGedreht ? "erst teilweise gedreht" : "noch nicht gedreht"
        case .schneiden: return "gedreht, noch nicht geschnitten"
        case .online: return "noch nicht online"
        case .zuordnen: return "wartet aufs Zuordnen"
        }
    }
}

// MARK: - Rhythmus: Ansicht und Zeitraum

/// Der Zeitraum, den die Kalender- oder Listen-Ansicht des Rhythmus zeigt (Dashboard und Tab Dreh).
public enum RhythmusAnsicht {
    /// Welcher Zeitraum passt zum Rhythmus des Kanals? Aus allen Zielen zusammen wird gerechnet, wie viele Videos pro Woche
    /// zu erwarten sind (ein Monat zählt als 30 Tage). Ab 2 Videos pro Woche: Woche, sonst Monat; ohne Ziel: Woche.
    /// Gemischte Rhythmen werden zusammengezählt: 3 je Woche und 4 je Monat ergeben etwa 3,9 je Woche → Woche;
    /// 1 je Woche und 1 je Monat ergeben etwa 1,2 → Monat. Das Jahr stellt man nur von Hand ein.
    public static func passend(zeilen: [TaktZeile]) -> KalenderAnsicht {
        let ziele = zeilen.filter { $0.ziel > 0 }
        guard !ziele.isEmpty else { return .woche }
        var promilleProWoche = 0
        for zeile in ziele {
            switch zeile.zeitraum {
            case .woche: promilleProWoche += zeile.ziel * 1000
            case .monat: promilleProWoche += zeile.ziel * 7000 / 30
            }
        }
        return promilleProWoche >= 2000 ? .woche : .monat
    }

    /// Die Videos, die in der Ansicht um `bezug` stehen: Woche und Monat nach Tag, Jahr nach Tag im Jahr.
    public static func eintraege(
        ansicht: KalenderAnsicht, bezug: Kalendertag, liste: [DrehEintrag]
    ) -> [DrehEintrag] {
        let grenzen = zeitraum(ansicht: ansicht, bezug: bezug)
        return liste.filter { $0.tag >= grenzen.von && $0.tag <= grenzen.bis }
    }

    /// Erster und letzter Tag des Zeitraums, in dem `bezug` liegt.
    public static func zeitraum(ansicht: KalenderAnsicht, bezug: Kalendertag) -> (von: Kalendertag, bis: Kalendertag) {
        switch ansicht {
        case .woche:
            return (bezug.montag, bezug.montag.plus(tage: 6))
        case .monat:
            return (bezug.monatsErster, Kalendertag(jahr: bezug.jahr, monat: bezug.monat, tag: bezug.tageImMonat))
        case .jahr:
            return (Kalendertag(jahr: bezug.jahr, monat: 1, tag: 1), Kalendertag(jahr: bezug.jahr, monat: 12, tag: 31))
        }
    }

    /// Die Überschrift des Zeitraums: „KW 50 · 7.–13. Dez.“, „Dezember 2026“, „2026“.
    public static func kopf(ansicht: KalenderAnsicht, bezug: Kalendertag) -> String {
        switch ansicht {
        case .woche:
            let kw = bezug.montag.kalenderwoche
            return KalenderText.wochenKopf(montag: bezug.montag, sonntag: bezug.montag.plus(tage: 6), kalenderwoche: kw.woche)
        case .monat:
            return KalenderText.monatsKopf(jahr: bezug.jahr, monat: bezug.monat)
        case .jahr:
            return String(bezug.jahr)
        }
    }

    /// Der Kopf in zwei Zeilen: Woche „KW 50“ groß und „7.–13. Dez.“ klein; Monat und Jahr nur die große Zeile (`kopf`).
    public static func kopfZeilen(ansicht: KalenderAnsicht, bezug: Kalendertag) -> (gross: String, klein: String?) {
        switch ansicht {
        case .woche:
            let montag = bezug.montag
            return (KalenderText.woche(montag.kalenderwoche.woche), KalenderText.wochenSpanne(montag: montag, sonntag: montag.plus(tage: 6)))
        case .monat, .jahr:
            return (kopf(ansicht: ansicht, bezug: bezug), nil)
        }
    }

    /// Der Bezugstag nach dem Blättern: eine Woche, ein Monat oder ein Jahr weiter (`richtung` +1) oder zurück (-1).
    /// Gibt es den Tag im neuen Monat nicht, gilt der letzte Tag des Monats.
    public static func geblaettert(_ bezug: Kalendertag, ansicht: KalenderAnsicht, richtung: Int) -> Kalendertag {
        switch ansicht {
        case .woche: return bezug.plus(tage: 7 * richtung)
        case .monat: return bezug.plus(monate: richtung)
        case .jahr: return bezug.plus(monate: 12 * richtung)
        }
    }

    /// Auf dem Umschalter: „Woche“, „Monat“, „Jahr“.
    public static func titel(_ ansicht: KalenderAnsicht) -> String {
        switch ansicht {
        case .woche: return "Woche"
        case .monat: return "Monat"
        case .jahr: return "Jahr"
        }
    }

    /// Eine Zeile der Jahres-Liste: ein Monat mit den Zahlen.
    public struct MonatsZeile: Hashable, Sendable {
        public var monat: Int
        public var name: String
        public var erledigt: Int
        public var offen: Int
        public var fehlt: Int
        /// „3 erledigt · 1 offen“, „2 erledigt · 1 im Verzug“, „–“ ohne Videos.
        public var text: String
    }

    /// Die zwölf Monate des Jahres von `bezug` mit den Zahlen aus der Liste.
    public static func monatsZeilen(bezug: Kalendertag, liste: [DrehEintrag]) -> [MonatsZeile] {
        var zeilen: [MonatsZeile] = []
        for nummer in 1...12 {
            let eigene = liste.filter { $0.tag.jahr == bezug.jahr && $0.tag.monat == nummer }
            let erledigt = eigene.filter { $0.zeichen == .online }.count
            let fehlt = eigene.filter { $0.imVerzug }.count
            let offen = eigene.count - erledigt - fehlt
            var teile: [String] = []
            if erledigt > 0 { teile.append(String(erledigt) + " erledigt") }
            if offen > 0 { teile.append(String(offen) + " offen") }
            if fehlt > 0 { teile.append(String(fehlt) + " im Verzug") }
            zeilen.append(MonatsZeile(
                monat: nummer, name: KalenderText.monat(nummer), erledigt: erledigt, offen: offen, fehlt: fehlt,
                text: teile.isEmpty ? ZahlenText.fehlt : teile.joined(separator: " · ")))
        }
        return zeilen
    }
}
