import SwiftUI
import UIKit

/// Welche Tastatur das Eingabefeld zeigt.
enum EingabeArt: Sendable {
    /// Adresse im Netz (Server): Tastatur mit „.“ und „/“, keine Großschreibung, keine Korrektur.
    case adresse
    /// E-Mail-Adresse: Tastatur mit „@“, keine Großschreibung, keine Korrektur.
    case email
    /// Ziffern (Code aus der Mail): Zahlenblock; die Tastatur schlägt den Code aus der Mail vor.
    case ziffern
    /// Ein Name oder Titel (Kanal, Format, Video): normale Tastatur, Wörter groß, keine Korrektur.
    case name
    /// Ein Kürzel aus Großbuchstaben (Format): normale Tastatur, alles groß.
    case kuerzel
}

/// Eingabefeld: eine Zeile in der Karte (mindestens 52 pt hoch, Innenrand 16 wie die übrigen Zeilen). Schrift 16 (`Schrift.eingabe`),
/// Text in der Text-Farbe, Platzhalter in der Nebentext-Farbe. Keine eigene Fläche und kein eigener Rand: Die Karte ist die Fläche.
/// Der Vorlese-Text sagt, was einzugeben ist (der Platzhalter ist nur ein Beispiel).
struct Eingabefeld: View {
    let platzhalter: String
    @Binding var text: String
    let art: EingabeArt
    /// Was VoiceOver vorliest, z. B. „E-Mail“.
    let vorlesen: String
    /// Kennung für die Vorführung (Bedien-Test).
    let kennung: String
    /// Das Feld nimmt beim Erscheinen die Tastatur (nur auf Seiten, deren einzige Aufgabe dieses Feld ist).
    let fokussieren: Bool
    /// Die Return-Taste (nicht beim Zahlenblock, der keine hat).
    let abschicken: () -> Void

    @FocusState private var fokus: Bool

    init(
        _ platzhalter: String,
        text: Binding<String>,
        art: EingabeArt,
        vorlesen: String,
        kennung: String,
        fokussieren: Bool = false,
        abschicken: @escaping () -> Void = {}
    ) {
        self.platzhalter = platzhalter
        self._text = text
        self.art = art
        self.vorlesen = vorlesen
        self.kennung = kennung
        self.fokussieren = fokussieren
        self.abschicken = abschicken
    }

    var body: some View {
        HStack(spacing: 0) {
            TextField(vorlesen, text: $text, prompt: Text(platzhalter).foregroundStyle(Farbe.nebentext.wert))
                .font(Schrift.eingabe.font)
                .foregroundStyle(Farbe.text.wert)
                .keyboardType(tastatur)
                .textContentType(inhaltsArt)
                .textInputAutocapitalization(grossschreibung)
                .autocorrectionDisabled()
                .submitLabel(art == .name || art == .kuerzel ? .done : .go)
                .focused($fokus)
                .onSubmit(abschicken)
                .accessibilityLabel(vorlesen)
                .accessibilityIdentifier(kennung)
        }
        .padding(.horizontal, Abstand.rand)
        .frame(maxWidth: .infinity, minHeight: Mass.zeileMin, alignment: .leading)
        // Die ganze Zeile nimmt den Tipp an, nicht nur der Text.
        .contentShape(Rectangle())
        .onTapGesture { fokus = true }
        .task {
            if fokussieren { fokus = true }
        }
    }

    private var tastatur: UIKeyboardType {
        switch art {
        case .adresse: return .URL
        case .email: return .emailAddress
        case .ziffern: return .numberPad
        case .name, .kuerzel: return .default
        }
    }

    private var inhaltsArt: UITextContentType? {
        switch art {
        case .adresse: return .URL
        case .email: return .emailAddress
        case .ziffern: return .oneTimeCode
        case .name, .kuerzel: return nil
        }
    }

    private var grossschreibung: TextInputAutocapitalization {
        switch art {
        case .adresse, .email, .ziffern: return .never
        case .name: return .words
        case .kuerzel: return .characters
        }
    }
}
