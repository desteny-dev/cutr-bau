import SwiftUI
import DrehKern

/// Seiten des Auftrags E09 für die Bilder: die Blätter „Kanal ändern“, „Format ändern“, „Video ändern“ (normal, hell, mit Satz),
/// der Papierkorb (Seite, leer, Eingang auf der Seite Videos, Hinweis „Rückgängig“ nach dem Hineinlegen) und der Satz
/// „inzwischen geändert“. Die Blätter sind hier statisch gezeichnet (wie in `KatalogAnlegen`): Ein Blatt, das das System öffnet,
/// erscheint im Bilder-Test nicht im Fenster. Alle Werte sind die erfundenen Beispiel-Daten.
enum KatalogE09 {
    /// Höhe der Blätter auf den Bildern (nur für das Bild; auf dem iPhone zeigt das Blatt die ganze Höhe).
    private static let blattHoehe: CGFloat = 620

    @MainActor
    static var eintraege: [KatalogEintrag] {
        var alle: [KatalogEintrag] = blaetter
        alle.append(contentsOf: papierkorb)
        alle.append(contentsOf: inzwischen)
        return alle
    }

    // MARK: - Blätter

    @MainActor
    private static var blaetter: [KatalogEintrag] {
        [
            eintrag("kanal_aendern", seite: "Kanal ändern", zustand: "Name und Sprache, vorausgefüllt; Hauptknopf „Speichern“", modus: .dunkel) {
                blatt(titel: "Kanal ändern") { KanalAendernBlatt(kanal: beispielKanal()) }
            },
            eintrag("kanal_aendern_hell", seite: "Kanal ändern", zustand: "wie oben, hell", modus: .hell) {
                blatt(titel: "Kanal ändern") { KanalAendernBlatt(kanal: beispielKanal()) }
            },
            eintrag("kanal_aendern_satz", seite: "Kanal ändern", zustand: "Name leer: Satz des Kerns, Eingabe bleibt", modus: .dunkel) {
                kanalMitSatz()
            },
            eintrag("format_aendern", seite: "Format ändern", zustand: "Name, Takt (Anzahl und pro Woche/Monat), Länge, Hoch/Quer; Hauptknopf „Speichern“", modus: .dunkel) {
                blatt(titel: "Format ändern") { FormatAendernBlatt(format: beispielFormat()) }
            },
            eintrag("format_aendern_hell", seite: "Format ändern", zustand: "wie oben, hell", modus: .hell) {
                blatt(titel: "Format ändern") { FormatAendernBlatt(format: beispielFormat()) }
            },
            eintrag("format_aendern_takt2", seite: "Format ändern", zustand: "Takt auf 2 pro Woche gestellt (Beispiel aus dem Auftrag)", modus: .dunkel) {
                formatMitTakt()
            },
            eintrag("format_aendern_satz", seite: "Format ändern", zustand: "Name leer: Satz des Kerns, Eingabe bleibt", modus: .dunkel) {
                formatMitSatz()
            },
            eintrag("video_aendern", seite: "Video ändern", zustand: "Name, Termin (‹ ›), Sprech-Art; Hauptknopf „Speichern“", modus: .dunkel) {
                blatt(titel: "Video ändern") { VideoAendernBlatt(video: beispielVideo(), vorgabe: .ablesen) }
            },
            eintrag("video_aendern_hell", seite: "Video ändern", zustand: "wie oben, hell", modus: .hell) {
                blatt(titel: "Video ändern") { VideoAendernBlatt(video: beispielVideo(), vorgabe: .ablesen) }
            },
            eintrag("video_aendern_termin", seite: "Video ändern", zustand: "Termin in drei Tagen gesetzt: ‹ und „Kein Termin“ stehen da", modus: .dunkel) {
                videoMitTermin()
            },
            eintrag("video_aendern_satz", seite: "Video ändern", zustand: "Name leer: Satz des Kerns, Eingabe bleibt", modus: .dunkel) {
                videoMitSatz()
            },
        ]
    }

    // MARK: - Papierkorb

    @MainActor
    private static var papierkorb: [KatalogEintrag] {
        [
            eintrag("papierkorb", seite: "Papierkorb", zustand: "zwei Videos mit „seit …“ und „Zurückholen“", modus: .dunkel, mit: mitPapierkorb()) {
                Geruest(ort: .videos, pfad: [.papierkorb])
            },
            eintrag("papierkorb_hell", seite: "Papierkorb", zustand: "wie oben, hell", modus: .hell, mit: mitPapierkorb()) {
                Geruest(ort: .videos, pfad: [.papierkorb])
            },
            eintrag("papierkorb_leer", seite: "Papierkorb", zustand: "nichts drin: der Satz dazu", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.papierkorb])
            },
            eintrag("videos_papierkorb", seite: "Videos", zustand: "unter den Videos: Zeile „Papierkorb“ mit der Zahl, nur wenn etwas drin liegt", modus: .dunkel, mit: mitPapierkorb()) {
                Geruest(ort: .videos, videos: ArchivStart())
            },
            eintrag("video_papierkorb_hinweis", seite: "Papierkorb", zustand: "Video hineingelegt: Hinweis mit „Rückgängig“ (5 Sekunden)", modus: .dunkel, mit: mitHinweis()) {
                Geruest(ort: .videos)
            },
        ]
    }

    // MARK: - Inzwischen geändert

    @MainActor
    private static var inzwischen: [KatalogEintrag] {
        [
            eintrag("format_inzwischen_geaendert", seite: "Format", zustand: "Claude hat den Takt inzwischen anders geändert: Satz und „Gelesen“, der neue Stand steht da", modus: .dunkel, mit: mitInzwischen()) {
                Geruest(ort: .videos, pfad: [.format(beispielFormat().id)])
            },
        ]
    }

    // MARK: - Blätter mit geänderter Eingabe

    @MainActor
    private static func kanalMitSatz() -> some View {
        let kanal = beispielKanal()
        var eingabe = Bearbeiten.eingabe(kanal: kanal)
        eingabe.name = ""
        let saetze = Bearbeiten.saetze(kanal: kanal, eingabe: eingabe)
        return blatt(titel: "Kanal ändern") {
            KanalAendernBlatt(kanal: kanal, anfangEingabe: eingabe, anfangSaetze: saetze)
        }
    }

    @MainActor
    private static func formatMitTakt() -> some View {
        let format = beispielFormat()
        var eingabe = Bearbeiten.eingabe(format: format)
        eingabe.takt = TaktZiel(anzahl: 2, zeitraum: .woche)
        return blatt(titel: "Format ändern") { FormatAendernBlatt(format: format, anfangEingabe: eingabe) }
    }

    @MainActor
    private static func formatMitSatz() -> some View {
        let format = beispielFormat()
        var eingabe = Bearbeiten.eingabe(format: format)
        eingabe.name = ""
        let saetze = Bearbeiten.saetze(format: format, eingabe: eingabe)
        return blatt(titel: "Format ändern") {
            FormatAendernBlatt(format: format, anfangEingabe: eingabe, anfangSaetze: saetze)
        }
    }

    @MainActor
    private static func videoMitTermin() -> some View {
        let video = beispielVideo()
        var eingabe = Bearbeiten.eingabe(video: video, vorgabe: .ablesen)
        eingabe.termin = AppZustand.beispiel().heute.plus(tage: 3)
        return blatt(titel: "Video ändern") { VideoAendernBlatt(video: video, vorgabe: .ablesen, anfangEingabe: eingabe) }
    }

    @MainActor
    private static func videoMitSatz() -> some View {
        let video = beispielVideo()
        var eingabe = Bearbeiten.eingabe(video: video, vorgabe: .ablesen)
        eingabe.titel = ""
        let saetze = Bearbeiten.saetze(video: video, eingabe: eingabe, vorgabe: .ablesen)
        return blatt(titel: "Video ändern") {
            VideoAendernBlatt(video: video, vorgabe: .ablesen, anfangEingabe: eingabe, anfangSaetze: saetze)
        }
    }

    // MARK: - Bausteine

    @MainActor
    private static func beispielKanal() -> Kanal {
        let zustand = AppZustand.beispiel()
        return zustand.gewaehlterKanal ?? Kanal(name: "Nathan", spracheVideos: AnlegeStandard.sprache)
    }

    /// Das Format „Can I make it?“ aus den Beispiel-Daten, sonst das erste.
    @MainActor
    private static func beispielFormat() -> Format {
        let formate = AppZustand.beispiel().formate
        return formate.first { $0.name.contains("Can I") } ?? formate[0]
    }

    @MainActor
    private static func beispielVideo() -> Video {
        let zustand = AppZustand.beispiel()
        return zustand.videos.first { $0.formatId == beispielFormat().id } ?? zustand.videos[0]
    }

    /// Die Beispiel-Daten mit zwei Videos im Papierkorb (das eine seit heute, das andere seit vier Tagen).
    @MainActor
    private static func mitPapierkorb() -> AppZustand {
        let zustand = AppZustand.beispiel()
        var daten = zustand.daten
        let ziel = zustand.videos.prefix(2).map(\.id)
        let jetzt = BeispielDaten.jetzt
        for stelle in daten.videos.indices where ziel.contains(daten.videos[stelle].id) {
            let tage: Int = ziel.first == daten.videos[stelle].id ? 0 : 4
            let her: Int = tage * 86_400_000
            daten.videos[stelle].geloeschtAm = Zeitpunkt(millisekunden: jetzt.millisekunden - her)
        }
        zustand.uebernehmen(daten)
        return zustand
    }

    /// Die Beispiel-Daten, ein Video gerade in den Papierkorb gelegt: Der Hinweis steht unten.
    @MainActor
    private static func mitHinweis() -> AppZustand {
        let zustand = AppZustand.beispiel()
        var daten = zustand.daten
        let titel = zustand.videos.first?.titel ?? "Folge 1"
        if let id = zustand.videos.first?.id, let stelle = daten.videos.firstIndex(where: { $0.id == id }) {
            daten.videos[stelle].geloeschtAm = BeispielDaten.jetzt
        }
        zustand.uebernehmen(daten)
        zustand.papierkorbHinweis = RueckgaengigEintrag(text: PapierkorbText.hineingelegt(titel))
        return zustand
    }

    /// Die Beispiel-Daten mit dem Satz „inzwischen geändert“ (so, wie ihn der Abgleich nach dem Holen ablegt).
    @MainActor
    private static func mitInzwischen() -> AppZustand {
        let zustand = AppZustand.beispiel()
        var daten = zustand.daten
        let format = beispielFormat()
        let nicht = NichtUebernommen(
            schritt: Schritt(.formatAendern(format: format.id, feld: .taktZiel(TaktZiel(anzahl: 2, zeitraum: .woche)))),
            grund: .inzwischenGeaendert(was: "Der Takt", name: format.name), am: BeispielDaten.jetzt)
        if let satz = nicht.inzwischenSatz {
            daten.abgelehnt = [satz]
        }
        zustand.uebernehmen(daten)
        return zustand
    }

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
        zustand beschreibung: String,
        modus: KatalogEintrag.Modus,
        mit stand: AppZustand? = nil,
        @ViewBuilder baue: @escaping @MainActor () -> Seite
    ) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: seite, zustand: beschreibung, modus: modus) {
            AnyView(baue().environment(stand ?? AppZustand.beispiel()).environment(\.ohneBewegung, true))
        }
    }
}
