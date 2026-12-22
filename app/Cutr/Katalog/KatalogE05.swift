import SwiftUI
import DrehKern

/// Seiten des Auftrags E05 für die Bilder: „Geräte“ der Regie (verbunden, niemand gekoppelt, Code offen, getrennt/wieder da)
/// und der Kamera (verbunden, Code eingeben, getrennt) sowie die Anmeldung mit „Dieses iPhone ist Kamera“.
/// Alle Einträge zeigen erfundene Werte; der Bild-Dienst startet nie eine Leitung. Die Gerätenamen sind so, wie das iPhone sie
/// meldet (`GeraetWerte.modell()`, z. B. „iPhone17,2“).
enum KatalogE05 {
    private static func kennung(_ ende: String) -> Kennung {
        Kennung(text: "00000000-0000-0000-0000-0000000000" + ende) ?? Kennung()
    }

    private static func name(_ b: KameraBuchstabe) -> String {
        b.rawValue + " " + GeraeteListe.vorgabePlatz(b)
    }

    private static func zeile(_ b: KameraBuchstabe, _ geraet: String, _ verbindung: GeraeteVerbindung, akku: String,
                              speicher: String, warnungen: [AufnahmeWarnung] = []) -> GeraeteZeile {
        GeraeteZeile(id: kennung("0" + b.rawValue.lowercased()), buchstabe: b, name: name(b), geraetName: geraet,
                     verbindung: verbindung, verbindungText: GeraeteSaetze.verbindung(verbindung), akkuText: akku,
                     speicherText: speicher, warnungen: warnungen)
    }

    private static var regie: GeraeteZeile {
        zeile(.d, "iPhone17,2", .regie, akku: "91 %", speicher: "reicht 5 h 40")
    }

    private static var zweiVerbunden: [GeraeteZeile] {
        [
            regie,
            zeile(.b, "iPhone17,1", .verbunden, akku: "82 %", speicher: "reicht 2 h 10"),
            zeile(.c, "iPhone16,2", .verbunden, akku: "64 % · lädt", speicher: "reicht 3 h 05"),
        ]
    }

    private static func kamera(_ stand: GeraeteKameraStand, buchstabe: KameraBuchstabe?, code: Bool,
                               hinweis: String? = nil) -> GeraeteKameraAnsicht {
        let regieName = stand == .sucht ? nil : "iPhone17,2"
        return GeraeteKameraAnsicht(
            stand: stand, regieName: regieName, buchstabe: buchstabe, name: buchstabe.map { name($0) },
            standText: GeraeteSaetze.kameraStand(stand, regie: regieName), akkuText: "82 %", speicherText: "reicht 2 h 10",
            codeEingabe: code, hinweis: hinweis)
    }

    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            regieEintrag("geraete", "Regie mit zwei verbundenen Kameras (B, C): Buchstabe, Verbindung, Akku, Speicher (D12: in Spalten untereinander)",
                         GeraeteAnsicht(stand: .geraete, zeilen: zweiVerbunden)),
            regieEintrag("geraete_niemand", "Noch keine Kamera gekoppelt: nur dieses iPhone und „Gerät koppeln“",
                         GeraeteAnsicht(stand: .niemandGekoppelt, zeilen: [regie])),
            regieEintrag("geraete_code", "Koppeln läuft: der 6-stellige Code, wie lange er gilt, „Neuer Code“ und „Fertig“",
                         GeraeteAnsicht(stand: .koppelnLaeuft, zeilen: [regie], codeText: GeraeteSaetze.codeText("482913"),
                                        codeRestSekunden: 105)),
            regieEintrag("geraete_getrennt", "B ist wieder da, C ist nicht erreichbar (mit „!“ am Buchstaben), dazu Akku knapp",
                         GeraeteAnsicht(stand: .geraete, zeilen: [
                             regie,
                             zeile(.b, "iPhone17,1", .wiederDa, akku: "82 %", speicher: "reicht 2 h 10"),
                             zeile(.c, "iPhone16,2", .getrennt, akku: "12 %", speicher: "reicht 3 h 05", warnungen: [
                                 AufnahmeWarnung(art: .verbindung, satz: AufnahmeSaetze.verbindungWeg),
                                 AufnahmeWarnung(art: .akku, satz: AufnahmeSaetze.akkuKnapp),
                             ]),
                         ])),
            kameraEintrag("geraete_kamera", "Dieses iPhone ist Kamera B, mit der Regie verbunden",
                          kamera(.verbunden, buchstabe: .b, code: false)),
            kameraEintrag("geraete_kamera_code", "Kamera noch nicht gekoppelt: Regie gefunden, Code-Feld und „Koppeln“, ein Hinweis",
                          kamera(.regieGefunden, buchstabe: nil, code: true, hinweis: GeraeteSaetze.codeSechsZiffern)),
            kameraEintrag("geraete_kamera_getrennt", "Kamera B ohne Verbindung zur Regie (sucht von selbst weiter)",
                          kamera(.getrennt, buchstabe: .b, code: false)),
            KatalogEintrag(name: "geraete_anmelden_kamera", seite: "Geräte",
                           zustand: "Anmeldung, Schritt Server: darunter „Dieses iPhone ist Kamera“ (Kamera ohne Anmeldung)",
                           modus: .dunkel) {
                AnyView(
                    AnmeldeSeite(anmeldung: .fuerBild(schritt: .server), tastaturPlatz: 0, kameraWerden: {})
                        .environment(AppZustand.beispiel())
                        .environment(\.ohneBewegung, true))
            },
        ]
    }

    /// Die Seite der Regie so, wie man sie im Tab Dreh über „Geräte“ erreicht (mit „Zurück“ oben).
    private static func regieEintrag(_ name: String, _ zustand: String, _ ansicht: GeraeteAnsicht) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: "Geräte", zustand: zustand, modus: .dunkel) {
            let app = AppZustand.beispiel()
            app.geraete = GeraeteDienst(bild: .regie, regie: ansicht)
            return AnyView(
                Geruest(ort: .dreh, pfad: [.geraete])
                    .environment(app)
                    .environment(\.ohneBewegung, true))
        }
    }

    /// Die Seite der Kamera: Das Gerüst zeigt sie statt der App, sobald die Rolle Kamera ist.
    private static func kameraEintrag(_ name: String, _ zustand: String, _ ansicht: GeraeteKameraAnsicht) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: "Geräte", zustand: zustand, modus: .dunkel) {
            let app = AppZustand.beispiel()
            app.geraete = GeraeteDienst(bild: .kamera, kamera: ansicht)
            return AnyView(
                Geruest(ort: .dreh)
                    .environment(app)
                    .environment(\.ohneBewegung, true))
        }
    }
}
