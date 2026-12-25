import SwiftUI
import DrehKern

// Auftrag FP (Nachtrag 1 und 2): die Film-Seite, ein Bildschirm für Dreh und Schnitt. Oben ✕ und der Schalter Dreh | Schnitt; Bild
// und Zeiger bleiben beim Wechsel, wo sie sind. Mit Plan von oben: Info-Zone, Bild, Griff, Text, Griff, Timeline, großer Knopf. Ohne
// Plan: das große Bild (Stift für Stichworte), die Reihe der Stücke mit „Neu“, unten Abspielen · Aufnahme · Nochmal. Kein Menü
// „Optionen“: vorn/hinten ist ein Tipp am Bild, „Aa“ am Text. Die Seite rechnet nichts: alles steht im `FilmSeitenStand` (Kern:
// `FilmSeite.bauen`), Höhen und Griffe in `FilmZonen`. App und Katalog zeichnen dieselbe Ansicht.

/// Was die Bedienung der Film-Seite tut (im Katalog: nichts).
struct FilmSeitenAktionen {
    var schliessen: () -> Void = {}
    var modus: (FilmModus) -> Void = { _ in }
    var info: () -> Void = {}
    /// Ein Knopf der Leiste (links, rechts) oder ein Werkzeug im Schnitt.
    var knopf: (FilmKnopf) -> Void = { _ in }
    /// Der große Knopf in der Mitte (in seinem jetzigen Aussehen).
    var mitte: (FilmMitte) -> Void = { _ in }
    /// Ein Tipp auf ein Stück der Timeline (mit Plan: Bereich wählen, weitere Tipps lassen ihn wachsen; ohne Plan: Stück ansehen).
    var antippen: (Kennung) -> Void = { _ in }
    var strich: (SpannenStrich, Int) -> Void = { _, _ in }
    var zeiger: (Int) -> Void = { _ in }
    /// Ohne Plan: „Neu“ am Ende der Reihe (zurück zur Kamera).
    var neu: () -> Void = {}
    /// Vordere oder hintere Kamera; nil = geht jetzt nicht (dann steht der Knopf nicht da).
    var wenden: (() -> Void)? = {}
    /// Ein Griff ist losgelassen: die neuen Höhen (Nachtrag 3: gemerkt über Schließen und Neustart).
    var hoehen: (FilmZonen) -> Void = { _ in }
    /// Die Bildhilfen im Kamera-Blatt (Nachtrag 3: gemerkt).
    var bildHilfen: (Set<AufnahmeBildHilfe>) -> Void = { _ in }
    var kameraWaehlen: (KameraBuchstabe) -> Void = { _ in }
    var textModus: (DrehTextModus) -> Void = { _ in }
    var schrift: (Int) -> Void = { _ in }
    var stichworte: ([String]) -> Void = { _ in }
    var loesung: (FilmLoesung) -> Void = { _ in }
    /// Ein Take im Blatt „Takes“ (ansehen).
    var take: (String) -> Void = { _ in }
    /// Auftrag FP2: zwei Finger an der Timeline: der neue Maßstab (gemerkt, gilt auch im Schnitt).
    var massstab: (SchnittMassstab) -> Void = { _ in }
    /// Ohne Plan: ein Knopf am gewählten Stück (Abspielen, Nochmal, Löschen; Umbenennen fragt erst nach dem Namen).
    var stueckKnopf: (FilmStueckKnopf) -> Void = { _ in }
    /// Ohne Plan: der neue Name des gewählten Stücks.
    var umbenennen: (String) -> Void = { _ in }
    /// Ohne Plan: ein Stück ist gezogen und losgelassen, um so viele ms verschoben (der Kern entscheidet die neue Stelle).
    var verschieben: (Kennung, Int) -> Void = { _, _ in }
}

/// Ein Take im Blatt „Takes“.
struct FilmTakeZeile: Identifiable, Hashable {
    let id: String
    let titel: String
    let dauer: String
    let gut: Bool
}

/// Die Blätter der Film-Seite.
enum FilmBlatt: String, Identifiable, Hashable {
    case text
    case takes
    case stichworte
    /// Auftrag FP2: der Name des gewählten Stücks.
    case umbenennen

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .text: return "Text"
        case .takes: return "Takes"
        case .stichworte: return "Stichworte"
        case .umbenennen: return "Umbenennen"
        }
    }
}

/// Liste oder Raster im Blatt „Takes“.
enum FilmTakeForm: String, Hashable, CaseIterable {
    case liste
    case raster
}

/// Die Film-Seite (Vollbild, dunkel).
struct FilmSeitenAnsicht: View {
    /// Die drei Schriftgrößen des Texts am Objektiv (klein, mittel, groß; die Worte stehen im Kern, `DrehSeite.schriftWorte`).
    static let schriftGroessen: [CGFloat] = [18, 24, 32]

    let stand: FilmSeitenStand
    /// Das Video hat einen Plan (sonst: großes Bild, Reihe der Stücke).
    let mitPlan: Bool
    /// Das Live-Bild der Kamera.
    let kamera: AnyView
    /// Der Film am Zeiger; nil = die ruhige Fläche.
    var film: AnyView? = nil
    var textModus: DrehTextModus = .ablesen
    /// Schriftgröße in drei Stufen: 0, 1, 2 (`FilmSeitenAnsicht.schriftGroessen`).
    var schriftStufe = 1
    var stichworte: [String] = []
    /// Ein Befehl dauert länger als 0,3 s: das Zeichen am großen Knopf.
    var wartet = false
    var takes: [FilmTakeZeile] = []
    /// Die gemerkten Höhen der Zonen (Nachtrag 3); nil = die Anfangs-Höhen (`FilmZonen.start`).
    var zonenGemerkt: FilmZonen? = nil
    /// Das Kamera-Blatt dieser Kamera (Auftrag KE); nil = keine einstellbare Kamera (dann steht das Zeichen nicht da).
    var kameraBlatt: KameraBlattDaten? = nil
    var bildHilfen: Set<AufnahmeBildHilfe> = []
    /// Was über dem Live-Bild liegt (von der echten Kamera); nil = nur das Gitter.
    var bildHilfenQuelle: BildHilfenQuelle? = nil
    /// Im Schnitt: die Schnitt-Fläche (Auftrag SN); nil = der Film am Zeiger mit der Timeline.
    var schnitt: AnyView? = nil
    /// Auftrag FP2: der Maßstab der Timeline (gemerkt, derselbe wie im Schnitt).
    var massstab = SchnittMassstab()
    /// Auftrag FP2: die gedrehten Stücke als Film für die Bilder der Timeline (Kern `FilmSeite.drehFilm`); nil = keine Bilder.
    var bildFilm: Film? = nil
    var bilder: FilmBilder? = nil
    /// Auftrag SI: „Film sichern“ dieses Videos; im Schnitt steht der Knopf oben rechts. nil = kein Knopf.
    var sicherer: FilmSicherer? = nil
    let aktionen: FilmSeitenAktionen
    /// Nur für die Bilder: ein Blatt ist offen (fest gezeichnet).
    var blattVorgabe: FilmBlatt? = nil
    /// Nur für die Bilder: das Kamera-Blatt ist offen, mit dieser Gruppe.
    var kameraBlattVorgabe: KameraGruppe? = nil
    /// Nur für die Bilder: die Frage nach ✕ während der Aufnahme steht da.
    var schliessenFrageVorgabe = false
    /// Nur für die Bilder: ein Stück wird gerade gezogen.
    var zugVorgabe: StueckZug? = nil

    @State private var blatt: FilmBlatt?
    @State private var zugBeginn: FilmZonen?
    /// Nur während ein Griff gezogen wird; danach gelten die gemerkten Höhen (`zonenGemerkt`).
    @State private var gezogen: FilmZonen?
    @State private var takeForm: FilmTakeForm = .liste
    @State private var stichwortText = ""
    @State private var stueckName = ""
    @State private var kameraBlattOffen = false
    @State private var kameraGruppe: KameraGruppe = .bild
    @State private var schliessenFrage = false

    var body: some View {
        Group {
            if let blattVorgabe {
                BlattVorschau(titel: blattVorgabe.titel, hoehe: Mass.filmBlattHoehe) {
                    seiteMitUeberlagerung
                } inhalt: {
                    blattInhalt(blattVorgabe)
                }
            } else {
                seiteMitUeberlagerung
                    .blatt(wert: $blatt, titel: { $0.titel }, inhalt: { blattInhalt($0) })
            }
        }
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(Werte.drehModus)
        // Auftrag KE: Während der Aufnahme zeigt das Kamera-Blatt nur, was sie nicht beendet (Regel im Kern).
        .onChange(of: stand.aufnahmeLaeuft, initial: true) { _, laeuft in
            kameraBlatt?.stand.aufnahmeSetzen(laeuft)
        }
        .onChange(of: kameraBlatt != nil) { _, _ in
            kameraBlatt?.stand.aufnahmeSetzen(stand.aufnahmeLaeuft)
        }
    }

    private var blattOffen: Bool { kameraBlatt != nil && (kameraBlattVorgabe != nil || kameraBlattOffen) }
    private var frageSichtbar: Bool { schliessenFrageVorgabe || (schliessenFrage && stand.aufnahmeLaeuft) }

    /// Die Seite, darüber das Kamera-Blatt (unten, die Kamera bleibt sichtbar) oder die Frage nach ✕.
    private var seiteMitUeberlagerung: some View {
        ZStack {
            seite
            if blattOffen, let daten = kameraBlatt {
                // Auftrag KE: Das Blatt liegt unten über Timeline und Text, ohne die Seite abzudunkeln (Ausnahme von Regel 8),
                // weil jede Änderung sofort im Bild zu sehen sein soll.
                KameraBlatt(
                    daten: daten,
                    gruppe: Binding(get: { kameraBlattVorgabe ?? kameraGruppe }, set: { kameraGruppe = $0 }),
                    bildHilfen: Binding(get: { bildHilfen }, set: { aktionen.bildHilfen($0) }),
                    schliessen: { Bewegung.mit(.ueberlagerung) { kameraBlattOffen = false } })
                    .padding(.horizontal, Abstand.rand)
                    .padding(.bottom, Abstand.mittel)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .transition(Bewegung.vonUnten)
            }
            if stand.modus == .schnitt, let sicherer, sicherer.stand != .bereit, !frageSichtbar {
                // Auftrag SI: Fertig und Fehler von „Film sichern“ ganz zu sehen, unter dem Knopf oben rechts.
                FilmSichernKarte(sicherer: sicherer)
                    .padding(.horizontal, Abstand.rand)
                    .padding(.top, Mass.tippMin + Abstand.normal)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .transition(.opacity)
            }
            if frageSichtbar {
                schliessenKarte
                    .padding(.horizontal, Abstand.rand)
                    .padding(.top, Mass.tippMin + Abstand.normal)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .transition(.opacity)
            }
        }
    }

    private var seite: some View {
        VStack(spacing: Abstand.mittel) {
            kopf
                .padding(.horizontal, Abstand.rand)
            if stand.modus == .schnitt, let schnitt {
                // Auftrag SN: die Schnitt-Fläche mit ihren eigenen Werkzeugen; der Film steht an der Stelle des Zeigers.
                // Nachtrag FP2: Info-Zone, Bild und Griff an denselben Plätzen und in denselben Größen wie im Dreh; den Rest (im Dreh
                // Text, Timeline, Leiste) füllen die größere Timeline und die Möglichkeiten des Gewählten.
                VStack(spacing: Abstand.mittel) {
                    if mitPlan, let info = stand.info { infoZone(info) }
                    GeometryReader { geo in
                        schnitt
                            .environment(\.schnittPlatz, SchnittPlatz(
                                bild: drehBildHoehe(platz: geo.size.height),
                                luecke: mitPlan ? Mass.aufnahmeGriffLuecke : Abstand.mittel, griff: mitPlan))
                            .frame(width: geo.size.width, height: geo.size.height)
                    }
                }
                .padding(.horizontal, Abstand.rand)
            } else {
                VStack(spacing: Abstand.mittel) {
                    if stand.modus == .schnitt {
                        schnittFlaeche
                    } else if mitPlan {
                        if let info = stand.info { infoZone(info) }
                        zonen
                    } else {
                        ohnePlanFlaeche
                    }
                    leisteUnten
                }
                .padding(.horizontal, Abstand.rand)
            }
        }
        .padding(.vertical, Abstand.mittel)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Farbe.hintergrund.wert.ignoresSafeArea())
        .overlay(alignment: .topTrailing) { standKennung }
        .overlay(alignment: .topLeading) { stueckKennung }
    }

    /// Nachtrag 3: der Stand lesbar für den Rundgang (bereit, läuft, gestoppt, Stück n, Take n); unsichtbar.
    private var standKennung: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .accessibilityElement()
            .accessibilityLabel("Stand")
            .accessibilityValue(stand.standWort)
            .accessibilityIdentifier(Bedienkennung.film("stand"))
    }

    /// RG3: alle Stücke lesbar für den Rundgang („Stücke 3 · gewählt 1,2,3 · gedreht 3“, Kern `FilmReihe.stueckWort`), auch die, die
    /// außerhalb des Ausschnitts liegen und darum nicht gezeichnet werden; unsichtbar.
    private var stueckKennung: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .accessibilityElement()
            .accessibilityLabel("Stücke")
            .accessibilityValue(stand.reihe.stueckWort)
            .accessibilityIdentifier(Bedienkennung.film("reihe_stand"))
    }

    // MARK: Kopf

    /// ✕ ist immer da und wirkt immer (Nachtrag 3); während der Aufnahme fragt es kurz, ob sie behalten und die Seite
    /// geschlossen werden soll.
    private func schliessenTippen() {
        if stand.aufnahmeLaeuft {
            Bewegung.mit(.ueberlagerung) { schliessenFrage = true }
        } else {
            aktionen.schliessen()
        }
    }

    /// Die kurze Frage nach ✕ während der Aufnahme (kein Dialog: nur das Blatt-Werkzeug darf Dialoge zeigen).
    private var schliessenKarte: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            Text("Die Aufnahme läuft.")
                .font(Schrift.zeilenTitel.font)
                .foregroundStyle(Farbe.text.wert)
            Text("Sie wird gespeichert, dann schließt der Dreh.")
                .font(Schrift.beschriftung.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Abstand.normal) {
                Taste(haptik: .leicht, aktion: { Bewegung.mit(.ueberlagerung) { schliessenFrage = false } }) {
                    Text("Weiter drehen")
                        .font(Schrift.chip.font)
                        .foregroundStyle(Farbe.text.wert)
                        .padding(.horizontal, Abstand.normal)
                        .frame(minHeight: Mass.tippMin)
                        .background(Farbe.fuellung.wert, in: Capsule())
                }
                .accessibilityIdentifier(Bedienkennung.film("schliessen_nein"))
                Taste(haptik: .mittel, aktion: {
                    schliessenFrage = false
                    aktionen.schliessen()
                }) {
                    Text("Behalten und schließen")
                        .font(Schrift.chip.font)
                        .foregroundStyle(Farbe.aufAkzent.wert)
                        .padding(.horizontal, Abstand.normal)
                        .frame(minHeight: Mass.tippMin)
                        .background(Farbe.akzent.wert, in: Capsule())
                }
                .accessibilityIdentifier(Bedienkennung.film("schliessen_ja"))
            }
        }
        .padding(Abstand.rand)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Farbe.karte.wert, in: Rundung.rund(Radius.karte))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.film("schliessen_frage"))
    }

    /// ✕ links, der Schalter Dreh | Schnitt in der Mitte, rechts im Schnitt „Film sichern“ (Auftrag SI), sonst frei.
    private var kopf: some View {
        ZStack {
            Schalter(
                plaetze: FilmModus.allCases.map {
                    SchalterPlatz(Self.modusWort($0), wert: $0, kennung: Bedienkennung.film("modus_" + $0.rawValue))
                },
                gewaehlt: Binding(get: { stand.modus }, set: { neu in if stand.schalterFrei { aktionen.modus(neu) } }))
                .frame(maxWidth: Mass.filmSchalterBreite)
                .opacity(stand.schalterFrei ? 1 : Mass.filmZurueck)
                .allowsHitTesting(stand.schalterFrei)
            HStack {
                Taste(haptik: .leicht, aktion: schliessenTippen) {
                    Image(systemName: "xmark")
                        .font(Schrift.knopf.font)
                        .foregroundStyle(Farbe.text.wert)
                        .frame(width: Mass.tippMin, height: Mass.tippMin)
                        .contentShape(Circle())
                }
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Dreh beenden")
                .accessibilityIdentifier(Bedienkennung.film("schliessen"))
                Spacer(minLength: 0)
                if stand.modus == .schnitt, let sicherer {
                    FilmSichernKnopf(sicherer: sicherer)
                }
            }
        }
    }

    static func modusWort(_ modus: FilmModus) -> String {
        switch modus {
        case .dreh: return "Dreh"
        case .schnitt: return "Schnitt"
        }
    }

    // MARK: Info-Zone

    /// Der Name als eine Zeile, darunter klein das Wichtigste („0:12 · Take 3“), rechts der Pfeil. Aufgeklappt: die Details.
    private func infoZone(_ info: InfoZone) -> some View {
        VStack(alignment: .leading, spacing: Abstand.klein) {
            Taste(haptik: .leicht, stil: .zeile, aktion: aktionen.info) {
                HStack(alignment: .center, spacing: Abstand.normal) {
                    if let nummer = info.nummer {
                        Text(nummer)
                            .font(Schrift.beschriftung.font)
                            .foregroundStyle(Farbe.text.wert)
                            .padding(.horizontal, Abstand.mittel)
                            .padding(.vertical, Abstand.winzig)
                            .background(Farbe.fuellung.wert, in: Capsule())
                    }
                    VStack(alignment: .leading, spacing: Abstand.winzig) {
                        Text(info.name)
                            .font(Schrift.zeilenTitel.font)
                            .foregroundStyle(Farbe.text.wert)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        if let kurz = stand.infoKurz, !kurz.isEmpty {
                            Text(kurz)
                                .font(Schrift.beschriftung.font)
                                .foregroundStyle(Farbe.nebentext.wert)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: Abstand.mittel)
                    Image(systemName: stand.infoOffen ? "chevron.up" : "chevron.down")
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: Mass.tippMin)
                .contentShape(Rectangle())
            }
            .accessibilityHint(stand.infoOffen ? "Tippen klappt zu" : "Tippen zeigt mehr")
            .accessibilityIdentifier(Bedienkennung.film("info"))
            if stand.infoOffen {
                VStack(alignment: .leading, spacing: Abstand.klein) {
                    if let ueber = info.ueber {
                        Text([info.ueberNummer, ueber].compactMap { $0 }.joined(separator: " · "))
                            .font(Schrift.beschriftung.font)
                            .foregroundStyle(Farbe.nebentext.wert)
                    }
                    ForEach(Array(info.details.enumerated()), id: \.offset) { _, angabe in
                        Text(angabe.text)
                            .font(Schrift.chip.font)
                            .foregroundStyle(Farbe.text.wert)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !takes.isEmpty {
                        Taste(haptik: .leicht, stil: .zeile, aktion: { blatt = .takes }) {
                            HStack {
                                Text("Takes ansehen")
                                    .font(Schrift.chip.font)
                                    .foregroundStyle(Farbe.akzent.wert)
                                Image(systemName: "chevron.right")
                                    .font(Schrift.beschriftung.font)
                                    .foregroundStyle(Farbe.akzent.wert)
                            }
                            .frame(minHeight: Mass.tippMin)
                        }
                        .accessibilityIdentifier(Bedienkennung.film("takes"))
                    }
                }
                .transition(.opacity)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(Bedienkennung.film("info_offen"))
            }
        }
    }

    // MARK: Zonen mit Plan

    /// Bild, Griff, Text, Griff, Timeline; die Höhen kommen aus dem Kern (`FilmZonen`).
    private var zonen: some View {
        GeometryReader { geo in
            let mitText = stand.text != nil
            let griffe = CGFloat(mitText ? 2 : 1) * Mass.aufnahmeGriffLuecke
            let gesamt = Double(max(0, geo.size.height - griffe))
            let jetzt = hoehen(gesamt: gesamt, mitText: mitText)
            VStack(spacing: 0) {
                bildFlaeche
                    .frame(height: CGFloat(jetzt.bild))
                griff(.bildText, zonen: jetzt, mitText: mitText)
                if let text = stand.text {
                    let ueberstand = FilmZonen.tippUeberstand(
                        .textTimeline, mitText: mitText, tipp: Double(Mass.tippMin), luecke: Double(Mass.aufnahmeGriffLuecke))
                    textZone(text, untenFrei: CGFloat(ueberstand.oben))
                        .frame(height: CGFloat(jetzt.text))
                    griff(.textTimeline, zonen: jetzt, mitText: mitText)
                }
                timeline
                    .frame(height: CGFloat(jetzt.timeline))
            }
        }
    }

    /// Nachtrag FP2: so hoch steht das Bild im Dreh in diesem Platz (unter der Info-Zone, über der Leiste) – dieselbe Aufteilung wie
    /// `zonen` bzw. `ohnePlanFlaeche` mit `leisteUnten`, damit es beim Umschalten auf Schnitt nicht springt.
    private func drehBildHoehe(platz: CGFloat) -> CGFloat {
        let ueberLeiste = max(0, platz - Abstand.mittel - Mass.aufnahmeKnopf)
        if mitPlan {
            let mitText = stand.drehMitText
            let griffe = CGFloat(mitText ? 2 : 1) * Mass.aufnahmeGriffLuecke
            return CGFloat(hoehen(gesamt: Double(max(0, ueberLeiste - griffe)), mitText: mitText).bild)
        }
        var rest = ueberLeiste - Abstand.mittel - (Mass.knopfHoehe + Abstand.klein + Mass.filmLosTimeline)
        if stand.drehMitText { rest -= Mass.filmStichwortHoehe + Abstand.mittel }
        return max(0, rest)
    }

    /// Beim Ziehen die gezogenen Höhen, sonst die gemerkten, auf den jetzigen Platz gebracht (Nachtrag 3: ein Tipp, die Info-Zone
    /// oder eine neue Text-Zone werfen sie nicht um); ohne gemerkte die Anfangs-Höhen.
    private func hoehen(gesamt: Double, mitText: Bool) -> FilmZonen {
        guard let basis = gezogen ?? zonenGemerkt else { return FilmZonen.start(gesamt: gesamt, mitText: mitText) }
        if abs(basis.gesamt - gesamt) < 1, (basis.text > 0) == mitText {
            return basis
        }
        return basis.angepasst(gesamt: gesamt, mitText: mitText)
    }

    /// Ein Griff zwischen zwei Zonen: ein kleiner Strich, 44 pt Tippfläche. Ziehen verschiebt die Grenze und schiebt, wenn der
    /// Nachbar am kleinsten ist, den nächsten Griff mit (Nachtrag 1); zurückziehen stellt alles wieder her.
    private func griff(_ art: FilmZonen.Griff, zonen: FilmZonen, mitText: Bool) -> some View {
        // Auftrag WG: Der Griff über der Timeline ragt nur nach oben, damit die Kapitel-Zeile antippbar bleibt (Kern).
        let ueber = FilmZonen.tippUeberstand(
            art, mitText: mitText, tipp: Double(Mass.tippMin), luecke: Double(Mass.aufnahmeGriffLuecke))
        let oben = CGFloat(ueber.oben)
        let unten = CGFloat(ueber.unten)
        return Capsule()
            .fill(Farbe.nebentext.wert)
            .frame(width: Mass.aufnahmeGriffStrich.width, height: Mass.aufnahmeGriffStrich.height)
            .frame(maxWidth: .infinity)
            .frame(height: Mass.aufnahmeGriffLuecke)
            .padding(.top, oben)
            .padding(.bottom, unten)
            .contentShape(Rectangle())
            .padding(.top, -oben)
            .padding(.bottom, -unten)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { wert in
                        let beginn = zugBeginn ?? zonen
                        if zugBeginn == nil { zugBeginn = zonen }
                        gezogen = beginn.gezogen(art, um: Double(wert.translation.height), mitText: mitText)
                    }
                    .onEnded { _ in
                        if let gezogen { aktionen.hoehen(gezogen) }
                        zugBeginn = nil
                        gezogen = nil
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(art == .bildText ? "Grenze unter dem Bild" : "Grenze über der Timeline")
            .accessibilityHint("Hoch- oder runterwischen verschiebt die Grenze")
            .accessibilityAdjustableAction { richtung in
                let schritt = Double(Mass.aufnahmeGriffSchritt)
                switch richtung {
                case .increment: aktionen.hoehen(zonen.gezogen(art, um: schritt, mitText: mitText))
                case .decrement: aktionen.hoehen(zonen.gezogen(art, um: -schritt, mitText: mitText))
                @unknown default: break
                }
            }
            .accessibilityIdentifier(Bedienkennung.film("griff_" + String(art.rawValue)))
            .zIndex(1)
    }

    // MARK: Bild

    /// Das Bild: die Kamera, beim Ansehen der Film an derselben Stelle, ohne Aufnahme die gezeichnete Titelkarte.
    private var bildFlaeche: some View {
        ZStack {
            bildInhalt
                // RG3: Die Kennung nur am Bild, nicht an den Knöpfen darauf. An einem Behälter überschreibt sie die Kennungen aller
                // Kinder (Mac-Lauf: vorn/hinten, Kamera-Zeichen und Stichworte hießen „film_bild“, der Rundgang fand sie nicht).
                // Auftrag WG: Auch im Bild selbst liegen Teile mit eigener Kennung (Titelkarte): ein Behälter, vor_push prüft das.
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(Bedienkennung.film("bild"))
            bildEcken
        }
        .clipShape(Rundung.rund(Radius.kachelBild))
    }

    /// Was im Bild liegt, ohne die Knöpfe darauf (`bildEcken`).
    private var bildInhalt: some View {
        ZStack {
            switch stand.bild {
            case .kamera:
                kamera
                AufnahmeBildUeberlagerung(hilfen: bildHilfen, quelle: bildHilfenQuelle)
                    .allowsHitTesting(false)
            case .film:
                film ?? AnyView(AufnahmeBildPlatzhalter())
            case .titelkarte:
                if let karte = stand.titelkarte {
                    TitelkartenAnsicht(karte: karte)
                } else {
                    AufnahmeBildPlatzhalter()
                }
            case .filmFehlt(let buchstabe):
                ZStack {
                    Farbe.karte.wert
                    Text("Der Film von Kamera " + buchstabe.rawValue + " kommt noch. Der Ton läuft.")
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.text.wert)
                        .multilineTextAlignment(.center)
                        .padding(Abstand.rand)
                }
            }
        }
    }

    /// Was auf dem Bild liegt: oben links die Kamera-Wahl (nur bei mehreren) oder die laufende Zeit, oben rechts vorn/hinten, unten
    /// rechts das Kamera-Symbol, unten links ohne Plan der Stift; die Kamera startet: der Kreisel; ein Problem: Satz und Lösung.
    private var bildEcken: some View {
        ZStack {
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: Abstand.mittel) {
                    VStack(alignment: .leading, spacing: Abstand.klein) {
                        if stand.aufnahmeLaeuft { aufnahmeZeichen }
                        if !stand.kameraWahl.isEmpty { kameraPunkte }
                        ForEach(Array(stand.warnungen.enumerated()), id: \.offset) { _, warnung in
                            Text(warnung.satz)
                                .font(Schrift.beschriftung.font)
                                .foregroundStyle(Farbe.text.wert)
                                .padding(.horizontal, Abstand.mittel)
                                .padding(.vertical, Abstand.klein)
                                .background(Farbe.orange.wert.opacity(0.85), in: Capsule())
                                .accessibilityIdentifier(Bedienkennung.film("warnung"))
                        }
                    }
                    Spacer(minLength: 0)
                    if stand.bild == .kamera, let wenden = aktionen.wenden {
                        bildKnopf("arrow.triangle.2.circlepath.camera", vorlesen: "Kamera vorn oder hinten",
                                  stelle: "wenden", aktion: wenden)
                    }
                }
                Spacer(minLength: 0)
                HStack(alignment: .bottom) {
                    if !mitPlan, stand.modus == .dreh {
                        bildKnopf("list.bullet", vorlesen: "Stichworte", stelle: "stichworte") {
                            stichwortText = stichworte.joined(separator: "\n")
                            blatt = .stichworte
                        }
                    }
                    Spacer(minLength: 0)
                    if stand.bild == .kamera, let daten = kameraBlatt {
                        // Auftrag KE: das Kamera-Zeichen öffnet das Blatt (Nachtrag 2: unten rechts im Bild).
                        KameraBlattKnopf(
                            stand: daten.stand,
                            offen: Binding(get: { blattOffen }, set: { kameraBlattOffen = $0 }))
                    }
                }
            }
            .padding(Abstand.mittel)
            if stand.mitte == .kameraStartet || stand.mitte == .vorgemerkt {
                VStack(spacing: Abstand.mittel) {
                    ProgressView()
                        .tint(Farbe.text.wert)
                    Text(stand.mitte == .vorgemerkt ? "Kamera startet – die Aufnahme beginnt gleich" : "Kamera startet …")
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.text.wert)
                }
                .padding(Abstand.normal)
                .background(Farbe.hintergrund.wert.opacity(0.7), in: Rundung.rund(Radius.kachelBild))
                .accessibilityIdentifier(Bedienkennung.film("kamera_startet"))
            }
            if let problem = stand.problem {
                VStack {
                    Spacer(minLength: 0)
                    problemZeile(problem)
                }
                .padding(Abstand.mittel)
            }
        }
    }

    /// Nachtrag FP2: die laufende Zeit groß, aus zwei Metern lesbar (der Kern liefert sie, `aufnahmeZeit`).
    private var aufnahmeZeichen: some View {
        HStack(spacing: Abstand.mittel) {
            Circle()
                .fill(Farbe.rot.wert)
                .frame(width: Mass.filmAufnahmePunkt, height: Mass.filmAufnahmePunkt)
            Text(stand.aufnahmeZeit ?? "REC")
                .font(.system(size: Mass.filmAufnahmeZeit, weight: .bold).monospacedDigit())
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
        }
        .padding(.horizontal, Abstand.mittel)
        .padding(.vertical, Abstand.klein)
        .background(Farbe.hintergrund.wert.opacity(0.6), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(Bedienkennung.film("rec"))
    }

    /// Die Kamera-Wahl bei mehreren Kameras: Buchstabe und Farbpunkt.
    private var kameraPunkte: some View {
        HStack(spacing: Abstand.klein) {
            ForEach(stand.kameraWahl, id: \.buchstabe) { punkt in
                Taste(haptik: .auswahl, aktion: { aktionen.kameraWaehlen(punkt.buchstabe) }) {
                    HStack(spacing: Abstand.klein) {
                        Circle()
                            .fill(Self.punktFarbe(punkt.stand))
                            .frame(width: Mass.filmPunkt, height: Mass.filmPunkt)
                        Text(punkt.text)
                            .font(Schrift.beschriftung.font)
                            .foregroundStyle(Farbe.text.wert)
                    }
                    .padding(.horizontal, Abstand.mittel)
                    .frame(minHeight: Mass.tippMin)
                    .background(punkt.gewaehlt ? Farbe.daumen.wert : Farbe.hintergrund.wert.opacity(0.6), in: Capsule())
                }
                .accessibilityLabel("Kamera " + punkt.text)
                .accessibilityAddTraits(punkt.gewaehlt ? .isSelected : [])
                .accessibilityIdentifier(Bedienkennung.film("kamera_" + punkt.buchstabe.rawValue))
            }
        }
    }

    static func punktFarbe(_ stand: AufnahmeKameraStand) -> Color {
        switch stand {
        case .bereit: return StandFarbe.erledigt.wert
        case .nimmtAuf: return Farbe.rot.wert
        case .verbindet: return Farbe.orange.wert
        case .weg: return Farbe.nebentext.wert
        }
    }

    private func bildKnopf(_ symbol: String, vorlesen: String, stelle: String, aktion: @escaping () -> Void) -> some View {
        Taste(haptik: .leicht, aktion: aktion) {
            Image(systemName: symbol)
                .font(Schrift.knopf.font)
                .foregroundStyle(Farbe.text.wert)
                .frame(width: Mass.tippMin, height: Mass.tippMin)
                .background(Farbe.hintergrund.wert.opacity(0.6), in: Circle())
                .contentShape(Circle())
        }
        .accessibilityLabel(vorlesen)
        .accessibilityIdentifier(Bedienkennung.film(stelle))
    }

    /// Ein kurzer Satz und der Knopf, der es behebt.
    private func problemZeile(_ problem: FilmProblem) -> some View {
        HStack(spacing: Abstand.normal) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Farbe.orange.wert)
                .accessibilityHidden(true)
            Text(problem.satz)
                .font(Schrift.beschriftung.font)
                .foregroundStyle(Farbe.text.wert)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Abstand.mittel)
            Taste(haptik: .leicht, aktion: { aktionen.loesung(problem.loesung) }) {
                Text(problem.loesung.wort)
                    .font(Schrift.chip.font)
                    .foregroundStyle(Farbe.aufAkzent.wert)
                    .padding(.horizontal, Abstand.normal)
                    .frame(minHeight: Mass.tippMin)
                    .background(Farbe.akzent.wert, in: Capsule())
            }
            .accessibilityIdentifier(Bedienkennung.film("loesung"))
        }
        .padding(Abstand.normal)
        .background(Farbe.karte.wert, in: Rundung.rund(Radius.kachelBild))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.film("problem"))
    }

    // MARK: Text

    /// Der Text dicht unter dem Bild: der Satz, an dem die Stimme ist, groß; nach dem letzten Satz der Spanne die rote gestrichelte
    /// Linie ohne Wort. Unten rechts „Aa“ (Größe, Ablesen/Frei).
    /// - Parameter untenFrei: so weit ragt die Tippfläche des Griffs darunter in die Zone (Kern `FilmZonen.tippUeberstand`);
    ///   „Aa“ steht darüber. Auftrag AS (Rundgang Build 17, Fotos 037/040): Sonst lag die untere Hälfte von „Aa“ samt Mitte unter
    ///   dem Griff, und ein Tipp auf „Aa“ traf den Griff statt des Knopfs.
    private func textZone(_ text: FilmText, untenFrei: CGFloat = 0) -> some View {
        let groesse = Self.schriftGroessen[min(max(schriftStufe, 0), Self.schriftGroessen.count - 1)]
        return ZStack(alignment: .bottomTrailing) {
            ScrollViewReader { leser in
                ScrollView {
                    VStack(alignment: .leading, spacing: Abstand.mittel) {
                        ForEach(Array(text.zeilen.enumerated()), id: \.offset) { stelle, zeile in
                            Text(text.stichworte ? "• " + zeile : zeile)
                                .font(.system(size: stelle == text.aktiv ? groesse : groesse * 0.8,
                                              weight: stelle == text.aktiv ? .bold : .regular))
                                .foregroundStyle(stelle == text.aktiv || text.aktiv == nil ? Farbe.text.wert : Farbe.nebentext.wert)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .id(stelle)
                            if stelle == text.linieNach {
                                RoteLinie()
                                    .accessibilityLabel("Bis hier geht die Aufnahme")
                                    .accessibilityIdentifier(Bedienkennung.film("linie"))
                            }
                        }
                    }
                    .padding(.vertical, Abstand.mittel)
                    .padding(.trailing, Mass.tippMin)
                }
                .weicheKanten(.vertical)
                .onChange(of: text.aktiv) { _, neu in
                    guard let neu else { return }
                    Bewegung.mit(.wechsel) { leser.scrollTo(neu, anchor: .top) }
                }
            }
            Taste(haptik: .leicht, aktion: { blatt = .text }) {
                Text("Aa")
                    .font(Schrift.chip.font)
                    .foregroundStyle(Farbe.text.wert)
                    .frame(width: Mass.tippMin, height: Mass.tippMin)
                    .background(Farbe.fuellung.wert, in: Circle())
            }
            .accessibilityLabel("Text einstellen")
            .accessibilityIdentifier(Bedienkennung.film("aa"))
            .padding(.bottom, untenFrei)
        }
        // Auftrag WG (Rundgang Build 16): ohne `.contain` hieß „Aa“ wie seine Umgebung, „film_text“.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.film("text"))
    }

    // MARK: Timeline

    /// Auftrag FP2: eine Timeline für Dreh und Schnitt (`DrehTimeline`, aus den Bausteinen der Schnitt-Timeline).
    private var timeline: some View {
        DrehTimeline(reihe: stand.reihe, massstab: massstab, bildFilm: bildFilm, bilder: bilder,
                     zurueck: stand.aufnahmeLaeuft, aktionen: aktionen, zugVorgabe: zugVorgabe)
            .accessibilityIdentifier(Bedienkennung.film("timeline"))
    }

    // MARK: Ohne Plan

    /// Ohne Plan: keine leere Zone. Das große Bild, Stichworte nur, wenn es welche gibt, darunter die Reihe der Stücke mit „Neu“.
    private var ohnePlanFlaeche: some View {
        VStack(spacing: Abstand.mittel) {
            bildFlaeche
                .frame(maxHeight: .infinity)
            if let text = stand.text {
                textZone(text)
                    .frame(height: Mass.filmStichwortHoehe)
            }
            stueckReihe
        }
    }

    /// Ohne Plan: oben die Knöpfe am gewählten Stück (nur, was es sonst nirgends gibt: Umbenennen, Löschen), darunter die Timeline
    /// der Stücke mit „Neu“ am Ende (antippen wählt, gedrückt halten und ziehen verschiebt).
    private var stueckReihe: some View {
        VStack(spacing: Abstand.klein) {
            HStack(spacing: Abstand.mittel) {
                ForEach(stand.stueckKnoepfe, id: \.self) { knopf in
                    SymbolKnopf(symbol: Self.symbol(knopf), vorlesen: knopf.wort,
                                kennung: Bedienkennung.film("stueck_" + knopf.rawValue)) { stueckKnopf(knopf) }
                }
                Spacer(minLength: 0)
            }
            .frame(height: Mass.knopfHoehe)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(Bedienkennung.film("stueck_knoepfe"))
            DrehTimeline(reihe: stand.reihe, massstab: massstab, bildFilm: bildFilm, bilder: bilder, ziehbar: true,
                         zurueck: stand.aufnahmeLaeuft, aktionen: aktionen, zugVorgabe: zugVorgabe)
                .frame(height: Mass.filmLosTimeline)
                .accessibilityIdentifier(Bedienkennung.film("reihe"))
        }
    }

    /// Ein Knopf am gewählten Stück; „Umbenennen“ fragt erst nach dem Namen (Blatt), die anderen tut der Lauf.
    private func stueckKnopf(_ knopf: FilmStueckKnopf) {
        if knopf == .umbenennen {
            stueckName = stand.reihe.zeilen.first?.first(where: { $0.gewaehlt })?.name ?? ""
            blatt = .umbenennen
        } else {
            aktionen.stueckKnopf(knopf)
        }
    }

    static func symbol(_ knopf: FilmStueckKnopf) -> String {
        switch knopf {
        case .umbenennen: return "pencil"
        case .loeschen: return "trash"
        }
    }

    // MARK: Schnitt

    /// Im Schnitt: der Film an genau der Stelle des Zeigers, darunter die Timeline. Das Bearbeiten (Auftrag SN) kommt dazu.
    private var schnittFlaeche: some View {
        VStack(spacing: Abstand.mittel) {
            if let info = stand.info {
                Text(info.name)
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            bildFlaeche
                .frame(maxHeight: .infinity)
            if mitPlan {
                timeline
                    .frame(height: Mass.filmSchnittTimeline)
            } else {
                DrehTimeline(reihe: stand.reihe, massstab: massstab, bildFilm: bildFilm, bilder: bilder, aktionen: aktionen)
                    .frame(height: Mass.filmLosTimeline)
                    .accessibilityIdentifier(Bedienkennung.film("reihe"))
            }
        }
    }

    // MARK: Leiste unten

    /// Links Abspielen bzw. Nochmal, in der Mitte der große Knopf (Aufnahme, an derselben Stelle Stopp), rechts Nochmal bzw. Weiter.
    /// Im Schnitt die Werkzeuge, sobald es sie gibt.
    private var leisteUnten: some View {
        HStack(alignment: .center, spacing: Abstand.normal) {
            seitenKnopf(stand.leiste.links)
                .frame(maxWidth: .infinity, alignment: .leading)
            if stand.modus == .dreh {
                grosserKnopf
            }
            seitenKnopf(stand.leiste.rechts)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(minHeight: Mass.aufnahmeKnopf)
    }

    @ViewBuilder
    private func seitenKnopf(_ knopf: FilmKnopf?) -> some View {
        if let knopf {
            Taste(haptik: .leicht, aktion: { aktionen.knopf(knopf) }) {
                VStack(spacing: Abstand.winzig) {
                    Image(systemName: Self.symbol(knopf))
                        .font(Schrift.symbol.font)
                    Text(Self.wort(knopf))
                        .font(Schrift.beschriftung.font)
                }
                .foregroundStyle(Farbe.text.wert)
                .frame(minWidth: Mass.tippMin * 1.5, minHeight: Mass.tippMin)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier(Bedienkennung.film("knopf_" + knopf.rawValue))
        } else {
            Color.clear.frame(width: Mass.tippMin, height: Mass.tippMin)
        }
    }

    /// Der große Knopf: Aufnahme (roter Kreis), Stopp (rotes Quadrat) an derselben Stelle; startet die Kamera, dreht ein Kreisel um ihn
    /// und ein Tipp merkt die Aufnahme vor. Er ist nie tot.
    private var grosserKnopf: some View {
        Taste(haptik: .mittel, aktion: { aktionen.mitte(stand.mitte) }) {
            ZStack {
                Circle()
                    .strokeBorder(Farbe.text.wert, lineWidth: Mass.filmKnopfRand)
                switch stand.mitte {
                case .stopp:
                    Rundung.rund(Radius.plakette)
                        .fill(Farbe.rot.wert)
                        .frame(width: Mass.aufnahmePunkt * 0.8, height: Mass.aufnahmePunkt * 0.8)
                case .aufnahme, .kameraStartet, .vorgemerkt:
                    Circle()
                        .fill(Farbe.rot.wert.opacity(stand.mitte == .kameraStartet ? 0.5 : 1))
                        .padding(Mass.filmKnopfRand * 2)
                }
                if stand.mitte == .kameraStartet || stand.mitte == .vorgemerkt || wartet {
                    ProgressView()
                        .tint(Farbe.text.wert)
                }
            }
            .frame(width: Mass.aufnahmeKnopf, height: Mass.aufnahmeKnopf)
            .contentShape(Circle())
        }
        .accessibilityLabel(Self.mitteWort(stand.mitte))
        .accessibilityIdentifier(Bedienkennung.film("mitte_" + stand.mitte.rawValue))
    }

    static func mitteWort(_ mitte: FilmMitte) -> String {
        switch mitte {
        case .aufnahme: return "Aufnahme"
        case .kameraStartet: return "Aufnahme, sobald die Kamera bereit ist"
        case .vorgemerkt: return "Aufnahme vorgemerkt, tippen nimmt sie zurück"
        case .stopp: return "Stopp"
        }
    }

    static func wort(_ knopf: FilmKnopf) -> String {
        switch knopf {
        case .aufnahme: return "Aufnahme"
        case .stopp: return "Stopp"
        case .nochmal: return "Nochmal"
        case .weiter: return "Weiter"
        case .abspielen: return "Abspielen"
        case .anhalten: return "Anhalten"
        case .take: return "Take"
        case .uebergang: return "Übergang"
        case .bRoll: return "B-Roll"
        case .tempo: return "Tempo"
        }
    }

    static func symbol(_ knopf: FilmKnopf) -> String {
        switch knopf {
        case .aufnahme: return "record.circle"
        case .stopp: return "stop.fill"
        case .nochmal: return "arrow.counterclockwise"
        case .weiter: return "forward.end.fill"
        case .abspielen: return "play.fill"
        case .anhalten: return "pause.fill"
        case .take: return "rectangle.stack"
        case .uebergang: return "arrow.left.arrow.right"
        case .bRoll: return "film"
        case .tempo: return "speedometer"
        }
    }

    // MARK: Blätter

    @ViewBuilder
    private func blattInhalt(_ art: FilmBlatt) -> some View {
        switch art {
        case .text: textBlatt
        case .takes: takesBlatt
        case .stichworte: stichwortBlatt
        case .umbenennen: umbenennenBlatt
        }
    }

    /// „Aa“: Größe und Ablesen/Frei.
    private var textBlatt: some View {
        VStack(alignment: .leading, spacing: Abstand.rand) {
            Schalter(
                plaetze: DrehTextModus.allCases.map {
                    SchalterPlatz(PlanErstellen.modusWort($0), wert: $0, kennung: Bedienkennung.film("text_" + $0.rawValue))
                },
                gewaehlt: Binding(get: { textModus }, set: { aktionen.textModus($0) }))
            Schalter(
                plaetze: DrehSeite.schriftWorte.indices.map {
                    SchalterPlatz(DrehSeite.schriftWorte[$0], wert: $0, kennung: Bedienkennung.film("schrift_" + String($0)))
                },
                gewaehlt: Binding(get: { schriftStufe }, set: { aktionen.schrift($0) }))
        }
    }

    /// Die Takes des Bereichs am Zeiger, als Liste oder Raster mit Bildern.
    private var takesBlatt: some View {
        VStack(alignment: .leading, spacing: Abstand.rand) {
            Schalter(
                plaetze: [
                    SchalterPlatz("Liste", wert: FilmTakeForm.liste, symbol: "list.bullet", kennung: Bedienkennung.film("takes_liste")),
                    SchalterPlatz("Raster", wert: FilmTakeForm.raster, symbol: "square.grid.2x2", kennung: Bedienkennung.film("takes_raster")),
                ],
                gewaehlt: $takeForm)
            ScrollView {
                if takeForm == .liste {
                    VStack(spacing: 0) {
                        ForEach(takes) { zeile in
                            Taste(haptik: .leicht, stil: .zeile, aktion: { aktionen.take(zeile.id) }) {
                                HStack(spacing: Abstand.normal) {
                                    AufnahmeBildPlatzhalter()
                                        .frame(width: Mass.kennBild.width, height: Mass.kennBild.height)
                                        .clipShape(Rundung.rund(Radius.vorschau))
                                    Text(zeile.titel)
                                        .font(Schrift.zeilenTitel.font)
                                        .foregroundStyle(Farbe.text.wert)
                                    Spacer(minLength: Abstand.mittel)
                                    Text(zeile.dauer)
                                        .font(Schrift.beschriftung.font.monospacedDigit())
                                        .foregroundStyle(Farbe.nebentext.wert)
                                    if zeile.gut {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(StandFarbe.erledigt.wert)
                                            .accessibilityLabel("gut")
                                    }
                                }
                                .frame(minHeight: Mass.zeileMin)
                            }
                            .accessibilityIdentifier(Bedienkennung.film("take_zeile"))
                        }
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: Mass.filmTakeKachel), spacing: Abstand.mittel)],
                              spacing: Abstand.mittel) {
                        ForEach(takes) { zeile in
                            Taste(haptik: .leicht, aktion: { aktionen.take(zeile.id) }) {
                                VStack(alignment: .leading, spacing: Abstand.klein) {
                                    AufnahmeBildPlatzhalter()
                                        .aspectRatio(16.0 / 9.0, contentMode: .fit)
                                        .clipShape(Rundung.rund(Radius.kachelBild))
                                    Text(zeile.titel + " · " + zeile.dauer)
                                        .font(Schrift.beschriftung.font)
                                        .foregroundStyle(Farbe.text.wert)
                                }
                            }
                            .accessibilityIdentifier(Bedienkennung.film("take_kachel"))
                        }
                    }
                }
            }
        }
    }

    /// Ohne Plan: Stichworte (eine Zeile je Stichwort); mit ihnen erscheint die Text-Zone.
    private var stichwortBlatt: some View {
        VStack(alignment: .leading, spacing: Abstand.rand) {
            TextEditor(text: $stichwortText)
                .font(Schrift.text.font)
                .scrollContentBackground(.hidden)
                .padding(Abstand.mittel)
                .frame(minHeight: Mass.filmStichwortHoehe)
                .background(Farbe.fuellung.wert, in: Rundung.rund(Radius.kachelBild))
                .accessibilityIdentifier(Bedienkennung.film("stichworte_feld"))
            Knopf("Übernehmen", symbol: "checkmark") {
                aktionen.stichworte(stichwortText.components(separatedBy: .newlines))
                blatt = nil
            }
            .accessibilityIdentifier(Bedienkennung.film("stichworte_uebernehmen"))
        }
    }

    /// Auftrag FP2: der neue Name des gewählten Stücks (leer: bleibt, wie er war).
    private var umbenennenBlatt: some View {
        VStack(alignment: .leading, spacing: Abstand.rand) {
            TextField("Name", text: $stueckName)
                .font(Schrift.text.font)
                .submitLabel(.done)
                .padding(Abstand.mittel)
                .frame(minHeight: Mass.tippMin)
                .background(Farbe.fuellung.wert, in: Rundung.rund(Radius.kachelBild))
                .onSubmit { umbenennenUebernehmen() }
                .accessibilityIdentifier(Bedienkennung.film("umbenennen_feld"))
            Knopf("Übernehmen", symbol: "checkmark") { umbenennenUebernehmen() }
                .accessibilityIdentifier(Bedienkennung.film("umbenennen_uebernehmen"))
        }
    }

    private func umbenennenUebernehmen() {
        aktionen.umbenennen(stueckName)
        blatt = nil
    }
}

/// Die rote gestrichelte Linie ohne Wort: bis hier geht die Aufnahme.
struct RoteLinie: View {
    var body: some View {
        GeometryReader { geo in
            Path { weg in
                weg.move(to: CGPoint(x: 0, y: geo.size.height / 2))
                weg.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height / 2))
            }
            .stroke(Farbe.rot.wert, style: StrokeStyle(lineWidth: Mass.filmStrich, dash: [Mass.strich * 2, Mass.strichLuecke * 2]))
        }
        .frame(height: Mass.filmStrich * 2)
    }
}

/// Die gezeichnete Titelkarte, wenn am Zeiger noch keine Aufnahme liegt: Nummer, Titel, „noch nicht gedreht“ und ein ruhiges Motiv.
struct TitelkartenAnsicht: View {
    let karte: Titelkarte

    var body: some View {
        ZStack {
            Farbe.karte.wert
            Image(systemName: Self.symbol(karte.motiv))
                .resizable()
                .scaledToFit()
                .foregroundStyle(Farbe.vorschauFigur.wert)
                .frame(maxWidth: Mass.aufnahmeFigur * 0.6)
                .opacity(0.5)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Abstand.klein) {
                Spacer(minLength: 0)
                Text(karte.nummer)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                Text(karte.titel)
                    .font(Schrift.abschnitt.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(2)
                Text(karte.zeile)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.nebentext.wert)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Abstand.rand)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(Bedienkennung.film("titelkarte"))
    }

    static func symbol(_ motiv: TitelkartenMotiv) -> String {
        switch motiv {
        case .person: return "person.fill"
        case .bildschirm: return "display"
        case .strasse: return "tree.fill"
        case .zimmer: return "sofa.fill"
        }
    }
}

extension Mass {
    /// Auftrag FP: Maße der Film-Seite.
    static let filmSchalterBreite: CGFloat = 220
    static let filmPunkt: CGFloat = 8
    static let filmZeiger: CGFloat = 2
    static let filmStrich: CGFloat = 3
    static let filmZeileMin: CGFloat = 28
    /// Nachtrag FP2: die laufende Zeit im Bild, aus zwei Metern lesbar.
    static let filmAufnahmeZeit: CGFloat = 44
    static let filmAufnahmePunkt: CGFloat = 16
    /// Während der Aufnahme: Schalter und Auswahl ruhig zurückgenommen.
    static let filmZurueck: Double = 0.3
    /// Nachtrag FP2, ruhige Timeline: das Kapitel als schmale Zeile, die Abschnitte etwas kleiner als die Szenen.
    static let filmKapitelZeile: CGFloat = 18
    static let filmAbschnittAnteil: CGFloat = 0.6
    /// Offenes zart, Gedrehtes in Farbe (über dem Bild durchscheinend).
    static let filmOffenZart: Double = 0.18
    /// Auftrag SL: der gestrichelte Rand offener Stücke (Deckkraft auf `nebentext`), damit sie neben gedrehten klar zu sehen sind.
    static let filmOffenRand: Double = 0.8
    static let filmFarbeUeberBild: Double = 0.35
    /// Darunter steht im Stück nichts (nicht einmal die Nummer).
    static let filmNummerAb: CGFloat = 18
    /// Der Grund unter einer Beschriftung, damit Zeiger und Bild sie nie durchstreichen.
    static let filmSchildGrund: Double = 0.6
    static let filmGriffBreite: CGFloat = 6
    /// Ab dieser Breite steht im Stück der Name, sonst das Kürzel.
    static let filmNameAb: CGFloat = 72
    static let filmKnopfRand: CGFloat = 4
    static let filmStichwortHoehe: CGFloat = 120
    static let filmSchnittTimeline: CGFloat = 120
    /// Auftrag FP2: die Timeline der Stücke ohne Plan (so hoch wie die Bilder der Schnitt-Timeline).
    static let filmLosTimeline: CGFloat = 56
    /// Auftrag SL: „Neu“ am Ende der Reihe (so breit wie ein Stück, dessen Name gerade Platz hat).
    static let filmNeuBreite: CGFloat = 72
    static let filmTakeKachel: CGFloat = 140
    /// Höhe eines fest gezeichneten Blatts (Katalog).
    static let filmBlattHoehe: CGFloat = 420
}
