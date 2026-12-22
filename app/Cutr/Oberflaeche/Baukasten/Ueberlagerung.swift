import SwiftUI

// Überlagerungen (Auftrag D4, Punkt 1; D10: auch abgedunkelt): Was unter einem Blatt, einem Pop-up oder einer aufklappenden Liste
// liegt, wird unscharf und abgedunkelt. Diese eine Stelle gibt es im Baukasten; Blatt, Pop-up aus der Pille, ⓘ-Fenster und
// Kanal-Pille rufen sie auf.

extension View {
    /// Macht diese Ansicht unscharf und dunkler, solange darüber eine Überlagerung offen ist.
    /// Beides kommt und geht mit der Bewegung `.ueberlagerung`. Der Schleier nimmt keine Tipps an.
    func hinterUeberlagerung(_ offen: Bool) -> some View {
        blur(radius: offen ? Mass.ueberlagerungUnscharf : 0)
            .overlay {
                Color.black
                    .opacity(offen ? Mass.ueberlagerungSchleier : 0)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .animation(Bewegung.ueberlagerung.animation, value: offen)
    }
}

/// D12 (Rückmeldung 20.12.: „Blätter: alles dahinter abgedunkelt/unscharf – überall durchsetzen“): Welche Blätter gerade offen
/// sind. Das Gerüst legt diesen Stand in die Umgebung und dunkelt dann alles ab, auch Kopf und Tab-Leiste; bis D11 dunkelte
/// ein Blatt nur die Seite ab, an der es hing.
@MainActor @Observable
final class OffeneBlaetter {
    private var offen: Set<UUID> = []
    private var popups: Set<UUID> = []

    /// Mindestens ein Blatt ist offen.
    var irgendeins: Bool { !offen.isEmpty }

    /// Mindestens ein Pop-up (ⓘ-Fenster, Pille) ist offen. Es liegt in der Seite und dunkelt sie selbst ab; das Gerüst dunkelt
    /// dazu nur Kopf und Tab-Leiste ab (R13: der Fokus liegt auf dem Pop-up, ausnahmslos).
    var irgendeinPopup: Bool { !popups.isEmpty }

    func setze(_ kennung: UUID, offen istOffen: Bool) {
        if istOffen { offen.insert(kennung) } else { offen.remove(kennung) }
    }

    func setzePopup(_ kennung: UUID, offen istOffen: Bool) {
        if istOffen { popups.insert(kennung) } else { popups.remove(kennung) }
    }
}

/// Meldet ein Blatt beim Gerüst an (`OffeneBlaetter`); ohne Gerüst darüber (z. B. Bilder einer einzelnen Seite) dunkelt es die
/// Ansicht selbst ab, an der es hängt.
private struct BlattSchleier: ViewModifier {
    let offen: Bool
    @Environment(OffeneBlaetter.self) private var blaetter: OffeneBlaetter?
    @State private var kennung = UUID()

    func body(content: Content) -> some View {
        content
            .hinterUeberlagerung(blaetter == nil && offen)
            .onChange(of: offen, initial: true) { _, neu in
                blaetter?.setze(kennung, offen: neu)
            }
            .onDisappear { blaetter?.setze(kennung, offen: false) }
    }
}

/// Meldet ein Pop-up beim Gerüst an: Kopf und Tab-Leiste dunkeln dann mit ab (die Seite dunkelt das Pop-up selbst ab).
private struct PopupSchleier: ViewModifier {
    let offen: Bool
    @Environment(OffeneBlaetter.self) private var blaetter: OffeneBlaetter?
    @State private var kennung = UUID()

    func body(content: Content) -> some View {
        content
            .onChange(of: offen, initial: true) { _, neu in
                blaetter?.setzePopup(kennung, offen: neu)
            }
            .onDisappear { blaetter?.setzePopup(kennung, offen: false) }
    }
}

extension View {
    /// Für `infoFenster(...)`: Kopf und Tab-Leiste dunkeln mit ab, solange das Pop-up offen ist.
    func popupSchleier(_ offen: Bool) -> some View {
        modifier(PopupSchleier(offen: offen))
    }

    /// Für `blatt(...)`: dunkelt ab, solange das Blatt offen ist (über das Gerüst alles, sonst diese Ansicht).
    func blattSchleier(_ offen: Bool) -> some View {
        modifier(BlattSchleier(offen: offen))
    }
}

extension Mass {
    /// Wie stark der Hintergrund unter einer Überlagerung abgedunkelt wird (Schwarz, 0–1).
    static let ueberlagerungSchleier: Double = 0.35
}
