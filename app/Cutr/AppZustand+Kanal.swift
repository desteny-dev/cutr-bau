import Foundation

// Der Kopf des Tabs Kanal (Auftrag D6 Punkt 5). Alles Rechnen steht im Kern (`KanalKopfBau`); hier werden nur die Werte des
// gewählten Kanals zusammengesucht.

extension AppZustand {
    /// Die Beschreibung des Kontos. Die Verbindung liefert keine; nur die Beispiel-Daten (Bilder, Tests, Vorführung) haben eine erfundene.
    var kanalBio: String? {
        mitBeispielZahlen ? "Bauen, basteln, ausprobieren. Jede Woche ein neues Video." : nil
    }

    /// Der Kopf für die Plattform (nil = „Gesamt“).
    func kanalKopf(fuer art: PlattformArt?) -> KanalKopf {
        let anzahl = onlineEintraege(fuer: art).count
        guard let art else {
            return KanalKopfBau.gesamtKopf(
                kanalName: kanalName, followerText: followerGesamtText, videoAnzahl: anzahl, bio: kanalBio)
        }
        let kontoName = gewaehlterKanal?.verbindungen.first { $0.plattform == art.plattform }?.name
        return KanalKopfBau.kopf(
            plattform: art, kanalName: kanalName, kontoName: kontoName, adresse: kontoAdresse(fuer: art)?.absoluteString,
            followerText: followerText(fuer: art), videoAnzahl: anzahl, bio: kanalBio)
    }
}
