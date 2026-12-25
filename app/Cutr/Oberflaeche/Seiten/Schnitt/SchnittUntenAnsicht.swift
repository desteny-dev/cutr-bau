import DrehKern
import SwiftUI

// Auftrag SN: der Bereich unter dem Film-Streifen. Er zeigt nur, was zur Wahl gehört (Soll-Bilder `schnitt_1` bis `schnitt_6`); jeder Platz
// kommt aus dem Kern (`SchnittUntenLage`). Was sich beim Ziehen und Abspielen ständig ändert, liest jeweils eine eigene kleine Ansicht.

/// Abstände in den Zeilen des unteren Bereichs (Soll-Bilder `schnitt_2`, `schnitt_6`).
private enum ZeilenMass {
    static let nachBild: CGFloat = 14
    /// Der Strich zwischen zwei Takes beginnt dort, wo ihr Text beginnt.
    static let strichAb: CGFloat = 74
    static let zusatz: CGFloat = 10
    static let punkt: CGFloat = 6
    static let innen: CGFloat = 18
}

struct SchnittUntenAnsicht: View {
    let arbeit: SchnittArbeit
    let ansicht: SchnittAnsicht
    let zustand: SchnittUnten
    let lage: SchnittUntenLage
    /// Breite durch Höhe des Films (für die großen Bilder der Takes).
    let verhaeltnis: Double

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(lage.linien.enumerated()), id: \.offset) { stelle in
                Farbe.kartenKante.wert
                    .platz(stelle.element)
                    .accessibilityHidden(true)
            }
            inhalt
        }
    }

    @ViewBuilder
    private var inhalt: some View {
        switch zustand {
        case .nichts:
            nichts
        case .stueck:
            stueck
        case .kante:
            if let teil = arbeit.auswahl.stueck {
                kopf(teil)
                woerter { umbruch, platz in
                    SchnittKantenWoerter(arbeit: arbeit, ansicht: ansicht, umbruch: umbruch, platz: platz, faktor: lage.faktor)
                }
            }
        case .raus:
            raus
        case .uebergang:
            if case .schnittstelle(let naht) = arbeit.auswahl {
                SchnittUebergangFeld(arbeit: arbeit, ansicht: ansicht, naht: naht, lage: lage)
            }
        case .ton:
            if let teil = arbeit.auswahl.stueck {
                SchnittTonFeld(arbeit: arbeit, ansicht: ansicht, teil: teil, lage: lage)
            }
        case .raster:
            raster
        }
    }

    // MARK: Der ganze Film

    @ViewBuilder
    private var nichts: some View {
        if let platz = lage.info {
            info
                .platz(platz, ausrichtung: .leading)
        }
        if let platz = lage.titel {
            Text(ansicht.stand.video.titel)
                .font(Schrift.dreh(24 * lage.faktor, .bold))
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
                .platz(platz, ausrichtung: .leading)
        }
        if let platz = lage.pausen {
            SchnittPausenZeile(arbeit: arbeit, ansicht: ansicht, faktor: lage.faktor)
                .platz(platz)
        }
        if let platz = lage.sichern {
            SchnittSichernZeile(sicherer: arbeit.sicherer, faktor: lage.faktor)
                .platz(platz)
        }
        if let platz = lage.rollt, !arbeit.rede.saetze.isEmpty {
            SchnittMitlaufText(arbeit: arbeit, faktor: lage.faktor, hoehe: platz.hoehe)
                .platz(platz)
        }
    }

    /// „6 Stücke · 0:58“; fehlen Aufnahmen auf diesem iPhone, steht das hier.
    private var info: some View {
        let fehlen = ansicht.film.fehlende.count
        return Text(fehlen > 0 ? FilmSichernText.fehlen(fehlen)
            : SchnittTexte.filmZeile(stuecke: ansicht.stuecke.count, dauerMs: ansicht.dauerMs))
            .font(Schrift.dreh(14 * lage.faktor, .medium))
            .foregroundStyle(fehlen > 0 ? DrehFarbe.orange.wert : Farbe.nebentext.wert)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityIdentifier(Bedienkennung.schneiden("info"))
    }

    // MARK: Ein Stück

    @ViewBuilder
    private var stueck: some View {
        if let teil = arbeit.auswahl.stueck {
            kopf(teil)
            if lage.werkzeuge.count == 4 {
                SchnittTrennenKnopf(arbeit: arbeit, kreis: lage.kreis, faktor: lage.faktor)
                    .platz(lage.werkzeuge[0])
                SchnittWerkzeugKnopf(wort: SchnittText.stelleRaus, kreis: lage.kreis, faktor: lage.faktor,
                                     kennung: Bedienkennung.schneiden("stelle_raus"), aktion: { arbeit.rausBeginnt() }) {
                    HStack(spacing: Abstand.klein) {
                        Image(systemName: "chevron.left")
                        Image(systemName: "chevron.right")
                    }
                    .font(Schrift.dreh(17, .bold))
                }
                .platz(lage.werkzeuge[1])
                SchnittWerkzeugKnopf(wort: SchnittText.ton, kreis: lage.kreis, faktor: lage.faktor,
                                     kennung: Bedienkennung.schneiden("ton"), aktion: { arbeit.werkzeug = .ton }) {
                    Image(systemName: ansicht.stueck(teil: teil)?.stumm == true ? "speaker.slash" : "speaker.wave.2")
                }
                .platz(lage.werkzeuge[2])
                // Das letzte Stück im Film bleibt; dann gibt es den Knopf nicht.
                if arbeit.kannEntfernen {
                    SchnittWerkzeugKnopf(wort: SchnittText.entfernen, kreis: lage.kreis, faktor: lage.faktor,
                                         kennung: Bedienkennung.schneiden("entfernen"), aktion: { arbeit.entfernen() }) {
                        Image(systemName: "xmark")
                    }
                    .platz(lage.werkzeuge[3])
                }
            }
            if let platz = lage.kameras {
                SchnittKameraWahl(arbeit: arbeit, ansicht: ansicht, teil: teil)
                    .platz(platz, ausrichtung: .leading)
            }
            if let platz = lage.takeTitel {
                Text(SchnittText.takes)
                    .font(Schrift.dreh(17 * lage.faktor, .semibold))
                    .foregroundStyle(Farbe.nebentext.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                    .platz(platz, ausrichtung: .leading)
            }
            takeSchalter
            if let platz = lage.rollt {
                SchnittTakeListe(arbeit: arbeit, ansicht: ansicht, teil: teil, faktor: lage.faktor)
                    .id(teil)
                    .platz(platz, ausrichtung: .top)
            }
        }
    }

    /// Liste | Raster, rechts in der Zeile über den Takes (in der Liste wie im Raster).
    @ViewBuilder
    private var takeSchalter: some View {
        if let platz = lage.takeWahl {
            SchnittTakeSchalter(arbeit: arbeit)
                .platz(platz, ausrichtung: .trailing)
        }
    }

    @ViewBuilder
    private func kopf(_ teil: Kennung) -> some View {
        if let platz = lage.titel {
            SchnittStueckKopf(arbeit: arbeit, ansicht: ansicht, teil: teil, faktor: lage.faktor)
                .platz(platz)
        }
    }

    /// Einmal messen, wie die Wörter umbrechen; beim Ziehen ändert sich nur, wie sie dastehen.
    @ViewBuilder
    private func woerter<Feld: View>(@ViewBuilder _ feld: (WortUmbruch, BildRechteck) -> Feld) -> some View {
        if let platz = lage.rollt, !arbeit.woerter.isEmpty {
            feld(SchnittWortMass.umbruch(arbeit.woerter, breite: platz.breite, faktor: lage.faktor), platz)
                .platz(platz, ausrichtung: .topLeading)
        }
    }

    // MARK: Stelle raus

    @ViewBuilder
    private var raus: some View {
        if let teil = arbeit.auswahl.stueck {
            kopf(teil)
            woerter { umbruch, platz in
                SchnittRausWoerter(arbeit: arbeit, ansicht: ansicht, umbruch: umbruch, platz: platz, faktor: lage.faktor)
            }
            if let platz = lage.abbrechen {
                Taste(haptik: .leicht, aktion: { arbeit.rausAbbrechen() }) {
                    SchnittPille(wort: SchnittText.abbrechen, faktor: lage.faktor, grund: Farbe.fuellung.wert, farbe: Farbe.text.wert)
                }
                .accessibilityIdentifier(Bedienkennung.schneiden("raus_abbrechen"))
                .platz(platz)
            }
            if let platz = lage.bestaetigen {
                SchnittRausKnopf(arbeit: arbeit, faktor: lage.faktor)
                    .platz(platz)
            }
        }
    }

    // MARK: Die Takes groß

    @ViewBuilder
    private var raster: some View {
        if let teil = arbeit.auswahl.stueck {
            if let platz = lage.titel {
                Text(SchnittText.takes)
                    .font(Schrift.dreh(22 * lage.faktor, .bold))
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                    .platz(platz, ausrichtung: .leading)
            }
            takeSchalter
            if let platz = lage.rollt {
                SchnittTakeRaster(arbeit: arbeit, ansicht: ansicht, teil: teil, faktor: lage.faktor, verhaeltnis: verhaeltnis)
                    .platz(platz, ausrichtung: .top)
            }
        }
    }
}

// MARK: - Kopf des Stücks

/// Nummer in der Farbe des Kapitels, Name, Buchstabe des Abschnitts, rechts die Dauer.
private struct SchnittStueckKopf: View {
    let arbeit: SchnittArbeit
    let ansicht: SchnittAnsicht
    let teil: Kennung
    let faktor: Double

    var body: some View {
        HStack(spacing: Abstand.mittel) {
            Text(ansicht.nummer(teil: teil))
                .font(Schrift.dreh(13, .bold))
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, Abstand.winzig)
                .frame(width: 30, height: 30)
                .background(KapitelFarbe.fuellung(ansicht.farbe(teil: teil), prozent: 50), in: Circle())
            Text(ansicht.titel(teil: teil))
                .font(Schrift.dreh(22 * faktor, .bold))
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            if let buchstabe = ansicht.buchstabe(teil: teil) {
                Text(buchstabe)
                    .font(Schrift.dreh(13, .bold))
                    .foregroundStyle(Farbe.aufAkzent.wert)
                    .frame(width: 22, height: 22)
                    .background(Farbe.akzent.wert, in: Circle())
            }
            Spacer(minLength: 0)
            SchnittStueckDauer(arbeit: arbeit, ansicht: ansicht, teil: teil, faktor: faktor)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(Bedienkennung.schneiden("gewaehlt"))
    }
}

/// „0:09“; beim Ziehen einer Kante mit Zehnteln („0:09,2“).
private struct SchnittStueckDauer: View {
    let arbeit: SchnittArbeit
    let ansicht: SchnittAnsicht
    let teil: Kennung
    let faktor: Double

    var body: some View {
        let dauer = ansicht.stueck(teil: teil)?.dauerMs ?? 0
        Text(arbeit.zug.map { DauerText.uhrZehntel(ms: dauer + $0.umMs) } ?? DauerText.uhr(ms: dauer))
            .font(Schrift.dreh(15 * faktor))
            .monospacedDigit()
            .foregroundStyle(Farbe.nebentext.wert)
            .fixedSize()
    }
}

// MARK: - Werkzeuge

/// Ein Kreis mit Symbol, darunter das Wort; beides zusammen ist der Knopf.
private struct SchnittWerkzeugKnopf<Symbol: View>: View {
    let wort: String
    let kreis: Double
    let faktor: Double
    let kennung: String
    let aktion: () -> Void
    @ViewBuilder let symbol: () -> Symbol

    var body: some View {
        Taste(haptik: .leicht, aktion: aktion) {
            VStack(spacing: 0) {
                symbol()
                    .font(Schrift.dreh(21, .medium))
                    .foregroundStyle(Farbe.text.wert)
                    .frame(width: CGFloat(kreis), height: CGFloat(kreis))
                    .background(Farbe.fuellung.wert, in: Circle())
                Spacer(minLength: 0)
                Text(wort)
                    .font(Schrift.dreh(13 * faktor, .medium))
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(wort)
        .accessibilityIdentifier(kennung)
    }
}

/// Trennen geht nur, wenn der Zeiger weit genug im gewählten Stück steht; nur dieser Knopf liest dafür den Zeiger.
private struct SchnittTrennenKnopf: View {
    let arbeit: SchnittArbeit
    let kreis: Double
    let faktor: Double

    var body: some View {
        let geht = arbeit.kannTrennen
        SchnittWerkzeugKnopf(wort: SchnittText.trennen, kreis: kreis, faktor: faktor, kennung: Bedienkennung.schneiden("trennen"),
                             aktion: { arbeit.trennen() }) {
            Image(systemName: "scissors")
        }
        .disabled(!geht)
        .opacity(geht ? 1 : SchnittFlaeche.blass)
    }
}

/// Die Kameras, die das Stück aufgenommen haben; gewählt ist weiß. Steht der Zeiger im Stück, gilt die Wahl ab dort.
private struct SchnittKameraWahl: View {
    let arbeit: SchnittArbeit
    let ansicht: SchnittAnsicht
    let teil: Kennung

    var body: some View {
        let ab = stelle
        HStack(spacing: Abstand.mittel) {
            ForEach(ansicht.kamerasMitBild(teil: teil, filmMs: ab), id: \.buchstabe) { k in
                Taste(haptik: .auswahl, aktion: { waehle(k.buchstabe) }) {
                    Text(k.buchstabe.rawValue)
                        .font(Schrift.dreh(17, .semibold))
                        .foregroundStyle(k.gewaehlt ? Farbe.aufAkzent.wert : Farbe.text.wert)
                        .frame(width: Mass.tippMin, height: Mass.tippMin)
                        .background(k.gewaehlt ? Farbe.akzent.wert : Farbe.fuellung.wert, in: Circle())
                        .contentShape(Circle())
                }
                .accessibilityLabel(SchnittText.kameraVorlesen(k.buchstabe))
                .accessibilityAddTraits(k.gewaehlt ? .isSelected : [])
                .accessibilityIdentifier(Bedienkennung.schneiden("kamera_" + k.buchstabe.rawValue))
            }
        }
    }

    private var stelle: Int? {
        guard let s = ansicht.stueck(teil: teil) else { return nil }
        let ms = arbeit.zeigerMs
        return ms > s.filmVonMs && ms < s.filmBisMs ? ms : nil
    }

    private func waehle(_ buchstabe: KameraBuchstabe) {
        let teil = teil
        let ab = stelle
        arbeit.aendern { a, jetzt in a.kamera(teil: teil, buchstabe: buchstabe, filmMs: ab, jetzt: jetzt) }
    }
}

// MARK: - Takes

/// Liste | Raster.
private struct SchnittTakeSchalter: View {
    let arbeit: SchnittArbeit

    var body: some View {
        AnsichtWahl(
            gewaehlt: Binding(
                get: { arbeit.werkzeug == .raster ? .raster : .liste },
                set: { neu in arbeit.werkzeug = neu == .raster ? .raster : .keins }),
            kennungListe: Bedienkennung.schneiden("takes_liste"), kennungRaster: Bedienkennung.schneiden("takes_raster"))
    }
}

/// Ein Tipp auf einen Take nimmt ihn in den Film.
@MainActor
private func nimmTake(_ z: SchnittTakeZeile, teil: Kennung, _ arbeit: SchnittArbeit) {
    guard !z.wahl.gewaehlt else { return }
    let wahl = z.wahl
    arbeit.aendern { a, jetzt in a.tausche(teil: teil, drehId: wahl.drehId, nummer: wahl.nummer, jetzt: jetzt) }
}

private struct SchnittTakeListe: View {
    let arbeit: SchnittArbeit
    let ansicht: SchnittAnsicht
    let teil: Kennung
    let faktor: Double

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(ansicht.takes(teil: teil), id: \.wahl.nummer) { z in
                    zeile(z)
                }
            }
            .padding(.horizontal, Abstand.rand)
        }
        .scrollIndicators(.hidden)
    }

    private func zeile(_ z: SchnittTakeZeile) -> some View {
        Taste(haptik: z.wahl.gewaehlt ? nil : .auswahl, stil: .zeile, aktion: { nimmTake(z, teil: teil, arbeit) }) {
            HStack(spacing: ZeilenMass.nachBild) {
                FilmBildKachel(bild: ansicht.takeBild(teil: teil, drehId: z.wahl.drehId, nummer: z.wahl.nummer), bilder: arbeit.bilder,
                               kante: 180)
                    .frame(width: 60, height: 34)
                    .clipShape(Rundung.rund(Radius.kachelBild))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Abstand.winzig) {
                    Text(SchnittText.take(z.wahl.nummer))
                        .font(Schrift.dreh(17 * faktor, .semibold))
                        .foregroundStyle(Farbe.text.wert)
                    SchnittTakeZusatz(z: z, hinweis: ansicht.takeHinweis(z), faktor: faktor)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                if z.wahl.gewaehlt {
                    Text(DrehTakes.imFilmWort)
                        .font(Schrift.dreh(13 * faktor, .medium))
                        .foregroundStyle(Farbe.nebentext.wert)
                        .fixedSize()
                }
                SchnittTakeKreis(gewaehlt: z.wahl.gewaehlt)
            }
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .contentShape(Rectangle())
        }
        .overlay(alignment: .bottom) {
            Farbe.kartenKante.wert
                .frame(height: Mass.haarlinie)
                .padding(.leading, ZeilenMass.strichAb)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(z.wahl.gewaehlt ? .isSelected : [])
        .accessibilityIdentifier(Bedienkennung.schneiden("take_" + String(z.wahl.nummer)))
    }
}

/// „0:09“ und, wenn der Take nicht ganz ist, warum.
private struct SchnittTakeZusatz: View {
    let z: SchnittTakeZeile
    let hinweis: String?
    let faktor: Double

    var body: some View {
        HStack(spacing: ZeilenMass.zusatz) {
            Text(DauerText.uhr(ms: z.wahl.dauerMs))
                .font(Schrift.dreh(14 * faktor))
                .foregroundStyle(Farbe.nebentext.wert)
                .fixedSize()
            if let hinweis {
                HStack(spacing: ZeilenMass.punkt) {
                    Circle()
                        .frame(width: 9, height: 9)
                    Text(hinweis)
                        .font(Schrift.dreh(14 * faktor, .medium))
                        .minimumScaleFactor(0.7)
                }
                .foregroundStyle(DrehFarbe.orange.wert)
            }
        }
    }
}

/// Weiß mit Haken: im Film.
private struct SchnittTakeKreis: View {
    let gewaehlt: Bool

    var body: some View {
        ZStack {
            if gewaehlt {
                Circle()
                    .fill(Farbe.akzent.wert)
                Image(systemName: "checkmark")
                    .font(Schrift.dreh(12, .bold))
                    .foregroundStyle(Farbe.aufAkzent.wert)
            } else {
                Circle()
                    .strokeBorder(Farbe.nebentext.wert.opacity(0.6), lineWidth: 2)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }
}

private struct SchnittTakeRaster: View {
    let arbeit: SchnittArbeit
    let ansicht: SchnittAnsicht
    let teil: Kennung
    let faktor: Double
    let verhaeltnis: Double

    @Environment(\.displayScale) private var displayScale

    /// So viele Bilder nebeneinander; ein Film im Hochformat hat schmale.
    private var spalten: Int { verhaeltnis < 1 ? 3 : 2 }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Abstand.normal), count: spalten), spacing: Abstand.rand) {
                ForEach(ansicht.takes(teil: teil), id: \.wahl.nummer) { z in
                    kachel(z)
                }
            }
            .padding(.horizontal, Abstand.rand)
            .padding(.vertical, Abstand.klein)
        }
        .scrollIndicators(.hidden)
    }

    private func kachel(_ z: SchnittTakeZeile) -> some View {
        Taste(haptik: z.wahl.gewaehlt ? nil : .auswahl, stil: .zeile, aktion: { nimmTake(z, teil: teil, arbeit) }) {
            VStack(alignment: .leading, spacing: Abstand.mittel) {
                FilmBildKachel(bild: ansicht.takeBild(teil: teil, drehId: z.wahl.drehId, nummer: z.wahl.nummer), bilder: arbeit.bilder,
                               kante: 200 * displayScale)
                    .aspectRatio(CGFloat(max(0.1, verhaeltnis)), contentMode: .fit)
                    .clipShape(Rundung.rund(Radius.kachelBild))
                    .overlay {
                        if z.wahl.gewaehlt {
                            Rundung.rund(Radius.kachelBild).strokeBorder(Farbe.akzent.wert, lineWidth: 3)
                        }
                    }
                VStack(alignment: .leading, spacing: Abstand.winzig) {
                    Text(SchnittText.take(z.wahl.nummer))
                        .font(Schrift.dreh(15 * faktor, .semibold))
                        .foregroundStyle(Farbe.text.wert)
                    SchnittTakeZusatz(z: z, hinweis: ansicht.takeHinweis(z), faktor: faktor)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(z.wahl.gewaehlt ? .isSelected : [])
        .accessibilityIdentifier(Bedienkennung.schneiden("take_" + String(z.wahl.nummer)))
    }
}

// MARK: - Knöpfe mit Wort

/// Ein breiter runder Knopf, der seinen Platz füllt.
private struct SchnittPille: View {
    let wort: String
    let faktor: Double
    let grund: Color
    let farbe: Color

    var body: some View {
        Text(wort)
            .font(Schrift.dreh(17 * faktor, .semibold))
            .foregroundStyle(farbe)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, Abstand.normal)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(grund, in: Capsule())
            .contentShape(Capsule())
    }
}

/// „1,8 s raus“: Nur dieser Knopf liest die Griffe.
private struct SchnittRausKnopf: View {
    let arbeit: SchnittArbeit
    let faktor: Double

    var body: some View {
        let ms = arbeit.raus.map { $0.bisMs - $0.vonMs } ?? 0
        Taste(haptik: .mittel, aktion: { arbeit.rausBestaetigt() }) {
            SchnittPille(wort: SchnittTexte.rausKnopf(ms), faktor: faktor, grund: Farbe.rot.wert, farbe: Farbe.text.wert)
                .monospacedDigit()
        }
        .accessibilityIdentifier(Bedienkennung.schneiden("raus"))
    }
}

/// „4 Pausen 0:06  Raus“, danach „4 Pausen raus … Wieder rein“.
private struct SchnittPausenZeile: View {
    let arbeit: SchnittArbeit
    let ansicht: SchnittAnsicht
    let faktor: Double

    var body: some View {
        let an = ansicht.stilleAn
        HStack(spacing: ZeilenMass.zusatz) {
            Image(systemName: "speaker.wave.2")
                .font(Schrift.dreh(17 * faktor))
                .foregroundStyle(Farbe.nebentext.wert)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(SchnittTexte.pausen(ansicht.pausen.count) + (an ? " raus" : ""))
                .font(Schrift.dreh(17 * faktor, .medium))
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(DauerText.uhr(ms: ansicht.pausen.reduce(0) { $0 + $1.dauerMs }))
                .font(Schrift.dreh(15 * faktor))
                .foregroundStyle(Farbe.nebentext.wert)
                .fixedSize()
            Spacer(minLength: 0)
            Taste(haptik: .leicht, aktion: { arbeit.stille(raus: !an) }) {
                Text(an ? SchnittText.wiederRein : SchnittText.raus)
                    .font(Schrift.dreh(15 * faktor, .semibold))
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                    .padding(.horizontal, Abstand.rand)
                    .frame(minWidth: 100)
                    .frame(height: 38)
                    .background(Farbe.fuellung.wert, in: Capsule())
                    .frame(height: Mass.tippMin)
                    .contentShape(Rectangle())
            }
            .fixedSize()
            .accessibilityLabel(an ? SchnittText.pausenRein : SchnittText.pausenRaus)
            .accessibilityIdentifier(Bedienkennung.schneiden("alle_pausen"))
        }
    }
}

// MARK: - Film sichern

/// Was „Film sichern“ zuletzt ergab: in Fotos, mit dem Weg dorthin, oder der Fehler mit „Nochmal“.
private struct SchnittSichernZeile: View {
    let sicherer: FilmSicherer
    let faktor: Double

    @Environment(\.openURL) private var oeffneAdresse

    var body: some View {
        HStack(spacing: Abstand.normal) {
            switch sicherer.stand {
            case .bereit, .baut:
                EmptyView()
            case .fertig:
                kreis("checkmark", DrehFarbe.gruen.wert)
                VStack(alignment: .leading, spacing: Abstand.winzig) {
                    Text(SchnittText.gesichert)
                        .font(Schrift.dreh(17 * faktor, .semibold))
                        .foregroundStyle(Farbe.text.wert)
                    if let ms = sicherer.gesichertMs {
                        Text(SchnittTexte.gesichertZeile(aufloesung: sicherer.gesichertGroesse, dauerMs: ms))
                            .font(Schrift.dreh(14 * faktor))
                            .foregroundStyle(Farbe.nebentext.wert)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                knopf(SchnittText.ansehen, FilmSichernText.inFotos) {
                    if let adresse = URL(string: FilmSichernText.fotosAdresse) { oeffneAdresse(adresse) }
                }
                .accessibilityValue(FilmSichernText.fertigWert(gesichertMs: sicherer.gesichertMs, filmMs: sicherer.gesichertFilmMs,
                                                               ausFotos: sicherer.gesichertAusFotos))
                .accessibilityIdentifier(Bedienkennung.filmSichern("fotos"))
            case .fehler(let satz):
                kreis("exclamationmark", DrehFarbe.orange.wert)
                Text(satz)
                    .font(Schrift.dreh(14 * faktor, .medium))
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(3)
                    .minimumScaleFactor(0.6)
                    .accessibilityIdentifier(Bedienkennung.filmSichern("fehler"))
                Spacer(minLength: 0)
                knopf(SchnittText.nochmalKurz, FilmSichernText.nochmal) { sicherer.sichern() }
                    .accessibilityIdentifier(Bedienkennung.filmSichern("nochmal"))
            }
        }
        .padding(.leading, ZeilenMass.innen)
        .padding(.trailing, Abstand.klein)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Farbe.karteInnen.wert, in: Rundung.rund(24))
        .accessibilityElement(children: .contain)
    }

    private func kreis(_ symbol: String, _ farbe: Color) -> some View {
        Image(systemName: symbol)
            .font(Schrift.dreh(18, .bold))
            .foregroundStyle(Farbe.aufAkzent.wert)
            .frame(width: 40, height: 40)
            .background(farbe, in: Circle())
            .accessibilityHidden(true)
    }

    private func knopf(_ wort: String, _ vorlesen: String, aktion: @escaping () -> Void) -> some View {
        Taste(haptik: .leicht, aktion: aktion) {
            Text(wort)
                .font(Schrift.dreh(16 * faktor, .semibold))
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .padding(.horizontal, Abstand.normal)
                .frame(minWidth: Mass.tippMin, minHeight: Mass.tippMin)
                .contentShape(Rectangle())
        }
        .fixedSize()
        .accessibilityLabel(vorlesen)
    }
}

// MARK: - Ton

/// Lautstärke des Stücks und Stumm.
private struct SchnittTonFeld: View {
    let arbeit: SchnittArbeit
    let ansicht: SchnittAnsicht
    let teil: Kennung
    let lage: SchnittUntenLage

    var body: some View {
        let s = ansicht.stueck(teil: teil)
        let stumm = s?.stumm ?? false
        let wert = arbeit.lautstaerkeZug ?? s?.lautstaerke ?? 100
        let leise = stumm && arbeit.lautstaerkeZug == nil
        if let platz = lage.titel {
            HStack(spacing: 0) {
                Taste(haptik: .leicht, aktion: { arbeit.werkzeug = .keins }) {
                    HStack(spacing: Abstand.klein) {
                        Image(systemName: "chevron.left")
                            .font(Schrift.dreh(17, .semibold))
                            .frame(width: 28, alignment: .leading)
                        Text(SchnittText.ton)
                            .font(Schrift.dreh(22 * lage.faktor, .bold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(Farbe.text.wert)
                    .frame(minHeight: Mass.tippMin)
                    .padding(.trailing, Abstand.rand)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(SchnittText.zurueck)
                .accessibilityIdentifier(Bedienkennung.schneiden("ton_zurueck"))
                Spacer(minLength: 0)
                Text(leise ? SchnittText.stumm : SchnittText.prozent(wert))
                    .font(Schrift.dreh(17 * lage.faktor, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Farbe.text.wert)
                    .fixedSize()
                    .accessibilityHidden(true)
            }
            .platz(platz)
        }
        if let platz = lage.stumm {
            Taste(haptik: .auswahl, aktion: { arbeit.ton(lautstaerke: s?.lautstaerke ?? 100, stumm: !stumm) }) {
                Image(systemName: stumm ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(Schrift.dreh(17, .semibold))
                    .foregroundStyle(stumm ? Farbe.aufAkzent.wert : Farbe.text.wert)
                    .frame(width: Mass.tippMin, height: Mass.tippMin)
                    .background(stumm ? Farbe.akzent.wert : Farbe.fuellung.wert, in: Circle())
                    .contentShape(Circle())
            }
            .accessibilityLabel(SchnittText.stumm)
            .accessibilityAddTraits(stumm ? .isSelected : [])
            .accessibilityIdentifier(Bedienkennung.schneiden("stumm"))
            .platz(platz)
        }
        if let platz = lage.regler {
            SchnittRegler(
                wert: wert, spanne: 0...100, schritt: 1, vorleseSchritt: 10, name: SchnittText.lautstaerke,
                vorlesen: leise ? SchnittText.stumm : SchnittText.prozent(wert), kennung: Bedienkennung.schneiden("regler"),
                zieht: { arbeit.lautstaerkeZug = $0 },
                // Wer am Regler zieht, will etwas hören: Stumm ist danach aus.
                fertig: { arbeit.ton(lautstaerke: $0, stumm: false) })
                .opacity(leise ? SchnittFlaeche.blass : 1)
                .platz(platz)
        }
    }
}

// MARK: - Übergang

private struct SchnittUebergangFeld: View {
    let arbeit: SchnittArbeit
    let ansicht: SchnittAnsicht
    let naht: Kennung
    let lage: SchnittUntenLage

    var body: some View {
        let art = ansicht.naehte.first { $0.teilId == naht }?.art ?? .schnitt
        if let platz = lage.titel {
            Text(SchnittText.uebergang)
                .font(Schrift.dreh(22 * lage.faktor, .bold))
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .platz(platz, ausrichtung: .leading)
        }
        ForEach(Array(zip(UebergangArt.angeboten, lage.kacheln)), id: \.0) { paar in
            kachel(paar.0, gewaehlt: paar.0 == art)
                .platz(paar.1)
        }
        if let platz = lage.dauer {
            HStack {
                Text(SchnittText.dauer)
                    .font(Schrift.dreh(17 * lage.faktor))
                Spacer(minLength: Abstand.mittel)
                Text(SchnittTexte.sekunden(dauerMs))
                    .font(Schrift.dreh(17 * lage.faktor, .semibold))
                    .monospacedDigit()
            }
            .lineLimit(1)
            .foregroundStyle(Farbe.text.wert)
            .accessibilityHidden(true)
            .platz(platz)
        }
        if let platz = lage.regler {
            SchnittRegler(
                wert: dauerMs, spanne: ansicht.uebergangSpanneMs(teil: naht), schritt: SchnittAnsicht.uebergangSchrittMs,
                vorleseSchritt: SchnittAnsicht.uebergangSchrittMs, name: SchnittText.dauer, vorlesen: SchnittTexte.sekunden(dauerMs),
                kennung: Bedienkennung.schneiden("dauer"),
                zieht: { arbeit.dauerZug = $0 },
                fertig: { arbeit.uebergang(naht: naht, art: art, dauerMs: $0) })
                .platz(platz)
        }
    }

    private var dauerMs: Int { arbeit.dauerZug ?? ansicht.uebergangDauerMs(teil: naht) }

    private func kachel(_ art: UebergangArt, gewaehlt: Bool) -> some View {
        Taste(haptik: .auswahl, aktion: { arbeit.uebergang(naht: naht, art: art, dauerMs: nil) }) {
            VStack(spacing: 0) {
                SchnittUebergangBild(art: art, mass: lage.kachelBild / 84)
                    .frame(maxWidth: .infinity)
                    .frame(height: CGFloat(lage.kachelBild) - (gewaehlt ? 12 : 0))
                    .background(Farbe.fuellung.wert, in: Rundung.rund(gewaehlt ? 14 : 20))
                    .padding(gewaehlt ? 6 : 0)
                    .overlay {
                        if gewaehlt { Rundung.rund(20).strokeBorder(Farbe.akzent.wert, lineWidth: 3) }
                    }
                Spacer(minLength: 0)
                Text(art == .schnitt ? SchnittText.schnitt : art.wort)
                    .font(Schrift.dreh(15 * lage.faktor, gewaehlt ? .semibold : .regular))
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(art.wort)
        .accessibilityAddTraits(gewaehlt ? .isSelected : [])
        .accessibilityIdentifier(Bedienkennung.schneiden("uebergang_" + art.rawValue))
    }
}

/// Zwei Bilder nebeneinander und was dazwischen passiert.
private struct SchnittUebergangBild: View {
    let art: UebergangArt
    /// 1 = so groß wie im Soll.
    let mass: Double

    var body: some View {
        let vorher = Farbe.nebentext.wert.opacity(0.7)
        let nachher = Farbe.akzent.wert.opacity(0.8)
        Group {
            switch art {
            case .schnitt:
                HStack(spacing: Abstand.winzig) {
                    Rundung.rund(5).fill(vorher)
                    Rundung.rund(5).fill(nachher)
                }
            case .blende:
                Rundung.rund(5)
                    .fill(LinearGradient(colors: [vorher, nachher], startPoint: .leading, endPoint: .trailing))
            case .schwarz:
                Rundung.rund(5)
                    .fill(LinearGradient(colors: [vorher, Farbe.hintergrund.wert, nachher], startPoint: .leading, endPoint: .trailing))
            }
        }
        .frame(width: CGFloat(70 * mass), height: CGFloat(48 * mass))
        .accessibilityHidden(true)
    }
}
