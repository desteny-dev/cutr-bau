import Foundation
import Network
import Observation
import DrehKern

// Auftrag VA1: Anmelden und die eigenen Daten sehen.
// Dieser Zustand führt durch die drei Schritte (Server, E-Mail, Code), hält den Abgleich am Laufen und liefert der Konto-Seite
// ihre Texte. Er rechnet nichts Eigenes über die Daten: Dokumente, Anmeldung, Warteschlange und Abgleich kommen aus dem Kern
// (`AbgleichDienst`); die Seiten zeigen nur, was hier steht.

/// Wo die App steht: noch nicht entschieden (kurz nach dem Start), Anmeldung oder die eigentliche App.
enum AnmeldePhase: Sendable {
    case start
    case anmelden
    case app
}

/// Die drei Schritte der Anmeldung.
enum AnmeldeSchritt: Sendable {
    case server
    case email
    case code
}

/// Ein Fehl-Satz unter der Karte. `serverAendern`: Darunter steht der Verweis „Server ändern“.
struct AnmeldeFehler: Equatable, Sendable {
    let satz: String
    let serverAendern: Bool

    init(_ satz: String, serverAendern: Bool = false) {
        self.satz = satz
        self.serverAendern = serverAendern
    }
}

// MARK: - Sätze und Texte

/// Alle Sätze der Anmeldung und der Konto-Seite an einer Stelle. Wo der Server einen deutschen Satz liefert, wird er durchgereicht.
enum AnmeldeSaetze {
    static let falscherCode = "Der Code stimmt nicht."
    static let abgelaufen = "Der Code ist abgelaufen."
    static let codeUnvollstaendig = "Gib die sechs Ziffern aus der Mail ein."
    static let nichtZugelassen = "Diese E-Mail ist nicht zugelassen."
    static let emailUngueltig = "Bitte gib eine gültige E-Mail an."
    static let serverUngueltig = "Diese Adresse passt nicht. Beispiel: cutr.desteny.at"
    static let serverStumm = "Der Server antwortet nicht. Stimmt die Adresse?"
    static let keinNetz = "Kein Netz. Versuche es noch einmal."
    static let abgemeldet = "Du bist abgemeldet. Melde dich neu an."
    static let allgemein = "Das hat nicht geklappt. Versuche es noch einmal."

    /// Die Fehl-Sätze aus dem Kern (`NetzFehler`) als ein Satz für die Seite.
    /// - Parameters:
    ///   - schritt: wo der Fehler auftrat (beim Code bedeutet eine Ablehnung „falscher oder abgelaufener Code“).
    ///   - hatNetz: Hat das iPhone gerade Netz? Ohne Netz heißt „nicht erreichbar“: kein Netz, mit Netz: Adresse prüfen.
    static func fehler(_ fehler: any Error, schritt: AnmeldeSchritt, hatNetz: Bool) -> AnmeldeFehler {
        guard let netz = fehler as? NetzFehler else { return AnmeldeFehler(allgemein) }
        switch netz {
        case .abgelehnt(_, let text):
            if schritt == .code {
                return AnmeldeFehler(text.lowercased().contains("expir") ? abgelaufen : falscherCode)
            }
            if let satz = serverSatz(text) {
                return AnmeldeFehler(satz.contains("E-Mail") && satz.contains("bestätigt") ? nichtZugelassen : satz)
            }
            return AnmeldeFehler(allgemein)
        case .abgemeldet:
            // Beim Anmelden: der Server kennt den Code nicht (401).
            return AnmeldeFehler(schritt == .code ? falscherCode : abgemeldet)
        case .serverFehler(_, let text):
            if let satz = serverSatz(text) { return AnmeldeFehler(satz) }
            return AnmeldeFehler(serverStumm, serverAendern: true)
        case .keinNetz(let grund):
            if let satz = satzNachStatus(grund) {
                // 403 „Die E-Mail ist nicht bestätigt.“: die E-Mail steht nicht auf der Liste des Servers.
                if grund.hasPrefix("Server antwortet 403"), satz.contains("E-Mail") { return AnmeldeFehler(nichtZugelassen) }
                return AnmeldeFehler(satz)
            }
            if !hatNetz { return AnmeldeFehler(keinNetz) }
            return AnmeldeFehler(serverStumm, serverAendern: true)
        case .antwortUnlesbar:
            return AnmeldeFehler(serverStumm, serverAendern: true)
        }
    }

    /// „Server antwortet 429: Zu viele …“ → der Satz nach dem Doppelpunkt, wenn er wie ein Satz aussieht.
    private static func satzNachStatus(_ grund: String) -> String? {
        let vorspann = "Server antwortet "
        guard grund.hasPrefix(vorspann), let stelle = grund.range(of: ": ") else { return nil }
        return serverSatz(String(grund[stelle.upperBound...]))
    }

    /// Ein Satz des Servers, den man zeigen darf: Großbuchstabe vorn, Satzzeichen hinten, nicht lang, kein Programm-Text.
    static func serverSatz(_ text: String) -> String? {
        let satz = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let erster = satz.first, let letzter = satz.last else { return nil }
        guard erster.isUppercase, ".!?".contains(letzter), satz.count <= 140 else { return nil }
        guard !satz.contains("{"), !satz.contains("<") else { return nil }
        return satz
    }

    /// „Zuletzt abgeglichen“: „gerade eben“, „vor 2 min“, „vor 3 Std.“, „vor 2 Tagen“; war der letzte Versuch ohne Netz: „kein Netz“.
    static func zuletzt(letzter: Date?, ohneNetz: Bool, jetzt: Date) -> String {
        if ohneNetz { return "kein Netz" }
        guard let letzter else { return "noch nicht" }
        let sekunden = max(0, Int(jetzt.timeIntervalSince(letzter)))
        if sekunden < 60 { return "gerade eben" }
        let minuten = sekunden / 60
        if minuten < 60 { return "vor \(minuten) min" }
        let stunden = minuten / 60
        if stunden < 24 { return "vor \(stunden) Std." }
        let tage = stunden / 24
        return tage == 1 ? "vor 1 Tag" : "vor \(tage) Tagen"
    }

    /// Der Satz der Nachfrage beim Abmelden; wartende Änderungen stehen darin.
    static func abmeldenSatz(wartend: Int) -> String {
        switch wartend {
        case 0:
            return "Danach meldest du dich mit einem neuen Code wieder an."
        case 1:
            return "1 Änderung ist noch nicht gesendet. Sie wird nach der nächsten Anmeldung gesendet."
        default:
            return "\(wartend) Änderungen sind noch nicht gesendet. Sie werden nach der nächsten Anmeldung gesendet."
        }
    }
}

/// Die Adresse des Servers, wie man sie tippt (`cutr.desteny.at`), und wie sie die App speichert (`https://cutr.desteny.at`).
enum ServerAdresseText {
    /// Ergänzt `https://`, wenn kein Schema dasteht; nil = keine brauchbare Adresse.
    static func normalisieren(_ eingabe: String) -> URL? {
        var text = eingabe.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }
        if !text.contains("://") { text = "https://" + text }
        while text.hasSuffix("/") { text.removeLast() }
        guard let url = URL(string: text), let schema = url.scheme?.lowercased(), schema == "https" || schema == "http",
              let host = url.host, !host.isEmpty
        else { return nil }
        return url
    }

    /// So steht die Adresse im Feld und auf der Konto-Seite: ohne `https://`.
    static func anzeige(_ adresse: URL) -> String {
        var text = adresse.absoluteString
        if text.hasPrefix("https://") { text.removeFirst("https://".count) }
        return text
    }
}

// MARK: - Umgebung

/// Alles, was der Anmelde-Zustand von außen braucht (Einstellungen, Speicher, Netz). Auf dem iPhone `geraet`; die Tests setzen eigene.
struct AnmeldeUmgebung {
    /// Die gemerkte Adresse des Servers.
    var adresse: @MainActor () -> URL?
    var adresseMerken: @MainActor (URL) -> Void
    /// Die E-Mail des Kontos (nur zum Anzeigen).
    var email: @MainActor () -> String?
    var emailMerken: @MainActor (String) -> Void
    /// Der Abgleich für diese Adresse (Speicher, Sitzung, Netz).
    var dienstBauen: @MainActor (URL) throws -> AbgleichDienst
    /// Hat das iPhone gerade Netz? Nur um „kein Netz“ von „Adresse falsch“ zu unterscheiden.
    var hatNetz: @MainActor () -> Bool
    /// Auftrag WG: Derselbe Abgleich, aber abseits des Haupt-Fadens gebaut (er liest beim Bauen jede gespeicherte Datei; beim Start
    /// stand der Haupt-Faden dafür still). nil = `dienstBauen` auf dem Haupt-Faden (Tests).
    var dienstAbseits: (@Sendable (URL) throws -> AbgleichDienst)? = nil

    static let emailSchluessel = "cutr.konto_email"

    /// Auf dem iPhone: Adresse und E-Mail in den Einstellungen, Sitzung im Schlüsselbund, Daten im Speicher der App.
    static var geraet: AnmeldeUmgebung {
        AnmeldeUmgebung(
            adresse: { ServerAdresse.wert },
            adresseMerken: { ServerAdresse.setzen($0) },
            email: { UserDefaults.standard.string(forKey: AnmeldeUmgebung.emailSchluessel) },
            emailMerken: { UserDefaults.standard.set($0, forKey: AnmeldeUmgebung.emailSchluessel) },
            dienstBauen: { adresse in try AnmeldeUmgebung.geraetDienst(adresse) },
            hatNetz: { NetzWaechter.gemeinsam.hatNetz },
            dienstAbseits: { adresse in try AnmeldeUmgebung.geraetDienst(adresse) }
        )
    }

    /// Der Abgleich auf dem iPhone: Speicher der App, Sitzung im Schlüsselbund, Netz zur Adresse.
    private static func geraetDienst(_ adresse: URL) throws -> AbgleichDienst {
        let netz = ServerNetz(adresse: adresse, sitzung: Sitzung())
        return try AbgleichDienst(speicher: try DateiSpeicher(), netz: netz)
    }

    /// Für die Bilder: nichts wird gemerkt, nichts gebaut.
    static var bild: AnmeldeUmgebung {
        AnmeldeUmgebung(
            adresse: { nil },
            adresseMerken: { _ in },
            email: { nil },
            emailMerken: { _ in },
            dienstBauen: { _ in throw NetzFehler.keinNetz("Bild") },
            hatNetz: { true }
        )
    }
}

/// Beobachtet, ob das iPhone Netz hat (nur für den Satz bei einem Fehler).
final class NetzWaechter: @unchecked Sendable {
    static let gemeinsam = NetzWaechter()

    private let beobachter = NWPathMonitor()
    private let schloss = NSLock()
    private var da = true

    private init() {
        beobachter.pathUpdateHandler = { [weak self] pfad in
            self?.setze(pfad.status == .satisfied)
        }
        beobachter.start(queue: DispatchQueue(label: "app.cutr.netzwaechter"))
    }

    var hatNetz: Bool {
        schloss.withLock { da }
    }

    private func setze(_ neu: Bool) {
        schloss.withLock { da = neu }
    }
}

// MARK: - Zustand

/// Der Zustand der Anmeldung und des Abgleichs. Gehört zu `AppZustand.anmeldung`; im Beispiel-Modus (`-beispiel`) gibt es ihn nicht.
@MainActor
@Observable
final class AnmeldeZustand {
    private(set) var phase: AnmeldePhase = .start
    private(set) var schritt: AnmeldeSchritt = .email
    /// Was in den Feldern steht. Geändert wird nur über `serverEingeben`, `emailEingeben`, `codeEingeben` (sie löschen den Fehl-Satz).
    private(set) var serverText = ""
    private(set) var email = ""
    private(set) var code = ""
    private(set) var fehler: AnmeldeFehler?
    /// Ein ruhiger Hinweis unter der Karte („Code gesendet an …“); verschwindet mit dem nächsten Fehl-Satz.
    private(set) var hinweis: String?
    private(set) var beschaeftigt = false
    /// Die gemerkte Adresse des Servers und die E-Mail des angemeldeten Kontos (für die Konto-Seite).
    private(set) var serverAdresse: URL?
    private(set) var kontoEmail: String?
    /// Wann der letzte Abgleich gelang, ob der letzte Versuch ohne Netz endete, und wie viele Änderungen noch warten.
    private(set) var letzterAbgleich: Date?
    private(set) var ohneNetz = false
    private(set) var wartend = 0
    /// Die Nachfrage beim Abmelden ist offen.
    var abmeldenNachfrage = false
    /// Die Nachfrage „Server ändern?“ im Konto ist offen (Auftrag E01).
    var serverAendernNachfrage = false

    // Auftrag E01: Claude. Die Liste der verbundenen Clients (nil = noch nicht geholt), warum das Holen nicht ging, die Clients, die
    // der Nutzer getrennt hat und die noch 5 s zurückgeholt werden können, und warum „Planen lassen“ je Video nicht ging.
    private(set) var claudeVerbindungen: [ClaudeVerbindung]?
    private(set) var claudeFehler: String?
    private(set) var trennenVorgemerkt: Set<String> = []
    private(set) var trennenFehler: String?
    private(set) var planFehler: [Kennung: PlanFehler] = [:]

    @ObservationIgnored private let umgebung: AnmeldeUmgebung
    @ObservationIgnored private weak var app: AppZustand?
    @ObservationIgnored private var dienst: AbgleichDienst?
    @ObservationIgnored private(set) var takt: AbgleichTakt?
    @ObservationIgnored private var trennenAufgaben: [String: Task<Void, Never>] = [:]
    /// Auftrag WG: Nummer der zuletzt begonnenen und der zuletzt gezeigten Übernahme. Die Daten werden abseits gerechnet; kommt eine
    /// ältere Übernahme nach einer neueren an, bleibt die neuere stehen (sie hat die späteren Daten gelesen).
    @ObservationIgnored private var uebernahmeBegonnen = 0
    @ObservationIgnored private var uebernahmeGezeigt = 0

    init(umgebung: AnmeldeUmgebung = .geraet, app: AppZustand? = nil) {
        self.umgebung = umgebung
        self.app = app
    }

    /// Für die Bilder: ein fester Stand ohne Netz und ohne Speicher.
    static func fuerBild(
        schritt: AnmeldeSchritt,
        server: String = "",
        email: String = "",
        code: String = "",
        fehler: AnmeldeFehler? = nil,
        hinweis: String? = nil
    ) -> AnmeldeZustand {
        let zustand = AnmeldeZustand(umgebung: .bild)
        zustand.phase = .anmelden
        zustand.schritt = schritt
        zustand.serverText = server
        zustand.email = email
        zustand.code = code
        zustand.fehler = fehler
        zustand.hinweis = hinweis
        return zustand
    }

    /// Für das Bild der Konto-Seite: angemeldet, vor 2 Minuten abgeglichen.
    /// Für „Claude verbinden“ geben `claude`, `claudeFehler` und `vorgemerkt` die Liste vor (nil = „wird geladen“).
    static func fuerKontoBild(
        ohneNetz: Bool = false, claude: [ClaudeVerbindung]? = nil, claudeFehler: String? = nil, vorgemerkt: Set<String> = [],
        trennenFehler: String? = nil
    ) -> AnmeldeZustand {
        let zustand = AnmeldeZustand(umgebung: .bild)
        zustand.phase = .app
        zustand.kontoEmail = "nathan@beispiel.test"
        zustand.serverAdresse = ServerAdresse.vorgabe
        zustand.letzterAbgleich = Date(timeIntervalSinceNow: -120)
        zustand.ohneNetz = ohneNetz
        zustand.claudeVerbindungen = claude
        zustand.claudeFehler = claudeFehler
        zustand.trennenVorgemerkt = vorgemerkt
        zustand.trennenFehler = trennenFehler
        return zustand
    }

    // MARK: Start

    /// Beim Öffnen der App: Ist ein Konto da (Adresse und Sitzung), zeigt die App sofort die gespeicherten Daten, auch ohne Netz,
    /// und gleicht im Hintergrund ab. Sonst beginnt die Anmeldung beim ersten Schritt, der noch fehlt.
    func starten() async {
        guard phase == .start else { return }
        email = umgebung.email() ?? ""
        // Auftrag E01: Ohne eigene Einstellung gilt die fest vorgegebene Adresse; die Anmeldung fragt nicht danach.
        guard let adresse = umgebung.adresse() ?? ServerAdresse.vorgabe else {
            zeigeAnmelden(schritt: .server)
            return
        }
        serverText = ServerAdresseText.anzeige(adresse)
        do {
            try await dienstEinrichtenAbseits(adresse)
        } catch {
            zeigeAnmelden(schritt: .server, fehler: AnmeldeFehler(AnmeldeSaetze.allgemein))
            return
        }
        if let dienst, await dienst.istAngemeldet() {
            kontoEmail = email.isEmpty ? nil : email
            await geheInDieApp()
        } else {
            zeigeAnmelden(schritt: .email)
        }
    }

    // MARK: Eingaben

    func serverEingeben(_ neu: String) {
        serverText = neu
        loescheFehler()
    }

    func emailEingeben(_ neu: String) {
        email = neu
        loescheFehler()
    }

    /// Nur Ziffern, höchstens sechs.
    func codeEingeben(_ neu: String) {
        code = String(neu.filter { $0.isASCII && $0.isWholeNumber }.prefix(6))
        loescheFehler()
    }

    // MARK: Schritte

    /// Schritt Server: die Adresse merken. Die App ergänzt `https://`. Es geht kein Netz-Aufruf hinaus.
    func serverWeiter() {
        guard !beschaeftigt else { return }
        guard let adresse = ServerAdresseText.normalisieren(serverText) else {
            zeige(AnmeldeFehler(AnmeldeSaetze.serverUngueltig))
            return
        }
        do {
            try dienstEinrichten(adresse)
        } catch {
            zeige(AnmeldeFehler(AnmeldeSaetze.allgemein))
            return
        }
        umgebung.adresseMerken(adresse)
        serverText = ServerAdresseText.anzeige(adresse)
        fehler = nil
        hinweis = nil
        schritt = .email
    }

    /// Schritt E-Mail: der Server schickt einen Code. `neu`: aus dem Schritt Code noch einmal senden (man bleibt dort).
    func codeSenden(neu: Bool = false) async {
        guard !beschaeftigt, let dienst else { return }
        let mail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard mail.contains("@"), !mail.contains(" ") else {
            zeige(AnmeldeFehler(AnmeldeSaetze.emailUngueltig))
            return
        }
        beschaeftigt = true
        defer { beschaeftigt = false }
        do {
            try await dienst.codeAnfordern(email: mail)
            email = mail
            fehler = nil
            hinweis = neu ? "Neuer Code gesendet an \(mail)." : "Code gesendet an \(mail)."
            code = ""
            schritt = .code
        } catch {
            zeige(AnmeldeSaetze.fehler(error, schritt: neu ? .code : .email, hatNetz: umgebung.hatNetz()))
        }
    }

    /// Schritt Code: anmelden. Danach zeigt die App die Daten.
    func anmelden() async {
        guard !beschaeftigt, let dienst else { return }
        guard code.count == 6 else {
            zeige(AnmeldeFehler(AnmeldeSaetze.codeUnvollstaendig))
            return
        }
        beschaeftigt = true
        defer { beschaeftigt = false }
        do {
            try await dienst.anmelden(email: email, code: code)
        } catch {
            zeige(AnmeldeSaetze.fehler(error, schritt: .code, hatNetz: umgebung.hatNetz()))
            return
        }
        umgebung.emailMerken(email)
        kontoEmail = email
        code = ""
        fehler = nil
        hinweis = nil
        Haptik.gib(.erfolg)
        await geheInDieApp()
    }

    /// „Andere E-Mail“ (Schritt Code) und „Server ändern“: ein Schritt zurück, die Eingaben bleiben.
    func zurueck(zu neu: AnmeldeSchritt) {
        guard !beschaeftigt else { return }
        fehler = nil
        hinweis = nil
        code = ""
        schritt = neu
    }

    // MARK: Abgleich

    /// Die App kommt nach vorn: gleich abgleichen und den Takt wieder starten.
    func vordergrund() {
        guard phase == .app else { return }
        takt?.vordergrund()
    }

    /// Die App geht in den Hintergrund: der Takt hält an.
    func hintergrund() {
        takt?.hintergrund()
    }

    /// Gespeicherte Daten sofort, dann der Abgleich im Hintergrund.
    private func geheInDieApp() async {
        guard let dienst else { return }
        let neuerTakt = AbgleichTakt(dienst: dienst)
        neuerTakt.nachAbgleich = { [weak self] ende in
            await self?.abgleichFertig(ende)
        }
        takt = neuerTakt
        await datenUebernehmen()
        phase = .app
        neuerTakt.start()
        // Ob Claude verbunden ist, weiß die Seite „Plan erstellen“ aus dieser Liste; sie wird im Hintergrund geholt.
        Task { [weak self] in await self?.claudeVerbindungenLaden() }
    }

    /// Nach jedem Abgleich: neue Daten zeigen, Zeit und „kein Netz“ merken; bei 401 zurück zur Anmeldung.
    private func abgleichFertig(_ ende: Sendeende) async {
        guard phase == .app else { return }
        switch ende {
        case .fertig:
            ohneNetz = false
            letzterAbgleich = Date()
            await datenUebernehmen()
        case .keinNetz:
            ohneNetz = true
            await datenUebernehmen()
        case .abgemeldet:
            vomServerAbgemeldet()
        case .laeuftSchon:
            break
        }
    }

    /// Auftrag WG: Die Daten und ihr Bestand werden abseits des Haupt-Fadens gerechnet (der Bestand spielt die Ereignisse jedes
    /// Drehs durch); auf dem Haupt-Faden wird nur noch übernommen.
    private func datenUebernehmen() async {
        guard let dienst else { return }
        uebernahmeBegonnen &+= 1
        let nummer = uebernahmeBegonnen
        let dokumente = await dienst.dokumente
        let abgelehnt = await dienst.nichtUebernommen
        let drehs = await dienst.drehsMitEreignissen()
        let auftraege = await dienst.auftraege
        wartend = await dienst.wartend.count
        let nutzer = Nutzer(email: kontoEmail ?? "")
        let neu = await Task.detached(priority: .userInitiated) {
            let daten = AppDaten.aus(
                dokumente: dokumente, nutzer: nutzer, abgelehnt: abgelehnt, auftraege: auftraege, drehs: drehs)
            return GerechneteDaten(daten: daten, bestand: daten.bestand)
        }.value
        guard nummer > uebernahmeGezeigt else { return }
        uebernahmeGezeigt = nummer
        app?.uebernehmen(neu.daten, bestand: neu.bestand)
    }

    // MARK: Schritte (Auftrag VA2)

    /// Führt einen Schritt des Kerns aus (Kanal, Format, Video anlegen): sofort auf dem Gerät gespeichert und gezeigt, auch ohne Netz
    /// (er wartet dann in der Schlange). Danach geht das Senden im Hintergrund los; lehnt der Server den Schritt ab, steht sein Satz
    /// über `AppDaten.abgelehnt` auf der Seite. Prüft der Kern den Schritt als ungültig, kommen seine Sätze zurück und nichts wird gespeichert.
    func ausfuehren(_ schritt: Schritt) async -> SchrittAusgang {
        guard let dienst else { return .fehler }
        let vormerkung: Vormerkung
        do {
            vormerkung = try await dienst.ausfuehren(schritt)
        } catch {
            return .fehler
        }
        switch vormerkung {
        case .ungueltig(let maengel):
            return .saetze(maengel.map(\.text))
        case .gehtNichtMehr:
            return .fehler
        case .angewendet, .schonBekannt:
            await datenUebernehmen()
            sendeImHintergrund()
            return .vorgemerkt
        }
    }

    /// „Gelesen“ unter dem Satz zu einem abgelehnten Schritt.
    func abgelehntGelesen() async {
        guard let dienst else { return }
        try? await dienst.nichtUebernommenGelesen()
        await datenUebernehmen()
    }

    /// Auftrag DA14: Take-Tipps (Ereignisse eines Drehs) sofort auf dem Gerät speichern und zeigen; gesendet wird im Hintergrund.
    /// - Returns: false, wenn es keinen Dienst gibt oder das Speichern scheiterte (dann ist nichts geändert).
    func ereignisseSpeichern(_ ereignisse: [Ereignis], dreh: Kennung) async -> Bool {
        guard let dienst else { return false }
        do {
            try await dienst.ereignisseAnhaengen(ereignisse, dreh: dreh)
        } catch {
            return false
        }
        await datenUebernehmen()
        sendeImHintergrund()
        return true
    }

    /// Sendet, was wartet; das Ende wird wie nach jedem Abgleich behandelt (Daten übernehmen, „kein Netz“ merken).
    private func sendeImHintergrund() {
        guard phase == .app, let dienst else { return }
        Task { [weak self] in
            let ende = await dienst.abgleichen()
            await self?.abgleichFertig(ende)
        }
    }

    // MARK: Planen lassen und Claude verbinden (Auftrag E01)

    /// Ob eine KI verbunden ist, aus der Liste der verbundenen Clients (`KIVerbindung`). Noch nicht geholt = unbekannt.
    var kiVerbindung: KIVerbindung {
        KIVerbindung.aus(claudeVerbindungen: claudeVerbindungen)
    }

    /// Holt die Liste der verbundenen Claude-Clients. Ging es schief, bleibt eine frühere Liste stehen; ohne frühere Liste steht der Satz.
    func claudeVerbindungenLaden() async {
        guard let dienst else { return }
        do {
            claudeVerbindungen = try await dienst.claudeVerbindungenHolen()
            claudeFehler = nil
        } catch {
            if claudeVerbindungen == nil {
                claudeFehler = ClaudeVerbinden.fehlerSatz(Self.netzFehler(error))
            }
            abmeldenBeiAblauf(error)
        }
    }

    /// „Trennen“: Die Zeile zeigt „Rückgängig“; erst nach `ClaudeVerbinden.rueckgaengigSekunden` geht das Trennen zum Server.
    func trennen(_ id: String) {
        guard !trennenVorgemerkt.contains(id) else { return }
        trennenFehler = nil
        trennenVorgemerkt.insert(id)
        trennenAufgaben[id] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(ClaudeVerbinden.rueckgaengigSekunden) * 1_000_000_000)
            guard !Task.isCancelled else { return }
            await self?.trennenSenden(id)
        }
    }

    /// „Rückgängig“ innerhalb der Frist: Nichts geht zum Server.
    func trennenZurueck(_ id: String) {
        trennenAufgaben[id]?.cancel()
        trennenAufgaben[id] = nil
        trennenVorgemerkt.remove(id)
    }

    private func trennenSenden(_ id: String) async {
        trennenAufgaben[id] = nil
        guard let dienst else {
            trennenVorgemerkt.remove(id)
            return
        }
        do {
            try await dienst.claudeVerbindungTrennen(id: id)
            claudeVerbindungen?.removeAll { $0.id == id }
        } catch {
            trennenFehler = ClaudeVerbinden.fehlerSatz(Self.netzFehler(error))
            abmeldenBeiAblauf(error)
        }
        trennenVorgemerkt.remove(id)
    }

    /// „Planen lassen“: hält die Sprech-Art am Video fest und legt den Auftrag an Claude an. Der Stand („Claude plant…“, später
    /// „Plan ist da“) folgt aus den Aufträgen des Abgleichs. Geht es nicht, steht der Fehler bei diesem Video (`planFehler`).
    func planenLassen(videoId: Kennung, modus: DrehTextModus, thema: String? = nil) async {
        guard let dienst else { return }
        planFehler[videoId] = nil
        if let video = app?.daten.videos.first(where: { $0.id == videoId }),
           let schritt = PlanErstellen.modusSchritt(video: video, modus: modus) {
            _ = await ausfuehren(schritt)
        }
        do {
            let auftrag = PlanErstellen.auftrag(
                videoId: videoId, modus: modus, thema: thema, jetzt: app?.jetzt ?? Zeitpunkt(Date()))
            _ = try await dienst.auftragAnlegen(video: videoId, art: auftrag.art, angaben: auftrag.angaben)
            await datenUebernehmen()
            // Der Abgleich fragt nun alle 30 s nach, bis Claude fertig ist.
            takt?.vordergrund()
        } catch {
            planFehler[videoId] = PlanFehler(Self.netzFehler(error))
            abmeldenBeiAblauf(error)
        }
    }

    /// „Abbrechen“ beim wartenden Plan-Auftrag (G2, A11): der Auftrag wird von Hand erledigt, danach fragt die Seite wieder nach dem Thema.
    func planAbbrechen(videoId: Kennung, auftragId: Kennung) async {
        guard let dienst else { return }
        planFehler[videoId] = nil
        do {
            _ = try await dienst.vonHandPlanen(auftragId)
            await datenUebernehmen()
        } catch {
            planFehler[videoId] = PlanFehler(Self.netzFehler(error))
            abmeldenBeiAblauf(error)
        }
    }

    /// Auftrag PE: Claudes Vorschlag annehmen. Er ersetzt die Kapitel des Plans als ein Schritt (gespeichert, auch ohne Netz) und geht
    /// danach im Hintergrund zum Server; danach ist der Plan normal bearbeitbar.
    func vorschlagAnnehmen(videoId: Kennung, auftragId: Kennung) async {
        guard let dienst else { return }
        planFehler[videoId] = nil
        do {
            let vormerkung = try await dienst.vorschlagUebernehmen(auftragId)
            await datenUebernehmen()
            if case .angewendet(_)? = vormerkung { sendeImHintergrund() }
        } catch {
            planFehler[videoId] = PlanFehler(Self.netzFehler(error))
            abmeldenBeiAblauf(error)
        }
    }

    /// Auftrag PE: Claudes Vorschlag verwerfen (braucht Netz); der Plan bleibt, wie er ist.
    func vorschlagVerwerfen(videoId: Kennung, auftragId: Kennung) async {
        guard let dienst else { return }
        planFehler[videoId] = nil
        do {
            _ = try await dienst.vorschlagVerwerfen(auftragId)
            await datenUebernehmen()
        } catch {
            planFehler[videoId] = PlanFehler(Self.netzFehler(error))
            abmeldenBeiAblauf(error)
        }
    }

    private static func netzFehler(_ fehler: any Error) -> NetzFehler {
        (fehler as? NetzFehler) ?? NetzFehler.keinNetz("unbekannt")
    }

    /// Auftrag PE: Sagt der Server bei einer Anfrage außerhalb des Abgleichs (Planen, Claude) 401, ist die Sitzung abgelaufen und das
    /// Token schon vergessen. Statt mit Daten weiterzulaufen, die nichts mehr senden, zeigt die App sofort die Anmeldung mit dem Satz
    /// „Du bist abgemeldet. Melde dich neu an.“ (wie nach einem 401 im Abgleich).
    private func abmeldenBeiAblauf(_ fehler: any Error) {
        guard phase == .app, case .abgemeldet? = fehler as? NetzFehler else { return }
        vomServerAbgemeldet()
    }

    /// Alles, was zu Claude gehört, vergessen (beim Abmelden).
    private func claudeVergessen() {
        for aufgabe in trennenAufgaben.values { aufgabe.cancel() }
        trennenAufgaben = [:]
        trennenVorgemerkt = []
        trennenFehler = nil
        claudeVerbindungen = nil
        claudeFehler = nil
        planFehler = [:]
    }

    // MARK: Konto

    /// „Server ändern“ im Konto: erst die Nachfrage. Die Sitzung gilt nur beim alten Server; danach meldet man sich beim neuen an.
    func serverAendernVorbereiten() async {
        if let dienst {
            wartend = await dienst.wartend.count
        } else {
            wartend = 0
        }
        serverAendernNachfrage = true
    }

    /// Meldet ab und zeigt den Schritt Server (die Adresse steht im Feld; „Vorgabe“ setzt die vorgegebene Adresse ein).
    func serverAendern() async {
        serverAendernNachfrage = false
        await abmelden()
        zurueck(zu: .server)
    }

    /// Im Schritt Server: die fest vorgegebene Adresse einsetzen.
    func serverVorgabeEinsetzen() {
        if let vorgabe = ServerAdresse.vorgabe {
            serverEingeben(ServerAdresseText.anzeige(vorgabe))
        }
    }

    /// „Abmelden“ auf der Konto-Seite: erst die Nachfrage (mit der Zahl der wartenden Änderungen).
    func abmeldenVorbereiten() async {
        if let dienst {
            wartend = await dienst.wartend.count
        } else {
            wartend = 0
        }
        abmeldenNachfrage = true
    }

    /// Abmelden: Sitzung weg, die Seiten zeigen keine Daten mehr, die Anmeldung beginnt bei der E-Mail. Die Adresse bleibt.
    func abmelden() async {
        abmeldenNachfrage = false
        phase = .anmelden
        takt?.hintergrund()
        takt = nil
        // Das Token wird in jedem Fall vergessen, auch wenn der Server nicht antwortet.
        try? await dienst?.abmelden()
        app?.uebernehmen(.leer)
        claudeVergessen()
        letzterAbgleich = nil
        ohneNetz = false
        kontoEmail = nil
        zeigeAnmelden(schritt: .email)
    }

    /// Der Server hat die Sitzung beendet (401): zurück zur Anmeldung, mit Satz.
    private func vomServerAbgemeldet() {
        takt?.hintergrund()
        takt = nil
        app?.uebernehmen(.leer)
        claudeVergessen()
        letzterAbgleich = nil
        ohneNetz = false
        kontoEmail = nil
        zeigeAnmelden(schritt: .email, fehler: AnmeldeFehler(AnmeldeSaetze.abgemeldet))
    }

    /// „Zuletzt abgeglichen“ für die Konto-Seite.
    func zuletztText(jetzt: Date) -> String {
        AnmeldeSaetze.zuletzt(letzter: letzterAbgleich, ohneNetz: ohneNetz, jetzt: jetzt)
    }

    /// Die Adresse des Servers, wie sie auf der Konto-Seite steht.
    var serverAnzeige: String {
        serverAdresse.map(ServerAdresseText.anzeige) ?? serverText
    }

    // MARK: intern

    private func dienstEinrichten(_ adresse: URL) throws {
        dienst = try umgebung.dienstBauen(adresse)
        serverAdresse = adresse
    }

    /// Auftrag WG: wie `dienstEinrichten`, aber gebaut abseits des Haupt-Fadens, wo die Umgebung das kann.
    private func dienstEinrichtenAbseits(_ adresse: URL) async throws {
        guard let abseits = umgebung.dienstAbseits else {
            try dienstEinrichten(adresse)
            return
        }
        dienst = try await Task.detached(priority: .userInitiated) { try abseits(adresse) }.value
        serverAdresse = adresse
    }

    private func zeigeAnmelden(schritt neu: AnmeldeSchritt, fehler neuer: AnmeldeFehler? = nil) {
        phase = .anmelden
        schritt = neu
        code = ""
        hinweis = nil
        if let neuer {
            zeige(neuer)
        } else {
            fehler = nil
        }
    }

    /// Ein Fehl-Satz: er steht unter der Karte, die Eingabe bleibt, und es gibt die Haptik „Fehler“.
    private func zeige(_ neuer: AnmeldeFehler) {
        fehler = neuer
        hinweis = nil
        Haptik.gib(.fehler)
    }

    private func loescheFehler() {
        if fehler != nil { fehler = nil }
    }
}

/// Auftrag WG: Daten mit ihrem Bestand, abseits des Haupt-Fadens gerechnet.
private struct GerechneteDaten: Sendable {
    let daten: AppDaten
    let bestand: Bestand
}
