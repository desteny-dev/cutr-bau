import Foundation

/// Art eines Hinweises: `sperrt` schaltet die Plattform aus, `warnt` sagt nur etwas.
public enum HinweisArt: String, Codable, Hashable, Sendable, CaseIterable {
    case sperrt
    case warnt
}

/// Ein Hinweis zu einer Plattform. Der Satz nennt Grenze und Ist-Wert.
public struct Hinweis: Hashable, Sendable {
    public var plattform: Plattform
    public var art: HinweisArt
    public var satz: String

    public init(plattform: Plattform, art: HinweisArt, satz: String) {
        self.plattform = plattform
        self.art = art
        self.satz = satz
    }
}

/// Prüfen und Vorwahl der Plattformen (Auftrag P04, Punkte 3 und 6).
public enum PostPruefung {
    /// Hinweise aus Post-Blatt, Datei und Verbindungen.
    /// Geprüft wird jede Plattform, die eine Verbindung oder eine Zeile im Blatt hat (Reihenfolge wie `Plattform.allCases`):
    /// Verbindung, Zeitpunkt (nur eingeschaltete), doppelte Zeile, Titel (YouTube, Pinterest), Datei und Text je Plattform
    /// gegen die Grenzen (fehlt die Grenz-Zeile, sperrt das), Pinnwand.
    /// Ohne Datei gibt es keine Datei-Hinweise (das Freigeben verlangt eine Datei).
    public static func pruefen(
        blatt: PostBlatt,
        art: VideoArt,
        datei: Datei?,
        verbindungen: [Verbindung],
        grenzen: PlattformGrenzen,
        jetzt: Zeitpunkt,
        zeitzone: TimeZone = Takt.standardZeitzone
    ) -> [Hinweis] {
        var hinweise: [Hinweis] = []
        for plattform in Plattform.allCases {
            let verbindung = verbindungen.first { $0.plattform == plattform }
            let zeile = blatt.zeile(plattform)
            guard verbindung != nil || zeile != nil else { continue }
            var liste = Liste(plattform: plattform)

            let status = verbindung?.status
            if status == .neuVerbinden {
                liste.sperrt("\(plattform.name) muss neu verbunden werden.")
            } else if status != .verbunden {
                liste.sperrt("\(plattform.name) ist nicht verbunden.")
            }

            if zeile?.an == true,
               let satz = PostZeit.satzZuFrueh(PostZeit.zeitpunkt(fuer: plattform, blatt: blatt), jetzt: jetzt, zeitzone: zeitzone) {
                liste.sperrt(satz)
            }

            // Eine Plattform steht höchstens einmal im Blatt (sonst wäre unklar, welche Zeile gilt).
            if blatt.plattformen.filter({ $0.plattform == plattform }).count > 1 {
                liste.sperrt("\(plattform.name) steht zweimal im Post-Blatt.")
            }

            let text = PostTexte.text(fuer: plattform, blatt: blatt)
            if PostTexte.kenntTitel(plattform), PostTexte.nichtLeer(text.titel) == nil {
                liste.sperrt("\(plattform.name) braucht einen Titel.")
            }

            // Ohne Grenz-Zeile wird nicht ohne Prüfung gepostet (Prüfung FP2 G5).
            if let grenzZeile = grenzen.zeile(plattform, art) {
                if let datei {
                    dateiPruefen(datei, grenzZeile, lager: grenzen.lager, art: art, in: &liste)
                }
                textPruefen(text, grenzZeile, in: &liste)
            } else {
                liste.sperrt("Für \(plattform.name) \(Masse.alsArt(art)) sind keine Grenzen bekannt.")
            }

            if plattform == .pinterest {
                let pinnwand = zeile?.anpassen?.einstellungen?.pinnwand ?? verbindung?.voreinstellungen?.pinnwand
                if PostTexte.nichtLeer(pinnwand) == nil { liste.sperrt("Pinterest braucht eine Pinnwand, gewählt ist keine.") }
            }
            hinweise += liste.hinweise
        }
        return hinweise
    }

    /// Hat die Plattform einen sperrenden Hinweis?
    public static func istGesperrt(_ plattform: Plattform, _ hinweise: [Hinweis]) -> Bool {
        hinweise.contains { $0.plattform == plattform && $0.art == .sperrt }
    }

    /// Soll die Plattform für diese Art vorgewählt sein? Langvideo → nur YouTube; Short → alle; Bild → keine.
    public static func istVorgewaehlt(_ plattform: Plattform, art: VideoArt) -> Bool {
        switch art {
        case .langvideo: return plattform == .youtube
        case .short: return true
        case .bild: return false
        }
    }

    /// Zeilen eines neuen Blatts: eine je Plattform, die verbunden ist oder neu verbunden werden muss.
    /// An ist eine Zeile nur, wenn sie für die Art vorgewählt ist, verbunden ist und keinen sperrenden Hinweis hat.
    /// Startwerte für „Anpassen“ sind die Voreinstellungen der Verbindung.
    public static func vorwahl(art: VideoArt, verbindungen: [Verbindung], hinweise: [Hinweis]) -> [PostPlattform] {
        Plattform.allCases.compactMap { plattform in
            guard let verbindung = verbindungen.first(where: { $0.plattform == plattform }),
                  verbindung.status == .verbunden || verbindung.status == .neuVerbinden
            else { return nil }
            let an = istVorgewaehlt(plattform, art: art)
                && verbindung.status == .verbunden
                && !istGesperrt(plattform, hinweise)
            let anpassen = verbindung.voreinstellungen.map { PostAnpassen(einstellungen: $0) }
            return PostPlattform(plattform: plattform, an: an, anpassen: anpassen)
        }
    }

    /// Ein neues Blatt für ein Video: Titel des Videos, leere Beschreibung, „Jetzt“, Plattformen vorgewählt.
    public static func neuesBlatt(
        id: Kennung = Kennung(),
        video: Video,
        datei: Datei?,
        verbindungen: [Verbindung],
        grenzen: PlattformGrenzen,
        jetzt: Zeitpunkt,
        zeitzone: TimeZone = Takt.standardZeitzone
    ) -> PostBlatt {
        var blatt = PostBlatt(id: id, videoId: video.id, dateiId: datei?.id, titel: video.titel)
        blatt.plattformen = vorwahl(art: video.art, verbindungen: verbindungen, hinweise: [])
        let hinweise = pruefen(
            blatt: blatt, art: video.art, datei: datei, verbindungen: verbindungen,
            grenzen: grenzen, jetzt: jetzt, zeitzone: zeitzone)
        blatt.plattformen = vorwahl(art: video.art, verbindungen: verbindungen, hinweise: hinweise)
        return blatt
    }

    /// Schaltet jede Plattform mit sperrendem Hinweis aus (z. B. nach dem Wählen einer anderen Datei).
    public static func gesperrteAus(_ blatt: PostBlatt, hinweise: [Hinweis]) -> PostBlatt {
        var neu = blatt
        for index in neu.plattformen.indices where istGesperrt(neu.plattformen[index].plattform, hinweise) {
            neu.plattformen[index].an = false
        }
        return neu
    }

    // MARK: - Einzelne Prüfungen

    /// Sammelt die Hinweise einer Plattform; `nimmt`/`empfiehlt` je nach Art.
    struct Liste {
        let plattform: Plattform
        var hinweise: [Hinweis] = []

        mutating func sperrt(_ satz: String) {
            hinweise.append(Hinweis(plattform: plattform, art: .sperrt, satz: satz))
        }

        mutating func melde(_ art: HinweisArt, _ rest: String) {
            let verb = art == .sperrt ? "nimmt" : "empfiehlt"
            hinweise.append(Hinweis(plattform: plattform, art: art, satz: "\(plattform.name) \(verb) \(rest)"))
        }
    }

    /// Erst die sperrenden, dann die warnenden Werte einer Zeile.
    static func stufen(_ zeile: GrenzZeile) -> [(HinweisArt, GrenzWerte)] {
        [(.sperrt, zeile.sperrt), (.warnt, zeile.warnt)]
    }

    static func dateiPruefen(_ datei: Datei, _ zeile: GrenzZeile, lager: LagerGrenze, art: VideoArt, in liste: inout Liste) {
        for (hinweisArt, werte) in stufen(zeile) {
            // Größe: bei Plattformen über das Lager gilt die kleinere Grenze; nennt das Lager, wenn es die engere ist.
            let lagerGrenze = hinweisArt == .sperrt && zeile.ueberLager ? lager.dateiBytes : nil
            if let lagerGrenze, datei.groesseBytes > lagerGrenze, lagerGrenze < (werte.dateiBytes ?? Int.max) {
                liste.sperrt("\(liste.plattform.name) geht über das Lager, das höchstens \(Masse.groesse(lagerGrenze, aufrunden: false)) nimmt; "
                    + "diese Datei hat \(Masse.groesse(datei.groesseBytes, aufrunden: true)).")
            } else if let grenze = werte.dateiBytes, datei.groesseBytes > grenze {
                liste.melde(hinweisArt, "höchstens \(Masse.groesse(grenze, aufrunden: false)), diese Datei hat \(Masse.groesse(datei.groesseBytes, aufrunden: true)).")
            }
            if let grenze = werte.dauerMinMs, datei.dauerMs < grenze {
                liste.melde(hinweisArt, "mindestens \(Masse.dauer(grenze, aufrunden: false)), dieses Video dauert \(Masse.dauer(datei.dauerMs, aufrunden: false)).")
            }
            if let grenze = werte.dauerMaxMs, datei.dauerMs > grenze {
                liste.melde(hinweisArt, "höchstens \(Masse.dauer(grenze, aufrunden: false)), dieses Video dauert \(Masse.dauer(datei.dauerMs, aufrunden: true)).")
            }
            if let formate = werte.bildformate, !formate.contains(datei.bildformat) {
                let erlaubt = formate.map(Masse.bildformat).joined(separator: " oder ")
                liste.melde(hinweisArt, "\(Masse.alsArt(art)) nur \(erlaubt), diese Datei ist \(Masse.bildformat(datei.bildformat)).")
            }
            if let grenze = werte.breiteMax, datei.breite > grenze {
                liste.melde(hinweisArt, "höchstens \(grenze) Pixel Breite, diese Datei hat \(datei.breite).")
            }
            if let grenze = werte.bildrateMin, datei.bildrate < grenze {
                liste.melde(hinweisArt, "mindestens \(grenze) Bilder je Sekunde, diese Datei hat \(datei.bildrate).")
            }
            if let grenze = werte.bildrateMax, datei.bildrate > grenze {
                liste.melde(hinweisArt, "höchstens \(grenze) Bilder je Sekunde, diese Datei hat \(datei.bildrate).")
            }
        }
    }

    static func textPruefen(_ text: PostText, _ zeile: GrenzZeile, in liste: inout Liste) {
        for (hinweisArt, werte) in stufen(zeile) {
            if let grenze = werte.titelZeichen, let titel = text.titel, PostTexte.zeichen(titel) > grenze {
                liste.melde(hinweisArt, "höchstens \(grenze) Zeichen im Titel, dieser hat \(PostTexte.zeichen(titel)).")
            }
            if let grenze = werte.beschreibungZeichen, PostTexte.zeichen(text.beschreibung) > grenze {
                liste.melde(hinweisArt, "höchstens \(grenze) Zeichen in der Beschreibung, diese hat \(PostTexte.zeichen(text.beschreibung)).")
            }
            if let grenze = werte.hashtags, text.hashtags > grenze {
                liste.melde(hinweisArt, "höchstens \(grenze) Hashtags, der Text hat \(text.hashtags).")
            }
        }
    }
}

extension Plattform {
    /// Name der Plattform, wie er in Sätzen steht.
    public var name: String {
        switch self {
        case .youtube: return "YouTube"
        case .instagram: return "Instagram"
        case .tiktok: return "TikTok"
        case .pinterest: return "Pinterest"
        }
    }
}

/// Maße als Text für die Sätze (1 MB = 1 000 000 Bytes).
enum Masse {
    /// „412 MB“; ab 1 GB „2,9 GB“. Ist-Werte aufrunden, Grenzen abrunden: so sieht ein Überhang nie wie die Grenze aus.
    static func groesse(_ bytes: Int, aufrunden: Bool) -> String {
        if bytes < 1_000_000_000 {
            return String(teilen(bytes, 1_000_000, aufrunden)) + " MB"
        }
        let zehntel = teilen(bytes, 100_000_000, aufrunden)
        return komma(zehntel) + " GB"
    }

    /// Grenzen: „12 h“, „15 min“, „3 s“. Ist-Werte ab 1 min „3:40 min“, ab 1 h „1:01:40 h“, darunter „52 s“.
    static func dauer(_ ms: Int, aufrunden: Bool) -> String {
        if ms > 0, ms % 3_600_000 == 0 { return String(ms / 3_600_000) + " h" }
        if ms > 0, ms % 60_000 == 0 { return String(ms / 60_000) + " min" }
        let sekunden = teilen(ms, 1000, aufrunden)
        if sekunden < 60 { return String(sekunden) + " s" }
        return DauerText.uhr(sekunden: sekunden) + (sekunden < 3600 ? " min" : " h")
    }

    static func bildformat(_ format: Bildformat) -> String {
        switch format {
        case .quer: return "quer"
        case .hoch: return "hochkant"
        case .quadratisch: return "quadratisch"
        }
    }

    static func alsArt(_ art: VideoArt) -> String {
        switch art {
        case .langvideo: return "als Langvideo"
        case .short: return "als Short"
        case .bild: return "als Bild"
        }
    }

    static func teilen(_ wert: Int, _ teiler: Int, _ aufrunden: Bool) -> Int {
        aufrunden ? (wert + teiler - 1) / teiler : wert / teiler
    }

    /// Zehntel als Text mit Komma, ohne „,0“.
    static func komma(_ zehntel: Int) -> String {
        zehntel % 10 == 0 ? String(zehntel / 10) : String(zehntel / 10) + "," + String(zehntel % 10)
    }
}
