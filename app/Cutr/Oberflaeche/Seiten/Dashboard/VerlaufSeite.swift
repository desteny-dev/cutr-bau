import SwiftUI
import DrehKern

/// Verlauf (Version 5, Auftrag D4): immer nur ein Wert im Blick. Oben der Filter (wie im Dashboard, nur wenn es eine
/// Plattform gibt), dann der Schalter „Aufrufe · Follower“, darunter eine Karte mit der Zahl und dem Diagramm, unter der
/// Karte der Zeitraum (7 Tage · 30 Tage · 1 Jahr · Alles). Die Seite rechnet nichts: Summe, Schnitt, Höhen, Texte und die
/// Auswahl der Tage kommen aus dem Kern (`Uebersicht.verlauf`, `ZahlenVerlauf`, `VerlaufZeitraum`).
struct VerlaufSeite: View {
    @Environment(AppZustand.self) private var zustand

    var body: some View {
        let verlauf = zustand.verlauf
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.rand) {
                filter
                VerlaufWertWahl(gewaehlt: Binding(
                    get: { zustand.verlaufWert },
                    set: { zustand.waehle(verlaufWert: $0) }))
                switch zustand.verlaufWert {
                case .aufrufe: aufrufe(verlauf)
                case .follower: follower(verlauf)
                }
                ZeitraumWahl(
                    gewaehlt: Binding(
                        get: { zustand.verlaufZeitraum },
                        set: { zustand.waehle(zeitraum: $0) }),
                    ausgeschrieben: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .background(Farbe.hintergrund.wert)
        .navigationTitle("Verlauf")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var filter: some View {
        let optionen = zustand.auswahlOptionen
        if optionen.count > 1 {
            PlattformFilter(optionen: optionen, gewaehlt: zustand.sicht.auswahl, waehle: { zustand.waehle(zahlen: $0) })
        }
    }

    private func aufrufe(_ verlauf: ZahlenVerlauf) -> some View {
        Karte(zustand.verlaufZeitraum.ueberschrift) {
            KartenBlock {
                VStack(alignment: .leading, spacing: Abstand.winzig) {
                    Text(verlauf.aufrufeSummeText)
                        .font(Schrift.zahlGross.font)
                        .foregroundStyle(Farbe.text.wert)
                        .contentTransition(.numericText())
                    Nebenzeile(verlauf.aufrufeSchnittText)
                }
                if verlauf.hatAufrufe {
                    VerlaufBalken(verlauf: verlauf)
                } else {
                    LeereFlaeche(hoehe: Mass.diagrammHoehe)
                }
            }
        }
    }

    /// Follower als Stand je Tag (Version 6): die Zahl groß ist der letzte Stand, darunter „1.200 → 1.230“ (erster → letzter Stand),
    /// nie „+30“; die Linie zeigt den Stand je Tag. Aufrufe bleiben Säulen je Tag.
    private func follower(_ verlauf: ZahlenVerlauf) -> some View {
        Karte(zustand.verlaufZeitraum.ueberschrift) {
            KartenBlock {
                VStack(alignment: .leading, spacing: Abstand.winzig) {
                    Text(verlauf.followerEndeText)
                        .font(Schrift.zahlGross.font)
                        .foregroundStyle(Farbe.text.wert)
                        .contentTransition(.numericText())
                    Nebenzeile(verlauf.followerStandZeile)
                }
                if verlauf.hatFollower {
                    VerlaufLinie(verlauf: verlauf)
                } else {
                    LeereFlaeche(hoehe: Mass.diagrammHoehe)
                }
            }
        }
    }
}
