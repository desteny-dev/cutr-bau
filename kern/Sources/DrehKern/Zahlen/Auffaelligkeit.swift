import Foundation

/// Ein Zeit-Bereich (ms) zum Einfärben.
public struct ZeitBereich: Hashable, Sendable {
    public var vonMs: Int
    public var bisMs: Int

    public init(vonMs: Int, bisMs: Int) {
        self.vonMs = vonMs
        self.bisMs = bisMs
    }
}

/// Was die Auffälligkeit sagt.
public enum AuffaelligkeitArt: String, Hashable, Sendable {
    /// Größter Abfall gefunden (ab 5 Prozentpunkten).
    case abfall
    /// Kurve da, aber kein Fenster erreicht 5 Prozentpunkte.
    case keinAbfall
    /// Keine Kurve.
    case keineKurve
}

/// Genau eine Auffälligkeit je Video.
public struct Auffaelligkeit: Hashable, Sendable {
    public var art: AuffaelligkeitArt
    /// Der Satz, wie er angezeigt wird.
    public var satz: String
    /// Das Fenster (Film-Zeit; Zeit der Kurve, wenn die Länge abweicht); nur bei `abfall`.
    public var bereich: ZeitBereich?
    /// Abfall in Promille (Anteil am Anfang minus Anteil am Ende des Fensters); nur bei `abfall`.
    public var abfallPromille: Double?
    public var anfangPromille: Double?
    public var endePromille: Double?
}

extension Zahlen {
    /// Ab so viel Abfall (Promille = 5 Prozentpunkte) ist ein Fenster auffällig.
    public static let abfallMindestens = 50.0
    /// Unter dieser Länge gilt ein Video als kurz (Fenster und Anfang anders).
    public static let kurzUnterMs = 240_000
    /// Fenster bei langen Videos; bei kurzen 10 % der Dauer, mindestens 5 s.
    public static let fensterMs = 40_000
    public static let fensterKurzMindestensMs = 5_000
    /// Der Anfang zählt nicht mit: die ersten 30 s, bei kurzen Videos höchstens die ersten 20 %.
    public static let anfangMs = 30_000
    /// Fenster rücken in ganzen Sekunden weiter.
    public static let fensterSchrittMs = 1_000
    /// Liegen zwei Teile je zu mindestens diesem Anteil im Fenster, werden beide genannt.
    public static let zweiTeileAb = 0.4
    /// Die Kurve kommt bei YouTube ab Tag 3.
    public static let kurveAbMs = 3 * 86_400_000

    /// Fenster-Länge und Anfang (ms) zu einer Länge der Zeit-Achse.
    public static func fensterUndAnfang(laengeMs: Int) -> (fenster: Double, anfang: Double) {
        let laenge = Double(max(0, laengeMs))
        guard laengeMs < kurzUnterMs else { return (Double(fensterMs), Double(anfangMs)) }
        return (max(Double(fensterKurzMindestensMs), laenge / 10), min(Double(anfangMs), laenge * 0.2))
    }

    /// Die eine Auffälligkeit: das Fenster mit dem größten Abfall (frühestes bei Gleichstand), mit Teil und Kamera.
    /// - Parameter jetzt: für die Sätze ohne Kurve („Kurve kommt ab Tag 3“); der Kern liest nie die Uhr.
    public static func auffaelligkeit(
        _ antwort: ZahlenAntwort, stellen: [FilmStelle], jetzt: Zeitpunkt
    ) -> Auffaelligkeit {
        guard let kurve = antwort.kurve, let film = kurveImFilm(kurve, stellen: stellen) else {
            return Auffaelligkeit(art: .keineKurve, satz: satzOhneKurve(antwort.plattformen, jetzt: jetzt))
        }
        return auffaelligkeit(film, stellen: stellen)
    }

    /// Wie oben, für eine schon gelegte Kurve.
    public static func auffaelligkeit(_ film: KurveImFilm, stellen: [FilmStelle]) -> Auffaelligkeit {
        let (fenster, anfang) = fensterUndAnfang(laengeMs: film.laengeMs)
        let laenge = Double(film.laengeMs)
        var start = Int((anfang / Double(fensterSchrittMs)).rounded(.up)) * fensterSchrittMs
        var bester: (start: Int, abfall: Double, a: Double, e: Double)?
        while Double(start) + fenster <= laenge {
            let a = film.anteil(beiMs: Double(start))
            let e = film.anteil(beiMs: Double(start) + fenster)
            // Gleichstand (bis auf Rundungsreste): das frühere Fenster bleibt.
            if bester == nil || a - e > bester!.abfall + 1e-9 {
                bester = (start, a - e, a, e)
            }
            start += fensterSchrittMs
        }
        guard let b = bester, b.abfall >= abfallMindestens - 1e-9 else {
            return Auffaelligkeit(art: .keinAbfall, satz: "Kein auffälliger Abfall.")
        }
        let von = Double(b.start)
        let bis = von + fenster
        let bereich = ZeitBereich(vonMs: b.start, bisMs: gerundet(bis))
        var satz = "Größter Abfall bei \(DauerText.uhr(ms: bereich.vonMs))–"
            + "\(DauerText.uhr(ms: bereich.bisMs)) (−\(ZahlenText.prozentZahl(promille: b.abfall)) %)"
        if film.gestreckt, let wo = woImFilm(von: von, bis: bis, stellen: stellen) {
            satz += ": " + wo
        }
        satz += "."
        return Auffaelligkeit(
            art: .abfall, satz: satz, bereich: bereich, abfallPromille: b.abfall,
            anfangPromille: b.a, endePromille: b.e)
    }

    /// Satz ohne Kurve: „Kurve kommt ab Tag 3“ (YouTube-Post jünger als 3 Tage),
    /// „Kurve gibt es nur für YouTube“ (kein YouTube-Post), sonst „Noch keine Kurve“.
    public static func satzOhneKurve(_ posts: [PostZahlen], jetzt: Zeitpunkt) -> String {
        let youtube = posts.filter { $0.plattform == .youtube }.map(\.postZeit)
        guard let erster = youtube.min() else { return "Kurve gibt es nur für YouTube" }
        if jetzt.millisekunden - erster.millisekunden < kurveAbMs { return "Kurve kommt ab Tag 3" }
        return "Noch keine Kurve"
    }

    /// Wie viele ms die Bereiche zusammen bedecken; wo sie sich überlappen, zählt die Stelle nur einmal.
    static func bedecktMs(_ bereiche: [(von: Double, bis: Double)]) -> Double {
        var summe = 0.0
        var bis = -Double.infinity
        for b in bereiche.sorted(by: { $0.von < $1.von }) {
            let von = max(b.von, bis)
            if b.bis > von { summe += b.bis - von }
            bis = max(bis, b.bis)
        }
        return summe
    }

    /// „Teil ‚Form bauen‘, nur Kamera C“ bzw. „Teile ‚A‘ und ‚B‘“; nil, wenn kein Teil im Fenster liegt.
    static func woImFilm(von: Double, bis: Double, stellen: [FilmStelle]) -> String? {
        let fenster = bis - von
        guard fenster > 0 else { return nil }
        struct Anteil {
            let titel: String
            var ms: Double
            let erstes: Double
        }
        var reihenfolge: [Kennung] = []
        var anteile: [Kennung: Anteil] = [:]
        var kameras: Set<KameraBuchstabe> = []
        var ohneKamera = false
        var belegt: [(von: Double, bis: Double)] = []
        for stelle in geordnetNachZeit(stellen) {
            let anfang = max(von, Double(stelle.vonMs))
            let ende = min(bis, Double(stelle.bisMs))
            guard ende > anfang else { continue }
            let ms = ende - anfang
            belegt.append((anfang, ende))
            if let kamera = stelle.kamera { kameras.insert(kamera) } else { ohneKamera = true }
            if anteile[stelle.teilId] != nil {
                anteile[stelle.teilId]!.ms += ms
            } else {
                reihenfolge.append(stelle.teilId)
                anteile[stelle.teilId] = Anteil(titel: stelle.titel, ms: ms, erstes: anfang)
            }
        }
        let liste = reihenfolge.compactMap { anteile[$0] }
        guard !liste.isEmpty else { return nil }
        // Größter Anteil zuerst; bei Gleichstand der frühere Teil.
        let nachGroesse = liste.enumerated()
            .sorted { $0.element.ms != $1.element.ms ? $0.element.ms > $1.element.ms : $0.offset < $1.offset }
            .map(\.element)
        var text: String
        if nachGroesse.count >= 2, nachGroesse[1].ms >= zweiTeileAb * fenster - 1e-9 {
            let zwei = [nachGroesse[0], nachGroesse[1]].sorted { $0.erstes < $1.erstes }
            text = "Teile ‚\(zwei[0].titel)‘ und ‚\(zwei[1].titel)‘"
        } else {
            text = "Teil ‚\(nachGroesse[0].titel)‘"
        }
        // Kamera nur, wenn das ganze Fenster eine bekannte Kamera zeigt; überlappende Stücke zählen nur einmal.
        if !ohneKamera, kameras.count == 1, let kamera = kameras.first, bedecktMs(belegt) >= fenster - 0.5 {
            text += ", nur Kamera \(kamera.rawValue)"
        }
        return text
    }
}
