import Foundation

// Auftrag E06: der Film zum Ansehen. Aus dem gerechneten Rohschnitt (`Rohschnitt.rechnen`) und dem Bau-Plan (`BauPlan.bauen`)
// wird eine einfache Liste von Stücken, die der Spieler der App hintereinander legt. Alles, was zu entscheiden ist (welche
// Kamera, welche Datei, welche Stelle, was fehlt, wo ein Schnitt liegt), steht hier; der Spieler (AVFoundation) legt nur ab.
// Der Rohschnitt wird nie gespeichert: Er wird bei jedem Öffnen neu gerechnet (`FilmBau.bauen`).

/// Eine Stelle in einer Datei (ms ab erstem Bild).
public struct DateiStelle: Hashable, Sendable {
    public var dateiname: String
    public var vonMs: Int
    public var bisMs: Int

    public var dauerMs: Int { bisMs - vonMs }

    public init(dateiname: String, vonMs: Int, bisMs: Int) {
        self.dateiname = dateiname
        self.vonMs = vonMs
        self.bisMs = bisMs
    }
}

/// Ein Stück des Films: was an dieser Stelle zu sehen und zu hören ist.
public struct FilmStueck: Hashable, Sendable {
    public var teilId: Kennung
    public var abschnittId: Kennung
    public var kamera: KameraBuchstabe
    /// Lage im Film (ms ab 0).
    public var filmVonMs: Int
    public var filmBisMs: Int
    /// Das Bild; `nil` = die Datei fehlt (an dieser Stelle bleibt der Film schwarz, so lang wie das Stück).
    public var bild: DateiStelle?
    /// Der Ton; `nil` = kein Ton.
    public var ton: DateiStelle?

    public var dauerMs: Int { filmBisMs - filmVonMs }
    /// Die Datei des Bildes fehlt (oder keine Kamera hat ein Bild).
    public var fehlt: Bool { bild == nil }

    public init(teilId: Kennung, abschnittId: Kennung, kamera: KameraBuchstabe, filmVonMs: Int, filmBisMs: Int,
                bild: DateiStelle?, ton: DateiStelle?) {
        self.teilId = teilId
        self.abschnittId = abschnittId
        self.kamera = kamera
        self.filmVonMs = filmVonMs
        self.filmBisMs = filmBisMs
        self.bild = bild
        self.ton = ton
    }
}

/// Wo der Zeiger im Film steht.
public struct FilmPosition: Hashable, Sendable {
    /// Das Stück an dieser Stelle (Index in `Film.stuecke`).
    public var stueck: Int
    /// ms ab Beginn des Stücks.
    public var imStueckMs: Int
    /// Die Stelle in der Datei des Bildes; `nil`, wenn die Datei fehlt.
    public var dateiMs: Int?
}

/// Ein Stück im Streifen unter dem Spieler: Lage in Promille der Länge des Films (die Seite rechnet nichts).
public struct FilmStreifenTeil: Hashable, Sendable {
    public var teilId: Kennung
    public var vonPromille: Int
    public var bisPromille: Int
    public var fehlt: Bool
}

/// Der Film eines Videos: die Stücke des Rohschnitts in Film-Reihenfolge, nahtlos hintereinander.
public struct Film: Hashable, Sendable {
    public var dauerMs: Int
    public var stuecke: [FilmStueck]
    /// Schnitte, die „Über Schwarz“ gehen (ms im Film, je ein Schnitt zwischen zwei Stücken): Bild und Ton blenden davor ab
    /// und danach wieder auf (`blenden`). Leer = jeder Schnitt ist hart.
    public var ueberSchwarz: [Int]

    public init(dauerMs: Int, stuecke: [FilmStueck], ueberSchwarz: [Int] = []) {
        self.dauerMs = dauerMs
        self.stuecke = stuecke
        self.ueberSchwarz = ueberSchwarz
    }

    public static let leer = Film(dauerMs: 0, stuecke: [])

    /// Der Film aus dem Bau-Plan: alle Stücke aller Abschnitte, nach Lage im Film.
    public static func aus(_ bauPlan: BauPlan) -> Film {
        var liste: [FilmStueck] = []
        for abschnitt in bauPlan.abschnitte {
            for s in abschnitt.stuecke {
                liste.append(FilmStueck(
                    teilId: s.teilId, abschnittId: abschnitt.abschnittId, kamera: s.kamera,
                    filmVonMs: s.filmVonMs, filmBisMs: s.filmBisMs, bild: stelle(s.bild), ton: s.ton.flatMap(stelle)))
            }
        }
        liste.sort { $0.filmVonMs < $1.filmVonMs }
        return Film(dauerMs: bauPlan.dauerMs, stuecke: liste)
    }

    /// Ein Film aus einer einzigen Stelle (die Wiedergabe eines Takes): Bild und Ton aus derselben Datei.
    public static func einzeln(_ stelle: DateiStelle, teilId: Kennung = Kennung()) -> Film {
        let dauer = max(0, stelle.dauerMs)
        let stueck = FilmStueck(teilId: teilId, abschnittId: teilId, kamera: .d, filmVonMs: 0, filmBisMs: dauer,
                                bild: stelle, ton: stelle)
        return Film(dauerMs: dauer, stuecke: [stueck])
    }

    /// Die Stelle einer Datei des Bau-Plans; `nil`, wenn die Datei fehlt.
    private static func stelle(_ d: BauDatei) -> DateiStelle? {
        guard d.quelle != .fehlt, let name = d.dateiname else { return nil }
        return DateiStelle(dateiname: name, vonMs: d.vonMs, bisMs: d.bisMs)
    }

    // MARK: Fragen an den Film

    public var istLeer: Bool { stuecke.isEmpty || dauerMs <= 0 }

    /// Stücke, deren Datei fehlt.
    public var fehlende: [FilmStueck] { stuecke.filter(\.fehlt) }

    /// Alles ist zu sehen: mindestens ein Stück und keins ohne Datei.
    public var vollstaendig: Bool { !istLeer && fehlende.isEmpty }

    /// Die Stellen im Film, an denen ein Schnitt liegt (Beginn jedes Stücks außer dem ersten).
    public var schnitte: [Int] {
        stuecke.dropFirst().map(\.filmVonMs)
    }

    /// Eine Stelle in den Film klemmen (nicht vor 0, nicht hinter das Ende).
    public func geklemmt(_ ms: Int) -> Int {
        min(max(0, ms), max(0, dauerMs))
    }

    /// Das Stück an einer Stelle des Films; am Ende (und dahinter) das letzte. `nil` bei leerem Film.
    public func position(beiMs ms: Int) -> FilmPosition? {
        guard !stuecke.isEmpty else { return nil }
        let stelle = geklemmt(ms)
        var index = stuecke.count - 1
        for (i, s) in stuecke.enumerated() where stelle < s.filmBisMs {
            index = i
            break
        }
        let s = stuecke[index]
        let drin = min(max(0, stelle - s.filmVonMs), s.dauerMs)
        let datei = s.bild.map { min($0.vonMs + drin, $0.bisMs) }
        return FilmPosition(stueck: index, imStueckMs: drin, dateiMs: datei)
    }

    /// An dieser Stelle fehlt die Aufnahme (das Stück hat keine Datei): Dort bleibt der Film schwarz.
    public func fehltBei(ms: Int) -> Bool {
        guard let p = position(beiMs: ms) else { return false }
        return stuecke[p.stueck].fehlt
    }

    /// Die Stelle als Promille der Länge (0 … 1000), für den Zeiger im Streifen.
    public func promille(beiMs ms: Int) -> Int {
        dauerMs > 0 ? geklemmt(ms) * 1000 / dauerMs : 0
    }

    /// Der nächste Schnitt hinter einer Stelle; `nil`, wenn keiner mehr kommt.
    public func naechsterSchnitt(nach ms: Int) -> Int? {
        schnitte.first { $0 > ms }
    }

    /// Der Schnitt vor einer Stelle, mindestens `abstandMs` davor (so springt „zurück“ zum Anfang des Stücks, auf dem man steht,
    /// und erst beim zweiten Mal zum davor); ohne Schnitt davor: der Anfang des Films.
    public func vorherigerSchnitt(vor ms: Int, abstandMs: Int = 1000) -> Int {
        schnitte.last { $0 <= ms - abstandMs } ?? 0
    }

    /// „0:12 / 0:38“.
    public func zeitText(positionMs ms: Int) -> String {
        DauerText.uhr(ms: geklemmt(ms)) + " / " + DauerText.uhr(ms: dauerMs)
    }

    // MARK: Über Schwarz

    /// So lange blendet das Bild vor einem Schnitt „Über Schwarz“ ab und danach wieder auf (je Seite).
    public static let blendeMs = 400

    /// Die Blenden aller Schnitte „Über Schwarz“, nach Lage im Film: je Schnitt eine Abblende (1 → 0) bis zum Schnitt und eine
    /// Aufblende (0 → 1) ab dem Schnitt. Eine Blende ist nie länger als die Hälfte des Stücks, in dem sie liegt.
    public var blenden: [FilmBlende] {
        var aus: [FilmBlende] = []
        for schnitt in Set(ueberSchwarz).sorted() where schnitt > 0 && schnitt < dauerMs {
            guard let vorher = stuecke.last(where: { $0.filmBisMs == schnitt }),
                  let danach = stuecke.first(where: { $0.filmVonMs == schnitt }) else { continue }
            let ab = min(Self.blendeMs, vorher.dauerMs / 2)
            let auf = min(Self.blendeMs, danach.dauerMs / 2)
            if ab > 0 { aus.append(FilmBlende(vonMs: schnitt - ab, bisMs: schnitt, vonWert: 1, bisWert: 0)) }
            if auf > 0 { aus.append(FilmBlende(vonMs: schnitt, bisMs: schnitt + auf, vonWert: 0, bisWert: 1)) }
        }
        return aus
    }

    /// Wie hell Bild und Ton an einer Stelle sind (0 = schwarz und still, 1 = voll).
    public func deckkraft(beiMs ms: Int) -> Double {
        for b in blenden where ms >= b.vonMs && ms < b.bisMs {
            let anteil = Double(ms - b.vonMs) / Double(b.bisMs - b.vonMs)
            return b.vonWert + (b.bisWert - b.vonWert) * anteil
        }
        return 1
    }

    /// Der Streifen: jedes Stück mit Lage in Promille, ohne Lücken (jedes beginnt, wo das vorige endet).
    public var streifen: [FilmStreifenTeil] {
        guard dauerMs > 0 else { return [] }
        return stuecke.map {
            FilmStreifenTeil(teilId: $0.teilId, vonPromille: $0.filmVonMs * 1000 / dauerMs,
                             bisPromille: $0.filmBisMs * 1000 / dauerMs, fehlt: $0.fehlt)
        }
    }
}

/// Eine Blende im Film: von `vonMs` bis `bisMs` geht die Deckkraft gleichmäßig von `vonWert` zu `bisWert`.
public struct FilmBlende: Hashable, Sendable {
    public var vonMs: Int
    public var bisMs: Int
    public var vonWert: Double
    public var bisWert: Double
}

/// Das Ergebnis von `FilmBau.bauen`: alle drei Stufen, damit niemand sie noch einmal rechnet.
public struct FilmErgebnis: Hashable, Sendable {
    public var rohschnitt: Rohschnitt
    public var bauPlan: BauPlan
    public var film: Film
}

/// Setzt den Film eines Videos aus dem zusammen, was die App hat (Plan, Drehs, Clips, Schnitt-Dokument, Dateien auf dem Gerät).
public enum FilmBau {
    /// Der Rohschnitt rechnet mit Geräten. Die App kennt sie nicht als Dokument; ein einzelnes iPhone steht nur in seinen Clips:
    /// Das Gerät, das die Ereignisse eines Drehs schreibt, ist die Regie (D); jedes andere Gerät hat den Buchstaben aus dem
    /// Namen seiner Clips. Bekannte Geräte (`bekannt`) gehen vor; fehlende werden ergänzt.
    public static func geraete(clips: [Clip], drehs: [DrehMitEreignissen], bekannt: [Geraet] = []) -> [Geraet] {
        var liste = bekannt
        let kennt = Set(bekannt.map(\.id))
        let regien = Set(drehs.compactMap { TakeAbleitung.regieGeraet($0) })
        var gesehen = Set<Kennung>()
        for clip in clips where clip.ziel == .video && !kennt.contains(clip.geraetId) && !gesehen.contains(clip.geraetId) {
            let regie = regien.contains(clip.geraetId)
            guard let buchstabe = regie ? KameraBuchstabe.d : Clipname(text: clip.dateiname)?.geraet else { continue }
            gesehen.insert(clip.geraetId)
            liste.append(Geraet(id: clip.geraetId, name: regie ? "Dieses iPhone" : "iPhone " + buchstabe.rawValue,
                                rolle: regie ? .regie : .kamera, buchstabe: buchstabe))
        }
        return liste
    }

    /// Den Film rechnen.
    /// - Parameters:
    ///   - schnitt: das Schnitt-Dokument des Videos (Haupt-Kamera, Ton-Gerät, Korrekturen); `nil` oder im Papierkorb = keins.
    ///   - vorhandeneDateien: Namen der Dateien, die auf dem Gerät liegen (Originale und Vorschauen).
    ///   - stille, transkripte, sprechstellen, weitereAuslassungen: Auslassungen (DA20, `RohschnittEingabe`); ohne Angabe
    ///     keine Stille. Auslassungen im Schnitt-Dokument mit Zustand „gilt“ wirken immer.
    public static func bauen(
        plan: Plan, drehs: [DrehMitEreignissen], clips: [Clip], geraete: [Geraet] = [], schnitt: SchnittDokument? = nil,
        material: [Material] = [], uhren: [Kennung: DrehUhren] = [:], vorhandeneDateien: Set<String>,
        stille: StilleEinstellung = .aus, transkripte: [Transkript] = [], sprechstellen: [Sprechstelle] = [],
        weitereAuslassungen: [AuslassungsSpanne] = []
    ) -> FilmErgebnis {
        let dokument = schnitt.flatMap { $0.geloeschtAm == nil ? $0 : nil }
        let eingabe = RohschnittEingabe(
            plan: plan, drehs: drehs, clips: clips, geraete: Self.geraete(clips: clips, drehs: drehs, bekannt: geraete),
            hauptKamera: dokument?.hauptKamera ?? .d, tonGeraet: dokument?.tonGeraet ?? .d,
            korrekturen: dokument?.wirksameKorrekturen ?? [], uhren: uhren, material: material.isEmpty ? nil : material,
            stille: stille, transkripte: transkripte, sprechstellen: sprechstellen, weitereAuslassungen: weitereAuslassungen)
        let rohschnitt = Rohschnitt.rechnen(eingabe)
        let bauPlan = BauPlan.bauen(rohschnitt, clips: clips, material: material, vorhandeneDateien: vorhandeneDateien)
        return FilmErgebnis(rohschnitt: rohschnitt, bauPlan: bauPlan, film: Film.aus(bauPlan))
    }
}

/// Die Wiedergabe eines einzelnen Takes (Dreh-Seite): wo seine Datei liegt und welche Stelle zu spielen ist.
public enum TakeWiedergabe {
    /// Die Stelle des Takes in der Datei der Regie (der Take ohne Zugabe, nie über die Datei hinaus). `nil`, wenn die Regie
    /// keine Datei zu diesem Take hat oder die Datei nicht auf dem Gerät liegt.
    public static func stelle(take: Take, dreh: DrehMitEreignissen, clips: [Clip], vorhandeneDateien: Set<String>) -> DateiStelle? {
        let zeit = DrehZeit(dreh: dreh, clips: clips)
        guard let stueck = zeit.regieStueck(take: take, zugabeMs: 0), stueck.dauerMs > 0,
              vorhandeneDateien.contains(stueck.clip.dateiname) else { return nil }
        return DateiStelle(dateiname: stueck.clip.dateiname, vonMs: stueck.vonImClipMs, bisMs: stueck.bisImClipMs)
    }
}
