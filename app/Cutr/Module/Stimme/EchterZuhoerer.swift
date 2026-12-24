@preconcurrency import AVFoundation
@preconcurrency import Speech
import Foundation
import DrehKern

/// Welchen Ton der Zuhörer bekommt (Auftrag VG1).
enum ZuhoerWeg: String, Sendable, CaseIterable {
    /// Der Ton der Aufnahme wird abgezweigt und dem Zuhörer gegeben (`EchteKamera.tonEmpfaengerSetzen`, `einlass`).
    case a = "A"
    /// Der Zuhörer nimmt den Ton mit einem eigenen Mikrofon-Zugriff selbst auf.
    case b = "B"

    /// G1 (A5) / G2 (A13): das Wort im Menü „Optionen“ (statt „Weg A/B“); die Wörter stehen nur im Kern.
    var wort: String { ProbeSeitenText.wegName(rawValue) }
}

/// Der echte Zuhörer: Spracherkennung auf dem Gerät (iOS 26, `SpeechAnalyzer` und `SpeechTranscriber`).
/// Zeit 0 ist der Anfang des Tons, den er bekommt. Läuft nur mit Spracherkennung auf dem Gerät; ohne Sprachpaket
/// wird es geladen (einmalig, braucht Netz).
///
/// G1 (A3): Alles Langsame (Erlaubnis, Sprachpaket, Erkenner bauen und vorbereiten) läuft in `vorbereiten` beim Öffnen
/// der Seite und nach jedem Stopp für den nächsten Take; der Start öffnet nur noch den Einlass
/// (`ErkennungsSchritt.wann`). Vorläufige Ergebnisse kommen schnell (`.fastResults`); Stücke ohne Zeit fallen nicht
/// mehr weg (`WortZeiten`). Wo die Zeit bleibt, steht in `messung()`.
actor EchterZuhoerer: Zuhoerer {
    nonisolated let weg: ZuhoerWeg
    /// Hier läuft der Ton hinein (Weg A: von der Kamera; Weg B: vom eigenen Mikrofon).
    nonisolated let einlass = TonEinlass()
    private nonisolated let uhrMs: @Sendable () -> Int

    /// Ein vorbereiteter Erkenner für eine Sprache. Ein Erkenner dient nur einem Zuhören (danach ist er beendet).
    private struct Bereit: @unchecked Sendable {
        let sprache: String
        let erkenner: SpeechTranscriber
        let analysator: SpeechAnalyzer
        let format: AVAudioFormat
        /// Wann die Schritte der Vorbereitung fertig waren (Uhr in ms).
        let punkte: [(ErkennungsSchritt, Int)]
    }

    private var bereit: Bereit?
    private var vorbereitung: (sprache: String, aufgabe: Task<Bereit, any Error>)?
    private var analysator: SpeechAnalyzer?
    private var aufgabe: Task<Void, Never>?
    private var wortFortsetzung: AsyncStream<Wort>.Continuation?
    private var maschine: AVAudioEngine?
    /// Die endgültigen Wörter des letzten Zuhörens (E02).
    private var endgueltig: [Wort] = []
    /// Die Sprache des letzten Zuhörens (für die Vorbereitung des nächsten Takes).
    private var letzteSprache: String?
    private var messwerte = ErkennungsMessung()
    /// Uhr, zu der der Einlass geöffnet wurde (Ersatz, falls noch kein Ton kam).
    private var einlassUhr = 0
    /// Zählt jedes Zuhören; ein Anlauf, der zu spät fertig wird, erkennt daran, dass er nicht mehr gilt.
    private var nummer = 0
    /// So lange wartet „Stopp“ höchstens auf die letzten Wörter (ms).
    private static let endeFristMs = 2000

    init(weg: ZuhoerWeg, uhrMs: @escaping @Sendable () -> Int = GeraetWerte.uhrMs) {
        self.weg = weg
        self.uhrMs = uhrMs
    }

    // MARK: Vorbereiten (beim Öffnen der Seite)

    func vorbereiten(sprache: String) async {
        _ = try? await bereitHolen(sprache: sprache)
    }

    /// Der vorbereitete Erkenner für die Sprache; baut ihn, wenn es keinen gibt, und wartet auf eine laufende Vorbereitung.
    private func bereitHolen(sprache: String) async throws -> Bereit {
        if let bereit, bereit.sprache == sprache { return bereit }
        if let laufend = vorbereitung, laufend.sprache == sprache {
            return try await abholen(laufend.aufgabe, sprache: sprache)
        }
        let weg = self.weg
        let uhr = uhrMs
        let neu = Task<Bereit, any Error> { try await Self.bauen(sprache: sprache, weg: weg, uhrMs: uhr) }
        vorbereitung = (sprache, neu)
        return try await abholen(neu, sprache: sprache)
    }

    private func abholen(_ aufgabe: Task<Bereit, any Error>, sprache: String) async throws -> Bereit {
        do {
            let fertig = try await aufgabe.value
            if vorbereitung?.sprache == sprache { vorbereitung = nil }
            bereit = fertig
            return fertig
        } catch {
            if vorbereitung?.sprache == sprache { vorbereitung = nil }
            throw error
        }
    }

    /// Erlaubnis, Sprachpaket, Erkenner: alles, was dauern darf. Läuft nicht auf dem Haupt-Faden.
    private nonisolated static func bauen(sprache: String, weg: ZuhoerWeg, uhrMs: @Sendable () -> Int) async throws -> Bereit {
        var punkte: [(ErkennungsSchritt, Int)] = []
        // Erlaubnis
        let spracheErlaubt = await spracherkennungErlaubt()
        guard spracheErlaubt else { throw ZuhoererFehler.keineErlaubnis }
        if weg == .b {
            let mikroErlaubt = await AVAudioApplication.requestRecordPermission()
            guard mikroErlaubt else { throw ZuhoererFehler.keineErlaubnis }
        }
        punkte.append((.erlaubnis, uhrMs()))

        // Sprache und Sprachpaket
        guard let ort = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: sprache)) else {
            throw ZuhoererFehler.spracheFehlt(sprache)
        }
        let erkenner = SpeechTranscriber(
            locale: ort, transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults],
            attributeOptions: [.audioTimeRange])
        do {
            if let anfrage = try await AssetInventory.assetInstallationRequest(supporting: [erkenner]) {
                try await anfrage.downloadAndInstall()
            }
        } catch {
            throw ZuhoererFehler.sonstiges("Das Sprachpaket ließ sich nicht laden: \(error.localizedDescription)")
        }
        punkte.append((.sprachpaket, uhrMs()))

        // Erkenner bauen und vorbereiten (lädt das Modell, bevor der erste Ton kommt)
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [erkenner]) else {
            throw ZuhoererFehler.sonstiges("Die Spracherkennung nennt kein Ton-Format.")
        }
        let analysator = SpeechAnalyzer(modules: [erkenner])
        try? await analysator.prepareToAnalyze(in: format)
        punkte.append((.analysator, uhrMs()))
        return Bereit(sprache: sprache, erkenner: erkenner, analysator: analysator, format: format, punkte: punkte)
    }

    // MARK: Start und Stopp

    /// Beginnt zuzuhören. Ist der Erkenner vorbereitet, hört er sofort; sonst läuft die Aufnahme schon, und die Erkennung kommt
    /// dazu, sobald sie bereit ist (24.12.: vorher wartete „Start“ auf das Sprachmodell, und die Seite stand).
    func starten(sprache: String) async throws -> AsyncStream<Wort> {
        if wortFortsetzung != nil { throw ZuhoererFehler.hoertSchon }
        let startUhr = uhrMs()
        letzteSprache = sprache
        nummer += 1
        let meine = nummer
        messwerte = ErkennungsMessung()
        messwerte.merken(.startGetippt, uhrMs: startUhr)
        endgueltig = []
        let woerter = AsyncStream.makeStream(of: Wort.self)
        wortFortsetzung = woerter.continuation
        if bereit?.sprache == sprache {
            do {
                try await anlaufen(sprache: sprache, startUhr: startUhr, nummer: meine, ausgabe: woerter.continuation)
            } catch {
                wortFortsetzung = nil
                throw error
            }
        } else {
            Protokoll.schreib("stimme", "noch nicht vorbereitet, kommt dazu")
            Task {
                do {
                    try await self.anlaufen(sprache: sprache, startUhr: startUhr, nummer: meine, ausgabe: woerter.continuation)
                } catch {
                    Protokoll.schreib("stimme", "hört nicht mit: \(ProbeAblauf.text(error))")
                    woerter.continuation.finish()
                }
            }
        }
        return woerter.stream
    }

    /// Holt den Erkenner (wartet auf eine laufende Vorbereitung), öffnet den Einlass und schickt die Wörter in `ausgabe`.
    private func anlaufen(sprache: String, startUhr: Int, nummer meine: Int, ausgabe: AsyncStream<Wort>.Continuation) async throws {
        let warBereit = bereit?.sprache == sprache
        let fertig = try await bereitHolen(sprache: sprache)
        // Inzwischen gestoppt: Der Erkenner bleibt für den nächsten Take.
        guard meine == nummer else { return }
        // Der Erkenner dient nur diesem Zuhören.
        bereit = nil
        // Musste der Start auf die Vorbereitung warten, zeigt die Messung, welcher Schritt ihn aufhielt.
        if !warBereit {
            for (schritt, uhr) in fertig.punkte where uhr >= startUhr { messwerte.merken(schritt, uhrMs: uhr) }
        }

        // Einlass öffnen und Erkenner starten
        let eingang = AsyncStream.makeStream(of: AnalyzerInput.self)
        einlass.oeffnen(fortsetzung: eingang.continuation, zielFormat: fertig.format)
        do {
            try await fertig.analysator.start(inputSequence: eingang.stream)
        } catch {
            einlass.schliessen()
            throw ZuhoererFehler.sonstiges("Die Spracherkennung ließ sich nicht starten: \(error.localizedDescription)")
        }
        // Während des Startens gestoppt: Der Einlass ist schon zu, dieser Erkenner wird nicht mehr gebraucht.
        guard meine == nummer else {
            await fertig.analysator.cancelAndFinishNow()
            return
        }
        self.analysator = fertig.analysator
        einlassUhr = uhrMs()
        messwerte.merken(.einlass, uhrMs: einlassUhr)
        Protokoll.schreib("stimme", "hört zu nach \(einlassUhr - startUhr) ms (vorbereitet: \(warBereit))")

        // Wörter
        let erkenner = fertig.erkenner
        let einlass = self.einlass
        aufgabe = Task {
            var sammler = HoerSammler()
            do {
                for try await ergebnis in erkenner.results {
                    let jetzt = self.uhrMs()
                    if !ergebnis.isFinal { self.messwerte.merken(.erstesVorlaeufig, uhrMs: jetzt) }
                    let roh = Self.woerter(aus: ergebnis.text, bereich: ergebnis.range)
                    let versatz = einlass.versatzMs
                    for wort in sammler.neu(roh, endgueltig: ergebnis.isFinal) {
                        ausgabe.yield(Self.verschoben(wort, um: versatz))
                        self.gemeldet(wort, uhrMs: jetzt)
                    }
                    // E02: Das Transkript bekommt nur, was die Erkennung endgültig gemeldet hat.
                    self.endgueltig = sammler.endgueltigeWoerter.map { Self.verschoben($0, um: versatz) }
                }
            } catch {
                // Das Ende der Erkennung (auch durch einen Fehler) beendet den Strom unten.
                Protokoll.schreib("stimme", "Erkennung endete: \(error.localizedDescription)")
            }
            ausgabe.finish()
        }

        // Weg B: eigenes Mikrofon
        if weg == .b {
            do {
                try mikrofonStarten()
            } catch {
                await stoppen()
                throw ZuhoererFehler.sonstiges("Das Mikrofon ließ sich nicht öffnen: \(error.localizedDescription)")
            }
        }
    }

    /// Ein Wort, dessen Zeit ab dem Anfang der Aufnahme zählt.
    private nonisolated static func verschoben(_ wort: Wort, um ms: Int) -> Wort {
        guard ms > 0 else { return wort }
        var neu = wort
        neu.vonMs += ms
        neu.bisMs += ms
        return neu
    }

    func stoppen() async {
        nummer += 1
        let getippt = uhrMs()
        if let maschine {
            maschine.inputNode.removeTap(onBus: 0)
            maschine.stop()
            self.maschine = nil
        }
        if let ton = einlass.ersterTonUhrMs { messwerte.merken(.ersterTon, uhrMs: ton) }
        einlass.schliessen()
        // Die letzten Wörter dürfen kurz nachkommen; „Stopp“ wartet nie länger als die Frist.
        let analysator = self.analysator
        let aufgabe = self.aufgabe
        self.analysator = nil
        self.aufgabe = nil
        let rechtzeitig = await mitFrist(Self.endeFristMs) {
            if let analysator { try? await analysator.finalizeAndFinishThroughEndOfInput() }
            if let aufgabe { await aufgabe.value }
        }
        if !rechtzeitig {
            aufgabe?.cancel()
            Task.detached { await analysator?.cancelAndFinishNow() }
        }
        Protokoll.schreib("stimme", "Stopp nach \(uhrMs() - getippt) ms, rechtzeitig: \(rechtzeitig)")
        wortFortsetzung?.finish()
        wortFortsetzung = nil
        // Den nächsten Take schon vorbereiten (ohne darauf zu warten).
        if let sprache = letzteSprache, bereit == nil, vorbereitung == nil {
            Task { await self.vorbereiten(sprache: sprache) }
        }
    }

    /// Nach `stoppen()`: alle Wörter, die die Erkennung endgültig gemeldet hat (nicht die vorläufigen).
    func endgueltigeWoerter() async -> [Wort]? { endgueltig }

    /// Was beim letzten Zuhören gemessen wurde (A3: wo die Zeit bleibt).
    func messung() -> ErkennungsMessung {
        var m = messwerte
        if let ton = einlass.ersterTonUhrMs { m.merken(.ersterTon, uhrMs: ton) }
        return m
    }

    private func gemeldet(_ wort: Wort, uhrMs jetzt: Int) {
        if let ton = einlass.ersterTonUhrMs { messwerte.merken(.ersterTon, uhrMs: ton) }
        let tonAnfang = einlass.ersterTonUhrMs ?? einlassUhr
        messwerte.wortGemeldet(wort, uhrMs: jetzt, tonAnfangUhrMs: tonAnfang)
    }

    // MARK: Weg B

    private func mikrofonStarten() throws {
        let maschine = AVAudioEngine()
        let eingang = maschine.inputNode
        let format = eingang.outputFormat(forBus: 0)
        eingang.installTap(onBus: 0, bufferSize: 4096, format: format, block: Self.abgriff(einlass))
        maschine.prepare()
        try maschine.start()
        self.maschine = maschine
    }

    // MARK: Hilfen

    /// Der Abgriff am Mikrofon läuft auf dem Ton-Faden, nicht auf dem Zuhörer; darum wird er außerhalb des Akteurs gebaut.
    nonisolated private static func abgriff(_ tor: TonEinlass) -> @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void {
        { puffer, _ in tor.einspeisen(puffer) }
    }

    private nonisolated static func spracherkennungErlaubt() async -> Bool {
        await withCheckedContinuation { (fortsetzung: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in
                fortsetzung.resume(returning: status == .authorized)
            }
        }
    }

    /// Millisekunden einer Zeit der Erkennung; nil, wenn sie keine Zahl ist.
    nonisolated static func ms(_ zeit: CMTime) -> Int? {
        guard zeit.isValid, zeit.isNumeric else { return nil }
        let s = zeit.seconds
        guard s.isFinite else { return nil }
        return Int((s * 1000).rounded())
    }

    /// Wörter mit Zeit aus dem Text eines Ergebnisses (Zeit: Millisekunden ab Anfang des Tons). Stücke ohne Zeit
    /// bekommen die Lücke zwischen ihren Nachbarn (`WortZeiten`), statt wegzufallen.
    nonisolated static func woerter(aus text: AttributedString, bereich: CMTimeRange) -> [Wort] {
        var stuecke: [WortZeiten.Stueck] = []
        for lauf in text.runs {
            let stueck = String(text[lauf.range].characters)
            if let zeit = lauf[AttributeScopes.SpeechAttributes.TimeRangeAttribute.self],
               let von = ms(zeit.start), let bis = ms(zeit.end) {
                stuecke.append(WortZeiten.Stueck(text: stueck, vonMs: von, bisMs: bis))
            } else {
                stuecke.append(WortZeiten.Stueck(text: stueck))
            }
        }
        let von = ms(bereich.start) ?? stuecke.compactMap { $0.vonMs }.min() ?? 0
        let bis = ms(bereich.end) ?? stuecke.compactMap { $0.bisMs }.max() ?? von
        return WortZeiten.woerter(stuecke: stuecke, ergebnisVonMs: von, ergebnisBisMs: max(von, bis))
    }
}
