import SwiftUI
import DrehKern

// Auftrag DA14, Konzept DA 4.4: die Take-Bibliothek eines Videos. Je Szene eine Karte mit ihren Abschnitten und deren Takes; links
// in der Zeile der Kreis „Bester Take“ (welcher Take benutzt wird), ein Tipp auf die Zeile öffnet die Vorschau. „Bitte prüfen (n)“
// führt zur Liste der unsicheren Stellen. Jeder Tipp wird gespeichert und lässt sich 5 s zurücknehmen.
// Die Seite rechnet nichts: Was gilt, was empfohlen ist, die Texte und die Tipps kommen aus dem Kern (`TakeLage`).

/// Die Seite „Takes“ eines Videos (von der Seite des Videos aus). Ohne Plan steht dort der Eingang „Plan erstellen“.
struct TakesSeite: View {
    @Environment(AppZustand.self) private var zustand
    let videoId: Kennung
    /// Öffnet eine Seite tiefer („Bitte prüfen“, „Plan erstellen“) im Stapel des Tabs.
    let oeffne: (Ziel) -> Void

    init(videoId: Kennung, oeffne: @escaping (Ziel) -> Void = { _ in }) {
        self.videoId = videoId
        self.oeffne = oeffne
    }

    var body: some View {
        let lage = zustand.video(kennung: videoId).flatMap { zustand.takeLage(von: $0) }
        Group {
            if let lage {
                TakesAnsicht(
                    lage: lage, jetzt: { zustand.jetzt }, still: false,
                    tippen: { ereignisse in Task { await zustand.takeTippen(ereignisse) } },
                    drehen: { zustand.drehWunsch = videoId },
                    pruefen: { oeffne(.takesPruefen(videoId, $0)) },
                    schnitt: { oeffne(.schneiden(videoId)) })
            } else {
                ohnePlan
            }
        }
        .background(Farbe.hintergrund.wert)
        .navigationTitle(TakeSeitenText.titel)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var ohnePlan: some View {
        ScrollView {
            Eingang(TakeSeitenText.planErstellen, kennung: Bedienkennung.takes("plan_erstellen")) {
                oeffne(.planErstellen(videoId))
            }
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
        }
    }
}

/// Die Bibliothek aus einer `TakeLage`: ohne Zustand der App, damit der Katalog sie mit den Beispiel-Daten zeigen kann.
struct TakesAnsicht: View {
    let lage: TakeLage
    let jetzt: () -> Zeitpunkt
    /// Für die Bilder: die Vorschau zeigt statt des Films die ruhige Fläche.
    let still: Bool
    let tippen: ([Ereignis]) -> Void
    /// „Abschnitt drehen“ am Abschnitt ohne Take.
    let drehen: () -> Void
    /// „Bitte prüfen“: nil = alles am Video, sonst die Stelle des Knotens.
    let pruefen: (Kennung?) -> Void
    /// D11: „Im Schnitt ansehen“ öffnet die Schnitt-Seite des Videos; nil = kein Knopf (Katalog der Takes).
    let schnitt: (() -> Void)?
    /// Der Take, dessen Vorschau offen ist (für die Bilder von Anfang an gesetzt).
    @State private var vorschau: VorschauWahl?

    init(
        lage: TakeLage, jetzt: @escaping () -> Zeitpunkt, still: Bool, vorschau: Kennung? = nil,
        tippen: @escaping ([Ereignis]) -> Void, drehen: @escaping () -> Void, pruefen: @escaping (Kennung?) -> Void,
        schnitt: (() -> Void)? = nil
    ) {
        self.lage = lage
        self.jetzt = jetzt
        self.still = still
        self.tippen = tippen
        self.drehen = drehen
        self.pruefen = pruefen
        self.schnitt = schnitt
        _vorschau = State(initialValue: vorschau.map { VorschauWahl(id: $0) })
    }

    /// Die Knoten, die eine Karte bekommen: jede Szene, ein Kapitel nur, wenn es selbst Takes hat.
    private var knoten: [TakeKnoten] {
        lage.knoten.filter { k in
            guard k.ebene != .abschnitt else { return false }
            return k.ebene == .szene || k.istBlatt || !(lage.bibliothek(k.id)?.selbst.anlaeufe.isEmpty ?? true)
        }
    }

    var body: some View {
        TakeRueckgaengig(lage: lage, jetzt: jetzt, tippen: tippen) { tippe in
            ScrollView {
                VStack(alignment: .leading, spacing: Abstand.normal) {
                    pruefenKnopf
                    SchnittWeg(schnitt: schnitt)
                    ForEach(knoten, id: \.id) { k in
                        BibliothekKarte(
                            lage: lage, knotenId: k.id, jetzt: jetzt, tippe: tippe,
                            oeffneVorschau: { vorschau = VorschauWahl(id: $0) }, drehen: drehen, pruefen: pruefen)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Abstand.seite)
                .padding(.top, Abstand.mittel)
                .padding(.bottom, Mass.platzUnten)
            }
            .weicheKanten(.bottom)
            .background(Farbe.hintergrund.wert)
            .blatt(wert: $vorschau, titel: { _ in TakeSeitenText.vorschau }) { wahl in
                TakeVorschauBlatt(lage: lage, takeId: wahl.id, jetzt: jetzt, still: still, tippen: tippen)
            }
        }
    }

    /// Oben: alles Unklare im ganzen Video; es gibt den Knopf nur, wenn etwas unklar ist.
    @ViewBuilder
    private var pruefenKnopf: some View {
        if let anzahl = lage.pruefListe()?.anzahl, anzahl > 0 {
            Knopf(TakeSeitenText.pruefen(anzahl), symbol: "questionmark.circle", art: .neben) {
                pruefen(nil)
            }
            .accessibilityIdentifier(Bedienkennung.takes("pruefen"))
        }
    }
}

/// Die Karte einer Szene (oder eines Kapitels): Kopf mit den Zeiten, dann ihre Abschnitte mit den Takes.
struct BibliothekKarte: View {
    let lage: TakeLage
    let knotenId: Kennung
    let jetzt: () -> Zeitpunkt
    let tippe: TakeTippe
    let oeffneVorschau: (Kennung) -> Void
    let drehen: () -> Void
    let pruefen: (Kennung?) -> Void

    var body: some View {
        if let bibliothek = lage.bibliothek(knotenId) {
            Karte(bibliothek.name, verweis: bibliothek.pruefenKnopf, aktion: { pruefen(knotenId) }) {
                KartenBlock { Nebentext(bibliothek.kopfText) }
                ForEach(bibliothek.selbst.anlaeufe) { anlauf in
                    AnlaufAnsicht(anlauf: anlauf, waehlen: { waehlen(anlauf.waehlenTakeId, bereich: anlauf.knotenId) })
                }
                ForEach(bereiche(bibliothek)) { bereich in
                    BereichKopf(bereich: bereich, wahl: lage.wahl(bereich.knotenId))
                    ForEach(bereich.zeilen) { zeile in
                        TakeZeileAnsicht(
                            zeile: zeile, blick: zeile.takeId.flatMap { lage.takeBlick($0) },
                            waehlen: { waehlen(zeile.takeId, bereich: zeile.bereichId) },
                            oeffnen: { if let id = zeile.takeId { oeffneVorschau(id) } })
                    }
                    if let text = bereich.drehenKnopfText {
                        Eingang(text, symbol: "video", kennung: Bedienkennung.takes("drehen_" + bereich.knotenId.text), aktion: drehen)
                            .padding(Abstand.rand)
                    }
                }
                if !bibliothek.verworfene.isEmpty {
                    VerworfenBlock(zeilen: bibliothek.verworfene, zurueckholen: zurueckholen)
                }
            }
        }
    }

    /// Welche Abschnitte unter der Überschrift der Karte stehen: bei einem kleinsten Bereich er selbst, bei einer Szene ihre
    /// Abschnitte, bei einem Kapitel keine (seine Szenen haben eigene Karten).
    private func bereiche(_ bibliothek: TakeBibliothek) -> [BibliothekBereich] {
        if lage.knoten(knotenId)?.istBlatt == true { return [bibliothek.selbst] }
        return bibliothek.ebene == .kapitel ? [] : bibliothek.kinder
    }

    private func waehlen(_ takeId: Kennung?, bereich: Kennung) {
        guard let takeId, let tipp = lage.besterTakeWaehlen(takeId: takeId, bereichId: bereich, jetzt: jetzt()) else { return }
        tippe([tipp], nil)
    }

    private func zurueckholen(_ zeile: VerworfenZeile) {
        guard let tipp = lage.zurueckholen(takeId: zeile.takeId, jetzt: jetzt()) else { return }
        tippe([tipp], TakeSeitenText.zurueckgeholt)
    }
}
