import SwiftUI
import DrehKern

// Die Hör-Probe auf der neuen Aufnahme-Seite (Auftrag D5, Punkt 10): Hier steht, wie aus dem `ProbeAblauf` die Ansicht des Kerns
// (`AufnahmeAnsicht`) wird und was die Knöpfe tun. Der Ablauf selbst (Messung, Weg, Kopplung) ist unverändert; geändert ist nur,
// was man sieht. Alle Regeln (Zustand, Zeilen, Knöpfe, Warnungen) stehen im Kern.

extension ProbeAblauf {
    /// Das iPhone allein ist die Regie und die einzige Kamera: Buchstabe D wie bei der Kopplung ohne Kamera-Wahl.
    private static let geraetBuchstabe: KameraBuchstabe = .d

    /// Die Phase der Probe als Phase der Steuerung (der Kern macht daraus den Zustand der Seite).
    var aufnahmePhase: SteuerungsPhase {
        switch phase {
        case .bereitet, .bereit, .fehler: return .bereit
        case .laeuft, .stoppt: return .aufnahme
        case .fertig: return .fertig
        }
    }

    /// Letzter Zustand des iPhones. nil, solange nichts gemessen ist (Simulator: Akku 0 %, Speicher 0 GB): Dann gibt es keine Warnung.
    var aufnahmeZustand: GeraetZustand? {
        if akkuProzent == 0 && speicherFreiGB == 0 { return nil }
        let bytes = Int((speicherFreiGB * 1_000_000_000).rounded())
        let messung = KameraZustand(
            akkuProzent: akkuProzent, laedt: GeraetWerte.akku().laedt, speicherFreiBytes: bytes, hitze: hitze,
            verloreneBilder: 0, nimmtAuf: phase == .laeuft)
        return KameraWerte.geraetZustand(messung, lage: .quer, kameraBereit: true)
    }

    /// Alles, was die Seite zeigt, vom Kern gebaut.
    func aufnahmeAnsicht() -> AufnahmeAnsicht {
        let nimmtAuf = phase == .laeuft || phase == .stoppt
        let geraet = AufnahmeGeraet(
            buchstabe: Self.geraetBuchstabe, name: "Dieses iPhone", istRegie: true,
            stand: nimmtAuf ? .nimmtAuf : .bereit, zustand: aufnahmeZustand, bildGewaehlt: true)
        var satz: Int?
        if nimmtAuf { satz = aktuellerSatz }
        var ansicht = AufnahmeAnsicht.bauen(
            phase: aufnahmePhase, teilNummer: nil, takeNummer: nil, zeitText: ProbeSeite.zeitText(dauerS),
            countdownRestMs: nil, satz: satz, saetze: saetze, vonVornMoeglich: false,
            bilanzText: aufnahmeBilanz, geraete: [geraet], gewaehlt: nil)
        ansicht.kopf = "Probe · \(art.titel)"
        return ansicht
    }

    /// Nach dem Durchgang: wo er liegt.
    var aufnahmeBilanz: String {
        guard phase == .fertig else { return "" }
        return "Fertig · Ordner \(ordnerName)"
    }

    /// Der Satz zur Vorbereitung oder zu einem Fehler; nil, wenn es nichts zu sagen gibt.
    var aufnahmeStatus: String? {
        switch phase {
        case .bereitet: return "Die Kamera wird vorbereitet …"
        case .bereit: return meldung.isEmpty ? nil : meldung
        case .fehler(let satz): return "Fehler: \(satz)"
        case .laeuft, .stoppt, .fertig: return nil
        }
    }

    /// Knöpfe, die gerade nichts tun dürfen.
    var aufnahmeGesperrt: Set<AufnahmeKnopf> {
        switch phase {
        case .bereitet: return [.start]
        case .stoppt: return [.stopp, .weiter, .nochmal]
        case .bereit, .laeuft, .fertig, .fehler: return []
        }
    }

    /// Was ein Tipp auf einen Knopf tut. „Nochmal“ springt während des Durchgangs an den Anfang des Satzes; danach startet es einen neuen.
    func aufnahmeAktion(_ knopf: AufnahmeKnopf) {
        switch knopf {
        case .start:
            Task { await self.starten() }
        case .stopp:
            Task { await self.stoppen() }
        case .weiter:
            weiter()
        case .nochmal:
            if phase == .laeuft {
                nochmal()
            } else {
                Task { await self.starten() }
            }
        case .vonVorn:
            break
        }
    }

    /// Die Kennung eines Knopfs für den Bedien-Test: die bisherigen Kennungen der Probe bleiben.
    static func aufnahmeKennung(_ knopf: AufnahmeKnopf) -> String {
        switch knopf {
        case .start, .stopp: return Bedienkennung.probeStartStopp
        case .nochmal: return Bedienkennung.probeNochmal
        case .weiter: return Bedienkennung.probeWeiter
        case .vonVorn: return Bedienkennung.aufnahme("knopf_" + knopf.rawValue)
        }
    }
}
