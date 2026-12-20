import SwiftUI
import DrehKern

// Auftrag DA14, Konzept DA 4.7: die Seite „Bitte prüfen“. Oben „Unklar“: Stücke mit Stimme, die die App nicht sicher zuordnen kann.
// Jedes löst ein Tipp: „gehört zu 1.1 b“ (ein Knopf je Vorschlag) oder „Weg“. Darunter „Sonst gesagt“, eingeklappt, mit „Alle weg“.
// Nichts wird gelöscht: „Weg“ ist ein Merkzeichen. Jeder Tipp lässt sich 5 s zurücknehmen.
// Die Seite rechnet nichts: Zeiten, Gründe, Wörter und Knöpfe kommen aus dem Kern (`PruefListe`).

/// Die Seite „Bitte prüfen“ eines Videos; `knotenId` = nur die Stellen einer Szene oder eines Kapitels, nil = alles am Video.
struct TakesPruefenSeite: View {
    @Environment(AppZustand.self) private var zustand
    let videoId: Kennung
    let knotenId: Kennung?
    /// D11: öffnet eine Seite tiefer (die Schnitt-Seite) im Stapel des Tabs.
    var oeffne: (Ziel) -> Void = { _ in }

    var body: some View {
        let lage = zustand.video(kennung: videoId).flatMap { zustand.takeLage(von: $0) }
        Group {
            if let lage {
                PruefenAnsicht(
                    lage: lage, knotenId: knotenId, jetzt: { zustand.jetzt },
                    tippen: { ereignisse in Task { await zustand.takeTippen(ereignisse) } },
                    schnitt: { oeffne(.schneiden(videoId)) })
            }
        }
        .background(Farbe.hintergrund.wert)
        .navigationTitle(lage?.pruefListe(knoten: knotenId)?.titel ?? TakeSeitenText.pruefenTitel)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Die Liste aus einer `TakeLage`: ohne Zustand der App, damit der Katalog sie mit den Beispiel-Daten zeigen kann.
struct PruefenAnsicht: View {
    let lage: TakeLage
    let knotenId: Kennung?
    let jetzt: () -> Zeitpunkt
    let tippen: ([Ereignis]) -> Void
    /// D11: „Im Schnitt ansehen“ unter der Liste; nil = kein Knopf.
    var schnitt: (() -> Void)? = nil

    var body: some View {
        TakeRueckgaengig(lage: lage, jetzt: jetzt, tippen: tippen) { tippe in
            ScrollView {
                VStack(alignment: .leading, spacing: Abstand.normal) {
                    if let liste = lage.pruefListe(knoten: knotenId) {
                        unklar(liste, tippe)
                        sonstGesagt(liste, tippe)
                    }
                    SchnittWeg(schnitt: schnitt)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Abstand.seite)
                .padding(.top, Abstand.mittel)
                .padding(.bottom, Mass.platzUnten)
            }
            .weicheKanten(.bottom)
            .background(Farbe.hintergrund.wert)
        }
    }

    @ViewBuilder
    private func unklar(_ liste: PruefListe, _ tippe: @escaping TakeTippe) -> some View {
        if !liste.zeilen.isEmpty {
            Karte(TakeSeitenText.unklar) {
                ForEach(liste.zeilen) { zeile in
                    PruefZeileAnsicht(zeile: zeile, zuordnen: { zuordnen(zeile, $0, tippe) }, weg: { weg(zeile, tippe) })
                }
            }
        }
    }

    @ViewBuilder
    private func sonstGesagt(_ liste: PruefListe, _ tippe: @escaping TakeTippe) -> some View {
        if let titel = liste.sonstGesagtText {
            SonstGesagtKarte(
                titel: titel, eingeklappt: liste.sonstGesagtEingeklappt, zeilen: liste.sonstGesagt,
                alleWegSichtbar: liste.alleWegSichtbar,
                weg: { weg($0, tippe) }, alleWeg: {
                    let alle = lage.alleWeg(knoten: knotenId, jetzt: jetzt())
                    tippe(alle, TakeSeitenText.alleWegGeaendert)
                })
        }
    }

    private func zuordnen(_ zeile: PruefZeile, _ knopf: PruefKnopf, _ tippe: TakeTippe) {
        guard let tipp = lage.pruefZuordnen(pruefId: zeile.pruefId, bereichId: knopf.bereichId, jetzt: jetzt()) else { return }
        tippe([tipp], nil)
    }

    private func weg(_ zeile: PruefZeile, _ tippe: TakeTippe) {
        guard let tipp = lage.pruefWeg(pruefId: zeile.pruefId, jetzt: jetzt()) else { return }
        tippe([tipp], nil)
    }
}

/// Ein Stück, das zu prüfen ist: Zeit, Grund, was gesagt wurde und die Tipps, die es lösen.
struct PruefZeileAnsicht: View {
    let zeile: PruefZeile
    let zuordnen: (PruefKnopf) -> Void
    let weg: () -> Void

    private var titel: String {
        [zeile.drehText, zeile.zeitText].compactMap { $0 }.joined(separator: " \u{00B7} ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            VStack(alignment: .leading, spacing: Abstand.klein) {
                Text(titel)
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                Nebentext(zeile.grundText)
                Nebentext(zeile.gehoertText)
            }
            ScrollView(.horizontal) {
                HStack(spacing: Abstand.mittel) {
                    ForEach(zeile.knoepfe) { knopf in
                        Chip(knopf.beschriftung, gewaehlt: false) { zuordnen(knopf) }
                            .accessibilityIdentifier(Bedienkennung.takes("zuordnen_" + zeile.pruefId.text + "_" + knopf.bereichId.text))
                    }
                    Chip(TakeSeitenText.weg, gewaehlt: false, aktion: weg)
                        .accessibilityIdentifier(Bedienkennung.takes("weg_" + zeile.pruefId.text))
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(Abstand.rand)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// „Sonst gesagt (3)“: was gesagt wurde, aber zu keiner Stelle gehört; eingeklappt. Offen: je Stück „Weg“ und „Alle weg“.
struct SonstGesagtKarte: View {
    let titel: String
    let eingeklappt: Bool
    let zeilen: [PruefZeile]
    let alleWegSichtbar: Bool
    let weg: (PruefZeile) -> Void
    let alleWeg: () -> Void

    @State private var offen: Bool

    init(
        titel: String, eingeklappt: Bool, zeilen: [PruefZeile], alleWegSichtbar: Bool,
        weg: @escaping (PruefZeile) -> Void, alleWeg: @escaping () -> Void
    ) {
        self.titel = titel
        self.eingeklappt = eingeklappt
        self.zeilen = zeilen
        self.alleWegSichtbar = alleWegSichtbar
        self.weg = weg
        self.alleWeg = alleWeg
        _offen = State(initialValue: !eingeklappt)
    }

    var body: some View {
        Karte {
            Aufklapper(titel, offen: $offen, kennung: Bedienkennung.takes("sonst_gesagt")) {
                ForEach(zeilen) { zeile in
                    PruefZeileAnsicht(zeile: zeile, zuordnen: { _ in }, weg: { weg(zeile) })
                }
                if alleWegSichtbar {
                    KartenBlock {
                        Knopf(TakeSeitenText.alleWeg, art: .neben, aktion: alleWeg)
                            .accessibilityIdentifier(Bedienkennung.takes("alle_weg"))
                    }
                }
            }
        }
    }
}
