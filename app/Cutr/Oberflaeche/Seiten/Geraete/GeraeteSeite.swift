import SwiftUI
import DrehKern

// Auftrag E05: die Seite „Geräte“. Regie: dieses iPhone und die gekoppelten Kameras (Buchstabe, Verbindung, Akku, Speicher),
// „Gerät koppeln“ mit dem 6-stelligen Code. Kamera: dieses iPhone mit Buchstabe und Stand, das Code-Feld und „Koppeln“.
// Die Seiten zeigen nur die Ansichten aus dem Kern (über `GeraeteDienst`); sie rechnen nichts.

/// Die Seite „Geräte“ der Regie (im Tab Dreh über den festen Knopf „Geräte“).
struct GeraeteSeite: View {
    let dienst: GeraeteDienst

    var body: some View {
        let ansicht = dienst.regieAnsicht
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                if let fehler = dienst.startFehler {
                    WarnZeile(fehler)
                        .padding(.horizontal, Abstand.rand)
                }
                if ansicht.stand == .koppelnLaeuft {
                    codeKarte(ansicht)
                }
                geraeteKarte(ansicht)
                if let hinweis = ansicht.hinweis {
                    WarnZeile(hinweis)
                        .padding(.horizontal, Abstand.rand)
                }
                TextVerweis(GeraeteSaetze.istKamera, kennung: Bedienkennung.geraete("rolle_kamera")) {
                    Task { await dienst.rolleWechseln(.kamera) }
                }
                .padding(.leading, Abstand.klein)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .weicheKanten(.bottom)
        .background(Farbe.hintergrund.wert)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if ansicht.stand == .koppelnLaeuft {
                fuss
            }
        }
        .navigationTitle(GeraeteSaetze.titel)
        .navigationBarTitleDisplayMode(.inline)
        .task { await dienst.starten() }
    }

    /// Der Code groß, darunter wie lange er noch gilt und was auf dem anderen iPhone zu tun ist.
    private func codeKarte(_ ansicht: GeraeteAnsicht) -> some View {
        Karte("Code") {
            KartenBlock {
                VStack(alignment: .leading, spacing: Abstand.mittel) {
                    Text(ansicht.codeText ?? "")
                        .font(Schrift.zahlGross.font)
                        .monospacedDigit()
                        .foregroundStyle(Farbe.text.wert)
                        .accessibilityLabel("Code " + (ansicht.codeText ?? ""))
                        .accessibilityIdentifier(Bedienkennung.geraete("code"))
                    if let rest = ansicht.codeRestSekunden {
                        Nebentext(GeraeteSaetze.restText(sekunden: rest))
                    }
                    Nebentext(GeraeteSaetze.codeAnleitung)
                }
            }
        }
    }

    /// Dieses iPhone und die Kameras; am Ende der Eingang „Gerät koppeln“ (solange kein Code offen ist).
    private func geraeteKarte(_ ansicht: GeraeteAnsicht) -> some View {
        Karte {
            ForEach(ansicht.zeilen, id: \.id) { zeile in
                GeraeteZeileAnsicht(zeile: zeile)
            }
            if ansicht.stand != .koppelnLaeuft {
                Eingang(GeraeteSaetze.geraetKoppeln, kennung: Bedienkennung.geraete("koppeln")) {
                    Task { await dienst.koppelnBeginnen() }
                }
                .padding(Abstand.rand)
            }
        }
    }

    /// Unten, solange ein Code offen ist: „Neuer Code“ und „Fertig“.
    private var fuss: some View {
        HStack(spacing: Abstand.mittel) {
            Knopf(GeraeteSaetze.neuerCode, art: .neben, kompakt: true) {
                Task { await dienst.koppelnBeginnen() }
            }
            .accessibilityIdentifier(Bedienkennung.geraete("neuer_code"))
            Knopf(GeraeteSaetze.fertig, kompakt: true) {
                Task { await dienst.koppelnBeenden() }
            }
            .accessibilityIdentifier(Bedienkennung.geraete("fertig"))
        }
        .padding(.horizontal, Abstand.seite)
        .padding(.top, Abstand.mittel)
        .padding(.bottom, Abstand.normal)
        .frame(maxWidth: .infinity)
        .background(Farbe.hintergrund.wert)
    }
}

/// Die Seite „Geräte“, wenn dieses iPhone Kamera ist: Vollbild, auch ohne Anmeldung (das Gerüst zeigt sie statt der App).
struct GeraeteKameraSeite: View {
    let dienst: GeraeteDienst
    @State private var code = ""

    var body: some View {
        let ansicht = dienst.kameraAnsicht
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                Text(GeraeteSaetze.istKamera)
                    .font(Schrift.grosserTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, Abstand.mittel)
                if let fehler = dienst.startFehler {
                    WarnZeile(fehler)
                        .padding(.horizontal, Abstand.rand)
                }
                Karte {
                    selbst(ansicht)
                }
                if ansicht.codeEingabe {
                    Karte(GeraeteSaetze.codeFeld) {
                        Eingabefeld(
                            "123456", text: $code, art: .ziffern, vorlesen: GeraeteSaetze.codeFeld,
                            kennung: Bedienkennung.geraete("code_feld"), fokussieren: false)
                    }
                }
                if let hinweis = ansicht.hinweis {
                    WarnZeile(hinweis)
                        .padding(.horizontal, Abstand.rand)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.bereich)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .background(Farbe.hintergrund.wert)
        .safeAreaInset(edge: .bottom, spacing: 0) { fuss(ansicht) }
        .onChange(of: ansicht.hinweis) { _, neu in
            if let neu { AccessibilityNotification.Announcement(neu).post() }
        }
        .task { await dienst.starten() }
    }

    /// Dieses iPhone: Buchstabe (sobald die Regie ihn gesagt hat), Stand, Akku und Speicher.
    private func selbst(_ ansicht: GeraeteKameraAnsicht) -> some View {
        Zeile(ansicht.name ?? GeraeteSaetze.dieses) {
            BuchstabenPunkt(buchstabe: ansicht.buchstabe, warnung: ansicht.stand == .getrennt)
        } unten: {
            VStack(alignment: .leading, spacing: Abstand.klein) {
                Text(ansicht.standText)
                    .font(Schrift.text.font)
                    .foregroundStyle(Farbe.text.wert)
                    .fixedSize(horizontal: false, vertical: true)
                FlowReihe(abstand: Abstand.normal) {
                    SymbolWert(symbol: "battery.75percent", wert: ansicht.akkuText, vorlesen: "Akku " + ansicht.akkuText)
                    SymbolWert(symbol: "internaldrive", wert: ansicht.speicherText,
                               vorlesen: "Speicher " + ansicht.speicherText)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(Bedienkennung.geraete("selbst"))
    }

    /// Unten: „Koppeln“, solange ein Code gebraucht wird; darunter der Wechsel zur Regie.
    private func fuss(_ ansicht: GeraeteKameraAnsicht) -> some View {
        VStack(spacing: Abstand.klein) {
            TextVerweis(GeraeteSaetze.istRegie, kennung: Bedienkennung.geraete("rolle_regie")) {
                Task { await dienst.rolleWechseln(.regie) }
            }
            if ansicht.codeEingabe {
                Knopf(GeraeteSaetze.koppeln) {
                    let eingabe = code
                    Task { await dienst.koppeln(code: eingabe) }
                }
                .accessibilityIdentifier(Bedienkennung.geraete("koppeln_kamera"))
            }
        }
        .padding(.horizontal, Abstand.seite)
        .padding(.top, Abstand.mittel)
        .padding(.bottom, Abstand.normal)
        .frame(maxWidth: .infinity)
        .background(Farbe.hintergrund.wert)
    }
}

/// Eine Zeile der Regie: Buchstabe (mit „!“ bei einer Warnung), Name, Gerät, Verbindung, Akku, Speicher und die Warnungen.
struct GeraeteZeileAnsicht: View {
    let zeile: GeraeteZeile

    var body: some View {
        Zeile(zeile.name) {
            BuchstabenPunkt(buchstabe: zeile.buchstabe, warnung: zeile.hatWarnung)
        } unten: {
            VStack(alignment: .leading, spacing: Abstand.klein) {
                Nebentext(zeile.geraetName)
                FlowReihe(abstand: Abstand.normal) {
                    SymbolWert(symbol: GeraeteZeileAnsicht.symbol(zeile.verbindung), wert: zeile.verbindungText,
                               vorlesen: zeile.verbindungText)
                    SymbolWert(symbol: "battery.75percent", wert: zeile.akkuText, vorlesen: "Akku " + zeile.akkuText)
                    SymbolWert(symbol: "internaldrive", wert: zeile.speicherText, vorlesen: "Speicher " + zeile.speicherText)
                }
                ForEach(zeile.warnungen.filter { $0.art != .verbindung }, id: \.self) { warnung in
                    WarnZeile(warnung.satz)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(zeile.vorlesen)
        .accessibilityIdentifier(Bedienkennung.geraete("zeile_" + zeile.buchstabe.rawValue))
    }

    /// Das Zeichen zur Verbindung (nur Darstellung; das Wort daneben sagt dasselbe).
    static func symbol(_ verbindung: GeraeteVerbindung) -> String {
        switch verbindung {
        case .regie: return "iphone"
        case .verbindet: return "ellipsis"
        case .verbunden: return "wifi"
        case .getrennt: return "wifi.slash"
        case .wiederDa: return "arrow.clockwise"
        }
    }
}

/// Der Buchstabe eines Geräts im runden Feld (wie in der Info der Aufnahme), mit „!“ auf der Ecke. Ohne Buchstabe ein iPhone.
struct BuchstabenPunkt: View {
    let buchstabe: KameraBuchstabe?
    let warnung: Bool

    var body: some View {
        Group {
            if let buchstabe {
                Text(buchstabe.rawValue)
                    .font(Schrift.beschriftung.font)
            } else {
                Image(systemName: "iphone")
                    .font(Schrift.beschriftung.font)
            }
        }
        .foregroundStyle(Farbe.text.wert)
        .frame(width: Mass.aufnahmePunkt, height: Mass.aufnahmePunkt)
        .background(Farbe.fuellung.wert, in: Circle())
        .overlay(alignment: .topTrailing) {
            if warnung {
                AufnahmeEckWarnung()
            }
        }
        .accessibilityHidden(true)
    }
}
