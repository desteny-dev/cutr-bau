@preconcurrency import AVFoundation
import Foundation
import Observation
import Photos
import UIKit
import DrehKern

/// „Film sichern“: baut aus dem Rohschnitt eine Datei in voller Größe (HEVC) und legt sie in Fotos.
/// Dieselbe Komposition wie der Spieler (`FilmKomposition`).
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
    private var arbeit: Task<Void, Never>?

    /// - Parameters:
    ///   - stand: wo das Sichern steht; anders als `.bereit` nur für den Katalog (ein stehendes Bild ohne Bau).
    ///   - fortschritt: 0 … 1, nur für den Katalog.
    init(still stand: Stand = .bereit, fortschritt: Double = 0) {
        self.stand = stand
        self.fortschritt = fortschritt
    }

    func sichern(_ quelle: FilmQuelle) {
        guard stand != .baut, let ordner = quelle.ordner, !quelle.film.istLeer else { return }
        stand = .baut
        fortschritt = 0
        arbeit = Task { await self.bauen(film: quelle.film, ordner: ordner) }
    }

    func abbrechen() {
        arbeit?.cancel()
    }

    /// Der Film hat sich geändert: Es darf neu gesichert werden.
    func zuruecksetzen() {
        if stand != .baut { stand = .bereit }
    }

    private func bauen(film: Film, ordner: URL) async {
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
        do {
            let aufbau = await FilmKomposition.bauen(film: film, ordner: ordner)
            guard let bau = AVAssetExportSession(asset: aufbau.komposition, presetName: AVAssetExportPresetHEVCHighestQuality) else {
                stand = .fehler(FilmSichernText.bauGingNicht)
                return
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
            try await Self.inFotosLegen(ziel)
            Protokoll.schreib("film", "gesichert: \(film.stuecke.count) Stücke, \(film.dauerMs) ms Film in \(GeraetWerte.uhrMs() - beginn) ms")
            stand = .fertig
        } catch is CancellationError {
            stand = .bereit
        } catch {
            if Task.isCancelled {
                stand = .bereit
                return
            }
            Protokoll.schreib("film", "Sichern ging nicht: \(error)")
            stand = .fehler(FilmSichernText.bauGingNicht + " " + error.localizedDescription)
        }
    }

    /// Fotos ruft den Block auf einem eigenen Faden; darum steht er außerhalb des Haupt-Akteurs.
    private nonisolated static func inFotosLegen(_ datei: URL) async throws {
        try await PHPhotoLibrary.shared().performChanges { @Sendable in
            _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: datei)
        }
    }
}
