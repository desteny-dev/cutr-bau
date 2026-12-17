import Foundation

// Die Leitung zwischen zwei Geräten (Auftrag VG2).
//
// Die Leitung findet das andere Gerät, koppelt (einmal, mit 6-stelligem Code), verbindet danach ohne Code,
// trägt Nachrichten (`Rahmen`) verschlüsselt und meldet Abriss und Wiederfinden.
// Sie trägt die Nachrichten, sie entscheidet nichts: Wer Regie ist, was ein Befehl bedeutet und wie die Uhr
// gemessen wird, steht in `RegieAblauf`, `KameraAblauf` und `UhrMessung`.
//
// Aufbau (zwei Schichten):
// - `Leitung` (dieses Protokoll) ist, was Dreh-Seiten und Abläufe sehen. Echte Fassung: `NetzLeitung` in der App.
//   Test-Fassung: `TestLeitung` (zwei Enden im Speicher, Abriss auf Befehl).
// - `LeitungsMotor` (Koppeln, Schlüssel, Verschlüsselung) steckt in beiden Fassungen. Er kennt nur Bytes je
//   Verbindungs-Nummer und kein Netz. Darum prüfen die Kern-Tests auf Linux dieselben Regeln, die auf dem iPhone laufen.
//
// Mehrere Strecken: Zwischen zwei Geräten kann es mehrere Verbindungen geben, je eine pro `Strecke`
// (`.befehle`: Nachrichten, Uhr, Ereignisse; `.bilder`: das Live-Bild, VK9). Der Schlüssel aus dem Koppeln gehört dem Gerät, nicht der
// Strecke; jede Strecke leitet daraus ihren eigenen Sitzungs-Schlüssel ab. Der zweite Weg nur für Bilder (VK9:
// `Leitung.bildSenden`, `Strecke.bilder`) ist also eine weitere Strecke mit eigener Verbindung und braucht kein neues Koppeln.
// Die Schnittstelle nimmt nirgends „genau eine Verbindung je Gerät“ an.

/// Welche Seite eines Paars dieses Gerät ist. Die Regie wird gefunden, die Kamera sucht.
public enum LeitungsRolle: String, Hashable, Sendable {
    case regie
    case kamera
}

/// Ein benannter Weg zwischen denselben zwei Geräten.
public struct Strecke: Hashable, Sendable, CustomStringConvertible {
    public let name: String

    public init(_ name: String) {
        self.name = name
    }

    /// Nachrichten, Uhr, Ereignisse: der Weg, den Regie und Kamera immer brauchen.
    public static let befehle = Strecke("befehle")

    /// Auftrag VK9: der zweite Weg, nur für Bilder (`standbild`). Er hat keine Reihenfolge und keine Wiederholung: Ein Bild, das
    /// nicht ankommt, ist weg. Wichtige Nachrichten gehen nie darüber (`Leitung.bildSenden`). Kommt ein Bild an, steht es als
    /// `.nachricht(…, .bilder, …)` im Strom der Meldungen.
    public static let bilder = Strecke("bilder")

    public var description: String { name }
}

/// Das andere Gerät, wie die Leitung es kennt.
public struct Gegenstelle: Hashable, Sendable {
    /// Beständige Kennung des Geräts (bleibt bei jedem Start gleich; das Gerät legt sie einmal an).
    public let id: Kennung
    /// Name zum Anzeigen, z. B. „iPhone 18 Pro Max“.
    public var name: String

    public init(id: Kennung, name: String) {
        self.id = id
        self.name = name
    }

    /// Zwei Gegenstellen sind gleich, wenn die Kennung gleich ist; der Name kann sich ändern.
    public static func == (links: Gegenstelle, rechts: Gegenstelle) -> Bool { links.id == rechts.id }

    public func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// Der 6-stellige Kopplungs-Code. Er steht nur auf dem Bildschirm der Regie; in Log-Zeilen erscheint er nie
/// (`description` und `debugDescription` zeigen Punkte).
public struct KoppelCode: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    /// Genau 6 Ziffern. Nur zum Anzeigen auf der Regie verwenden.
    public let ziffern: String
    /// Ab diesem Zeitpunkt (ms, Uhr der Leitung) gilt der Code nicht mehr.
    public let gueltigBisMs: Int

    public init(ziffern: String, gueltigBisMs: Int) {
        self.ziffern = ziffern
        self.gueltigBisMs = gueltigBisMs
    }

    public var description: String { "KoppelCode(••••••)" }
    public var debugDescription: String { description }

    /// Ist der Text ein Code: genau 6 Ziffern 0 bis 9.
    public static func istGueltig(_ text: String) -> Bool {
        let bytes = Array(text.utf8)
        guard bytes.count == 6 else { return false }
        for b in bytes where b < 48 || b > 57 { return false }
        return true
    }
}

/// Warum ein Koppeln oder Wiederfinden abgelehnt wurde.
public enum KoppelAblehnung: String, Hashable, Sendable {
    /// Nach 5 falschen Codes sperrt sich die Regie, bis ein neuer Code verlangt wird.
    case gesperrt
    /// Der Code ist älter als 2 Minuten (oder verbraucht).
    case abgelaufen
    /// Auf der Regie ist gar kein Code offen.
    case keinCode
    /// Der Code stimmt nicht.
    case falsch
    /// Die Regie kennt dieses Gerät nicht (mehr): neu koppeln.
    case unbekannt
    /// Gegenseite hält das Protokoll nicht ein (oder spricht eine andere Version).
    case protokoll
    /// Die Verbindung brach beim Koppeln ab.
    case abgebrochen
}

/// Was die Leitung meldet. Alle Meldungen laufen in einem Strom (`Leitung.meldungen`).
public enum LeitungsMeldung: Equatable, Sendable {
    /// Eine Regie ist in Reichweite (Kamera) bzw. eine Kamera sucht (nur Test-Leitung).
    case gefunden(Gegenstelle)
    /// Die Regie ist nicht mehr zu sehen.
    case verschwunden(Gegenstelle)
    /// Koppeln fertig: der Schlüssel liegt im Schlüsselbund.
    case gekoppelt(Gegenstelle)
    /// Koppeln oder Wiederfinden wurde abgelehnt oder ist gescheitert.
    case koppelnAbgelehnt(Gegenstelle?, KoppelAblehnung)
    /// Die Regie hat sich nach 5 falschen Codes gesperrt (nur auf der Regie).
    case regieGesperrt(zeitMs: Int)
    /// Die Strecke ist offen und verschlüsselt. `wiedergefunden` ist wahr, wenn kein Code nötig war.
    case verbunden(Gegenstelle, Strecke, wiedergefunden: Bool, zeitMs: Int)
    /// Eine Nachricht ist angekommen.
    case nachricht(Gegenstelle, Strecke, Nachricht)
    /// Die offene Strecke ist abgerissen.
    case abriss(Gegenstelle, Strecke, zeitMs: Int)
    /// Der Schlüssel dieses Geräts wurde gelöscht.
    case vergessen(Gegenstelle)
    /// Etwas Unerwartetes (ohne Code, Schlüssel oder Nachrichten-Inhalt im Text).
    case fehler(Gegenstelle?, String)
}

/// Fehler, die die Leitung beim Aufruf wirft (nicht die Ablehnungen der Gegenseite; die kommen als Meldung).
public enum LeitungsFehler: Error, Hashable, Sendable {
    /// Die Gegenstelle ist nicht (mehr) in Reichweite.
    case nichtGefunden
    /// Auf dieser Strecke steht keine offene Verbindung.
    case nichtVerbunden
    /// Dieses Gerät wurde nie gekoppelt (oder vergessen): erst koppeln.
    case keinSchluessel
    /// Der Code besteht nicht aus genau 6 Ziffern.
    case codeUngueltig
    /// Das geht nur auf der anderen Seite (z. B. `neuerCode` auf der Kamera).
    case falscheRolle
    /// Die Leitung ist nicht gestartet.
    case nichtBereit
    /// Gegenseite hält das Protokoll nicht ein.
    case protokoll
    /// Nachricht passt nicht in einen Rahmen.
    case zuGross
}

/// Die Leitung zwischen zwei Geräten. Siehe Kopf der Datei.
///
/// Regel für die Echt-Fassung: Eine Kamera-Leitung versucht nach einem Abriss selbst, die Regie wiederzufinden
/// (und meldet dann `.verbunden(wiedergefunden: true)`), solange sie nicht `trennen` oder `vergessen` aufgerufen hat.
public protocol Leitung: Sendable {
    /// Beständige Kennung dieses Geräts.
    var eigeneId: Kennung { get }
    /// Alle Meldungen, in der Reihenfolge ihres Eintreffens. Nur einmal abnehmen.
    var meldungen: AsyncStream<LeitungsMeldung> { get }

    /// Regie: sichtbar machen (andere Geräte können sie finden und sich verbinden).
    func anzeigen(name: String) async throws
    /// Kamera: Regien in Reichweite suchen; jede gefundene kommt als `.gefunden`.
    func suchen() async throws
    /// Alles anhalten: nicht mehr sichtbar, keine Suche, offene Strecken zu.
    func stoppen() async

    /// Regie: einen neuen Code ausgeben (hebt eine Sperre auf; ein alter Code gilt nicht mehr).
    func neuerCode() async throws -> KoppelCode
    /// Kamera: zum ersten Mal verbinden, mit dem Code von der Regie. Das Ergebnis kommt als Meldung
    /// (`.gekoppelt` und `.verbunden`, oder `.koppelnAbgelehnt`).
    func koppeln(mit gegenstelle: Gegenstelle, code: String, strecke: Strecke) async throws
    /// Kamera: ein bekanntes Gerät wiederfinden, ohne Code. Wirft `.keinSchluessel`, wenn nie gekoppelt.
    func verbinden(mit gegenstelle: Gegenstelle, strecke: Strecke) async throws
    /// Eine Nachricht auf einer offenen Strecke senden.
    func senden(_ nachricht: Nachricht, an gegenstelle: Gegenstelle, strecke: Strecke) async throws
    /// Auftrag VK9: ein Bild (`standbild`) auf dem zweiten Weg senden. `true` = der Weg hat das Bild genommen; `false` = der Weg ist
    /// noch mit dem vorigen Bild beschäftigt, es gibt ihn nicht oder die Gegenstelle ist nicht verbunden: Das Bild ist dann
    /// verloren (der Kern reiht es nicht ein, das nächste Bild kommt von selbst). Wirft nie. Wichtige Nachrichten laufen weiter
    /// über `senden(_:an:strecke:)` und warten nie hinter einem Bild.
    func bildSenden(_ nachricht: Nachricht, an gegenstelle: Gegenstelle) async -> Bool

    /// Eine Strecke schließen (ohne `.abriss`; die Kamera sucht danach nicht mehr von selbst).
    func trennen(_ gegenstelle: Gegenstelle, strecke: Strecke) async

    /// Alle Geräte, mit denen dieses Gerät gekoppelt ist.
    func gekoppelte() async -> [Gegenstelle]
    /// Den Schlüssel dieses Geräts löschen und alle seine Strecken schließen. Danach ist neu koppeln nötig.
    func vergessen(_ gegenstelle: Gegenstelle) async
}

extension Leitung {
    /// Vorgabe: kein eigener Bild-Weg, jedes Bild wird abgelehnt (die App übersetzt damit unverändert; es gibt dann kein Live-Bild).
    public func bildSenden(_ nachricht: Nachricht, an gegenstelle: Gegenstelle) async -> Bool { false }
}
