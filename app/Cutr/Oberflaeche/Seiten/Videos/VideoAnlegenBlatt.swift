import SwiftUI
import DrehKern

/// Blatt „Neues Video“ (Auftrag VA2): der Titel. Folge-Nummer, Art und Ziel-Länge bestimmt der Kern (`NeuesVideo`) aus dem Format.
/// Unter dem Titel steht, in welchem Format das Video entsteht. Gilt die Eingabe nicht, stehen die Sätze des Kerns da und der
/// Titel bleibt. Nach dem Anlegen öffnet das Gerüst die Seite des Videos.
struct VideoAnlegenBlatt: View {
    @Environment(AppZustand.self) private var zustand
    let formatId: Kennung?
    /// Auftrag E01: „Direkt drehen“ oder „Erst planen“; nil = nach dem Anlegen die Seite des Videos.
    let weg: NeuesVideoWeg?
    /// Auftrag PE: der Tag, für den das Video angelegt wird („Video für diesen Tag“); nil = ohne Termin.
    let termin: Kalendertag?
    @State private var titel = ""
    @State private var saetze: [String] = []
    @State private var laeuft = false

    /// `anfangSaetze`: Sätze, die schon beim Erscheinen dastehen (für den Katalog: der Zustand „Eingabe gilt nicht“).
    init(formatId: Kennung?, weg: NeuesVideoWeg? = nil, termin: Kalendertag? = nil, anfangSaetze: [String] = []) {
        self.formatId = formatId
        self.weg = weg
        self.termin = termin
        _saetze = State(initialValue: anfangSaetze)
    }

    private var formatName: String {
        zustand.formate.first { $0.id == formatId }?.name ?? Formate.nameEinzeln
    }

    var body: some View {
        AnlegeRumpf(
            saetze: saetze, knopfTitel: "Video anlegen", knopfKennung: Bedienkennung.videoAnlegen,
            laeuft: laeuft, aktion: anlegen
        ) {
            Karte("Titel") {
                Eingabefeld(
                    "Folge 1", text: $titel, art: .name, vorlesen: "Titel des Videos",
                    kennung: Bedienkennung.videoTitel, fokussieren: true, abschicken: anlegen)
            }
            Nebentext("Format: \(formatName)")
                .padding(.horizontal, Abstand.rand)
            // Auftrag OP: gleich losfilmen – ohne Titel heißt das Video nach Tag und Uhrzeit (später änderbar).
            if weg != .erstPlanen {
                Knopf(Losfilmen.knopf, symbol: "video.badge.plus", art: .neben) {
                    losfilmen()
                }
                .accessibilityIdentifier(Bedienkennung.videoLosfilmen)
                Nebentext(Losfilmen.zeile)
                    .padding(.horizontal, Abstand.rand)
            }
        }
    }

    private func losfilmen() {
        guard !laeuft else { return }
        laeuft = true
        Task {
            let ergebnis = await zustand.losfilmen(formatId: formatId, titel: titel)
            laeuft = false
            switch ergebnis {
            case .angelegt: zustand.anlegeBlatt = nil
            case .saetze(let neu): saetze = neu
            }
        }
    }

    private func anlegen() {
        guard !laeuft else { return }
        laeuft = true
        Task {
            let ergebnis = await zustand.legeVideoAn(titel: titel, formatId: formatId, weg: weg, termin: termin)
            laeuft = false
            switch ergebnis {
            case .angelegt: zustand.anlegeBlatt = nil
            case .saetze(let neu): saetze = neu
            }
        }
    }
}
