import SwiftUI
import UIKit

// Bewegung und Rückmeldung der ganzen App stehen nur hier (design/VORGABE.md §6).
// Seiten schreiben nie `Button`, nie `withAnimation` mit eigenen Werten und nie eigene Haptik:
// Sie nehmen `Taste` (oder einen Baustein, der sie enthält) und `Bewegung.mit(.art) { … }`.
// Ausnahmen sind `KopfTaste` (Knopf in der Navigationsleiste) und `WischTaste` (hinter einer Zeile): Dort zeigt das System den Druck.

// MARK: - Bewegung

/// Die fünf Bewegungen der App. Jede ist eine Feder mit Dauer und Dämpfung; nichts dauert länger als 0,6 s.
enum Bewegung: CaseIterable, Sendable {
    /// Jeder Tipp: Die Fläche schrumpft und wird blasser, solange der Finger drauf ist.
    case tipp
    /// Tab, Schalter-Platz, Chip, Modus: Die Fläche gleitet hinüber, der Inhalt blendet über.
    case wechsel
    /// Aufklapp-Listen, Zeilen kommen und gehen, eine Karte ändert ihre Höhe.
    case aufklappen
    /// Rückgängig-Hinweis, Pop-ups, Überlagerungen: von unten und einblenden.
    case ueberlagerung
    /// Säulen und Balken wachsen beim Erscheinen.
    case wachsen

    /// Dauer der Feder in Sekunden.
    var dauer: Double {
        switch self {
        case .tipp: return 0.22
        case .wechsel: return 0.32
        case .aufklappen: return 0.40
        case .ueberlagerung: return 0.42
        case .wachsen: return 0.60
        }
    }

    /// Dämpfung der Feder (1 = schwingt nicht nach).
    var daempfung: Double {
        switch self {
        case .tipp: return 0.80
        case .wechsel: return 0.86
        case .aufklappen: return 0.88
        case .ueberlagerung, .wachsen: return 0.90
        }
    }

    /// Solange der Finger drauf ist: Größe 97 %.
    static let druckGroesse: CGFloat = 0.97
    /// Solange der Finger drauf ist: 15 % blasser.
    static let druckDeckung: Double = 0.85
    /// Überlagerungen kommen so viele Punkte von unten.
    static let versatz: CGFloat = 12
    /// Säulen und Balken wachsen gestaffelt: so viele Sekunden je Stück.
    static let staffel: Double = 0.03
    /// „Bewegung reduzieren“: alles nur Überblenden, so lange.
    static let ruhigDauer: Double = 0.2
    /// Der Pfeil einer Aufklapp-Zeile dreht um so viele Grad mit.
    static let pfeilDrehung: Double = 180

    /// Die Feder dieser Bewegung, ohne Rücksicht auf „Bewegung reduzieren“.
    var feder: Animation {
        .spring(response: dauer, dampingFraction: daempfung)
    }

    /// Ist am iPhone „Bewegung reduzieren“ an?
    @MainActor
    static var reduziert: Bool {
        UIAccessibility.isReduceMotionEnabled
    }

    /// Die Animation dieser Bewegung; mit „Bewegung reduzieren“ nur Überblenden.
    @MainActor
    var animation: Animation {
        Bewegung.reduziert ? .easeInOut(duration: Bewegung.ruhigDauer) : feder
    }

    /// Wie `animation`, für das Stück Nummer `stelle` einer Reihe verzögert (Säulen, Balken).
    @MainActor
    func gestaffelt(_ stelle: Int) -> Animation {
        Bewegung.reduziert ? animation : feder.delay(Double(stelle) * Bewegung.staffel)
    }

    /// Führt eine Änderung mit dieser Bewegung aus. Der einzige Weg, etwas zu animieren.
    @MainActor
    static func mit(_ art: Bewegung, _ aenderung: () -> Void) {
        withAnimation(art.animation, aenderung)
    }

    /// Übergang für alles, was über dem Inhalt erscheint: von unten und einblenden; zurück genauso.
    @MainActor
    static var vonUnten: AnyTransition {
        reduziert ? .opacity : .opacity.combined(with: .offset(y: versatz))
    }

    /// Übergang für Zeilen, die in einer Karte kommen und gehen: nur einblenden (die Karte ändert ihre Höhe).
    static var einblenden: AnyTransition { .opacity }

    /// So klein beginnt ein Inhalt, der aus einer Kachel wächst (D12).
    static let kachelAnfang: CGFloat = 0.2

    /// D12 (Rückmeldung 20.12.: „Ordner öffnen mit Animation aus der Ordner-Kachel heraus, nicht aufploppen“): Der Inhalt wächst
    /// aus der Mitte der Kachel (`mitte`, im Raum des Inhalts gemessen) und blendet ein; zurück schrumpft er wieder in sie hinein.
    @MainActor
    static func ausKachel(_ mitte: CGPoint) -> AnyTransition {
        guard !reduziert else { return .opacity }
        return .opacity.combined(with: .modifier(
            active: AusKachel(anteil: 0, mitte: mitte), identity: AusKachel(anteil: 1, mitte: mitte)))
    }
}

/// Wachsen aus einem Punkt: bei `anteil` 0 klein (`Bewegung.kachelAnfang`) um `mitte`, bei 1 in voller Größe.
private struct AusKachel: GeometryEffect {
    var anteil: CGFloat
    let mitte: CGPoint

    var animatableData: CGFloat {
        get { anteil }
        set { anteil = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let massstab = Bewegung.kachelAnfang + (1 - Bewegung.kachelAnfang) * anteil
        let wandel = CGAffineTransform(translationX: mitte.x, y: mitte.y)
            .scaledBy(x: massstab, y: massstab)
            .translatedBy(x: -mitte.x, y: -mitte.y)
        return ProjectionTransform(wandel)
    }
}

/// Für die Bilder: Bewegungen beim Erscheinen (wachsende Säulen) zeigen sofort den Endzustand.
private struct OhneBewegungSchluessel: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Wahr im Bilder-Katalog: nichts wächst beim Erscheinen, das Bild zeigt den fertigen Zustand.
    var ohneBewegung: Bool {
        get { self[OhneBewegungSchluessel.self] }
        set { self[OhneBewegungSchluessel.self] = newValue }
    }
}

// MARK: - Haptik

/// Rückmeldung in der Hand. Kommt beim Loslassen, zusammen mit der Wirkung; keine Haptik ohne sichtbare Wirkung.
enum Haptik: CaseIterable, Sendable {
    /// Tab, Schalter, Chip, Kanal gewählt, Rasten beim Schieben.
    case auswahl
    /// Zeile, Aufklappen, Neben-Knopf, Knopf im Kopf, Blatt schließen.
    case leicht
    /// Hauptknopf, das ＋.
    case mittel
    /// Aufnahme Start und Stopp.
    case fest
    /// Etwas ist fertig (angelegt, übergeben, Take bestätigt).
    case erfolg
    /// Der Rückgängig-Hinweis erscheint, eine Warn-Zeile ist neu.
    case warnung
    /// Etwas ging nicht.
    case fehler

    /// Gibt die Rückmeldung jetzt.
    @MainActor
    static func gib(_ art: Haptik) {
        switch art {
        case .auswahl:
            UISelectionFeedbackGenerator().selectionChanged()
        case .leicht:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .mittel:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .fest:
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        case .erfolg:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warnung:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .fehler:
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

// MARK: - Taste

/// Sichtbare Reaktion auf jeden Tipp (Bewegung `tipp`): Knöpfe und Flächen schrumpfen auf 97 % und werden
/// blasser; Zeilen in einer Karte werden nur blasser (eine ganze Zeile schrumpft nicht).
struct DruckStil: ButtonStyle {
    /// Schrumpft die Fläche beim Drücken?
    var schrumpft: Bool = true

    /// Knöpfe, Chips, Kreise, alles Freistehende.
    static let knopf = DruckStil(schrumpft: true)
    /// Zeilen in einer Karte, Plätze im Schalter.
    static let zeile = DruckStil(schrumpft: false)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(DruckWirkung(gedrueckt: configuration.isPressed, schrumpft: schrumpft))
    }
}

private struct DruckWirkung: ViewModifier {
    let gedrueckt: Bool
    let schrumpft: Bool

    func body(content: Content) -> some View {
        let kleiner = gedrueckt && schrumpft && !Bewegung.reduziert
        content
            .scaleEffect(kleiner ? Bewegung.druckGroesse : 1)
            .opacity(gedrueckt ? Bewegung.druckDeckung : 1)
            .animation(Bewegung.tipp.animation, value: gedrueckt)
    }
}

/// Alles, was man antippen kann. Ersetzt `Button` in der ganzen App: zeigt den Druck (`DruckStil`)
/// und gibt beim Loslassen die Haptik, zusammen mit der Wirkung.
/// Mit `lang` gibt es zusätzlich das lange Drücken (0,45 s, Haptik `mittel`): Es löst `lang` aus und danach nicht mehr
/// das Antippen beim Loslassen. Ohne `lang` ändert sich nichts.
struct Taste<Inhalt: View>: View {
    let haptik: Haptik?
    let stil: DruckStil
    let aktion: () -> Void
    let lang: (() -> Void)?
    let inhalt: Inhalt

    /// So lange muss man drücken, bis `lang` auslöst.
    static var langDauer: Double { 0.45 }

    @State private var langAusgeloest = false

    /// - Parameters:
    ///   - haptik: Rückmeldung beim Loslassen (nil = keine, z. B. wenn der Platz schon gewählt ist).
    ///   - stil: `.knopf` (schrumpft) oder `.zeile` (wird nur blasser).
    ///   - lang: Wirkung des langen Drückens; nil = es gibt keins.
    init(
        haptik: Haptik? = .leicht,
        stil: DruckStil = .knopf,
        aktion: @escaping () -> Void,
        lang: (() -> Void)? = nil,
        @ViewBuilder inhalt: () -> Inhalt
    ) {
        self.haptik = haptik
        self.stil = stil
        self.aktion = aktion
        self.lang = lang
        self.inhalt = inhalt()
    }

    var body: some View {
        let knopf = Button {
            if langAusgeloest {
                langAusgeloest = false
                return
            }
            if let haptik {
                Haptik.gib(haptik)
            }
            aktion()
        } label: {
            inhalt
        }
        .buttonStyle(stil)
        if let lang {
            knopf.onLongPressGesture(
                minimumDuration: Self.langDauer,
                perform: {
                    langAusgeloest = true
                    Haptik.gib(.mittel)
                    lang()
                },
                onPressingChanged: { gedrueckt in
                    // Eine neue Berührung beginnt: Das Antippen gilt wieder.
                    if gedrueckt { langAusgeloest = false }
                })
        } else {
            knopf
        }
    }
}

/// Taste im Kopf (Navigationsleiste). Dort zeichnet das System das Glas und zeigt den Druck selbst;
/// mit einem eigenen Druck-Stil gibt die Leiste dem Knopf nur die Breite eines Symbols
/// (Bau 5: von „Kanal Nathan ⌄“ blieb nur der Pfeil). Die Haptik kommt wie bei `Taste` beim Loslassen.
struct KopfTaste<Inhalt: View>: View {
    let haptik: Haptik
    let aktion: () -> Void
    let inhalt: Inhalt

    init(
        haptik: Haptik = .leicht,
        aktion: @escaping () -> Void,
        @ViewBuilder inhalt: () -> Inhalt
    ) {
        self.haptik = haptik
        self.aktion = aktion
        self.inhalt = inhalt()
    }

    var body: some View {
        Button {
            Haptik.gib(haptik)
            aktion()
        } label: {
            inhalt
        }
    }
}

/// Der Knopf hinter einer Zeile, die man zur Seite wischt (`.swipeActions`); Form und Druck zeichnet das System.
struct WischTaste: View {
    let titel: String
    let symbol: String
    let aktion: () -> Void

    var body: some View {
        Button(role: .destructive) {
            Haptik.gib(.mittel)
            aktion()
        } label: {
            Label(titel, systemImage: symbol)
        }
    }
}
