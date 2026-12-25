import SwiftUI
import DrehKern

// Auftrag SN: der Schnitt eines Videos auf der Film-Seite (`FilmSeitenAnsicht`, Schalter Dreh | Schnitt). Hier wird er geladen (Kern
// `SchnittLader`, abseits des Haupt-Fadens) und gezeigt (`SchnittFlaeche`); jede Änderung speichert sofort über denselben Weg wie die
// übrigen Änderungen der App (`AppZustand.schnittSpeichern`). Der Katalog zeigt dieselbe Seite mit Beispiel-Daten.

struct SchnittSeite: View {
    @Environment(AppZustand.self) private var zustand
    let videoId: Kennung
    /// Katalog: fester Zustand, nichts wird geladen.
    private let fest: Bool
    /// Womit der Film-Streifen aufgeht (Katalog); nil = der ganze Film.
    private let fenster: Range<Int>?

    /// Auftrag FP: Der Film steht nach dem Laden an dieser Stelle (ms im Film; nil = am Anfang), und beim Verlassen bekommt die
    /// Film-Seite die Stelle zurück (Bild und Zeiger bleiben beim Wechsel Dreh | Schnitt, wo sie sind).
    private let startBei: (Film) -> Int?
    private let beimVerlassen: (Film, Int) -> Void

    @State private var arbeit: SchnittArbeit?
    /// Fertig geladen (auch wenn es nichts zu schneiden gibt).
    @State private var geladen = false

    init(videoId: Kennung, startBei: @escaping (Film) -> Int?, beimVerlassen: @escaping (Film, Int) -> Void) {
        self.videoId = videoId
        self.startBei = startBei
        self.beimVerlassen = beimVerlassen
        fest = false
        fenster = nil
    }

    /// Nur Katalog und Bilder: ein fester Schnitt (Beispiel-Daten).
    init(videoId: Kennung, arbeit: SchnittArbeit, fenster: Range<Int>? = nil) {
        self.videoId = videoId
        startBei = { _ in nil }
        beimVerlassen = { _, _ in }
        fest = true
        self.fenster = fenster
        _arbeit = State(initialValue: arbeit)
    }

    var body: some View {
        inhalt
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Farbe.hintergrund.wert)
            .task { await laden() }
            .onDisappear {
                guard let arbeit else { return }
                arbeit.spieler.anhalten()
                beimVerlassen(arbeit.quelle.film, arbeit.zeigerMs)
            }
    }

    @ViewBuilder
    private var inhalt: some View {
        if let arbeit, let inhalt = arbeit.inhalt {
            if inhalt.ansicht.stuecke.isEmpty {
                leer
            } else {
                SchnittFlaeche(arbeit: arbeit, inhalt: inhalt, fenster: fenster)
            }
        } else if geladen || fest {
            leer
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: Laden

    /// Jedes Mal, wenn der Schnitt kommt: Im Dreh kann ein Stück dazugekommen sein. Der Spieler tauscht dann den Film an derselben
    /// Stelle.
    private func laden() async {
        guard !fest, let video = zustand.video(kennung: videoId) else {
            geladen = true
            return
        }
        let ablage = AufnahmeAusruestung.ordner()
        guard let neu = await zustand.schnittBearbeitung(von: video, ordner: ablage) else {
            geladen = true
            return
        }
        if let arbeit {
            await arbeit.geladen(neu)
        } else {
            let z = zustand
            let neueArbeit = SchnittArbeit(
                bearbeitung: nil, spieler: FilmSpieler(), filmOrdner: SchnittLader.filmOrdner(ablage),
                speichern: { schritte, ereignisse in await z.schnittSpeichern(schritte: schritte, ereignisse: ereignisse) },
                uhr: { z.jetzt }, sicherer: z.filmSicherer(fuer: videoId))
            arbeit = neueArbeit
            await neueArbeit.geladen(neu)
            // Auftrag SI: Diese Stelle setzt die App; Abspielen beginnt trotzdem am Anfang, bis der Nutzer etwas bewegt.
            if let ms = startBei(neueArbeit.quelle.film), ms > 0 { neueArbeit.springen(zuMs: ms, vomNutzer: false) }
        }
        geladen = true
    }

    // MARK: Leer

    /// Noch nichts gedreht, das gilt: Die leere Stelle ist der Eingang zum Drehen.
    private var leer: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            Eingang(DrehEinstieg.knopf, symbol: "video", kennung: Bedienkennung.schneiden("drehen")) {
                zustand.drehWunsch = videoId
            }
            Nebentext(SchneidenInhalt.leerWort)
                .accessibilityIdentifier(Bedienkennung.schneiden("leer"))
        }
        .padding(.horizontal, Abstand.seite)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
