import Foundation
import DrehKern

/// Auftrag 11: die Adresse des Servers ist eine Einstellung (kein fester Wert im Code).
enum ServerAdresse {
    static let schluessel = "cutr.server_adresse"

    /// Die eingestellte Adresse; ohne Einstellung die fest vorgegebene (`ServerVorgabe.adresse`, Auftrag E01).
    static var wert: URL? {
        guard let text = UserDefaults.standard.string(forKey: schluessel), !text.isEmpty else { return vorgabe }
        return URL(string: text) ?? vorgabe
    }

    static var vorgabe: URL? { URL(string: ServerVorgabe.adresse) }

    static func setzen(_ adresse: URL?) {
        UserDefaults.standard.set(adresse?.absoluteString, forKey: schluessel)
    }
}

/// Startet den Abgleich zu den Anlässen aus dem Kern (`Nachfragen`): beim Start, wenn die App in den Vordergrund kommt,
/// und alle 30 s, solange ein Claude-Auftrag offen ist. Die Oberfläche ruft nur `start()`, `vordergrund()` und
/// `hintergrund()` (Einbau in die Seiten: Aufträge 15 und 19).
@MainActor
final class AbgleichTakt {
    let dienst: AbgleichDienst
    private var takt: Task<Void, Never>?
    private var zuletzt: Zeitpunkt?
    /// Wird nach jedem Abgleich gerufen (Auftrag VA1: die Seiten holen sich dann die neuen Dokumente).
    var nachAbgleich: (@MainActor (Sendeende) async -> Void)?

    init(dienst: AbgleichDienst) {
        self.dienst = dienst
    }

    /// Der Abgleich mit dem Speicher auf dem iPhone, dem Schlüsselbund und der eingestellten Adresse (nil ohne Adresse).
    static func einrichten() throws -> AbgleichTakt? {
        guard let adresse = ServerAdresse.wert else { return nil }
        let netz = ServerNetz(adresse: adresse, sitzung: Sitzung())
        return AbgleichTakt(dienst: try AbgleichDienst(speicher: try DateiSpeicher(), netz: netz))
    }

    func start() { anstossen(.start) }

    func vordergrund() { anstossen(.vordergrund) }

    func hintergrund() {
        takt?.cancel()
        takt = nil
    }

    private func anstossen(_ anlass: NachfrageAnlass) {
        Task { await abgleichen(anlass) }
        taktStarten()
    }

    /// Ein Abgleich, wenn der Anlass es verlangt (VA1: nicht mehr privat, damit Tests ihn abwarten können).
    func abgleichen(_ anlass: NachfrageAnlass) async {
        let jetzt = Zeitpunkt(Date())
        let auftraege = await dienst.auftraege.map(\.auftrag)
        guard Nachfragen.jetzt(anlass, auftraege: auftraege, zuletzt: zuletzt, jetzt: jetzt) else { return }
        zuletzt = jetzt
        let ende = await dienst.abgleichen()
        NSLog("%@", "CUTR_ABGLEICH \(anlass) \(ende)")
        await nachAbgleich?(ende)
    }

    /// Läuft, solange die App vorn ist; fragt nur nach, wenn ein Claude-Auftrag offen ist.
    private func taktStarten() {
        guard takt == nil else { return }
        takt = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(Nachfragen.taktOffenMs) * 1_000_000)
                guard let self, !Task.isCancelled else { return }
                await self.abgleichen(.takt)
            }
        }
    }
}
