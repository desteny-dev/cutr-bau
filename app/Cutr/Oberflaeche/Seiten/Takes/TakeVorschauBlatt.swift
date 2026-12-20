import SwiftUI
import DrehKern

// Auftrag DA14, Konzept DA 4.5, 4.6 und 4.11: die Vorschau eines Takes im Blatt. Oben der Film und die Pfeile zum Nachbar-Take,
// darunter die kleine Timeline mit den zwei Griffen, die gehörten Wörter, die Kamera (bei mehreren iPhones) und die Bewertung:
// ◇ die Empfehlung (Regel, später Claude) und ◆ deine Bewertung stehen getrennt, du bestätigst oder änderst sie.
// Das Blatt rechnet nichts: Grenzen, Wörter, Kameras und Bewertung kommen aus dem Kern (`TakeVorschau`, `TakeBlick`).

struct TakeVorschauBlatt: View {
    let lage: TakeLage
    let jetzt: () -> Zeitpunkt
    let still: Bool
    let tippen: ([Ereignis]) -> Void
    /// Welcher Take offen ist; die Pfeile wechseln ihn, ohne das Blatt zu schließen.
    @State private var takeId: Kennung

    init(lage: TakeLage, takeId: Kennung, jetzt: @escaping () -> Zeitpunkt, still: Bool, tippen: @escaping ([Ereignis]) -> Void) {
        self.lage = lage
        self.jetzt = jetzt
        self.still = still
        self.tippen = tippen
        _takeId = State(initialValue: takeId)
    }

    var body: some View {
        TakeRueckgaengig(lage: lage, jetzt: jetzt, tippen: tippen) { tippe in
            ScrollView {
                VStack(alignment: .leading, spacing: Abstand.normal) {
                    if let vorschau = lage.vorschau(takeId) {
                        VorschauInhalt(lage: lage, vorschau: vorschau, jetzt: jetzt, still: still, tippe: tippe, wechsle: { takeId = $0 })
                    } else {
                        verworfen(tippe)
                    }
                }
                .padding(.bottom, Mass.platzUnten)
            }
            .scrollIndicators(.hidden)
        }
    }

    /// Der Take ist verworfen (vielleicht gerade eben): die leere Stelle holt ihn zurück.
    private func verworfen(_ tippe: @escaping TakeTippe) -> some View {
        Eingang(TakeSeitenText.zurueckholen, symbol: "arrow.uturn.backward", kennung: Bedienkennung.takes("zurueckholen")) {
            guard let tipp = lage.zurueckholen(takeId: takeId, jetzt: jetzt()) else { return }
            tippe([tipp], TakeSeitenText.zurueckgeholt)
        }
    }
}

/// Was im Blatt steht, wenn es den Take gibt.
struct VorschauInhalt: View {
    let lage: TakeLage
    let vorschau: TakeVorschau
    let jetzt: () -> Zeitpunkt
    let still: Bool
    let tippe: TakeTippe
    let wechsle: (Kennung) -> Void

    private var blick: TakeBlick? { lage.takeBlick(vorschau.takeId) }

    var body: some View {
        kopf
        film
        leiste
        woerter
        kamera
        bewertung
        knoepfe
    }

    // MARK: Kopf mit den Pfeilen

    private var kopf: some View {
        HStack(spacing: Abstand.mittel) {
            if let voriger = vorschau.voriger {
                RundKnopf(symbol: "chevron.left", vorlesen: TakeSeitenText.vorigerTake, kennung: Bedienkennung.takes("voriger")) {
                    wechsle(voriger)
                }
            }
            VStack(alignment: .leading, spacing: Abstand.klein) {
                Text(blick?.markeText ?? vorschau.titel)
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                Nebentext(vorschau.titel)
                if let empfehlung = lage.wahl(vorschau.bereichId)?.empfehlungText {
                    Nebentext(empfehlung)
                }
            }
            Spacer(minLength: Abstand.mittel)
            if let naechster = vorschau.naechster {
                RundKnopf(symbol: "chevron.right", vorlesen: TakeSeitenText.naechsterTake, kennung: Bedienkennung.takes("naechster")) {
                    wechsle(naechster)
                }
            }
        }
    }

    // MARK: Film

    @ViewBuilder
    private var film: some View {
        if let stelle = lage.abspielStelle(takeId: vorschau.takeId) {
            if still {
                WiedergabeAnsicht(still: TakeQuelle.stillFilm(stelle))
            } else {
                // Der Spieler lädt einmal: eine andere Stelle (Griff gezogen, andere Kamera, anderer Take) ist ein neuer Spieler.
                WiedergabeAnsicht(quelle: TakeQuelle.film(stelle)).id(stelle)
            }
        }
    }

    // MARK: Timeline mit den Griffen

    private var leiste: some View {
        Karte {
            KartenBlock {
                GriffLeiste(streifen: vorschau.streifen, fenster: vorschau.fenster, griffe: vorschau.griffe) { von, bis in
                    guard let tipp = lage.ziehen(takeId: vorschau.takeId, vonMs: von, bisMs: bis, jetzt: jetzt()) else { return }
                    tippe([tipp], nil)
                }
                HStack {
                    Nebentext(DauerText.uhr(ms: vorschau.griffe.vonMs))
                    Spacer(minLength: Abstand.mittel)
                    Nebentext(vorschau.dauerText)
                    Spacer(minLength: Abstand.mittel)
                    Nebentext(DauerText.uhr(ms: vorschau.griffe.bisMs))
                }
                if vorschau.zurueckAufErkanntSichtbar {
                    Knopf(TakeSeitenText.zurueckAufErkannt, symbol: "arrow.uturn.backward", art: .neben) {
                        guard let tipp = lage.zurueckAufErkannt(takeId: vorschau.takeId, jetzt: jetzt()) else { return }
                        tippe([tipp], nil)
                    }
                    .accessibilityIdentifier(Bedienkennung.takes("zurueck_auf_erkannt"))
                }
            }
        }
    }

    // MARK: Wörter

    @ViewBuilder
    private var woerter: some View {
        if !vorschau.woerter.isEmpty {
            Karte {
                KartenBlock {
                    Text(TakeWoerter.text(vorschau.woerter))
                        .font(Schrift.text.font)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier(Bedienkennung.takes("woerter"))
                }
            }
        }
    }

    // MARK: Kamera

    /// Nur bei mehreren iPhones: sonst gibt es nichts zu wählen.
    @ViewBuilder
    private var kamera: some View {
        if vorschau.kamera.eintraege.count > 1 {
            Karte(TakeSeitenText.kamera) {
                KartenBlock {
                    ScrollView(.horizontal) {
                        HStack(spacing: Abstand.mittel) {
                            ForEach(vorschau.kamera.eintraege) { eintrag in
                                kameraPlatz(eintrag)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
            }
        }
    }

    @ViewBuilder
    private func kameraPlatz(_ eintrag: KameraEintrag) -> some View {
        if eintrag.fehlt || eintrag.geraetId == nil {
            KartenMarke(eintrag.fehltText)
        } else {
            Chip(eintrag.beschriftung, gewaehlt: eintrag.gilt) {
                guard let tipp = lage.kameraWaehlen(takeId: vorschau.takeId, buchstabe: eintrag.buchstabe, jetzt: jetzt()) else { return }
                tippe([tipp], nil)
            }
            .accessibilityIdentifier(Bedienkennung.takes("kamera_" + eintrag.buchstabe.rawValue))
        }
    }

    // MARK: Bewertung

    @ViewBuilder
    private var bewertung: some View {
        if let blick {
            Karte(TakeSeitenText.bewertung) {
                KartenBlock {
                    ScrollView(.horizontal) {
                        HStack(spacing: Abstand.mittel) {
                            ForEach(blick.plaetze) { platz in
                                bewertungsPlatz(platz)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    if let empfehlung = blick.empfehlung {
                        Nebentext(empfehlung.text)
                    }
                    if let nutzer = blick.nutzer {
                        Nebentext(nutzer.text)
                    }
                }
            }
        }
    }

    private func bewertungsPlatz(_ platz: BewertungsPlatz) -> some View {
        Chip(platz.beschriftung, gewaehlt: platz.gewaehlt) {
            guard let tipp = lage.bewerten(takeId: vorschau.takeId, wert: platz.wert, jetzt: jetzt()) else { return }
            tippe([tipp], nil)
        }
        .accessibilityIdentifier(Bedienkennung.takes("bewertung_" + platz.id))
    }

    // MARK: Knöpfe

    @ViewBuilder
    private var knoepfe: some View {
        if !vorschau.gilt {
            Knopf(TakeSeitenText.besterTake, symbol: "star") {
                guard let tipp = lage.besterTakeWaehlen(takeId: vorschau.takeId, bereichId: vorschau.bereichId, jetzt: jetzt()) else { return }
                tippe([tipp], nil)
            }
            .accessibilityIdentifier(Bedienkennung.takes("bester_take"))
        }
        Knopf(TakeSeitenText.verwerfen, symbol: "trash", art: .neben) {
            guard let tipp = lage.verwerfen(takeId: vorschau.takeId, jetzt: jetzt()) else { return }
            tippe([tipp], nil)
        }
        .accessibilityIdentifier(Bedienkennung.takes("verwerfen"))
    }
}
