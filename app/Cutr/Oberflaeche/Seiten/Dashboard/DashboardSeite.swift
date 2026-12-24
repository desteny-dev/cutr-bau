import SwiftUI
import DrehKern

/// Anfangs-Zustand des Dashboards, für die Bilder: ans Ende gescrollt.
struct DashboardAnfang: Equatable, Sendable {
    var unten: Bool

    init(unten: Bool = false) {
        self.unten = unten
    }
}

/// Dashboard: der Überblick (Version 6). Von oben nach unten: Filter · Zahlen · (Nach Plattform) · Rhythmus (Heute oder Kalender,
/// umschaltbar; „Heute“ seit D10 als Woche oder Monat, Start mit dem Vorschlag des Kerns). Der Rhythmus steht seit D10 nur hier. „Letzte Videos“ gibt es hier nicht mehr (sie stehen im Tab Kanal). Keine freistehenden Überschriften: Jede Box
/// trägt ihre kleine Beschriftung in sich, wo der Inhalt es nicht selbst sagt.
/// Der Filter (Gesamt · die verbundenen Plattformen) gilt für die ganze Seite.
/// Die Box oben hat „Follower“ und „Aufrufe“ mit ihren Zahlen, darunter immer die Säulen der Aufrufe; der runde Glas-Knopf oben
/// rechts, sauber in der Karte, führt zur Seite Verlauf (die ganze Zeitleiste, gefiltert wie die Box).
/// Die Seite rechnet nichts: Zahlen, Säulen, Vergleich, Rhythmus, Reihenfolge und alle Texte kommen aus dem Kern
/// (`Uebersicht`, `Takt`, `RhythmusAnsicht`, `RhythmusZeitraum`).
struct DashboardSeite: View {
    @Environment(AppZustand.self) private var zustand
    private let unten: Bool
    private let oeffne: (Ziel) -> Void

    /// - Parameters:
    ///   - oeffne: geht tiefer (Seite von rechts).
    init(anfang: DashboardAnfang = DashboardAnfang(), oeffne: @escaping (Ziel) -> Void) {
        self.unten = anfang.unten
        self.oeffne = oeffne
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.box) {
                AbgelehntHinweis()
                if zustand.gewaehlterKanal == nil {
                    ohneKanal
                } else {
                    filter
                    zahlen
                    vergleich
                    RhythmusKarte(plattform: plattform, oeffne: oeffne)
                }
            }
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.box)
            .padding(.bottom, Mass.platzUnten)
        }
        .defaultScrollAnchor(unten ? .bottom : nil)
    }

    /// Die Plattform, die der Filter gewählt hat; nil bei „Gesamt“.
    private var plattform: Plattform? {
        zustand.sicht.auswahl.einzelne
    }

    /// Noch kein Kanal: Die leere Seite ist der Eingang zum ersten.
    private var ohneKanal: some View {
        Karte("Noch kein Kanal") {
            KartenBlock {
                Eingang("Kanal anlegen", kennung: Bedienkennung.kanalNeu) {
                    zustand.zeigeAnlegen(.kanal)
                }
            }
        }
    }

    // MARK: - Filter

    @ViewBuilder
    private var filter: some View {
        let optionen = zustand.auswahlOptionen
        // Ein Filter mit nur „Gesamt“ hätte keine Wirkung: Er steht erst da, wenn es eine Plattform gibt.
        if optionen.count > 1 {
            PlattformFilter(optionen: optionen, gewaehlt: zustand.sicht.auswahl, waehle: { zustand.waehle(zahlen: $0) })
        }
    }

    // MARK: - Zahlen

    /// Die Box oben: „Follower“ und „Aufrufe“ mit ihren Zahlen, darunter immer die Säulen der Aufrufe. Es gibt nichts umzuschalten.
    /// Der Knopf „Verlauf“ sitzt in der oberen rechten Ecke der Box.
    private var zahlen: some View {
        let sicht = zustand.sicht
        // Auftrag PE: Ohne Zahlen gibt es keinen Verlauf: dann fehlt der Knopf (Kern: `hatVerlauf`).
        let verlaufKnopf = zustand.uebersicht.hatVerlauf ? RundZiel(
            symbol: "chart.xyaxis.line", vorlesen: "Verlauf", kennung: Bedienkennung.verlaufKnopf,
            aktion: { oeffne(.verlauf) }) : nil
        return Karte(ecke: verlaufKnopf) {
            KartenBlock {
                HStack(alignment: .top, spacing: Abstand.rand) {
                    ZahlenAngabe(titel: "Follower", zahl: sicht.followerText, zeile: sicht.followerZeile)
                    ZahlenAngabe(titel: "Aufrufe", zahl: sicht.aufrufeKurzText, zeile: sicht.aufrufeZeile)
                }
                // Rechts bleibt Platz für den Glas-Knopf.
                .padding(.trailing, Mass.tippMin)
                VStack(alignment: .leading, spacing: Abstand.normal) {
                    Saeulen(sicht.woche.saeulen)
                    Nebenzeile(sicht.durchschnittText)
                }
            }
        }
    }

    /// Nur bei „Gesamt“: eine Zeile je Plattform, die meisten Aufrufe zuerst.
    @ViewBuilder
    private var vergleich: some View {
        let sicht = zustand.sicht
        if !sicht.vergleich.isEmpty {
            Karte {
                KartenBlock {
                    VStack(alignment: .leading, spacing: Abstand.rand) {
                        ForEach(sicht.vergleich, id: \.plattform) { zeile in
                            PlattformVergleichReihe(zeile: zeile)
                        }
                    }
                }
            }
        }
    }
}

/// Eine leere Stelle im Diagramm: gestrichelter Rahmen und ein Strich („noch keine Zahlen“).
struct LeereFlaeche: View {
    let hoehe: CGFloat

    var body: some View {
        Rundung.rund(Radius.kachelBild)
            .strokeBorder(
                Farbe.vorschauFigur.wert,
                style: StrokeStyle(lineWidth: Mass.gestrichelt, dash: [Mass.strich, Mass.strichLuecke]))
            .overlay {
                Text(ZahlenText.fehlt)
                    .font(Schrift.zahl.font)
                    .foregroundStyle(Farbe.nebentext.wert)
            }
            .frame(maxWidth: .infinity)
            .frame(height: hoehe)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Noch keine Zahlen")
    }
}
