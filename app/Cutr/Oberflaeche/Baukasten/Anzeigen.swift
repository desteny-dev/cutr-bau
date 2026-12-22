import SwiftUI
import DrehKern

/// Symbol + Wert (z. B. ⏱ 6:40 · ▭ 16:9). Jedes Symbol hat einen Vorlese-Text.
struct SymbolWert: View {
    let symbol: String
    let wert: String
    /// Was VoiceOver vorliest, z. B. „Dauer 6 Minuten 40“.
    let vorlesen: String

    var body: some View {
        HStack(spacing: Abstand.klein) {
            Image(systemName: symbol)
            Text(wert)
        }
        .font(Schrift.nebentext.font)
        .foregroundStyle(Farbe.nebentext.wert)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(vorlesen)
    }
}

/// Werte nebeneinander in gleich breiten Spalten, jeder Wert links in seiner Spalte (D12, Rückmeldung 20.12.: „Geräte: Werte
/// übersichtlicher ausrichten, nicht verstreut“). Weil jede Zeile dieselbe Breite hat, stehen Verbindung, Akku und Speicher
/// aller Geräte genau untereinander. Passt ein Wert nicht in seine Spalte (kleines iPhone, große Schrift), stehen die Werte
/// untereinander, links bündig.
struct WerteSpalten: Layout {
    var abstand: CGFloat = Abstand.normal
    var zeilenAbstand: CGFloat = Abstand.klein

    private func spaltenBreite(_ breite: CGFloat, anzahl: Int) -> CGFloat {
        guard anzahl > 0 else { return 0 }
        return (breite - abstand * CGFloat(anzahl - 1)) / CGFloat(anzahl)
    }

    private func nebeneinander(_ subviews: Subviews, breite: CGFloat) -> Bool {
        let spalte = spaltenBreite(breite, anzahl: subviews.count)
        return subviews.allSatisfy { $0.sizeThatFits(.unspecified).width <= spalte }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let groessen = subviews.map { $0.sizeThatFits(.unspecified) }
        let breite = proposal.width ?? (groessen.map(\.width).max() ?? 0) * CGFloat(subviews.count)
        if nebeneinander(subviews, breite: breite) {
            return CGSize(width: breite, height: groessen.map(\.height).max() ?? 0)
        }
        let hoehe = groessen.reduce(CGFloat(0)) { $0 + $1.height } + zeilenAbstand * CGFloat(max(groessen.count - 1, 0))
        return CGSize(width: breite, height: hoehe)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if nebeneinander(subviews, breite: bounds.width) {
            let spalte = spaltenBreite(bounds.width, anzahl: subviews.count)
            for (stelle, kind) in subviews.enumerated() {
                let links = bounds.minX + CGFloat(stelle) * (spalte + abstand)
                kind.place(at: CGPoint(x: links, y: bounds.minY), anchor: .topLeading,
                           proposal: ProposedViewSize(width: spalte, height: nil))
            }
            return
        }
        var oben = bounds.minY
        for kind in subviews {
            let groesse = kind.sizeThatFits(.unspecified)
            kind.place(at: CGPoint(x: bounds.minX, y: oben), anchor: .topLeading,
                       proposal: ProposedViewSize(width: bounds.width, height: nil))
            oben += groesse.height + zeilenAbstand
        }
    }
}

/// Warn-Zeile: eine Zeile „was · warum · wie viel“. Das Zeichen ist orange, der Text bleibt in der Text-Farbe
/// (Orange als Schrift erreicht auf Weiß nur 2,2 : 1).
struct WarnZeile: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Farbe.orange.wert)
            Text(text)
                .foregroundStyle(Farbe.text.wert)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(Schrift.nebentext.font)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Warnung: \(text)")
    }
}

/// Folge-Plakette („D11“): 11 pt fett, Ecken 6, in der Farbe des Formats (Text in der Format-Farbe auf deren blasser Fläche,
/// Version 4). Ohne Format (Einzeln) grau. Der Text kommt aus dem Kern (`FolgeFarbe.plakette`).
struct FolgePlakette: View {
    let plakette: Plakette
    var farbe: FormatFarbe = .grau

    var body: some View {
        Text(plakette.text)
            .font(Schrift.plakette.font)
            .foregroundStyle(farbe.wert)
            .lineLimit(1)
            .padding(.horizontal, Mass.plaketteRandWaagrecht)
            .padding(.vertical, Mass.plaketteRandSenkrecht)
            .background(farbe.flaeche, in: RoundedRectangle(cornerRadius: Radius.plakette, style: .continuous))
            .accessibilityLabel("Folge \(plakette.text)")
    }
}

/// Das Format ausgeschrieben („60 Days“), in der Farbe des Formats auf seiner ruhigen Fläche – wie die Folge-Plakette, aber
/// ohne Kürzel (D12, Rückmeldung 20.12.: „Kürzel-Salat“; VORGABE v12 §1). Steht in Zeilen unter dem Titel; das
/// Kürzel („D13“) bleibt nur auf Vorschaubildern im Raster und in Dateinamen. Gleiche Farben wie `FolgePlakette`, darum gleicher
/// Kontrast.
struct FormatMarke: View {
    let name: String
    var farbe: FormatFarbe = .grau

    var body: some View {
        Text(name)
            .font(Schrift.plakette.font)
            .foregroundStyle(farbe.wert)
            .lineLimit(1)
            .padding(.horizontal, Mass.plaketteRandWaagrecht)
            .padding(.vertical, Mass.plaketteRandSenkrecht)
            .background(farbe.flaeche, in: RoundedRectangle(cornerRadius: Radius.plakette, style: .continuous))
            .accessibilityLabel("Format \(name)")
    }
}

/// Takt-Balken: ein Stück je Ziel, erledigte Stücke in der Format-Farbe, offene in der ruhigen Füllung.
/// Zahlen kommen aus dem Kern (`TaktZeile`).
struct TaktBalken: View {
    let erledigt: Int
    let ziel: Int
    let farbe: FormatFarbe

    init(zeile: TaktZeile, farbe: FormatFarbe) {
        self.erledigt = zeile.erledigt
        self.ziel = zeile.ziel
        self.farbe = farbe
    }

    var body: some View {
        HStack(spacing: Abstand.klein) {
            ForEach(0..<max(ziel, 1), id: \.self) { stelle in
                RoundedRectangle(cornerRadius: Radius.taktBalken, style: .continuous)
                    .fill(stelle < erledigt ? farbe.wert : Farbe.fuellung.wert)
                    .frame(height: Mass.taktBalken)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

/// Takt eines Formats als Teil einer Karte: kleines Titelbild des Formats, Name, rechts „2 / 3“, darunter der Takt-Balken.
/// Ist das Ziel erreicht, steht die Zahl im Akzent. Name, Zahlen und Text kommen aus dem Kern (`TaktZeile`).
struct TaktReihe: View {
    let zeile: TaktZeile
    let farbe: FormatFarbe
    /// Ohne Namen (`false`) zeigt die Reihe nur den Fortschritt: auf der Seite des Formats, wo der Name schon darüber steht.
    var mitName: Bool = true
    /// Mit Kugeln (D9, Rhythmus): statt „2 / 3“ und Balken eine Reihe Kugeln, erledigt gefüllt, offen leer (`TaktZeile.kugeln`).
    /// Hat der Kern keine Kugeln (Ziel 0 oder zu groß), bleibt es bei Zahl und Balken.
    var mitKugeln: Bool = false
    /// D12: So viele Plätze hat die Spalte der Kugeln (alle Reihen einer Karte gleich, aus dem Kern); 0 = so breit wie die Reihe.
    var kugelSpalten: Int = 0

    var body: some View {
        Group {
            if mitKugeln, let kugeln = zeile.kugeln {
                kugelReihe(kugeln)
            } else {
                zahlUndBalken
            }
        }
        .padding(Abstand.rand)
        .frame(maxWidth: .infinity, minHeight: Mass.zeileMin, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mitName ? "\(zeile.name), Takt \(zeile.erledigt) von \(zeile.ziel)" : "Takt \(zeile.erledigt) von \(zeile.ziel)")
    }

    @ViewBuilder
    private var titel: some View {
        if mitName {
            TitelBild(farbe: farbe, radius: Radius.vorschau)
                .frame(width: Mass.taktBild)
            Text(zeile.name)
                .font(Schrift.zeilenTitel.font)
                .foregroundStyle(Farbe.text.wert)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Name links, Kugeln rechts in der Spalte (D12: links bündig, die gefüllten zuerst); passt es nicht in eine Zeile, stehen die
    /// Kugeln unter dem Namen.
    private func kugelReihe(_ kugeln: [Bool]) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: Abstand.mittel) {
                titel
                Spacer(minLength: Abstand.mittel)
                kugelSpalte(kugeln)
            }
            VStack(alignment: .leading, spacing: Abstand.normal) {
                HStack(alignment: .center, spacing: Abstand.mittel) { titel }
                TaktKugeln(kugeln: kugeln, mehr: zeile.mehrAlsZiel, farbe: farbe)
            }
        }
    }

    /// Die Kugeln links in einer Spalte so breit wie `kugelSpalten` Kugeln: Darunter liegen unsichtbar so viele Plätze.
    private func kugelSpalte(_ kugeln: [Bool]) -> some View {
        ZStack(alignment: .leading) {
            TaktKugeln(kugeln: Array(repeating: false, count: kugelSpalten), mehr: 0, farbe: farbe)
                .hidden()
            TaktKugeln(kugeln: kugeln, mehr: zeile.mehrAlsZiel, farbe: farbe)
        }
    }

    private var zahlUndBalken: some View {
        let erreicht = zeile.erledigt >= zeile.ziel
        return VStack(alignment: .leading, spacing: Abstand.normal) {
            HStack(alignment: .center, spacing: Abstand.mittel) {
                if mitName {
                    TitelBild(farbe: farbe, radius: Radius.vorschau)
                        .frame(width: Mass.taktBild)
                    Text(zeile.name)
                        .font(Schrift.zeilenTitel.font)
                        .foregroundStyle(Farbe.text.wert)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: Abstand.mittel)
                Text(zeile.text)
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(erreicht ? Farbe.akzent.wert : Farbe.nebentext.wert)
                    .fixedSize()
            }
            TaktBalken(zeile: zeile, farbe: farbe)
        }
    }
}

/// Kugeln des Takts (D9): eine je Video des Ziels, erledigt gefüllt in der Format-Farbe, offen als leerer Ring derselben Farbe.
/// Über dem Ziel steht dahinter „+1“ im Akzent. Welche Kugel voll ist, sagt der Kern (`TaktZeile.kugeln`, `mehrAlsZiel`).
struct TaktKugeln: View {
    let kugeln: [Bool]
    let mehr: Int
    let farbe: FormatFarbe

    var body: some View {
        HStack(spacing: Abstand.mittel) {
            ForEach(Array(kugeln.enumerated()), id: \.offset) { _, voll in
                Group {
                    if voll {
                        Circle().fill(farbe.wert)
                    } else {
                        Circle().strokeBorder(farbe.wert, lineWidth: Mass.taktKugelRand)
                    }
                }
                .frame(width: Mass.taktKugel, height: Mass.taktKugel)
            }
            if mehr > 0 {
                Text("+" + String(mehr))
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.akzent.wert)
                    .fixedSize()
            }
        }
        .accessibilityHidden(true)
    }
}

extension Mass {
    /// Durchmesser einer Kugel im Takt (D9).
    static let taktKugel: CGFloat = 16
    /// Rand einer offenen Kugel.
    static let taktKugelRand: CGFloat = 2
}

/// Säulen: eine je Tag, die höchste füllt die Höhe, „heute“ steht im Akzent, über jeder Säule ihr Wert (Kurz-Format),
/// darunter der Wochentag. Höhen-Anteile und Texte kommen aus dem Kern (`AufrufeSaeule`). Beim Erscheinen wachsen die Säulen
/// (Bewegung `wachsen`); der Wert wächst mit.
struct Saeulen: View {
    let saeulen: [AufrufeSaeule]
    @Environment(\.ohneBewegung) private var ohneBewegung
    @State private var gewachsen = false

    init(_ saeulen: [AufrufeSaeule]) {
        self.saeulen = saeulen
    }

    var body: some View {
        let voll = gewachsen || ohneBewegung
        HStack(alignment: .bottom, spacing: Abstand.klein) {
            ForEach(Array(saeulen.enumerated()), id: \.offset) { stelle, saeule in
                VStack(spacing: Abstand.mittel) {
                    VStack(spacing: Abstand.klein) {
                        Text(saeule.aufrufeText)
                            .font(Schrift.beschriftung.font)
                            .foregroundStyle(saeule.istHeute ? Farbe.text.wert : Farbe.nebentext.wert)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        form
                            .fill(saeule.istHeute ? Farbe.akzent.wert : Farbe.balken.wert)
                            .frame(height: voll ? Self.hoehe(saeule) : Mass.saeuleMin)
                    }
                    .frame(height: Mass.saeulenHoehe + Mass.saeulenWertPlatz, alignment: .bottom)
                    .animation(ohneBewegung ? nil : Bewegung.wachsen.gestaffelt(stelle), value: gewachsen)
                    Text(saeule.wochentag)
                        .font(Schrift.nebentext.font)
                        .foregroundStyle(saeule.istHeute ? Farbe.text.wert : Farbe.nebentext.wert)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(saeule.wochentag), \(saeule.aufrufeText) Aufrufe")
            }
        }
        .onAppear { gewachsen = true }
    }

    private var form: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: Radius.saeule,
            bottomLeadingRadius: Radius.saeuleFuss,
            bottomTrailingRadius: Radius.saeuleFuss,
            topTrailingRadius: Radius.saeule,
            style: .continuous
        )
    }

    /// Höhe einer Säule in Punkten aus ihrem Anteil (0…1000) an der höchsten.
    private static func hoehe(_ saeule: AufrufeSaeule) -> CGFloat {
        let anteil = CGFloat(saeule.anteilPromille) / 1000
        return Mass.saeuleMin + (Mass.saeulenHoehe - Mass.saeuleMin) * anteil
    }
}

/// Das Bild eines Videos mit seinem Stand (ein Baustein, überall gleich, Version 3). Der Platz ist fest (`Mass.bildPlatz`),
/// das Bild sitzt mittig darin: Der Text daneben beginnt in jeder Zeile an derselben Stelle.
/// - Geplant: gestrichelter leerer Rahmen.
/// - Im Schnitt: gestrichelter Rahmen mit Schere.
/// - Fertig, noch nicht gepostet: leicht unscharf mit dem Pfeil nach oben (zum Posten bereit).
/// - Fertig, ein Post wartet: leicht unscharf mit Uhr.
/// - Online: das Vorschaubild, scharf.
/// Der Stand kommt aus dem Kern (`BildStand`); die Größe des Bilds je Bildformat aus `Mass.vorschau`.
struct StandFuellung: View {
    let stand: BildStand
    let bildformat: Bildformat
    /// Vorschaubild, wenn es eins gibt; sonst eine graue Fläche mit Figur.
    var vorschau: Image? = nil

    private var form: RoundedRectangle {
        RoundedRectangle(cornerRadius: Radius.vorschau, style: .continuous)
    }

    var body: some View {
        let groesse = Mass.vorschau(bildformat)
        ZStack {
            fuellung
                .frame(width: groesse.width, height: groesse.height)
                .clipShape(form)
            StandZeichen(stand: stand, platz: groesse)
        }
        .frame(width: Mass.bildPlatz.width, height: Mass.bildPlatz.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stand.wort)
    }

    @ViewBuilder
    private var fuellung: some View {
        switch stand {
        case .geplant, .imSchnitt:
            form.strokeBorder(
                Farbe.vorschauFigur.wert,
                style: StrokeStyle(lineWidth: Mass.gestrichelt, dash: [Mass.strich, Mass.strichLuecke])
            )
        case .fertig, .wartet:
            bild.blur(radius: Mass.unscharf)
        case .online:
            bild
        }
    }

    @ViewBuilder
    private var bild: some View {
        if let vorschau {
            vorschau
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                Farbe.vorschau.wert
                Image(systemName: "person.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Farbe.vorschauFigur.wert)
                    .padding(Abstand.mittel)
            }
        }
    }
}

/// Das Zeichen auf dem Bild, ein Satz für alle Stände (Version 4): immer eine volle Scheibe von 26 pt mit 2 pt Rand in der
/// Farbe der Karte und einem kräftigen Symbol (12 pt, fett), mittig auf dem Bild, in Hoch-, Quer- und Quadratformat gleich.
/// - Im Schnitt: Schere, Wartet: Uhr, beide auf der Scheibe in der Text-Farbe (neutral: „es läuft etwas“).
/// - Fertig, noch nicht gepostet: Pfeil nach oben auf der Scheibe im Akzent (die eine Stelle, die auf dich wartet).
/// - Geplant und Online tragen keins (Geplant ist der gestrichelte Rahmen, Online das scharfe Bild).
/// Reine Darstellung: Welcher Stand es ist, entscheidet der Kern.
struct StandZeichen: View {
    let stand: BildStand
    /// Durchmesser; kleinere Bilder (Raster mit drei Spalten) nehmen den kleineren Satz.
    var groesse: CGFloat = Mass.stempel
    /// Das Bild, auf dem das Zeichen sitzt. Mit Angabe richtet sich der Durchmesser nach der kürzeren Seite
    /// (`durchmesser(auf:)`), sodass die Scheibe nie den Rand berührt, im Hoch- und im Querformat.
    var platz: CGSize? = nil

    /// Der Durchmesser auf einem Bild dieser Größe: der Satz von 26 pt, höchstens die kürzere Seite
    /// abzüglich des Abstands (`Abstand.winzig`) links und rechts. Die einzige Rechnung dieser Art (Auftrag D4, Punkt 11).
    static func durchmesser(auf platz: CGSize, satz: CGFloat = Mass.stempel) -> CGFloat {
        let kurz = min(platz.width, platz.height)
        return max(0, min(satz, kurz - 2 * Abstand.winzig))
    }

    var body: some View {
        if let symbol = stand.zeichen {
            let gesamt = stand.zeichenAkzent
            let durchmesser = platz.map { Self.durchmesser(auf: $0, satz: groesse) } ?? groesse
            let anteil = durchmesser / Mass.stempel
            Image(systemName: symbol)
                .font(.system(size: Mass.stempelSymbol * anteil, weight: .heavy))
                .foregroundStyle(gesamt ? Farbe.aufAkzent.wert : Farbe.karte.wert)
                .frame(width: durchmesser - 2 * Mass.stempelRahmen * anteil, height: durchmesser - 2 * Mass.stempelRahmen * anteil)
                .background(gesamt ? Farbe.akzent.wert : Farbe.text.wert, in: Circle())
                .padding(Mass.stempelRahmen * anteil)
                .background(Farbe.karte.wert, in: Circle())
                .accessibilityHidden(true)
        }
    }
}

extension BildStand {
    /// Das Symbol auf der Scheibe: Schere (im Schnitt), Pfeil nach oben (fertig, nicht gepostet), Uhr (Post wartet); sonst keins.
    var zeichen: String? {
        switch self {
        case .geplant, .online: return nil
        case .imSchnitt: return "scissors"
        case .fertig: return "arrow.up"
        case .wartet: return "clock.fill"
        }
    }

    /// Steht die Scheibe im Akzent (nur „fertig, noch nicht gepostet“) oder neutral?
    var zeichenAkzent: Bool { self == .fertig }
}

/// Platzhalter für das Titelbild eines Videos oder Formats: eine Platte in der Format-Farbe mit der Figur. Echte Bilder gibt
/// es im Modell noch nicht (das Titelbild kommt später vom PC-Helfer); die Stelle ist fertig, das Bild tauscht nur den Inhalt.
struct TitelBild: View {
    let farbe: FormatFarbe
    var bildformat: Bildformat = .quer
    var radius: CGFloat = Radius.kachelBild
    /// Breite durch Höhe, wenn das Feld nicht dem Bildformat folgt (Raster mit festem Maß); nil = das des Bildformats.
    var seitenverhaeltnis: CGFloat? = nil

    var body: some View {
        ZStack {
            Farbe.vorschau.wert
            LinearGradient(
                colors: [farbe.wert.opacity(Self.deckungOben), farbe.wert.opacity(Self.deckungUnten)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "person.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(farbe.wert.opacity(Self.deckungFigur))
                .padding(.horizontal, Abstand.gross)
                .padding(.top, Abstand.normal)
                .padding(.bottom, -Abstand.normal)
        }
        .aspectRatio(seitenverhaeltnis ?? bildformat.seitenverhaeltnis, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }

    static let deckungOben: Double = 0.34
    static let deckungUnten: Double = 0.08
    static let deckungFigur: Double = 0.55
}

extension Bildformat {
    /// Breite durch Höhe des Bilds: quer 16 : 9, hoch 9 : 16, quadratisch 1 : 1.
    var seitenverhaeltnis: CGFloat {
        switch self {
        case .quer: return 16.0 / 9.0
        case .hoch: return 9.0 / 16.0
        case .quadratisch: return 1
        }
    }
}

/// Rückgängig-Hinweis: Kapsel unten mit dem, was geändert wurde, und „Rückgängig“. Verschwindet nach 5 s.
/// Bei großer Schrift steht „Rückgängig“ unter dem Text (Glas dann als Karte statt Kapsel).
struct RueckgaengigHinweis: View {
    let text: String
    let rueckgaengig: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Abstand.normal) {
                beschreibung
                Spacer(minLength: Abstand.mittel)
                knopf
            }
            .padding(.leading, Abstand.gross)
            .padding(.trailing, Abstand.rand)
            .padding(.vertical, Abstand.klein)
            .glassEffect(.regular, in: .capsule)

            VStack(alignment: .leading, spacing: Abstand.klein) {
                beschreibung
                knopf
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.rand)
            .padding(.vertical, Abstand.mittel)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.karte, style: .continuous))
        }
    }

    private var beschreibung: some View {
        Text(text)
            .font(Schrift.text.font)
            .foregroundStyle(Farbe.text.wert)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var knopf: some View {
        Taste(haptik: .leicht, aktion: rueckgaengig) {
            Text("Rückgängig")
                .font(Schrift.knopf.font)
                .foregroundStyle(Farbe.akzent.wert)
                .fixedSize()
                .frame(minWidth: Mass.tippMin, minHeight: Mass.tippMin)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier(Bedienkennung.rueckgaengig)
    }
}

/// Eine Änderung, die 5 s lang rückgängig gemacht werden kann.
struct RueckgaengigEintrag: Identifiable, Equatable {
    let id = UUID()
    let text: String

    static func == (links: RueckgaengigEintrag, rechts: RueckgaengigEintrag) -> Bool { links.id == rechts.id }
}

/// Legt den Rückgängig-Hinweis unten über die Seite, solange `aenderung` gesetzt ist; nach 5 s (Frist aus dem Kern) verschwindet er.
/// Er kommt von unten (Bewegung `ueberlagerung`) und meldet sich mit der Haptik `warnung`.
struct RueckgaengigUeberlagerung: ViewModifier {
    @Binding var aenderung: RueckgaengigEintrag?
    let rueckgaengig: (RueckgaengigEintrag) -> Void

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                ZStack {
                    if let laufend = aenderung {
                        RueckgaengigHinweis(text: laufend.text) {
                            rueckgaengig(laufend)
                            aenderung = nil
                        }
                        .padding(.horizontal, Abstand.seite)
                        .padding(.bottom, Abstand.mittel)
                        .transition(Bewegung.vonUnten)
                        .task(id: laufend.id) {
                            try? await Task.sleep(for: .milliseconds(TakeAbleitung.rueckgaengigFristMs))
                            if !Task.isCancelled, aenderung?.id == laufend.id {
                                aenderung = nil
                            }
                        }
                    }
                }
                .animation(Bewegung.ueberlagerung.animation, value: aenderung)
            }
            .onChange(of: aenderung) { _, neu in
                if neu != nil {
                    Haptik.gib(.warnung)
                }
            }
    }
}

extension View {
    func rueckgaengigHinweis(_ aenderung: Binding<RueckgaengigEintrag?>, rueckgaengig: @escaping (RueckgaengigEintrag) -> Void) -> some View {
        modifier(RueckgaengigUeberlagerung(aenderung: aenderung, rueckgaengig: rueckgaengig))
    }
}
