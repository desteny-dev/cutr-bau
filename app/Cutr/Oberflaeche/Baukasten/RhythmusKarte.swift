import SwiftUI
import DrehKern

/// Der Rhythmus als Karte auf dem Dashboard (Auftrag D5, Punkt 7; seit D10 nicht mehr im Tab Dreh). Oben rechts ein Schalter:
/// „Heute“ zeigt, wie viel von jedem Ziel schon erreicht ist („2 von 3“), „Kalender“ zeigt die Videos in Woche, Monat oder Jahr.
/// In „Heute“ schaltet ein zweiter Schalter zwischen Woche und Monat (D10): Die Ziele rechnet der Kern auf den Zeitraum um
/// (`RhythmusZeitraum.zeilen`); ohne Wahl gilt sein Vorschlag. D12: Der Schalter Woche · Monat steht oben in derselben Zeile
/// wie Heute · Kalender (passt es nicht, eine Zeile darunter); kein „Vorschlag“ und keine Überschrift „Diese Woche“ mehr; die
/// Kugeln aller Reihen beginnen links in derselben Spalte. Gibt es noch kein Ziel, zeigt die Karte gleich den Kalender. Die Karte rechnet nichts: Zeilen, Zeiträume, Felder, Texte kommen aus dem Kern.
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
        return Group {
            if kalender {
                Karte(Self.titel, rechts: AnyView(ansichtWahl(kalender: true)), titelGross: true) {
                    kalenderInhalt
                }
            } else {
                Karte {
                    heuteInhalt(zeilen)
                }
            }
        }
    }

    private static let titel = "Rhythmus"

    /// D12: Kopf der Ansicht „Heute“: „Rhythmus“, rechts Woche · Monat und Heute · Kalender in einer Zeile; passt das nicht
    /// (kleines iPhone, große Schrift), steht Woche · Monat in der Zeile darunter.
    private func heuteKopf(zeitraum: Zeitraum) -> some View {
        ViewThatFits(in: .horizontal) {
            KartenKopf(
                titel: Self.titel, verweis: nil, aktion: nil, plus: nil, rund: nil,
                rechts: AnyView(HStack(spacing: Abstand.mittel) {
                    zeitraumWahl(zeitraum: zeitraum)
                    ansichtWahl(kalender: false)
                }),
                gross: true)
            VStack(alignment: .leading, spacing: 0) {
                KartenKopf(
                    titel: Self.titel, verweis: nil, aktion: nil, plus: nil, rund: nil,
                    rechts: AnyView(ansichtWahl(kalender: false)), gross: true)
                zeitraumWahl(zeitraum: zeitraum)
                    .padding(.horizontal, Abstand.rand)
                    .padding(.top, Abstand.mittel)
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
            gewaehlt: Binding(get: { kalender }, set: { neu in Bewegung.mit(.wechsel) { zustand.waehle(rhythmusKalender: neu) } })
        )
        .frame(width: Mass.ansichtWahlBreite)
    }

    // MARK: - Heute

    /// Woche oder Monat (D10): oben der Kopf mit den Schaltern (D12), darunter die Zeilen im Zeitraum und was noch fehlt.
    @ViewBuilder
    private func heuteInhalt(_ zeilen: [TaktZeile]) -> some View {
        let zeitraum = zustand.rhythmusTaktWahl ?? RhythmusZeitraum.vorschlag(zeilen: zeilen)
        let imZeitraum = zustand.rhythmusTaktZeilen(plattform: plattform, zeitraum: zeitraum)
        // Ein Teil der Karte (ohne Trennlinien): Kopf, Zeilen und Rest gehören zusammen.
        VStack(alignment: .leading, spacing: 0) {
            heuteKopf(zeitraum: zeitraum)
            RhythmusAbschnitt(zeilen: imZeitraum, plattform: plattform, oeffne: oeffne)
            if let rest = RhythmusZeitraum.rest(zeilen: imZeitraum, zeitraum: zeitraum, heute: zustand.heute) {
                Nebentext(rest)
                    .padding(.horizontal, Abstand.rand)
                    .padding(.bottom, Abstand.normal)
            }
        }
    }

    /// Der Schalter Woche · Monat.
    private func zeitraumWahl(zeitraum: Zeitraum) -> some View {
        Schalter(
            plaetze: Zeitraum.allCases.map { art in
                SchalterPlatz(
                    RhythmusZeitraum.wort(art), wert: art, kennung: Bedienkennung.rhythmusZeitraum(art.rawValue))
            },
            gewaehlt: Binding(get: { zeitraum }, set: { neu in Bewegung.mit(.wechsel) { zustand.waehle(rhythmusTakt: neu) } })
        )
        .frame(width: Mass.rhythmusTaktWahlBreite)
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
                gewaehlt: gewaehlt, waehle: { neu in Bewegung.mit(.wechsel) { tag = neu } })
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
        Bewegung.mit(.wechsel) {
            tag = ziel
            bezug = ziel
        }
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

/// Die Reihen der Ansicht „Heute“: eine Reihe je Ziel. D12: ohne Überschrift; die Kugeln aller Reihen stehen in einer Spalte
/// so breit wie die längste Reihe (`RhythmusZeitraum.kugelSpalten`) und beginnen links.
/// Antippen klappt die Videos hinter der Reihe auf (`TaktZeile.videos`), jedes öffnet seine Seite; darunter legt „Neues Video“
/// eines mit diesem Format an.
struct RhythmusAbschnitt: View {
    @Environment(AppZustand.self) private var zustand
    let zeilen: [TaktZeile]
    var plattform: Plattform? = nil
    let oeffne: (Ziel) -> Void
    /// Die aufgeklappte Reihe (`schluessel`); höchstens eine.
    @State private var offen: String?

    private func schluessel(_ zeile: TaktZeile) -> String {
        zeile.formatId?.text ?? "einzeln"
    }

    var body: some View {
        let spalten = RhythmusZeitraum.kugelSpalten(zeilen: zeilen)
        VStack(alignment: .leading, spacing: 0) {
            // Auftrag AS: fest nach dem Format (wie `offen`), nicht nach dem ganzen Wert: Ändert sich eine Zahl der Reihe, während
            // sie auf- oder zuklappt, bleibt sie dieselbe Reihe.
            // Jede Reihe ist genau ein Element (Kopf und aufgeklappte Videos in einem VStack), nicht eine wechselnde Zahl von
            // Geschwistern mit einer inneren Liste darin.
            ForEach(zeilen, id: \.formatId) { zeile in
                let istOffen = offen == schluessel(zeile)
                VStack(alignment: .leading, spacing: 0) {
                    Taste(haptik: .leicht, stil: .zeile, aktion: {
                        Bewegung.mit(.wechsel) { offen = istOffen ? nil : schluessel(zeile) }
                    }) {
                        HStack(spacing: 0) {
                            TaktReihe(zeile: zeile, farbe: zustand.formatFarbe(zeile.formatId), mitKugeln: true, kugelSpalten: spalten)
                            Image(systemName: "chevron.down")
                                .font(Schrift.beschriftung.font)
                                .foregroundStyle(Farbe.nebentext.wert)
                                .rotationEffect(.degrees(istOffen ? 180 : 0))
                                .padding(.trailing, Abstand.rand)
                                .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier(Bedienkennung.rhythmus("reihe_" + schluessel(zeile)))
                    if istOffen {
                        VStack(alignment: .leading, spacing: 0) { videos(zeile) }
                            .transition(.modifier(active: RhythmusZugeklappt(zu: true), identity: RhythmusZugeklappt(zu: false)))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func videos(_ zeile: TaktZeile) -> some View {
        ForEach(zeile.videos(in: zustand.drehEintraege, plattform: plattform), id: \.video.id) { eintrag in
            DrehVideoZeile(eintrag: eintrag) { oeffne(.video(eintrag.video.id)) }
        }
        Taste(haptik: .leicht, stil: .zeile, aktion: { zustand.zeigeAnlegen(.video(formatId: zeile.formatId)) }) {
            Zeile("Neues Video", vorne: {
                Image(systemName: "plus")
                    .font(Schrift.symbol.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .frame(width: Mass.tippMin)
                    .accessibilityHidden(true)
            })
        }
        .accessibilityIdentifier(Bedienkennung.rhythmus("neu_" + schluessel(zeile)))
    }
}

/// Zugeklappt heißt: nicht vorhanden. Beim Zuklappen blenden die Videos noch kurz aus; für VoiceOver und für Tipps sind sie dabei
/// schon weg.
private struct RhythmusZugeklappt: ViewModifier {
    let zu: Bool

    func body(content: Content) -> some View {
        content
            .opacity(zu ? 0 : 1)
            .allowsHitTesting(!zu)
            .accessibilityHidden(zu)
    }
}

extension Mass {
    /// Breite des Schalters Woche · Monat im Rhythmus „Heute“ (D10; D12 schmaler, damit er neben Heute · Kalender passt).
    static let rhythmusTaktWahlBreite: CGFloat = 152
}
