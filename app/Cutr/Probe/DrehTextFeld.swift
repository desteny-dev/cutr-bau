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
    /// Der Platz ist hoch genug, dass über dem Satz auch der davor steht.
    var hoch: Bool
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
                              sichern: aktionen.stichworte, groesser: aktionen.textFaktor)
                    .transition(.opacity)
            } else if let text = daten.text {
                AbleseText(text: text, laeuft: daten.laeuft, faktor: daten.faktor, eigener: daten.eigener, hoch: daten.hoch,
                           groesser: aktionen.textFaktor)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
    let laeuft: Bool
    let faktor: Double
    let eigener: Double
    let hoch: Bool
    let groesser: (Double) -> Void

    @State private var gezogen: Double?

    private var f: Double { faktor * (gezogen ?? eigener) }

    var body: some View {
        ScrollViewReader { leser in
            ScrollView {
                VStack(alignment: .leading, spacing: Abstand.mittel) {
                    ForEach(Array(text.zeilen.enumerated()), id: \.offset) { stelle, zeile in
                        satz(zeile, stelle: stelle)
                            .id(stelle)
                        if stelle == text.linieNach {
                            RoteLinie()
                                .padding(.bottom, 6)
                                .accessibilityLabel("Bis hier geht die Aufnahme")
                                .accessibilityIdentifier(Bedienkennung.film("linie"))
                        }
                    }
                }
                .padding(.top, Abstand.normal)
                // So kommt auch der letzte Satz bis nach oben.
                .padding(.bottom, Abstand.bereich)
            }
            .scrollIndicators(.hidden)
            .weicheKanten(.vertical, breite: Abstand.normal)
            .onAppear { zeigen(leser) }
            .onChange(of: Stelle(szene: text.szeneId, aktiv: text.aktiv, laeuft: laeuft)) {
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
        let laeuft: Bool
    }

    /// Der Satz, der dran ist, steht oben; ist genug Platz, bleibt der davor noch zu sehen.
    private func zeigen(_ leser: ScrollViewProxy) {
        guard let aktiv = text.aktiv else { return }
        leser.scrollTo(hoch ? max(0, aktiv - 1) : aktiv, anchor: .top)
    }

    private func satz(_ zeile: String, stelle: Int) -> some View {
        let dran = stelle == text.aktiv
        let punkte: Double
        if text.stichworte {
            punkte = DrehAufteilung.textStichwort
        } else if dran {
            punkte = laeuft ? DrehAufteilung.textAufnahme : DrehAufteilung.textJetzt
        } else {
            punkte = DrehAufteilung.textRuhig
        }
        let farbe: Color
        if dran || text.aktiv == nil {
            farbe = Farbe.text.wert
        } else {
            farbe = Farbe.nebentext.wert.opacity(Self.ruhig)
        }
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            if text.stichworte { StichwortPunkt(faktor: f) }
            Text(zeile)
                .font(Schrift.dreh(punkte * f, dran ? .bold : (text.stichworte ? .semibold : .regular)))
                .foregroundStyle(farbe)
                .lineSpacing(CGFloat(4 * f))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Was nicht dran ist, tritt zurück.
    private static let ruhig = 0.65
}

/// Der Punkt vor einem Stichwort; das Wort beginnt 20 Punkte weiter rechts.
private struct StichwortPunkt: View {
    let faktor: Double

    var body: some View {
        Text("•")
            .font(Schrift.dreh(DrehAufteilung.textStichwort * faktor, .bold))
            .foregroundStyle(Farbe.nebentext.wert)
            .frame(width: CGFloat(20 * faktor), alignment: .leading)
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
    let sichern: ([String]) -> Void
    let groesser: (Double) -> Void

    @State private var zeilen: [String] = []
    @State private var gezogen: Double?
    @FocusState private var stelle: Int?

    private var f: Double { faktor * (gezogen ?? eigener) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 9 * f) {
                if laeuft {
                    ForEach(Array(stichworte.enumerated()), id: \.offset) { _, wort in
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            StichwortPunkt(faktor: f)
                            Text(wort)
                                .font(schrift)
                                .foregroundStyle(Farbe.text.wert)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    ForEach(Array(0..<(zeilen.count + 1)), id: \.self) { nummer in schreibZeile(nummer) }
                }
            }
            .padding(.top, 18)
            .padding(.bottom, Abstand.gross)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .weicheKanten(.vertical, breite: Abstand.normal)
        .modifier(TextZiehen(eigener: eigener, gezogen: $gezogen, fertig: groesser))
        .onAppear { zeilen = stichworte }
        .onChange(of: stichworte) { _, neu in
            if stelle == nil { zeilen = neu }
        }
        .onChange(of: stelle) { _, neu in
            guard neu == nil else { return }
            fertigSchreiben()
        }
        .onDisappear { fertigSchreiben() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.film("stichworte"))
    }

    private var schrift: Font { Schrift.dreh(DrehAufteilung.textStichwort * f, .semibold) }

    /// Eine Zeile zum Schreiben; die letzte ist immer leer („Stichwort …“).
    private func schreibZeile(_ nummer: Int) -> some View {
        let leer = nummer >= zeilen.count
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            StichwortPunkt(faktor: f)
                .opacity(leer ? 0 : 1)
            TextField(
                "Stichwort", text: zeile(nummer),
                prompt: Text("Stichwort …").foregroundStyle(Farbe.nebentext.wert.opacity(0.6)), axis: .vertical)
                .font(schrift)
                .foregroundStyle(Farbe.text.wert)
                .tint(Farbe.text.wert)
                .focused($stelle, equals: nummer)
                .accessibilityIdentifier(Bedienkennung.film("stichwort_" + String(nummer + 1)))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                                .foregroundStyle(Farbe.orange.wert)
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
