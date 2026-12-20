import Foundation

// Auftrag E01: Konto → „Claude verbinden“. Die Seite zeigt die Adresse des MCP-Servers zum Kopieren, eine kurze Anleitung und die
// Liste der verbundenen Claude-Clients; jeden kann man trennen. Trennen ist beim Server endgültig, darum gilt wie überall die
// Rückgängig-Frist: Die Zeile zeigt erst „Rückgängig“, gesendet wird erst danach (`ClaudeVerbinden.rueckgaengigSekunden`).
// Ob eine KI verbunden ist, folgt aus derselben Liste (`KIVerbindung`): Die Seite „Plan erstellen“ fragt nicht selbst.
// Die Oberfläche rechnet nichts: Texte, Zeilen und Zustände kommen von hier.

// MARK: - Server-Adresse

/// Die fest vorgegebene Adresse des Servers. Ändern lässt sie sich nur in den Einstellungen des Kontos.
public enum ServerVorgabe {
    public static let adresse = "https://cutr-server.at-nathan-dev.workers.dev"

    /// Die Adresse des MCP-Servers, die man in Claude einträgt: die eingestellte Server-Adresse + `/mcp`.
    /// Ein Schrägstrich am Ende und Leerzeichen fallen weg, damit eine geänderte Einstellung gleich durchschlägt.
    /// Fehlt `https://` (so steht die Adresse im Feld und im Konto), wird es ergänzt: Claude braucht die ganze Adresse.
    public static func mcpAdresse(server: String) -> String {
        var text = server.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") { text.removeLast() }
        if !text.contains("://") { text = "https://" + text }
        return text + "/mcp"
    }

    /// Ist die Adresse die vorgegebene (mit oder ohne `https://`, ohne Schrägstrich am Ende, ohne Beachtung der Groß-/Kleinschreibung)?
    public static func istVorgabe(_ text: String) -> Bool {
        vergleichbar(text) == vergleichbar(adresse)
    }

    private static func vergleichbar(_ text: String) -> String {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while t.hasSuffix("/") { t.removeLast() }
        if t.hasPrefix("https://") { t.removeFirst("https://".count) }
        return t
    }
}

// MARK: - Verbundene Clients

/// Ein verbundener Claude-Client, wie der Server ihn meldet (`GET /api/v1/claude_verbindungen`).
public struct ClaudeVerbindung: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var angelegt: Zeitpunkt
    /// Wann dieser Client zuletzt etwas gelesen oder geschrieben hat; nil = noch nie.
    public var zuletzt: Zeitpunkt?

    public init(id: String, name: String, angelegt: Zeitpunkt, zuletzt: Zeitpunkt? = nil) {
        self.id = id
        self.name = name
        self.angelegt = angelegt
        self.zuletzt = zuletzt
    }
}

/// Ob eine KI verbunden ist. `unbekannt` heißt: noch nicht gefragt oder kein Netz – dann zeigt keine Seite einen Hinweis „keine KI“.
public enum KIVerbindung: Hashable, Sendable {
    case unbekannt
    case keine
    case verbunden(PlanQuelle)

    /// Aus der Liste der verbundenen Clients (nil = noch nicht geholt).
    public static func aus(claudeVerbindungen liste: [ClaudeVerbindung]?) -> KIVerbindung {
        guard let liste else { return .unbekannt }
        return liste.isEmpty ? .keine : .verbunden(.claude)
    }
}

// MARK: - Die Seite

/// Eine Zeile der Liste.
public struct ClaudeVerbindenZeile: Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    /// „verbunden vor 3 Tagen · zuletzt gestern“; bei einer zum Trennen vorgemerkten Zeile „wird getrennt“.
    public var zusatz: String
    /// Ist die Zeile zum Trennen vorgemerkt (der Knopf heißt dann „Rückgängig“)?
    public var vorgemerkt: Bool
    public var knopf: String
}

/// Wie die Liste gerade dasteht.
public enum ClaudeVerbindenListe: Hashable, Sendable {
    /// Noch nicht geholt.
    case laedt
    /// Geholt, aber keine verbunden.
    case leer
    /// Geholt, mindestens eine.
    case liste
    /// Holen ging schief; die Zeile sagt warum.
    case fehler(String)
}

/// Die Seite „Claude verbinden“.
public struct ClaudeVerbinden: Hashable, Sendable {
    public var titel: String { Self.seitenTitel }
    /// Der Name der Seite; derselbe steht in der Konto-Zeile, im Knopf auf „Plan erstellen“ und in der Kopfzeile.
    public static let seitenTitel = "Claude verbinden"

    /// Die Zeile unter „Claude verbinden“ im Konto.
    public static func kontoZeile(_ verbindung: KIVerbindung) -> String {
        switch verbindung {
        case .verbunden: return "Verbunden"
        case .keine: return "Noch nichts verbunden"
        case .unbekannt: return "Claude plant für dich"
        }
    }
    /// Die Adresse zum Kopieren.
    public var mcpAdresse: String
    public var kopierKnopf: String { "Adresse kopieren" }
    public var kopiertText: String { "Kopiert" }
    /// Was zu tun ist, in drei kurzen Schritten.
    public var schritte: [String]
    public var liste: ClaudeVerbindenListe
    /// Die Überschrift über der Liste.
    public var listenKopf: String
    /// Eine ruhige Zeile unter dem Listenkopf (leer: was fehlt; Fehler: warum es nicht ging); sonst nil.
    public var listenZeile: String?
    public var zeilen: [ClaudeVerbindenZeile]

    /// So viele Sekunden bleibt „Rückgängig“ stehen, bevor das Trennen zum Server geht.
    public static let rueckgaengigSekunden = 5

    public static let anleitung: [String] = [
            "Adresse kopieren.",
            "In Claude: Einstellungen → Konnektoren → Konnektor hinzufügen, die Adresse einfügen.",
            "Mit deinem Cutr-Konto bestätigen. Danach steht Claude hier in der Liste.",
    ]

    /// - Parameters:
    ///   - server: die eingestellte Adresse des Servers.
    ///   - verbindungen: die Liste vom Server; nil = noch nicht geholt.
    ///   - fehler: warum das Holen nicht ging (nur wenn `verbindungen` nil ist).
    ///   - vorgemerkt: Kennungen, die der Nutzer getrennt hat und die noch zurückgeholt werden können.
    ///   - jetzt: für „vor 3 Tagen“.
    public static func bauen(
        server: String, verbindungen: [ClaudeVerbindung]?, fehler: String? = nil, vorgemerkt: Set<String> = [],
        jetzt: Zeitpunkt, zeitzone: TimeZone = Takt.standardZeitzone
    ) -> ClaudeVerbinden {
        let adresse = ServerVorgabe.mcpAdresse(server: server)
        let zeilen = (verbindungen ?? []).map { zeile($0, vorgemerkt: vorgemerkt.contains($0.id), jetzt: jetzt, zeitzone: zeitzone) }
        let liste: ClaudeVerbindenListe
        let kopf: String
        var satz: String?
        if let verbindungen {
            if verbindungen.isEmpty {
                liste = .leer
                kopf = "Noch nichts verbunden"
                satz = "Ohne Verbindung kann Claude nicht planen. Die Aufträge warten, bis du verbunden hast."
            } else {
                liste = .liste
                kopf = "Verbunden"
            }
        } else if let fehler {
            liste = .fehler(fehler)
            kopf = "Verbunden"
            satz = fehler
        } else {
            liste = .laedt
            kopf = "Verbunden"
            satz = "Wird geladen…"
        }
        return ClaudeVerbinden(
            mcpAdresse: adresse, schritte: anleitung, liste: liste, listenKopf: kopf, listenZeile: satz,
            zeilen: zeilen)
    }

    /// Eine Zeile: „verbunden vor 3 Tagen · zuletzt gestern“ (ohne „zuletzt“, solange der Client nie etwas getan hat).
    public static func zeile(
        _ verbindung: ClaudeVerbindung, vorgemerkt: Bool, jetzt: Zeitpunkt, zeitzone: TimeZone = Takt.standardZeitzone
    ) -> ClaudeVerbindenZeile {
        let heute = Kalendertag(zeitpunkt: jetzt, zeitzone: zeitzone)
        var zusatz = "verbunden " + DrehUebersicht.vorText(Kalendertag(zeitpunkt: verbindung.angelegt, zeitzone: zeitzone), heute: heute)
        if let zuletzt = verbindung.zuletzt {
            zusatz += " · zuletzt " + DrehUebersicht.vorText(Kalendertag(zeitpunkt: zuletzt, zeitzone: zeitzone), heute: heute)
        }
        if vorgemerkt { zusatz = "wird getrennt" }
        return ClaudeVerbindenZeile(
            id: verbindung.id, name: verbindung.name.isEmpty ? "Claude" : verbindung.name, zusatz: zusatz,
            vorgemerkt: vorgemerkt, knopf: vorgemerkt ? "Rückgängig" : "Trennen")
    }

    /// Der Satz zu einem Fehler beim Holen oder Trennen.
    public static func fehlerSatz(_ fehler: NetzFehler) -> String {
        switch fehler {
        case .keinNetz, .serverFehler: return "Kein Netz oder der Server antwortet nicht. Versuch es gleich noch einmal."
        case .abgemeldet: return "Du bist abgemeldet. Melde dich wieder an."
        case .abgelehnt, .antwortUnlesbar: return "Das ging nicht. Versuch es gleich noch einmal."
        }
    }
}
