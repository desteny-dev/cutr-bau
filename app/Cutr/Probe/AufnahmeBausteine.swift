import SwiftUI
import DrehKern

// Die Bausteine der Aufnahme-Seite (Auftrag D6, Punkt 8; D8, Punkt 7; D9; D10): Kopfzeile, Knopf „Optionen“, Griffe, Songtext,
// Glas-Knöpfe.
// Die Seite (`AufnahmeSeite`) und die Probe-Seite setzen sich aus denselben Teilen zusammen. Die Seite rechnet nichts: Zustand,
// Zeilen, Knöpfe, Warnungen, Timeline und Auswahl kommen aus dem Kern (`AufnahmeAnsicht`, `AufnahmeTimelineBau`,
// `AufnahmeAuswahl`). Farben und Schriften nur aus `Werte.swift`; alles liegt auf Schwarz oder auf Glas, Akzente sind weiß.

extension Mass {
    /// Die großen runden Knöpfe (Stopp, Weiter, Nochmal, Von vorn, Start): mindestens 64 pt.
    static let aufnahmeKnopf: CGFloat = 64
    /// Kamera-Punkt (A, B, C): sichtbar 32 pt, die Tippfläche darum ist 44 × 44.
    static let aufnahmePunkt: CGFloat = 32
    /// Der rote Punkt vor der laufenden Zeit.
    static let aufnahmeRec: CGFloat = 10
    /// Das „!“ am Kamera-Bild und am Knopf „Optionen“. Ab dieser Größe zeigt `StandPunkt` das „!“ (`Mass.standPunktMitZeichen`).
    static let aufnahmeWarnZeichen: CGFloat = 16
    /// So breit ist die Figur im Platzhalter-Bild.
    static let aufnahmeFigur: CGFloat = 160
    /// So breit wird das Kamera-Menü und das Pop-up zum Take höchstens.
    static let aufnahmeInfoBreite: CGFloat = 420
    /// So hoch wird das Kamera-Menü höchstens (danach läuft es zum Scrollen).
    static let aufnahmeInfoHoehe: CGFloat = 560
    /// Timeline: der Zeiger, der senkrecht durch alle Ebenen läuft.
    static let zeigerBreite: CGFloat = 2
    /// D10: So hoch ist ein Griff zwischen zwei Bereichen im Aufbau (die Lücke); seine Tippfläche ist trotzdem 44 pt hoch.
    static let aufnahmeGriffLuecke: CGFloat = 12
    /// Der sichtbare Strich des Griffs.
    static let aufnahmeGriffStrich = CGSize(width: 36, height: 4)
    /// So weit verschiebt ein Wisch mit VoiceOver (Anpassen) die Grenze.
    static let aufnahmeGriffSchritt: CGFloat = 40
}

// MARK: - Was die Seite zeigt

/// Der Plan zur Seite und was zu ihm gehört: so wird die Timeline gebaut.
struct AufnahmePlanDaten {
    var plan: Plan
    /// Wörter je Minute des Kanals; nil = Standard.
    var tempo: Int?
    /// Die Takes je Teil (Nummer, Dauer, Bewertung).
    var takes: [Kennung: [AufnahmeTakeEingabe]]
    /// Der Take, der je Teil gilt; fehlt er, gilt der letzte.
    var gewaehlteTakes: [Kennung: Int] = [:]
}

/// So steht die Seite beim Öffnen (für den Katalog und die Vorführung): Welcher Bereich groß ist, wo der Zeiger steht usw.
struct AufnahmeStart {
    var gross: AufnahmeBereich = .kameras
    var zeigerMs = 0
    var auswahl: AufnahmeAuswahl = .alles
    /// Welche Kameras gezeigt werden; nil = die Kamera, deren Bild gewählt ist.
    var kameras: [KameraBuchstabe]?
    var zoom = 1
    /// Das Menü „Optionen“ (Achtung, Kameras, Bildhilfen, Kamera-Daten, Dreh beenden) ist offen.
    var kameraMenueOffen = false
    /// Das Pop-up zum Take (Von–bis, mehr Zeit, Fixieren) ist offen.
    var takesOffen = false
    /// Der Zeiger wurde zurückgescrollt (Wiedergabe statt Live), falls die Stelle einen Take hat.
    var zurueckgescrollt = false
    /// „Mehr Zeit“ je Szene in Millisekunden.
    var zugaben: [Kennung: Int] = [:]
    /// Die eingeschalteten Bildhilfen.
    var bildHilfen: Set<AufnahmeBildHilfe> = []
    /// Nur für die Bilder (D10): welche Fassung der Farbstufen der Kopf zeigt; die App zeigt `EbenenFarbe.gewaehlt`.
    var ebenenFassung: EbenenFassung = EbenenFarbe.gewaehlt
    /// Nur für die Bilder (D10): die Griffe sind schon gezogen (pt, positiv = nach unten), bis ein Bereich groß gemacht wird.
    var gezogen: [AufnahmeGriff: Double] = [:]
    /// Auftrag KE: Das Kamera-Blatt ist offen, mit dieser Gruppe.
    var kameraBlattOffen = false
    var kameraGruppe: KameraGruppe = .bild
}

/// Alles, was die Aufnahme-Seite braucht: die Werte aus dem Kern, das Bild, die Wirkung der Knöpfe.
/// Im Katalog sind die Wirkungen leer; die Probe-Seite und später die Dreh-Seite füllen sie.
struct AufnahmeSeiteDaten {
    var ansicht: AufnahmeAnsicht
    /// Das Live-Bild der gewählten Kamera (oder ein Platzhalter).
    var bild: AnyView
    /// Der Plan mit Takes; nil = es gibt keine Timeline (die Probe hat keinen Plan).
    var plan: AufnahmePlanDaten?
    /// Nummer des Takes, der gerade läuft oder gilt (für den Titel oben links).
    var takeNummer: Int?
    var start: AufnahmeStart
    /// Nur im Zustand „vor“: Einstellungen über dem Start-Knopf (z. B. die Schrift-Größe der Probe).
    var vorbereitung: AnyView?
    /// Größe der Zeile, die gerade dran ist (Punkte); nil = die Schrift `zahlGross`.
    var jetztGroesse: CGFloat?
    /// Knöpfe, die gerade nichts tun dürfen.
    var gesperrt: Set<AufnahmeKnopf>
    /// Ein kleiner Knopf „Merken“ neben dem Info-Knopf (nur während des Takes); nil = keiner.
    var merken: (() -> Void)?
    /// Die Kennung eines Knopfs für die Vorführung.
    var kennung: (AufnahmeKnopf) -> String
    /// Was ein Tipp auf einen Knopf tut; die zweite Angabe ist, was gedreht wird (bei „Nochmal“ die schlechten Teile).
    var aktion: (AufnahmeKnopf, AufnahmeAuswahl) -> Void
    var kameraWahl: (KameraBuchstabe) -> Void
    /// „Dreh beenden“ im Menü „Optionen“: zurück zur Video-Seite, die Takes bleiben. nil = die Seite hat keinen Weg zurück (die
    /// Probe); dann steht der Teil nicht im Menü (kein Knopf ohne Wirkung).
    var beenden: (() -> Void)?
    /// E04: Wo die Steuerung gerade ist (Satz oder Anfang des Teils); nil = der Zeiger bleibt, wo man ihn hinzieht. Während des
    /// Takes folgt der Zeiger diesem Wert.
    var liveZeigerMs: Int?
    /// E04: Ablesen oder Frei im ganzen Dreh (Timeline: Stichworte statt Text); nil = die Angabe am Teil.
    var textModus: DrehTextModus?
    /// E04: Die Teile des Menüs „Optionen“ (Kern: `AufnahmeMenueTeil.imDreh`); nil = die der Probe.
    var menueTeile: [AufnahmeMenueTeil]?
    /// E04: Was in einem Teil des Menüs steht, den die Seite selbst nicht kennt (Kamera vorn/hinten, Text); nil = der Teil fehlt.
    var menueInhalt: (AufnahmeMenueTeil) -> AnyView? = { _ in nil }
    /// DA12: die freie Timeline des Drehs (Kern: `GrosseTimeline`) statt der alten Stellen; nil = die alte Timeline (Probe, Kameras).
    var drehTimeline: DrehTimelineDaten?
    /// G1 (A6/A7): Zebra, Schärfe, Lage des Bildes und Satz zur Haltung von der Kamera; nil = keine echte Kamera.
    var bildHilfen: BildHilfenQuelle? = nil
    /// Auftrag KE: das Kamera-Blatt (Kamera-Zeichen oben rechts im Bild); nil = keine einstellbare Kamera.
    var kameraBlatt: KameraBlattDaten? = nil

    init(
        ansicht: AufnahmeAnsicht,
        bild: AnyView,
        plan: AufnahmePlanDaten? = nil,
        takeNummer: Int? = nil,
        start: AufnahmeStart = AufnahmeStart(),
        vorbereitung: AnyView? = nil,
        jetztGroesse: CGFloat? = nil,
        gesperrt: Set<AufnahmeKnopf> = [],
        merken: (() -> Void)? = nil,
        kennung: @escaping (AufnahmeKnopf) -> String = { Bedienkennung.aufnahme("knopf_" + $0.rawValue) },
        aktion: @escaping (AufnahmeKnopf, AufnahmeAuswahl) -> Void = { _, _ in },
        kameraWahl: @escaping (KameraBuchstabe) -> Void = { _ in },
        beenden: (() -> Void)? = nil
    ) {
        self.ansicht = ansicht
        self.bild = bild
        self.plan = plan
        self.takeNummer = takeNummer
        self.start = start
        self.vorbereitung = vorbereitung
        self.jetztGroesse = jetztGroesse
        self.gesperrt = gesperrt
        self.merken = merken
        self.kennung = kennung
        self.aktion = aktion
        self.kameraWahl = kameraWahl
        self.beenden = beenden
    }
}

// MARK: - Zeichen der Knöpfe und Bewertungen

extension AufnahmeKnopf {
    /// Das Symbol im runden Knopf.
    var symbol: String {
        switch self {
        case .start: return "record.circle"
        case .stopp: return "stop.fill"
        case .weiter: return "forward.fill"
        case .nochmal: return "arrow.counterclockwise"
        case .vonVorn: return "backward.end.fill"
        }
    }
}

/// Das Zeichen einer Bewertung. Farbe trägt nur ein Problem: „schlecht“ ist der Punkt mit „!“, „teils gut“ ein halber Kreis in
/// Orange; „gut“ ist ein Haken in der Textfarbe.
struct AufnahmeBewertungsZeichen: View {
    let bewertung: AufnahmeBewertung
    var groesse: CGFloat = Mass.aufnahmeWarnZeichen

    var body: some View {
        Group {
            switch bewertung {
            case .gut:
                Image(systemName: "checkmark")
                    .font(.system(size: groesse * 0.8, weight: .bold))
                    .foregroundStyle(Farbe.text.wert)
                    .frame(width: groesse, height: groesse)
            case .teilsGut:
                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: groesse, weight: .regular))
                    .foregroundStyle(Farbe.orange.wert)
            case .schlecht:
                StandPunkt(.verzug, groesse: groesse)
            }
        }
        .accessibilityLabel(bewertung.wort)
    }
}

// MARK: - Bild-Platzhalter

/// Das Live-Bild im Katalog (und wo es keine Kamera gibt): die ruhige Fläche mit der Figur, wie ein Vorschaubild ohne Bild.
struct AufnahmeBildPlatzhalter: View {
    var body: some View {
        ZStack {
            Farbe.vorschau.wert
            Image(systemName: "person.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(Farbe.vorschauFigur.wert)
                .frame(maxWidth: Mass.aufnahmeFigur)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Kopfzeile

/// Oben: die laufende Zeit mit rotem Punkt und, während des Takes, „Merken“. Der Titel (Kapitel · Szene · Abschnitt · Take) steht
/// seit D9 als Kopf der Timeline unter dem Video (D10: drei Bereich-Pillen), der Knopf „Optionen“ in der Ecke der Kamera-Box
/// (`AufnahmeOptionenKnopf`).
struct AufnahmeKopfzeile: View {
    let ansicht: AufnahmeAnsicht
    let merken: (() -> Void)?

    /// Ohne Zeit und ohne „Merken“ gibt es keine Kopfzeile (kein leerer Streifen).
    var istLeer: Bool { ansicht.zeitText == nil && merken == nil }

    var body: some View {
        HStack(spacing: Abstand.mittel) {
            Spacer(minLength: Abstand.mittel)
            zeit
            if let merken {
                merkenKnopf(merken)
            }
        }
    }

    @ViewBuilder
    private var zeit: some View {
        if let zeit = ansicht.zeitText {
            HStack(spacing: Abstand.mittel) {
                if ansicht.zustand == .waehrend {
                    Circle()
                        .fill(Farbe.rot.wert)
                        .frame(width: Mass.aufnahmeRec, height: Mass.aufnahmeRec)
                        .accessibilityHidden(true)
                }
                Text(zeit)
                    .font(Schrift.beschriftung.font.monospacedDigit())
                    .foregroundStyle(Farbe.text.wert)
            }
            .padding(.horizontal, Abstand.normal)
            .padding(.vertical, Abstand.mittel)
            .glassEffect(.regular, in: .capsule)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ansicht.zustand == .waehrend ? "Aufnahme läuft, \(zeit)" : "Start in \(zeit)")
            .accessibilityIdentifier(Bedienkennung.aufnahme("zeit"))
        }
    }

    private func merkenKnopf(_ aktion: @escaping () -> Void) -> some View {
        Taste(haptik: .leicht, aktion: aktion) {
            Image(systemName: "flag.fill")
                .font(Schrift.symbol.font)
                .foregroundStyle(Farbe.text.wert)
                .frame(width: Mass.tippMin, height: Mass.tippMin)
                .contentShape(Circle())
        }
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("Merken")
        .accessibilityIdentifier(Bedienkennung.probeMerken)
    }
}

// MARK: - Knopf „Optionen“

/// Der Knopf „Optionen“ oben rechts in der Ecke der Kamera-Box (D10, vorher „A ▾“): öffnet das Menü mit allem, was man während
/// eines Drehs braucht (`AufnahmeOptionen`). Warnt eine Kamera, sitzt das „!“ auf seiner Ecke – dann steht „Achtung“ im Menü oben.
struct AufnahmeOptionenKnopf: View {
    let hatWarnung: Bool
    @Binding var offen: Bool

    var body: some View {
        Taste(haptik: .leicht, aktion: {
            Bewegung.mit(.ueberlagerung) { offen.toggle() }
        }) {
            HStack(spacing: Abstand.klein) {
                Text(AufnahmeOptionen.wort)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(Schrift.nebentext.font)
                    .foregroundStyle(Farbe.text.wert)
                    .rotationEffect(.degrees(offen ? Bewegung.pfeilDrehung : 0))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Abstand.normal)
            .frame(minWidth: Mass.tippMin, minHeight: Mass.tippMin)
            .contentShape(Capsule())
        }
        .glassEffect(.regular.interactive(), in: .capsule)
        .overlay(alignment: .topTrailing) {
            if hatWarnung {
                AufnahmeEckWarnung()
            }
        }
        .accessibilityLabel(hatWarnung ? AufnahmeOptionen.wort + ", eine Kamera warnt" : AufnahmeOptionen.wort)
        .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_menue"))
    }
}

/// Das „!“ auf der Ecke einer Pille (Buchstaben-Pille im Kamerabild, Knopf „Optionen“): halb über dem Rand, fängt keine Tipps ab.
struct AufnahmeEckWarnung: View {
    var body: some View {
        StandPunkt(.verzug, groesse: Mass.aufnahmeWarnZeichen)
            .offset(x: Abstand.klein, y: -Abstand.klein)
            .allowsHitTesting(false)
    }
}

// MARK: - Songtext

/// Der Text wie Liedtext: die Zeile, die jetzt gesprochen wird, groß und fett; die davor blass darüber, die danach darunter.
/// Die Zeilen wählt der Kern (`AufnahmeAnsicht.zeilen`); hier steht nur, wie sie aussehen. Nur die Probe-Seite nutzt ihn noch.
struct AufnahmeSongtext: View {
    let zeilen: [AufnahmeZeile]
    /// Größe der Zeile, die dran ist; nil = Schrift `zahlGross`.
    let jetztGroesse: CGFloat?
    @Environment(\.ohneBewegung) private var ohneBewegung

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            ForEach(zeilen, id: \.nummer) { zeile in
                Text(zeile.text)
                    .font(schrift(zeile.rolle))
                    .foregroundStyle(zeile.rolle == .jetzt ? Farbe.text.wert : Farbe.nebentext.wert)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
        }
        .animation(ohneBewegung ? nil : Bewegung.wechsel.animation, value: zeilen)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(Bedienkennung.aufnahme("text"))
    }

    private func schrift(_ rolle: AufnahmeZeilenRolle) -> Font {
        guard rolle == .jetzt else { return Schrift.text.font }
        if let jetztGroesse { return Font.system(size: jetztGroesse, weight: .bold) }
        return Schrift.zahlGross.font
    }
}

// MARK: - Knöpfe

/// Ein großer runder Knopf aus Glas mit dem Wort darunter. Der Hauptknopf trägt einen weißen Ring (höchstens einer je Bildschirm).
struct AufnahmeRundKnopf: View {
    let knopf: AufnahmeKnopf
    let haupt: Bool
    let gesperrt: Bool
    let kennung: String
    let aktion: () -> Void

    var body: some View {
        Taste(haptik: haupt ? .fest : .leicht, aktion: aktion) {
            VStack(spacing: Abstand.klein) {
                Image(systemName: knopf.symbol)
                    .font(Schrift.plus.font)
                    .foregroundStyle(Farbe.text.wert)
                    .frame(width: Mass.aufnahmeKnopf, height: Mass.aufnahmeKnopf)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .overlay {
                        if haupt {
                            Circle().strokeBorder(Farbe.akzent.wert, lineWidth: Mass.auswahlRahmen)
                        }
                    }
                    .accessibilityHidden(true)
                Text(knopf.wort)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .disabled(gesperrt)
        .opacity(gesperrt ? Mass.gesperrt : 1)
        .accessibilityLabel(knopf.wort)
        .accessibilityAddTraits(haupt ? .isButton : [])
        .accessibilityIdentifier(kennung)
    }
}

/// Die Reihe der großen Knöpfe, so verteilt, dass jeder gleich viel Platz hat.
struct AufnahmeKnopfReihe: View {
    let knoepfe: [AufnahmeKnopf]
    let haupt: AufnahmeKnopf?
    let daten: AufnahmeSeiteDaten
    let aktion: (AufnahmeKnopf) -> Void

    var body: some View {
        HStack(spacing: Abstand.mittel) {
            ForEach(knoepfe, id: \.self) { knopf in
                AufnahmeRundKnopf(
                    knopf: knopf,
                    haupt: knopf == haupt,
                    gesperrt: daten.gesperrt.contains(knopf),
                    kennung: daten.kennung(knopf),
                    aktion: { aktion(knopf) })
            }
        }
    }
}

// MARK: - Nach dem Take

/// Nach dem Take: was aufgenommen ist (Satz aus dem Kern), in der Farbe des Textes, nichts weiter.
struct AufnahmeBilanz: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Schrift.zeilenTitel.font)
            .foregroundStyle(Farbe.text.wert)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(Bedienkennung.aufnahme("bilanz"))
    }
}

// MARK: - Der Text-Teil der Probe-Seite

extension AufnahmeSeiteDaten {
    /// Gibt es im Text-Teil etwas zu zeigen (Einstellungen vor dem Take, Songtext, Bilanz nach dem Take)?
    var hatTextInhalt: Bool {
        switch ansicht.zustand {
        case .vor: return vorbereitung != nil || !ansicht.zeilen.isEmpty
        case .waehrend: return !ansicht.zeilen.isEmpty
        case .nach: return !ansicht.bilanzText.isEmpty
        }
    }
}

/// Der Text-Teil ohne Plan (Probe): vor dem Take die Einstellungen (falls es welche gibt) und der Anfang des Texts, während des
/// Takes der Songtext, danach die Bilanz.
struct AufnahmeTextInhalt: View {
    let daten: AufnahmeSeiteDaten

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            if daten.ansicht.zustand == .vor, let vorbereitung = daten.vorbereitung {
                vorbereitung
            }
            if daten.ansicht.zustand == .nach {
                if !daten.ansicht.bilanzText.isEmpty {
                    AufnahmeBilanz(text: daten.ansicht.bilanzText)
                }
            } else if !daten.ansicht.zeilen.isEmpty {
                AufnahmeSongtext(zeilen: daten.ansicht.zeilen, jetztGroesse: daten.jetztGroesse)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
