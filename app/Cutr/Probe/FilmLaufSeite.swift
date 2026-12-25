import SwiftUI
import UIKit
import DrehKern

// Auftrag FP: die Film-Seite mit dem echten Dreh-Lauf (Vollbild, dunkel). Was sie zeigt, rechnet der Kern (`FilmSeite.bauen`) aus
// der Eingabe des Laufs; die Ansicht (`FilmSeitenAnsicht`) zeichnet es, dieselbe wie im Katalog. Hier wird nur verdrahtet.

struct FilmLaufSeite: View {
    @Bindable var lauf: DrehLauf
    /// Eine andere Seite der App öffnen (aus dem Schnitt oder den Takes); der Dreh geht dafür zu. „Alle Takes“ öffnet dagegen ein
    /// Blatt über dem Dreh (Auftrag FP2: Takes öffnen und schließen lässt den Dreh offen).
    var oeffne: (Ziel) -> Void = { _ in }
    @Environment(AppZustand.self) private var zustand
    @Environment(\.openURL) private var oeffneAdresse
    @Environment(\.scenePhase) private var szene
    @State private var takesOffen = false

    var body: some View {
        Group {
            // Auftrag WG: Beides wird bei jedem Zeichnen gerechnet; dauert es lange, steht es im Protokoll (`Protokoll.arbeit`).
            if let eingabe = Protokoll.arbeit("Film-Eingabe", { lauf.eingabe }) {
                let stand = Protokoll.arbeit("Film-Seite bauen") { FilmSeite.bauen(eingabe) }
                FilmSeitenAnsicht(
                    stand: stand, mitPlan: lauf.mitPlan, kamera: AnyView(kamerabild), film: filmbild,
                    textModus: lauf.textModus, schriftStufe: lauf.schriftStufe, stichworte: lauf.freiStichworte,
                    wartet: lauf.wartet, takes: lauf.takeZeilen, zonenGemerkt: lauf.merker.zonen, kameraBlatt: kameraBlatt,
                    bildHilfen: Set(lauf.merker.bildHilfen), bildHilfenQuelle: lauf.ausruestung?.vorschau.bildHilfen,
                    schnitt: AnyView(schnitt), massstab: lauf.merker.massstab,
                    bildFilm: lauf.bildStellen.isEmpty ? nil : FilmSeite.drehFilm(stand.reihe, stellen: lauf.bildStellen),
                    bilder: lauf.bilder, sicherer: zustand.filmSicherer(fuer: lauf.videoId), aktionen: aktionen)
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
        // Auftrag FP2: Nach dem Löschen eines Stücks steht kurz „Rückgängig“ da.
        .rueckgaengigHinweis(Binding(get: { lauf.loeschHinweis }, set: { lauf.loeschHinweis = $0 })) { _ in
            lauf.stueckZurueckholen()
        }
        .blatt(istOffen: $takesOffen, titel: TakeSeitenText.titel) {
            TakesSeite(videoId: lauf.videoId, oeffne: ziel)
        }
    }

    /// Wohin ein Knopf aus Schnitt oder Takes führt: „Alle Takes“ als Blatt, „Schneiden“ in den Schnitt dieser Seite, alles andere
    /// schließt den Dreh und öffnet die Seite.
    private func ziel(_ ziel: Ziel) {
        switch ziel {
        case .takes(let videoId) where videoId == lauf.videoId:
            takesOffen = true
        case .schneiden(let videoId) where videoId == lauf.videoId:
            takesOffen = false
            lauf.modusWechseln(.schnitt)
        default:
            takesOffen = false
            lauf.beenden()
            oeffne(ziel)
        }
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
            take: { lauf.takeAnsehen($0) },
            massstab: { lauf.massstabSetzen($0) },
            stueckKnopf: { lauf.stueckKnopf($0) },
            umbenennen: { lauf.gewaehltesUmbenennen($0) },
            verschieben: { teil, ms in lauf.stueckZiehen(teil, umMs: ms) })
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

    /// Der Schnitt desselben Videos (mit Plan und beim Losfilmen); er beginnt an der Stelle des Zeigers, gibt seine Stelle beim
    /// Verlassen zurück und hat denselben Maßstab wie die Dreh-Timeline (Auftrag FP2).
    private var schnitt: some View {
        SchnittSeite(
            videoId: lauf.videoId,
            oeffne: ziel,
            startBei: { lauf.filmStelle($0) },
            beimVerlassen: { film, ms in lauf.schnittVerlassen(film, beiMs: ms) },
            massstab: Binding(get: { lauf.merker.massstab }, set: { lauf.massstabSetzen($0) }),
            sichernOben: false)
    }
}
