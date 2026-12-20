import SwiftUI
import DrehKern

/// Der Rhythmus als Karte auf dem Dashboard (Auftrag D5, Punkt 7; seit D10 nicht mehr im Tab Dreh). Oben rechts ein Schalter:
/// „Heute“ zeigt, wie viel von jedem Ziel schon erreicht ist („2 von 3“), „Kalender“ zeigt die Videos in Woche, Monat oder Jahr.
/// In „Heute“ schaltet ein zweiter Schalter zwischen Woche und Monat (D10): Die Ziele rechnet der Kern auf den Zeitraum um
/// (`RhythmusZeitraum.zeilen`); ohne Wahl gilt sein Vorschlag, der klein neben dem Schalter steht. Gibt es noch kein Ziel,
/// zeigt die Karte gleich den Kalender. Die Karte rechnet nichts: Zeilen, Zeiträume, Felder, Texte kommen aus dem Kern.
struct RhythmusKarte: View {
    @Environment(AppZustand.self) private var zustand
    /// Die Plattform des Filters; sie gilt für die Zahlen von heute.
    let plattform: Plattform?
    let oeffne: (Ziel) -> Void
    /// Der Tag, um den der Kalender gerade blättert; nil = heute.
    @State private var bezug: Kalendertag?
    /// Der gewählte Tag im Kalender; nil = heute (oder der erste Tag des Zeitraums).
    @State private var tag: Kalendertag?

    init(plattform: Plattform? = nil, oeffne: @escaping (Ziel) -> Void) {
        self.plattform = plattform
        self.oeffne = oeffne
    }

    var body: some View {
        let zeilen = zustand.taktZeilen(plattform: plattform)
        let kalender = zustand.rhythmusKalender || zeilen.isEmpty
        return Karte("Rhythmus", rechts: AnyView(ansichtWahl(kalender: kalender)), titelGross: true) {
            if kalender {
                kalenderInhalt
            } else {
                heuteInhalt(zeilen)
            }
        }
    }

    // MARK: - Schalter Heute · Kalender

    private func ansichtWahl(kalender: Bool) -> some View {
        Schalter(
            plaetze: [
                SchalterPlatz("Heute", wert: false, symbol: "chart.bar.fill", kennung: Bedienkennung.rhythmus("ansicht_heute")),
                SchalterPlatz("Kalender", wert: true, symbol: "calendar", kennung: Bedienkennung.rhythmus("ansicht_kalender")),
            ],
            gewaehlt: Binding(get: { kalender }, set: { zustand.waehle(rhythmusKalender: $0) })
        )
        .frame(width: Mass.ansichtWahlBreite)
    }

    // MARK: - Heute

    /// Woche oder Monat (D10): Schalter, daneben klein der Vorschlag; darunter die Zeilen im Zeitraum und was noch fehlt.
    @ViewBuilder
    private func heuteInhalt(_ zeilen: [TaktZeile]) -> some View {
        let vorschlag = RhythmusZeitraum.vorschlag(zeilen: zeilen)
        let zeitraum = zustand.rhythmusTaktWahl ?? vorschlag
        let imZeitraum = zustand.rhythmusTaktZeilen(plattform: plattform, zeitraum: zeitraum)
        // Ein Teil der Karte (ohne Trennlinien): Schalter, Zeilen und Rest gehören zusammen.
        VStack(alignment: .leading, spacing: 0) {
            zeitraumWahl(zeitraum: zeitraum, vorschlag: vorschlag)
            RhythmusAbschnitt(titel: RhythmusZeitraum.titel(zeitraum, heute: zustand.heute), zeilen: imZeitraum)
            if let rest = RhythmusZeitraum.rest(zeilen: imZeitraum, zeitraum: zeitraum, heute: zustand.heute) {
                Nebentext(rest)
                    .padding(.horizontal, Abstand.rand)
                    .padding(.bottom, Abstand.normal)
            }
        }
    }

    /// Der Schalter Woche · Monat, daneben klein der Vorschlag des Kerns.
    private func zeitraumWahl(zeitraum: Zeitraum, vorschlag: Zeitraum) -> some View {
        HStack(spacing: Abstand.normal) {
            Schalter(
                plaetze: Zeitraum.allCases.map { art in
                    SchalterPlatz(
                        RhythmusZeitraum.wort(art), wert: art, kennung: Bedienkennung.rhythmusZeitraum(art.rawValue))
                },
                gewaehlt: Binding(get: { zeitraum }, set: { zustand.waehle(rhythmusTakt: $0) })
            )
            .frame(width: Mass.rhythmusTaktWahlBreite)
            Text("Vorschlag: " + RhythmusZeitraum.wort(vorschlag))
                .font(Schrift.beschriftung.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Abstand.rand)
        .padding(.top, Abstand.mittel)
    }

    // MARK: - Kalender

    private var ansichtBinding: Binding<KalenderAnsicht> {
        Binding(
            get: { zustand.rhythmusZeitraum },
            set: { neu in
                tag = nil
                zustand.waehle(rhythmusZeitraum: neu)
            })
    }

    /// Der Tag, der im Zeitraum gewählt ist: der gewählte, sonst heute, sonst der erste Tag des Zeitraums.
    private func auswahl(in grenzen: (von: Kalendertag, bis: Kalendertag)) -> Kalendertag {
        if let tag, tag >= grenzen.von, tag <= grenzen.bis { return tag }
        if zustand.heute >= grenzen.von, zustand.heute <= grenzen.bis { return zustand.heute }
        return grenzen.von
    }

    @ViewBuilder
    private var kalenderInhalt: some View {
        let ansicht = zustand.rhythmusZeitraum
        let anker = bezug ?? zustand.heute
        let grenzen = RhythmusAnsicht.zeitraum(ansicht: ansicht, bezug: anker)
        let gewaehlt = auswahl(in: grenzen)
        let heuteDrin = zustand.heute >= grenzen.von && zustand.heute <= grenzen.bis
        let kopf = RhythmusAnsicht.kopfZeilen(ansicht: ansicht, bezug: anker)
        KartenBlock {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                Schalter(
                    plaetze: [KalenderAnsicht.woche, .monat, .jahr].map { art in
                        SchalterPlatz(
                            RhythmusAnsicht.titel(art), wert: art, kennung: Bedienkennung.rhythmus("zeitraum_" + art.rawValue))
                    },
                    gewaehlt: ansichtBinding)
                ZeitraumKopf(
                    titel: kopf.gross, untertitel: kopf.klein, istHeute: heuteDrin,
                    kennungen: Bedienkennung.rhythmus,
                    zurueck: { blaettere(ansicht: ansicht, von: anker, richtung: -1) },
                    weiter: { blaettere(ansicht: ansicht, von: anker, richtung: 1) },
                    heute: {
                        Bewegung.mit(.wechsel) {
                            bezug = nil
                            tag = nil
                        }
                    })
                zeitraumAnsicht(ansicht, anker: anker, gewaehlt: gewaehlt)
            }
        }
        if ansicht == .jahr {
            ForEach(RhythmusAnsicht.monatsZeilen(bezug: anker, liste: zustand.drehEintraege), id: \.monat) { zeile in
                monatsZeile(zeile, jahr: anker.jahr)
            }
        } else {
            ForEach(DrehUebersicht.eintraege(am: gewaehlt, in: zustand.drehEintraege), id: \.video.id) { eintrag in
                DrehVideoZeile(eintrag: eintrag) { oeffne(.video(eintrag.video.id)) }
            }
        }
    }

    @ViewBuilder
    private func zeitraumAnsicht(_ ansicht: KalenderAnsicht, anker: Kalendertag, gewaehlt: Kalendertag) -> some View {
        switch ansicht {
        case .woche:
            WochenStreifen(
                woche: DrehUebersicht.woche(mit: anker, eintraege: zustand.drehEintraege, heute: zustand.heute),
                gewaehlt: gewaehlt, waehle: springe)
        case .monat:
            MonatsKalender(
                monat: DrehUebersicht.monat(mit: anker, eintraege: zustand.drehEintraege, heute: zustand.heute),
                gewaehlt: gewaehlt, waehle: { tag = $0 })
        case .jahr:
            EmptyView()
        }
    }

    private func blaettere(ansicht: KalenderAnsicht, von anker: Kalendertag, richtung: Int) {
        Bewegung.mit(.wechsel) {
            bezug = RhythmusAnsicht.geblaettert(anker, ansicht: ansicht, richtung: richtung)
            tag = nil
        }
    }

    /// Ein Tipp auf einen Tag der Woche (auch der Sprung zum Soll-Tag eines Videos im Verzug) wählt ihn und zeigt seine Woche.
    private func springe(_ ziel: Kalendertag) {
        tag = ziel
        bezug = ziel
    }

    /// Ein Monat in der Jahres-Liste; Antippen öffnet ihn im Kalender.
    private func monatsZeile(_ zeile: RhythmusAnsicht.MonatsZeile, jahr: Int) -> some View {
        Taste(haptik: .leicht, stil: .zeile, aktion: {
            Bewegung.mit(.wechsel) {
                bezug = Kalendertag(jahr: jahr, monat: zeile.monat, tag: 1)
                tag = nil
                zustand.waehle(rhythmusZeitraum: .monat)
            }
        }) {
            Zeile(
                zeile.name,
                unten: { Nebentext(zeile.text) },
                hinten: { ZeilenPfeil() })
        }
        .accessibilityIdentifier(Bedienkennung.rhythmus("monat_" + String(zeile.monat)))
    }
}

/// Ein Abschnitt der Ansicht „Heute“: kleine Überschrift („Diese Woche · KW 50“), darunter eine Reihe je Ziel.
struct RhythmusAbschnitt: View {
    @Environment(AppZustand.self) private var zustand
    let titel: String
    let zeilen: [TaktZeile]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(titel)
                .font(Schrift.beschriftung.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .padding(.horizontal, Abstand.rand)
                .padding(.top, Abstand.normal)
            ForEach(zeilen, id: \.self) { zeile in
                TaktReihe(zeile: zeile, farbe: zustand.formatFarbe(zeile.formatId), mitKugeln: true)
            }
        }
    }
}

extension Mass {
    /// Breite des Schalters Woche · Monat im Rhythmus „Heute“ (D10).
    static let rhythmusTaktWahlBreite: CGFloat = 168
}
