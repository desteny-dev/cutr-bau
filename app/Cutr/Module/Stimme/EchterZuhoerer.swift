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
}

/// Der echte Zuhörer: Spracherkennung auf dem Gerät (iOS 26, `SpeechAnalyzer` und `SpeechTranscriber`).
/// Zeit 0 ist der Anfang des Tons, den er bekommt. Läuft nur mit Spracherkennung auf dem Gerät; ohne Sprachpaket
/// wird es geladen (einmalig, braucht Netz).
actor EchterZuhoerer: Zuhoerer {
    nonisolated let weg: ZuhoerWeg
    /// Hier läuft der Ton hinein (Weg A: von der Kamera; Weg B: vom eigenen Mikrofon).
    nonisolated let einlass = TonEinlass()

    private var analysator: SpeechAnalyzer?
    private var aufgabe: Task<Void, Never>?
    private var wortFortsetzung: AsyncStream<Wort>.Continuation?
    private var maschine: AVAudioEngine?
    /// Die endgültigen Wörter des letzten Zuhörens (E02).
    private var endgueltig: [Wort] = []

    init(weg: ZuhoerWeg) {
        self.weg = weg
    }

    func starten(sprache: String) async throws -> AsyncStream<Wort> {
        if wortFortsetzung != nil { throw ZuhoererFehler.hoertSchon }

        // Erlaubnis
        let spracheErlaubt = await Self.spracherkennungErlaubt()
        guard spracheErlaubt else { throw ZuhoererFehler.keineErlaubnis }
        if weg == .b {
            let mikroErlaubt = await AVAudioApplication.requestRecordPermission()
            guard mikroErlaubt else { throw ZuhoererFehler.keineErlaubnis }
        }

        // Sprache und Sprachpaket
        guard let ort = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: sprache)) else {
            throw ZuhoererFehler.spracheFehlt(sprache)
        }
        let erkenner = SpeechTranscriber(
            locale: ort, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: [.audioTimeRange])
        do {
            if let anfrage = try await AssetInventory.assetInstallationRequest(supporting: [erkenner]) {
                try await anfrage.downloadAndInstall()
            }
        } catch {
            throw ZuhoererFehler.sonstiges("Das Sprachpaket ließ sich nicht laden: \(error.localizedDescription)")
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [erkenner]) else {
            throw ZuhoererFehler.sonstiges("Die Spracherkennung nennt kein Ton-Format.")
        }

        // Analysator starten
        let analysator = SpeechAnalyzer(modules: [erkenner])
        let eingang = AsyncStream.makeStream(of: AnalyzerInput.self)
        einlass.oeffnen(fortsetzung: eingang.continuation, zielFormat: format)
        do {
            try await analysator.start(inputSequence: eingang.stream)
        } catch {
            einlass.schliessen()
            throw ZuhoererFehler.sonstiges("Die Spracherkennung ließ sich nicht starten: \(error.localizedDescription)")
        }
        self.analysator = analysator

        // Wörter
        let woerter = AsyncStream.makeStream(of: Wort.self)
        wortFortsetzung = woerter.continuation
        let ausgabe = woerter.continuation
        endgueltig = []
        aufgabe = Task {
            var sammler = HoerSammler()
            do {
                for try await ergebnis in erkenner.results {
                    let roh = Self.woerter(aus: ergebnis.text)
                    for wort in sammler.neu(roh, endgueltig: ergebnis.isFinal) {
                        ausgabe.yield(wort)
                    }
                    // E02: Das Transkript bekommt nur, was die Erkennung endgültig gemeldet hat.
                    self.endgueltig = sammler.endgueltigeWoerter
                }
            } catch {
                // Das Ende der Erkennung (auch durch einen Fehler) beendet den Strom unten.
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
        return woerter.stream
    }

    func stoppen() async {
        if let maschine {
            maschine.inputNode.removeTap(onBus: 0)
            maschine.stop()
            self.maschine = nil
        }
        einlass.schliessen()
        if let analysator {
            try? await analysator.finalizeAndFinishThroughEndOfInput()
            self.analysator = nil
        }
        // Die Aufgabe beendet den Strom, sobald die Erkennung fertig ist; hier warten wir darauf.
        if let aufgabe {
            await aufgabe.value
            self.aufgabe = nil
        }
        wortFortsetzung?.finish()
        wortFortsetzung = nil
    }

    /// Nach `stoppen()`: alle Wörter, die die Erkennung endgültig gemeldet hat (nicht die vorläufigen).
    func endgueltigeWoerter() async -> [Wort]? { endgueltig }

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

    private static func spracherkennungErlaubt() async -> Bool {
        await withCheckedContinuation { (fortsetzung: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in
                fortsetzung.resume(returning: status == .authorized)
            }
        }
    }

    /// Wörter mit Zeit aus dem Text eines Ergebnisses (Zeit: Millisekunden ab Anfang des Tons).
    nonisolated static func woerter(aus text: AttributedString) -> [Wort] {
        var liste: [Wort] = []
        for lauf in text.runs {
            guard let bereich = lauf[AttributeScopes.SpeechAttributes.TimeRangeAttribute.self] else { continue }
            let stueck = String(text[lauf.range].characters)
            let von = Int((bereich.start.seconds * 1000).rounded())
            let bis = Int((bereich.end.seconds * 1000).rounded())
            liste.append(contentsOf: WortBildner.woerter(text: stueck, vonMs: von, bisMs: bis))
        }
        return liste
    }
}
