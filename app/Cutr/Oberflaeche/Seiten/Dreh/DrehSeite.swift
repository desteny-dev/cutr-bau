import SwiftUI
import DrehKern

/// Anfangs-Zustand der Seite Dreh, für die Bilder: Aufklapp-Liste offen.
struct DrehAnfang: Equatable, Sendable {
    var weitereOffen: Bool

    init(weitereOffen: Bool = false) {
        self.weitereOffen = weitereOffen
    }
}

/// Dreh (Version 8): das Arbeits-Dashboard. Von oben nach unten: die Reihe der Format-Ringe (Farbe, Takt „2/3“, Name, Bildformat, „zuletzt dran“) ·
/// der Kalender (Woche mit „KW 50“ groß und der Spanne klein, Punkte je Tag, Legende der fünf Stände und des Verzugs; oder Monat; darunter die
/// Videos des gewählten Tags) · „Als Nächstes“
/// mit dem Satz, warum, und dem Hauptknopf · „Neues Video“ (Blatt von unten: erst das Format, dann direkt drehen oder erst planen) ·
/// die Knöpfe „Probe“ und „Geräte“ (gleich breit) · der Rhythmus. Die Seite rechnet nichts: Zahl je Format, Zeichen, Punkte je Tag,
/// Verzug, verschobene Videos, Reihenfolge, Grund und alle Texte kommen aus dem Kern (`DrehUebersicht`, `AlsNaechstes`).
struct DrehSeite: View {
    @Environment(AppZustand.self) private var zustand
    @Environment(\.dynamicTypeSize) private var schriftGroesse
    @State private var weitereOffen: Bool
    @State private var neuesOffen = false
    private let oeffne: (Ziel) -> Void

    /// Kennung der Karte „Als Nächstes“: dorthin rollt die Seite, wenn die Aufklapp-Liste aufgeht.
    private static let alsNaechstesKarte = "als_naechstes_karte"

    /// - Parameters:
    ///   - oeffne: geht tiefer (Seite von rechts).
    init(anfang: DrehAnfang = DrehAnfang(), oeffne: @escaping (Ziel) -> Void) {
        _weitereOffen = State(initialValue: anfang.weitereOffen)
        self.oeffne = oeffne
    }

    var body: some View {
        ScrollViewReader { leser in
            ScrollView {
                VStack(alignment: .leading, spacing: Abstand.rand) {
                    if zustand.gewaehlterKanal == nil {
                        Eingang("Kanal anlegen", kennung: Bedienkennung.kanalNeu) {
                            zustand.zeigeAnlegen(.kanal)
                        }
                    } else {
                        formate
                        kalender
                        alsNaechstes
                        neuesVideo
                        werkzeug
                        RhythmusKarte(oeffne: oeffne)
                    }
                }
                .padding(.horizontal, Abstand.seite)
                .padding(.top, Abstand.mittel)
                .padding(.bottom, Mass.platzUnten)
            }
            .onChange(of: weitereOffen) { _, offen in
                // Geht die Liste unter dem Rand auf, rollt die Seite so weit, dass die neuen Zeilen zu sehen sind.
                // Bei sehr großer Schrift ist die Karte höher als der Bildschirm: dann nicht.
                guard offen, !schriftGroesse.isAccessibilitySize else { return }
                Bewegung.mit(.aufklappen) {
                    leser.scrollTo(DrehSeite.alsNaechstesKarte, anchor: nil)
                }
            }
        }
        .blatt(istOffen: $neuesOffen, titel: "Neues Video") {
            NeuesVideoWahl()
        }
    }

    // MARK: - Formate

    @ViewBuilder
    private var formate: some View {
        let kacheln = zustand.formatAktivitaeten
        if kacheln.isEmpty {
            Eingang("Neues Format", kennung: Bedienkennung.neuesFormat) {
                zustand.zeigeAnlegen(.format)
            }
        } else {
            FormatUebersicht(aktivitaeten: kacheln) { aktiv in
                oeffne(.format(aktiv.formatId))
            }
        }
    }

    // MARK: - Kalender

    private var ansichtBinding: Binding<KalenderAnsicht> {
        Binding(
            get: { zustand.drehAnsicht == .monat ? .monat : .woche },
            set: { zustand.waehle(drehAnsicht: $0) })
    }

    private var ansichtWahl: some View {
        Schalter(
            plaetze: [
                SchalterPlatz(
                    RhythmusAnsicht.titel(.woche), wert: KalenderAnsicht.woche, kennung: Bedienkennung.drehTab("ansicht_woche")),
                SchalterPlatz(
                    RhythmusAnsicht.titel(.monat), wert: KalenderAnsicht.monat, kennung: Bedienkennung.drehTab("ansicht_monat")),
            ],
            gewaehlt: ansichtBinding
        )
        .frame(width: Mass.zeitraumWahlBreite)
    }

    private func blaettere(_ richtung: Int) {
        let neu = RhythmusAnsicht.geblaettert(zustand.drehBezug, ansicht: ansichtBinding.wrappedValue, richtung: richtung)
        Bewegung.mit(.wechsel) { zustand.waehle(drehTag: neu) }
    }

    private var kalender: some View {
        let ansicht = ansichtBinding.wrappedValue
        let grenzen = RhythmusAnsicht.zeitraum(ansicht: ansicht, bezug: zustand.drehBezug)
        let heuteDrin = zustand.heute >= grenzen.von && zustand.heute <= grenzen.bis
        let kopf = RhythmusAnsicht.kopfZeilen(ansicht: ansicht, bezug: zustand.drehBezug)
        return Karte("Kalender", rechts: AnyView(ansichtWahl)) {
            KartenBlock {
                VStack(alignment: .leading, spacing: Abstand.normal) {
                    ZeitraumKopf(
                        titel: kopf.gross, untertitel: kopf.klein, istHeute: heuteDrin,
                        kennungen: Bedienkennung.drehTab,
                        zurueck: { blaettere(-1) }, weiter: { blaettere(1) },
                        heute: { Bewegung.mit(.wechsel) { zustand.waehle(drehTag: nil) } })
                    if ansicht == .monat {
                        MonatsKalender(
                            monat: zustand.drehMonat, gewaehlt: zustand.drehBezug,
                            waehle: { zustand.waehle(drehTag: $0) })
                    } else {
                        WochenStreifen(
                            woche: zustand.drehWoche, gewaehlt: zustand.drehBezug,
                            waehle: { zustand.waehle(drehTag: $0) }, mitLegende: true)
                    }
                }
            }
            tagesVideos
        }
    }

    /// Die Videos des gewählten Tags; an einem leeren Tag ein Eingang (heute und später) oder ein Wort (früher).
    @ViewBuilder
    private var tagesVideos: some View {
        let liste = zustand.drehTagesEintraege
        if liste.isEmpty {
            KartenBlock {
                if zustand.drehBezug >= zustand.heute {
                    Eingang("Video für diesen Tag", kennung: Bedienkennung.drehTab("tag_neu")) {
                        neuesOffen = true
                    }
                } else {
                    Nebentext(KalenderText.nichts)
                }
            }
        } else {
            ForEach(liste, id: \.video.id) { eintrag in
                DrehVideoZeile(eintrag: eintrag) { oeffne(.video(eintrag.video.id)) }
            }
        }
    }

    // MARK: - Als Nächstes

    @ViewBuilder
    private var alsNaechstes: some View {
        let offene = zustand.naechstesMitGrund
        if let erstes = offene.first {
            let weitere = Array(offene.dropFirst())
            Karte("Als Nächstes") {
                VStack(alignment: .leading, spacing: 0) {
                    VideoZeile(naechstes: erstes, zustand: zustand) {
                        oeffne(.video(erstes.video.id))
                    }
                    Text(erstes.grund)
                        .font(Schrift.nebentext.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, Abstand.rand)
                        .accessibilityIdentifier(Bedienkennung.drehTab("grund"))
                    Knopf(erstes.schritt.titel) {
                        oeffne(.video(erstes.video.id))
                    }
                    .accessibilityIdentifier(Bedienkennung.hauptknopfNaechstes)
                    .padding(.horizontal, Abstand.rand)
                    .padding(.top, Abstand.normal)
                    .padding(.bottom, Abstand.rand)
                }
                if !weitere.isEmpty {
                    Aufklapper(AlsNaechstes.weitereText(weitere.count), offen: $weitereOffen, kennung: Bedienkennung.weitere) {
                        ForEach(weitere, id: \.video.id) { eintrag in
                            VideoZeile(naechstes: eintrag, zustand: zustand) {
                                oeffne(.video(eintrag.video.id))
                            }
                        }
                    }
                }
            }
            // Die Kennung reicht `platzUnten` unter die Karte: Rollt die Seite zur Karte, bleibt darunter
            // dieselbe Luft wie am Ende der Seite. Der Platz im Aufbau ändert sich nicht (Rand hin und zurück).
            .padding(.bottom, Mass.platzUnten)
            .id(DrehSeite.alsNaechstesKarte)
            .padding(.bottom, -Mass.platzUnten)
        }
    }

    // MARK: - Neues Video

    /// Der Eingang „Neues Video“ öffnet das Blatt von unten (Format wählen, dann direkt drehen oder erst planen).
    private var neuesVideo: some View {
        Eingang("Neues Video", kennung: Bedienkennung.drehTab("neu")) {
            neuesOffen = true
        }
    }

    // MARK: - Probe und Geräte

    /// Zwei gleich breite Knöpfe, über die ganze Breite verteilt.
    private var werkzeug: some View {
        HStack(spacing: Abstand.normal) {
            Knopf("Probe", symbol: "slider.horizontal.3", art: .neben, kompakt: true) {
                oeffne(.probe)
            }
            .accessibilityIdentifier(Bedienkennung.drehTab("probe"))
            Knopf("Geräte", symbol: "iphone", art: .neben, kompakt: true) {
                oeffne(.geraete)
            }
            .accessibilityIdentifier(Bedienkennung.drehTab("geraete"))
        }
    }
}

extension Mass {
    /// Breite des Schalters „Woche · Monat“ oben rechts in der Karte Kalender.
    static let zeitraumWahlBreite: CGFloat = 156
}
