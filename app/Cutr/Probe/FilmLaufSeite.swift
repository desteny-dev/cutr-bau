import SwiftUI
import UIKit
import DrehKern

// Auftrag FP: die Film-Seite mit dem echten Dreh-Lauf (Vollbild, dunkel). Was sie zeigt, rechnet der Kern (`FilmSeite.bauen`) aus
// der Eingabe des Laufs; die Ansicht (`FilmSeitenAnsicht`) zeichnet es, dieselbe wie im Katalog. Hier wird nur verdrahtet.

struct FilmLaufSeite: View {
    @Bindable var lauf: DrehLauf
    /// Eine Seite der App öffnen (aus dem Schnitt, z. B. „Alle Takes“); der Dreh geht dafür zu.
    var oeffne: (Ziel) -> Void = { _ in }
    @Environment(\.openURL) private var oeffneAdresse

    var body: some View {
        Group {
            if let eingabe = lauf.eingabe {
                FilmSeitenAnsicht(
                    stand: FilmSeite.bauen(eingabe), mitPlan: lauf.mitPlan, kamera: AnyView(kamerabild), film: filmbild,
                    textModus: lauf.textModus, schriftStufe: lauf.schriftStufe, stichworte: lauf.freiStichworte,
                    wartet: lauf.wartet, takes: lauf.takeZeilen, zonenGemerkt: lauf.merker.zonen, kameraBlatt: kameraBlatt,
                    bildHilfen: Set(lauf.merker.bildHilfen), bildHilfenQuelle: lauf.ausruestung?.vorschau.bildHilfen,
                    schnitt: lauf.mitPlan ? AnyView(schnitt) : nil, aktionen: aktionen)
            } else {
                // Das Video gibt es nicht mehr (auf einem anderen Gerät gelöscht): Die Seite geht zu.
                Farbe.hintergrund.wert
                    .ignoresSafeArea()
                    .onAppear { lauf.beenden() }
            }
        }
        .task { await lauf.oeffnen() }
    }

    private var aktionen: FilmSeitenAktionen {
        FilmSeitenAktionen(
            schliessen: { lauf.beenden() },
            modus: { lauf.modusWechseln($0) },
            info: { lauf.infoUmschalten() },
            knopf: { lauf.filmKnopf($0) },
            mitte: { lauf.mitte($0) },
            antippen: { lauf.antippen($0) },
            strich: { strich, ms in lauf.strichZiehen(strich, zuMs: ms) },
            zeiger: { lauf.zeigerZiehen(zuMs: $0) },
            neu: { lauf.neuesStueck() },
            wenden: lauf.kameraWechselMoeglich ? { lauf.kameraWechseln(lauf.kameraSeite == .vorn ? .hinten : .vorn) } : nil,
            hoehen: { lauf.hoehenSetzen($0) },
            bildHilfen: { lauf.bildHilfenSetzen($0) },
            kameraWaehlen: { lauf.kameraWaehlen($0) },
            textModus: { lauf.textModusSetzen($0) },
            schrift: { lauf.schriftSetzen($0) },
            stichworte: { lauf.stichworteSetzen($0) },
            loesung: { loesung in
                if loesung == .einstellungen, let adresse = URL(string: UIApplication.openSettingsURLString) {
                    oeffneAdresse(adresse)
                }
                lauf.loesung(loesung)
            },
            take: { lauf.takeAnsehen($0) })
    }

    /// Auftrag KE: das Kamera-Blatt, sobald die Kamera ihre Werte kennt.
    private var kameraBlatt: KameraBlattDaten? {
        guard lauf.kameraBlatt.ansicht != nil else { return nil }
        return KameraBlattDaten(stand: lauf.kameraBlatt, seite: lauf.kameraSeite,
                                seiteWechseln: lauf.kameraWechselMoeglich ? { lauf.kameraWechseln($0) } : nil)
    }

    /// Nachtrag KE: dieselbe Vorschau für vorn und hinten (die Kamera tauscht nur ihren Eingang, die Ansicht bleibt).
    @ViewBuilder
    private var kamerabild: some View {
        if let vorschau = lauf.ausruestung?.vorschau {
            switch vorschau {
            case .kamera(let kamera): KameraVorschau(kamera: kamera)
            case .testvideo: SimulatorVorschau()
            case .keine: AufnahmeBildPlatzhalter()
            }
        } else {
            AufnahmeBildPlatzhalter()
        }
    }

    /// Der Take am Zeiger, sobald er im Spieler liegt; sonst zeigt die Seite die Titelkarte.
    private var filmbild: AnyView? {
        guard lauf.spieler.hatBild, let player = lauf.spieler.player else { return nil }
        return AnyView(SpielerFlaeche(player: player))
    }

    /// Der Schnitt desselben Videos; er beginnt an der Stelle des Zeigers und gibt seine Stelle beim Verlassen zurück.
    private var schnitt: some View {
        SchnittSeite(
            videoId: lauf.videoId,
            oeffne: { ziel in
                lauf.beenden()
                oeffne(ziel)
            },
            startBei: { lauf.filmStelle($0) },
            beimVerlassen: { film, ms in lauf.schnittVerlassen(film, beiMs: ms) })
    }
}
