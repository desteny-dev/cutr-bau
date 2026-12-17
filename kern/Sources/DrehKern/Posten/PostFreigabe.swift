import Foundation

/// Eine Änderung am Post-Blatt (auch als Schritt des Abgleichs gespeichert, darum `Codable`).
public enum BlattAenderung: Codable, Hashable, Sendable {
    case datei(Kennung?)
    case titel(String)
    case beschreibung(String)
    case vorschaubild(Vorschaubild?)
    /// Zeitpunkt für alle Plattformen; nil = „Jetzt“.
    case zeitpunkt(Zeitpunkt?)
    case plattformAn(Plattform, Bool)
    /// Abweichender Zeitpunkt einer Plattform; nil = wie das Blatt.
    case plattformZeitpunkt(Plattform, Zeitpunkt?)
    case anpassen(Plattform, PostAnpassen?)
}

/// Warum Freigeben oder Ändern nicht geht.
public enum BlattFehler: Error, Hashable, Sendable {
    case keineDatei
    case keinePlattform
    /// Sperrende Hinweise bei eingeschalteten Plattformen.
    case gesperrt([Hinweis])
    /// Freigegeben, und noch nicht alle nicht veröffentlichten Posts sind abgesagt.
    case fest
    case zeitZuFrueh(String)
    /// Eingeschaltete Plattformen, auf denen das Video schon online ist (Prüfung FP2 H3).
    case schonOnline([Plattform])
    /// Das gewählte Vorschaubild gibt es zu dieser Datei nicht (Prüfung FP2 G5).
    case vorschaubildFehlt(Vorschaubild)

    public var satz: String {
        switch self {
        case .keineDatei: return "Ohne Datei kann nichts gepostet werden."
        case .keinePlattform: return "Keine Plattform ist eingeschaltet."
        case .gesperrt(let hinweise): return hinweise.map(\.satz).joined(separator: " ")
        case .fest: return "Das Blatt ist freigegeben. Zum Ändern zuerst alle Posts absagen, die noch nicht online sind."
        case .zeitZuFrueh(let satz): return satz
        case .schonOnline(let plattformen):
            return plattformen.map { "Auf \($0.name) ist das Video schon online." }.joined(separator: " ")
        case .vorschaubildFehlt(let bild):
            switch bild.art {
            case .begleitbild: return "Neben dieser Datei liegt kein Begleit-Bild."
            case .bild:
                guard let nummer = bild.nummer else { return "Dieses Vorschaubild gibt es zu dieser Datei nicht." }
                return "Vorschaubild \(nummer) gibt es zu dieser Datei nicht."
            }
        }
    }
}

/// Freigeben und Ändern des Post-Blatts (Auftrag P04, Punkt 8).
public enum PostFreigabe {
    /// Ist das Blatt fest? Ja, wenn es freigegeben ist und auf einer eingeschalteten Plattform der neueste Post-Lauf
    /// dieser Freigabe weder online noch abgesagt ist. Gibt es für eine Plattform noch keinen Lauf (die App war weg,
    /// bevor „Posten“ einen anlegte), hält nichts das Blatt fest: die Freigabe lässt sich zurücknehmen (FS4).
    /// Es zählen nur die Post-Läufe dieser Freigabe: gleiches Blatt und `postblattVersion == blatt.version`
    /// (der Server schreibt die Version des Blatts, das er freigegeben gelesen hat). Keine Uhr wird verglichen
    /// (Prüfung FP2 M11); `geaendertAm` ordnet nur Läufe derselben Freigabe, und die schreibt allein der Server.
    /// Dieselbe Regel hat der Server (`blattFest` in postblatt.ts); die Fälle beider stehen in schema/post_regeln.json.
    public static func istFest(_ blatt: PostBlatt, laeufe: [PostLauf]) -> Bool {
        guard blatt.freigegebenAm != nil else { return false }
        let dieseFreigabe = eigene(blatt, laeufe).filter { $0.postblattVersion == blatt.version }
        for plattform in blatt.eingeschaltet {
            let letzter = dieseFreigabe.filter { $0.plattform == plattform }.max { $0.geaendertAm < $1.geaendertAm }
            if let letzter, !letzter.zustand.istAbgeschlossen { return true }
        }
        return false
    }

    /// Eingeschaltete Plattformen, auf denen das Video „schon da“ ist: irgendein Post-Lauf dieses Videos (aus jeder Freigabe)
    /// ist dort online, läuft, ist geplant oder wartet auf einen neuen Versuch (`PostLauf.haeltVideoDa`).
    /// Die Reihenfolge ist die von `blatt.eingeschaltet`. Die eine Regel für „schon online“; der Server hat sie als `schonDa`
    /// in postblatt.ts, die Fälle beider stehen in schema/post_regeln.json.
    public static func schonDa(_ blatt: PostBlatt, laeufe: [PostLauf]) -> [Plattform] {
        let da = plattformenDa(blatt, laeufe)
        return blatt.eingeschaltet.filter { da.contains($0) }
    }

    /// Freigeben („Posten“ bzw. „Planen“): nur mit Datei, mit mindestens einer eingeschalteten Plattform,
    /// auf keiner eingeschalteten Plattform schon online (ein Post geht nie ein zweites Mal hinaus),
    /// mit einem Vorschaubild, das es zur Datei gibt, und ohne sperrenden Hinweis bei einer eingeschalteten Plattform.
    /// Setzt `freigegebenAm`.
    public static func freigeben(
        _ blatt: PostBlatt,
        art: VideoArt,
        datei: Datei?,
        verbindungen: [Verbindung],
        grenzen: PlattformGrenzen,
        laeufe: [PostLauf],
        jetzt: Zeitpunkt,
        zeitzone: TimeZone = Takt.standardZeitzone
    ) -> Result<PostBlatt, BlattFehler> {
        if istFest(blatt, laeufe: laeufe) { return .failure(.fest) }
        guard let datei, blatt.dateiId == datei.id else { return .failure(.keineDatei) }
        let eingeschaltet = blatt.eingeschaltet
        guard !eingeschaltet.isEmpty else { return .failure(.keinePlattform) }
        let schonOnline = schonDa(blatt, laeufe: laeufe)
        guard schonOnline.isEmpty else { return .failure(.schonOnline(schonOnline)) }
        if let bild = blatt.vorschaubild, eingeschaltet.contains(where: { nutztVorschaubild($0) }),!gibt(bild, zu: datei) {
            return .failure(.vorschaubildFehlt(bild))
        }
        let hinweise = PostPruefung.pruefen(
            blatt: blatt, art: art, datei: datei, verbindungen: verbindungen,
            grenzen: grenzen, jetzt: jetzt, zeitzone: zeitzone)
        let sperrend = hinweise.filter { $0.art == .sperrt && eingeschaltet.contains($0.plattform) }
        guard sperrend.isEmpty else { return .failure(.gesperrt(sperrend)) }
        var neu = blatt
        neu.freigegebenAm = jetzt
        return .success(neu)
    }

    /// Nimmt die Freigabe zurück: das Blatt ist wieder ein Entwurf (`freigegebenAm` fällt weg; Plattformen, auf denen das Video
    /// schon da ist, sind aus). Geht, solange kein Post-Lauf dieser Freigabe läuft oder veröffentlicht wird, auch dann, wenn die
    /// App weg war, bevor „Posten“ einen Lauf anlegte (FS4). Ein festes Blatt lehnt es ab (`.fest`). Ein Entwurf bleibt, wie er ist.
    public static func zuruecknehmen(_ blatt: PostBlatt, laeufe: [PostLauf]) -> Result<PostBlatt, BlattFehler> {
        if istFest(blatt, laeufe: laeufe) { return .failure(.fest) }
        var neu = blatt
        entwurfWerden(&neu, vorher: blatt, laeufe: laeufe)
        return .success(neu)
    }

    /// Ändert das Blatt. Ein festes Blatt lehnt jede Änderung ab.
    /// Ein Zeitpunkt muss frühestens 15 min in der Zukunft liegen.
    /// War das Blatt freigegeben (und ist es nicht mehr fest), ist es danach wieder ein Entwurf:
    /// `freigegebenAm` fällt weg, und Plattformen, auf denen das Video schon da ist (online, läuft, geplant), sind aus
    /// (sonst ginge es beim nächsten Freigeben ein zweites Mal hinaus).
    public static func aendern(
        _ blatt: PostBlatt,
        _ aenderung: BlattAenderung,
        laeufe: [PostLauf],
        jetzt: Zeitpunkt,
        zeitzone: TimeZone = Takt.standardZeitzone
    ) -> Result<PostBlatt, BlattFehler> {
        if istFest(blatt, laeufe: laeufe) { return .failure(.fest) }
        switch aenderung {
        case .zeitpunkt(let zeitpunkt), .plattformZeitpunkt(_, let zeitpunkt):
            if let satz = PostZeit.satzZuFrueh(zeitpunkt, jetzt: jetzt, zeitzone: zeitzone) { return .failure(.zeitZuFrueh(satz)) }
        default:
            break
        }
        var neu = angewendet(blatt, aenderung)
        entwurfWerden(&neu, vorher: blatt, laeufe: laeufe)
        return .success(neu)
    }

    /// Setzt eine Änderung ohne jede Prüfung ein. Die einzige Stelle, die sagt, was eine Änderung am Blatt ändert;
    /// `aendern` prüft vorher, der Schritt des Abgleichs (`Aenderung.blattAendern`) wendet sie später auf den Stand des Servers an.
    public static func angewendet(_ blatt: PostBlatt, _ aenderung: BlattAenderung) -> PostBlatt {
        var neu = blatt
        switch aenderung {
        case .datei(let id): neu.dateiId = id
        case .titel(let text): neu.titel = text
        case .beschreibung(let text): neu.beschreibung = text
        case .vorschaubild(let bild): neu.vorschaubild = bild
        case .zeitpunkt(let zeitpunkt): neu.zeitpunkt = zeitpunkt
        case .plattformAn(let plattform, let an):
            let index = zeile(plattform, in: &neu)
            neu.plattformen[index].an = an
        case .plattformZeitpunkt(let plattform, let zeitpunkt):
            let index = zeile(plattform, in: &neu)
            neu.plattformen[index].zeitpunkt = zeitpunkt
        case .anpassen(let plattform, let anpassen):
            let index = zeile(plattform, in: &neu)
            neu.plattformen[index].anpassen = anpassen
        }
        return neu
    }

    /// Ein freigegebenes Blatt wird wieder ein Entwurf: `freigegebenAm` fällt weg, die Plattformen in `aus` sind aus.
    /// Ein Entwurf bleibt, wie er ist. Gleiche Regel wie in `aendern` und `zuruecknehmen`; der Schritt des Abgleichs nutzt sie.
    public static func zumEntwurf(_ blatt: PostBlatt, aus: [Plattform]) -> PostBlatt {
        guard blatt.freigegebenAm != nil else { return blatt }
        var neu = blatt
        neu.freigegebenAm = nil
        for index in neu.plattformen.indices where aus.contains(neu.plattformen[index].plattform) {
            neu.plattformen[index].an = false
        }
        return neu
    }

    /// Die Plattformen, die ein Entwurf aus diesem Blatt ausschalten muss: die, auf denen das Video schon da ist.
    /// Leer, wenn das Blatt kein freigegebenes ist. Feste Reihenfolge der Plattformen.
    public static func entwurfAus(_ blatt: PostBlatt, laeufe: [PostLauf]) -> [Plattform] {
        guard blatt.freigegebenAm != nil else { return [] }
        let da = plattformenDa(blatt, laeufe)
        return Plattform.allCases.filter { da.contains($0) }
    }

    /// War das Blatt freigegeben: Freigabe weg, und Plattformen, auf denen das Video schon da ist, aus.
    private static func entwurfWerden(_ neu: inout PostBlatt, vorher: PostBlatt, laeufe: [PostLauf]) {
        neu = zumEntwurf(neu, aus: entwurfAus(vorher, laeufe: laeufe))
    }

    /// Plattformen, auf denen irgendein Post-Lauf dieses Videos das Video „da“ hält (eingeschaltet oder nicht).
    private static func plattformenDa(_ blatt: PostBlatt, _ laeufe: [PostLauf]) -> Set<Plattform> {
        Set(eigene(blatt, laeufe).filter(\.haeltVideoDa).map(\.plattform))
    }

    /// Post-Läufe dieses Videos, die zu diesem Blatt gehören (oder keinem Blatt zugeordnet sind).
    /// Die eine Regel für mehrere Fassungen: Ein Lauf ist durch seine Kennung und die Version der Freigabe bestimmt
    /// (`postblattVersion`). Steht derselbe Lauf mehrmals in der Liste (der Server hat ihn fortgeschrieben), zählt nur
    /// die Fassung mit dem jüngsten `geaendertAm`, bei gleicher Zeit die spätere in der Liste. Dieselbe Kennung mit anderer
    /// Version (oder ohne) ist ein anderer Lauf einer anderen Freigabe und bleibt daneben stehen. Der Server hat je Lauf nur
    /// eine Zeile, also immer nur die jüngste Fassung (schema/post_regeln.json, Regel `fassungen`).
    static func eigene(_ blatt: PostBlatt, _ laeufe: [PostLauf]) -> [PostLauf] {
        let seine = laeufe.filter { $0.videoId == blatt.videoId && ($0.postblattId == nil || $0.postblattId == blatt.id) }
        var neuester: [LaufSchluessel: Int] = [:]
        for (index, lauf) in seine.enumerated() {
            let schluessel = LaufSchluessel(id: lauf.id, version: lauf.postblattVersion)
            if let bisher = neuester[schluessel], seine[bisher].geaendertAm > lauf.geaendertAm { continue }
            neuester[schluessel] = index
        }
        var ergebnis: [PostLauf] = []
        for (index, lauf) in seine.enumerated() where neuester[LaufSchluessel(id: lauf.id, version: lauf.postblattVersion)] == index {
            ergebnis.append(lauf)
        }
        return ergebnis
    }

    /// Ein Lauf: Kennung und Version der Freigabe.
    private struct LaufSchluessel: Hashable {
        let id: Kennung
        let version: Int?
    }

    /// Bekommt die Plattform das Vorschaubild? YouTube und Pinterest das Bild, Instagram die Stelle oder das Bild, TikTok keines.
    static func nutztVorschaubild(_ plattform: Plattform) -> Bool {
        plattform != .tiktok
    }

    /// Gibt es das Vorschaubild zu dieser Datei? Ein Bild aus dem Video braucht seine Nummer, das Begleit-Bild muss neben der Datei liegen.
    static func gibt(_ bild: Vorschaubild, zu datei: Datei) -> Bool {
        switch bild.art {
        case .begleitbild: return datei.begleitbild == true
        case .bild:
            guard let nummer = bild.nummer else { return false }
            return datei.vorschaubilder?.contains { $0.nummer == nummer } == true
        }
    }

    /// Index der Zeile einer Plattform; legt sie (aus) an, wenn es sie nicht gibt.
    static func zeile(_ plattform: Plattform, in blatt: inout PostBlatt) -> Int {
        if let index = blatt.plattformen.firstIndex(where: { $0.plattform == plattform }) { return index }
        blatt.plattformen.append(PostPlattform(plattform: plattform, an: false))
        return blatt.plattformen.count - 1
    }
}
