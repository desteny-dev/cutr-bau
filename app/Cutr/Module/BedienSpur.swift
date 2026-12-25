import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

// Auftrag WG: Steht der Haupt-Faden still, soll das Protokoll die letzte Bedienung nennen (Rundgang Build 16: „stand 6181 ms“
// ohne jeden Hinweis, was davor geschah). Die Knöpfe der App sind über viele Seiten verteilt; statt jeden einzeln zu verdrahten,
// hört ein Erkenner am Fenster jede Berührung mit und merkt sich, wo sie war. Er erkennt selbst nie etwas: Er gibt beim ersten
// Kontakt auf, hält keine Berührung zurück und lässt alle anderen Gesten gleichzeitig zu.

/// Hängt den Tipp-Melder an das Fenster, in dem die Ansicht steht (einmal je Fenster). Die Ansicht selbst nimmt keine Berührung an.
struct BedienSpur: UIViewRepresentable {
    func makeUIView(context: Context) -> Anker {
        let anker = Anker()
        anker.isUserInteractionEnabled = false
        anker.backgroundColor = .clear
        return anker
    }

    func updateUIView(_ anker: Anker, context: Context) {}

    final class Anker: UIView {
        private var melder: TippMelder?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window, melder?.view !== window else { return }
            if let alt = melder { alt.view?.removeGestureRecognizer(alt) }
            let neu = TippMelder(target: nil, action: nil)
            neu.cancelsTouchesInView = false
            neu.delaysTouchesBegan = false
            neu.delaysTouchesEnded = false
            neu.delegate = neu
            window.addGestureRecognizer(neu)
            melder = neu
        }
    }
}

/// Merkt sich jede Berührung im Protokoll („Tipp bei 120,640“, Punkte im Fenster) und gibt sofort auf.
final class TippMelder: UIGestureRecognizer, UIGestureRecognizerDelegate {
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let punkt = touches.first?.location(in: view) {
            Protokoll.bedienung("Tipp bei \(Int(punkt.x)),\(Int(punkt.y))")
        }
        state = .failed
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }
}

/// Wo man gerade ist, für das Protokoll (`Protokoll.seite`): der Tab oder ein Stand wie „anmelden“, und die Seiten darüber.
struct ProtokollSeite: Equatable {
    var ort: String
    var tiefe: [String]
}
