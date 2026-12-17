import Foundation

/// Der eine mögliche Schritt in einer Plattform-Zeile.
public enum PostSchritt: String, Hashable, Sendable, CaseIterable {
    /// Post absagen (geht bis zur Veröffentlichung).
    case absagen = "Absagen"
    /// Den Post bei der Plattform öffnen (Link).
    case linkOeffnen = "Öffnen"
    /// TikTok öffnen und den Entwurf dort fertigstellen.
    case tiktokOeffnen = "TikTok öffnen"
    /// Die Verbindung öffnen und neu anmelden.
    case verbindungOeffnen = "Verbindung öffnen"
    /// Den Post absagen und eine andere Datei wählen.
    case andereDatei = "Andere Datei"
    /// Den Post absagen und das Blatt ändern.
    case aendern = "Ändern"
    /// Sofort noch einmal versuchen.
    case erneutVersuchen = "Erneut versuchen"

    public var text: String { rawValue }
}

/// Was eine Plattform-Zeile zeigt: Satz, darunter ggf. ein Zusatz, ein Schritt und höchstens ein weiterer
/// (nur bei „In TikTok fertigstellen“: daneben „Absagen“, Prüfung FP2 G5).
public struct PostAnzeige: Hashable, Sendable {
    public var satz: String
    /// Zweite Zeile, z. B. der Grund der Plattform im Wortlaut.
    public var zusatz: String?
    public var schritt: PostSchritt?
    /// Ziel von `linkOeffnen`.
    public var link: String?
    /// Zweiter, kleinerer Schritt neben `schritt`.
    public var weitererSchritt: PostSchritt?

    public init(satz: String, zusatz: String? = nil, schritt: PostSchritt? = nil, link: String? = nil, weitererSchritt: PostSchritt? = nil) {
        self.satz = satz
        self.zusatz = zusatz
        self.schritt = schritt
        self.link = link
        self.weitererSchritt = weitererSchritt
    }
}

/// Zustand eines Post-Laufs → sichtbarer Satz und Ausweg (Auftrag P04, Punkt 9; PLAN_POSTEN 3.3).
public enum PostZustandSatz {
    /// Was eine Plattform-Zeile zeigt. Ein Hinweis des Servers (`PostLauf.hinweis`, nur bei Läufen, die noch laufen)
    /// steht als Zusatz unter dem Satz.
    public static func anzeige(_ lauf: PostLauf, jetzt: Zeitpunkt, zeitzone: TimeZone = Takt.standardZeitzone) -> PostAnzeige {
        var ergebnis = grundAnzeige(lauf, jetzt: jetzt, zeitzone: zeitzone)
        if lauf.zustand != .fehler, ergebnis.zusatz == nil, let hinweis = lauf.hinweis, !hinweis.isEmpty {
            ergebnis.zusatz = hinweis
        }
        return ergebnis
    }

    /// Ein kurzer Satz für das Video (Liste „wartet“): was gerade mit dem Post geschieht.
    /// Gleiche Wörter wie `anzeige`, nur bei „lädt“ und „wird veröffentlicht“ ohne Zahl.
    public static func kurzSatz(_ lauf: PostLauf, jetzt: Zeitpunkt, zeitzone: TimeZone = Takt.standardZeitzone) -> String {
        switch lauf.zustand {
        case .laedt: return "Wird gerade hochgeladen"
        case .wirdVeroeffentlicht: return "Wird gerade veröffentlicht"
        default: return anzeige(lauf, jetzt: jetzt, zeitzone: zeitzone).satz
        }
    }

    /// Darf der Nutzer diesen Lauf jetzt absagen? Die einzige Stelle dieser Regel im Kern (Server: `absagenGrund` in
    /// posten/lauf.ts, Auftrag VS1). Der Kern kennt den inneren Schritt des Servers nicht; er nutzt nur Zustand,
    /// Fehlerart und „neuer Versuch“, und der Server entscheidet am Ende allein (409 mit Satz):
    /// - Nein: online (Cutr löscht nichts bei der Plattform), „wird veröffentlicht“ (es geschieht gerade),
    ///   ein Fehler, der noch auf einen neuen Versuch wartet (Absagen geht danach).
    /// - Ja: freigegeben, wartet auf den PC, lädt, bereit, „In TikTok fertigstellen“, ein Fehler ohne neuen Versuch
    ///   oder „neu verbinden“. Ein schon abgesagter Lauf: Ja (der Server antwortet 200, nichts ändert sich).
    public static func absagenErlaubt(_ lauf: PostLauf, jetzt: Zeitpunkt) -> Bool {
        switch lauf.zustand {
        case .online, .wirdVeroeffentlicht:
            return false
        case .freigegeben, .wartetAufPC, .laedt, .bereit, .inTiktokFertigstellen, .abgesagt:
            return true
        case .fehler:
            if lauf.fehler?.art == .neuVerbinden { return true }
            guard let naechster = lauf.naechsterVersuchAm else { return true }
            return naechster <= jetzt && lauf.fehler?.art != .voruebergehend
        }
    }

    /// Der Satz, warum Absagen jetzt nicht geht (oder nil, wenn es geht). Gleiche Wörter wie der Server.
    public static func absagenGrund(_ lauf: PostLauf, jetzt: Zeitpunkt, zeitzone: TimeZone = Takt.standardZeitzone) -> String? {
        if absagenErlaubt(lauf, jetzt: jetzt) { return nil }
        let name = lauf.plattform.name
        switch lauf.zustand {
        case .online:
            return "Dieser Post ist schon online. Cutr löscht nichts bei \(name)."
        case .fehler:
            let zeit = PostZeit.ortszeit(max(lauf.naechsterVersuchAm ?? jetzt, jetzt), zeitzone: zeitzone).uhrzeit
            return "Cutr versucht es um \(zeit) noch einmal. Absagen geht danach."
        default:
            return "Dieser Post wird gerade veröffentlicht. Absagen geht jetzt nicht mehr. Cutr löscht nichts bei \(name)."
        }
    }

    /// Der Satz nach dem Absagen eines Laufs im endgültigen Fehler beim Veröffentlichen oder bei der Link-Suche:
    /// Cutr weiß nicht sicher, ob der Post schon draußen ist (VS1). Der Server schickt ihn mit der Antwort mit.
    public static func absagenUnsicherSatz(_ plattform: Plattform) -> String {
        "Abgesagt. Cutr weiß nicht sicher, ob der Post schon draußen ist. Bitte bei \(plattform.name) nachsehen."
    }

    static func grundAnzeige(_ lauf: PostLauf, jetzt: Zeitpunkt, zeitzone: TimeZone) -> PostAnzeige {
        switch lauf.zustand {
        case .freigegeben, .wartetAufPC:
            return PostAnzeige(satz: "Wartet auf den PC", schritt: .absagen)
        case .laedt:
            let prozent = min(100, max(0, lauf.fortschrittProzent ?? 0))
            return PostAnzeige(satz: "Lädt \(prozent) %", schritt: .absagen)
        case .bereit:
            if let geplant = lauf.geplantFuer, geplant > jetzt {
                return PostAnzeige(satz: "Geplant · " + PostZeit.text(geplant, jetzt: jetzt, zeitzone: zeitzone), schritt: .absagen)
            }
            return PostAnzeige(satz: "Wird veröffentlicht", schritt: .absagen)
        case .wirdVeroeffentlicht:
            return PostAnzeige(satz: "Wird veröffentlicht")
        case .online:
            guard let link = lauf.link else { return PostAnzeige(satz: "Online") }
            return PostAnzeige(satz: "Online ↗", schritt: .linkOeffnen, link: link)
        case .inTiktokFertigstellen:
            return PostAnzeige(satz: "In TikTok fertigstellen", schritt: .tiktokOeffnen, weitererSchritt: .absagen)
        case .abgesagt:
            return PostAnzeige(satz: "Abgesagt")
        case .fehler:
            return fehlerAnzeige(lauf, jetzt: jetzt, zeitzone: zeitzone)
        }
    }

    static func fehlerAnzeige(_ lauf: PostLauf, jetzt: Zeitpunkt, zeitzone: TimeZone) -> PostAnzeige {
        guard let fehler = lauf.fehler else { return PostAnzeige(satz: "Fehler", schritt: .absagen) }
        switch fehler.art {
        case .neuVerbinden:
            return PostAnzeige(satz: "Fehler · neu verbinden", zusatz: fehler.satz, schritt: .verbindungOeffnen)
        case .dateiPasstNicht:
            return PostAnzeige(satz: "Fehler · Datei passt nicht", zusatz: fehler.satz, schritt: .andereDatei)
        case .abgelehnt:
            return PostAnzeige(satz: "Fehler · abgelehnt", zusatz: fehler.satz, schritt: .aendern)
        case .voruebergehend:
            guard let naechster = lauf.naechsterVersuchAm, naechster > jetzt else {
                return PostAnzeige(satz: "Fehler · nicht erreichbar", zusatz: fehler.satz, schritt: .erneutVersuchen,
                               weitererSchritt: .absagen)
            }
            let ziel = PostZeit.ortszeit(naechster, zeitzone: zeitzone)
            let heute = PostZeit.ortszeit(jetzt, zeitzone: zeitzone)
            let wann = ziel.tag == heute.tag ? "um " + ziel.uhrzeit : PostZeit.text(naechster, jetzt: jetzt, zeitzone: zeitzone)
            // Solange ein neuer Versuch wartet, geht Absagen nicht (VS1: „Absagen geht danach“).
            return PostAnzeige(satz: "Fehler · neuer Versuch " + wann, zusatz: fehler.satz)
        }
    }
}

/// Neue Versuche bei vorübergehenden Fehlern (PLAN_POSTEN 3.3): nach 1, 5, 15, 60 min, dann Fehler.
public enum PostWiederholung {
    public static let abstaendeMs = [1, 5, 15, 60].map { $0 * 60_000 }

    /// Nächster Versuch nach `versuche` gescheiterten Versuchen (ab 1), gerechnet ab `fehlgeschlagenAm`.
    /// nil = keine weiteren Versuche, der Post bleibt im Fehler.
    public static func naechsterVersuch(versuche: Int, fehlgeschlagenAm: Zeitpunkt) -> Zeitpunkt? {
        guard versuche >= 1, versuche <= abstaendeMs.count else { return nil }
        return Zeitpunkt(millisekunden: fehlgeschlagenAm.millisekunden + abstaendeMs[versuche - 1])
    }
}
