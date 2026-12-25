import Foundation

// Auftrag 11: die Warteschlange der eigenen Schritte, ohne Netz und ohne Dateien (reine Regeln).
// Ablauf: Schritt vormerken (sofort auf dem Gerät sichtbar) → in Reihenfolge senden, je Schritt ein PUT mit `basis`.
// 200: neue Basis. 409: den Stand des Servers als Basis übernehmen, alle wartenden Schritte dieses Dokuments darauf
// noch einmal anwenden (was nicht mehr geht: verwerfen und melden), dann erneut senden.

/// Ein Schritt, der nicht übernommen wurde, mit Grund. Die Oberfläche zeigt diese Liste („nicht übernommen“).
public struct NichtUebernommen: Codable, Hashable, Sendable {
    public enum Grund: Codable, Hashable, Sendable {
        /// Passt nicht mehr zum neuen Stand (z. B. der Teil existiert nicht mehr).
        case gehtNichtMehr(GehtNichtMehr)
        /// Der Server hat den Schritt abgelehnt (400 Format, 404 Video fehlt, 413 zu groß); erneutes Senden hilft nicht.
        case abgelehnt(status: Int, text: String)
        /// Der Server antwortet bei genau diesem Schritt mehrmals mit einem Fehler (5xx), obwohl er sonst antwortet (FKA, H2).
        case serverFehler(status: Int, text: String)
        /// E09: Jemand anderes (zum Beispiel Claude) hat dasselbe Feld inzwischen anders geändert; der Stand des Servers gilt.
        /// `was` ist das Wort für das Feld („Der Takt“), `name` der Name des Kanals, Formats oder Videos.
        case inzwischenGeaendert(was: String, name: String)
    }

    public var schritt: Schritt
    public var grund: Grund
    public var am: Zeitpunkt

    public init(schritt: Schritt, grund: Grund, am: Zeitpunkt) {
        self.schritt = schritt
        self.grund = grund
        self.am = am
    }

    /// RG3: eine Zeile fürs Technik-Protokoll der App (lehnt die App still etwas ab, muss es dort stehen): Adresse und Art des Grunds,
    /// nie Namen oder Texte des Nutzers. „video:<kennung> · abgelehnt 400“.
    public var protokollZeile: String {
        let art: String
        switch grund {
        case .gehtNichtMehr(let warum): art = "geht nicht mehr (\(warum))"
        case .abgelehnt(let status, _): art = "abgelehnt \(status)"
        case .serverFehler(let status, _): art = "Server-Fehler \(status)"
        case .inzwischenGeaendert: art = "inzwischen geändert"
        }
        return "\(schritt.adresse) · " + art
    }
}

/// Alles, was neben den Dokumenten gespeichert wird: wartende Schritte, erledigte Kennungen, die Liste
/// „nicht übernommen“, der Stand-Zähler `bis` und wie viele Ereignisse je Dreh schon gesendet sind.
public struct Schlange: Codable, Hashable, Sendable {
    public var schritte: [Schritt]
    /// Kennungen der zuletzt bestätigten Schritte (höchstens `Schlange.erledigtGrenze`).
    public var erledigt: [Kennung]
    public var nichtUebernommen: [NichtUebernommen]
    /// Höchste Änderungs-Nummer aus `GET /stand` (beim nächsten Mal `seit=bis`).
    public var bis: Int
    /// Je Dreh (Kennung als Text): so viele Ereignisse aus der Ereignis-Datei hat der Server bestätigt.
    public var ereignisseGesendet: [String: Int]
    /// Je Dreh (Kennung als Text): Ereignisse, die der Server abgelehnt hat (400/413). Sie bleiben in der Datei auf dem Gerät,
    /// werden aber nicht immer wieder gesendet; die Zahl wird gemeldet (nie still).
    public var ereignisseAbgelehnt: [String: Int]
    /// Entscheidungen über Vorschläge, die noch an den Server müssen (Kennung des Claude-Auftrags als Text).
    public var offeneEntscheidungen: [String: VorschlagEntscheidung]
    /// Je Dreh (Kennung als Text): Zeilen der Ereignis-Datei, die nicht gelesen werden konnten (kaputt oder abgeschnitten).
    public var ereignisseKaputt: [String: Int]
    /// Je Schritt (Kennung als Text): wie oft der Server bei diesem Schritt hintereinander mit 5xx geantwortet hat.
    public var serverFehler: [String: Int]

    public static let erledigtGrenze = 1000

    public init(schritte: [Schritt] = [], erledigt: [Kennung] = [], nichtUebernommen: [NichtUebernommen] = [],
                bis: Int = 0, ereignisseGesendet: [String: Int] = [:], ereignisseAbgelehnt: [String: Int] = [:],
                offeneEntscheidungen: [String: VorschlagEntscheidung] = [:], ereignisseKaputt: [String: Int] = [:],
                serverFehler: [String: Int] = [:]) {
        self.schritte = schritte
        self.erledigt = erledigt
        self.nichtUebernommen = nichtUebernommen
        self.bis = bis
        self.ereignisseGesendet = ereignisseGesendet
        self.ereignisseAbgelehnt = ereignisseAbgelehnt
        self.offeneEntscheidungen = offeneEntscheidungen
        self.ereignisseKaputt = ereignisseKaputt
        self.serverFehler = serverFehler
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(schritte: try c.decodeIfPresent([Schritt].self, forKey: .schritte) ?? [],
                  erledigt: try c.decodeIfPresent([Kennung].self, forKey: .erledigt) ?? [],
                  nichtUebernommen: try c.decodeIfPresent([NichtUebernommen].self, forKey: .nichtUebernommen) ?? [],
                  bis: try c.decodeIfPresent(Int.self, forKey: .bis) ?? 0,
                  ereignisseGesendet: try c.decodeIfPresent([String: Int].self, forKey: .ereignisseGesendet) ?? [:],
                  ereignisseAbgelehnt: try c.decodeIfPresent([String: Int].self, forKey: .ereignisseAbgelehnt) ?? [:],
                  offeneEntscheidungen: try c.decodeIfPresent([String: VorschlagEntscheidung].self, forKey: .offeneEntscheidungen) ?? [:],
                  ereignisseKaputt: try c.decodeIfPresent([String: Int].self, forKey: .ereignisseKaputt) ?? [:],
                  serverFehler: try c.decodeIfPresent([String: Int].self, forKey: .serverFehler) ?? [:])
    }

    enum CodingKeys: String, CodingKey {
        case schritte
        case erledigt
        case nichtUebernommen = "nicht_uebernommen"
        case bis
        case ereignisseGesendet = "ereignisse_gesendet"
        case ereignisseAbgelehnt = "ereignisse_abgelehnt"
        case offeneEntscheidungen = "offene_entscheidungen"
        case ereignisseKaputt = "ereignisse_kaputt"
        case serverFehler = "server_fehler"
    }
}

/// Eine Sendung: ein Schritt, angewendet auf die Basis, bereit für `PUT <weg> { basis, dokument }`.
public struct Sendung: Hashable, Sendable {
    public var schritt: Schritt
    public var basisVersion: Int
    /// Das Dokument nach dem Schritt, mit `version = basis + 1` (so speichert es auch der Server).
    public var dokument: Dokument

    public var adresse: DokumentAdresse { schritt.adresse }
}

/// Ergebnis von `vormerken`.
public enum Vormerkung: Hashable, Sendable {
    /// Angewendet und in der Schlange; das Dokument, wie das Gerät es jetzt zeigt.
    case angewendet(Dokument)
    /// Diese Schritt-Kennung ist schon in der Schlange oder erledigt: nichts geändert.
    case schonBekannt
    /// Passt nicht zum Stand auf dem Gerät; nicht vorgemerkt.
    case gehtNichtMehr(GehtNichtMehr)
    /// Das Dokument danach nähme das Daten-Format nicht an (z. B. Titel leer); nicht vorgemerkt (FKA, M5).
    /// Die Mängel sagen in Alltagssprache, was fehlt.
    case ungueltig([Mangel])
}

/// Der Abgleich-Stand eines Geräts: bestätigte Dokumente (Basis) und die Schlange. Reiner Wert, keine Ein- oder Ausgabe.
/// Jede ändernde Funktion liefert die Adressen, deren Basis sich geändert hat (zum Speichern).
public struct Abgleichstand: Hashable, Sendable {
    public private(set) var basis: [DokumentAdresse: Basis]
    public var schlange: Schlange

    public init(basis: [Basis] = [], schlange: Schlange = Schlange()) {
        var liste: [DokumentAdresse: Basis] = [:]
        for b in basis { liste[b.adresse] = b }
        self.basis = liste
        self.schlange = schlange
    }

    // MARK: Lesen

    /// Das Dokument, wie das Gerät es zeigt: Basis plus alle wartenden Schritte.
    public func ansicht(_ adresse: DokumentAdresse) -> Dokument? {
        var dokument = basis[adresse]?.dokument
        for s in schlange.schritte where s.adresse == adresse {
            if let neu = s.anwenden(auf: dokument).dokument { dokument = neu }
        }
        return dokument
    }

    /// Alle Dokumente, wie das Gerät sie zeigt (nach Adresse sortiert).
    public var ansichten: [Dokument] {
        var adressen = Set(basis.keys)
        for s in schlange.schritte { adressen.insert(s.adresse) }
        return adressen.sorted().compactMap { ansicht($0) }
    }

    /// Wartende Schritte.
    public var wartend: [Schritt] { schlange.schritte }

    // MARK: Ändern

    /// Wendet einen neuen Schritt auf dem Gerät an und hängt ihn an die Schlange.
    public mutating func vormerken(_ schritt: Schritt) -> Vormerkung {
        if schlange.schritte.contains(where: { $0.id == schritt.id }) || schlange.erledigt.contains(schritt.id) {
            return .schonBekannt
        }
        switch schritt.anwenden(auf: ansicht(schritt.adresse)) {
        case .gehtNichtMehr(let grund):
            return .gehtNichtMehr(grund)
        case .neu(let dokument):
            // Nur neue Mängel halten den Schritt auf: ein Dokument, das schon einen hat, bleibt änderbar (z. B. reparierbar).
            let version = (basis[schritt.adresse]?.version ?? 0) + 1
            let vorher = Set((ansicht(schritt.adresse)?.mitVersion(version).maengel ?? []).map(\.pfad))
            let neu = dokument.mitVersion(version).maengel.filter { !vorher.contains($0.pfad) }
            guard neu.isEmpty else { return .ungueltig(neu) }
            schlange.schritte.append(schritt)
            return .angewendet(dokument)
        }
    }

    /// Der nächste Schritt zum Senden. Ein Schritt, der auf die Basis nicht mehr passt, wird hier verworfen und gemeldet.
    public mutating func naechsteSendung(jetzt: Zeitpunkt) -> Sendung? {
        while let schritt = schlange.schritte.first {
            let alt = basis[schritt.adresse]
            switch schritt.anwenden(auf: alt?.dokument) {
            case .gehtNichtMehr(let grund):
                schlange.schritte.removeFirst()
                melden(schritt, .gehtNichtMehr(grund), jetzt)
            case .neu(let dokument):
                let version = alt?.version ?? 0
                return Sendung(schritt: schritt, basisVersion: version, dokument: dokument.mitVersion(version + 1))
            }
        }
        return nil
    }

    /// Der Server hat die Sendung gespeichert (200 mit neuer Version).
    @discardableResult
    public mutating func gespeichert(_ sendung: Sendung, version: Int, jetzt: Zeitpunkt) -> [DokumentAdresse] {
        // Während die Antwort unterwegs war, kann `holen` schon eine neuere Version gebracht haben (die unsere Änderung enthält):
        // dann bleibt die neuere Basis, die übrigen Schritte werden darauf neu angewendet.
        let neuereSchonDa = (basis[sendung.adresse]?.version ?? 0) >= version
        if !neuereSchonDa {
            basis[sendung.adresse] = Basis(version: version, dokument: sendung.dokument.mitVersion(version))
        }
        entfernen(sendung.schritt)
        schlange.erledigt.append(sendung.schritt.id)
        if schlange.erledigt.count > Schlange.erledigtGrenze {
            schlange.erledigt.removeFirst(schlange.erledigt.count - Schlange.erledigtGrenze)
        }
        if neuereSchonDa { neuAnwenden(sendung.adresse, vorher: nil, jetzt: jetzt) }
        return [sendung.adresse]
    }

    /// 409, aber der Server hat genau diese Sendung schon gespeichert (die Antwort darauf ging verloren):
    /// Version = Basis + 1 und das Dokument ist gleich dem gesendeten.
    public func warSchonGespeichert(_ sendung: Sendung, version: Int, dokument: Dokument?) -> Bool {
        guard let dokument, version == sendung.basisVersion + 1 else { return false }
        return dokument.mitVersion(version) == sendung.dokument
    }

    /// Der Server meldet „gleichzeitig geändert“ (409) mit seinem Stand (`dokument` nil = gibt es dort nicht).
    /// Ist sein Stand genau das, was wir gesendet haben (die Antwort auf ein früheres Senden ging verloren), gilt die Sendung
    /// als gespeichert. Sonst wird sein Stand die neue Basis und die wartenden Schritte werden darauf neu angewendet.
    @discardableResult
    public mutating func konflikt(_ sendung: Sendung, version: Int, dokument: Dokument?, jetzt: Zeitpunkt) -> [DokumentAdresse] {
        if warSchonGespeichert(sendung, version: version, dokument: dokument) {
            return gespeichert(sendung, version: version, jetzt: jetzt)
        }
        let bekannt = basis[sendung.adresse]?.version ?? 0
        let vorher = basis[sendung.adresse]?.dokument
        if let dokument, version > 0 {
            if version > bekannt { basis[sendung.adresse] = Basis(version: version, dokument: dokument.mitVersion(version)) }
        } else if bekannt <= sendung.basisVersion {
            basis[sendung.adresse] = nil
        }
        neuAnwenden(sendung.adresse, vorher: vorher, jetzt: jetzt)
        return [sendung.adresse]
    }

    /// Der Server lehnt die Sendung ab (400, 404, 413): erneutes Senden hilft nicht. Verwerfen und melden.
    public mutating func abgelehnt(_ sendung: Sendung, status: Int, text: String, jetzt: Zeitpunkt) {
        entfernen(sendung.schritt)
        melden(sendung.schritt, .abgelehnt(status: status, text: text), jetzt)
    }

    /// Der Server antwortet bei dieser Sendung mehrmals hintereinander mit 5xx, sonst aber (FKA, H2):
    /// verwerfen und melden, damit der Rest der Schlange gesendet wird.
    public mutating func serverFehler(_ sendung: Sendung, status: Int, text: String, jetzt: Zeitpunkt) {
        entfernen(sendung.schritt)
        melden(sendung.schritt, .serverFehler(status: status, text: text), jetzt)
    }

    /// Neuer Stand vom Server (`GET /stand`): Jedes neuere Dokument wird Basis; wartende Schritte werden darauf neu angewendet.
    @discardableResult
    public mutating func uebernehmen(_ neu: [Basis], bis: Int, jetzt: Zeitpunkt) -> [DokumentAdresse] {
        var geaendert: [DokumentAdresse] = []
        var vorher: [DokumentAdresse: Dokument] = [:]
        for b in neu where (basis[b.adresse]?.version ?? 0) < b.version {
            vorher[b.adresse] = basis[b.adresse]?.dokument
            basis[b.adresse] = Basis(version: b.version, dokument: b.dokument.mitVersion(b.version))
            geaendert.append(b.adresse)
        }
        for adresse in geaendert { neuAnwenden(adresse, vorher: vorher[adresse], jetzt: jetzt) }
        schlange.bis = max(schlange.bis, bis)
        return geaendert
    }

    /// Die Liste „nicht übernommen“ wurde angezeigt: leeren.
    public mutating func nichtUebernommenGelesen() {
        schlange.nichtUebernommen.removeAll()
    }

    // MARK: intern

    /// Wendet die wartenden Schritte eines Dokuments der Reihe nach auf die Basis an; was nicht mehr geht, fliegt raus.
    /// `vorher` ist der Stand der Basis davor (nil = unbekannt): Hat jemand anderes dasselbe Feld inzwischen anders geändert (E09),
    /// fliegt der Schritt raus und wird als „inzwischen geändert“ gemeldet.
    private mutating func neuAnwenden(_ adresse: DokumentAdresse, vorher: Dokument?, jetzt: Zeitpunkt) {
        let neu = basis[adresse]?.dokument
        var dokument = neu
        var behalten: [Schritt] = []
        for s in schlange.schritte {
            guard s.adresse == adresse else { behalten.append(s); continue }
            if let grund = s.inzwischenGeaendert(alt: vorher, neu: neu) {
                melden(s, grund, jetzt)
                continue
            }
            switch s.anwenden(auf: dokument) {
            case .neu(let d):
                dokument = d
                behalten.append(s)
            case .gehtNichtMehr(let grund):
                melden(s, .gehtNichtMehr(grund), jetzt)
            }
        }
        schlange.schritte = behalten
    }

    private mutating func entfernen(_ schritt: Schritt) {
        schlange.schritte.removeAll { $0.id == schritt.id }
        schlange.serverFehler[schritt.id.text] = nil
    }

    private mutating func melden(_ schritt: Schritt, _ grund: NichtUebernommen.Grund, _ jetzt: Zeitpunkt) {
        schlange.serverFehler[schritt.id.text] = nil
        schlange.nichtUebernommen.append(NichtUebernommen(schritt: schritt, grund: grund, am: jetzt))
    }
}
