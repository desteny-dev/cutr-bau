import Foundation

// Der Inhalt der Seite eines Videos (Auftrag D5, Punkt 9): die Stand-Reihe oben und eine Karte, die vom Stand abhängt.
// Alles, was die Seite zeigt, wird hier gerechnet; die Oberfläche übernimmt es und rechnet nichts.
// Die Regeln selbst stehen weiter an ihrer Stelle und werden hier nur aufgerufen: der Stand in `Stand.von` und `BildStand.von`,
// die fünf Schritte in `VideoVerlauf.schritte`, die Dauer in `PlanRechnung`, die Kennzahlen in `Zahlen.kennzahlen`.
// Fehlt ein Wert, steht „–“ (`ZahlenText.fehlt`); nie 0 und nie eine geratene Zahl.

/// Welche Karte unter der Stand-Reihe steht.
public enum VideoKartenArt: String, Hashable, Sendable {
    /// Geplant und beim Dreh: Teile, Text, Dauer, Termin, Format, gedreht und fehlt.
    case plan
    /// Gedreht, im Schnitt, fertig, wartet: Takes, gewählte Takes, Termin, Format.
    case material
    /// Online: Aufrufe, Likes, Kommentare, geteilt, Hook-Kurve.
    case zahlen
}

/// Das Zeichen einer Stufe in der Stand-Reihe: geschafft (grünes Häkchen), dran (oranger Ring), offen (leerer Kreis).
public enum StufenZeichen: String, Hashable, Sendable {
    case erledigt
    case dran
    case offen
}

/// Eine Stufe der Stand-Reihe: Geplant · Gedreht · Im Schnitt · Fertig · Online.
public struct VideoStufe: Hashable, Sendable {
    public var stufe: VerlaufStufe
    /// Das Wort der Stufe („Im Schnitt“).
    public var wort: String
    public var zeichen: StufenZeichen
    /// Wann die Stufe geschafft wurde („Mo 18:00“, „3.12.“); nil, wenn die Daten es nicht wissen.
    public var zeitText: String?
}

/// Eine Angabe der Karte: Beschriftung und Wert („Aufrufe“ · „1,2k“). Fehlt der Wert, steht dort „–“.
public struct VideoFakt: Hashable, Sendable {
    public var titel: String
    public var wert: String
    /// Fehlt der Wert und lässt sich das beheben: ein Satz, was fehlt („Noch kein Termin“). Sonst nil. (Auftrag D6, Punkt 7)
    public var satz: String?

    public init(titel: String, wert: String, satz: String? = nil) {
        self.titel = titel
        self.wert = wert
        self.satz = satz
    }

    /// Der Wert fehlt (die Oberfläche zeigt ihn dann ruhiger).
    public var fehlt: Bool { wert == ZahlenText.fehlt }
}

/// Ein Link zum Post auf einer Plattform (aus dem Post des Videos, `Post.link`).
public struct VideoPostLink: Hashable, Sendable {
    public var plattform: Plattform
    /// Der Name der Plattform („YouTube“).
    public var name: String
    /// Die Adresse, wie sie am Post steht.
    public var adresse: String
}

/// Die Beschreibung des Posts auf der Video-Seite (Auftrag D8, Punkt 6): Titel, Beschreibung, Hashtags und Links, aus dem Post-Blatt
/// und den Posts des Videos. Fehlt etwas, ist es nil oder leer; nichts wird erfunden.
public struct VideoPostBeschreibung: Hashable, Sendable {
    /// Der Titel des Posts; nil bei Plattformen ohne Titel oder ohne Eintrag.
    public var titel: String?
    /// Die Beschreibung ohne die Hashtags am Ende; nil, wenn sie leer ist.
    public var text: String?
    /// Die Hashtags am Ende der Beschreibung („#casting“), in der Reihenfolge des Textes.
    public var hashtags: [String]
    public var links: [VideoPostLink]

    /// Der Text und der Titel, den die Plattform des ersten Posts bekommt (`PostTexte.text`); gibt es noch keinen Post, der Text
    /// des Post-Blatts. Es zählt das neueste Post-Blatt dieses Videos (ohne Papierkorb).
    /// - Returns: nil, wenn es nichts zu zeigen gibt.
    public static func von(video: Video, blaetter: [PostBlatt]) -> VideoPostBeschreibung? {
        let blatt = blaetter
            .filter { $0.videoId == video.id && $0.geloeschtAm == nil }
            .max { $0.version < $1.version }
        let posts = video.posts.sorted { $0.zeit < $1.zeit }
        var titel: String?
        var roh: String?
        if let blatt {
            if let plattform = posts.first?.plattform ?? blatt.eingeschaltet.first {
                let inhalt = PostTexte.text(fuer: plattform, blatt: blatt)
                titel = PostTexte.nichtLeer(inhalt.titel)
                roh = inhalt.beschreibung
            } else {
                titel = PostTexte.nichtLeer(blatt.titel)
                roh = blatt.beschreibung
            }
        }
        let geteilt = trenneHashtags(roh ?? "")
        var links: [VideoPostLink] = []
        for post in posts {
            guard let adresse = PostTexte.nichtLeer(post.link) else { continue }
            let name = PlattformArt(rawValue: post.plattform.rawValue)?.name ?? post.plattform.rawValue
            links.append(VideoPostLink(plattform: post.plattform, name: name, adresse: adresse))
        }
        let ergebnis = VideoPostBeschreibung(titel: titel, text: geteilt.text, hashtags: geteilt.hashtags, links: links)
        if ergebnis.titel == nil, ergebnis.text == nil, ergebnis.hashtags.isEmpty, ergebnis.links.isEmpty { return nil }
        return ergebnis
    }

    /// Trennt die Hashtags am Ende des Textes ab (ein `#` am Wortanfang, dahinter ein Buchstabe, eine Ziffer oder `_`);
    /// Hashtags mitten im Text bleiben im Text.
    static func trenneHashtags(_ roh: String) -> (text: String?, hashtags: [String]) {
        var rest = roh.trimmingCharacters(in: .whitespacesAndNewlines)
        var gefunden: [String] = []
        while let letzter = rest.split(whereSeparator: { $0.isWhitespace }).last.map({ String($0) }), istHashtag(letzter) {
            gefunden.insert(letzter, at: 0)
            rest = String(rest.dropLast(letzter.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return (rest.isEmpty ? nil : rest, gefunden)
    }

    private static func istHashtag(_ wort: String) -> Bool {
        guard wort.hasPrefix("#") else { return false }
        guard let zweites = wort.dropFirst().first else { return false }
        return zweites.isLetter || zweites.isNumber || zweites == "_"
    }
}

/// Die Hook-Kurve: wie viele Zuschauer in den ersten Sekunden bleiben (nur YouTube liefert die Kurve).
public struct HookKurve: Hashable, Sendable {
    /// Die Höhen von links nach rechts, 0 bis 1 (1 = Höhe der Skala, mindestens 100 % der Zuschauer).
    public var hoehen: [Double]
    /// „61 % noch dabei nach 12 s“
    public var text: String
}

public struct VideoSeiteInhalt: Hashable, Sendable {
    public var stufen: [VideoStufe]
    public var karte: VideoKartenArt
    public var fakten: [VideoFakt]
    /// Titel der Teile, die noch keinen brauchbaren Take haben (Karten „plan“ und „material“), in der Reihenfolge des Plans.
    public var fehlend: [String]
    /// Die Hook-Kurve (Karte „zahlen“); nil, wenn die Daten keine Kurve haben.
    public var kurve: HookKurve?
    /// Die Mini-Timeline des Plans (Karte „plan“): Kapitel, Szenen, Abschnitte; nil ohne Plan oder ohne Szene.
    public var timeline: VideoSeiteTimeline?
    /// Die Beschreibung des Posts (Karte „zahlen“): Titel, Beschreibung, Hashtags, Links; nil, wenn es nichts zu zeigen gibt.
    public var beschreibung: VideoPostBeschreibung?
    /// Auftrag WG: der große Knopf (nächster Schritt) und die kleinen darunter.
    public var knoepfe: VideoKnoepfe

    /// So weit reicht der Hook: die ersten Sekunden des Videos.
    public static let hookFensterMs = 15_000

    /// Der Inhalt der Seite.
    /// - Parameters:
    ///   - bestand: der Bestand des Videos (`Bestand`): Stand und Stand am Bild.
    ///   - plan: sein Plan; nil ohne Plan.
    ///   - drehs: alle Drehs mit Ereignissen (andere Videos werden übergangen).
    ///   - formatName: der Name des Formats („Dreh-Tagebuch“, „Einzeln“).
    ///   - tempo: Wörter je Minute des Kanals (für die Dauer des Plans); nil = Standard.
    ///   - zahlen: die Zahlen vom Server; nil, solange es keine gibt.
    ///   - aufrufeGesamt: die Aufrufe des ganzen Videos, wenn nur die bekannt sind.
    ///   - heute: der heutige Tag (für „Morgen“, „Fr“).
    ///   - jetzt: für die Texte der Zeit; der Kern liest nie die Uhr.
    ///   - postblaetter: die Post-Blätter (für die Beschreibung des Posts bei „online“); leer = keine Beschreibung.
    public static func von(
        bestand: VideoBestand,
        plan: Plan?,
        drehs: [DrehMitEreignissen],
        formatName: String,
        tempo: Int?,
        zahlen: ZahlenAntwort?,
        aufrufeGesamt: Int?,
        heute: Kalendertag,
        jetzt: Zeitpunkt,
        postblaetter: [PostBlatt] = []
    ) -> VideoSeiteInhalt {
        let video = bestand.video
        let eigenePlan: Plan? = (plan?.videoId == video.id) ? plan : nil
        let schritte = VideoVerlauf.schritte(
            bestand: bestand, plan: eigenePlan, drehs: drehs.map { $0.dreh }, jetzt: jetzt)
        let stufen = schritte.map { stufe(von: $0) }
        let art = kartenArt(stand: bestand.stand)
        let fehlend = fehlendeTeile(bestand: bestand, plan: eigenePlan)
        let termin = video.termin.map { KalenderText.tag($0, heute: heute) } ?? ZahlenText.fehlt

        var fakten: [VideoFakt] = []
        var kurve: HookKurve?
        var timeline: VideoSeiteTimeline?
        var beschreibung: VideoPostBeschreibung?
        switch art {
        case .zahlen:
            let kennzahlen = zahlen.map { Zahlen.kennzahlen($0) }
            let aufrufe = kennzahlen?.aufrufe ?? aufrufeGesamt
            fakten = [
                VideoFakt(titel: "Aufrufe", wert: ZahlenText.kurz(aufrufe)),
                VideoFakt(titel: "Likes", wert: ZahlenText.kurz(kennzahlen?.likes)),
                VideoFakt(titel: "Kommentare", wert: ZahlenText.kurz(kennzahlen?.kommentare)),
                // Wie oft ein Video geteilt wurde, liefert keine Plattform an Cutr: Der Wert fehlt immer.
                VideoFakt(titel: "Geteilt", wert: ZahlenText.fehlt),
            ]
            kurve = hookKurve(zahlen?.kurve)
            beschreibung = VideoPostBeschreibung.von(video: video, blaetter: postblaetter)
        case .plan:
            // „Gedreht x von y“ und jede Szene der Timeline kommen aus einer Zählung (`SzenenZaehlung`).
            timeline = VideoSeiteTimeline.bauen(plan: eigenePlan, bestand: bestand, tempo: tempo)
            let zuDrehen = VideoVerlauf.zuDrehendeTeile(plan: eigenePlan, video: video)
            let zaehlung = SzenenZaehlung.rechnen(zuDrehen: zuDrehen, mitTake: bestand.teileMitBrauchbaremTake)
            let laenge = dauerText(video: video, plan: eigenePlan, tempo: tempo)
            fakten = [
                VideoFakt(
                    titel: "Länge", wert: laenge,
                    satz: laenge == ZahlenText.fehlt ? "Noch kein Text, aus dem sich die Länge ergibt" : nil),
                VideoFakt(
                    titel: "Termin", wert: termin,
                    satz: termin == ZahlenText.fehlt ? "Noch kein Termin" : nil),
                VideoFakt(titel: "Format", wert: formatName),
                VideoFakt(
                    titel: "Gedreht",
                    wert: zaehlung.anzahl == 0 ? ZahlenText.fehlt : zaehlung.text,
                    satz: zaehlung.anzahl == 0 ? "Noch nichts zu drehen" : nil),
            ]
        case .material:
            let zuDrehen = VideoVerlauf.zuDrehendeTeile(plan: eigenePlan, video: video)
            let gewaehlt = zuDrehen.filter { bestand.teileMitBrauchbaremTake.contains($0) }.count
            let material = VideoVerlauf.material(video: video, drehs: drehs)
            // Auftrag WG: keine Kachel „Übergabe“ mehr (die Übergabe an ein Schnittprogramm gibt es nicht mehr).
            fakten = [
                VideoFakt(titel: "Takes", wert: material.takes == 0 ? ZahlenText.fehlt : String(material.takes)),
                VideoFakt(
                    titel: "Gewählt",
                    wert: zuDrehen.isEmpty ? ZahlenText.fehlt : "\(gewaehlt) von \(zuDrehen.count)"),
                VideoFakt(titel: "Termin", wert: termin),
                VideoFakt(titel: "Format", wert: formatName),
            ]
        }
        let zeigtFehlend = art != .zahlen
        let knoepfe = VideoKnoepfe.von(
            handlung: VideoVerlauf.handlung(bestand: bestand, stammtAusAnderemVideo: video.originalId != nil),
            planHatTeile: !(eigenePlan?.alleTeile.isEmpty ?? true),
            planKarte: timeline != nil,
            takes: VideoVerlauf.material(video: video, drehs: drehs).takes,
            adresse: VideoKnoepfe.adresse(video: video))
        return VideoSeiteInhalt(
            stufen: stufen, karte: art, fakten: fakten,
            fehlend: zeigtFehlend ? fehlend : [], kurve: kurve, timeline: timeline, beschreibung: beschreibung,
            knoepfe: knoepfe)
    }

    // MARK: - Teile der Regel

    /// Welche Karte zu diesem Stand gehört: online → Zahlen; vor „gedreht“ (Idee, Plan, teils gedreht) → Plan; sonst Material.
    public static func kartenArt(stand: Stand) -> VideoKartenArt {
        if stand == .online { return .zahlen }
        if stand < .gedreht { return .plan }
        return .material
    }

    static func stufe(von schritt: VerlaufSchritt) -> VideoStufe {
        let zeichen: StufenZeichen
        if schritt.erreicht {
            zeichen = .erledigt
        } else if schritt.istDran {
            zeichen = .dran
        } else {
            zeichen = .offen
        }
        return VideoStufe(stufe: schritt.stufe, wort: schritt.stufe.wort, zeichen: zeichen, zeitText: schritt.zeitText)
    }

    /// Die Teile (außer B-Roll) ohne brauchbaren Take, nach Titel, in der Reihenfolge des Plans.
    static func fehlendeTeile(bestand: VideoBestand, plan: Plan?) -> [String] {
        guard let plan else { return [] }
        let zuDrehen = Set(VideoVerlauf.zuDrehendeTeile(plan: plan, video: bestand.video))
        return plan.alleTeile
            .filter { zuDrehen.contains($0.id) && !bestand.teileMitBrauchbaremTake.contains($0.id) }
            .map { $0.titel }
    }

    /// Die Dauer: die des Plans (Wörter ÷ Tempo), sonst die Ziel-Länge des Videos, sonst „–“.
    static func dauerText(video: Video, plan: Plan?, tempo: Int?) -> String {
        if let plan, !plan.alleTeile.isEmpty {
            return DauerText.uhr(ms: PlanRechnung.dauerMs(plan: plan, tempo: tempo))
        }
        if let ziel = video.zielLaengeMs {
            return DauerText.uhr(ms: ziel)
        }
        return ZahlenText.fehlt
    }

    /// Die Hook-Kurve aus der Zuschauer-Kurve: die Stellen in den ersten `hookFensterMs`; mindestens zwei, sonst nil.
    /// Die Skala reicht bis 100 % der Zuschauer, bei mehrfach angesehenen Videos bis zum höchsten Wert.
    public static func hookKurve(_ kurve: ZuschauerKurve?) -> HookKurve? {
        guard let kurve else { return nil }
        let stellen = kurve.punkte
            .filter { $0.stelleMs <= hookFensterMs }
            .sorted { $0.stelleMs < $1.stelleMs }
        guard stellen.count >= 2, let letzte = stellen.last else { return nil }
        let werte = stellen.map { max(0, $0.anteilPromille) }
        let hoechster = werte.max() ?? 0
        let skala = Double(max(1000, hoechster))
        let hoehen = werte.map { Double($0) / skala }
        let prozent = ZahlenText.prozent(promille: Double(letzte.anteilPromille))
        let text = "\(prozent) noch dabei nach \(DauerText.sekunden(ms: letzte.stelleMs))"
        return HookKurve(hoehen: hoehen, text: text)
    }
}
