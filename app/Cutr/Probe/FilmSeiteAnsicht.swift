import SwiftUI
import UIKit
import DrehKern

// Auftrag DR: die Dreh-Seite, genau nach `plan/soll_dreh/soll_1`, `soll_2`, `soll_3` und `soll_5`. Oben das Bild im Seitenverhältnis
// des Videos, darunter eine Karte mit Timeline, Info-Zone und Text, ganz unten die Leiste mit dem großen Knopf.
//
// Wo was steht, rechnet der Kern (`DrehAufteilung`, dort prüft ein Test, dass nichts überlappt); was gezeigt wird, kommt fertig als
// `FilmSeitenStand`. Diese Datei setzt nur zusammen. Jeder Teil ist eine eigene Ansicht mit eigenen Daten und wird nur neu gezeichnet,
// wenn sich seine Daten ändern: Eine Geste an der Timeline zeichnet nur die Timeline. Dieselbe Seite zeichnen App und Katalog.

/// Was die Seite auslöst. Alles macht der Lauf (`DrehLauf`), die Seite rechnet nichts.
struct FilmSeitenAktionen {
    var schliessen: () -> Void = {}
    var modus: (FilmModus) -> Void = { _ in }
    var knopf: (FilmKnopf) -> Void = { _ in }
    var mitte: (FilmMitte) -> Void = { _ in }
    var antippen: (Kennung) -> Void = { _ in }
    var strich: (SpannenStrich, Int) -> Void = { _, _ in }
    var zeiger: (Int) -> Void = { _ in }
    var neu: () -> Void = {}
    /// Vorn oder hinten; nil = geht jetzt nicht.
    var wenden: (() -> Void)? = nil
    /// Ein Griff ist losgelassen.
    var griffe: (DrehGriffe) -> Void = { _ in }
    /// Der Text ist mit zwei Fingern größer oder kleiner gemacht.
    var textFaktor: (Double) -> Void = { _ in }
    var bildHilfen: (Set<AufnahmeBildHilfe>) -> Void = { _ in }
    var kameraWaehlen: (KameraBuchstabe) -> Void = { _ in }
    var stichworte: ([String]) -> Void = { _ in }
    var loesung: (FilmLoesung) -> Void = { _ in }
    /// Ein Take der Liste: ansehen, in den Film nehmen, löschen.
    var take: (String) -> Void = { _ in }
    var takeWaehlen: (String) -> Void = { _ in }
    var takeLoeschen: (String) -> Void = { _ in }
    /// Zurück zum Live-Bild.
    var zurKamera: () -> Void = {}
    /// Während der Aufnahme eine Stelle merken.
    var fahne: () -> Void = {}
    /// Ohne Plan: der Name des Videos.
    var videoName: (String) -> Void = { _ in }
    var massstab: (SchnittMassstab) -> Void = { _ in }
    /// Ohne Plan: ein Stück ist gezogen und losgelassen, so viele ms weit.
    var verschieben: (Kennung, Int) -> Void = { _, _ in }
}

/// Der Bildschirm: Größe und was oben und unten frei bleibt. Der Katalog gibt damit auch iPhones vor, die er nicht hat.
struct DrehBildschirm: Hashable, Sendable {
    var breite: Double
    var hoehe: Double
    var obenFrei: Double
    var untenFrei: Double
}

struct FilmSeitenAnsicht: View {
    let stand: FilmSeitenStand
    let mitPlan: Bool
    /// Das Live-Bild und der Film: eigene Ansichten, die selbst auf ihre Quelle achten.
    let kamera: AnyView
    var film: AnyView? = nil
    /// Ohne Plan: die Stichworte des Stücks.
    var stichworte: [String] = []
    /// Start oder Stopp ist unterwegs.
    var wartet = false
    var takes: [DrehTakeZeile] = []
    /// Das Bild zu jedem Take der Liste (Kennung der Zeile).
    var takeBilder: [String: SchnittBild] = [:]
    var griffe = DrehGriffe()
    var textFaktor = 1.0
    /// Breite durch Höhe des Videos.
    var verhaeltnis = 16.0 / 9.0
    /// Wie lange die Aufnahme läuft (ms).
    var laufMs: () -> Int = { 0 }
    var kameraBlatt: KameraBlattDaten? = nil
    var bildHilfen: Set<AufnahmeBildHilfe> = []
    var bildHilfenQuelle: BildHilfenQuelle? = nil
    /// Die Schnitt-Fläche; nil = der Film am Zeiger und die Timeline (Katalog).
    var schnitt: AnyView? = nil
    var massstab = SchnittMassstab()
    var bildFilm: Film? = nil
    var bilder: FilmBilder? = nil
    var sicherer: FilmSicherer? = nil
    var aktionen = FilmSeitenAktionen()
    // Nur für die Bilder im Katalog:
    var takesOffenVorgabe = false
    var kameraBlattVorgabe: KameraGruppe? = nil
    var schliessenFrageVorgabe = false
    var zugVorgabe: StueckZug? = nil
    var bildschirmVorgabe: DrehBildschirm? = nil

    @Environment(\.dynamicTypeSize) private var schriftStufe
    @State private var takesSichtbar = false
    @State private var kameraBlattOffen = false
    @State private var kameraGruppe: KameraGruppe = .bild
    @State private var schliessenFrage = false
    @State private var tastatur = 0.0
    @State private var uebergaenge = 0
    /// Ein Griff wird gezogen: welcher, und die Aufteilung beim Anfassen.
    @State private var zug: GriffZug?
    /// Wo die Griffe gerade stehen, solange der Lauf sie noch nicht gemerkt hat.
    @State private var gezogen: DrehGriffe?

    private struct GriffZug {
        let griff: DrehGriff
        let aufteilung: DrehAufteilung
        let griffe: DrehGriffe
    }

    /// Ändert sich davon etwas, gleitet die Seite in den neuen Stand.
    private struct Lage: Hashable {
        let laeuft: Bool
        let takesOffen: Bool
        let tastatur: Double
        let neu: Bool
        let bild: FilmBild
        let modus: FilmModus
        let problem: Bool
    }

    private var laeuft: Bool { stand.aufnahmeLaeuft }
    private var takesOffen: Bool { (takesOffenVorgabe || takesSichtbar) && !laeuft && stand.modus == .dreh }
    private var blattOffen: Bool { kameraBlatt != nil && (kameraBlattVorgabe != nil || kameraBlattOffen) }
    private var frageSichtbar: Bool { schliessenFrageVorgabe || (schliessenFrage && laeuft) }

    var body: some View {
        GeometryReader { geo in
            let schirm = bildschirm(geo)
            flaeche(aufteilung(schirm), schirm: schirm)
                .frame(width: CGFloat(schirm.breite), height: CGFloat(schirm.hoehe), alignment: .topLeading)
                .offset(x: -geo.safeAreaInsets.leading, y: -geo.safeAreaInsets.top)
        }
        .ignoresSafeArea(.keyboard)
        .background(Farbe.hintergrund.wert.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(Werte.drehModus)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { nachricht in
            let rahmen = nachricht.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
            tastatur = Double(rahmen?.height ?? 0)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in tastatur = 0 }
        .onChange(of: griffe) { gezogen = nil }
        .onChange(of: laeuft, initial: true) { vorher, jetzt in
            kameraBlatt?.stand.aufnahmeSetzen(jetzt)
            guard vorher != jetzt else { return }
            takesSichtbar = false
            schliessenFrage = false
            BildZaehler.beginnt(jetzt ? "Übergang Aufnahme" : "Übergang Stopp")
            uebergaenge += 1
        }
        .onChange(of: kameraBlatt != nil) { kameraBlatt?.stand.aufnahmeSetzen(laeuft) }
        // Der Übergang beim Start und beim Stopp wird gemessen (`[bild]` im Protokoll).
        .task(id: uebergaenge) {
            guard uebergaenge > 0 else { return }
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            BildZaehler.endet()
        }
    }

    // MARK: Aufteilung

    private func bildschirm(_ geo: GeometryProxy) -> DrehBildschirm {
        if let bildschirmVorgabe { return bildschirmVorgabe }
        let frei = geo.safeAreaInsets
        return DrehBildschirm(
            breite: Double(geo.size.width + frei.leading + frei.trailing), hoehe: Double(geo.size.height + frei.top + frei.bottom),
            obenFrei: Double(frei.top), untenFrei: Double(frei.bottom))
    }

    private func aufteilung(_ schirm: DrehBildschirm) -> DrehAufteilung {
        let stufe = DynamicTypeSize.allCases.firstIndex(of: schriftStufe) ?? DrehAufteilung.normaleSchriftStufe
        return DrehAufteilung.rechnen(DrehAufteilungEingabe(
            breite: schirm.breite, hoehe: schirm.hoehe, obenFrei: schirm.obenFrei, untenFrei: schirm.untenFrei,
            schrift: DrehAufteilung.schriftFaktor(stufe: stufe), verhaeltnis: verhaeltnis, griffe: gezogen ?? griffe, mitPlan: mitPlan,
            laeuft: laeuft, hatNeu: !stand.neu.isEmpty, takesOffen: takesOffen, kameras: max(1, stand.kameraWahl.count),
            tastatur: stand.modus == .dreh ? tastatur : 0))
    }

    // MARK: Zusammensetzen

    private func flaeche(_ a: DrehAufteilung, schirm: DrehBildschirm) -> some View {
        ZStack(alignment: .topLeading) {
            if stand.modus == .schnitt, let schnitt {
                schnittFlaeche(schnitt, a, schirm: schirm)
            } else {
                drehFlaeche(a)
            }
            kopf(a)
            ueberlagerung(a, schirm: schirm)
            kennungen
        }
        .animation(Bewegung.wechsel.animation, value: Lage(
            laeuft: laeuft, takesOffen: takesOffen, tastatur: tastatur, neu: a.neuZeile != nil, bild: stand.bild, modus: stand.modus,
            problem: stand.problem != nil))
    }

    @ViewBuilder
    private func drehFlaeche(_ a: DrehAufteilung) -> some View {
        bildFlaeche(a)
        karteGrund(a)
        timelineFeld(a)
        infoKarte(a)
        Farbe.kartenKante.wert
            .frame(height: 1)
            .platz(a.trennung)
        textFeld(a)
            .platz(a.text, ausrichtung: .topLeading)
        griff(.bild, strich: a.griffBild, tipp: a.griffBildTipp, a)
        if let strich = a.griffTimeline, let tipp = a.griffTimelineTipp {
            griff(.timeline, strich: strich, tipp: tipp, a)
        }
        leiste(a)
    }

    /// Zurück und Dreh | Schnitt stehen im Dreh und im Schnitt an derselben Stelle; während der Aufnahme sind sie weg.
    @ViewBuilder
    private func kopf(_ a: DrehAufteilung) -> some View {
        if !laeuft {
            DrehKopf(modus: stand.modus, schalterFrei: stand.schalterFrei, plaetze: a.imBild, schliessen: schliessenTippen,
                     aktionen: aktionen)
                .transition(.opacity)
            if stand.modus == .schnitt, let sicherer, let platz = a.imBild.hilfen.first {
                FilmSichernKnopf(sicherer: sicherer)
                    .platz(platz)
                    .transition(.opacity)
            }
        }
    }

    private func bildFlaeche(_ a: DrehAufteilung) -> some View {
        DrehBildFlaeche(
            daten: DrehBildDaten(
                modus: stand.modus, bild: stand.bild, titelkarte: stand.titelkarte, ton: stand.reihe.tonAmZeiger, mitte: stand.mitte,
                laeuft: laeuft, problem: stand.problem, warnungen: stand.warnungen, kameraWahl: stand.kameraWahl, hilfen: bildHilfen,
                platz: a.bild, buehne: a.buehne, plaetze: a.imBild, blattOffen: blattOffen, hatFilm: film != nil,
                hatWerte: kameraBlatt != nil, seite: kameraBlatt?.seite, kannWenden: aktionen.wenden != nil),
            kamera: kamera, film: film, hilfenQuelle: bildHilfenQuelle, kameraBlatt: kameraBlatt, blattOffen: $kameraBlattOffen,
            laufMs: laufMs, schliessen: schliessenTippen, aktionen: aktionen)
            .equatable()
            .accessibilityHidden(tastatur > 0)
            .overlay(alignment: .topLeading) {
                // Beim Schreiben schließt ein Tipp aufs Bild die Tastatur.
                if tastatur > 0 {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { Self.tastaturWeg() }
                        .platz(a.buehne)
                        .accessibilityLabel("Schreiben beenden")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityIdentifier(Bedienkennung.film("schreiben_fertig"))
                }
            }
    }

    private static func tastaturWeg() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func karteGrund(_ a: DrehAufteilung) -> some View {
        Rundung.rund(Radius.drehBox)
            .fill(Farbe.karte.wert)
            .overlay(Rundung.rund(Radius.drehBox).strokeBorder(Farbe.kartenKante.wert, lineWidth: 1))
            .platz(a.karte)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func timelineFeld(_ a: DrehAufteilung) -> some View {
        if let platz = a.timeline {
            DrehTimelineFeld(
                daten: DrehTimelineDaten(
                    reihe: stand.reihe, massstab: massstab, bildFilm: bildFilm, hatBilder: bilder != nil, mitPlan: mitPlan,
                    laeuft: laeuft, zug: zugVorgabe),
                bilder: bilder, aktionen: aktionen)
                .equatable()
                .platz(platz)
                .transition(.opacity)
        }
    }

    private func infoKarte(_ a: DrehAufteilung) -> some View {
        DrehInfoKarte(
            daten: DrehInfoDaten(info: stand.info, ton: stand.reihe.tonAmZeiger, laeuft: laeuft, takesOffen: takesOffen,
                                 mitPlan: mitPlan, aufteilung: a),
            laufMs: laufMs, takesUmschalten: takesUmschalten, nameSetzen: aktionen.videoName)
            .equatable()
            .offset(y: CGFloat(DrehInfoDaten.oben(a)))
    }

    private func takesUmschalten() {
        Bewegung.mit(.wechsel) { takesSichtbar.toggle() }
    }

    private func textFeld(_ a: DrehAufteilung) -> some View {
        // Darüber passt noch der Satz davor, wenn drei große Zeilen Platz haben.
        let hoch = a.text.hoehe >= 5 * DrehAufteilung.textAufnahme * a.textFaktor
        return DrehTextFeld(
            daten: DrehTextDaten(
                text: stand.text, stichworte: stichworte, mitPlan: mitPlan, laeuft: laeuft, takesOffen: takesOffen,
                takes: takesOffen ? takes : [], takeBilder: takesOffen ? takeBilder : [:], hatBilder: bilder != nil,
                faktor: a.textFaktor, eigener: textFaktor, infoFaktor: a.infoFaktor, takeZeile: a.takeZeile, hoch: hoch),
            bilder: bilder, aktionen: aktionen)
            .equatable()
    }

    private func leiste(_ a: DrehAufteilung) -> some View {
        DrehLeisteAnsicht(
            daten: DrehLeisteDaten(
                links: stand.leiste.links, rechts: stand.leiste.rechts, mitte: stand.mitte, wartet: wartet, leiste: a.leiste,
                aufnahme: a.aufnahme, linksPlatz: a.leisteLinks, rechtsPlatz: a.leisteRechts, faktor: a.leisteFaktor),
            knopf: aktionen.knopf, mitte: aktionen.mitte)
            .equatable()
    }

    // MARK: Griffe

    /// Ein Strich, sichtbar 32 breit, zum Anfassen 120 × 44.
    private func griff(_ art: DrehGriff, strich: BildRechteck, tipp: BildRechteck, _ a: DrehAufteilung) -> some View {
        ZStack(alignment: .topLeading) {
            Capsule()
                .fill(Farbe.nebentext.wert.opacity(0.7))
                .platz(strich)
                .allowsHitTesting(false)
            Color.clear
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 1, coordinateSpace: .global)
                        .onChanged { wert in griffZiehen(art, um: Double(wert.translation.height), a) }
                        .onEnded { _ in griffLoslassen() })
                .accessibilityElement()
                .accessibilityLabel(art == .bild ? "Grenze unter dem Bild" : "Grenze über der Info-Zone")
                .accessibilityHint("Hoch- oder runterwischen verschiebt die Grenze")
                .accessibilityAdjustableAction { richtung in
                    let um: Double = richtung == .increment ? 24 : -24
                    aktionen.griffe(a.gezogen(art, um: um, griffe: gezogen ?? griffe))
                }
                .accessibilityIdentifier(Bedienkennung.film("griff_" + String(art.rawValue)))
                .platz(tipp)
        }
    }

    private func griffZiehen(_ art: DrehGriff, um: Double, _ a: DrehAufteilung) {
        let start: GriffZug
        if let zug, zug.griff == art {
            start = zug
        } else {
            start = GriffZug(griff: art, aufteilung: a, griffe: gezogen ?? griffe)
            zug = start
            Haptik.gib(.auswahl)
            BildZaehler.beginnt(art == .bild ? "Griff Bild" : "Griff Timeline")
        }
        gezogen = start.aufteilung.gezogen(art, um: um, griffe: start.griffe)
    }

    private func griffLoslassen() {
        BildZaehler.endet()
        zug = nil
        if let gezogen { aktionen.griffe(gezogen) }
    }

    // MARK: Schnitt

    /// Auftrag SN: die Schnitt-Fläche mit ihren eigenen Werkzeugen. Ihr Bild steht genau dort, wo im Dreh das Bild steht.
    private func schnittFlaeche(_ schnitt: AnyView, _ a: DrehAufteilung, schirm: DrehBildschirm) -> some View {
        let unten = schirm.hoehe - max(schirm.untenFrei, Double(Abstand.mittel))
        let platz = BildRechteck(x: a.buehne.x, y: a.buehne.y, breite: a.buehne.breite, hoehe: max(0, unten - a.buehne.y))
        return schnitt
            .environment(\.schnittPlatz, SchnittPlatz(
                bild: CGFloat(a.buehne.hoehe), luecke: CGFloat(a.karte.y - a.buehne.unten), griff: mitPlan))
            .platz(platz, ausrichtung: .top)
            .transition(.opacity)
    }

    // MARK: Darüber

    /// Das Kamera-Blatt (unten, die Kamera bleibt sichtbar), die Karte von „Film sichern“ und die Frage vor dem Schließen.
    @ViewBuilder
    private func ueberlagerung(_ a: DrehAufteilung, schirm: DrehBildschirm) -> some View {
        let oben = a.imBild.zurueck.unten + Double(Abstand.klein)
        let unten = schirm.hoehe - max(schirm.untenFrei, Double(Abstand.mittel))
        let frei = BildRechteck(x: Double(Abstand.rand), y: oben, breite: max(0, schirm.breite - 2 * Double(Abstand.rand)),
                                hoehe: max(0, unten - oben))
        if blattOffen, let daten = kameraBlatt {
            // Auftrag KE: Das Blatt liegt unten über Timeline und Text, ohne die Seite abzudunkeln (Ausnahme von Regel 8), weil jede
            // Änderung sofort im Bild zu sehen sein soll.
            KameraBlatt(
                daten: daten,
                gruppe: Binding(get: { kameraBlattVorgabe ?? kameraGruppe }, set: { kameraGruppe = $0 }),
                bildHilfen: Binding(get: { bildHilfen }, set: { aktionen.bildHilfen($0) }),
                schliessen: { Bewegung.mit(.ueberlagerung) { kameraBlattOffen = false } })
                .platz(frei, ausrichtung: .bottom)
                .transition(Bewegung.vonUnten)
        }
        if stand.modus == .schnitt, let sicherer, sicherer.stand != .bereit, !frageSichtbar {
            // Auftrag SI: Fertig und Fehler von „Film sichern“ ganz zu sehen, unter dem Knopf oben rechts.
            FilmSichernKarte(sicherer: sicherer)
                .platz(frei, ausrichtung: .top)
                .transition(.opacity)
        }
        if frageSichtbar {
            schliessenKarte
                .platz(frei, ausrichtung: .top)
                .transition(.opacity)
        }
    }

    /// Schließen während der Aufnahme fragt nach (ein versehentlicher Tipp beendet sie sonst).
    private func schliessenTippen() {
        if laeuft {
            Bewegung.mit(.ueberlagerung) { schliessenFrage = true }
        } else {
            aktionen.schliessen()
        }
    }

    private var schliessenKarte: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            VStack(alignment: .leading, spacing: Abstand.klein) {
                Text("Die Aufnahme läuft.")
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                Text("Sie wird gespeichert, dann schließt der Dreh.")
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.nebentext.wert)
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Abstand.mittel) {
                Taste(haptik: .leicht, aktion: { Bewegung.mit(.ueberlagerung) { schliessenFrage = false } }) {
                    Text("Weiter drehen")
                        .font(Schrift.chip.font)
                        .foregroundStyle(Farbe.text.wert)
                        .frame(maxWidth: .infinity, minHeight: Mass.tippMin)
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
                        .frame(maxWidth: .infinity, minHeight: Mass.tippMin)
                        .background(Farbe.akzent.wert, in: Capsule())
                }
                .accessibilityIdentifier(Bedienkennung.film("schliessen_ja"))
            }
            .minimumScaleFactor(0.7)
        }
        .padding(Abstand.rand)
        .background(Farbe.karte.wert, in: Rundung.rund(Radius.karte))
        .overlay(Rundung.rund(Radius.karte).strokeBorder(Farbe.kartenKante.wert, lineWidth: Mass.haarlinie))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.film("schliessen_frage"))
    }

    // MARK: Für den Rundgang-Test

    /// Unsichtbar: der Stand der Seite, der Stücke und der Textgröße in Worten, für VoiceOver und den Test am iPhone.
    private var kennungen: some View {
        HStack(spacing: 0) {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement()
                .accessibilityLabel("Stand")
                .accessibilityValue(stand.standWort)
                .accessibilityIdentifier(Bedienkennung.film("stand"))
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement()
                .accessibilityLabel("Stücke")
                .accessibilityValue(stand.reihe.stueckWort)
                .accessibilityIdentifier(Bedienkennung.film("reihe_stand"))
            // Zwei Finger auf dem Text gehen mit VoiceOver nicht: Hier stellt man die Größe mit einem Wisch ein.
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement()
                .accessibilityLabel("Textgröße")
                .accessibilityValue(String(Int((textFaktor * 100).rounded())) + " Prozent")
                .accessibilityAdjustableAction { richtung in
                    switch richtung {
                    case .increment: aktionen.textFaktor(FilmMerker.textGezogen(textFaktor, um: 1.1))
                    case .decrement: aktionen.textFaktor(FilmMerker.textGezogen(textFaktor, um: 1 / 1.1))
                    @unknown default: break
                    }
                }
                .accessibilityIdentifier(Bedienkennung.film("text_groesse"))
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Timeline

struct DrehTimelineDaten: Equatable {
    var reihe: FilmReihe
    var massstab: SchnittMassstab
    var bildFilm: Film?
    var hatBilder: Bool
    var mitPlan: Bool
    var laeuft: Bool
    var zug: StueckZug?
}

/// Die Timeline (`DrehTimeline`, dieselben Bausteine wie im Schnitt). Sie zeichnet nur neu, wenn sich an ihr etwas ändert.
struct DrehTimelineFeld: View, Equatable {
    let daten: DrehTimelineDaten
    let bilder: FilmBilder?
    let aktionen: FilmSeitenAktionen

    nonisolated static func == (links: DrehTimelineFeld, rechts: DrehTimelineFeld) -> Bool { links.daten == rechts.daten }

    var body: some View {
        if daten.mitPlan {
            DrehTimeline(reihe: daten.reihe, massstab: daten.massstab, bildFilm: daten.bildFilm, bilder: bilder,
                         zurueck: daten.laeuft, aktionen: aktionen, zugVorgabe: daten.zug)
                .accessibilityIdentifier(Bedienkennung.film("timeline"))
        } else {
            DrehTimeline(reihe: daten.reihe, massstab: daten.massstab, bildFilm: daten.bildFilm, bilder: bilder, ziehbar: true,
                         zurueck: daten.laeuft, aktionen: aktionen, zugVorgabe: daten.zug)
                .accessibilityIdentifier(Bedienkennung.film("reihe"))
        }
    }
}

// MARK: - Maße der Dreh-Timeline

extension Mass {
    static let filmZeileMin: CGFloat = 28
    /// Während der Aufnahme: die Auswahl ruhig zurückgenommen.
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
    /// Auftrag SL: „Neu“ am Ende der Reihe (so breit wie ein Stück, dessen Name gerade Platz hat).
    static let filmNeuBreite: CGFloat = 72
}
