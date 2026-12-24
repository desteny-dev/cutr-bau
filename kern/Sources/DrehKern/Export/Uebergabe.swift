import Foundation

// Übergabe an Resolve (Auftrag 13): aus Plan, Drehs (Ereignisse → Takes), Clips und Transkripten eines Videos
// entsteht die Schnittliste und daraus die Übergabe-Mappe `Dreh_<Video-Kürzel>_<JJJJ-MM-TT>/`.
// Die Regeln dazu stehen nur hier; die App schreibt die Dateien nur noch hin und verschiebt die Clips.
// Mehrere Kameras (S04): je Teil liegt jede Kamera, die den besten Take ganz aufgenommen hat, auf einer eigenen Spur
// (gleicher Platz, gleiche Länge); die gewählte Kamera oben, darunter D, B, C. Die Stelle im Clip kommt aus der
// Dreh-Zeit (`DrehUhren`, S02). Hörbar bleibt nur die Regie (Ton-Gerät). Kamera-Clips liegen in eigenen Ordnern
// (`GeraeteOrdner`), am PC führt `pc/uebergabe_sammeln.mjs` sie zusammen.

/// Alles, was die Übergabe braucht. Auch als Datei für `drehkern-export --uebergabe` (JSON, Schlüssel wie im Daten-Format).
public struct UebergabeEingabe: Codable, Hashable, Sendable {
    /// Ein Dreh mit seinen Ereignissen.
    public struct DrehDaten: Codable, Hashable, Sendable {
        public var dreh: Dreh
        public var ereignisse: [Ereignis]

        public init(dreh: Dreh, ereignisse: [Ereignis]) {
            self.dreh = dreh
            self.ereignisse = ereignisse
        }
    }

    /// Kürzel für die Dateinamen, z. B. `D13`; bei einem Short `D13S1`. Es kommt aus `FolgeFarbe.dateiKuerzel`
    /// (nicht aus `FolgeFarbe.kuerzel`, das ist nur die Anzeige): `init?(video:…)` in `DateiKuerzel.swift`.
    public var videoKuerzel: String
    public var plan: Plan
    /// Alle Drehs des Videos (Reihenfolge egal; es zählt die Nummer).
    public var drehs: [DrehDaten]
    /// Alle Clips der Drehs; Clips mit Ziel `material` bleiben draußen.
    public var clips: [Clip]
    public var transkripte: [Transkript]
    public var breite: Int
    public var hoehe: Int

    public init(
        videoKuerzel: String, plan: Plan, drehs: [DrehDaten], clips: [Clip], transkripte: [Transkript] = [],
        breite: Int = 1920, hoehe: Int = 1080
    ) {
        self.videoKuerzel = videoKuerzel
        self.plan = plan
        self.drehs = drehs
        self.clips = clips
        self.transkripte = transkripte
        self.breite = breite
        self.hoehe = hoehe
    }

    public init(
        videoKuerzel: String, plan: Plan, drehs: [DrehMitEreignissen], clips: [Clip], transkripte: [Transkript] = [],
        breite: Int = 1920, hoehe: Int = 1080
    ) {
        self.init(
            videoKuerzel: videoKuerzel, plan: plan,
            drehs: drehs.map { DrehDaten(dreh: $0.dreh, ereignisse: $0.ereignisse) },
            clips: clips, transkripte: transkripte, breite: breite, hoehe: hoehe)
    }

    public var drehsMitEreignissen: [DrehMitEreignissen] {
        drehs.map { DrehMitEreignissen(dreh: $0.dreh, ereignisse: $0.ereignisse) }
    }

    enum CodingKeys: String, CodingKey {
        case videoKuerzel = "video_kuerzel"
        case plan, drehs, clips, transkripte, breite, hoehe
    }
}

/// Eine Datei der Mappe (Pfad relativ zum Mappen-Ordner, mit `/`).
public struct UebergabeDatei: Hashable, Sendable {
    public var pfad: String
    public var inhalt: Data

    public init(pfad: String, inhalt: Data) {
        self.pfad = pfad
        self.inhalt = inhalt
    }
}

/// Die fertige Übergabe-Mappe: Ordnername, Text-Dateien, Clips, die hinein verschoben werden, und die Zahlen.
public struct UebergabeMappe: Hashable, Sendable {
    /// z. B. `Dreh_D13_2026-12-10`.
    public var ordner: String
    public var schnittliste: Schnittliste
    /// `<Kürzel>.fcpxml`, `erwartet.json`, `LIESMICH.txt`, `wort/<Clip>.json` je Clip.
    public var dateien: [UebergabeDatei]
    /// Dateinamen der Clips der Regie (auch die ohne verwendeten Take), nach Namen sortiert. Nur diese kommen in die
    /// Mappe; die Clips der Kameras bringen deren eigene Ordner (`GeraeteOrdner`).
    public var clips: [String]
    /// Teile mit Stück in der Timeline (Stücke auf Spur 1).
    public var teile: Int
    /// Teile ohne besten Take (Marker „FEHLT: …“).
    public var fehlendeTeile: Int
    /// Clips, die ausgelassen wurden (fehlen, falscher Name, kürzer als ein Bild), nach Namen (FP3 M5).
    public var ausgelassen: [AusgelasseneDatei] = []

    /// Größe der Text-Dateien in Bytes.
    public var textBytes: Int64 {
        dateien.reduce(Int64(0)) { $0 + Int64($1.inhalt.count) }
    }
}

/// Zahlen für die Seite „Übergabe“ (Auftrag 23); die Oberfläche rechnet nichts.
public struct UebergabeZahlen: Hashable, Sendable {
    public var teile: Int
    public var fehlendeTeile: Int
    public var clips: Int
    /// Clips + Text-Dateien.
    public var bytes: Int64
    /// z. B. „2,4 GB“.
    public var groesse: String
}

/// Ein Marker vor dem Platzieren: Wunsch-Bild auf der Timeline. `fest` = bleibt genau dort (Teil-Anfänge).
struct MarkerWunsch: Hashable, Sendable {
    var name: String
    var art: SchnittMarkerArt
    var bild: Int
    var fest: Bool
}

public enum Uebergabe {
    /// Zugabe vor und nach jedem Take (nie über den Clip hinaus).
    public static let zugabeMs = 300
    public static let erwartetDatei = Export.erwartetDatei
    public static let liesMichDatei = "LIESMICH.txt"
    public static let wortOrdner = "wort"
    /// So viel Platz bleibt mindestens frei, auch wenn die Clips nur verschoben werden.
    public static let reserveBytes: Int64 = 200_000_000
    public static let merkenName = "Merken"
    public static let tonMarkeName = "Ton-Marke"
    /// Der Zusatz, wenn die Ton-Marke nicht am echten Piep liegt, sondern auf das früheste Bild gerückt ist (G5):
    /// „Ton-Marke · verschoben“. Der PC-Prüfer sucht dann keinen Piep an dieser Stelle.
    public static let verschobenZusatz = "verschoben"

    /// Name einer Ton-Marke im Clip; `verschoben`: sie ist auf das früheste Bild (`tonMarkeFruehestensBilder`) gerückt.
    public static func tonMarkeBenannt(verschoben: Bool) -> String {
        verschoben ? tonMarkeName + " · " + verschobenZusatz : tonMarkeName
    }
    /// Ist die Uhr eines Kamera-Clips ungenauer, kommt der Marker „Uhr ungenau“ an sein Stück.
    /// Dieselbe Grenze wie in `Bereit` („Schnitt über Ton-Marke“) und im Rohschnitt: eine Quelle (G7).
    public static var uhrGrenzeMs: Int { Bereit.uhrTonMarkeAbMs }

    /// Der Piep (Ton-Marke) kommt frühestens so viele Bilder nach dem Aufnahme-Start: Auf dem ersten Bild liegt der
    /// Marker des Teils, und Resolve zeigt je Bild nur einen Marker (FP2 G2). Die App wartet so lange mit dem Piep
    /// (`tonMarkeFruehestensMs`); kam er doch früher, rückt die Ton-Marke in der Mappe auf dieses Bild.
    public static let tonMarkeFruehestensBilder = 2

    /// Früheste Stelle der Ton-Marke im Clip in ms (Beginn des Bildes `tonMarkeFruehestensBilder`).
    public static func tonMarkeFruehestensMs(bildrate: Int) -> Int {
        Bilder.ms(bild: tonMarkeFruehestensBilder, bildrate: bildrate)
    }

    /// Marker, wenn eine Kamera des Drehs den Take nicht ganz aufgenommen hat.
    public static func kameraFehltName(_ buchstabe: KameraBuchstabe, titel: String) -> String {
        "\(buchstabe.rawValue) fehlt: \(titel)"
    }

    /// Marker am Teil, wenn eine Kamera Clips im Dreh hat, aber keine Dreh-Zeit: ihre Stücke fehlen in der Timeline
    /// und kommen von Hand hinein. Der PC-Prüfer (`pc/uebergabe_pruefen.mjs`) erkennt den Marker an diesem Wortlaut.
    public static func ohneUhrName(_ buchstabe: KameraBuchstabe) -> String {
        "\(buchstabe.rawValue) ohne Uhr · von Hand anlegen"
    }

    /// Marker am Stück einer Kamera, deren Uhr ungenau ist.
    public static func uhrUngenauName(_ buchstabe: KameraBuchstabe) -> String {
        "Uhr ungenau: \(buchstabe.rawValue) über Ton ausrichten"
    }

    /// `Dreh_<Kürzel>_<JJJJ-MM-TT>`; der Tag ist der Tag (Wien), an dem der letzte Dreh begann.
    public static func ordnerName(videoKuerzel: String, tag: Kalendertag) -> String {
        "Dreh_" + videoKuerzel + "_" + tag.text
    }

    /// `<Kürzel>.fcpxml`, z. B. `D13.fcpxml`.
    public static func fcpxmlDatei(videoKuerzel: String) -> String {
        videoKuerzel + ".fcpxml"
    }

    /// Wort-Datei eines Clips: `wort/D13_L02_D_001.json`.
    public static func wortDatei(clip dateiname: String) -> String {
        wortOrdner + "/" + TextRegel.ohneEndung(dateiname) + ".json"
    }

    /// Name eines Teils in Marker und Stück: „<Abschnitt-Nr>.<Teil-Nr> <Titel>“ (Nummern = Platz im Plan, ab 1).
    public static func teilName(abschnitt: Int, teil: Int, titel: String) -> String {
        "\(abschnitt).\(teil) \(titel)"
    }

    /// Tag der Mappe: Beginn des Drehs mit der höchsten Nummer, als Tag in der Zeitzone (Standard Wien).
    public static func tag(_ eingabe: UebergabeEingabe, zeitzone: TimeZone = Takt.standardZeitzone) -> Kalendertag? {
        tag(drehs: eingabe.drehs.map(\.dreh), zeitzone: zeitzone)
    }

    /// Wie oben, nur aus den Drehs (so kommt eine Kamera ohne Ereignisse auf denselben Ordnernamen wie die Regie).
    public static func tag(drehs: [Dreh], zeitzone: TimeZone = Takt.standardZeitzone) -> Kalendertag? {
        guard let letzter = drehs.max(by: { ($0.nummer, $0.start) < ($1.nummer, $1.start) }) else { return nil }
        return FreiDrehen.tag(letzter.start, zeitzone: zeitzone)
    }

    // MARK: - Regie und Kameras eines Drehs

    /// Die Regie eines Drehs: das Gerät, das die Knöpfe drückt (`TakeAbleitung.regieGeraet`, nicht nach Zeit suchen:
    /// Kamera-Ereignisse tragen Dreh-Zeit 0 und kämen sonst zuerst, FP2 M8). Trägt kein Clip ihre Kennung, haben aber
    /// alle Clips des Drehs denselben Buchstaben, sind das ihre Clips: dann gilt das Gerät des ersten Clips.
    static func regieId(_ d: DrehMitEreignissen, clips: [Clip]) -> Kennung? {
        let id = TakeAbleitung.regieGeraet(d)
        let eigene = clips.filter { $0.drehId == d.dreh.id }.sorted { $0.dateiname < $1.dateiname }
        if eigene.contains(where: { $0.geraetId == id }) { return id }
        let buchstaben = Set(eigene.compactMap { Clipname(text: $0.dateiname)?.geraet })
        if buchstaben.count == 1, let erster = eigene.first { return erster.geraetId }
        return id
    }

    /// Je Dreh die `DrehZeit` (Dreh-Zeit und Stelle im Clip; dieselbe Regel wie im Rohschnitt). Ohne Uhren-Verläufe:
    /// die Kameras rechnen mit `start_dreh_ms` und `uhr_genauigkeit_ms` am Clip.
    static func drehZeiten(_ drehs: [DrehMitEreignissen], clips: [Clip]) -> [Kennung: DrehZeit] {
        var zeiten: [Kennung: DrehZeit] = [:]
        for d in drehs where zeiten[d.dreh.id] == nil {
            zeiten[d.dreh.id] = DrehZeit(dreh: d, clips: clips, regieId: regieId(d, clips: clips))
        }
        return zeiten
    }

    /// Buchstabe der Regie-Clips je Dreh. Ein Dreh ohne Clip fehlt. Haben die Clips der Regie mehrere Buchstaben
    /// oder sind sie nicht zu erkennen, obwohl mehrere Geräte Clips haben: Fehler `regieUnklar`.
    static func regieBuchstaben(_ zeiten: [Kennung: DrehZeit]) throws -> [Kennung: KameraBuchstabe] {
        var ergebnis: [Kennung: KameraBuchstabe] = [:]
        for (drehId, zeit) in zeiten {
            let alle = Set(zeit.clips.compactMap { Clipname(text: $0.dateiname)?.geraet })
            guard !alle.isEmpty else { continue }
            let vonRegie = Set(zeit.regieClips.compactMap { Clipname(text: $0.dateiname)?.geraet })
            guard vonRegie.count == 1, let buchstabe = vonRegie.first else { throw ExportFehler.regieUnklar }
            ergebnis[drehId] = buchstabe
        }
        return ergebnis
    }

    // MARK: - Schnittliste

    /// Die Clips des Videos, die in die Übergabe kommen (nach Namen), und die ausgelassenen (FP3 M5): ein Clip, der
    /// fehlt (`fehlendeDateien`), falsch heißt oder kürzer als ein Bild ist, bleibt draußen und wird genannt, statt
    /// die Übergabe abzubrechen. Mappe und Schnittliste nehmen beide diese Auswahl: nur hier.
    static func brauchbareClips(
        _ eingabe: UebergabeEingabe, fehlendeDateien: Set<String>
    ) -> (clips: [Clip], ausgelassen: [AusgelasseneDatei]) {
        let drehIds = Set(eingabe.drehs.map { $0.dreh.id })
        // Alle Clips des Videos (auch ohne verwendeten Take), nach Namen.
        let videoClips = eingabe.clips
            .filter { $0.ziel == .video && drehIds.contains($0.drehId) }
            .sorted { $0.dateiname < $1.dateiname }
        let auswahl = AusgelasseneDatei.aussortieren(
            videoClips, kuerzel: eingabe.videoKuerzel, fehlendeDateien: fehlendeDateien)
        return (auswahl.brauchbar, auswahl.ausgelassen)
    }

    /// Die Schnittliste aus den Takes: Reihenfolge des Plans, je Teil der beste Take ± Zugabe, dazu alle Marker.
    /// `fehlendeDateien`: Clips, die der Aufrufer nicht gefunden hat; sie bleiben draußen (siehe `brauchbareClips`).
    public static func schnittliste(
        _ eingabe: UebergabeEingabe, fehlendeDateien: Set<String> = [], zeitzone: TimeZone = Takt.standardZeitzone
    ) throws -> Schnittliste {
        try schnittlisteMitBericht(eingabe, fehlendeDateien: fehlendeDateien, zeitzone: zeitzone).liste
    }

    /// Wie `schnittliste`, dazu die ausgelassenen Clips für den Bericht.
    static func schnittlisteMitBericht(
        _ eingabe: UebergabeEingabe, fehlendeDateien: Set<String>, zeitzone: TimeZone
    ) throws -> (liste: Schnittliste, ausgelassen: [AusgelasseneDatei]) {
        let kuerzel = eingabe.videoKuerzel
        guard Clipname.istKuerzel(kuerzel) else { throw ExportFehler.kuerzelUngueltig(kuerzel) }
        guard let drehTag = Uebergabe.tag(eingabe, zeitzone: zeitzone) else { throw ExportFehler.keineClips }
        let drehs = eingabe.drehsMitEreignissen

        let auswahl = brauchbareClips(eingabe, fehlendeDateien: fehlendeDateien)
        let videoClips = auswahl.clips
        guard let rate = videoClips.first?.bildrate else { throw ExportFehler.keineClips }
        if let abweichend = videoClips.first(where: { $0.bildrate != rate }) {
            throw ExportFehler.bildratenVerschieden(abweichend.dateiname)
        }
        var schnittClips: [SchnittClip] = []
        var clipBuchstabe: [String: KameraBuchstabe] = [:]
        for clip in videoClips {
            // Der Name ist geprüft (`brauchbareClips`); `clipnameFalsch` kann hier nicht mehr eintreten.
            guard let name = Clipname(text: clip.dateiname) else { throw ExportFehler.clipnameFalsch(clip.dateiname) }
            clipBuchstabe[clip.dateiname] = name.geraet
            schnittClips.append(SchnittClip(
                dateiname: clip.dateiname, dauerMs: clip.dauerMs, start: clip.start, geraet: name.geraet))
        }
        // Dreh-Zeit und Stelle im Clip: für jeden Dreh eine `DrehZeit` (eine Stelle, auch für den Rohschnitt).
        // Ohne Uhren-Verläufe: die Kameras rechnen mit `start_dreh_ms` und `uhr_genauigkeit_ms` am Clip.
        let zeiten = drehZeiten(drehs, clips: videoClips)
        let regie = try regieBuchstaben(zeiten)

        /// Clip-Datei der Regie zu Dreh und Clip-Nummer im Dreh (Nummer im Namen = Nummer im Dreh).
        /// Mit `start_dreh_ms` (bei alten Drehs aus den Ereignissen ergänzt).
        func datei(dreh: Kennung, nummer: Int) -> Clip? {
            zeiten[dreh]?.regieClip(nummer: nummer)
        }

        /// Clips der Kameras eines Drehs (nicht die Regie, nur mit Dreh-Zeit), je Buchstabe.
        func kameraClips(dreh: Kennung) -> [KameraBuchstabe: [Clip]] {
            Dictionary(grouping: (zeiten[dreh]?.clips ?? []).filter {
                $0.startDrehMs != nil && clipBuchstabe[$0.dateiname] != regie[dreh]
            }, by: { clipBuchstabe[$0.dateiname]! })
        }

        /// Kameras eines Drehs, die Clips haben, aber keinen mit Dreh-Zeit (FP3 M3): ihre Stücke lassen sich nicht
        /// setzen; der Teil bekommt den Marker „B ohne Uhr · von Hand anlegen“, damit kein Clip still verschwindet.
        func kamerasOhneUhr(dreh: Kennung) -> [KameraBuchstabe] {
            let mitUhr = Set(kameraClips(dreh: dreh).keys)
            let alle = Set((zeiten[dreh]?.clips ?? []).compactMap { clip -> KameraBuchstabe? in
                guard let buchstabe = clipBuchstabe[clip.dateiname], buchstabe != regie[dreh] else { return nil }
                return buchstabe
            })
            return alle.subtracting(mitUhr).sorted { $0.rawValue < $1.rawValue }
        }

        // 1. Stücke: je Teil der beste Take.
        let ergebnisse = TakeAbleitung.teile(drehs, teilIds: eingabe.plan.alleTeile.map { $0.id })
        var bester: [Kennung: Take] = [:]
        for ergebnis in ergebnisse {
            if let take = ergebnis.besterTake { bester[ergebnis.teilId] = take }
        }

        /// Ein Teil des Plans mit seinem Platz: Index des Regie-Stücks oder Schnittstelle (Zahl der Stücke davor),
        /// dazu die Kameras, die den Take nicht ganz haben.
        struct TeilPlatz {
            var teil: Teil
            var name: String
            var take: Take?
            var stueck: Int?
            var schnitt: Int
            var fehlendeKameras: [KameraBuchstabe] = []
            /// Kameras mit Clips im Dreh, aber ohne Dreh-Zeit.
            var kamerasOhneUhr: [KameraBuchstabe] = []
            /// Dreh-Zeit des ersten Bildes des Regie-Clips (zum Umrechnen von Dreh-Zeit in eine Stelle im Clip).
            var clipStartDrehMs = 0
        }
        var plaetze: [TeilPlatz] = []
        var stuecke: [Stueck] = []
        var uhrMarker: [SchnittMarker] = []
        for (a, abschnitt) in eingabe.plan.abschnitte.enumerated() {
            for (t, teil) in abschnitt.teile.enumerated() {
                let name = teilName(abschnitt: a + 1, teil: t + 1, titel: teil.titel)
                // Kein bester Take, oder zum Take fehlt die Clip-Datei: der Teil wird „FEHLT“ (FP2 M6), der Rest bleibt.
                guard let take = bester[teil.id],
                      let zeit = zeiten[take.drehId],
                      let regieStueck = zeit.regieStueck(take: take, zugabeMs: zugabeMs, bildrate: rate),
                      let regieBuchstabe = regie[take.drehId]
                else {
                    plaetze.append(TeilPlatz(teil: teil, name: name, take: nil, stueck: nil, schnitt: stuecke.count))
                    continue
                }
                let clip = regieStueck.clip
                let von = regieStueck.vonImClipMs
                let bis = regieStueck.bisImClipMs
                let qv = Bilder.aus(ms: von, bildrate: rate)
                let laenge = Bilder.aus(ms: bis, bildrate: rate) - qv
                // Liegt der Take hinter dem Ende der Datei (Datei zu kurz), bleibt kein Bild: wie eine fehlende Datei.
                guard laenge > 0 else {
                    plaetze.append(TeilPlatz(teil: teil, name: name, take: nil, stueck: nil, schnitt: stuecke.count))
                    continue
                }

                // Kameras: wer das Stück der Regie ganz aufgenommen hat, bekommt ein Stück gleicher Länge.
                var kameraStueck: [KameraBuchstabe: Stueck] = [:]
                var fehlend: [KameraBuchstabe] = []
                let kameras = kameraClips(dreh: take.drehId)
                if !kameras.isEmpty {
                    // Dreh-Zeit des ersten Bildes und des Bildes nach dem letzten Bild des Regie-Stücks.
                    let t0 = regieStueck.startDrehMs + Bilder.ms(bild: qv, bildrate: rate)
                    let t1 = regieStueck.startDrehMs + Bilder.ms(bild: qv + laenge, bildrate: rate)
                    for buchstabe in Kamerawahl.spurFolge where buchstabe != regieBuchstabe {
                        guard let eigene = kameras[buchstabe] else { continue }
                        if case .ganz(let lage) = zeit.uhren.stelle(vonMs: t0, bisMs: t1, clips: eigene),
                           let kameraClip = eigene.first(where: { $0.id == lage.clipId }) {
                            let kv = Bilder.aus(ms: lage.vonImClipMs, bildrate: rate)
                            if kv >= 0, kv + laenge <= Bilder.ganze(ms: kameraClip.dauerMs, bildrate: rate) {
                                kameraStueck[buchstabe] = Stueck(
                                    clip: kameraClip.dateiname, vonMs: Bilder.ms(bild: kv, bildrate: rate),
                                    bisMs: Bilder.ms(bild: kv + laenge, bildrate: rate), name: name, stumm: true)
                                if (lage.genauigkeitMs ?? Int.max) > uhrGrenzeMs {
                                    // Am zweiten Bild des Stücks: auf dem ersten liegt der Teil-Marker, wenn diese
                                    // Kamera auf Spur 1 liegt (je Clip und Bild höchstens ein Marker).
                                    let bild = kv + min(1, laenge - 1)
                                    uhrMarker.append(SchnittMarker(
                                        stelleMs: Bilder.ms(bild: bild, bildrate: rate), name: uhrUngenauName(buchstabe),
                                        art: .kamera, clip: kameraClip.dateiname))
                                }
                                continue
                            }
                        }
                        fehlend.append(buchstabe)
                    }
                }

                // Oben die gewählte Kamera (dieselbe Regel wie im Rohschnitt: `Kamerawahl`; die Regie ist die
                // Haupt-Kamera und hat immer ein Stück), darunter D, B, C.
                let gewaehlt = Kamerawahl.waehlen(
                    wunsch: PlanErbe.kamera(in: eingabe.plan, stelle: ErbeStelle(kapitel: abschnitt, szene: teil)).wert,
                    haupt: regieBuchstabe, tonGeraet: regieBuchstabe,
                    hat: { $0 == regieBuchstabe || kameraStueck[$0] != nil }).kamera
                let obenNachUnten = [gewaehlt] + Kamerawahl.spurFolge.filter {
                    $0 != gewaehlt && ($0 == regieBuchstabe || kameraStueck[$0] != nil)
                }
                var regieIndex = stuecke.count
                let schnitt = stuecke.count
                for (index, buchstabe) in obenNachUnten.enumerated().reversed() {
                    let spur = obenNachUnten.count - index
                    if buchstabe == regieBuchstabe {
                        regieIndex = stuecke.count
                        stuecke.append(Stueck(clip: clip.dateiname, vonMs: von, bisMs: bis, name: name, spur: spur))
                    } else if var stueck = kameraStueck[buchstabe] {
                        stueck.spur = spur
                        stuecke.append(stueck)
                    }
                }
                plaetze.append(TeilPlatz(
                    teil: teil, name: name, take: take, stueck: regieIndex, schnitt: schnitt, fehlendeKameras: fehlend,
                    kamerasOhneUhr: kamerasOhneUhr(dreh: take.drehId), clipStartDrehMs: regieStueck.startDrehMs))
            }
        }

        // Kein Teil mit brauchbarem Take und Datei: keine Timeline möglich; der Fehler nennt den ersten Teil des Plans.
        guard !stuecke.isEmpty else {
            if let ersterTeil = plaetze.first { throw ExportFehler.keinTeilGedreht(ersterTeil.name) }
            throw ExportFehler.keineStuecke
        }

        let timelineName = kuerzel + " " + drehTag.text
        let ohneMarker = Schnittliste(
            name: timelineName, bildrate: rate, breite: eingabe.breite, hoehe: eingabe.hoehe,
            clips: schnittClips, stuecke: stuecke)
        // Dieselbe Rundung wie beim Export (wirft „keine Stücke“, wenn nichts brauchbar gedreht ist).
        let roh = try Schnittplan(ohneMarker)
        let dauer = roh.dauerBilder
        func schnittBild(_ index: Int) -> Int {
            index < roh.stuecke.count ? roh.stuecke[index].platz : dauer
        }

        // 2. Marker auf der Timeline: Teil-Anfang, FEHLT, B-ROLL, Plan-Marker.
        var wuensche: [MarkerWunsch] = []
        for platz in plaetze {
            let ziel: Int
            if let index = platz.stueck, let take = platz.take {
                let stueck = roh.stuecke[index]
                wuensche.append(MarkerWunsch(name: platz.name, art: .teil, bild: stueck.platz, fest: true))
                for buchstabe in platz.fehlendeKameras {
                    wuensche.append(MarkerWunsch(
                        name: kameraFehltName(buchstabe, titel: platz.teil.titel), art: .kamera,
                        bild: stueck.platz, fest: false))
                }
                for buchstabe in platz.kamerasOhneUhr {
                    wuensche.append(MarkerWunsch(
                        name: ohneUhrName(buchstabe), art: .kamera, bild: stueck.platz, fest: false))
                }
                for marker in platz.teil.marker {
                    var bild = stueck.platz
                    if let stelle = marker.stelleMs {
                        // Stelle ab Beginn des Takes (ohne Zugabe), höchstens bis zum letzten Bild des Stücks.
                        let imClip = Bilder.aus(ms: take.vonMs - platz.clipStartDrehMs + stelle, bildrate: rate)
                        bild = min(max(stueck.platz + imClip - stueck.quelleVon, stueck.platz),
                                   stueck.platz + stueck.laenge - 1)
                    }
                    wuensche.append(MarkerWunsch(name: marker.text, art: .planMarker, bild: bild, fest: false))
                }
                continue
            } else if platz.teil.art == .bRoll {
                // B-Roll: am letzten Bild des Teils davor (dort kommt die B-Roll hinein).
                ziel = max(0, schnittBild(platz.schnitt) - 1)
                wuensche.append(MarkerWunsch(
                    name: "B-ROLL: " + platz.teil.titel, art: .planMarker, bild: ziel, fest: false))
            } else {
                // Kein bester Take: an der Schnittstelle (am Ende: letztes Bild).
                ziel = min(schnittBild(platz.schnitt), dauer - 1)
                wuensche.append(MarkerWunsch(name: "FEHLT: " + platz.teil.titel, art: .fehlt, bild: ziel, fest: false))
            }
            for marker in platz.teil.marker {
                wuensche.append(MarkerWunsch(name: marker.text, art: .planMarker, bild: ziel, fest: false))
            }
        }

        // 3. Marker im Clip: Merken (nur in einem verwendeten Stück), Ton-Marke (in jedem verwendeten Clip der Regie
        //    und in jedem Clip einer Kamera, der die Stelle enthält), „Uhr ungenau“ am Stück der Kamera.
        let verwendet = Set(roh.stuecke.map { $0.clip })
        var clipMarker: [SchnittMarker] = []
        var belegt = Set<Int>()
        func sichtbar(clip: String, bild: Int) -> [GeplantesStueck] {
            roh.stuecke.filter { $0.clip == clip && $0.quelleVon <= bild && bild < $0.quelleBis }
        }
        let reihenfolge = drehs.enumerated()
            .sorted { ($0.element.dreh.nummer, $0.offset) < ($1.element.dreh.nummer, $1.offset) }
            .map { $0.element }
        for art in [EreignisArt.merken, EreignisArt.tonMarke] {
            for d in reihenfolge {
                let ereignisse = gueltigeEreignisse(d)
                let anfaenge = ereignisse.filter { $0.art == .aufnahmeStart }.map { $0.zeitMs }
                for e in ereignisse where e.art == art {
                    let nummer = anfaenge.lastIndex(where: { $0 <= e.zeitMs }).map { $0 + 1 } ?? 1
                    if let clip = datei(dreh: d.dreh.id, nummer: nummer), verwendet.contains(clip.dateiname) {
                        // Stelle im Clip: Dreh-Zeit des Ereignisses minus Dreh-Zeit des ersten Bildes des Clips.
                        let start = clip.startDrehMs ?? (anfaenge.last(where: { $0 <= e.zeitMs }) ?? 0)
                        let echteStelle = e.zeitMs - start
                        let stelle = art == .tonMarke
                            ? max(echteStelle, tonMarkeFruehestensMs(bildrate: rate))
                            : echteStelle
                        let bild = Bilder.aus(ms: stelle, bildrate: rate)
                        if bild >= 0, bild < Bilder.ganze(ms: clip.dauerMs, bildrate: rate) {
                            let zuSehen = sichtbar(clip: clip.dateiname, bild: bild)
                            if art == .tonMarke || !zuSehen.isEmpty {
                                for stueck in zuSehen { belegt.insert(stueck.platz + bild - stueck.quelleVon) }
                                // Eine Ton-Marke, die auf das früheste Bild rücken musste, trägt den Zusatz (FP3 G5).
                                let markeName = art == .merken ? merkenName : tonMarkeBenannt(verschoben: stelle != echteStelle)
                                clipMarker.append(SchnittMarker(
                                    stelleMs: stelle, name: markeName,
                                    art: art == .merken ? .merken : .tonMarke, clip: clip.dateiname))
                            }
                        }
                    }
                    // Ton-Marke auch in den Clips der Kameras, an der Stelle aus der Dreh-Zeit.
                    guard art == .tonMarke, let zeit = zeiten[d.dreh.id] else { continue }
                    let clipsDerKameras = kameraClips(dreh: d.dreh.id).values.flatMap { $0 }
                        .sorted { $0.dateiname < $1.dateiname }
                    for kameraClip in clipsDerKameras {
                        guard case .ganz(let lage) = zeit.stelle(clip: kameraClip, vonMs: e.zeitMs, bisMs: e.zeitMs)
                        else { continue }
                        // Wie bei der Regie: frühestens `tonMarkeFruehestensBilder` Bilder nach dem Anfang des Clips (G2).
                        let stelle = max(lage.vonImClipMs, tonMarkeFruehestensMs(bildrate: rate))
                        let bild = Bilder.aus(ms: stelle, bildrate: rate)
                        guard bild >= 0, bild < Bilder.ganze(ms: kameraClip.dauerMs, bildrate: rate) else { continue }
                        for stueck in sichtbar(clip: kameraClip.dateiname, bild: bild) {
                            belegt.insert(stueck.platz + bild - stueck.quelleVon)
                        }
                        clipMarker.append(SchnittMarker(
                            stelleMs: stelle, name: tonMarkeBenannt(verschoben: stelle != lage.vonImClipMs),
                            art: .tonMarke, clip: kameraClip.dateiname))
                    }
                }
            }
        }

        for eintrag in uhrMarker {
            let bild = Bilder.aus(ms: eintrag.stelleMs, bildrate: rate)
            for stueck in sichtbar(clip: eintrag.clip ?? "", bild: bild) {
                belegt.insert(stueck.platz + bild - stueck.quelleVon)
            }
            clipMarker.append(eintrag)
        }

        // 4. Je Bild höchstens ein Marker: Timeline-Marker rücken auf das nächste freie Bild.
        let bilder = verteilen(wuensche, dauer: dauer, belegt: belegt)
        var marker: [SchnittMarker] = []
        for (wunsch, bild) in zip(wuensche, bilder) {
            marker.append(SchnittMarker(stelleMs: Bilder.ms(bild: bild, bildrate: rate), name: wunsch.name, art: wunsch.art))
        }
        marker.append(contentsOf: clipMarker)

        var liste = ohneMarker
        liste.marker = marker
        return (liste, auswahl.ausgelassen)
    }

    /// Ereignisse wie bei den Takes: ohne Kopplung, nach Zeit, ohne Rückgängig-Aufgehobenes.
    /// Eine Stelle für diese Regel: `TakeAbleitung.gueltig` (zählt auch nur das Regie-Gerät, FP2 M8).
    static func gueltigeEreignisse(_ d: DrehMitEreignissen) -> [Ereignis] {
        TakeAbleitung.gueltig(d.ereignisse)
    }

    /// Verteilt Timeline-Marker so, dass auf jedem Bild höchstens einer liegt (Resolve zeigt je Bild nur einen).
    /// Feste Marker bleiben; die anderen nehmen in ihrer Reihenfolge das nächste freie Bild ab dem Wunsch-Bild.
    /// Wollen n Marker auf dasselbe Bild und reicht der Platz bis zum Ende nicht, beginnen sie bei `dauer − n`.
    /// `belegt`: Bilder, auf denen schon ein Marker aus einem Clip zu sehen ist.
    static func verteilen(_ wuensche: [MarkerWunsch], dauer: Int, belegt start: Set<Int>) -> [Int] {
        var belegt = start
        var ergebnis = wuensche.map { $0.bild }
        for (index, wunsch) in wuensche.enumerated() where wunsch.fest {
            belegt.insert(wunsch.bild)
            ergebnis[index] = wunsch.bild
        }
        var anzahl: [Int: Int] = [:]
        for wunsch in wuensche where !wunsch.fest { anzahl[wunsch.bild, default: 0] += 1 }
        var weiter: [Int: Int] = [:]
        for (index, wunsch) in wuensche.enumerated() where !wunsch.fest {
            let ziel = wunsch.bild
            let ab = weiter[ziel] ?? max(0, min(ziel, dauer - (anzahl[ziel] ?? 1)))
            var gefunden: Int?
            var bild = ab
            while bild < dauer {
                if !belegt.contains(bild) {
                    gefunden = bild
                    break
                }
                bild += 1
            }
            if gefunden == nil {
                bild = min(ab, dauer) - 1
                while bild >= 0 {
                    if !belegt.contains(bild) {
                        gefunden = bild
                        break
                    }
                    bild -= 1
                }
            }
            let platz = gefunden ?? ziel
            belegt.insert(platz)
            weiter[ziel] = platz + 1
            ergebnis[index] = platz
        }
        return ergebnis
    }

    // MARK: - Mappe

    /// Die ganze Mappe: Schnitt-Datei, erwartet.json, LIESMICH.txt, Wörter je Clip.
    /// `fehlendeDateien`: Clips, die der Aufrufer nicht gefunden hat. Sie und Clips mit falschem Namen oder unter einem
    /// Bild bleiben draußen und stehen in `UebergabeMappe.ausgelassen` (FP3 M5); die Mappe entsteht trotzdem.
    public static func mappe(
        _ eingabe: UebergabeEingabe, fehlendeDateien: Set<String> = [], zeitzone: TimeZone = Takt.standardZeitzone
    ) throws -> UebergabeMappe {
        let ergebnis = try schnittlisteMitBericht(eingabe, fehlendeDateien: fehlendeDateien, zeitzone: zeitzone)
        let liste = ergebnis.liste
        guard let drehTag = Uebergabe.tag(eingabe, zeitzone: zeitzone) else { throw ExportFehler.keineClips }
        let kuerzel = eingabe.videoKuerzel
        let ordner = ordnerName(videoKuerzel: kuerzel, tag: drehTag)
        let ausgabe = try Export.dateien(liste)
        let fcpxml = fcpxmlDatei(videoKuerzel: kuerzel)

        // Clips der Regie: die Buchstaben der Regie in den Drehs (bei einem Gerät alle Clips).
        let brauchbar = brauchbareClips(eingabe, fehlendeDateien: fehlendeDateien).clips
        let regie = Set(try regieBuchstaben(drehZeiten(eingabe.drehsMitEreignissen, clips: brauchbar)).values)
        let regieClips = liste.clips.filter { regie.contains($0.geraet) }.map(\.dateiname)
        let kameras = Set(liste.clips.map(\.geraet)).subtracting(regie).sorted { $0.rawValue < $1.rawValue }
        let text = liesMich(
            ordner: ordner, fcpxml: fcpxml, kameras: kameras, ton: regie.count == 1 ? regie.first : nil,
            ausgelassen: ergebnis.ausgelassen)
        var dateien = [
            UebergabeDatei(pfad: fcpxml, inhalt: Data(ausgabe.fcpxml.utf8)),
            UebergabeDatei(pfad: erwartetDatei, inhalt: ausgabe.erwartet),
            UebergabeDatei(pfad: liesMichDatei, inhalt: Data(text.utf8)),
        ]
        var clipId: [String: Kennung] = [:]
        for clip in eingabe.clips { clipId[clip.dateiname] = clip.id }
        for clip in liste.clips {
            let transkript = eingabe.transkripte.first { $0.clipId == clipId[clip.dateiname] }
            let wort = WortDatei(clip: clip.dateiname, sprache: transkript?.sprache, woerter: transkript?.woerter ?? [])
            dateien.append(UebergabeDatei(pfad: wortDatei(clip: clip.dateiname), inhalt: try Kodierung.schreiben(wort)))
        }
        return UebergabeMappe(
            ordner: ordner, schnittliste: liste, dateien: dateien, clips: regieClips,
            teile: liste.stuecke.filter { $0.spur == 1 }.count,
            fehlendeTeile: liste.marker.filter { $0.art == .fehlt }.count,
            ausgelassen: ergebnis.ausgelassen)
    }

    /// LIESMICH.txt: drei Sätze; mit Kameras ein vierter (Ordner zusammenführen, Spuren, Ton); wurden Clips
    /// ausgelassen, nennt eine letzte Zeile sie.
    public static func liesMich(
        ordner: String, fcpxml: String, kameras: [KameraBuchstabe] = [], ton: KameraBuchstabe? = nil,
        ausgelassen: [AusgelasseneDatei] = []
    ) -> String {
        var text = "Kopiere den Ordner \(ordner) ganz auf den PC.\n"
            + "Importiere in DaVinci Resolve \(fcpxml) über Datei › Importieren › Timeline (File › Import › Timeline); "
            + "die Clips liegen daneben.\n"
            + "Lege die Sony-Datei so an, dass ihr Piep genau auf dem Marker „\(tonMarkeName)“ im iPhone-Clip liegt.\n"
        if !kameras.isEmpty {
            let namen = kameras.map(\.rawValue).joined(separator: ", ")
            let hoerbar = ton.map { "nur der Ton von \($0.rawValue) ist an" } ?? "nur der Ton der Regie ist an"
            text += "Hole vorher die Clips der Kameras \(namen) aus ihren gleichnamigen Ordnern mit "
                + "node pc/uebergabe_sammeln.mjs in diesen Ordner; oben liegt die gewählte Kamera, \(hoerbar) "
                + "(ist in Resolve doch aller Ton an, schalte die anderen Spuren stumm).\n"
        }
        if !ausgelassen.isEmpty { text += AusgelasseneDatei.bericht(ausgelassen) + "\n" }
        return text
    }

    // MARK: - Nichts Fremdes überschreiben

    /// Liegt ein Clip unter seinem Namen schon am Ziel (aus einem abgebrochenen Lauf), darf ihn der Clip von der Quelle
    /// ersetzen, wenn die Datei im Ziel gleich groß oder kleiner ist: gleich groß = derselbe Clip aus einem früheren
    /// Lauf, kleiner = nicht fertig kopiert (FP3 G5). Ist sie größer, ist es eine fremde Datei: die Übergabe bricht mit
    /// ihrem Namen ab und lässt sie unberührt (FP2 M7). Die App und `drehkern-export` rufen das vor jedem Ersetzen auf.
    public static func pruefeErsetzen(name: String, bytesQuelle: Int64, bytesZiel: Int64) throws {
        guard bytesZiel <= bytesQuelle else { throw ExportFehler.dateiFremd(name) }
    }

    // MARK: - Zahlen und Platz

    /// Zahlen für die Oberfläche. `clipBytes`: Größe je Clip-Datei (fehlende zählen 0).
    public static func zahlen(_ mappe: UebergabeMappe, clipBytes: [String: Int64]) -> UebergabeZahlen {
        let bytes = mappe.clips.reduce(mappe.textBytes) { $0 + (clipBytes[$1] ?? 0) }
        return UebergabeZahlen(
            teile: mappe.teile, fehlendeTeile: mappe.fehlendeTeile, clips: mappe.clips.count,
            bytes: bytes, groesse: groesseText(bytes))
    }

    /// So viel freier Platz muss vorher da sein. Verschobene Clips (gleiches Laufwerk) brauchen keinen neuen Platz.
    public static func platzNoetig(_ mappe: UebergabeMappe, clipBytes: [String: Int64], verschieben: Bool) -> Int64 {
        let clips = verschieben ? 0 : mappe.clips.reduce(Int64(0)) { $0 + (clipBytes[$1] ?? 0) }
        return mappe.textBytes + clips + reserveBytes
    }

    /// Größe zum Anzeigen (1000er-Schritte wie iOS): „840 KB“, „37 MB“, „2,4 GB“.
    public static func groesseText(_ bytes: Int64) -> String {
        if bytes >= 1_000_000_000 {
            let zehntel = (bytes + 50_000_000) / 100_000_000
            return "\(zehntel / 10),\(zehntel % 10) GB"
        }
        if bytes >= 1_000_000 { return "\((bytes + 500_000) / 1_000_000) MB" }
        return "\((max(bytes, 0) + 999) / 1000) KB"
    }
}

/// Inhalt einer Datei in `wort/`: die Wörter eines Clips mit Zeiten (ms ab Beginn des Clips).
public struct WortDatei: Codable, Hashable, Sendable {
    public var clip: String
    /// nil, wenn es zu diesem Clip kein Transkript gibt.
    public var sprache: String?
    public var woerter: [Wort]

    public init(clip: String, sprache: String?, woerter: [Wort]) {
        self.clip = clip
        self.sprache = sprache
        self.woerter = woerter
    }
}
