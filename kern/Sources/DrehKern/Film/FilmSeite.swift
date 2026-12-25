import Foundation

// Auftrag FP: der gemeinsame Film-Bildschirm. Oben der Schalter Dreh | Schnitt; beim Umschalten bleiben Bild und Zeiger an derselben
// Stelle. Die Dreh-Seite von oben nach unten (Auftrag DR, `plan/soll_dreh`): Bild, Timeline, Info-Zone, Text, Leiste; wo genau, sagt
// `DrehAufteilung`. Hier stehen alle Regeln dazu (die Seite rechnet nichts): was gewählt ist (`FilmSitzung`), was die Seite daraus
// zeigt (`FilmSeite.bauen`), was bei einem Fehler zu tun ist (`FilmProblem`) und wie eine Stelle im Plan zu einer Stelle im Film wird
// (`FilmBruecke`).
// Ohne Plan (Nachtrag 24.12., Punkt 3) benutzt die Seite dieselben Bausteine: der Name des Videos, seine Stichworte und die
// Reihe der Stücke, die beim Drehen wächst.

// MARK: - Sitzung

/// Was auf der Film-Seite gerade gewählt ist: Dreh oder Schnitt, die Aufnahme-Spanne, der Zeiger, ob der Film angesehen wird, und was
/// zuletzt aufgenommen wurde. Ein Wert-Typ: Die Seite hält ihn und ruft die Gesten auf; jede Geste ist hier eine Regel.
public struct FilmSitzung: Hashable, Sendable {
    public var modus: FilmModus
    /// Was die nächste Aufnahme dreht; nil ohne Plan.
    public private(set) var spanne: AufnahmeSpanne?
    /// Der Zeiger in der Zeit des Plans (wie `SpannenRaster`). Ohne Film am Zeiger steht er am Anfang der Spanne.
    public private(set) var zeigerMs: Int
    /// Der Nutzer sieht den Film an (Zeiger gezogen oder Abspielen), nicht das Live-Bild.
    public private(set) var siehtFilm: Bool
    /// Die Spanne, die zuletzt aufgenommen wurde (für „Nochmal“ und „Abspielen“ nach dem Stopp); nil, sobald etwas anderes gewählt wird.
    public private(set) var letzte: AufnahmeSpanne?
    /// Die laufende Aufnahme dreht nur Bereiche nach, die schon gedreht waren: Nach dem Stopp bleibt die Spanne dort.
    public private(set) var nachdreh: Bool
    /// Aufnahme wurde getippt, während die Kamera noch startet: Sie beginnt, sobald die Kamera bereit ist.
    public private(set) var vorgemerkt: Bool
    /// Ohne Plan: das Stück der Reihe, das angesehen wird; nil = keins.
    public private(set) var stueck: Kennung?

    /// Die Sitzung beim Öffnen: Die Spanne ist der erste Bereich, dem noch ein ganzer Take fehlt; der Zeiger steht an seinem Anfang.
    public init(plan: Plan?, tempo: Int?, stand: FilmTakeStand, modus: FilmModus = .dreh) {
        self.modus = modus
        let anfang = AufnahmeSpanne.anfang(plan: plan, tempo: tempo, stand: stand)
        spanne = anfang
        zeigerMs = anfang?.vonMs ?? 0
        siehtFilm = false
        letzte = nil
        nachdreh = false
        vorgemerkt = false
        stueck = nil
    }

    // MARK: Gesten in der Timeline

    /// Ein Tipp auf ein Element der Timeline wählt den Bereich der nächsten Aufnahme; weitere Tipps lassen ihn wachsen
    /// (`AufnahmeSpanne.antippen`). Das Bild zeigt wieder die Kamera, der Zeiger steht am Anfang der Spanne.
    public mutating func antippen(_ id: Kennung) {
        guard var neu = spanne else { return }
        neu.antippen(id)
        spanneWaehlen(neu)
    }

    /// Einer der beiden Striche wird gezogen und losgelassen (`AufnahmeSpanne.strichZiehen`).
    public mutating func strichZiehen(_ strich: SpannenStrich, zuMs ms: Int) {
        guard var neu = spanne else { return }
        neu.strichZiehen(strich, zuMs: ms)
        spanneWaehlen(neu)
    }

    private mutating func spanneWaehlen(_ neu: AufnahmeSpanne) {
        spanne = neu
        zeigerMs = neu.vonMs
        siehtFilm = false
        letzte = nil
    }

    /// Der Zeiger wird gezogen: Das heißt ansehen (Rückmeldung 24.12.). Die Spanne bleibt, wie sie ist.
    public mutating func zeigerZiehen(zuMs ms: Int) {
        let ende = spanne?.raster.einheiten.last?.bisMs ?? ms
        zeigerMs = min(max(0, ms), max(0, ende))
        siehtFilm = true
    }

    /// Abspielen: Liegt am Zeiger kein Film, aber wurde gerade etwas aufgenommen, springt der Zeiger an dessen Anfang.
    public mutating func abspielen(filmAmZeiger: Bool) {
        if !filmAmZeiger, let letzte { zeigerMs = letzte.vonMs }
        siehtFilm = true
    }

    /// Zurück zum Live-Bild: Der Zeiger steht wieder am Anfang der Spanne.
    public mutating func zurKamera() {
        siehtFilm = false
        if let spanne { zeigerMs = spanne.vonMs }
    }

    // MARK: Aufnahme

    /// Die Aufnahme beginnt: Sie dreht genau die Spanne, ab dem Zeiger (er springt an ihren Anfang). Liefert, was an die Steuerung geht
    /// (`DrehSteuerung.spanneSetzen`); nil ohne Plan.
    @discardableResult
    public mutating func aufnahmeBeginnt(stand: FilmTakeStand) -> SpannenStart? {
        vorgemerkt = false
        siehtFilm = false
        stueck = nil
        letzte = nil
        guard let spanne else {
            nachdreh = false
            return nil
        }
        var neu = spanne
        neu.abZeiger(zeigerMs)
        self.spanne = neu
        nachdreh = neu.ersterOffener(stand: stand) == nil
        zeigerMs = neu.vonMs
        return neu.start
    }

    /// Bis wohin Abspielen läuft: Steht der Zeiger in der eben gedrehten oder in der gewählten Spanne, bis an deren Ende (man sieht
    /// genau das); sonst bis zum Schluss (nil).
    public var spielBisMs: Int? {
        for s in [letzte, spanne].compactMap({ $0 }) where zeigerMs >= s.vonMs && zeigerMs < s.bisMs {
            return s.bisMs
        }
        return nil
    }

    /// Abspielen hört auf. Am Ende (`spielBisMs` erreicht): zurück zum Live-Bild, der Zeiger steht wieder am Anfang der Spanne, damit die
    /// nächste Aufnahme sie ganz dreht. Angehalten: Das Bild bleibt stehen, dort beginnt die nächste Aufnahme.
    public mutating func abspielenEndet(beiMs ms: Int) {
        if let bis = spielBisMs, ms >= bis {
            zurKamera()
        } else {
            zeigerZiehen(zuMs: ms)
        }
    }

    /// Nach dem Stopp: Die eben gedrehte Spanne wird `letzte`. War es eine erste Aufnahme, rückt die Spanne zum nächsten offenen Bereich
    /// (`AufnahmeSpanne.nachStopp`); war es ein Nachdreh, bleibt sie, damit man das Neue gleich ansehen (und im Schnitt finden) kann.
    public mutating func nachStopp(stand: FilmTakeStand) {
        vorgemerkt = false
        guard var neu = spanne else { return }
        letzte = neu
        neu.nachStopp(stand: stand, nachdreh: nachdreh)
        spanne = neu
        zeigerMs = neu.vonMs
        siehtFilm = false
        nachdreh = false
    }

    /// „Nochmal“ nach dem Stopp: Die zuletzt gedrehte Spanne wird wieder gewählt und neu aufgenommen. nil, wenn es keine gibt.
    public mutating func nochmal(stand: FilmTakeStand) -> SpannenStart? {
        guard let letzte else { return nil }
        spanne = letzte
        zeigerMs = letzte.vonMs
        return aufnahmeBeginnt(stand: stand)
    }

    /// Aufnahme wurde getippt, während die Kamera noch startet.
    public mutating func vormerken() { vorgemerkt = true }

    /// Die Vormerkung fällt weg (die Kamera kam nicht).
    public mutating func vormerkungAufheben() { vorgemerkt = false }

    // MARK: Sonst

    /// Dreh oder Schnitt: Zeiger und Spanne bleiben, wo sie sind.
    public mutating func modusWechseln(_ neu: FilmModus) { modus = neu }

    /// Auftrag DR: Ein Take aus der Liste wird angesehen. Steht der Zeiger nicht schon in seinem Bereich, springt er an dessen Anfang.
    public mutating func takeAnsehen(bereich: Kennung) {
        if let raster = spanne?.raster, let stellen = raster.stellen(von: bereich) {
            let von = raster.einheiten[stellen.lowerBound].vonMs
            let bis = raster.einheiten[stellen.upperBound].bisMs
            if zeigerMs < von || zeigerMs >= bis { zeigerMs = von }
        }
        siehtFilm = true
    }

    /// Ohne Plan: Ein Stück der Reihe antippen wählt es und heißt ansehen; der Zeiger steht an seinem Anfang.
    public mutating func stueckAntippen(_ id: Kennung, stuecke: [FilmFreiStueck]) {
        stueck = id
        if let lage = FilmLosReihe(stuecke).lage(id) { zeigerMs = lage.vonMs }
        siehtFilm = true
    }

    /// Ohne Plan: Ein Stück ist gewählt, ohne es anzusehen (nach der Aufnahme das neue; nil = keins). Die nächste Aufnahme kommt dahinter.
    public mutating func stueckWaehlen(_ id: Kennung?) {
        stueck = id
    }

    /// Ohne Plan: Der Zeiger wird gezogen (ansehen). Gewählt ist das Stück darunter; hinter dem letzten keins.
    public mutating func zeigerZiehen(zuMs ms: Int, stuecke: [FilmFreiStueck]) {
        let lage = FilmLosReihe(stuecke)
        zeigerMs = min(max(0, ms), lage.gesamtMs)
        stueck = lage.stueck(beiMs: zeigerMs)?.id
        siehtFilm = true
    }

    /// Der Bereich unter dem Zeiger (der kleinste Bereich der Einheit an dieser Stelle); nil ohne Plan.
    public var bereichAmZeiger: Kennung? {
        spanne?.raster.einheit(beiMs: zeigerMs)?.bereichId
    }
}

extension SpannenRaster {
    /// Die Einheit an einer Stelle des Plans; hinter dem Ende die letzte, vor dem Anfang die erste. nil ohne Einheiten.
    public func einheit(beiMs ms: Int) -> SpannenEinheit? {
        einheiten.first { ms < $0.bisMs } ?? einheiten.last
    }

    /// Die Einheit eines Satzes einer Szene (oder eines Bereichs ohne Text, `satz` nil); nil, wenn es sie nicht gibt.
    public func einheit(bereich: Kennung, satz: Int?) -> SpannenEinheit? {
        if let satz, let genau = einheiten.first(where: { ($0.bereichId == bereich || $0.szeneId == bereich) && $0.satz == satz }) {
            return genau
        }
        return einheiten.first { $0.bereichId == bereich || $0.szeneId == bereich }
    }

    /// Auftrag DN: Die Erkennung zählt die Sätze im Bereich, die Seite im Text der Szene. nil, wenn es den Satz nicht gibt.
    public func imText(_ stimme: StimmenStelle) -> StimmenStelle? {
        let saetze = einheiten.filter { $0.bereichId == stimme.bereichId }.compactMap { $0.satz }
        guard saetze.indices.contains(stimme.satz) else { return nil }
        return StimmenStelle(bereichId: stimme.bereichId, satz: saetze[stimme.satz])
    }
}

// MARK: - Was die Seite zeigt

/// Wo die laufende Aufnahme gerade ist (von der Steuerung).
public struct FilmLive: Hashable, Sendable {
    /// Der Bereich unter dem Zeiger der Erkennung (`DrehSteuerung.bereichZeiger`).
    public var bereichId: Kennung?
    /// Der Satz, an dem die Stimme ist (im Text der Szene, ab 0). nil = noch keine Wörter erkannt: Der Zeiger läuft mit der Zeit.
    public var satz: Int?
    /// So lange läuft die Aufnahme schon.
    public var gelaufenMs: Int
    /// Auftrag TL: Zählt mit jedem „Nochmal“ hoch; dann läuft der Zeiger auch im selben Satz wieder von vorn.
    public var anlauf: Int

    public init(bereichId: Kennung?, satz: Int?, gelaufenMs: Int, anlauf: Int = 0) {
        self.bereichId = bereichId
        self.satz = satz
        self.gelaufenMs = gelaufenMs
        self.anlauf = anlauf
    }
}

/// Wie weit die Kamera ist.
public enum FilmKameraLage: String, Hashable, Sendable, CaseIterable {
    /// Sie startet gerade (man sieht es am Bild und am Knopf).
    case startet
    case bereit
    /// Sie kam nicht (dazu steht ein `FilmProblem`).
    case fehlt
}

/// Wie der große Knopf unten in der Mitte aussieht. Er ist nie tot: Während die Kamera startet, merkt er sich den Tipp.
public enum FilmMitte: String, Hashable, Sendable, CaseIterable {
    /// Aufnahme: der rote Kreis.
    case aufnahme
    /// Die Kamera startet: der Kreis mit einem kleinen Kreisel; ein Tipp merkt die Aufnahme vor.
    case kameraStartet
    /// Aufnahme ist vorgemerkt: Sie beginnt, sobald die Kamera bereit ist (ein zweiter Tipp nimmt sie zurück).
    case vorgemerkt
    /// Stopp: das rote Quadrat, an derselben Stelle.
    case stopp
}

/// Ein Stück der Reihe unten (Timeline): ein Kapitel, eine Szene, ein Abschnitt, oder ohne Plan eine Aufnahme.
public struct FilmReiheStueck: Hashable, Sendable {
    public var id: Kennung
    public var ebene: PlanEbene
    /// „Wo stehen wir“, ohne Plan „Stück 3“.
    public var name: String
    /// „2.1“, „b“, ohne Plan „3“.
    public var kurz: String
    public var vonMs: Int
    public var bisMs: Int
    /// Ton 1–5 des Kapitels (ohne Plan 1).
    public var farbe: Int
    /// Ein ganzer Take gilt (alle kleinsten Bereiche darin).
    public var gedreht: Bool
    /// Es liegt ganz in der Spanne (ohne Plan: es wird angesehen).
    public var gewaehlt: Bool
    /// Auftrag TL: Es gibt schon einen Take darin, aber es ist noch nicht fertig (oranger Punkt).
    public var angefangen: Bool = false
}

/// Die Timeline: von oben Kapitel, Szenen und, wenn es welche gibt, Abschnitte; ohne Plan eine Zeile mit den Stücken.
public struct FilmReihe: Hashable, Sendable {
    public var zeilen: [[FilmReiheStueck]]
    public var gesamtMs: Int
    /// Die beiden Striche; nil ohne Plan.
    public var spanneVonMs: Int?
    public var spanneBisMs: Int?
    /// Auftrag TL: die ganze Spanne mit ihrem Raster: Beim Ziehen eines Strichs rastet die Timeline damit selbst ein und meldet erst das
    /// Ergebnis; nil ohne Plan.
    public var spanne: AufnahmeSpanne?
    /// Wo der Zeiger steht (während der Aufnahme folgt er der Stimme).
    public var zeigerMs: Int
    /// Auftrag TL: Die Kamera nimmt auf: Bis hierher (Ende des Satzes) läuft der Zeiger von selbst weiter, bis die Stimme den nächsten
    /// Satz meldet; nil = er steht.
    public var laeuftBisMs: Int?
    /// Der wievielte Anlauf das ist (`FilmLive.anlauf`).
    public var anlauf: Int = 0
    /// Auftrag SL: Ohne Plan steht „Neu“ am Ende der Reihe wie ein leeres Stück (ab `gesamtMs`); nicht während der Aufnahme.
    public var neu: Bool = false
    /// „Neu“ ist gewählt: Die nächste Aufnahme kommt ans Ende (Live-Bild, kein Stück gewählt; der Zeiger steht dann bei `gesamtMs`).
    public var neuGewaehlt: Bool = false

    public var istLeer: Bool { zeilen.allSatisfy { $0.isEmpty } }

    /// Auftrag DR: der Ton des Kapitels am Zeiger (die Kreise der Info-Zone und der Titelkarte tragen ihn); ohne Plan 1.
    public var tonAmZeiger: Int {
        let kapitel = zeilen.first ?? []
        return (kapitel.last { $0.vonMs <= zeigerMs } ?? kapitel.first)?.farbe ?? 1
    }

    /// RG3: die Stücke lesbar für den Rundgang-Test, auch die außerhalb des sichtbaren Ausschnitts (die Timeline zeichnet nur, was
    /// zu sehen ist): „Stücke 3 · gewählt 1,2,3 · gedreht 3“. Stücke sind die Szenen, ohne Plan die Aufnahmen; Kapitel und Abschnitte
    /// zählen nicht. „gewählt“ nennt die Stellen ab 1 (mit Plan: ganz in der Spanne; ohne Plan: das angesehene Stück), sonst „keins“.
    public var stueckWort: String {
        let stuecke = zeilen.first { $0.first?.ebene == .szene } ?? []
        let gewaehlt = stuecke.indices.filter { stuecke[$0].gewaehlt }.map { String($0 + 1) }
        let gedreht = stuecke.filter { $0.gedreht }.count
        let wahl = gewaehlt.isEmpty ? "keins" : gewaehlt.joined(separator: ",")
        return "Stücke \(stuecke.count) · gewählt " + wahl + " · gedreht \(gedreht)"
    }
}

/// Ein Stück ohne Plan: eine Aufnahme, die eine eigene Stelle wird (OP baut daraus den Plan).
public struct FilmFreiStueck: Hashable, Sendable {
    public var id: Kennung
    public var dauerMs: Int
    /// Der Name im Plan („Stück 3“, „Einstieg“); leer = „Stück n“ nach der Stelle.
    public var titel: String

    public init(id: Kennung, dauerMs: Int, titel: String = "") {
        self.id = id
        self.dauerMs = dauerMs
        self.titel = titel
    }
}

/// Auftrag FP2: Wo die Stücke ohne Plan auf der Timeline liegen (hintereinander, je so lang wie ihr Take, mindestens 1 ms) und was
/// daraus folgt: das Stück an einer Stelle und wohin ein gezogenes Stück fällt. Jede Rechnung dazu steht nur hier.
public struct FilmLosReihe: Hashable, Sendable {
    public struct Lage: Hashable, Sendable {
        public var id: Kennung
        public var vonMs: Int
        public var bisMs: Int
        public var mitteMs: Int { vonMs + (bisMs - vonMs) / 2 }
    }

    public let lagen: [Lage]

    public init(_ stuecke: [FilmFreiStueck]) {
        var ms = 0
        var liste: [Lage] = []
        for s in stuecke {
            let dauer = max(1, s.dauerMs)
            liste.append(Lage(id: s.id, vonMs: ms, bisMs: ms + dauer))
            ms += dauer
        }
        lagen = liste
    }

    public var gesamtMs: Int { lagen.last?.bisMs ?? 0 }

    public func lage(_ id: Kennung) -> Lage? { lagen.first { $0.id == id } }

    /// Das Stück an einer Stelle und wie weit die Stelle darin liegt; nil vor dem Anfang und ab dem Ende (dort kommt das nächste neue).
    public func stueck(beiMs ms: Int) -> (id: Kennung, imStueckMs: Int)? {
        guard let l = lagen.first(where: { ms >= $0.vonMs && ms < $0.bisMs }) else { return nil }
        return (l.id, ms - l.vonMs)
    }

    /// Wohin ein gezogenes Stück fällt, dessen Mitte gerade bei `mitteMs` steht: die Stelle unter den übrigen Stücken (ab 0, wie
    /// `Losfilmen.verschieben`), also wie viele der übrigen mit ihrer Mitte davor liegen.
    public func zielStelle(_ id: Kennung, mitteMs ms: Int) -> Int {
        lagen.filter { $0.id != id && $0.mitteMs < ms }.count
    }
}

/// Wo „Abspielen“ beginnt: in diesem Take ab dieser Stelle (ms ab seinem Anfang).
public struct FilmSpielStelle: Hashable, Sendable {
    public var take: Take
    public var abMs: Int
}

/// Der Text unter dem Bild: die Zeilen der Szene, die dran ist, der Satz der Stimme und die rote gestrichelte Linie.
public struct FilmText: Hashable, Sendable {
    public var szeneId: Kennung
    /// Die Sätze (Ablesen) oder die Stichworte (Frei).
    public var zeilen: [String]
    public var stichworte: Bool
    /// Der Satz, an dem die Stimme ist (oder an dem die Aufnahme beginnt); nil = keiner hervorgehoben.
    public var aktiv: Int?
    /// Hinter dieser Zeile steht die rote gestrichelte Linie (bis hierher geht die Aufnahme), ohne Wort; nil = nicht in dieser Szene.
    public var linieNach: Int?
}

/// Eine Kamera in der Wahl am Bild: der Buchstabe und ein kleiner Farbpunkt für ihren Stand.
public struct FilmKameraPunkt: Hashable, Sendable {
    public var buchstabe: KameraBuchstabe
    /// „A“.
    public var text: String
    public var stand: AufnahmeKameraStand
    /// Ihr Bild ist zu sehen.
    public var gewaehlt: Bool
}

/// Alles, was die Seite braucht, um zu zeigen, was ist.
public struct FilmSeitenEingabe: Sendable {
    public var plan: Plan?
    public var video: Video
    public var tempo: Int?
    public var stand: FilmTakeStand
    public var sitzung: FilmSitzung
    /// Der Zustand der Steuerung; nil = noch kein Dreh auf dieser Seite.
    public var phase: SteuerungsPhase?
    public var live: FilmLive?
    public var kamera: FilmKameraLage
    public var problem: FilmProblem?
    /// Die Kameras des Drehs (ein iPhone allein: eins).
    public var geraete: [AufnahmeGeraet]
    /// Die Kamera, deren Bild gezeigt wird; nil = die erste.
    public var bildKamera: KameraBuchstabe?
    /// Die Kameras, deren Film am Zeiger schon da ist.
    public var filmDa: Set<KameraBuchstabe>
    public var spielt: Bool
    /// Der Schalter Ablesen/Frei am Text; nil = wie am Teil angegeben.
    public var textModus: DrehTextModus?
    public var orte: [Ort]
    /// Ohne Plan: die Stücke in der Reihenfolge der Aufnahme.
    public var freiStuecke: [FilmFreiStueck]
    /// Ohne Plan: Stichworte, die der Nutzer mit dem Stift notiert hat (dann erscheint die Text-Zone).
    public var freiStichworte: [String]
    /// Auftrag DR: der Take, der gerade im Bild liegt (seine Nummer); nil = der, den die Seite von selbst zeigt.
    public var takeImBild: Int?

    public init(plan: Plan?, video: Video, tempo: Int?, stand: FilmTakeStand, sitzung: FilmSitzung, phase: SteuerungsPhase? = nil,
                live: FilmLive? = nil, kamera: FilmKameraLage = .bereit, problem: FilmProblem? = nil, geraete: [AufnahmeGeraet] = [],
                bildKamera: KameraBuchstabe? = nil, filmDa: Set<KameraBuchstabe> = [], spielt: Bool = false,
                textModus: DrehTextModus? = nil, orte: [Ort] = [], freiStuecke: [FilmFreiStueck] = [],
                freiStichworte: [String] = [], takeImBild: Int? = nil) {
        self.plan = plan
        self.video = video
        self.tempo = tempo
        self.stand = stand
        self.sitzung = sitzung
        self.phase = phase
        self.live = live
        self.kamera = kamera
        self.problem = problem
        self.geraete = geraete
        self.bildKamera = bildKamera
        self.filmDa = filmDa
        self.spielt = spielt
        self.textModus = textModus
        self.orte = orte
        self.freiStuecke = freiStuecke
        self.freiStichworte = freiStichworte
        self.takeImBild = takeImBild
    }
}

/// Was die Seite zeigt. Die Seite zeichnet nur das.
public struct FilmSeitenStand: Hashable, Sendable {
    public var modus: FilmModus
    /// Die Info-Zone; ohne Plan der Name des Videos und das Stück (`InfoZone.ohnePlan`).
    public var info: InfoZone
    public var bild: FilmBild
    /// Die gezeichnete Titelkarte, wenn am Zeiger noch keine Aufnahme liegt.
    public var titelkarte: Titelkarte?
    /// Der Text; nil = keine Text-Zone (ohne Plan, ohne Text, im Schnitt).
    public var text: FilmText?
    public var reihe: FilmReihe
    public var leiste: FilmLeiste
    public var mitte: FilmMitte
    /// Die Wahl der Kamera am Bild; leer, wenn es nur eine gibt.
    public var kameraWahl: [FilmKameraPunkt]
    /// Warnungen der Kameras (Akku, Speicher, Wärme): nur, wenn es welche gibt.
    public var warnungen: [AufnahmeWarnung]
    public var problem: FilmProblem?
    /// Die Aufnahme läuft (Countdown, Aufnahme, Nachlauf).
    public var aufnahmeLaeuft: Bool
    /// Der Schalter Dreh | Schnitt geht (nicht während der Aufnahme).
    public var schalterFrei: Bool
    /// Der Zustand zum Vorlesen und für den Rundgang-Test (Nachtrag 3 zu FP): „bereit · Stück 4 · Take 1“.
    public var standWort: String
    /// Was hier neu ist, steht in einer eigenen Zeile: nur, wenn es etwas gibt, und nicht während der Aufnahme.
    public var neu: [InfoNeu] { aufnahmeLaeuft ? [] : info.neu }
}

public enum FilmSeite {
    /// Die Seite aus ihrer Eingabe.
    public static func bauen(_ eingabe: FilmSeitenEingabe) -> FilmSeitenStand {
        var e = eingabe
        if e.plan == nil { e.freiStuecke = gefilmte(e.freiStuecke, laufend: FilmLeiste.laeuft(e.phase) ? e.live?.bereichId : nil) }
        let s = e.sitzung
        let laeuft = FilmLeiste.laeuft(e.phase)
        let raster = s.spanne?.raster
        // Der Zeiger: während der Aufnahme an der Stelle der Stimme, sonst wo die Sitzung ihn hat.
        var zeiger = s.zeigerMs
        var laeuftBis: Int?
        if laeuft, let live = e.live, let bereich = live.bereichId, let einheit = raster?.einheit(bereich: bereich, satz: live.satz) {
            let nimmtAuf = e.phase == .aufnahme || e.phase == .nachlauf
            if live.satz == nil, let spanne = s.spanne {
                // Auftrag DN: Ohne erkannte Wörter läuft er mit der Zeit durch die ganze Spanne (vorher blieb er am Ende des ersten Satzes).
                let vorn = spanne.einheiten.first.map { $0.bereichId == einheit.bereichId || $0.szeneId == bereich } ?? false
                let ende = raster?.einheiten.last { $0.bereichId == einheit.bereichId }?.bisMs ?? einheit.bisMs
                zeiger = vorn ? spanne.vonMs : einheit.vonMs
                if nimmtAuf { laeuftBis = max(spanne.bisMs, ende) }
            } else {
                zeiger = einheit.vonMs
                if nimmtAuf { laeuftBis = einheit.bisMs }
            }
        }
        let zeigerBereich = raster?.einheit(beiMs: zeiger)?.bereichId
        let takeAmZeiger: Bool
        if e.plan == nil {
            takeAmZeiger = s.stueck.map { id in e.freiStuecke.contains { $0.id == id } } ?? false
        } else {
            takeAmZeiger = zeigerBereich.map { e.stand.hatTake($0) } ?? false
        }
        let bildKamera = e.bildKamera ?? e.geraete.first?.buchstabe
        let siehtFilm = s.siehtFilm || e.spielt || s.modus == .schnitt
        let bild = FilmBild.bestimmen(phase: e.phase, siehtFilm: siehtFilm, takeAmZeiger: takeAmZeiger,
                                      kamera: e.geraete.count > 1 ? bildKamera : nil, filmDa: e.filmDa)
        let folgt = InfoZone.folgt(aufnahmeBereich: laeuft ? (e.live?.bereichId ?? s.spanne?.bereiche.first) : nil, bild: bild,
                                   spanne: s.spanne, zeiger: zeigerBereich, stand: e.stand)
        let form: InfoZonenForm = s.modus == .schnitt ? .zeile : .voll
        let stueck = stueckNummer(e, zeigerBereich: zeigerBereich)
        let info: InfoZone
        if e.plan == nil {
            info = InfoZone.ohnePlan(video: e.video, stuecke: e.freiStuecke, stueck: stueck ?? 1, laeuft: laeuft, imBild: bild == .film,
                                     form: form)
        } else {
            let lage: InfoZonenLage
            if laeuft {
                lage = .aufnahme(gelaufenMs: e.live?.gelaufenMs ?? 0)
            } else if bild == .film, let bereich = folgt, let take = e.takeImBild ?? e.stand.hoechsterTake[bereich] {
                lage = .wiedergabe(take: take)
            } else {
                lage = .bereit
            }
            info = InfoZone.bauen(plan: e.plan, video: e.video, tempo: e.tempo, stand: e.stand, bereichId: folgt, lage: lage,
                                  form: form, orte: e.orte)
        }
        var titelkarte: Titelkarte?
        if bild == .titelkarte, let plan = e.plan, let bereich = zeigerBereich {
            titelkarte = Titelkarte.bauen(plan: plan, tempo: e.tempo, bereichId: bereich)
        }
        // Abspielen steht da, sobald es etwas anzusehen gibt: am Zeiger Gedrehtes oder gerade der Film, sonst das eben Gedrehte (ohne
        // Plan jedes Stück). Wartet der Zeiger auf einer offenen Stelle mit angefangenen Takes auf die Aufnahme, steht nur sie da
        // (`soll_1`, `soll_5`); die Takes sieht man über das Take-Feld an.
        let gedrehtAmZeiger = zeigerBereich.map { e.stand.gedreht.contains($0) } ?? false
        let gedrehtes = e.plan == nil ? !e.freiStuecke.isEmpty : (gedrehtAmZeiger || s.letzte != nil)
        return FilmSeitenStand(
            modus: s.modus, info: info, bild: bild, titelkarte: titelkarte,
            text: s.modus == .dreh ? text(e, folgt: folgt, laeuft: laeuft) : nil,
            reihe: reihe(e, zeiger: zeiger, laeuftBis: laeuftBis),
            leiste: FilmLeiste.fuer(modus: s.modus, phase: e.phase, filmAmZeiger: gedrehtes || (siehtFilm && takeAmZeiger), spielt: e.spielt),
            mitte: mitte(phase: e.phase, kamera: e.kamera, vorgemerkt: s.vorgemerkt),
            kameraWahl: kameraWahl(e.geraete, bild: bildKamera),
            warnungen: e.geraete.flatMap { AufnahmeWarnung.pruefen(zustand: $0.zustand, stand: $0.stand) },
            problem: e.problem, aufnahmeLaeuft: laeuft, schalterFrei: !laeuft,
            standWort: standWort(phase: e.phase, gestoppt: s.letzte != nil, stueck: stueck,
                                 take: e.plan == nil ? nil : info.take.nummer))
    }

    /// Auftrag DN: Beim Losfilmen ist ein Stück erst eines, wenn es einen Take hat oder gerade aufgenommen wird (`laufend`). Vor der ersten
    /// Aufnahme liegt im Ersatz-Plan schon eine leere Szene (`OhnePlanDrehen`); mitgezählt hieß das erste Stück „Stück 2“.
    static func gefilmte(_ stuecke: [FilmFreiStueck], laufend: Kennung? = nil) -> [FilmFreiStueck] {
        stuecke.filter { $0.dauerMs > 0 || $0.id == laufend }
    }

    /// „bereit“, „läuft“ oder „gestoppt“ (nach einem Stopp), dazu „Stück n“ und „Take n“, wenn bekannt.
    public static func standWort(phase: SteuerungsPhase?, gestoppt: Bool, stueck: Int?, take: Int?) -> String {
        let lage: String
        if FilmLeiste.laeuft(phase) {
            lage = "läuft"
        } else if gestoppt || phase == .pause {
            lage = "gestoppt"
        } else {
            lage = "bereit"
        }
        var teile = [lage]
        if let stueck { teile.append("Stück " + String(stueck)) }
        if let take { teile.append("Take " + String(take)) }
        return teile.joined(separator: " · ")
    }

    /// Das Stück am Zeiger, ab 1: mit Plan der Bereich im Raster, ohne Plan das gewählte Stück (oder das neue am Ende).
    static func stueckNummer(_ e: FilmSeitenEingabe, zeigerBereich: Kennung?) -> Int? {
        if e.plan == nil {
            // Während der Aufnahme das Stück, das gerade entsteht (es liegt schon im Plan, auch bei „Nochmal“).
            let gemeint = FilmLeiste.laeuft(e.phase) ? e.live?.bereichId ?? e.sitzung.stueck : e.sitzung.stueck
            if let id = gemeint, let stelle = e.freiStuecke.firstIndex(where: { $0.id == id }) { return stelle + 1 }
            return e.freiStuecke.count + 1
        }
        guard let bereich = zeigerBereich, let stelle = e.sitzung.spanne?.raster.bereiche.firstIndex(of: bereich) else { return nil }
        return stelle + 1
    }

    /// Der große Knopf: Stopp, solange die Aufnahme läuft; sonst Aufnahme, während die Kamera startet mit Kreisel oder vorgemerkt.
    public static func mitte(phase: SteuerungsPhase?, kamera: FilmKameraLage, vorgemerkt: Bool) -> FilmMitte {
        if FilmLeiste.laeuft(phase) { return .stopp }
        if kamera == .startet { return vorgemerkt ? .vorgemerkt : .kameraStartet }
        return .aufnahme
    }

    /// Was ein Tipp auf den großen Knopf tut, solange die Kamera nicht bereit ist: vormerken (startet sie noch) oder nichts (sie fehlt,
    /// dann zeigt die Seite das Problem mit seiner Lösung). Bereit: der Befehl der Leiste.
    public static func mitteTippen(_ mitte: FilmMitte) -> FilmMitteWirkung {
        switch mitte {
        case .aufnahme: return .befehl(.aufnahme)
        case .stopp: return .befehl(.stopp)
        case .kameraStartet: return .vormerken
        case .vorgemerkt: return .vormerkungAufheben
        }
    }

    /// Die Kamera-Wahl erscheint nur, wenn es mehrere Kameras gibt.
    public static func kameraWahl(_ geraete: [AufnahmeGeraet], bild: KameraBuchstabe?) -> [FilmKameraPunkt] {
        guard geraete.count > 1 else { return [] }
        return geraete.map {
            FilmKameraPunkt(buchstabe: $0.buchstabe, text: $0.buchstabe.rawValue.uppercased(), stand: $0.stand,
                            gewaehlt: $0.buchstabe == bild)
        }
    }

    /// Der Text der Szene, der die Info-Zone folgt. Ablesen: die Sätze; Frei: die Stichworte. Ohne Text (Handlung, B-Roll, ohne Plan)
    /// gibt es keine Text-Zone.
    static func text(_ e: FilmSeitenEingabe, folgt: Kennung?, laeuft: Bool) -> FilmText? {
        guard let plan = e.plan else {
            // Ohne Plan: nur, wenn es Stichworte gibt.
            let worte = e.freiStichworte.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            guard !worte.isEmpty else { return nil }
            return FilmText(szeneId: e.video.id, zeilen: worte, stichworte: true, aktiv: nil, linieNach: nil)
        }
        guard let folgt, let raster = e.sitzung.spanne?.raster,
              let einheit = raster.einheit(bereich: folgt, satz: nil),
              let szene = plan.alleTeile.first(where: { $0.id == einheit.szeneId }) else { return nil }
        let zeigt = PlanRechnung.gezeigt(szene, schalter: e.textModus)
        let stichworte = zeigt == .stichworte || szene.text.isEmpty
        let zeilen = stichworte ? szene.stichworte : szene.text
        guard PlanRechnung.wirdGesprochen(szene), !zeilen.isEmpty else { return nil }
        var aktiv: Int?
        if !stichworte {
            if laeuft, let satz = e.live?.satz {
                aktiv = satz
            } else if let spanne = e.sitzung.spanne, spanne.einheiten.first?.szeneId == szene.id {
                aktiv = spanne.einheiten.first?.satz
            }
        }
        var linie: Int?
        if !stichworte, let bis = e.sitzung.spanne?.bisHier, bis.szeneId == szene.id {
            linie = bis.nachSatz
        }
        return FilmText(szeneId: szene.id, zeilen: zeilen, stichworte: stichworte, aktiv: aktiv, linieNach: linie)
    }

    /// Die Timeline. Mit Plan: Kapitel, Szenen, Abschnitte mit den Zeiten des Rasters (nur, was man drehen kann; Abschnitte bei
    /// jeder Szene, die mehrere hat: Auftrag DR, `soll_1`). Ohne Plan: die Stücke.
    static func reihe(_ e: FilmSeitenEingabe, zeiger: Int, laeuftBis: Int? = nil) -> FilmReihe {
        guard let plan = e.plan, let spanne = e.sitzung.spanne else {
            let lage = FilmLosReihe(e.freiStuecke)
            var zeile: [FilmReiheStueck] = []
            for (stelle, (stueck, l)) in zip(e.freiStuecke, lage.lagen).enumerated() {
                let name = stueck.titel.isEmpty ? Losfilmen.stueckName(stelle + 1) : InfoZone.eineZeile(stueck.titel)
                zeile.append(FilmReiheStueck(id: stueck.id, ebene: .szene, name: name,
                                             kurz: String(stelle + 1), vonMs: l.vonMs, bisMs: l.bisMs, farbe: 1, gedreht: true,
                                             gewaehlt: e.sitzung.stueck == stueck.id))
            }
            // Der Zeiger: beim Ansehen, wo er steht; sonst dort, wo die nächste Aufnahme hinkommt (hinter das gewählte Stück, sonst ans Ende).
            let ende = lage.gesamtMs
            let zeigerMs = e.sitzung.siehtFilm
                ? min(max(0, e.sitzung.zeigerMs), ende)
                : (e.sitzung.stueck.flatMap { lage.lage($0)?.bisMs } ?? ende)
            return FilmReihe(zeilen: zeile.isEmpty ? [] : [zeile], gesamtMs: ende, spanneVonMs: nil, spanneBisMs: nil,
                             zeigerMs: zeigerMs, neu: !FilmLeiste.laeuft(e.phase),
                             neuGewaehlt: !e.sitzung.siehtFilm && e.sitzung.stueck == nil)
        }
        let raster = spanne.raster
        var kapitelZeile: [FilmReiheStueck] = []
        var szenenZeile: [FilmReiheStueck] = []
        var abschnittZeile: [FilmReiheStueck] = []
        func stueck(_ id: Kennung, _ ebene: PlanEbene, name: String, kurz: String, farbe: Int) -> FilmReiheStueck? {
            guard let stellen = raster.stellen(von: id) else { return nil }
            let bereiche = SpannenRaster.ohneDoppelte(raster.einheiten[stellen].map { $0.bereichId })
            return FilmReiheStueck(
                id: id, ebene: ebene, name: InfoZone.eineZeile(name), kurz: kurz, vonMs: raster.einheiten[stellen.lowerBound].vonMs,
                bisMs: raster.einheiten[stellen.upperBound].bisMs, farbe: farbe,
                gedreht: bereiche.allSatisfy { e.stand.istGedreht($0) }, gewaehlt: spanne.enthaelt(id),
                angefangen: bereiche.contains { e.stand.hatTake($0) } && !bereiche.allSatisfy { e.stand.istGedreht($0) })
        }
        var szenenNummer = 0
        for (kapStelle, kapitel) in plan.abschnitte.enumerated() {
            let farbe = kapitel.farbe
            if let k = stueck(kapitel.id, .kapitel, name: PlanNamen.kapitel(kapitel, nummer: kapStelle + 1),
                              kurz: PlanNamen.kurzname(kapitel: kapStelle), farbe: farbe) {
                kapitelZeile.append(k)
            }
            for (szStelle, szene) in kapitel.teile.enumerated() {
                szenenNummer += 1
                if let sz = stueck(szene.id, .szene, name: PlanNamen.szene(szene, nummer: szenenNummer),
                                   kurz: PlanNamen.kurzname(kapitel: kapStelle, szene: szStelle), farbe: farbe) {
                    szenenZeile.append(sz)
                }
                let abschnitte = PlanGliederung.gueltigeAbschnitte(von: szene)
                guard abschnitte.count > 1 else { continue }
                for (stelle, abschnitt) in abschnitte.enumerated() {
                    if let a = stueck(abschnitt.id, .abschnitt, name: PlanNamen.abschnitt(abschnitt, nummer: stelle + 1),
                                      kurz: PlanNamen.buchstabe(stelle), farbe: farbe) {
                        abschnittZeile.append(a)
                    }
                }
            }
        }
        let zeilen = [kapitelZeile, szenenZeile, abschnittZeile].filter { !$0.isEmpty }
        return FilmReihe(zeilen: zeilen, gesamtMs: raster.einheiten.last?.bisMs ?? 0, spanneVonMs: spanne.vonMs,
                         spanneBisMs: spanne.bisMs, spanne: spanne, zeigerMs: zeiger, laeuftBisMs: laeuftBis,
                         anlauf: e.live?.anlauf ?? 0)
    }
}

/// Was ein Tipp auf den großen Knopf auslöst.
public enum FilmMitteWirkung: Hashable, Sendable {
    /// Der Befehl dieses Knopfs der Leiste (`FilmLeiste.befehl`).
    case befehl(FilmKnopf)
    case vormerken
    case vormerkungAufheben
}

// MARK: - Fehler mit Lösung

/// Was der Knopf neben einem Fehler-Satz tut.
public enum FilmLoesung: String, Hashable, Sendable, CaseIterable {
    /// Die Einstellungen des iPhones öffnen (Kamera oder Mikrofon nicht erlaubt).
    case einstellungen
    /// Dasselbe noch einmal versuchen (Kamera neu aufbauen bzw. den Befehl wiederholen). Das Wort ist kurz, damit der Knopf neben dem
    /// Satz nicht umbricht (Nachtrag FP2).
    case nochmalVersuchen
    /// Nur zur Kenntnis; der Satz geht weg.
    case verstanden

    /// Die Beschriftung des Knopfs.
    public var wort: String {
        switch self {
        case .einstellungen: return "Einstellungen öffnen"
        case .nochmalVersuchen: return "Erneut"
        case .verstanden: return "Verstanden"
        }
    }
}

/// Ein kurzer Satz, was nicht ging, und der Knopf, der es behebt.
public struct FilmProblem: Hashable, Sendable {
    public var satz: String
    public var loesung: FilmLoesung

    public init(satz: String, loesung: FilmLoesung) {
        self.satz = satz
        self.loesung = loesung
    }

    /// Auftrag WG: Der Hinweis der Steuerung (Kamera startet nicht, Anruf, Clip nicht beendet …) wird ein Problem auf der
    /// Film-Seite, sobald er neu ist; ein gleichbleibender Hinweis kommt nicht wieder, nachdem man ihn weggetippt hat.
    /// nil = nichts Neues.
    public static func ausHinweis(_ hinweis: String?, vorher: String?) -> FilmProblem? {
        guard let hinweis, !hinweis.isEmpty, hinweis != vorher else { return nil }
        return FilmProblem(satz: hinweis, loesung: .verstanden)
    }

    /// Der Satz eines Fehlers für den Nutzer (eine Stelle für alle Seiten, auch die Hör-Probe).
    public static func satz(_ fehler: any Error) -> String {
        aus(fehler)?.satz ?? fehler.localizedDescription
    }

    /// Das Problem zu einem Fehler; nil, wenn er keinen eigenen Satz braucht (ein Tipp passte gerade nicht zum Zustand).
    public static func aus(_ fehler: any Error) -> FilmProblem? {
        switch fehler {
        case let k as KameraFehlerMeldung:
            switch k {
            case .laeuftSchon: return FilmProblem(satz: "Es läuft schon eine Aufnahme.", loesung: .verstanden)
            case .laeuftNicht: return FilmProblem(satz: "Es läuft keine Aufnahme.", loesung: .verstanden)
            case .dateinameUngueltig: return FilmProblem(satz: "Der Dateiname ist ungültig.", loesung: .nochmalVersuchen)
            case .keineKamera: return FilmProblem(satz: "Die Kamera fehlt oder ist nicht erlaubt.", loesung: .einstellungen)
            case .sonstiges(let satz): return FilmProblem(satz: satz, loesung: .nochmalVersuchen)
            }
        case let z as ZuhoererFehler:
            switch z {
            case .hoertSchon: return FilmProblem(satz: "Es hört schon jemand zu.", loesung: .nochmalVersuchen)
            case .spracheFehlt(let sprache):
                return FilmProblem(satz: "Die Sprache " + sprache + " gibt es auf dem Gerät nicht.", loesung: .verstanden)
            case .keineErlaubnis:
                return FilmProblem(satz: "Mikrofon oder Spracherkennung sind nicht erlaubt.", loesung: .einstellungen)
            case .sonstiges(let satz): return FilmProblem(satz: satz, loesung: .nochmalVersuchen)
            }
        case let s as SteuerungsFehler:
            return s.satz.map { FilmProblem(satz: $0, loesung: .verstanden) }
        case is DrehFehler:
            return nil
        default:
            return FilmProblem(satz: fehler.localizedDescription, loesung: .nochmalVersuchen)
        }
    }

    /// Die Kamera kam nicht rechtzeitig.
    public static let kameraKommtNicht = FilmProblem(satz: "Die Kamera startet nicht.", loesung: .nochmalVersuchen)
    /// Der neue Dreh ließ sich nicht speichern.
    public static let nichtGespeichert = FilmProblem(satz: DrehSeite.nichtGespeichert, loesung: .nochmalVersuchen)
    /// In der Spanne wird nichts vor der Kamera gedreht.
    public static let nichtsZuDrehen = FilmProblem(satz: DrehSeite.nichtsZuDrehen, loesung: .verstanden)
    /// Die Aufnahme am Zeiger liegt nicht auf diesem iPhone (z. B. von einer anderen Kamera, noch nicht übertragen).
    public static let filmNichtDa = FilmProblem(satz: "Diese Aufnahme liegt nicht auf diesem iPhone.", loesung: .verstanden)
    /// Nachtrag 3 zu FP: Die App wurde während des Drehs beendet; beim nächsten Öffnen steht der Dreh wieder in der Pause.
    public static let wiederaufgenommen = FilmProblem(
        satz: "Die App wurde beim Drehen beendet. Was aufgenommen war, ist behalten.", loesung: .verstanden)
}

// MARK: - Brücke Plan ↔ Film

/// Wie eine Stelle im Plan (Zeit der Timeline beim Drehen) zu einer Stelle im Film (Zeit des Rohschnitts) wird und zurück. Beim
/// Umschalten Dreh | Schnitt bleibt so der Zeiger an derselben Stelle. Eine Szene liegt im Film als ein oder mehrere Stücke hintereinander;
/// innerhalb der Szene wird gleichmäßig umgerechnet.
public enum FilmBruecke {
    /// Die Szene an einer Stelle des Plans mit ihrer Zeit im Plan.
    static func szene(planMs: Int, plan: Plan, tempo: Int?, film: Film? = nil) -> (id: Kennung, vonMs: Int, bisMs: Int)? {
        let szenen = szenenZeiten(plan: plan, tempo: tempo, film: film)
        return szenen.first { planMs < $0.bisMs } ?? szenen.last
    }

    /// Je Szene ihre Zeit im Plan. Liegt eine Szene im Film Abschnitt für Abschnitt (Auftrag SN, `Plan.fuerFilm`), dann je Abschnitt.
    static func szenenZeiten(plan: Plan, tempo: Int?, film: Film? = nil) -> [(id: Kennung, vonMs: Int, bisMs: Int)] {
        let imFilm = Set((film?.stuecke ?? []).map { $0.teilId })
        let gliederung = PlanGliederung.bauen(plan: plan, tempo: tempo)
        var liste: [(id: Kennung, vonMs: Int, bisMs: Int)] = []
        for (kapStelle, kapitel) in plan.abschnitte.enumerated() where kapStelle < gliederung.kapitel.count {
            let knoten = gliederung.kapitel[kapStelle].szenen
            for (szStelle, szene) in kapitel.teile.enumerated() where szStelle < knoten.count {
                let abschnitte = PlanGliederung.gueltigeAbschnitte(von: szene)
                if abschnitte.contains(where: { imFilm.contains($0.id) }), abschnitte.count == knoten[szStelle].abschnitte.count {
                    for (a, lage) in zip(abschnitte, knoten[szStelle].abschnitte) { liste.append((a.id, lage.vonMs, lage.bisMs)) }
                } else {
                    liste.append((szene.id, knoten[szStelle].szene.vonMs, knoten[szStelle].szene.bisMs))
                }
            }
        }
        return liste
    }

    /// Die Zeit einer Szene im Film: vom ersten bis zum letzten ihrer Stücke; nil, wenn sie im Film fehlt.
    static func imFilm(_ szeneId: Kennung, film: Film) -> (vonMs: Int, bisMs: Int)? {
        let stuecke = film.stuecke.filter { $0.teilId == szeneId }
        guard let von = stuecke.map(\.filmVonMs).min(), let bis = stuecke.map(\.filmBisMs).max() else { return nil }
        return (von, bis)
    }

    static func umrechnen(_ ms: Int, von: (Int, Int), nach: (Int, Int)) -> Int {
        let breite = von.1 - von.0
        guard breite > 0 else { return nach.0 }
        let anteil = Double(min(max(ms, von.0), von.1) - von.0) / Double(breite)
        return nach.0 + Int((anteil * Double(nach.1 - nach.0)).rounded())
    }

    /// Die Stelle im Film zu einer Stelle im Plan; nil, wenn die Szene dort (noch) nicht im Film ist.
    public static func filmMs(planMs: Int, plan: Plan, tempo: Int?, film: Film) -> Int? {
        guard let szene = szene(planMs: planMs, plan: plan, tempo: tempo, film: film), let film = imFilm(szene.id, film: film) else { return nil }
        return umrechnen(planMs, von: (szene.vonMs, szene.bisMs), nach: (film.vonMs, film.bisMs))
    }

    /// Die Stelle im Plan zu einer Stelle im Film; nil bei leerem Film oder einer Szene, die der Plan nicht kennt.
    public static func planMs(filmMs: Int, plan: Plan, tempo: Int?, film: Film) -> Int? {
        guard let position = film.position(beiMs: filmMs) else { return nil }
        let szeneId = film.stuecke[position.stueck].teilId
        guard let szene = szenenZeiten(plan: plan, tempo: tempo, film: film).first(where: { $0.id == szeneId }),
              let imFilm = imFilm(szeneId, film: film) else { return nil }
        return umrechnen(film.geklemmt(filmMs), von: (imFilm.vonMs, imFilm.bisMs), nach: (szene.vonMs, szene.bisMs))
    }

    /// Auftrag FP2, beim Losfilmen: die Stelle im Film zu einer Stelle der Dreh-Timeline (Stücke hintereinander, `FilmLosReihe`).
    /// Innerhalb eines Stücks gleichmäßig. Hinter dem letzten Stück: das Ende des Films. nil, wenn das Stück im Film fehlt.
    public static func filmMs(losMs: Int, stuecke: [FilmFreiStueck], film: Film) -> Int? {
        let lage = FilmLosReihe(stuecke)
        guard let id = lage.stueck(beiMs: losMs)?.id, let l = lage.lage(id) else { return film.istLeer ? nil : film.dauerMs }
        guard let imFilm = imFilm(id, film: film) else { return nil }
        return umrechnen(losMs, von: (l.vonMs, l.bisMs), nach: (imFilm.vonMs, imFilm.bisMs))
    }

    /// Beim Losfilmen: die Stelle der Dreh-Timeline zu einer Stelle im Film; nil bei leerem Film oder einem Stück, das es nicht mehr gibt.
    public static func losMs(filmMs: Int, stuecke: [FilmFreiStueck], film: Film) -> Int? {
        guard let position = film.position(beiMs: filmMs) else { return nil }
        let id = film.stuecke[position.stueck].teilId
        guard let l = FilmLosReihe(stuecke).lage(id), let imFilm = imFilm(id, film: film) else { return nil }
        return umrechnen(film.geklemmt(filmMs), von: (imFilm.vonMs, imFilm.bisMs), nach: (l.vonMs, l.bisMs))
    }
}

// MARK: - Daten aus den Drehs (für die App)

extension FilmSeite {
    /// Wie weit jeder Bereich gedreht ist, aus den Drehs des Videos (Regel: `GeltendeTakes`). Ohne Plan: nichts.
    public static func takeStand(plan: Plan?, tempo: Int?, drehs: [DrehMitEreignissen]) -> FilmTakeStand {
        guard let plan else { return FilmTakeStand() }
        return FilmTakeStand.aus(GeltendeTakes.uebersicht(plan: plan, tempo: tempo, drehs: drehs))
    }

    /// Ohne Plan (Losfilmen, Auftrag OP): Jede Aufnahme ist ein Stück im wachsenden Plan. Die Reihe zeigt die Stücke in der
    /// Reihenfolge des Plans, je so lang wie ihr Take, der gilt (`stueckTake`); ein Stück ohne Take (es wird gerade aufgenommen) hat
    /// die Länge 0. Die Kennung ist die des Stücks im Plan (dieselbe wie `DrehLauf.gewaehltesStueck`).
    public static func losStuecke(plan: Plan, takes: [Take], imFilm: Set<Kennung> = []) -> [FilmFreiStueck] {
        plan.alleTeile.map { teil in
            FilmFreiStueck(id: teil.id, dauerMs: stueckTake(teil.id, takes: takes, imFilm: imFilm)?.dauerMs ?? 0, titel: teil.titel)
        }
    }

    /// Der Take eines Stücks, der gilt: der im Film (`DrehTakes.imFilm`), sonst beim Losfilmen der letzte (Nochmal filmt dasselbe Stück
    /// noch einmal); nil ohne Take.
    public static func stueckTake(_ teil: Kennung, takes: [Take], imFilm: Set<Kennung> = []) -> Take? {
        let eigene = takes.filter { $0.teilId == teil }
        return im(film: imFilm, eigene) ?? eigene.last
    }

    /// Der letzte dieser Takes, der im Film ist; nil, wenn es keiner ist.
    private static func im(film: Set<Kennung>, _ takes: [Take]) -> Take? {
        takes.last { take in take.takeId.map { film.contains($0) } ?? false }
    }

    /// Die Takes für das Blatt „Takes“: die des Bereichs am Zeiger und die der Szene, in der er liegt (ein Take kann eine ganze
    /// Szene decken), in der Reihenfolge der Aufnahme. Ohne Plan die des gewählten Stücks.
    public static func takesAmZeiger(_ sitzung: FilmSitzung, takes: [Take]) -> [Take] {
        if sitzung.spanne == nil {
            guard let stueck = sitzung.stueck else { return [] }
            return takes.filter { $0.teilId == stueck }
        }
        guard let bereich = sitzung.bereichAmZeiger else { return [] }
        let szene = sitzung.spanne?.raster.einheit(bereich: bereich, satz: nil)?.szeneId
        return takes.filter { $0.teilId == bereich || $0.teilId == szene }
    }

    /// Der Take, den „Abspielen“ am Zeiger zeigt: der im Film, sonst der letzte gute, sonst der letzte dort; nil, wenn dort keiner liegt.
    public static func spielTake(_ sitzung: FilmSitzung, takes: [Take], imFilm: Set<Kennung> = []) -> Take? {
        let amZeiger = takesAmZeiger(sitzung, takes: takes)
        return im(film: imFilm, amZeiger) ?? amZeiger.last { $0.urteil == .gut } ?? amZeiger.last
    }

    /// Auftrag FP2: Wo „Abspielen“ beginnt – am Zeiger, nicht am Anfang des Takes. Ohne Plan: der Take des Stücks unter dem Zeiger ab
    /// der Stelle darin (steht der Zeiger hinter dem letzten Stück: das gewählte, sonst das letzte, von vorn). Mit Plan: der Take am
    /// Zeiger (`spielTake`); die Stelle im Plan wird gleichmäßig auf den Take umgerechnet (wie `FilmBruecke`). nil ohne Take.
    public static func spielStelle(_ sitzung: FilmSitzung, takes: [Take], stuecke: [FilmFreiStueck],
                                   imFilm: Set<Kennung> = []) -> FilmSpielStelle? {
        let ziel: (take: Take, abMs: Int)
        if let spanne = sitzung.spanne {
            guard let take = spielTake(sitzung, takes: takes, imFilm: imFilm) else { return nil }
            var ab = 0
            if let stellen = spanne.raster.stellen(von: take.teilId) {
                let von = spanne.raster.einheiten[stellen.lowerBound].vonMs
                let bis = spanne.raster.einheiten[stellen.upperBound].bisMs
                if sitzung.zeigerMs >= von && sitzung.zeigerMs < bis {
                    ab = FilmBruecke.umrechnen(sitzung.zeigerMs, von: (von, bis), nach: (0, max(0, take.dauerMs)))
                }
            }
            ziel = (take, ab)
        } else {
            let lage = FilmLosReihe(stuecke)
            let amZeiger = lage.stueck(beiMs: sitzung.zeigerMs)
            guard let id = amZeiger?.id ?? sitzung.stueck ?? gefilmte(stuecke).last?.id,
                  let take = stueckTake(id, takes: takes, imFilm: imFilm) else { return nil }
            ziel = (take, amZeiger?.id == id ? amZeiger?.imStueckMs ?? 0 : 0)
        }
        // Am Ende des Takes gäbe es nichts mehr zu sehen: dann von vorn.
        let ab = ziel.abMs >= ziel.take.dauerMs ? 0 : max(0, ziel.abMs)
        return FilmSpielStelle(take: ziel.take, abMs: ab)
    }

    /// Der Take, dessen Bild ein Stück der Timeline zeigt, je Bereich: der im Film; sonst ohne Plan der letzte, mit Plan der letzte
    /// gute, sonst der letzte (wie `stueckTake` und `spielTake`).
    public static func bildTakes(_ takes: [Take], ohnePlan: Bool, imFilm: Set<Kennung> = []) -> [Kennung: Take] {
        var je: [Kennung: [Take]] = [:]
        for t in takes { je[t.teilId, default: []].append(t) }
        return je.compactMapValues { liste in
            im(film: imFilm, liste) ?? (ohnePlan ? liste.last : (liste.last { $0.urteil == .gut } ?? liste.last))
        }
    }

    /// Die Bilder der Dreh-Timeline als Film in der Zeit der Timeline (dieselben Bausteine wie im Schnitt: `Film.bildStellen`):
    /// Jedes Stück mit einer Datei (`stellen`, je Bereich) liegt dort, wo die Timeline es zeigt, von den kleinsten Bereichen aufwärts,
    /// ohne Überlappung. Ist ein Bereich länger als sein Take, bleibt das letzte Bild stehen.
    public static func drehFilm(_ reihe: FilmReihe, stellen: [Kennung: DateiStelle]) -> Film {
        var stuecke: [FilmStueck] = []
        for zeile in reihe.zeilen.reversed() {
            for s in zeile {
                guard let stelle = stellen[s.id], s.bisMs > s.vonMs,
                      !stuecke.contains(where: { $0.filmVonMs < s.bisMs && s.vonMs < $0.filmBisMs }) else { continue }
                stuecke.append(FilmStueck(teilId: s.id, abschnittId: s.id, kamera: .d, filmVonMs: s.vonMs, filmBisMs: s.bisMs,
                                          bild: stelle, ton: nil))
            }
        }
        stuecke.sort { $0.filmVonMs < $1.filmVonMs }
        return Film(dauerMs: reihe.gesamtMs, stuecke: stuecke)
    }

    /// Eine Zeile im Blatt „Takes“: „Take 3“ und die Dauer („0:12“).
    public static func takeTitel(_ take: Take) -> String { "Take " + String(take.nummer) }
    public static func takeDauer(_ take: Take) -> String { DauerText.uhr(ms: max(0, take.dauerMs)) }
}
