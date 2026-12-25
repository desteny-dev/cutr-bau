import SwiftUI
import DrehKern

/// Kennungen der Probe-Seite „Kopplung“ für den Bedien-Test. Die Hauptliste (`Bedienkennung.swift`) liegt in `Oberflaeche/`
/// und gehört nicht zu diesem Auftrag; darum stehen die Namen hier als Erweiterung (Abweichung steht im Bericht VG2).
extension Bedienkennung {
    static let kopplungWeg = "kopplung_weg"
    static let kopplungRegie = "kopplung_regie"
    static let kopplungKamera = "kopplung_kamera"
    static let kopplungCode = "kopplung_code"
    static let kopplungNeuerCode = "kopplung_neuer_code"
    static let kopplungEingabe = "kopplung_eingabe"
    static let kopplungKoppeln = "kopplung_koppeln"
    static let kopplungGefundenPraefix = "kopplung_gefunden_"
    static let kopplungAufnahme = "kopplung_aufnahme"
    static let kopplungDauerlauf = "kopplung_dauerlauf"
    static let kopplungAbbrechen = "kopplung_abbrechen"
    static let kopplungKameraEnde = "kopplung_kamera_ende"
    static let kopplungVergessen = "kopplung_vergessen"
    static let kopplungBeenden = "kopplung_beenden"
    static let kopplungStatus = "kopplung_status"
    static let kopplungZaehler = "kopplung_zaehler"
}

/// Die Probe-Seite „Kopplung“ (Auftrag VG2): Rolle wählen, koppeln, aufnehmen, Zähler lesen.
/// Sie muss lesbar sein, nicht schön: nur System-Farben, keine eigene Gestaltung.
struct KopplungSeite: View {
    @Bindable var ablauf: KopplungAblauf

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if ablauf.rolle == nil {
                    wahl
                } else {
                    sitzung
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .background(Color(.systemBackground))
    }

    // MARK: Rolle wählen

    private var wahl: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Zwei iPhones koppeln")
                .font(.system(size: 20, weight: .bold))
            Picker("Funkweg", selection: $ablauf.funkweg) {
                ForEach(Funkweg.allCases, id: \.self) { weg in
                    Text(weg.titel).tag(weg)
                }
            }
            .pickerStyle(.segmented)
            .frame(minHeight: 44)
            .accessibilityIdentifier(Bedienkennung.kopplungWeg)
            Button {
                Task { await ablauf.beginnen(als: .regie) }
            } label: {
                Text("Dieses iPhone ist die Regie")
                    .font(.system(size: 18, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(Bedienkennung.kopplungRegie)
            Button {
                Task { await ablauf.beginnen(als: .kamera) }
            } label: {
                Text("Dieses iPhone ist die Kamera")
                    .font(.system(size: 18, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(Bedienkennung.kopplungKamera)
            if !ablauf.status.isEmpty {
                Text(ablauf.status)
                    .font(.system(size: 14))
            }
        }
    }

    // MARK: Sitzung

    private var sitzung: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(ablauf.rolle == .regie ? "Regie · \(ablauf.funkweg.titel)" : "Kamera · \(ablauf.funkweg.titel)")
                .font(.system(size: 20, weight: .bold))
            Text(ablauf.status.isEmpty ? " " : ablauf.status)
                .font(.system(size: 14))
                .accessibilityIdentifier(Bedienkennung.kopplungStatus)
            if ablauf.rolle == .regie {
                regieTeil
            } else {
                kameraTeil
            }
            zaehlerTeil
            HStack(spacing: 8) {
                knopf("Vergessen", kennung: Bedienkennung.kopplungVergessen) {
                    Task { await ablauf.vergessen() }
                }
                knopf("Beenden", kennung: Bedienkennung.kopplungBeenden) {
                    Task { await ablauf.beenden() }
                }
            }
        }
    }

    private var regieTeil: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(Self.codeText(ablauf.code))
                .font(.system(size: 40, weight: .bold, design: .monospaced))
                .accessibilityIdentifier(Bedienkennung.kopplungCode)
            if ablauf.gesperrt {
                Text("Regie gesperrt")
                    .font(.system(size: 16, weight: .bold))
            } else if !ablauf.code.isEmpty {
                Text(ablauf.codeRestS > 0 ? "Gilt noch \(KopplungSeite.zeitText(ablauf.codeRestS))" : "Abgelaufen")
                    .font(.system(size: 14))
            }
            knopf("Neuer Code", kennung: Bedienkennung.kopplungNeuerCode) {
                Task { await ablauf.neuerCode() }
            }
            if ablauf.verbunden || ablauf.lauf != nil {
                Button {
                    ablauf.laufStarten(.aufnahme)
                } label: {
                    Text("Aufnahme mit Piep")
                        .font(.system(size: 18, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.borderedProminent)
                .disabled(ablauf.lauf != nil || !ablauf.verbunden)
                .accessibilityIdentifier(Bedienkennung.kopplungAufnahme)
                Button {
                    ablauf.laufStarten(.dauerlauf)
                } label: {
                    Text("Dauerlauf 20 min")
                        .font(.system(size: 18, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.bordered)
                .disabled(ablauf.lauf != nil || !ablauf.verbunden)
                .accessibilityIdentifier(Bedienkennung.kopplungDauerlauf)
                if ablauf.lauf != nil {
                    Text("Es läuft: \(KopplungSeite.zeitText(ablauf.dauerS)) · Pieps \(ablauf.piepeGespielt)")
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    knopf("Abbrechen", kennung: Bedienkennung.kopplungAbbrechen) {
                        ablauf.laufAbbrechen()
                    }
                }
            }
        }
    }

    private var kameraTeil: some View {
        VStack(alignment: .leading, spacing: 8) {
            if ablauf.gefundene.isEmpty {
                Text("Noch keine Regie gefunden. Auf dem anderen iPhone „Regie“ wählen.")
                    .font(.system(size: 14))
            }
            ForEach(ablauf.gefundene, id: \.id) { gerat in
                Button {
                    ablauf.gewaehlt = gerat
                } label: {
                    HStack {
                        Text(gerat.name)
                            .font(.system(size: 16, weight: .semibold))
                        Spacer()
                        if ablauf.gewaehlt == gerat { Text("gewählt").font(.system(size: 14)) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(Bedienkennung.kopplungGefundenPraefix + gerat.id.text)
            }
            if !ablauf.verbunden {
                TextField("Code von der Regie", text: $ablauf.eingabe)
                    .font(.system(size: 20, design: .monospaced))
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .padding(8)
                    .frame(minHeight: 44)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(Rundung.rund(Radius.vorschau))
                    .accessibilityIdentifier(Bedienkennung.kopplungEingabe)
                Button {
                    Task { await ablauf.koppeln() }
                } label: {
                    Text("Koppeln")
                        .font(.system(size: 18, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!KoppelCode.istGueltig(ablauf.eingabe) || (ablauf.gewaehlt == nil && ablauf.gefundene.count != 1))
                .accessibilityIdentifier(Bedienkennung.kopplungKoppeln)
            }
            if ablauf.aufnahmeLaeuft {
                Text("Es läuft: \(KopplungSeite.zeitText(ablauf.dauerS))")
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                knopf("Aufnahme beenden", kennung: Bedienkennung.kopplungKameraEnde) {
                    Task { await ablauf.kameraAufnahmeBeendenVonHand() }
                }
            }
        }
    }

    // MARK: Zähler

    private var zaehlerTeil: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(zaehlerZeile)
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .accessibilityIdentifier(Bedienkennung.kopplungZaehler)
            if let s = ablauf.gekoppeltInS {
                Text("Gekoppelt nach \(s) s")
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(Color.secondary)
            }
            if ablauf.rolle == .regie {
                Text("Uhr-Messungen: \(ablauf.zaehler.uhrMessungen.count)")
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(Color.secondary)
                ForEach(Array(ablauf.zaehler.uhrMessungen.suffix(6).enumerated()), id: \.offset) { eintrag in
                    Text(Self.uhrText(eintrag.element))
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(Color.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var zaehlerZeile: String {
        let abrisse = ablauf.zaehler.abrisse.count
        let laengster = Self.sekundenText(ablauf.zaehler.laengsterAbrissMs)
        let wiederholt = ablauf.zaehler.wiederholteBefehle
        return "Abrisse \(abrisse) · längster \(laengster) · wiederholt \(wiederholt)"
    }

    // MARK: Hilfen

    private func knopf(_ titel: String, kennung: String, aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            Text(titel)
                .font(.system(size: 16, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier(kennung)
    }

    /// „482 913“ (nur zum Lesen; der Code selbst hat keine Leerstelle). Ohne Code: sechs Striche.
    static func codeText(_ code: String) -> String {
        guard code.count == 6 else { return "— — —  — — —" }
        let vorn = String(code.prefix(3))
        let hinten = String(code.suffix(3))
        return "\(vorn) \(hinten)"
    }

    /// Eine Uhr-Messung als Zeile: Zeit seit Beginn, Versatz, Genauigkeit, Laufzeit.
    static func uhrText(_ zeile: KopplungMessung.UhrZeile) -> String {
        let vorzeichen = zeile.versatzMs >= 0 ? "+" : ""
        return "\(KopplungSeite.zeitText(zeile.zeitMs / 1000)) Versatz \(vorzeichen)\(zeile.versatzMs) ms ± \(zeile.genauigkeitMs) ms (Lauf \(zeile.laufzeitMs) ms)"
    }

    /// Sekunden als „mm:ss“ (früher auf der Hör-Probe; zog mit Auftrag FP2 hierher).
    static func zeitText(_ sekunden: Int) -> String {
        "\(Ziffer.zwei(sekunden / 60)):\(Ziffer.zwei(sekunden % 60))"
    }

    static func sekundenText(_ ms: Int) -> String {
        let zehntel = (ms + 50) / 100
        return "\(zehntel / 10),\(zehntel % 10) s"
    }
}
