import DrehKern
import SwiftUI

// Auftrag SN: der Schnitt nach dem Zielbild (`plan/soll_schnitt`). Bild, Karte, Griffe und Leiste stehen genau dort, wo sie im Dreh stehen;
// jeden Platz rechnet der Kern (`SchnittAufteilung`). Diese Seite liest nichts, was sich beim Ziehen oder Abspielen ändert: Das tun kleine
// eigene Ansichten, damit nicht die ganze Seite mit jedem Bild neu entsteht.

/// Der Platz des Schnitts auf der Film-Seite: der ganze Bildschirm. Zurück, Dreh | Schnitt und „Film sichern“ legt sie selbst darüber.
struct SchnittPlatz: Equatable {
    let eingabe: DrehAufteilungEingabe
    /// Ein Griff ist gerade in der Hand.
    let gezogen: @MainActor (DrehGriffe) -> Void
    /// Losgelassen: so bleibt es.
    let fertig: @MainActor (DrehGriffe) -> Void

    static func == (a: SchnittPlatz, b: SchnittPlatz) -> Bool { a.eingabe == b.eingabe }
}

extension EnvironmentValues {
    @Entry var schnittPlatz: SchnittPlatz? = nil
}

struct SchnittFlaeche: View {
    let arbeit: SchnittArbeit
    let inhalt: SchnittInhalt
    /// Womit der Streifen aufgeht (Film-Zeit, Katalog); nil = der ganze Film.
    var fenster: Range<Int>?

    @Environment(\.schnittPlatz) private var platz
    @Environment(\.dynamicTypeSize) private var schriftStufe
    @State private var lauf = TimelineLauf()
    @State private var griff: GriffZug?

    /// Ein Knopf, der gerade nichts tun kann.
    static let blass = 0.35

    private struct GriffZug {
        let aufteilung: SchnittAufteilung
        let anfang: DrehGriffe
        var jetzt: DrehGriffe
    }

    /// Ändert sich das, blendet der Bereich unter dem Streifen über.
    private enum Bereich: Hashable {
        case film, gesichert, stueck, kante, raus, uebergang, ton, raster
    }

    private var ansicht: SchnittAnsicht { inhalt.ansicht }

    var body: some View {
        if let platz {
            let zustand = zustand(platz.eingabe)
            seite(platz, SchnittAufteilung.rechnen(platz.eingabe, unten: zustand), zustand)
        }
    }

    // MARK: Zusammensetzen

    private func seite(_ platz: SchnittPlatz, _ a: SchnittAufteilung, _ zustand: SchnittUnten) -> some View {
        let faktor = a.dreh.leisteFaktor
        let bereich = bereich(zustand)
        return ZStack(alignment: .topLeading) {
            SchnittFilmBild(arbeit: arbeit, ansicht: ansicht)
                .platz(a.dreh.bild, inhalt: a.dreh.bildInhalt, rund: Radius.drehBox)
            SchnittZeitMarke(arbeit: arbeit, gesamtMs: ansicht.dauerMs, faktor: faktor)
                .platz(a.zeit)
            karte(a)
            SchnittUebersichtLeiste(abschnitte: ansicht.abschnittLagen, gesamtMs: ansicht.dauerMs, lauf: lauf, balken: a.uebersicht,
                                    tipp: a.uebersichtTipp)
            SchnittTimeline(
                arbeit: arbeit, inhalt: inhalt, lauf: lauf,
                lage: TimelineLage.streifen(breite: a.timeline.breite, streifen: a.streifen.hoehe, schrift: schriftStufe.timelineFaktor),
                fenster: fenster)
                .offset(x: CGFloat(a.timeline.x), y: CGFloat(a.timeline.y))
            SchnittUntenAnsicht(arbeit: arbeit, ansicht: ansicht, zustand: zustand, lage: a.unten, verhaeltnis: platz.eingabe.verhaeltnis)
                .id(bereich)
                .transition(.opacity)
            griffe(platz, a)
            SchnittLeiste(arbeit: arbeit, a: a)
        }
        .animation(Bewegung.wechsel.animation, value: bereich)
        .onChange(of: arbeit.sicherer.stand) { _, stand in sichernFertig(stand) }
    }

    private func karte(_ a: SchnittAufteilung) -> some View {
        Rundung.rund(Radius.drehBox)
            .fill(Farbe.karte.wert)
            .overlay(Rundung.rund(Radius.drehBox).strokeBorder(Farbe.kartenKante.wert, lineWidth: 1))
            .platz(a.dreh.karte)
            .accessibilityHidden(true)
    }

    // MARK: Was unter dem Streifen steht

    private func zustand(_ e: DrehAufteilungEingabe) -> SchnittUnten {
        if arbeit.kanteAktiv { return .kante }
        switch arbeit.werkzeug {
        case .raus:
            // Wie viel größer die Schrift ist, hängt nicht davon ab, wie viele Wörter es sind: erst fragen, dann messen.
            let u = SchnittAufteilung.rechnen(e, unten: .raus(textHoehe: 0)).unten
            let umbruch = SchnittWortMass.umbruch(arbeit.woerter, breite: u.platz.breite, faktor: u.faktor)
            return .raus(textHoehe: SchnittWortMass.hoehe(umbruch))
        case .ton:
            return .ton
        case .raster, .keins:
            break
        }
        if let teil = arbeit.auswahl.stueck {
            // Mit nur noch einem Take gibt es Liste | Raster nicht mehr, dann auch kein Raster.
            let takes = ansicht.takes(teil: teil).count > 1
            if takes, arbeit.werkzeug == .raster { return .raster }
            return .stueck(kameras: ansicht.kamerasMitBild(teil: teil).count > 1, takes: takes)
        }
        if case .schnittstelle(let naht) = arbeit.auswahl {
            return .uebergang(dauer: ansicht.naehte.first { $0.teilId == naht }.map { $0.art != .schnitt } ?? false)
        }
        return .nichts(pausen: !ansicht.pausen.isEmpty, sichern: Self.hatErgebnis(arbeit.sicherer.stand))
    }

    private func bereich(_ zustand: SchnittUnten) -> Bereich {
        switch zustand {
        case .nichts(_, let sichern): return sichern ? .gesichert : .film
        case .stueck: return .stueck
        case .kante: return .kante
        case .raus: return .raus
        case .uebergang: return .uebergang
        case .ton: return .ton
        case .raster: return .raster
        }
    }

    private static func hatErgebnis(_ stand: FilmSicherer.Stand) -> Bool {
        switch stand {
        case .fertig, .fehler: return true
        case .bereit, .baut: return false
        }
    }

    /// Fertig oder Fehler steht dort, wo sonst der ganze Film steht. Was gerade in der Hand ist, bleibt; dann steht es danach da.
    private func sichernFertig(_ stand: FilmSicherer.Stand) {
        guard Self.hatErgebnis(stand), !arbeit.kanteOffen, arbeit.raus == nil else { return }
        arbeit.auswahl = .nichts
    }

    // MARK: Griffe

    @ViewBuilder
    private func griffe(_ platz: SchnittPlatz, _ a: SchnittAufteilung) -> some View {
        let jetzt = platz.eingabe.griffe
        if a.bildBeweglich {
            DrehGriffStrich(
                griff: .bild, strich: a.dreh.griffBild, tipp: a.griffBildTipp, name: "Grenze unter dem Bild",
                zieht: { um in ziehen(platz, a) { $0.aufteilung.bildGezogen(um: um, griffe: $0.anfang) } },
                endet: { losgelassen(platz) },
                rueckt: { platz.fertig(a.bildGezogen(um: $0, griffe: jetzt)) })
        }
        DrehGriffStrich(
            griff: .timeline, strich: a.griffStreifen, tipp: a.griffStreifenTipp, name: "Grenze unter dem Film-Streifen",
            zieht: { um in ziehen(platz, a) { $0.aufteilung.gezogen(um: um, griffe: $0.anfang) } },
            endet: { losgelassen(platz) },
            rueckt: { platz.fertig(a.gezogen(um: $0, griffe: jetzt)) })
    }

    private func ziehen(_ platz: SchnittPlatz, _ a: SchnittAufteilung, _ rechnen: (GriffZug) -> DrehGriffe) {
        var zug = griff ?? GriffZug(aufteilung: a, anfang: platz.eingabe.griffe, jetzt: platz.eingabe.griffe)
        zug.jetzt = rechnen(zug)
        griff = zug
        platz.gezogen(zug.jetzt)
    }

    private func losgelassen(_ platz: SchnittPlatz) {
        if let griff { platz.fertig(griff.jetzt) }
        griff = nil
    }
}

// MARK: - Bild

/// Der Film an der Stelle des Zeigers; beim Ziehen einer Kante genau ihr Bild. Ein Tipp spielt ab und hält an.
private struct SchnittFilmBild: View {
    let arbeit: SchnittArbeit
    let ansicht: SchnittAnsicht

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let spieler = arbeit.spieler
        let kante = Mass.wiedergabeHoehe * displayScale
        ZStack {
            if let player = spieler.player, spieler.hatBild {
                SpielerFlaeche(player: player)
            } else if let bilder = arbeit.bilder, let bild = ansicht.film.bild(beiMs: arbeit.zeigerMs) {
                FilmBildKachel(bild: bild, bilder: bilder, kante: kante)
            } else {
                AufnahmeBildPlatzhalter()
            }
            if let bilder = arbeit.bilder, let vorschau = arbeit.vorschauBild {
                FilmBildKachel(bild: vorschau, bilder: bilder, kante: kante, genau: true)
            }
            if arbeit.vorschauBild == nil, ansicht.film.fehltBei(ms: arbeit.zeigerMs) {
                Farbe.karte.wert
                Text(SchneidenInhalt.fehltWort)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.text.wert)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { spieler.umschalten() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spieler.laeuft ? SchnittText.anhalten : SchnittMoeglichkeit.abspielen.wort)
        .accessibilityValue(SchnittText.zeit(arbeit.zeigerMs, von: ansicht.dauerMs))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { spieler.umschalten() }
        .accessibilityIdentifier(Bedienkennung.schneiden("film"))
    }
}

/// „0:26 / 0:58“ unten rechts im Bild.
private struct SchnittZeitMarke: View {
    let arbeit: SchnittArbeit
    let gesamtMs: Int
    let faktor: Double

    var body: some View {
        Text(SchnittText.zeit(arbeit.zeigerMs, von: gesamtMs))
            .font(Schrift.dreh(14 * faktor, .semibold))
            .monospacedDigit()
            .foregroundStyle(Farbe.text.wert)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, Abstand.mittel)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Farbe.karte.wert.opacity(BildKreis.glas), in: Capsule())
            .allowsHitTesting(false)
            .accessibilityIdentifier(Bedienkennung.schneiden("zeit"))
    }
}

// MARK: - Leiste

/// Rückgängig, Abspielen, Wiederholen: nur Symbole, an den Plätzen der Leiste des Drehs.
private struct SchnittLeiste: View {
    let arbeit: SchnittArbeit
    let a: SchnittAufteilung

    var body: some View {
        Capsule()
            .fill(Farbe.karte.wert.opacity(0.96))
            .overlay(Capsule().fill(Farbe.fuellung.wert))
            .overlay(Capsule().strokeBorder(Farbe.kartenKante.wert, lineWidth: 1))
            .platz(a.dreh.leiste)
            .accessibilityHidden(true)
        schritt("arrow.uturn.backward", SchnittText.rueckgaengig, geht: arbeit.bearbeitung?.kannRueckgaengig ?? false,
                kennung: Bedienkennung.schneiden("rueckgaengig")) { arbeit.rueckgaengig() }
            .platz(a.rueckgaengig)
        SchnittSpielKnopf(spieler: arbeit.spieler)
            .platz(a.abspielen)
        schritt("arrow.uturn.forward", SchnittText.wiederholen, geht: arbeit.bearbeitung?.kannWiederholen ?? false,
                kennung: Bedienkennung.schneiden("wiederholen")) { arbeit.wiederholen() }
            .platz(a.wiederholen)
    }

    private func schritt(_ symbol: String, _ wort: String, geht: Bool, kennung: String, aktion: @escaping () -> Void) -> some View {
        Taste(haptik: .leicht, aktion: aktion) {
            Image(systemName: symbol)
                .font(Schrift.dreh(21, .medium))
                .foregroundStyle(Farbe.text.wert)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .disabled(!geht)
        .opacity(geht ? 1 : SchnittFlaeche.blass)
        .accessibilityLabel(wort)
        .accessibilityIdentifier(kennung)
    }
}

private struct SchnittSpielKnopf: View {
    let spieler: FilmSpieler

    var body: some View {
        Taste(haptik: .leicht, aktion: { spieler.umschalten() }) {
            Image(systemName: spieler.laeuft ? "pause.fill" : "play.fill")
                .font(Schrift.dreh(20, .bold))
                .foregroundStyle(Farbe.aufAkzent.wert)
                .frame(width: 48, height: 48)
                .background(Farbe.akzent.wert, in: Circle())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(spieler.laeuft ? SchnittText.anhalten : SchnittMoeglichkeit.abspielen.wort)
        .accessibilityIdentifier(Bedienkennung.schneiden("abspielen"))
    }
}
