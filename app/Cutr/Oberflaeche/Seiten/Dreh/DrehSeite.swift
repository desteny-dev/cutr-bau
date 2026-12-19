import SwiftUI
import DrehKern

/// Anfangs-Zustand der Seite Dreh, für die Bilder: das ⓘ-Pop-up mit den Zeichen offen.
struct DrehAnfang: Equatable, Sendable {
    var infoOffen: Bool

    init(infoOffen: Bool = false) {
        self.infoOffen = infoOffen
    }
}

/// Dreh (Version 9): das Arbeits-Dashboard. Von oben nach unten:
/// · „Neues Video“ als gut sichtbarer Knopf (Blatt von unten: erst das Format oder „Einzeln“, dann direkt drehen oder erst planen);
/// · die Woche: oben ‹ KW 51 › mit der Spanne und das ⓘ (was die Zeichen bedeuten), darunter die wischbare Reihe der Format-Ringe
///   genau dieser Woche (Auftrag D9: Die Woche wählt man bei den Ringen);
/// · der Kalender, nur der Kalender: Woche als Streifen oder Monat (Schalter oben rechts, er ändert nur, was der Kalender zeigt);
///   wechselt die Woche, bleibt der Kopf stehen und der Inhalt blendet über; seitlich wischen blättert eine Woche;
/// · die Liste des geöffneten Tags: alle Videos des Tags mit ihrem Zeichen, dem Wort des Stands oder dem Satz zum Verzug;
/// · die Knöpfe „Probe“ und „Geräte“ (gleich breit) · der Rhythmus.
/// „Als Nächstes“ ist weg (D9): Welches Video spät dran ist, zeigen der rote Punkt im Kalender und die Liste des Tags; den nächsten
/// Schritt trägt die Seite des Videos. Die Seite rechnet nichts: Zahlen, Zeichen, Punkte je Tag, Verzug und alle Texte kommen aus
/// dem Kern (`DrehUebersicht`, `RhythmusAnsicht`).
struct DrehSeite: View {
    @Environment(AppZustand.self) private var zustand
    @State private var infoOffen: Bool
    @State private var neuesOffen = false
    private let oeffne: (Ziel) -> Void

    /// - Parameters:
    ///   - anfang: Anfangs-Zustand (für die Bilder).
    ///   - oeffne: geht tiefer (Seite von rechts).
    init(anfang: DrehAnfang = DrehAnfang(), oeffne: @escaping (Ziel) -> Void) {
        _infoOffen = State(initialValue: anfang.infoOffen)
        self.oeffne = oeffne
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.rand) {
                if zustand.gewaehlterKanal == nil {
                    Eingang("Kanal anlegen", kennung: Bedienkennung.kanalNeu) {
                        zustand.zeigeAnlegen(.kanal)
                    }
                } else {
                    neuesVideo
                    woche
                    kalender
                    tagesListe
                    werkzeug
                    RhythmusKarte(oeffne: oeffne)
                }
            }
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .infoFenster(offen: $infoOffen, titel: "Zeichen") {
            StandLegende()
        }
        .blatt(istOffen: $neuesOffen, titel: "Neues Video") {
            NeuesVideoWahl()
        }
    }

    // MARK: - Neues Video

    /// Der Knopf „Neues Video“ öffnet das Blatt von unten (Format oder „Einzeln“ wählen, dann direkt drehen oder erst planen).
    private var neuesVideo: some View {
        Knopf("Neues Video", symbol: "plus") {
            neuesOffen = true
        }
        .accessibilityIdentifier(Bedienkennung.drehTab("neu"))
    }

    // MARK: - Woche mit den Ringen

    /// Der Kopf der Woche: ‹ KW 51 › (klein die Spanne), „Heute“, wenn man woanders ist, und das ⓘ. Er blättert immer
    /// wochenweise, auch wenn der Kalender den Monat zeigt: Die Ringe gehören zu genau dieser Woche.
    private var wochenKopf: some View {
        let grenzen = RhythmusAnsicht.zeitraum(ansicht: .woche, bezug: zustand.drehBezug)
        let heuteDrin = zustand.heute >= grenzen.von && zustand.heute <= grenzen.bis
        let kopf = RhythmusAnsicht.kopfZeilen(ansicht: .woche, bezug: zustand.drehBezug)
        return HStack(spacing: 0) {
            ZeitraumKopf(
                titel: kopf.gross, untertitel: kopf.klein, istHeute: heuteDrin,
                kennungen: Bedienkennung.drehTab,
                zurueck: { blaettere(-1) }, weiter: { blaettere(1) },
                heute: { Bewegung.mit(.wechsel) { zustand.waehle(drehTag: nil) } })
            InfoKnopf(offen: $infoOffen, kennung: Bedienkennung.info("dreh"))
        }
    }

    @ViewBuilder
    private var woche: some View {
        let kacheln = zustand.formatAktivitaeten
        if kacheln.isEmpty {
            Karte {
                wochenKopf
                    .padding(Abstand.normal)
            }
            Eingang("Neues Format", kennung: Bedienkennung.neuesFormat) {
                zustand.zeigeAnlegen(.format)
            }
        } else {
            FormatUebersicht(aktivitaeten: kacheln) {
                wochenKopf
            } oeffne: { aktiv in
                oeffne(.format(aktiv.formatId))
            }
        }
    }

    /// Eine Woche vor oder zurück (auch in der Monats-Ansicht: die Woche wählt man oben).
    private func blaettere(_ richtung: Int) {
        let neu = RhythmusAnsicht.geblaettert(zustand.drehBezug, ansicht: .woche, richtung: richtung)
        Bewegung.mit(.wechsel) { zustand.waehle(drehTag: neu) }
    }

    // MARK: - Kalender

    private var ansichtBinding: Binding<KalenderAnsicht> {
        Binding(
            get: { zustand.drehAnsicht == .monat ? .monat : .woche },
            set: { neu in Bewegung.mit(.wechsel) { zustand.waehle(drehAnsicht: neu) } })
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

    /// Nur der Kalender. Wechselt der gezeigte Zeitraum (andere Woche, anderer Monat), blendet der Inhalt über, ohne zu
    /// schieben: Alter und neuer Inhalt liegen dabei übereinander (ZStack), die Karte springt nicht.
    private var kalender: some View {
        let ansicht = ansichtBinding.wrappedValue
        let zeitraum = RhythmusAnsicht.zeitraum(ansicht: ansicht, bezug: zustand.drehBezug)
        return Karte("Kalender", rechts: AnyView(ansichtWahl)) {
            KartenBlock {
                ZStack(alignment: .top) {
                    kalenderInhalt(ansicht)
                        .id(zeitraum.von)
                        .transition(.opacity)
                }
                .contentShape(Rectangle())
                .simultaneousGesture(wischen)
            }
        }
    }

    @ViewBuilder
    private func kalenderInhalt(_ ansicht: KalenderAnsicht) -> some View {
        if ansicht == .monat {
            MonatsKalender(
                monat: zustand.drehMonat, gewaehlt: zustand.drehBezug,
                waehle: { zustand.waehle(drehTag: $0) })
        } else {
            WochenStreifen(
                woche: zustand.drehWoche, gewaehlt: zustand.drehBezug,
                waehle: { zustand.waehle(drehTag: $0) })
        }
    }

    /// Seitlich über den Kalender wischen blättert eine Woche (nach links: weiter). Senkrecht bleibt das Rollen der Seite.
    private var wischen: some Gesture {
        DragGesture(minimumDistance: Mass.tippMin / 2)
            .onEnded { zug in
                let quer = zug.translation.width
                guard abs(quer) > Mass.tippMin, abs(quer) > abs(zug.translation.height) else { return }
                blaettere(quer < 0 ? 1 : -1)
            }
    }

    // MARK: - Der geöffnete Tag

    /// Die Liste des geöffneten Tags: Titel „Heute, 19. Dezember“, alle Videos des Tags mit ihrem Zeichen (alle Punkte stehen nur
    /// hier), darunter das Wort des Stands oder „Seit 10 Tagen im Verzug“. Heute und später legt das ＋ oben ein Video an; an einem
    /// leeren Tag ist die Liste selbst der Eingang, an einem leeren Tag in der Vergangenheit steht ein Wort.
    @ViewBuilder
    private var tagesListe: some View {
        let liste = zustand.drehTagesEintraege
        let titel = DrehUebersicht.tagesTitel(zustand.drehBezug, heute: zustand.heute)
        let spaeter = zustand.drehBezug >= zustand.heute
        if liste.isEmpty {
            Karte(titel) {
                KartenBlock {
                    if spaeter {
                        Eingang("Video für diesen Tag", kennung: Bedienkennung.drehTab("tag_neu")) {
                            neuesOffen = true
                        }
                    } else {
                        Nebentext(KalenderText.nichts)
                    }
                }
            }
        } else {
            Karte(titel, plus: spaeter ? neuAmTag : nil) {
                ForEach(liste, id: \.video.id) { eintrag in
                    DrehVideoZeile(eintrag: eintrag) { oeffne(.video(eintrag.video.id)) }
                }
            }
        }
    }

    private var neuAmTag: PlusZiel {
        PlusZiel(vorlesen: "Video für diesen Tag", kennung: Bedienkennung.drehTab("tag_neu"), aktion: { neuesOffen = true })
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
