import SwiftUI
import UIKit
import DrehKern

// Auftrag DR: die Dreh-Seite mit dem echten Dreh-Lauf (Vollbild, dunkel). Was sie zeigt, rechnet der Kern (`FilmSeite.bauen`) aus
// der Eingabe des Laufs; die Ansicht (`FilmSeitenAnsicht`) zeichnet es, dieselbe wie im Katalog. Hier wird nur verdrahtet.

struct FilmLaufSeite: View {
    @Bindable var lauf: DrehLauf
    @Environment(AppZustand.self) private var zustand
    @Environment(\.openURL) private var oeffneAdresse
    @Environment(\.scenePhase) private var szene

    var body: some View {
        Group {
            // Auftrag DR: Der Stand ist schon gerechnet (`DrehLauf.seite`), sobald sich etwas geändert hat; hier wird nur gezeichnet.
            // Was sich dauernd ändert (laufende Zeit, Kamerabild, Film), lesen die kleinen Ansichten selbst.
            if let stand = lauf.seite {
                FilmSeitenAnsicht(
                    stand: stand, mitPlan: lauf.mitPlan, kamera: AnyView(DrehKameraBild(lauf: lauf)),
                    film: AnyView(DrehFilmBild(lauf: lauf)), stichworte: lauf.freiStichworte, wartet: lauf.wartet,
                    takes: lauf.takeListe, takeBilder: lauf.takeBilder, griffe: lauf.merker.griffe,
                    textFaktor: lauf.merker.textFaktor, verhaeltnis: lauf.verhaeltnis, laufMs: { lauf.laufMs },
                    kameraBlatt: kameraBlatt, bildHilfen: Set(lauf.merker.bildHilfen),
                    bildHilfenQuelle: lauf.ausruestung?.vorschau.bildHilfen, schnitt: AnyView(schnitt),
                    massstab: lauf.merker.massstab, bildFilm: lauf.bildFilm, bilder: lauf.bilder,
                    sicherer: zustand.filmSicherer(fuer: lauf.videoId), aktionen: aktionen)
            } else {
                // Das Video gibt es nicht mehr (auf einem anderen Gerät gelöscht): Die Seite geht zu.
                Farbe.hintergrund.wert
                    .ignoresSafeArea()
                    .onAppear { lauf.beenden() }
            }
        }
        .task { await lauf.oeffnen() }
        // Auftrag WG: Das Protokoll weiß, dass die Film-Seite offen ist und in welchem Modus (für Zeilen zu einem Stillstand).
        .onChange(of: lauf.sitzung.modus, initial: true) { _, neu in Protokoll.film(neu.rawValue) }
        .onDisappear { Protokoll.film(nil) }
        // Auftrag WG: App-Wechsel, Sperren, Anruf: Das bis dahin Gedrehte wird gesichert (mit der Frist, die iOS dafür gibt).
        .onChange(of: szene) { _, neu in
            guard neu == .background else { return }
            let frist = UIApplication.shared.beginBackgroundTask(withName: "Aufnahme sichern")
            lauf.hintergrund {
                if frist != .invalid { UIApplication.shared.endBackgroundTask(frist) }
            }
        }
        // Auftrag FP2: Nach dem Löschen eines Takes steht kurz „Rückgängig“ da.
        .rueckgaengigHinweis(Binding(get: { lauf.loeschHinweis }, set: { lauf.loeschHinweis = $0 })) { _ in
            lauf.loeschenZurueck()
        }
    }

    /// Auftrag KE: das Kamera-Blatt, sobald die Kamera ihre Werte kennt.
    private var kameraBlatt: KameraBlattDaten? {
        // Auftrag KB: `bereit` statt `ansicht`, sonst zeichnet jeder Schritt eines Reglers die ganze Seite neu.
        guard lauf.kameraBlatt.bereit else { return nil }
        // Vorn oder hinten steht nur dann im Blatt, wenn im Bild die Buchstaben mehrerer Kameras statt „Wenden“ stehen.
        let imBlatt = lauf.kameraWechselMoeglich && lauf.seite?.kameraWahl.isEmpty == false
        return KameraBlattDaten(stand: lauf.kameraBlatt, seite: lauf.kameraSeite,
                                seiteWechseln: imBlatt ? { lauf.kameraWechseln($0) } : nil)
    }

    /// Der Schnitt desselben Videos (mit Plan und beim Losfilmen); er beginnt an der Stelle des Zeigers und gibt seine beim Verlassen
    /// zurück.
    private var schnitt: some View {
        SchnittSeite(
            videoId: lauf.videoId, startBei: { lauf.filmStelle($0) },
            beimVerlassen: { film, ms in lauf.schnittVerlassen(film, beiMs: ms) })
    }
}

/// Das Live-Bild. Nachtrag KE: dieselbe Vorschau für vorn und hinten (die Kamera tauscht nur ihren Eingang, die Ansicht bleibt).
private struct DrehKameraBild: View {
    let lauf: DrehLauf

    var body: some View {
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
}

/// Der Take am Zeiger, sobald er im Spieler liegt; bis dahin die ruhige Fläche.
private struct DrehFilmBild: View {
    let lauf: DrehLauf

    var body: some View {
        if lauf.spieler.hatBild, let player = lauf.spieler.player {
            SpielerFlaeche(player: player)
        } else {
            AufnahmeBildPlatzhalter()
        }
    }
}
