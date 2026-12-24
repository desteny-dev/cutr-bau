import SwiftUI
import DrehKern

// Auftrag SN: die Seite „Schneiden“. Sie lädt den Schnitt des Videos (Kern `SchnittLader`, abseits des Haupt-Fadens) und zeigt die
// Schnitt-Fläche (`SchnittFlaeche`); jede Änderung speichert sofort über denselben Weg wie die übrigen Änderungen der App
// (`AppZustand.schnittSpeichern`). Der Katalog zeigt dieselbe Seite mit Beispiel-Daten (`init(videoId:arbeit:blattFest:)`).

struct SchnittSeite: View {
    @Environment(AppZustand.self) private var zustand
    let videoId: Kennung
    private let oeffne: (Ziel) -> Void
    /// Katalog: fester Zustand, nichts wird geladen.
    private let fest: Bool
    private let blattFest: Bool

    /// Auftrag FP: Auf der Film-Seite steht der Film nach dem Laden an dieser Stelle (ms im Film; nil = am Anfang), und beim
    /// Verlassen bekommt die Film-Seite die Stelle zurück (Bild und Zeiger bleiben beim Wechsel Dreh | Schnitt, wo sie sind).
    private let startBei: ((Film) -> Int?)?
    private let beimVerlassen: ((Film, Int) -> Void)?

    @State private var arbeit: SchnittArbeit?
    /// Fertig geladen (auch wenn es nichts zu schneiden gibt).
    @State private var geladen = false

    init(videoId: Kennung, oeffne: @escaping (Ziel) -> Void = { _ in }, startBei: ((Film) -> Int?)? = nil,
         beimVerlassen: ((Film, Int) -> Void)? = nil) {
        self.videoId = videoId
        self.oeffne = oeffne
        self.startBei = startBei
        self.beimVerlassen = beimVerlassen
        fest = false
        blattFest = false
    }

    /// Nur Katalog und Bilder: ein fester Schnitt (Beispiel-Daten); mit `blattFest` ist das Blatt mit den Takes fest gezeichnet.
    init(videoId: Kennung, arbeit: SchnittArbeit, blattFest: Bool = false) {
        self.videoId = videoId
        oeffne = { _ in }
        startBei = nil
        beimVerlassen = nil
        fest = true
        self.blattFest = blattFest
        _arbeit = State(initialValue: arbeit)
    }

    var body: some View {
        inhalt
            .background(Farbe.hintergrund.wert)
            .navigationTitle(SchneidenEinstieg.titel)
            .navigationBarTitleDisplayMode(.inline)
            .task { await laden() }
            .onDisappear {
                arbeit?.spieler.anhalten()
                if let arbeit, let beimVerlassen { beimVerlassen(arbeit.quelle.film, arbeit.zeigerMs) }
            }
    }

    @ViewBuilder
    private var inhalt: some View {
        if let arbeit, let ansicht = arbeit.ansicht {
            if ansicht.stuecke.isEmpty {
                leer
            } else {
                SchnittFlaeche(arbeit: arbeit, ansicht: ansicht, verhaeltnis: verhaeltnis,
                               alleTakes: { oeffne(.takes(videoId)) }, blattFest: blattFest)
            }
        } else if geladen || fest {
            leer
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Breite durch Höhe des Bildes: das Bildformat des Videos (Kern).
    private var verhaeltnis: CGFloat {
        zustand.video(kennung: videoId)?.art.bildformat.seitenverhaeltnis ?? Bildformat.quer.seitenverhaeltnis
    }

    // MARK: Laden

    /// Jedes Mal, wenn die Seite kommt: Auf „Takes“ kann sich geändert haben, welcher Take gilt. Der Spieler tauscht dann den
    /// Film an derselben Stelle.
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
            if let ms = startBei?(neueArbeit.quelle.film), ms > 0 { neueArbeit.springen(zuMs: ms) }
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
        .padding(.top, Abstand.mittel)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
