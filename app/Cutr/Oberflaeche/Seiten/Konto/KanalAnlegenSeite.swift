import SwiftUI
import DrehKern

/// Seite „Kanal hinzufügen“ (Auftrag D4, Punkt 4; vorher ein Blatt): oben der Kreis des Kanals (der erste Buchstabe des Namens,
/// wie im Tab Kanal), darunter der Name, die Plattformen (Mehrfachwahl, eine Reihe gleich großer Kacheln mit Zeichen und Name) und die ersten Formate (Name, Kürzel, die Farbe der Reihe
/// nach). Der Hauptknopf legt den Kanal an (Schritt des Kerns über den Abgleich, auch ohne Netz), wählt ihn und legt die Formate an,
/// deren Name ausgefüllt ist. Gilt die Eingabe nicht, stehen die Sätze des Kerns unter den Karten und die Eingabe bleibt.
/// Ist der Kanal schon angelegt und ein Format nicht, bleiben nur die Formate stehen, die noch fehlen (der Kanal wird nicht doppelt angelegt).
/// Ein eigenes Bild für den Kanal gibt es noch nicht: Die Daten haben dafür kein Feld (offen im Bericht).
struct KanalAnlegenSeite: View {
    @Environment(AppZustand.self) private var zustand
    @Environment(\.dismiss) private var zurueck
    @State private var name = ""
    @State private var gewaehlt: Set<Plattform> = []
    @State private var formate: [FormatEingabe] = [FormatEingabe()]
    @State private var saetze: [String] = []
    @State private var laeuft = false
    @State private var kanalAngelegt = false

    /// Eine Zeile bei „Erste Formate“.
    struct FormatEingabe: Hashable {
        var name = ""
        var kuerzel = ""
    }

    /// `anfangSaetze`: Sätze, die schon beim Erscheinen dastehen (für den Katalog: der Zustand „Eingabe gilt nicht“).
    /// `anfangName`, `anfangPlattformen`, `anfangFormate`: eine ausgefüllte Seite (für die Bilder).
    init(
        anfangSaetze: [String] = [], anfangName: String = "", anfangPlattformen: Set<Plattform> = [],
        anfangFormate: [FormatEingabe] = [FormatEingabe()]
    ) {
        _saetze = State(initialValue: anfangSaetze)
        _name = State(initialValue: anfangName)
        _gewaehlt = State(initialValue: anfangPlattformen)
        _formate = State(initialValue: anfangFormate)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.box) {
                kreis
                Karte("Name des Kanals") {
                    Eingabefeld(
                        "Nathan", text: $name, art: .name, vorlesen: "Name des Kanals",
                        kennung: Bedienkennung.kanalName, fokussieren: !kanalAngelegt)
                }
                Karte("Plattformen") {
                    KartenBlock {
                        PlattformKachelReihe(
                            arten: Plattform.allCases.map { PlattformArt($0) },
                            gewaehlt: Set(gewaehlt.map { PlattformArt($0) }),
                            kennung: { Bedienkennung.kanalPlattformWahl($0.rawValue) },
                            schalte: { art in
                                if let plattform = art.plattform { schalte(plattform) }
                            })
                    }
                }
                formatKarte
                if !saetze.isEmpty {
                    VStack(alignment: .leading, spacing: Abstand.klein) {
                        ForEach(saetze, id: \.self) { satz in
                            WarnZeile(satz)
                        }
                    }
                    .padding(.horizontal, Abstand.rand)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .scrollDismissesKeyboard(.interactively)
        // Unten über der Tastatur (Baukasten): Nach dem Namen kommt man ohne Umweg an „Kanal anlegen“.
        .hauptknopfUeberTastatur {
            FussLeiste {
                Knopf("Kanal anlegen", art: .haupt) {
                    if !laeuft { anlegen() }
                }
                .accessibilityIdentifier(Bedienkennung.kanalAnlegen)
            }
        }
        .background(Farbe.hintergrund.wert)
        .navigationTitle("Kanal hinzufügen")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Kreis

    /// Der Kreis des Kanals, so wie er im Tab Kanal steht: der erste Buchstabe des Namens, solange nichts eingegeben ist ein „?“.
    private var kreis: some View {
        Text(zustand.buchstabe(von: name))
            .font(Schrift.zahlGross.font)
            .foregroundStyle(Farbe.aufAkzent.wert)
            .frame(width: Mass.kanalKreisGross, height: Mass.kanalKreisGross)
            .background(Farbe.akzent.wert, in: Circle())
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }

    // MARK: - Erste Formate

    private var formatKarte: some View {
        Karte("Erste Formate") {
            ForEach(formate.indices, id: \.self) { index in
                HStack(spacing: Abstand.mittel) {
                    Circle()
                        .fill(AnlegeStandard.farben[index % AnlegeStandard.farben.count].wert)
                        .frame(width: Mass.formatPunkt, height: Mass.formatPunkt)
                        .padding(.leading, Abstand.rand)
                        .accessibilityHidden(true)
                    Eingabefeld(
                        "Wochenrückblick", text: bindung(index, \.name), art: .name, vorlesen: "Name des Formats",
                        kennung: Bedienkennung.kanalFormatName(index))
                    Eingabefeld(
                        "W", text: bindung(index, \.kuerzel), art: .kuerzel, vorlesen: "Kürzel des Formats",
                        kennung: Bedienkennung.kanalFormatKuerzel(index), abschicken: { if !laeuft { anlegen() } })
                        .frame(width: Mass.kuerzelFeldBreite)
                    // Auftrag PE: Eine Zeile zu viel lässt sich wieder entfernen (eine bleibt immer stehen).
                    if formate.count > 1 {
                        Taste(haptik: .leicht, aktion: { formatEntfernen(index) }) {
                            Image(systemName: "xmark")
                                .font(Schrift.nebentext.font)
                                .foregroundStyle(Farbe.nebentext.wert)
                                .frame(width: Mass.tippMin, height: Mass.tippMin)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Format entfernen")
                        .accessibilityIdentifier(Bedienkennung.kanalFormatWeg(index))
                    }
                }
            }
            if formate.count < Mass.ersteFormateMax {
                Eingang("Format hinzufügen", kennung: Bedienkennung.kanalFormatNeu) {
                    Bewegung.mit(.wechsel) { formate.append(FormatEingabe()) }
                }
                .padding(Abstand.mittel)
            }
        }
    }

    private func formatEntfernen(_ index: Int) {
        guard formate.count > 1, formate.indices.contains(index) else { return }
        Bewegung.mit(.wechsel) { _ = formate.remove(at: index) }
    }

    private func bindung(_ index: Int, _ pfad: WritableKeyPath<FormatEingabe, String>) -> Binding<String> {
        Binding(
            get: { index < formate.count ? formate[index][keyPath: pfad] : "" },
            set: { neu in
                if index < formate.count { formate[index][keyPath: pfad] = neu }
            })
    }

    private func schalte(_ plattform: Plattform) {
        if gewaehlt.contains(plattform) {
            gewaehlt.remove(plattform)
        } else {
            gewaehlt.insert(plattform)
        }
    }

    // MARK: - Anlegen

    private func anlegen() {
        guard !laeuft else { return }
        laeuft = true
        Task {
            if !kanalAngelegt {
                switch await zustand.legeKanalAn(name: name, plattformen: gewaehlt) {
                case .angelegt: kanalAngelegt = true
                case .saetze(let neu):
                    saetze = neu
                    laeuft = false
                    return
                }
            }
            // Formate ohne Namen zählen nicht; die übrigen entstehen der Reihe nach (die Farbe richtet sich nach der Zahl der Formate).
            var offen: [FormatEingabe] = []
            var neueSaetze: [String] = []
            for eingabe in formate where !eingabe.name.trimmingCharacters(in: .whitespaces).isEmpty {
                switch await zustand.legeFormatAn(name: eingabe.name, kuerzel: eingabe.kuerzel) {
                case .angelegt: break
                case .saetze(let neu):
                    offen.append(eingabe)
                    neueSaetze.append(contentsOf: neu)
                }
            }
            laeuft = false
            if offen.isEmpty {
                zurueck()
            } else {
                formate = offen
                saetze = neueSaetze
            }
        }
    }
}
