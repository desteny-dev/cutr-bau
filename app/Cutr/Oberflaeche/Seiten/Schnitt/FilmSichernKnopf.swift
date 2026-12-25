import SwiftUI
import DrehKern

// Auftrag SI: „Film sichern“ steht im Schnitt immer oben rechts neben dem Schalter Dreh | Schnitt, als Symbol im Glas-Kreis. Der
// Fortschritt läuft als Ring um dasselbe Symbol; ein Tipp während des Baus bricht ab. Fertig und Fehler stehen in einer Karte
// unter dem Kopf, die immer ganz zu sehen ist (der Text bricht um, nichts rutscht aus dem Bild). Gesichert wird der Film, den der
// Schnitt zeigt (`FilmSicherer.quelle`); die Oberfläche rechnet nichts.

/// Der Knopf oben rechts: Symbol, beim Bauen ein Ring mit dem Fortschritt, danach ein Haken bzw. ein Ausrufezeichen.
struct FilmSichernKnopf: View {
    let sicherer: FilmSicherer
    /// Mit eigenem Glas-Kreis (im Kopf der Film-Seite); in der Leiste einer Seite legt das System das Glas selbst darum.
    var imGlas = true

    /// Die Stärke des Rings.
    private static let ringBreite: CGFloat = 3
    /// So weit liegt der Ring innen vom Rand des Kreises.
    private static let ringAbstand: CGFloat = 6
    /// Abgeschaltet (leerer Film).
    private static let blass: Double = 0.35

    var body: some View {
        let stand = sicherer.stand
        let aktiv = stand == .baut || sicherer.kannSichern
        Taste(haptik: stand == .baut ? .leicht : .mittel, aktion: tippen) {
            ZStack {
                if stand == .baut {
                    Circle()
                        .stroke(Farbe.fuellung.wert, lineWidth: Self.ringBreite)
                        .padding(Self.ringAbstand)
                    Circle()
                        .trim(from: 0, to: max(0.02, min(1, sicherer.fortschritt)))
                        .stroke(Farbe.akzent.wert, style: StrokeStyle(lineWidth: Self.ringBreite, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(Self.ringAbstand)
                        .animation(Bewegung.tipp.animation, value: sicherer.fortschritt)
                    Image(systemName: "stop.fill")
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.text.wert)
                } else {
                    Image(systemName: symbol(stand))
                        .font(Schrift.knopf.font)
                        .foregroundStyle(farbe(stand))
                }
            }
            .frame(width: Mass.tippMin, height: Mass.tippMin)
            .contentShape(Circle())
        }
        .glassEffect(imGlas ? Glass.regular.interactive() : Glass.identity, in: .circle)
        .disabled(!aktiv)
        .opacity(aktiv ? 1 : Self.blass)
        .accessibilityLabel(stand == .baut ? FilmSichernText.baut : FilmSichernText.sichern)
        .accessibilityValue(stand == .baut ? FilmSichernText.prozent(sicherer.fortschritt) : "")
        .accessibilityHint(stand == .baut ? FilmSichernText.abbrechen : "")
        .accessibilityIdentifier(Bedienkennung.schneiden("sichern"))
    }

    private func tippen() {
        if sicherer.stand == .baut {
            sicherer.abbrechen()
        } else {
            sicherer.sichern()
        }
    }

    private func symbol(_ stand: FilmSicherer.Stand) -> String {
        switch stand {
        case .fertig: return "checkmark"
        case .fehler: return "exclamationmark"
        case .bereit, .baut: return SchnittMoeglichkeit.sichern.symbol
        }
    }

    private func farbe(_ stand: FilmSicherer.Stand) -> Color {
        switch stand {
        case .fertig: return Farbe.akzent.wert
        case .fehler: return Farbe.orange.wert
        case .bereit, .baut: return Farbe.text.wert
        }
    }
}

/// Unter dem Kopf: während des Baus der Hinweis mit Abbrechen, danach „Der Film liegt in Fotos.“ mit dem Weg in Fotos oder der
/// Fehler mit „Nochmal versuchen“. Steht nichts an, ist sie leer. ✕ schließt sie (der Knopf oben bleibt).
struct FilmSichernKarte: View {
    let sicherer: FilmSicherer

    @Environment(\.openURL) private var oeffneAdresse

    var body: some View {
        switch sicherer.stand {
        case .bereit:
            EmptyView()
        case .baut:
            // Der Fortschritt steht am Knopf oben; hier nur, dass Cutr offen bleiben muss, und Abbrechen.
            karte {
                HStack(alignment: .center, spacing: Abstand.normal) {
                    Text(FilmSichernText.bildschirmBleibt)
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    knopf(FilmSichernText.abbrechen, haupt: false, kennung: Bedienkennung.filmSichern("abbrechen")) {
                        sicherer.abbrechen()
                    }
                }
            }
        case .fertig:
            karte {
                Text(FilmSichernText.fertigSatz)
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .fixedSize(horizontal: false, vertical: true)
                knopf(FilmSichernText.inFotos, haupt: true, kennung: Bedienkennung.filmSichern("fotos")) {
                    if let adresse = URL(string: FilmSichernText.fotosAdresse) { oeffneAdresse(adresse) }
                }
                .accessibilityValue(FilmSichernText.fertigWert(gesichertMs: sicherer.gesichertMs,
                                                               filmMs: sicherer.gesichertFilmMs,
                                                               ausFotos: sicherer.gesichertAusFotos))
            }
        case .fehler(let satz):
            karte {
                WarnZeile(satz)
                knopf(FilmSichernText.nochmal, haupt: true, kennung: Bedienkennung.filmSichern("nochmal")) {
                    sicherer.sichern()
                }
            }
        }
    }

    /// Die Karte: Inhalt links, ✕ rechts oben, so hoch wie ihr Text (bricht um, wird nie abgeschnitten).
    private func karte<Inhalt: View>(@ViewBuilder _ inhalt: () -> Inhalt) -> some View {
        HStack(alignment: .top, spacing: Abstand.normal) {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                inhalt()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if sicherer.stand != .baut {
                Taste(haptik: .leicht, aktion: { Bewegung.mit(.ueberlagerung) { sicherer.zuruecksetzen() } }) {
                    Image(systemName: "xmark")
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .frame(width: Mass.tippMin, height: Mass.tippMin)
                        .contentShape(Circle())
                }
                .accessibilityLabel(FilmSichernText.schliessen)
                .accessibilityIdentifier(Bedienkennung.filmSichern("schliessen"))
            }
        }
        .padding(Abstand.rand)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(Farbe.karte.wert, in: Rundung.rund(Radius.karte))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.filmSichern("karte"))
    }

    private func knopf(_ wort: String, haupt: Bool, kennung: String, aktion: @escaping () -> Void) -> some View {
        Taste(haptik: haupt ? .mittel : .leicht, aktion: aktion) {
            Text(wort)
                .font(Schrift.chip.font)
                .foregroundStyle(haupt ? Farbe.aufAkzent.wert : Farbe.text.wert)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Abstand.normal)
                .frame(minHeight: Mass.tippMin)
                .background(haupt ? Farbe.akzent.wert : Farbe.fuellung.wert, in: Capsule())
        }
        .accessibilityIdentifier(kennung)
    }
}
