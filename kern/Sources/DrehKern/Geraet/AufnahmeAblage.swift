import Foundation

/// Auftrag E03: Wo die Aufnahmen eines Geräts liegen. Ein Ordner im Speicher der App (nie auf dem Server):
/// - `filme/<Clipname>`: die Filme (dorthin schreibt die Kamera)
/// - `drehs/<dreh>/clips.jsonl`: je fertige Aufnahme eine Zeile `Clip`, sobald die Kamera stoppt
/// - `drehs/<dreh>/begonnen.jsonl`: je begonnene Aufnahme eine Zeile `Clip` (Dauer 0), sobald die Kamera läuft (Auftrag AF): So steht
///   fest, zu welcher Aufnahme die Datei gehört, auch wenn die App vor dem Stopp endet
/// - `drehs/<dreh>/woerter/<Clipname ohne Endung>.jsonl`: je gehörtes Wort eine Zeile `Wort`, sobald es gehört ist
/// - `drehs/<dreh>/transkripte/<Clipname ohne Endung>.json`: das Transkript des Clips, sobald er endet
/// - `drehs/<dreh>/pegel/<Clipname ohne Endung>.json`: die gemessene Lautstärke des Clips (`Pegel`, DA16), sobald er endet
///   oder nachträglich gemessen ist
/// Es wird nur angehängt (Zeilen) oder eine Datei ganz neu geschrieben (Transkript, atomar). Bricht die App ab, ist alles da,
/// was vorher geschrieben war; eine halbe letzte Zeile wird beim Lesen übersprungen (`ZeilenDatei`).
public final class AufnahmeAblage: @unchecked Sendable {
    /// Was nach einem Neustart von einem Dreh wieder da ist.
    public struct Stand: Hashable, Sendable {
        /// Die fertigen Aufnahmen, nach Dateinamen.
        public var clips: [Clip]
        /// Je Aufnahme mit Wörtern oder Eintrag ein Transkript, in der Reihenfolge der Clips (Nummer im Clipnamen): so, wie
        /// `DrehSteuerung.wiederaufnehmen(transkripte:)` sie braucht. Eine Aufnahme, die beim Absturz noch lief, hat keinen
        /// Eintrag; ihr Transkript kommt aus den Wörtern, die schon geschrieben waren.
        public var transkripte: [Transkript]
        /// Zeilen, die nicht gelesen werden konnten (kaputt oder abgeschnitten); zum Melden.
        public var uebersprungen: Int

        public init(clips: [Clip], transkripte: [Transkript], uebersprungen: Int) {
            self.clips = clips
            self.transkripte = transkripte
            self.uebersprungen = uebersprungen
        }
    }

    public let ordner: URL
    private let schloss = NSLock()

    /// Legt die Ordner an, wenn es sie noch nicht gibt.
    public init(ordner: URL) throws {
        self.ordner = ordner
        try FileManager.default.createDirectory(at: filmOrdner, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: drehOrdner, withIntermediateDirectories: true)
    }

    /// Hierhin schreibt die Kamera die Filme.
    public var filmOrdner: URL { ordner.appendingPathComponent("filme", isDirectory: true) }

    private var drehOrdner: URL { ordner.appendingPathComponent("drehs", isDirectory: true) }

    private func ordner(dreh: Kennung) -> URL {
        drehOrdner.appendingPathComponent(dreh.text, isDirectory: true)
    }

    private func clipDatei(dreh: Kennung) -> URL {
        ordner(dreh: dreh).appendingPathComponent("clips.jsonl")
    }

    private func begonnenDatei(dreh: Kennung) -> URL {
        ordner(dreh: dreh).appendingPathComponent("begonnen.jsonl")
    }

    private func wortDatei(dreh: Kennung, clip dateiname: String) -> URL {
        ordner(dreh: dreh).appendingPathComponent("woerter", isDirectory: true)
            .appendingPathComponent(Self.stamm(dateiname) + ".jsonl")
    }

    private func transkriptDatei(dreh: Kennung, clip dateiname: String) -> URL {
        ordner(dreh: dreh).appendingPathComponent("transkripte", isDirectory: true)
            .appendingPathComponent(Self.stamm(dateiname) + ".json")
    }

    private func pegelDatei(dreh: Kennung, clip dateiname: String) -> URL {
        ordner(dreh: dreh).appendingPathComponent("pegel", isDirectory: true)
            .appendingPathComponent(Self.stamm(dateiname) + ".json")
    }

    /// Der Clipname ohne Endung (`D13_L01_D_001.mov` → `D13_L01_D_001`).
    static func stamm(_ dateiname: String) -> String {
        (dateiname as NSString).deletingPathExtension
    }

    // MARK: Schreiben

    /// Hängt den Eintrag einer fertigen Aufnahme an.
    public func clipEintragen(_ clip: Clip) throws {
        schloss.lock()
        defer { schloss.unlock() }
        try ZeilenDatei.anhaengen([clip], an: clipDatei(dreh: clip.drehId))
    }

    /// Auftrag AF: Eine Aufnahme läuft; der Eintrag sagt, zu welchem `aufnahme_start` ihre Datei gehört (`Clip.aufnahmeId`).
    public func beginnEintragen(_ clip: Clip) throws {
        schloss.lock()
        defer { schloss.unlock() }
        try ZeilenDatei.anhaengen([clip], an: begonnenDatei(dreh: clip.drehId))
    }

    /// Eine Aufnahme hat begonnen: legt ihre (leere) Wort-Datei an. So hat sie nach einem Absturz ihren Platz in der
    /// Reihenfolge der Transkripte, auch wenn sie kein Wort hatte.
    public func aufnahmeBegonnen(dreh: Kennung, clip dateiname: String) throws {
        schloss.lock()
        defer { schloss.unlock() }
        let datei = wortDatei(dreh: dreh, clip: dateiname)
        guard !FileManager.default.fileExists(atPath: datei.path) else { return }
        try FileManager.default.createDirectory(at: datei.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: datei)
    }

    /// Hängt gehörte Wörter einer Aufnahme an (Zeit ab Anfang des Clips).
    public func woerterAnhaengen(_ woerter: [Wort], dreh: Kennung, clip dateiname: String) throws {
        schloss.lock()
        defer { schloss.unlock() }
        try ZeilenDatei.anhaengen(woerter, an: wortDatei(dreh: dreh, clip: dateiname))
    }

    /// Schreibt das Transkript einer Aufnahme, die zu Ende ist (ersetzt ein älteres derselben Aufnahme).
    public func transkriptSchreiben(_ transkript: Transkript, dreh: Kennung, clip dateiname: String) throws {
        schloss.lock()
        defer { schloss.unlock() }
        let datei = transkriptDatei(dreh: dreh, clip: dateiname)
        try FileManager.default.createDirectory(at: datei.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Kodierung.schreiben(transkript).write(to: datei, options: .atomic)
    }

    /// Schreibt die gemessene Lautstärke einer Aufnahme (ersetzt eine ältere derselben Aufnahme, atomar).
    public func pegelSchreiben(_ pegel: Pegel, dreh: Kennung, clip dateiname: String) throws {
        schloss.lock()
        defer { schloss.unlock() }
        let datei = pegelDatei(dreh: dreh, clip: dateiname)
        try FileManager.default.createDirectory(at: datei.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Kodierung.schreiben(pegel).write(to: datei, options: .atomic)
    }

    // MARK: Lesen

    /// Auftrag AF: Die Dateien, deren Aufnahme nie fertig eingetragen wurde (App weg, Fehler beim Stopp), als Clips: Die Datei liegt da,
    /// ihre Aufnahme steht fest (`beginnEintragen`), Beginn und Länge kommen aus den Ereignissen der Aufnahme.
    public func unfertige(_ dreh: DrehMitEreignissen) -> [Clip] {
        schloss.lock()
        defer { schloss.unlock() }
        let id = dreh.dreh.id
        let begonnen = (try? ZeilenDatei.lesen(Clip.self, datei: begonnenDatei(dreh: id)))?.werte ?? []
        guard !begonnen.isEmpty else { return [] }
        let fertig = Set(((try? ZeilenDatei.lesen(Clip.self, datei: clipDatei(dreh: id)))?.werte ?? []).map { $0.dateiname })
        let offen = begonnen.filter { !fertig.contains($0.dateiname) }
        guard !offen.isEmpty else { return [] }
        let bereiche = TakeAbleitung.clips(TakeAbleitung.gueltig(dreh.ereignisse))
        return offen.compactMap { eintrag -> Clip? in
            guard let bereich = bereiche.first(where: { $0.startId != nil && $0.startId == eintrag.aufnahmeId }),
                  bereich.endeMs > bereich.startMs,
                  FileManager.default.fileExists(atPath: filmOrdner.appendingPathComponent(eintrag.dateiname).path) else { return nil }
            var clip = eintrag
            clip.dauerMs = bereich.endeMs - bereich.startMs
            clip.startDrehMs = bereich.startMs
            clip.uhrGenauigkeitMs = 0
            return clip
        }
    }

    /// Auftrag AF: Die Datei der Aufnahme, die beim App-Ende noch lief (kein `aufnahme_ende` in den Ereignissen), und die Dreh-Zeit, zu
    /// der die Aufnahme begann; nil, wenn keine offen ist oder ihre Datei nicht da liegt.
    public func offeneDatei(_ dreh: DrehMitEreignissen) -> (datei: URL, startDrehMs: Int)? {
        let gueltig = TakeAbleitung.gueltig(dreh.ereignisse)
        guard let start = gueltig.last(where: { $0.art == .aufnahmeStart || $0.art == .aufnahmeEnde }), start.art == .aufnahmeStart else {
            return nil
        }
        schloss.lock()
        defer { schloss.unlock() }
        let zeilen = [begonnenDatei(dreh: dreh.dreh.id), clipDatei(dreh: dreh.dreh.id)].flatMap {
            (try? ZeilenDatei.lesen(Clip.self, datei: $0))?.werte ?? []
        }
        guard let clip = zeilen.last(where: { $0.aufnahmeId == start.id }) else { return nil }
        let datei = filmOrdner.appendingPathComponent(clip.dateiname)
        guard FileManager.default.fileExists(atPath: datei.path) else { return nil }
        return (datei, clip.startDrehMs ?? start.zeitMs)
    }

    /// Die gemessene Lautstärke einer Aufnahme; nil, wenn sie (noch) nicht gemessen oder nicht lesbar ist: dann gilt alles
    /// wie ohne Pegel, und sie lässt sich nachträglich messen.
    public func pegel(dreh: Kennung, clip dateiname: String) -> Pegel? {
        schloss.lock()
        defer { schloss.unlock() }
        guard let daten = try? Data(contentsOf: pegelDatei(dreh: dreh, clip: dateiname)) else { return nil }
        return try? Kodierung.lesen(Pegel.self, aus: daten)
    }

    /// Auftrag WG: Die Namen der Dateien im Film-Ordner (leer, wenn er nicht lesbar ist). Liest die Platte: nicht auf dem Haupt-Faden.
    public func filmDateien() -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: filmOrdner.path)) ?? []
    }

    /// Die Drehs, von denen es Aufnahmen gibt.
    public func drehs() throws -> [Kennung] {
        let namen = try FileManager.default.contentsOfDirectory(atPath: drehOrdner.path)
        return namen.compactMap { Kennung(text: $0) }.sorted { $0.text < $1.text }
    }

    /// Auftrag KE: Die Bildrate, die die Clips dieser Drehs schon haben (`KameraRegel.festeBildrate`); nil = noch keine Clips.
    public func festeBildrate(drehs: [Kennung]) -> Int? {
        schloss.lock()
        defer { schloss.unlock() }
        for dreh in drehs {
            let gelesen = (try? ZeilenDatei.lesen(Clip.self, datei: clipDatei(dreh: dreh)))?.werte ?? []
            if let rate = KameraRegel.festeBildrate(clips: gelesen) { return rate }
        }
        return nil
    }

    /// Alles, was von einem Dreh geschrieben ist.
    /// - Parameter sprache: Sprache für Transkripte, deren Aufnahme nicht zu Ende kam (die Wörter tragen keine Sprache).
    public func laden(dreh: Kennung, sprache: String) throws -> Stand {
        try laden(dreh: dreh, sprache: sprache, dazu: [])
    }

    /// Auftrag AF: Alles, was Schnitt und Wiedergabe von einem Dreh brauchen: wie oben, dazu die Dateien, deren Aufnahme nie fertig
    /// eingetragen wurde (`unfertige`). Die eine Stelle dafür; jede Seite, die Bilder zeigt, liest hier.
    /// - Parameter dateiMs: die gemessene Länge je Datei, wenn bekannt (0 = nicht lesbar): Kein Clip ist länger als seine Datei. So
    ///   zeigt der Schnitt genau so viel, wie da ist, und der gesicherte Film ist so lang wie angezeigt.
    public func laden(_ dreh: DrehMitEreignissen, sprache: String, dateiMs: [String: Int] = [:]) throws -> Stand {
        var stand = try laden(dreh: dreh.dreh.id, sprache: sprache, dazu: unfertige(dreh))
        for i in stand.clips.indices {
            guard let ms = dateiMs[stand.clips[i].dateiname] else { continue }
            let eingetragen = stand.clips[i].dauerMs
            stand.clips[i].dauerMs = eingetragen > 0 ? min(eingetragen, ms) : ms
        }
        return stand
    }

    private func laden(dreh: Kennung, sprache: String, dazu: [Clip]) throws -> Stand {
        schloss.lock()
        defer { schloss.unlock() }
        let gelesen = try ZeilenDatei.lesen(Clip.self, datei: clipDatei(dreh: dreh))
        var uebersprungen = gelesen.uebersprungen
        var clipJeName: [String: Clip] = [:]
        for clip in dazu + gelesen.werte { clipJeName[Self.stamm(clip.dateiname)] = clip }
        let clips = clipJeName.values.sorted { $0.dateiname < $1.dateiname }

        var namen = Set(clipJeName.keys)
        for unter in ["woerter", "transkripte"] {
            let pfad = ordner(dreh: dreh).appendingPathComponent(unter, isDirectory: true).path
            let inhalt = (try? FileManager.default.contentsOfDirectory(atPath: pfad)) ?? []
            for name in inhalt where !name.hasPrefix(".") { namen.insert(Self.stamm(name)) }
        }

        var transkripte: [Transkript] = []
        for name in Self.inClipFolge(Array(namen)) {
            let clipId = clipJeName[name]?.id
            let fertig = transkriptDatei(dreh: dreh, clip: name)
            if FileManager.default.fileExists(atPath: fertig.path),
               var transkript = try? Kodierung.lesen(Transkript.self, aus: Data(contentsOf: fertig)) {
                if let clipId { transkript.clipId = clipId }
                transkripte.append(transkript)
                continue
            }
            let woerter = try ZeilenDatei.lesen(Wort.self, datei: wortDatei(dreh: dreh, clip: name))
            uebersprungen += woerter.uebersprungen
            transkripte.append(Transkript(clipId: clipId ?? Kennung(), sprache: sprache, woerter: woerter.werte))
        }
        return Stand(clips: clips, transkripte: transkripte, uebersprungen: uebersprungen)
    }

    /// Sortiert Clipnamen (ohne Endung) nach der Nummer im Namen; Namen ohne Nummer kommen danach, nach dem Alphabet.
    static func inClipFolge(_ namen: [String]) -> [String] {
        func nummer(_ name: String) -> Int? {
            Clipname.nummer(dateiname: name + "." + Clipname.endung)
        }
        return namen.sorted { a, b in
            switch (nummer(a), nummer(b)) {
            case let (x?, y?): return x == y ? a < b : x < y
            case (.some, .none): return true
            case (.none, .some): return false
            case (.none, .none): return a < b
            }
        }
    }
}
