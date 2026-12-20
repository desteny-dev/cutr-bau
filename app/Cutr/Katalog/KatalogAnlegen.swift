import SwiftUI
import DrehKern

/// Katalog-Einträge zum Anlegen (Auftrag VA2): die Seite „Kanal hinzufügen“, zwei Blätter, die Seite eines Videos und die Zustände, die der Katalog
/// bisher nicht zeigte (Format „Einzeln“, Dreh mit nur einem Video, Start nur mit „Gesamt“, Pille mit langem Namen offen,
/// Filter nach dem Kanalwechsel, abgelehnter Schritt). Die Blätter sind hier statisch gezeichnet (wie `BaukastenBlatt`):
/// Ein Blatt, das das System öffnet, erscheint im Bilder-Test nicht im Fenster.
enum KatalogAnlegen {
    /// Höhe der Blätter auf den Bildern (nur für das Bild; auf dem iPhone zeigt das Blatt die ganze Höhe).
    private static let blattHoehe: CGFloat = 520

    @MainActor
    static var eintraege: [KatalogEintrag] {
        var alle: [KatalogEintrag] = blaetter
        alle.append(contentsOf: seiten)
        alle.append(contentsOf: zustaende)
        return alle
    }

    // MARK: - Blätter

    @MainActor
    private static var blaetter: [KatalogEintrag] {
        [
            eintrag("dreh_neues_video", seite: "Dreh", zustand: "Blatt Neues Video (D10): die Formate, eine andere Box „Ohne Format“ und eine „+“-Box „Neues Format“", modus: .dunkel) {
                blatt(titel: "Neues Video") { NeuesVideoWahl() }
            },
            eintrag("dreh_neues_video_format", seite: "Dreh", zustand: "Blatt Neues Video: Format gewählt (direkt drehen · erst planen)", modus: .dunkel) {
                blatt(titel: "Neues Video") { NeuesVideoWahl(formatPlatz: 0) }
            },
            eintrag("dreh_neues_video_hell", seite: "Dreh", zustand: "Blatt Neues Video, hell", modus: .hell) {
                blatt(titel: "Neues Video") { NeuesVideoWahl() }
            },
            eintrag("kanal_anlegen", seite: "Kanal hinzufügen", zustand: "eigene Seite: Kreis, Name, Plattformen als eine Reihe gleich großer Kacheln (Zeichen und Name), erste Formate, Hauptknopf", modus: .dunkel) {
                Geruest(ort: .kanal, pfad: [.kanalAnlegen])
            },
            eintrag("kanal_anlegen_hell", seite: "Kanal hinzufügen", zustand: "wie oben, hell", modus: .hell) {
                Geruest(ort: .kanal, pfad: [.kanalAnlegen])
            },
            eintrag("kanal_anlegen_gefuellt", seite: "Kanal hinzufügen", zustand: "ausgefüllt: Name, zwei Plattformen, zwei Formate", modus: .dunkel) {
                NavigationStack {
                    KanalAnlegenSeite(
                        anfangName: "Nathan", anfangPlattformen: [.youtube, .instagram],
                        anfangFormate: [
                            KanalAnlegenSeite.FormatEingabe(name: "Wochenrückblick", kuerzel: "W"),
                            KanalAnlegenSeite.FormatEingabe(name: "Dreh-Tagebuch", kuerzel: "D"),
                        ])
                }
            },
            eintrag("kanal_anlegen_satz", seite: "Kanal hinzufügen", zustand: "Eingabe gilt nicht: Satz des Kerns, Eingabe bleibt", modus: .dunkel) {
                NavigationStack { KanalAnlegenSeite(anfangSaetze: saetzeKanalOhneName()) }
            },
            eintrag("format_anlegen", seite: "Neues Format", zustand: "Name und Kürzel, Hauptknopf „Format anlegen“", modus: .dunkel) {
                blatt(titel: "Neues Format") { FormatAnlegenBlatt() }
            },
            eintrag("format_anlegen_hell", seite: "Neues Format", zustand: "wie oben, hell", modus: .hell) {
                blatt(titel: "Neues Format") { FormatAnlegenBlatt() }
            },
            eintrag("format_anlegen_satz", seite: "Neues Format", zustand: "Eingabe gilt nicht: Satz des Kerns, Eingabe bleibt", modus: .dunkel) {
                blatt(titel: "Neues Format") { FormatAnlegenBlatt(anfangSaetze: saetzeFormatOhneName()) }
            },
            eintrag("video_anlegen", seite: "Neues Video", zustand: "Titel, Format steht darunter, Hauptknopf „Video anlegen“", modus: .dunkel) {
                blatt(titel: "Neues Video") { VideoAnlegenBlatt(formatId: ersteFormatKennung()) }
            },
            eintrag("video_anlegen_hell", seite: "Neues Video", zustand: "wie oben, hell", modus: .hell) {
                blatt(titel: "Neues Video") { VideoAnlegenBlatt(formatId: ersteFormatKennung()) }
            },
            eintrag("video_anlegen_einzeln", seite: "Neues Video", zustand: "als Einzeln (ohne Format)", modus: .dunkel) {
                blatt(titel: "Neues Video") { VideoAnlegenBlatt(formatId: nil) }
            },
        ]
    }

    // MARK: - Seiten

    @MainActor
    private static var seiten: [KatalogEintrag] {
        [
            eintrag("format_einzeln", seite: "Format", zustand: "„Einzeln“: Videos ohne Format", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.format(nil)])
            },
            eintrag("format_einzeln_hell", seite: "Format", zustand: "„Einzeln“, hell", modus: .hell) {
                Geruest(ort: .videos, pfad: [.format(nil)])
            },
            eintrag("format_einzeln_leer", seite: "Format", zustand: "„Einzeln“ ohne Video: Eingang „Neues Video“", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.format(nil)]).environment(einKanal(mitFormat: false, videoAnzahl: 0))
            },
        ]
    }

    // MARK: - Zustände

    @MainActor
    private static var zustaende: [KatalogEintrag] {
        [
            eintrag("dreh_ein_video", seite: "Dreh", zustand: "nur ein Video: kein „weitere“", modus: .dunkel) {
                Geruest(ort: .dreh, dreh: DrehAnfang()).environment(einKanal(mitFormat: true, videoAnzahl: 1))
            },
            eintrag("dreh_ein_video_hell", seite: "Dreh", zustand: "nur ein Video, hell", modus: .hell) {
                Geruest(ort: .dreh, dreh: DrehAnfang()).environment(einKanal(mitFormat: true, videoAnzahl: 1))
            },
            eintrag("dashboard_nur_gesamt", seite: "Dashboard", zustand: "Kanal ohne Plattform-Verbindung: Start nur mit „Gesamt“", modus: .dunkel) {
                Geruest(ort: .dashboard).environment(einKanal(mitFormat: true, videoAnzahl: 1, plattformen: []))
            },
            eintrag("dashboard_nur_gesamt_hell", seite: "Dashboard", zustand: "nur „Gesamt“, hell", modus: .hell) {
                Geruest(ort: .dashboard).environment(einKanal(mitFormat: true, videoAnzahl: 1, plattformen: []))
            },
            eintrag("kanal_ohne_plattform", seite: "Kanal", zustand: "Kanal ohne Plattform: Eingang „Neues Video“", modus: .dunkel) {
                Geruest(ort: .kanal).environment(einKanal(mitFormat: false, videoAnzahl: 0, plattformen: []))
            },
            eintrag("geruest_kanal_lang_offen", seite: "Gerüst", zustand: "Pille mit langem Namen, Auswahl offen", modus: .dunkel) {
                Geruest(ort: .videos, kanalOffen: true).environment(zweiKanaele())
            },
            eintrag("geruest_kanal_lang_offen_hell", seite: "Gerüst", zustand: "Pille mit langem Namen offen, hell", modus: .hell) {
                Geruest(ort: .videos, kanalOffen: true).environment(zweiKanaele())
            },
            eintrag("dashboard_nach_wechsel", seite: "Dashboard", zustand: "nach dem Kanalwechsel: Filter wieder auf „Gesamt“", modus: .dunkel) {
                Geruest(ort: .dashboard).environment(nachWechsel())
            },
            eintrag("dashboard_nach_wechsel_hell", seite: "Dashboard", zustand: "nach dem Kanalwechsel, hell", modus: .hell) {
                Geruest(ort: .dashboard).environment(nachWechsel())
            },
            eintrag("videos_abgelehnt", seite: "Videos", zustand: "Server hat einen Schritt abgelehnt: Satz und „Gelesen“", modus: .dunkel) {
                Geruest(ort: .videos).environment(mitAbgelehnt())
            },
        ]
    }

    // MARK: - Hilfen

    /// Ein Blatt, statisch gezeichnet: hinter dem Gerüst, unten, mit abgerundeten oberen Ecken (wie `BaukastenBlatt`).
    @MainActor
    private static func blatt<Inhalt: View>(titel: String, @ViewBuilder inhalt: @escaping () -> Inhalt) -> some View {
        ZStack(alignment: .bottom) {
            Geruest()
            BlattInhalt(titel: titel, schliessen: {}) {
                inhalt()
            }
            .frame(height: blattHoehe)
            .background(
                Farbe.karte.wert,
                in: UnevenRoundedRectangle(topLeadingRadius: Radius.karte, topTrailingRadius: Radius.karte, style: .continuous)
            )
            .ignoresSafeArea(edges: .bottom)
        }
    }

    @MainActor
    private static func eintrag<Seite: View>(
        _ name: String,
        seite: String,
        zustand: String,
        modus: KatalogEintrag.Modus,
        @ViewBuilder baue: @escaping @MainActor () -> Seite
    ) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: seite, zustand: zustand, modus: modus) {
            AnyView(baue().environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
        }
    }

    /// Die Sätze des Kerns zu einem Kanal ohne Namen (so, wie das Blatt sie zeigt, wenn man „Kanal anlegen“ ohne Name tippt).
    private static func saetzeKanalOhneName() -> [String] {
        let kanal = Kanal(name: "", spracheVideos: AnlegeStandard.sprache)
        return saetze(Dokument.kanal(kanal))
    }

    private static func saetzeFormatOhneName() -> [String] {
        let format = Format(
            kanalId: Kennung(), name: "", farbe: .violett, kuerzel: "",
            taktZiel: AnlegeStandard.takt, vorlage: AnlegeStandard.vorlage)
        return saetze(Dokument.format(format))
    }

    /// Was der Kern an dem Dokument bemängelt; liefert er nichts, steht der allgemeine Satz da.
    private static func saetze(_ dokument: Dokument) -> [String] {
        let texte = dokument.maengel.map(\.text)
        return texte.isEmpty ? [AnlegeSaetze.allgemein] : texte
    }

    @MainActor
    private static func ersteFormatKennung() -> Kennung? {
        AppZustand.beispiel().formate.first?.id
    }

    /// Ein Konto mit einem Kanal (ohne oder mit Plattform-Verbindungen), höchstens einem Format und so vielen Videos wie genannt.
    @MainActor
    private static func einKanal(
        mitFormat: Bool, videoAnzahl: Int, plattformen: [Plattform] = [.youtube]
    ) -> AppZustand {
        let verbindungen = plattformen.map { Verbindung(plattform: $0, status: .verbunden) }
        let kanal = Kanal(name: "Nathan", spracheVideos: AnlegeStandard.sprache, verbindungen: verbindungen)
        var daten = AppDaten(nutzer: nil, kanaele: [kanal], formate: [], videos: [], plaene: [])
        let jetzt = BeispielDaten.jetzt
        var format: Format?
        if mitFormat {
            let neu = Format(
                kanalId: kanal.id, name: "Wochenrückblick", farbe: .violett, kuerzel: "W",
                taktZiel: AnlegeStandard.takt, vorlage: AnlegeStandard.vorlage)
            daten.formate.append(neu)
            format = neu
        }
        for nummer in 0..<videoAnzahl {
            var video = NeuesVideo.anlegen(format: format, kanalId: kanal.id, videos: daten.videos, jetzt: jetzt)
            video.titel = "Folge \(nummer + 1)"
            daten.videos.append(video)
        }
        return AppZustand(daten: daten, festesJetzt: jetzt)
    }

    /// Zwei Kanäle; der erste hat einen Namen, der nicht in die Pille passt.
    @MainActor
    private static func zweiKanaele() -> AppZustand {
        let lang = Kanal(name: "Werkstatt am Fluss mit Nathan", spracheVideos: AnlegeStandard.sprache)
        let kurz = Kanal(name: "DESTENY", spracheVideos: AnlegeStandard.sprache)
        let daten = AppDaten(nutzer: nil, kanaele: [lang, kurz], formate: [], videos: [], plaene: [])
        return AppZustand(daten: daten, festesJetzt: BeispielDaten.jetzt)
    }

    /// Die Beispiel-Daten mit einem zweiten Kanal: erst Filter Instagram gewählt, dann zum zweiten Kanal gewechselt.
    @MainActor
    private static func nachWechsel() -> AppZustand {
        let zustand = AppZustand.beispiel()
        var daten = zustand.daten
        let zweiter = Kanal(name: "DESTENY", spracheVideos: AnlegeStandard.sprache)
        daten.kanaele.append(zweiter)
        zustand.uebernehmen(daten)
        zustand.waehle(zahlen: .plattform(.instagram))
        zustand.waehleKanal(zweiter.id)
        return zustand
    }

    /// Die Beispiel-Daten mit einem Satz zu einem Schritt, den der Server abgelehnt hat.
    @MainActor
    private static func mitAbgelehnt() -> AppZustand {
        let zustand = AppZustand.beispiel()
        var daten = zustand.daten
        daten.abgelehnt = ["Dieses Kürzel gibt es in dem Kanal schon."]
        zustand.uebernehmen(daten)
        return zustand
    }
}
