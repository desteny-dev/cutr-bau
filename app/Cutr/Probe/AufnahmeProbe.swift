import SwiftUI
import DrehKern

// Die Hör-Probe auf der Dreh-Seite (Auftrag D5, Punkt 10; seit G1 dieselbe Seite wie der Dreh, `DrehSeitenAnsicht`): Hier steht,
// wie aus dem `ProbeAblauf` die Eingabe der Dreh-Seite wird und was die Knöpfe tun. Der Ablauf selbst (Messung, Weg, Kopplung) ist unverändert; geändert ist nur,
// was man sieht. Alle Regeln (Zustand, Zeilen, Knöpfe, Warnungen) stehen im Kern.

extension ProbeAblauf {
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

    /// G1 (A4/A5): Was die Dreh-Seite für die Probe zeigt: dieselbe Seite wie im Dreh (Timeline, Text, Knöpfe, Menü „Optionen“),
    /// mit dem Probe-Text als Plan. Teil, Satz und Zeiger rechnet der Kern (`ProbePlan`).
    func seitenEingabe() -> DrehSeitenEingabe {
        let nimmtAuf = phase == .laeuft || phase == .stoppt
        let stand = ProbePlan.stand(
            phase: aufnahmePhase, satzIndex: nimmtAuf ? aktuellerSatz : nil, plan: plan, textModus: art.textModus,
            zeitText: DauerText.uhr(ms: dauerS * 1000), bilanzText: aufnahmeBilanz)
        var teil: Int?
        if nimmtAuf { teil = ProbePlan.stelle(satzIndex: aktuellerSatz, plan: plan)?.teilIndex }
        var eingabe = DrehSeitenEingabe(stand: stand, plan: plan, tempo: nil, takes: [:])
        eingabe.textModus = art.textModus
        eingabe.schriftStufe = schriftStufe
        eingabe.geraetZustand = aufnahmeZustand
        eingabe.meldung = aufnahmeStatus
        eingabe.beschaeftigt = phase == .stoppt
        eingabe.kameraBereit = phase != .bereitet
        eingabe.timeline = ProbePlan.timeline(plan: plan, teilIndex: teil, msImTeil: laufMs - teilBeginnMs)
        eingabe.probe = true
        eingabe.bildHilfen = ausruestung.vorschau.bildHilfen
        return eingabe
    }

    /// Nach dem Durchgang: wo er liegt.
    var aufnahmeBilanz: String {
        guard phase == .fertig else { return "" }
        let fertig = "Fertig · Ordner \(ordnerName)"
        return erkennungZeile.isEmpty ? fertig : fertig + " · " + erkennungZeile
    }

    /// Der Satz über den Knöpfen: vor dem Start wozu die Seite da ist (G2, A13) oder eine Meldung, sonst ein Fehler; nil, wenn es
    /// nichts zu sagen gibt. Während die Kamera vorbereitet wird, ist „Start“ gesperrt; der Satz bleibt die Erklärung (G1M).
    var aufnahmeStatus: String? {
        switch phase {
        case .bereitet: return ProbeSeitenText.vorDemStart(meldung: "")
        case .bereit: return ProbeSeitenText.vorDemStart(meldung: meldung)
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
