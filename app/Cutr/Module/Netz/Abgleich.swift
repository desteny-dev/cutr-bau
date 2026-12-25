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
        await woerterVormerken()
        // Auftrag OP: alte Drehs ohne Plan umformen (jede Aufnahme ein Stück) und Stücke aus dem Gehörten benennen; ein Fehler hält nichts auf.
        _ = try? await dienst.losfilmPlaenePflegen()
        let vorher = await dienst.nichtUebernommen.count
        let ende = await dienst.abgleichen()
        // RG3: ins Protokoll, nicht nur in die Konsole: wie der Abgleich endete und jeder Schritt, den die App nicht übernahm.
        let abgelehnt = await dienst.nichtUebernommen
        let dokumente = await dienst.dokumente.count
        Protokoll.schreib("abgleich", "\(anlass) → \(ende) · \(dokumente) Dokumente · \(abgelehnt.count) nicht übernommen")
        for eintrag in abgelehnt.dropFirst(min(vorher, abgelehnt.count)) {
            Protokoll.schreib("abgleich", "nicht übernommen: " + eintrag.protokollZeile)
        }
        await nachAbgleich?(ende)
    }

    /// Auftrag VS12: die gehörten Wörter der Takes, die stehen, kommen leise als Ereignis in die Ereignis-Datei und gehen mit den anderen
    /// Ereignissen zum Server (auch später, ohne Netz). Was der Server schon hat, rechnet der Kern weg. Ein Fehler hält nichts auf.
    private func woerterVormerken() async {
        let drehs = await dienst.drehsMitEreignissen().filter { $0.dreh.art == .dynamisch }
        guard !drehs.isEmpty else { return }
        // Auftrag WG: Das Material liest die Clips und Transkripte aller Drehs aus Dateien; das geschieht abseits des Haupt-Fadens.
        let ordner = AufnahmeAusruestung.ordner()
        let material = await Task.detached(priority: .utility) {
            TakeQuelle.material(drehs: drehs, geraete: [], ordner: ordner)
        }.value
        _ = try? await dienst.woerterAnhaengen(clips: material.clips, transkripte: material.transkripte)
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
