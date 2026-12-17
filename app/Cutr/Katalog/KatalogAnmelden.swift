import SwiftUI
import DrehKern

/// Seiten des Auftrags VA1 für die Bilder: die drei Schritte der Anmeldung, ein Fehl-Satz und die Konto-Seite, je dunkel und hell.
/// Alle Einträge zeigen erfundene Werte (`nathan@beispiel.test`, `cutr.desteny.at`); es wird nichts gemerkt und nichts gesendet.
/// Der Name der ersten Bilder jeder Seite (`anmelden_server`, …) ist dunkel, die hellen tragen `_hell`.
enum KatalogAnmelden {
    /// So viel Platz nimmt die Tastatur auf dem Bild (die echte ist auf einem iPhone ungefähr so hoch).
    private static let tastatur: CGFloat = 291
    private static let email = "nathan@beispiel.test"

    @MainActor
    static var eintraege: [KatalogEintrag] {
        var liste: [KatalogEintrag] = []
        for modus in [KatalogEintrag.Modus.dunkel, .hell] {
            let endung = modus == .dunkel ? "" : "_hell"
            let zusatz = modus == .dunkel ? "" : ", hell"
            liste.append(eintrag("anmelden_server" + endung, zustand: "Schritt Server, Feld leer" + zusatz, modus: modus) {
                AnmeldeSeite(anmeldung: .fuerBild(schritt: .server), tastaturPlatz: 0)
            })
            liste.append(eintrag("anmelden_email" + endung, zustand: "Schritt E-Mail, Feld leer" + zusatz, modus: modus) {
                AnmeldeSeite(anmeldung: .fuerBild(schritt: .email), tastaturPlatz: 0)
            })
            liste.append(eintrag("anmelden_code" + endung, zustand: "Schritt Code, mit Tastatur-Platz" + zusatz, modus: modus) {
                AnmeldeSeite(
                    anmeldung: .fuerBild(schritt: .code, email: email, hinweis: "Code gesendet an \(email)."),
                    tastaturPlatz: tastatur)
            })
            liste.append(eintrag("anmelden_fehler" + endung, zustand: "Fehl-Satz: Server antwortet nicht, mit Tastatur-Platz" + zusatz, modus: modus) {
                AnmeldeSeite(
                    anmeldung: .fuerBild(
                        schritt: .email, email: email,
                        fehler: AnmeldeFehler(AnmeldeSaetze.serverStumm, serverAendern: true)),
                    tastaturPlatz: tastatur)
            })
            liste.append(KatalogEintrag(
                name: "konto" + endung, seite: "Konto", zustand: "E-Mail, Server, zuletzt abgeglichen, Abmelden" + zusatz, modus: modus
            ) {
                let zustand = AppZustand.beispiel()
                zustand.anmeldung = AnmeldeZustand.fuerKontoBild()
                return AnyView(
                    Geruest(ort: .dashboard, pfad: [.konto])
                        .environment(zustand)
                        .environment(\.ohneBewegung, true))
            })
        }
        return liste
    }

    @MainActor
    private static func eintrag<Seite: View>(
        _ name: String,
        zustand: String,
        modus: KatalogEintrag.Modus,
        @ViewBuilder baue: @escaping @MainActor () -> Seite
    ) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: "Anmelden", zustand: zustand, modus: modus) {
            AnyView(baue().environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
        }
    }
}
