import SwiftUI
import UIKit
import DrehKern

// Auftrag DR: alles unter der Info-Zone (`plan/soll_dreh/soll_1`, `soll_2`, `soll_3`, `soll_5`). Mit Plan der Text: der Satz, der dran
// ist, groß und weiß, das andere ruhig, die rote Linie dort, wo die Aufnahme endet; zwei Finger machen ihn größer. Ohne Plan die
// Stichworte: antippen und schreiben, Return macht das nächste. Ein Tipp auf das Take-Feld zeigt hier die Takes.

/// Was unter der Info-Zone steht. Nur wenn sich davon etwas ändert, wird es neu gezeichnet.
struct DrehTextDaten: Equatable, Sendable {
    var text: FilmText?
    var stichworte: [String]
    var mitPlan: Bool
    var laeuft: Bool
    var takesOffen: Bool
    var takes: [DrehTakeZeile]
    var takeBilder: [String: SchnittBild]
    var hatBilder: Bool
    /// Der Faktor aus dem Kern (Schrift-Einstellung des iPhones).
    var faktor: Double
    /// Der Faktor, den man mit zwei Fingern einstellt.
    var eigener: Double
    var infoFaktor: Double
    var takeZeile: Double
    /// So groß ist der Platz für den Text.
    var breite: Double
    var hoehe: Double
}

struct DrehTextFeld: View, Equatable {
    let daten: DrehTextDaten
    let bilder: FilmBilder?
    let aktionen: FilmSeitenAktionen

    nonisolated static func == (links: DrehTextFeld, rechts: DrehTextFeld) -> Bool { links.daten == rechts.daten }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if daten.takesOffen {
                DrehTakeListe(takes: daten.takes, takeBilder: daten.takeBilder, bilder: bilder, hoehe: daten.takeZeile,
                              faktor: daten.infoFaktor, aktionen: aktionen)
                    .transition(.opacity)
            } else if !daten.mitPlan {
                StichwortFeld(stichworte: daten.stichworte, laeuft: daten.laeuft, faktor: daten.faktor, eigener: daten.eigener,
                              breite: daten.breite, hoehe: daten.hoehe, sichern: aktionen.stichworte, groesser: aktionen.textFaktor)
                    .transition(.opacity)
            } else if let text = daten.text {
                AbleseText(text: text, woerter: WortBreite(text.zeilen), laeuft: daten.laeuft, faktor: daten.faktor,
                           eigener: daten.eigener, breite: daten.breite, hoehe: daten.hoehe, groesser: aktionen.textFaktor)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Breite der Wörter

/// Auftrag DN: Kein Wort bricht mittendrin um. Die breitesten Wörter eines Texts, einmal herausgesucht; gemessen werden dann nur noch
/// sie, auch während zwei Finger die Größe ändern. Die Regel steht im Kern (`DrehText.passend`).
private struct WortBreite {
    private let breiteste: [String]

    init(_ zeilen: [String]) {
        let punkte = DrehAufteilung.textRuhig
        let sortiert = DrehText.woerter(zeilen)
            .map { wort in (wort: wort, breite: Self.breite(wort, punkte: punkte)) }
            .sorted { $0.breite > $1.breite }
        breiteste = sortiert.prefix(5).map { $0.wort }
    }

    /// Die gewünschte Größe oder die größte, in der jedes Wort in eine Zeile passt.
    func passend(_ gewuenscht: Double, breite: Double, stichworte: Bool) -> Double {
        DrehText.passend(gewuenscht, breite: breite, stichworte: stichworte) { punkte in
            breiteste.map { Self.breite($0, punkte: punkte) }.max() ?? 0
        }
    }

    /// Fett gemessen: So breit wird ein Wort höchstens (der Satz, der dran ist).
    private static func breite(_ wort: String, punkte: Double) -> Double {
        let schrift = Schrift.drehUI(punkte, .bold)
        return Double((wort as NSString).size(withAttributes: [.font: schrift]).width)
    }
}

// MARK: - Zwei Finger

/// Zwei Finger auf dem Text: größer oder kleiner. Während der Geste ändert sich nur der Text, gemerkt wird beim Loslassen.
private struct TextZiehen: ViewModifier {
    let eigener: Double
    @Binding var gezogen: Double?
    let fertig: (Double) -> Void

    func body(content: Content) -> some View {
        content
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { wert in
                        if gezogen == nil { BildZaehler.beginnt("Text größer") }
                        gezogen = FilmMerker.textGezogen(eigener, um: Double(wert.magnification))
                    }
                    .onEnded { wert in
                        BildZaehler.endet()
                        let neu = FilmMerker.textGezogen(eigener, um: Double(wert.magnification))
                        gezogen = neu
                        fertig(neu)
                    })
            // Gespeichert: ab jetzt gilt wieder der gemerkte Wert.
            .onChange(of: eigener) { gezogen = nil }
    }
}

// MARK: - Text

/// Der Text zum Ablesen (oder die Stichworte aus dem Plan).
private struct AbleseText: View {
    let text: FilmText
    let woerter: WortBreite
    let laeuft: Bool
    let faktor: Double
    let eigener: Double
    let breite: Double
    let hoehe: Double
    let groesser: (Double) -> Void

    @State private var gezogen: Double?

    /// Die Schrift einer Zeile in Punkten.
    private func punkte(dran: Bool, eigener: Double) -> Double {
        let soll = DrehText.sollSchrift(stichworte: text.stichworte, dran: dran, laeuft: laeuft)
        return woerter.passend(soll * faktor * eigener, breite: breite, stichworte: text.stichworte)
    }
    /// Die Zeile, die in Ruhe oben steht.
    private var oben: Int { DrehText.oben(text, davorPasst: DrehText.davorPasst(hoehe: hoehe, faktor: faktor)) }

    var body: some View {
        let gross = punkte(dran: true, eigener: gezogen ?? eigener)
        let ruhig = punkte(dran: false, eigener: gezogen ?? eigener)
        let abstand = gross / DrehAufteilung.textStichwort
        return ScrollViewReader { leser in
            ScrollView {
                // Der Abstand gehört zur Zeile (`DrehText`): Rollt sie nach oben, steht sie frei unter der Linie.
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(text.zeilen.enumerated()), id: \.offset) { stelle, zeile in
                        satz(zeile, stelle: stelle, punkte: stelle == text.aktiv ? gross : ruhig)
                            .padding(.top, CGFloat(DrehText.abstandDavor(stelle, in: text, oben: oben, faktor: abstand)))
                            .id(stelle)
                        if stelle == text.linieNach {
                            RoteLinie()
                                .padding(.top, Abstand.mittel)
                                .accessibilityLabel("Bis hier geht die Aufnahme")
                                .accessibilityIdentifier(Bedienkennung.film("linie"))
                        }
                    }
                }
                // So kommt auch der letzte Satz bis nach oben.
                .padding(.bottom, CGFloat(DrehText.untenFrei(hoehe: hoehe)))
            }
            .scrollIndicators(.hidden)
            .weicheKanten(.vertical, breite: CGFloat(DrehText.kante))
            .onAppear { zeigen(leser) }
            .onChange(of: Stelle(szene: text.szeneId, aktiv: text.aktiv, oben: oben, laeuft: laeuft,
                                 schrift: punkte(dran: true, eigener: eigener))) {
                Bewegung.mit(.wechsel) { zeigen(leser) }
            }
        }
        .modifier(TextZiehen(eigener: eigener, gezogen: $gezogen, fertig: groesser))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.film("text"))
    }

    private struct Stelle: Equatable {
        let szene: Kennung
        let aktiv: Int?
        let oben: Int
        let laeuft: Bool
        /// Mit anderer Schrift sind die Zeilen darüber anders hoch.
        let schrift: Double
    }

    /// Der Satz, der dran ist, steht oben; ist genug Platz, bleibt der davor noch zu sehen.
    private func zeigen(_ leser: ScrollViewProxy) {
        leser.scrollTo(oben, anchor: .top)
    }

    private func satz(_ zeile: String, stelle: Int, punkte: Double) -> some View {
        let dran = stelle == text.aktiv
        let soll = DrehText.sollSchrift(stichworte: text.stichworte, dran: dran, laeuft: laeuft)
        let farbe: Color
        if dran || text.aktiv == nil {
            farbe = Farbe.text.wert
        } else {
            farbe = Farbe.nebentext.wert.opacity(Self.ruhig)
        }
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            if text.stichworte { StichwortPunkt(faktor: punkte / soll) }
            Text(zeile)
                .font(Schrift.dreh(punkte, dran ? .bold : (text.stichworte ? .semibold : .regular)))
                .foregroundStyle(farbe)
                .lineSpacing(CGFloat(4 * punkte / soll))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Was nicht dran ist, tritt zurück.
    private static let ruhig = 0.65
}

/// Der Punkt vor einem Stichwort; dahinter beginnt das Wort.
private struct StichwortPunkt: View {
    let faktor: Double

    var body: some View {
        Text("•")
            .font(Schrift.dreh(DrehAufteilung.textStichwort * faktor, .bold))
            .foregroundStyle(Farbe.nebentext.wert)
            .frame(width: CGFloat(DrehText.einzugStichwort * faktor), alignment: .leading)
            .accessibilityHidden(true)
    }
}

/// Die rote gestrichelte Linie: bis hier geht die Aufnahme.
struct RoteLinie: View {
    var body: some View {
        GeometryReader { geo in
            Path { weg in
                weg.move(to: CGPoint(x: 0, y: geo.size.height / 2))
                weg.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height / 2))
            }
            .stroke(Farbe.rot.wert, style: StrokeStyle(lineWidth: 2, dash: [5, 5]))
        }
        .frame(height: 2)
        .accessibilityElement()
    }
}

// MARK: - Stichworte schreiben

/// Ohne Plan: Stichworte direkt antippen und schreiben. Return macht das nächste, Return in einer leeren Zeile beendet das Schreiben.
private struct StichwortFeld: View {
    let stichworte: [String]
    let laeuft: Bool
    let faktor: Double
    let eigener: Double
    let breite: Double
    let hoehe: Double
    let sichern: ([String]) -> Void
    let groesser: (Double) -> Void

    @State private var zeilen: [String] = []
    @State private var gezogen: Double?
    /// Wie hoch jede Zeile ist (ein langes Stichwort hat mehrere).
    @State private var hoehen: [Int: Double] = [:]
    @FocusState private var stelle: Int?

    var body: some View {
        let f = schriftFaktor
        let anzahl = laeuft ? stichworte.count : StichwortTippen.gezeigt(zeilen)
        let oben = obenSteht(anzahl: anzahl, f: f)
        return ScrollViewReader { leser in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(0..<anzahl), id: \.self) { nummer in
                        eintrag(nummer, f: f)
                            .onGeometryChange(for: Double.self) { Double($0.size.height) } action: { hoehen[nummer] = $0 }
                            .padding(.top, CGFloat(DrehText.abstandStichwort(nummer, oben: oben ?? 0, faktor: f)))
                            .id(nummer)
                    }
                }
                // Beim Schreiben kommt jede Zeile bis nach oben.
                .padding(.bottom, stelle == nil ? Abstand.gross : CGFloat(DrehText.untenFrei(hoehe: hoehe)))
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .weicheKanten(.vertical, breite: CGFloat(DrehText.kante))
            // Eine andere Zeile, die Tastatur, eine Zeile bricht um: Die Zeile mit der Schreibmarke bleibt ganz zu sehen.
            .onChange(of: Sicht(stelle: stelle, oben: oben, hoehe: hoehe)) { _, neu in
                guard let ziel = neu.oben else { return }
                Bewegung.mit(.wechsel) { leser.scrollTo(ziel, anchor: .top) }
            }
        }
        .modifier(TextZiehen(eigener: eigener, gezogen: $gezogen, fertig: groesser))
        .onAppear { zeilen = stichworte }
        .onChange(of: stichworte) { _, neu in
            if stelle == nil { zeilen = neu }
        }
        .onChange(of: stelle) { _, neu in
            guard let neu else {
                fertigSchreiben()
                return
            }
            // Beim Wechsel in eine andere Zeile bleibt keine leere zurück.
            let rest = StichwortTippen.ohneLeere(zeilen, stelle: neu)
            if rest.zeilen != zeilen { zeilen = rest.zeilen }
            if rest.stelle != neu { stelle = rest.stelle }
        }
        .onDisappear { fertigSchreiben() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.film("stichworte"))
    }

    private struct Sicht: Equatable {
        let stelle: Int?
        let oben: Int?
        let hoehe: Double
    }

    /// Wie viel größer als im Soll; höchstens so, dass das längste Wort in eine Zeile passt.
    private var schriftFaktor: Double {
        let soll = DrehAufteilung.textStichwort
        let woerter = WortBreite(laeuft ? stichworte : zeilen + [Self.leer])
        return woerter.passend(soll * faktor * (gezogen ?? eigener), breite: breite, stichworte: true) / soll
    }

    /// Die Zeile, die oben steht; nil, wenn das iPhone selbst der Schreibmarke folgt.
    private func obenSteht(anzahl: Int, f: Double) -> Int? {
        guard !laeuft, let stelle else { return 0 }
        let eine = DrehAufteilung.textStichwort * f * 1.2
        return DrehText.obenBeimSchreiben(stelle: stelle, hoehen: (0..<anzahl).map { hoehen[$0] ?? eine }, feld: hoehe, faktor: f)
    }

    @ViewBuilder
    private func eintrag(_ nummer: Int, f: Double) -> some View {
        if laeuft {
            reihe(stichworte.indices.contains(nummer) ? stichworte[nummer] : "", f: f)
        } else {
            schreibZeile(nummer, f: f)
        }
    }

    private func schrift(_ f: Double) -> Font { Schrift.dreh(DrehAufteilung.textStichwort * f, .semibold) }

    /// Punkt und Wort. Jede Zeile bekommt hier ihre Höhe, auch die zum Schreiben und die leere: So ist der Abstand überall gleich.
    private func reihe(_ wort: String, f: Double) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            StichwortPunkt(faktor: f)
            Text(wort)
                .font(schrift(f))
                .foregroundStyle(Farbe.text.wert)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static let leer = "Stichwort …"

    /// Eine Zeile zum Schreiben; höchstens eine ist leer („Stichwort …“). Das Feld liegt auf einer unsichtbaren Zeile mit demselben
    /// Wort: Ein leeres Feld ist sonst anders hoch als eines mit Text. Punkt und Feld beginnen beide an deren oberem Rand, nicht auf
    /// der Grundlinie: Ein leeres Feld meldet eine falsche, dann steht „Stichwort …“ eine halbe Zeile unter seinem Punkt.
    private func schreibZeile(_ nummer: Int, f: Double) -> some View {
        let wort = zeilen.indices.contains(nummer) ? zeilen[nummer] : ""
        return reihe(wort.isEmpty ? Self.leer : wort, f: f)
            .hidden()
            .overlay(alignment: .topLeading) {
                HStack(alignment: .top, spacing: 0) {
                    StichwortPunkt(faktor: f)
                        .opacity(nummer < zeilen.count ? 1 : 0)
                    TextField(
                        "Stichwort", text: zeile(nummer),
                        prompt: Text(Self.leer).foregroundStyle(Farbe.nebentext.wert.opacity(0.6)), axis: .vertical)
                        .font(schrift(f))
                        .foregroundStyle(Farbe.text.wert)
                        .tint(Farbe.text.wert)
                        .fixedSize(horizontal: false, vertical: true)
                        .focused($stelle, equals: nummer)
                        .accessibilityIdentifier(Bedienkennung.film("stichwort_" + String(nummer + 1)))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { stelle = nummer }
    }

    private func zeile(_ nummer: Int) -> Binding<String> {
        Binding(
            get: { zeilen.indices.contains(nummer) ? zeilen[nummer] : "" },
            set: { geschrieben(nummer, text: $0) })
    }

    private func geschrieben(_ nummer: Int, text: String) {
        let alt = zeilen.indices.contains(nummer) ? zeilen[nummer] : ""
        guard text != alt else { return }
        if alt.isEmpty, text.allSatisfy({ $0.isNewline }) {
            stelle = nil
            return
        }
        var bisher = zeilen
        while bisher.count <= nummer { bisher.append("") }
        let neu = StichwortTippen.getippt(bisher, stelle: nummer, text: text)
        zeilen = neu.zeilen
        if neu.stelle != nummer { stelle = neu.stelle }
    }

    private func fertigSchreiben() {
        let neu = StichwortTippen.fertig(zeilen)
        zeilen = neu
        if neu != stichworte { sichern(neu) }
    }
}

// MARK: - Takes

/// Die Takes an dieser Stelle, der neueste oben: antippen zeigt ihn im Bild, der Kreis nimmt ihn in den Film, zur Seite wischen löscht.
private struct DrehTakeListe: View {
    let takes: [DrehTakeZeile]
    let takeBilder: [String: SchnittBild]
    let bilder: FilmBilder?
    let hoehe: Double
    let faktor: Double
    let aktionen: FilmSeitenAktionen

    var body: some View {
        if takes.isEmpty {
            Text("Noch kein Take an dieser Stelle.")
                .font(Schrift.dreh(17 * faktor))
                .foregroundStyle(Farbe.nebentext.wert)
                .padding(.top, Abstand.normal)
                .accessibilityIdentifier(Bedienkennung.film("takes_leer"))
        } else {
            List {
                ForEach(takes) { take in
                    zeile(take)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            if take.waehlbar {
                                WischTaste(titel: "Löschen", symbol: "trash") { aktionen.takeLoeschen(take.id) }
                            }
                        }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.hidden)
            .onScrollPhaseChange { _, neu in
                if neu == .interacting { BildZaehler.beginnt("Take-Liste") } else if neu == .idle { BildZaehler.endet() }
            }
            .accessibilityIdentifier(Bedienkennung.film("take_liste"))
        }
    }

    private func zeile(_ take: DrehTakeZeile) -> some View {
        HStack(spacing: 0) {
            Taste(haptik: .leicht, stil: .zeile, aktion: { aktionen.take(take.id) }) {
                HStack(spacing: 14) {
                    FilmBildKachel(bild: takeBilder[take.id], bilder: bilder, kante: 180)
                        .frame(width: 60, height: 34)
                        .clipShape(Rundung.rund(Radius.kachelBild))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Abstand.winzig) {
                        Text(take.titel)
                            .font(Schrift.dreh(17 * faktor, .semibold))
                            .foregroundStyle(Farbe.text.wert)
                        HStack(spacing: 10) {
                            Text(take.dauer)
                                .font(Schrift.dreh(14 * faktor))
                                .foregroundStyle(Farbe.nebentext.wert)
                                .fixedSize()
                            if let hinweis = take.hinweis {
                                HStack(spacing: 6) {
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
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    if take.imFilm {
                        Text(DrehTakes.imFilmWort)
                            .font(Schrift.dreh(13 * faktor, .medium))
                            .foregroundStyle(Farbe.nebentext.wert)
                            .fixedSize()
                    }
                }
                .frame(maxWidth: .infinity, minHeight: CGFloat(hoehe), alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityElement(children: .combine)
            .accessibilityHint("Zeigt den Take im Bild")
            .accessibilityIdentifier(Bedienkennung.film("take_zeile"))
            if take.waehlbar { kreis(take) }
        }
        .overlay(alignment: .bottom) {
            Farbe.kartenKante.wert
                .frame(height: Mass.haarlinie)
                .padding(.leading, 74)
        }
    }

    /// Weiß mit Haken: im Film. Leer: antippen nimmt diesen Take.
    private func kreis(_ take: DrehTakeZeile) -> some View {
        Taste(haptik: take.imFilm ? nil : .auswahl, aktion: { aktionen.takeWaehlen(take.id) }) {
            ZStack {
                if take.imFilm {
                    Circle()
                        .fill(Farbe.akzent.wert)
                        .frame(width: 24, height: 24)
                    Image(systemName: "checkmark")
                        .font(Schrift.dreh(12, .bold))
                        .foregroundStyle(Farbe.aufAkzent.wert)
                } else {
                    Circle()
                        .strokeBorder(Farbe.nebentext.wert.opacity(0.6), lineWidth: 2)
                        .frame(width: 24, height: 24)
                }
            }
            // Sichtbar endet der Kreis 18 vom Rand der Karte, die Tippfläche ist 44 breit.
            .frame(width: Mass.tippMin, height: CGFloat(hoehe))
            .contentShape(Rectangle())
            .padding(.trailing, -Abstand.klein)
        }
        .accessibilityLabel(take.imFilm ? take.titel + " ist im Film" : take.titel + " in den Film nehmen")
        .accessibilityAddTraits(take.imFilm ? .isSelected : [])
        .accessibilityIdentifier(Bedienkennung.film("take_kreis"))
    }
}
