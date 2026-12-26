@preconcurrency import AVFoundation
import Foundation
import Observation
import Photos
import UIKit
import DrehKern

/// „Film sichern“: baut aus dem Rohschnitt eine Datei in voller Größe und legt sie in Fotos.
/// Dieselbe Komposition wie der Spieler (`FilmKomposition`).
/// Auftrag SI: Das Format wird vorher gefragt (Kern `SicherFormat.reihenfolge`: HEVC, wenn das Gerät es für diesen Film kann,
/// sonst H.264); geht ein Format beim Bauen nicht, kommt das nächste. Geht keins, stehen Formate und Stücke im Protokoll, und der
/// Nutzer liest einen deutschen Satz (nie den englischen Text von AVFoundation). Der Sicherer kennt den Film des Schnitts
/// (`setzen`), damit der Knopf oben rechts auf der Film-Seite ohne den Schnitt sichern kann.
@MainActor
@Observable
final class FilmSicherer {
    enum Stand: Equatable {
        case bereit
        case baut
        case fertig
        case fehler(String)
    }

    private(set) var stand: Stand = .bereit
    /// 0 … 1, solange gebaut wird.
    private(set) var fortschritt: Double = 0
    /// Auftrag SI: Nach dem Sichern: so lang ist der Film in Fotos (ms; gelesen aus Fotos, wenn Cutr dort lesen darf, sonst aus der
    /// Datei, die nach Fotos ging) und so lang war er im Schnitt.
    private(set) var gesichertMs: Int?
    private(set) var gesichertFilmMs: Int?
    /// Wie groß das Bild der Datei ist („4K“); nil, wenn sie es nicht sagt.
    private(set) var gesichertGroesse: String?
    /// Kommt `gesichertMs` aus Fotos (sonst aus der Datei, weil Cutr Fotos nicht lesen darf)? Dann misst der Rundgang selbst nach.
    private(set) var gesichertAusFotos = false
    /// Der Film, den „Film sichern“ sichert: derselbe, den der Schnitt zeigt (`SchnittArbeit` setzt ihn bei jeder Änderung).
    private(set) var quelle: FilmQuelle = .leer
    private var arbeit: Task<Void, Never>?
    /// Auftrag UE: läuft, bevor gebaut wird: Der Schnitt hält seinen Film an (`SchnittArbeit`). Sonst liest der Spieler dieselben
    /// Dateien, während der Bau sie braucht.
    @ObservationIgnored var vorSichern: (@MainActor () -> Void)?
    /// Nur Katalog: Der Knopf sieht aktiv aus, obwohl es keine Dateien gibt.
    private let stillAktiv: Bool

    /// - Parameters:
    ///   - stand: wo das Sichern steht; anders als `.bereit` nur für den Katalog (ein stehendes Bild ohne Bau).
    ///   - fortschritt: 0 … 1, nur für den Katalog.
    ///   - aktiv: nur für den Katalog: der Knopf aktiv, ohne dass es etwas zu sichern gibt.
    ///   - gesichertMs, gesichertFilmMs, ausFotos, groesse: nur für den Katalog (was nach dem Sichern dasteht).
    init(still stand: Stand = .bereit, fortschritt: Double = 0, aktiv: Bool = false, gesichertMs: Int? = nil,
         gesichertFilmMs: Int? = nil, ausFotos: Bool = true, groesse: String? = nil) {
        self.stand = stand
        self.fortschritt = fortschritt
        stillAktiv = aktiv
        self.gesichertMs = gesichertMs
        self.gesichertFilmMs = gesichertFilmMs
        gesichertAusFotos = ausFotos
        gesichertGroesse = groesse
    }

    /// Es gibt etwas zu sichern und gerade baut nichts (der Knopf ist dann aktiv).
    var kannSichern: Bool {
        stand != .baut && (stillAktiv || (quelle.ordner != nil && !quelle.film.istLeer))
    }

    /// Der Film des Schnitts ist geladen oder hat sich geändert. Nur wenn er anders ist, gehen Fertig und Fehler weg (er darf neu
    /// gesichert werden); kommt man in den Schnitt zurück, ohne etwas zu ändern, bleibt die Karte stehen.
    func setzen(_ neu: FilmQuelle) {
        let anders = neu.film != quelle.film
        quelle = neu
        if anders { zuruecksetzen() }
    }

    func sichern() {
        guard stand != .baut, let ordner = quelle.ordner, !quelle.film.istLeer else { return }
        let film = quelle.film
        vorSichern?()
        stand = .baut
        fortschritt = 0
        gesichertMs = nil
        gesichertFilmMs = nil
        gesichertAusFotos = false
        gesichertGroesse = nil
        arbeit = Task { await self.bauen(film: film, ordner: ordner) }
    }

    func abbrechen() {
        arbeit?.cancel()
    }

    /// Der Film hat sich geändert: Es darf neu gesichert werden.
    func zuruecksetzen() {
        if stand != .baut { stand = .bereit }
    }

    private func bauen(film: Film, ordner: URL) async {
        // Gleich wieder abgebrochen: Dann fragt Cutr auch nicht mehr nach Fotos.
        guard !Task.isCancelled else {
            stand = .bereit
            return
        }
        let erlaubnis = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard erlaubnis == .authorized || erlaubnis == .limited else {
            stand = .fehler(FilmSichernText.fotosNichtErlaubt)
            return
        }
        let ziel = FileManager.default.temporaryDirectory.appendingPathComponent("Cutr-" + UUID().uuidString + ".mov")
        // Der Bildschirm bleibt an, sonst hält das iPhone den Bau an.
        UIApplication.shared.isIdleTimerDisabled = true
        defer {
            UIApplication.shared.isIdleTimerDisabled = false
            try? FileManager.default.removeItem(at: ziel)
        }
        let beginn = GeraetWerte.uhrMs()
        let aufbau = await FilmKomposition.bauen(film: film, ordner: ordner)
        let stuecke = aufbau.stueckZeilen.joined(separator: " | ")
        guard !Task.isCancelled else {
            stand = .bereit
            return
        }
        guard aufbau.hatBild else {
            Protokoll.schreib("film", "Sichern ging nicht: kein Bild aus einer Datei. Stücke: " + stuecke)
            stand = .fehler(FilmSichernText.keinBild)
            return
        }
        // Vorher fragen, was geht: HEVC nur, wenn das Gerät es für diesen Film kann (der Simulator oft nicht).
        let hevcGeht = await AVAssetExportSession.compatibility(
            ofExportPreset: Self.voreinstellung(.hevc), with: aufbau.komposition, outputFileType: .mov)
        let formate = SicherFormat.reihenfolge(hevcGeht: hevcGeht)
        let formatText = formate.map { $0.name }.joined(separator: ", ")
        Protokoll.schreib("film", "Sichern: \(film.dauerMs) ms Film, Formate \(formatText). Stücke: \(stuecke)")
        var gebaut: SicherFormat?
        for format in formate {
            try? FileManager.default.removeItem(at: ziel)
            fortschritt = 0
            do {
                try await exportieren(aufbau, format: format, nach: ziel)
                gebaut = format
                break
            } catch {
                if error is CancellationError || Task.isCancelled {
                    stand = .bereit
                    return
                }
                Protokoll.schreib("film", "Sichern als \(format.name) ging nicht: \(error). Stücke: " + stuecke)
            }
        }
        guard let gebaut else {
            stand = .fehler(FilmSichernText.bauGingNicht)
            return
        }
        let dateiMs = await Self.laengeMs(ziel)
        let groesse = await Self.groesse(ziel)
        do {
            let kennung = try await Self.inFotosLegen(ziel)
            let inFotosMs = await Self.laengeInFotos(kennung)
            let laenge = inFotosMs ?? dateiMs
            let passt = laenge.map { GesichertLaenge.passt(gesichertMs: $0, filmMs: film.dauerMs) } ?? false
            let fotosText = inFotosMs.map { String($0) + " ms" } ?? "nicht lesbar"
            let dateiText = dateiMs.map { String($0) + " ms" } ?? "nicht lesbar"
            let passtText = passt ? "passt" : "passt NICHT"
            let dauer = GeraetWerte.uhrMs() - beginn
            Protokoll.schreib("film", "gesichert als \(gebaut.name): \(film.stuecke.count) Stücke, \(film.dauerMs) ms Film, "
                + "in Fotos \(fotosText), Datei \(dateiText), Länge \(passtText), nach \(dauer) ms")
            gesichertMs = laenge
            gesichertFilmMs = film.dauerMs
            gesichertAusFotos = inFotosMs != nil
            gesichertGroesse = groesse
            stand = .fertig
        } catch {
            Protokoll.schreib("film", "In Fotos legen ging nicht (\(gebaut.name)): \(error)")
            stand = .fehler(FilmSichernText.fotosGingNicht)
        }
    }

    /// Ein Versuch in einem Format: jedes Mal ein neuer Bau (ein gescheiterter lässt sich nicht noch einmal starten).
    private func exportieren(_ aufbau: FilmAufbau, format: SicherFormat, nach ziel: URL) async throws {
        guard let bau = AVAssetExportSession(asset: aufbau.komposition, presetName: Self.voreinstellung(format)) else {
            throw SichernFehler.keinBau(format.name)
        }
        // Dieselben Blenden wie im Spieler (Schnitte „Über Schwarz“).
        bau.videoComposition = aufbau.bild
        bau.audioMix = aufbau.ton
        let melder = Task {
            for await zustand in bau.states(updateInterval: 0.2) {
                if case .exporting(let stelle) = zustand { self.fortschritt = stelle.fractionCompleted }
            }
        }
        defer { melder.cancel() }
        try await bau.export(to: ziel, as: .mov)
    }

    private enum SichernFehler: Error {
        /// AVFoundation gab für diese Voreinstellung keinen Bau her.
        case keinBau(String)
    }

    /// Die Voreinstellung von AVFoundation zu einem Format (voller Größe).
    private static func voreinstellung(_ format: SicherFormat) -> String {
        switch format {
        case .hevc: return AVAssetExportPresetHEVCHighestQuality
        case .h264: return AVAssetExportPresetHighestQuality
        }
    }

    /// Die Länge einer Datei (ms); nil, wenn sie sich nicht lesen lässt.
    private nonisolated static func laengeMs(_ datei: URL) async -> Int? {
        guard let dauer = try? await AVURLAsset(url: datei).load(.duration), dauer.seconds.isFinite else { return nil }
        return Int((dauer.seconds * 1000).rounded())
    }

    /// Wie groß das Bild einer Datei ist, in dem Wort, das der Nutzer kennt (Kern `SchnittTexte.aufloesung`).
    private nonisolated static func groesse(_ datei: URL) async -> String? {
        guard let spur = try? await AVURLAsset(url: datei).loadTracks(withMediaType: .video).first,
              let mass = try? await spur.load(.naturalSize) else { return nil }
        return SchnittTexte.aufloesung(breite: Int(abs(mass.width).rounded()), hoehe: Int(abs(mass.height).rounded()))
    }

    /// Fotos ruft den Block auf einem eigenen Faden; darum steht er außerhalb des Haupt-Akteurs. Gibt die Kennung des neuen
    /// Eintrags in Fotos zurück (nil, wenn Fotos sie nicht nennt).
    private nonisolated static func inFotosLegen(_ datei: URL) async throws -> String? {
        let kennung = Einmalig<String>()
        try await PHPhotoLibrary.shared().performChanges { @Sendable in
            let auftrag = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: datei)
            if let neu = auftrag?.placeholderForCreatedAsset?.localIdentifier { kennung.setzen(neu) }
        }
        return await kennung.warten(hoechstensMs: 500)
    }

    /// Auftrag SI: die Länge des Films, wie er in Fotos liegt (ms). Nur, wenn Cutr Fotos schon lesen darf (der Rundgang erteilt
    /// das Recht); gefragt wird dafür nie. Sonst nil.
    private nonisolated static func laengeInFotos(_ kennung: String?) async -> Int? {
        guard let kennung, PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized,
              let eintrag = PHAsset.fetchAssets(withLocalIdentifiers: [kennung], options: nil).firstObject else { return nil }
        return Int((eintrag.duration * 1000).rounded())
    }
}
