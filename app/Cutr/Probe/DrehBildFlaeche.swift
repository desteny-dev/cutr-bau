import SwiftUI
import DrehKern

// Auftrag DR: die Bild-Box der Dreh-Seite (`plan/soll_dreh/soll_1` und `soll_2`, `plan/skizzen_k13/05_wiedergabe.svg` und
// `06_titelkarte.svg`). Sie ist immer so breit wie die Seite; ist sie niedriger als das Bild, wird es oben und unten beschnitten. Steht
// der Zeiger auf Gedrehtem, zeigt sie den Film und die Kamera wird klein; liegt dort nichts, die Titelkarte. Jede Stelle kommt aus dem Kern (`DrehAufteilung`), hier wird nur gezeichnet.

/// Alles, was die Bild-Box zeigt. Nur wenn sich davon etwas ändert, wird sie neu gezeichnet.
struct DrehBildDaten: Equatable, Sendable {
    var modus: FilmModus
    var bild: FilmBild
    var titelkarte: Titelkarte?
    var ton: Int
    var mitte: FilmMitte
    var laeuft: Bool
    var problem: FilmProblem?
    var warnungen: [AufnahmeWarnung]
    var kameraWahl: [FilmKameraPunkt]
    var hilfen: Set<AufnahmeBildHilfe>
    /// Die Box, die man sieht.
    var platz: BildRechteck
    /// Das ganze Bild dahinter; was übersteht, schneidet die Box ab.
    var inhalt: BildRechteck
    var plaetze: DrehBildPlaetze
    var blattOffen: Bool
    var hatFilm: Bool
    var hatWerte: Bool
    var seite: KameraSeite?
    var kannWenden: Bool
}

struct DrehBildFlaeche: View, Equatable {
    let daten: DrehBildDaten
    let kamera: AnyView
    let film: AnyView?
    let hilfenQuelle: BildHilfenQuelle?
    let kameraBlatt: KameraBlattDaten?
    @Binding var blattOffen: Bool
    let laufMs: () -> Int
    let aktionen: FilmSeitenAktionen

    nonisolated static func == (links: DrehBildFlaeche, rechts: DrehBildFlaeche) -> Bool { links.daten == rechts.daten }

    private var live: Bool { daten.bild == .kamera }
    /// Der Film liegt hinter der Box wie das Live-Bild; Titelkarte und „Film fehlt“ stehen ganz darin.
    private var zeigtFilm: Bool { daten.bild == .kamera || daten.bild == .film }

    /// Die kleine Kamera oben rechts im Bild.
    private var klein: BildRechteck {
        BildRechteck(x: daten.platz.rechts - Self.kleinRand - Self.kleinBreite, y: daten.platz.y + Self.kleinRand,
                     breite: Self.kleinBreite, hoehe: Self.kleinHoehe)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            inhalt
            if live {
                AufnahmeBildUeberlagerung(hilfen: daten.hilfen, quelle: hilfenQuelle, inhalt: daten.inhalt)
                    .clipShape(Rundung.rund(Radius.drehBox))
                    .platz(daten.platz)
                    .allowsHitTesting(false)
            } else if daten.modus == .dreh {
                kleineKamera
                    .platz(klein)
                    .transition(.opacity)
            }
            bedienung
        }
    }

    // MARK: Inhalt

    /// Film oder Titelkarte und die Kamera. Die Kamera ist immer dieselbe Ansicht: Sie wird nur klein oder groß, so bleibt ihr Bild stehen.
    private var inhalt: some View {
        ZStack(alignment: .topLeading) {
            if !live {
                amZeiger
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .platz(daten.platz, inhalt: zeigtFilm ? daten.inhalt : daten.platz, rund: Radius.drehBox)
                    .transition(.opacity)
            }
            kamera
                .platz(live ? daten.platz : klein, inhalt: live ? daten.inhalt : klein, rund: live ? Radius.drehBox : Radius.pille)
        }
        // RG3/WG: die Kennung nur am Bild, nicht an den Knöpfen darauf, und als Behälter (vor_push prüft das).
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.film("bild"))
    }

    @ViewBuilder
    private var amZeiger: some View {
        switch daten.bild {
        case .kamera, .film:
            film ?? AnyView(AufnahmeBildPlatzhalter())
        case .titelkarte:
            if let karte = daten.titelkarte {
                TitelkartenAnsicht(karte: karte, ton: daten.ton)
            } else {
                AufnahmeBildPlatzhalter()
            }
        case .filmFehlt:
            ZStack {
                Farbe.karte.wert
                Text(daten.bild.satz ?? "")
                    .font(Schrift.dreh(14, .semibold))
                    .foregroundStyle(Farbe.text.wert)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Abstand.rand)
            }
        }
    }

    /// Der Rand und das Wort der kleinen Kamera; ein Tipp holt das Live-Bild zurück.
    private var kleineKamera: some View {
        Taste(haptik: .leicht, aktion: { aktionen.zurKamera() }) {
            ZStack(alignment: .bottom) {
                Rundung.rund(Radius.pille)
                    .strokeBorder(Farbe.text.wert.opacity(0.7), lineWidth: Self.kleinKante)
                HStack(spacing: Abstand.klein) {
                    Image(systemName: "video.fill")
                        .accessibilityHidden(true)
                    Text("Kamera")
                }
                .font(Schrift.dreh(12, .semibold))
                .foregroundStyle(Farbe.text.wert)
                .frame(width: Self.kleinBreite - 2 * Abstand.mittel, height: Self.kleinWort)
                .background(Farbe.hintergrund.wert.opacity(0.55), in: Capsule())
                .padding(.bottom, Abstand.mittel)
            }
            .contentShape(Rundung.rund(Radius.pille))
        }
        .accessibilityLabel("Kamera, zurück zum Live-Bild")
        .accessibilityIdentifier(Bedienkennung.film("kamera_klein"))
    }

    // MARK: Bedienung

    private var bedienung: some View {
        ZStack(alignment: .topLeading) {
            if daten.laeuft {
                Taste(haptik: .mittel, aktion: aktionen.fahne) { BildKreis(symbol: "flag") }
                    .accessibilityLabel("Stelle merken")
                    .accessibilityIdentifier(Bedienkennung.film("fahne"))
                    .platz(daten.plaetze.zurueck)
                    .transition(.opacity)
                roteZeit
                    .platz(daten.plaetze.zeit)
                    .transition(.opacity)
            }
            if !daten.warnungen.isEmpty { warnungen.platz(daten.plaetze.warnungen, ausrichtung: .topLeading) }
            if live, daten.problem == nil {
                BildBedienung(
                    kamera: kameraBlatt, blattOffen: $blattOffen, hilfen: daten.hilfen, hilfenSetzen: aktionen.bildHilfen,
                    wenden: daten.kameraWahl.isEmpty && !daten.laeuft ? aktionen.wenden : nil, laeuft: daten.laeuft,
                    plaetze: daten.plaetze)
                    .transition(.opacity)
            }
            if daten.problem == nil, !daten.blattOffen, !daten.kameraWahl.isEmpty, let platz = daten.plaetze.kameras {
                buchstaben.platz(platz)
            }
            if daten.mitte == .kameraStartet || daten.mitte == .vorgemerkt {
                kameraStartet.platz(daten.platz)
                    .allowsHitTesting(false)
            }
            if let problem = daten.problem {
                problemZeile(problem)
                    .padding(Abstand.mittel)
                    .platz(daten.platz, ausrichtung: .bottom)
                    .transition(.opacity)
            }
        }
    }

    /// Oben in der Mitte, statt des Schalters: Die Aufnahme läuft seit …
    private var roteZeit: some View {
        HStack(spacing: Abstand.normal) {
            Circle()
                .fill(Farbe.text.wert)
                .frame(width: 10, height: 10)
            DrehLaufZeit(ms: laufMs)
                .font(Schrift.dreh(17, .bold))
                .foregroundStyle(Farbe.text.wert)
        }
        .padding(.horizontal, Abstand.normal)
        .frame(minWidth: CGFloat(daten.plaetze.zeit.breite), minHeight: Mass.schalterHoehe)
        .background(Farbe.rot.wert, in: Capsule())
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(Bedienkennung.film("rec"))
    }

    private var warnungen: some View {
        VStack(alignment: .leading, spacing: Abstand.klein) {
            ForEach(Array(daten.warnungen.enumerated()), id: \.offset) { _, warnung in
                Text(warnung.satz)
                    .font(Schrift.dreh(13, .semibold))
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, Abstand.mittel)
                    .padding(.vertical, Abstand.klein)
                    .background(Farbe.orange.wert.opacity(0.85), in: Capsule())
                    .accessibilityIdentifier(Bedienkennung.film("warnung"))
            }
        }
        .allowsHitTesting(false)
    }

    /// Mehrere Kameras: ihre Buchstaben statt „Wenden“, jeder mit einem Punkt für seinen Stand.
    private var buchstaben: some View {
        HStack(spacing: 0) {
            ForEach(daten.kameraWahl, id: \.buchstabe) { punkt in
                Taste(haptik: .auswahl, aktion: { aktionen.kameraWaehlen(punkt.buchstabe) }) {
                    Text(punkt.text)
                        .font(Schrift.dreh(14, .bold))
                        .foregroundStyle(punkt.gewaehlt ? Farbe.aufAkzent.wert : Farbe.text.wert)
                        .frame(width: Mass.schalterHoehe, height: Mass.schalterHoehe)
                        .background(punkt.gewaehlt ? Farbe.akzent.wert : Color.clear, in: Circle())
                        .overlay(alignment: .bottomTrailing) {
                            Circle()
                                .fill(Self.punktFarbe(punkt.stand))
                                .frame(width: 9, height: 9)
                        }
                        .frame(maxWidth: .infinity, minHeight: Mass.tippMin)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Kamera " + punkt.text)
                .accessibilityAddTraits(punkt.gewaehlt ? .isSelected : [])
                .accessibilityIdentifier(Bedienkennung.film("kamera_" + punkt.buchstabe.rawValue))
            }
        }
        .padding(.horizontal, Abstand.winzig)
        .background(Farbe.karte.wert.opacity(BildKreis.glas), in: Capsule())
    }

    static func punktFarbe(_ stand: AufnahmeKameraStand) -> Color {
        switch stand {
        case .bereit: return DrehFarbe.gruen.wert
        case .nimmtAuf: return Farbe.rot.wert
        case .verbindet: return DrehFarbe.orange.wert
        case .weg: return Farbe.nebentext.wert
        }
    }

    private var kameraStartet: some View {
        HStack(spacing: Abstand.mittel) {
            ProgressView()
                .tint(Farbe.text.wert)
            Text(daten.mitte == .vorgemerkt ? "Kamera startet – die Aufnahme beginnt gleich" : "Kamera startet …")
                .font(Schrift.dreh(13, .semibold))
                .foregroundStyle(Farbe.text.wert)
        }
        .padding(.horizontal, Abstand.normal)
        .frame(minHeight: Mass.schalterHoehe)
        .background(Farbe.karte.wert.opacity(BildKreis.glas), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(Bedienkennung.film("kamera_startet"))
    }

    /// Ein kurzer Satz und der Knopf, der es behebt.
    private func problemZeile(_ problem: FilmProblem) -> some View {
        HStack(spacing: Abstand.normal) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(DrehFarbe.orange.wert)
                .accessibilityHidden(true)
            Text(problem.satz)
                .font(Schrift.dreh(14, .semibold))
                .foregroundStyle(Farbe.text.wert)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Taste(haptik: .leicht, aktion: { aktionen.loesung(problem.loesung) }) {
                Text(problem.loesung.wort)
                    .font(Schrift.dreh(15, .semibold))
                    .foregroundStyle(Farbe.aufAkzent.wert)
                    .padding(.horizontal, Abstand.normal)
                    .frame(minHeight: Mass.tippMin)
                    .background(Farbe.akzent.wert, in: Capsule())
            }
            .accessibilityIdentifier(Bedienkennung.film("loesung"))
        }
        .padding(Abstand.normal)
        .background(Farbe.karte.wert, in: Rundung.rund(Radius.pille))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.film("problem"))
    }

    private static let kleinRand = 12.0
    private static let kleinBreite = 88.0
    private static let kleinHoehe = 116.0
    private static let kleinWort: CGFloat = 22
    private static let kleinKante: CGFloat = 1.5
}

/// Zurück und der Schalter Dreh | Schnitt. Im Dreh und im Schnitt an derselben Stelle.
struct DrehKopf: View {
    let modus: FilmModus
    let schalterFrei: Bool
    let plaetze: DrehBildPlaetze
    let schliessen: () -> Void
    let aktionen: FilmSeitenAktionen

    var body: some View {
        ZStack(alignment: .topLeading) {
            Taste(haptik: .leicht, aktion: schliessen) { BildKreis(symbol: "chevron.left") }
                .accessibilityLabel("Dreh beenden")
                .accessibilityIdentifier(Bedienkennung.film("schliessen"))
                .platz(plaetze.zurueck)
            Schalter(
                plaetze: FilmModus.allCases.map { SchalterPlatz(Self.wort($0), wert: $0, kennung: Bedienkennung.film("modus_" + $0.rawValue)) },
                gewaehlt: Binding(get: { modus }, set: { if schalterFrei { aktionen.modus($0) } }))
                .dynamicTypeSize(.large)
                .background(Farbe.karte.wert.opacity(BildKreis.glas), in: Capsule().inset(by: Abstand.klein))
                .platz(plaetze.schalter)
        }
    }

    static func wort(_ modus: FilmModus) -> String {
        switch modus {
        case .dreh: return "Dreh"
        case .schnitt: return "Schnitt"
        }
    }
}

/// Ein runder Knopf im Bild: sichtbar 36, Tippfläche 44.
struct BildKreis: View {
    let symbol: String
    /// Eingeschaltet: weiß mit schwarzem Zeichen.
    var aktiv = false

    /// So dicht ist der dunkle Grund unter allem, was im Bild steht.
    static let glas = 0.72

    var body: some View {
        Image(systemName: symbol)
            .font(Schrift.dreh(17, .semibold))
            .foregroundStyle(aktiv ? Farbe.aufAkzent.wert : Farbe.text.wert)
            .frame(width: Mass.schalterHoehe, height: Mass.schalterHoehe)
            .background(aktiv ? Farbe.akzent.wert : Farbe.karte.wert.opacity(Self.glas), in: Circle())
            .frame(width: Mass.tippMin, height: Mass.tippMin)
            .contentShape(Rectangle())
    }
}

/// Die laufende Zeit. Nur diese Ansicht liest den Takt; alles andere bleibt stehen.
struct DrehLaufZeit: View {
    let ms: () -> Int

    var body: some View {
        Text(DauerText.uhr(sekunden: ms() / 1000))
            .monospacedDigit()
            .lineLimit(1)
    }
}

extension View {
    /// Stellt eine Ansicht genau an ihren Platz auf der Seite (Punkte ab der linken oberen Ecke des Bildschirms, aus dem Kern).
    func platz(_ r: BildRechteck, ausrichtung: Alignment = .center) -> some View {
        frame(width: CGFloat(r.breite), height: CGFloat(r.hoehe), alignment: ausrichtung)
            .offset(x: CGFloat(r.x), y: CGFloat(r.y))
    }

    /// Dasselbe, dazu mit runden Ecken abgeschnitten.
    func platz(_ r: BildRechteck, rund radius: CGFloat) -> some View {
        frame(width: CGFloat(r.breite), height: CGFloat(r.hoehe))
            .clipShape(Rundung.rund(radius))
            .offset(x: CGFloat(r.x), y: CGFloat(r.y))
    }

    /// Ein Bild, das größer sein darf als seine Box: Es liegt mittig dahinter und wird abgeschnitten, auch für Berührungen.
    func platz(_ box: BildRechteck, inhalt: BildRechteck, rund radius: CGFloat) -> some View {
        frame(width: CGFloat(inhalt.breite), height: CGFloat(inhalt.hoehe))
            .frame(width: CGFloat(box.breite), height: CGFloat(box.hoehe))
            .clipShape(Rundung.rund(radius))
            .contentShape(Rundung.rund(radius))
            .offset(x: CGFloat(box.x), y: CGFloat(box.y))
    }
}

extension Radius {
    /// Bild-Box und Karte der Dreh-Seite.
    static let drehBox: CGFloat = 30
}

// MARK: - Titelkarte

/// Am Zeiger liegt noch keine Aufnahme: ein ruhiges Strich-Bild, darunter Nummer, Titel und was hier entsteht.
struct TitelkartenAnsicht: View {
    let karte: Titelkarte
    var ton = 1

    var body: some View {
        GeometryReader { geo in
            // Auf einem niedrigen Bild (kleines iPhone, Griff nach oben) rückt alles zusammen, statt zu überlappen.
            let mass = min(1, geo.size.height / 238)
            VStack(spacing: Abstand.mittel * mass) {
                TitelkartenBild(motiv: karte.motiv)
                    .stroke(Farbe.text.wert.opacity(0.46), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .aspectRatio(TitelkartenBild.form, contentMode: .fit)
                    .frame(maxHeight: .infinity)
                    .accessibilityHidden(true)
                HStack(spacing: Abstand.mittel) {
                    Text(karte.nummer)
                        .font(Schrift.dreh(12.6, .bold))
                        .foregroundStyle(Farbe.text.wert)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(width: 30, height: 30)
                        .background(KapitelFarbe.fuellung(ton, prozent: 50), in: Circle())
                    Text(karte.titel)
                        .font(Schrift.dreh(24, .bold))
                        .foregroundStyle(Farbe.text.wert)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Text(karte.zeile)
                    .font(Schrift.dreh(14))
                    .foregroundStyle(Farbe.nebentext.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, Abstand.gross)
            // Oben und unten stehen Zurück und Schalter; der Text endet vor dem Rand.
            .padding(.top, Mass.tippMin + Abstand.mittel)
            .padding(.bottom, Abstand.gross * mass)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(LinearGradient(colors: [Farbe.vorschau.wert.opacity(0.8), Farbe.karte.wert], startPoint: .top, endPoint: .bottom))
        .background(Farbe.hintergrund.wert)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(Bedienkennung.film("titelkarte"))
    }
}

/// Das Strich-Bild der Titelkarte in einem Feld von 200 × 110.
struct TitelkartenBild: Shape {
    let motiv: TitelkartenMotiv

    static let form: CGFloat = 200.0 / 110.0

    func path(in rect: CGRect) -> Path {
        var p = Path()
        switch motiv {
        case .person: person(&p)
        case .bildschirm: bildschirm(&p)
        case .strasse: strasse(&p)
        case .zimmer: zimmer(&p)
        }
        let mass = min(rect.width / 200, rect.height / 110)
        let ruecken = CGAffineTransform(translationX: rect.midX - 100 * mass, y: rect.midY - 55 * mass).scaledBy(x: mass, y: mass)
        return p.applying(ruecken)
    }

    private func linie(_ p: inout Path, _ punkte: [(CGFloat, CGFloat)]) {
        p.addLines(punkte.map { CGPoint(x: $0.0, y: $0.1) })
    }

    private func kasten(_ p: inout Path, x: CGFloat, y: CGFloat, breite: CGFloat, hoehe: CGFloat, rund: CGFloat = 6) {
        p.addRoundedRect(in: CGRect(x: x, y: y, width: breite, height: hoehe), cornerSize: CGSize(width: rund, height: rund),
                         style: .continuous)
    }

    /// Kopf und Schultern, daneben zwei Bögen: jemand spricht.
    private func person(_ p: inout Path) {
        p.addEllipse(in: CGRect(x: 72, y: 6, width: 44, height: 44))
        p.move(to: CGPoint(x: 44, y: 108))
        p.addCurve(to: CGPoint(x: 144, y: 108), control1: CGPoint(x: 48, y: 48), control2: CGPoint(x: 140, y: 48))
        p.move(to: CGPoint(x: 134, y: 20))
        p.addQuadCurve(to: CGPoint(x: 134, y: 40), control: CGPoint(x: 142, y: 30))
        p.move(to: CGPoint(x: 146, y: 12))
        p.addQuadCurve(to: CGPoint(x: 146, y: 48), control: CGPoint(x: 160, y: 30))
    }

    /// Ein Bildschirm mit Fenster-Leiste und Zeiger.
    private func bildschirm(_ p: inout Path) {
        kasten(&p, x: 34, y: 6, breite: 132, hoehe: 78)
        linie(&p, [(34, 24), (166, 24)])
        linie(&p, [(100, 84), (100, 104)])
        linie(&p, [(72, 104), (128, 104)])
        linie(&p, [(92, 40), (92, 66), (99, 60), (110, 60), (92, 40)])
    }

    /// Eine Straße bis zum Horizont, links und rechts Bäume.
    private func strasse(_ p: inout Path) {
        linie(&p, [(10, 52), (190, 52)])
        linie(&p, [(92, 52), (54, 108)])
        linie(&p, [(108, 52), (146, 108)])
        linie(&p, [(100, 62), (100, 72)])
        linie(&p, [(100, 86), (100, 102)])
        p.addEllipse(in: CGRect(x: 24, y: 8, width: 28, height: 30))
        linie(&p, [(38, 38), (38, 52)])
        p.addEllipse(in: CGRect(x: 152, y: 14, width: 24, height: 26))
        linie(&p, [(164, 40), (164, 52)])
    }

    /// Ein Fenster, eine Lampe und ein Sofa.
    private func zimmer(_ p: inout Path) {
        kasten(&p, x: 78, y: 4, breite: 50, hoehe: 38, rund: 4)
        linie(&p, [(103, 4), (103, 42)])
        linie(&p, [(78, 23), (128, 23)])
        kasten(&p, x: 58, y: 58, breite: 90, hoehe: 24, rund: 8)
        kasten(&p, x: 46, y: 74, breite: 114, hoehe: 24, rund: 8)
        linie(&p, [(56, 98), (56, 106)])
        linie(&p, [(150, 98), (150, 106)])
        linie(&p, [(20, 34), (28, 16), (40, 16), (48, 34), (20, 34)])
        linie(&p, [(34, 34), (34, 106)])
        linie(&p, [(24, 106), (44, 106)])
    }
}
