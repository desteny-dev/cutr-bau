import SwiftUI
import DrehKern

/// Ein Eintrag der Liste aller Seiten. Der Bilder-Test (app/CutrBilderTests) macht aus jedem Eintrag
/// drei Bilder `bilder/<name>__<geraet>.png` (klein, 13promax, 18promax).
struct KatalogEintrag {
    enum Modus: String {
        case hell, dunkel
    }

    /// Dateiname der Bilder, eindeutig, nur a–z, 0–9 und `_`.
    let name: String
    /// Welche Seite.
    let seite: String
    /// Welcher Zustand der Seite.
    let zustand: String
    let modus: Modus
    /// Baut die Seite mit festen Beispiel-Daten.
    let baue: @MainActor () -> AnyView
}

/// Liste aller Seiten und wichtigen Zustände (Version 3: keine Seitentitel; Kanal-Pille, Zahlen-Filter, Format-Kacheln,
/// Stände auf den Bildern). Jeder Auftrag trägt seine Seiten hier ein.
/// Der erste Eintrag einer Seite zeigt sie so, wie man sie normal sieht (dunkel ist der Hauptmodus).
/// Alle Einträge zeigen die erfundenen Beispiel-Daten aus `beispiele/day13/`, die Uhr steht fest (`BeispielDaten.jetzt`),
/// und nichts bewegt sich beim Erscheinen (`ohneBewegung`): das Bild zeigt den fertigen Zustand.
enum SeitenKatalog {
    /// In mehreren kurzen Listen, damit Xcode die Typen schnell prüft. Keine Obergrenze für die Zahl der Einträge: Der Bilder-Test
    /// rechnet die Blöcke aus der Zahl der Seiten (`BilderTests.blockAnzahl(fuer:)`); die Bau-Zeit schützt `ci.sh` (Zeit-Grenze)
    /// und `app/bilder_auswahl.txt`. Jeder Eintrag kostet drei Bilder.
    @MainActor
    static var eintraege: [KatalogEintrag] {
        var alle: [KatalogEintrag] = dashboard
        alle.append(contentsOf: KatalogDashboard.eintraege)
        alle.append(contentsOf: dashboardZustaende)
        alle.append(contentsOf: verlauf)
        alle.append(contentsOf: kanal)
        alle.append(contentsOf: videos)
        alle.append(contentsOf: KatalogArchiv.eintraege)
        alle.append(contentsOf: dreh)
        alle.append(contentsOf: KatalogDreh.eintraege)
        alle.append(contentsOf: KatalogVideoSeite.eintraege)
        alle.append(contentsOf: baukasten)
        alle.append(contentsOf: baukastenTeile)
        alle.append(contentsOf: KatalogD10.eintraege)
        alle.append(contentsOf: KatalogAnmelden.eintraege)
        alle.append(contentsOf: KatalogAnlegen.eintraege)
        alle.append(contentsOf: KatalogE01.eintraege)
        alle.append(contentsOf: KatalogE05.eintraege)
        alle.append(contentsOf: KatalogDA14.eintraege)
        alle.append(contentsOf: KatalogD11.eintraege)
        alle.append(contentsOf: KatalogE09.eintraege)
        alle.append(contentsOf: KatalogOP.eintraege)
        alle.append(contentsOf: KatalogFP.eintraege)
        alle.append(contentsOf: KatalogTL.eintraege)
        alle.append(contentsOf: KatalogDR.eintraege)
        alle.append(contentsOf: KatalogKB.eintraege)
        return alle
    }

    // MARK: - Dashboard

    @MainActor
    private static var dashboard: [KatalogEintrag] {
        [
            eintrag("dashboard", seite: "Dashboard", zustand: "Zahlen (Follower, Aufrufe), Diese Woche, Letzte Videos als 2 × 2", modus: .dunkel) {
                Geruest(ort: .dashboard)
            },
            eintrag("dashboard_hell", seite: "Dashboard", zustand: "wie oben, hell", modus: .hell) { Geruest(ort: .dashboard) },
            eintrag("dashboard_unten", seite: "Dashboard", zustand: "nach unten gescrollt", modus: .dunkel) {
                Geruest(ort: .dashboard, dashboard: DashboardAnfang(unten: true))
            },
            eintrag("dashboard_unten_hell", seite: "Dashboard", zustand: "nach unten gescrollt, hell", modus: .hell) {
                Geruest(ort: .dashboard, dashboard: DashboardAnfang(unten: true))
            },
            eintrag("dashboard_instagram", seite: "Dashboard", zustand: "Filter auf Instagram", modus: .dunkel) {
                Geruest(ort: .dashboard).environment(beispiel { $0.waehle(zahlen: .plattform(.instagram)) })
            },
            eintrag("dashboard_instagram_hell", seite: "Dashboard", zustand: "Filter auf Instagram, hell", modus: .hell) {
                Geruest(ort: .dashboard).environment(beispiel { $0.waehle(zahlen: .plattform(.instagram)) })
            },
        ]
    }

    @MainActor
    private static var dashboardZustaende: [KatalogEintrag] {
        [
            eintrag("dashboard_hervor", seite: "Dashboard", zustand: "langes Drücken: Treffer gerahmt, Leiste „hervorgehoben · Beenden“", modus: .dunkel) {
                Geruest(ort: .dashboard, dashboard: DashboardAnfang(unten: true)).environment(beispiel(hervor: true))
            },
            eintrag("dashboard_hervor_hell", seite: "Dashboard", zustand: "Hervorhebung, hell", modus: .hell) {
                Geruest(ort: .dashboard, dashboard: DashboardAnfang(unten: true)).environment(beispiel(hervor: true))
            },
            eintrag("dashboard_kanal_offen", seite: "Dashboard", zustand: "Kanal-Pille offen (wächst aus der Pille)", modus: .dunkel) {
                Geruest(ort: .dashboard, kanalOffen: true)
            },
            eintrag("dashboard_kanal_offen_hell", seite: "Dashboard", zustand: "Kanal-Pille offen, hell", modus: .hell) {
                Geruest(ort: .dashboard, kanalOffen: true)
            },
            eintrag("dashboard_gross", seite: "Dashboard", zustand: "größte Schrift (Bedienungshilfen)", modus: .dunkel) {
                Geruest(ort: .dashboard).dynamicTypeSize(.accessibility3)
            },
            eintrag("dashboard_gross_unten", seite: "Dashboard", zustand: "größte Schrift, nach unten gescrollt", modus: .dunkel) {
                Geruest(ort: .dashboard, dashboard: DashboardAnfang(unten: true)).dynamicTypeSize(.accessibility3)
            },
            eintrag("dashboard_leer", seite: "Dashboard", zustand: "leer (kein Video, keine Zahlen)", modus: .dunkel) {
                Geruest(ort: .dashboard).environment(leer())
            },
            eintrag("dashboard_leer_hell", seite: "Dashboard", zustand: "leer, hell", modus: .hell) {
                Geruest(ort: .dashboard).environment(leer())
            },
            eintrag("dashboard_ohne_zahlen", seite: "Dashboard", zustand: "Kanal da, aber noch keine Zahlen (PE): der Knopf „Verlauf“ fehlt", modus: .dunkel) {
                Geruest(ort: .dashboard).environment(ohneZahlen())
            },
            eintrag("geruest_kanal_lang", seite: "Gerüst", zustand: "Kanal mit langem Namen (wird abgeschnitten)", modus: .dunkel) {
                Geruest(ort: .videos).environment(langerName())
            },
            eintrag("geruest_konto", seite: "Gerüst", zustand: "Unterseite Konto (Zurück)", modus: .dunkel) {
                Geruest(ort: .dashboard, pfad: [.konto])
            },
        ]
    }

    // MARK: - Verlauf

    @MainActor
    private static var verlauf: [KatalogEintrag] {
        [
            eintrag("verlauf", seite: "Verlauf", zustand: "30 Tage, Gesamt: Wert Aufrufe (Balken)", modus: .dunkel) {
                Geruest(ort: .dashboard, pfad: [.verlauf])
            },
            eintrag("verlauf_hell", seite: "Verlauf", zustand: "30 Tage, hell", modus: .hell) {
                Geruest(ort: .dashboard, pfad: [.verlauf])
            },
            eintrag("verlauf_follower", seite: "Verlauf", zustand: "Wert Follower (Linie), 30 Tage", modus: .dunkel) {
                Geruest(ort: .dashboard, pfad: [.verlauf]).environment(beispiel { $0.waehle(verlaufWert: .follower) })
            },
            eintrag("verlauf_follower_hell", seite: "Verlauf", zustand: "Wert Follower, hell", modus: .hell) {
                Geruest(ort: .dashboard, pfad: [.verlauf]).environment(beispiel { $0.waehle(verlaufWert: .follower) })
            },
            eintrag("verlauf_7t", seite: "Verlauf", zustand: "7 Tage", modus: .dunkel) {
                Geruest(ort: .dashboard, pfad: [.verlauf]).environment(beispiel { $0.waehle(zeitraum: .tage7) })
            },
            eintrag("verlauf_1j", seite: "Verlauf", zustand: "1 Jahr", modus: .dunkel) {
                Geruest(ort: .dashboard, pfad: [.verlauf]).environment(beispiel { $0.waehle(zeitraum: .jahr) })
            },
            eintrag("verlauf_1j_hell", seite: "Verlauf", zustand: "1 Jahr, hell", modus: .hell) {
                Geruest(ort: .dashboard, pfad: [.verlauf]).environment(beispiel { $0.waehle(zeitraum: .jahr) })
            },
            eintrag("verlauf_alles", seite: "Verlauf", zustand: "Alles", modus: .dunkel) {
                Geruest(ort: .dashboard, pfad: [.verlauf]).environment(beispiel { $0.waehle(zeitraum: .alles) })
            },
            eintrag("verlauf_instagram", seite: "Verlauf", zustand: "Filter Instagram, 30 Tage", modus: .dunkel) {
                Geruest(ort: .dashboard, pfad: [.verlauf]).environment(beispiel { $0.waehle(zahlen: .plattform(.instagram)) })
            },
            eintrag("verlauf_leer", seite: "Verlauf", zustand: "leer (keine Zahlen)", modus: .dunkel) {
                Geruest(ort: .dashboard, pfad: [.verlauf]).environment(leer())
            },
            eintrag("verlauf_gross", seite: "Verlauf", zustand: "größte Schrift", modus: .dunkel) {
                Geruest(ort: .dashboard, pfad: [.verlauf]).dynamicTypeSize(.accessibility3)
            },
        ]
    }

    // MARK: - Kanal

    @MainActor
    private static var kanal: [KatalogEintrag] {
        [
            eintrag("kanal_gesamt", seite: "Kanal", zustand: "Gesamt: Plattform-Wahl, Profilkopf (Kreis, Videos, Follower, Bio), Videos mit Vorschau, Titel und Aufrufen (ohne Rhythmus)", modus: .dunkel) {
                Geruest(ort: .kanal)
            },
            eintrag("kanal_gesamt_hell", seite: "Kanal", zustand: "Gesamt, hell", modus: .hell) { Geruest(ort: .kanal) },
            eintrag("kanal_gesamt_unten", seite: "Kanal", zustand: "Gesamt, nach unten gescrollt (Links zu den echten Konten)", modus: .dunkel) {
                Geruest(ort: .kanal, kanal: KanalAnfang(unten: true))
            },
            eintrag("kanal_youtube", seite: "Kanal", zustand: "YouTube: Kopfbild, Profilkreis, Name, Abonnenten, Videos, Bio, Link; Videos als Liste mit breitem Bild (16:9)", modus: .dunkel) {
                Geruest(ort: .kanal).environment(beispiel { $0.waehle(kanalPlattform: .youtube) })
            },
            eintrag("kanal_youtube_hell", seite: "Kanal", zustand: "YouTube, hell", modus: .hell) {
                Geruest(ort: .kanal).environment(beispiel { $0.waehle(kanalPlattform: .youtube) })
            },
            eintrag("kanal_instagram", seite: "Kanal", zustand: "Instagram: großer Profilkreis, Zahlen (Posts, Follower), Name, Bio, Link in der Bio; Raster hoch", modus: .dunkel) {
                Geruest(ort: .kanal).environment(beispiel { $0.waehle(kanalPlattform: .instagram) })
            },
            eintrag("kanal_instagram_hell", seite: "Kanal", zustand: "Instagram, hell", modus: .hell) {
                Geruest(ort: .kanal).environment(beispiel { $0.waehle(kanalPlattform: .instagram) })
            },
            eintrag("kanal_tiktok", seite: "Kanal", zustand: "TikTok", modus: .dunkel) {
                Geruest(ort: .kanal).environment(beispiel { $0.waehle(kanalPlattform: .tiktok) })
            },
            eintrag("kanal_pinterest", seite: "Kanal", zustand: "Pinterest", modus: .dunkel) {
                Geruest(ort: .kanal).environment(beispiel { $0.waehle(kanalPlattform: .pinterest) })
            },
            eintrag("kanal_videos", seite: "Kanal", zustand: "YouTube, nach unten gescrollt: Videos mit Vorschau, Titel, Aufrufen und Link zum Konto", modus: .dunkel) {
                Geruest(ort: .kanal, kanal: KanalAnfang(unten: true)).environment(beispiel { $0.waehle(kanalPlattform: .youtube) })
            },
            eintrag("kanal_hervor", seite: "Kanal", zustand: "Instagram mit hervorgehobenem Format", modus: .dunkel) {
                Geruest(ort: .kanal).environment(beispiel(hervor: true) { $0.waehle(kanalPlattform: .instagram) })
            },
            eintrag("kanal_gross", seite: "Kanal", zustand: "größte Schrift", modus: .dunkel) {
                Geruest(ort: .kanal).dynamicTypeSize(.accessibility3)
            },
            eintrag("kanal_leer", seite: "Kanal", zustand: "leer (kein Video): Eingang „Neues Video“", modus: .dunkel) {
                Geruest(ort: .kanal).environment(leer())
            },
        ]
    }

    // MARK: - Videos

    @MainActor
    private static var videos: [KatalogEintrag] {
        [
            eintrag("geruest_videos", seite: "Archiv", zustand: "Videos (D12): Suchleiste mit Knopf Liste · Kacheln (beide 44 hoch) und Art-Wahl stehen oben fest, nur die Ordner darunter rollen; Ordner-Raster der Formate", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart())
            },
            eintrag("geruest_videos_hell", seite: "Archiv", zustand: "Archiv, Ordner, hell", modus: .hell) {
                Geruest(ort: .videos, videos: ArchivStart())
            },
            eintrag("videos_ordner_format", seite: "Archiv", zustand: "Videos: ein Format geöffnet, seine Videos (neueste zuerst) mit Bildformat-Zeichen", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(pfad: [.ordner(erstesFormat()?.text ?? Archiv.ordnerEinzeln)]))
            },
            eintrag("videos_ordner_shorts", seite: "Archiv", zustand: "Videos: ein Video geöffnet, seine Shorts", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(pfad: shortsPfad()))
            },
            eintrag("videos_clips", seite: "Archiv", zustand: "Clips gewählt, aber leer (PE): Die Wahl Videos · Clips · Sounds fehlt, es stehen die Videos da", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(art: .clips))
            },
            eintrag("videos_sounds", seite: "Archiv", zustand: "Sounds gewählt, aber leer (PE): wie Clips, es stehen die Videos da", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(art: .sounds))
            },
            eintrag("videos_liste", seite: "Archiv", zustand: "Videos: ein Format geöffnet, als Liste", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(pfad: [.ordner(erstesFormat()?.text ?? Archiv.ordnerEinzeln)], darstellung: .liste))
            },
            eintrag("videos_liste_hell", seite: "Archiv", zustand: "Videos: ein Format geöffnet, als Liste, hell", modus: .hell) {
                Geruest(ort: .videos, videos: ArchivStart(pfad: [.ordner(erstesFormat()?.text ?? Archiv.ordnerEinzeln)], darstellung: .liste))
            },
            eintrag("geruest_videos_gross", seite: "Archiv", zustand: "größte Schrift", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart()).dynamicTypeSize(.accessibility3)
            },
            eintrag("geruest_videos_leer", seite: "Archiv", zustand: "leer (kein Kanal): Eingang „Kanal anlegen“", modus: .dunkel) {
                Geruest(ort: .videos).environment(leer())
            },
            eintrag("format", seite: "Format", zustand: "Übersicht, Plan, Videos mit den Ständen", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.format(erstesFormat())])
            },
            eintrag("format_hell", seite: "Format", zustand: "Übersicht, Plan, Videos mit den Ständen, hell", modus: .hell) {
                Geruest(ort: .videos, pfad: [.format(erstesFormat())])
            },
        ]
    }

    // MARK: - Dreh

    @MainActor
    private static var dreh: [KatalogEintrag] {
        [
            eintrag("dreh", seite: "Dreh", zustand: "normal (D12): feste Fläche ohne Rollen – oben ‹ KW › symmetrisch und die Ringe dieser Woche (groß „2“, klein „von 3“ im Ring, Name fett 17), Kalender mit ⓘ und Woche · Monat, darunter der geöffnete Tag als eigene Karte (ohne ＋) mit so vielen Zeilen, wie Platz haben; unten fest Probe (Symbol) · Neues Video · Geräte (Symbol); sieben Formate", modus: .dunkel) {
                Geruest(ort: .dreh).environment(siebenFormate())
            },
            eintrag("dreh_hell", seite: "Dreh", zustand: "normal, hell", modus: .hell) {
                Geruest(ort: .dreh).environment(siebenFormate())
            },
            eintrag("dreh_tag_voll", seite: "Dreh", zustand: "Woche mit 1 bis 9 Videos je Tag: im Streifen höchstens 2 × 2 und „+N“; der Tag mit 9 Videos geöffnet: D10 nur so viele Zeilen, wie auf die feste Fläche passen, die letzte „+ n weitere“", modus: .dunkel) {
                Geruest(ort: .dreh).environment(volleWoche { $0.waehle(drehTag: $0.heute.montag.plus(tage: 5)) })
            },
            eintrag("dreh_tag_voll_hell", seite: "Dreh", zustand: "Tag mit 9 Videos geöffnet, hell", modus: .hell) {
                Geruest(ort: .dreh).environment(volleWoche { $0.waehle(drehTag: $0.heute.montag.plus(tage: 5)) })
            },
            eintrag("dreh_vorwoche", seite: "Dreh", zustand: "eine Woche zurück geblättert: die Ringe zeigen den Takt dieser Woche, „Heute“ im Kopf", modus: .dunkel) {
                Geruest(ort: .dreh).environment(beispiel { $0.waehle(drehTag: $0.heute.plus(tage: -7)) })
            },
            eintrag("dreh_monat", seite: "Dreh", zustand: "Kalender als Monat (der Kopf oben blättert weiter wochenweise), verschobenes Video mit blassem Ursprungstag", modus: .dunkel) {
                Geruest(ort: .dreh).environment(beispiel { $0.waehle(drehAnsicht: .monat) })
            },
            eintrag("dreh_monat_hell", seite: "Dreh", zustand: "Monat, hell", modus: .hell) {
                Geruest(ort: .dreh).environment(beispiel { $0.waehle(drehAnsicht: .monat) })
            },
            eintrag("dreh_verzug", seite: "Dreh", zustand: "Tag mit einem Video im Verzug geöffnet: roter Punkt, „Seit 10 Tagen im Verzug“ nur in der Liste des Tags", modus: .dunkel) {
                Geruest(ort: .dreh).environment(beispiel { $0.waehle(drehTag: BeispielDaten.verzugTag) })
            },
            eintrag("dreh_verzug_hell", seite: "Dreh", zustand: "Verzug, hell", modus: .hell) {
                Geruest(ort: .dreh).environment(beispiel { $0.waehle(drehTag: BeispielDaten.verzugTag) })
            },
            eintrag("dreh_tag_leer", seite: "Dreh", zustand: "D10: leerer Tag in der Zukunft: die freie Fläche ist der Eingang „Video für diesen Tag“", modus: .dunkel) {
                Geruest(ort: .dreh).environment(beispiel { $0.waehle(drehTag: $0.heute.plus(tage: 60)) })
            },
            eintrag("dreh_ohne_termin", seite: "Dreh", zustand: "SL: der Tag mit seinen Videos, darunter der Kopf „Ohne Termin“ mit den offenen Videos ohne Tag, das zuletzt benutzte zuerst („Shop questions“, vor zwei Stunden gedreht); der Kalender bleibt", modus: .dunkel) {
                Geruest(ort: .dreh).environment(mitOhneTermin())
            },
            eintrag("dreh_ohne_termin_hell", seite: "Dreh", zustand: "Videos ohne Termin neben denen des Tags, hell", modus: .hell) {
                Geruest(ort: .dreh).environment(mitOhneTermin())
            },
            eintrag("dreh_nur_ohne_termin", seite: "Dreh", zustand: "SL: kein Video hat einen Termin: der Tag ist leer, darunter „Ohne Termin“ mit drei offenen Videos, das zuletzt benutzte zuerst", modus: .dunkel) {
                Geruest(ort: .dreh).environment(mitOhneTermin(nurOhneTermin: true))
            },
            eintrag("dreh_gross", seite: "Dreh", zustand: "größte Schrift", modus: .dunkel) {
                Geruest(ort: .dreh).dynamicTypeSize(.accessibility3)
            },
            eintrag("dreh_leer", seite: "Dreh", zustand: "leer (kein Kanal): Eingang „Kanal anlegen“", modus: .dunkel) {
                Geruest(ort: .dreh).environment(leer())
            },
        ]
    }

    @MainActor
    private static var baukasten: [KatalogEintrag] {
        [
            eintrag("baukasten_dunkel", seite: "Baukasten", zustand: "Kopf, Karte, Zeile, Leiste unten", modus: .dunkel) { BaukastenSeite() },
            eintrag("baukasten_hell", seite: "Baukasten", zustand: "Kopf, Karte, Zeile, Leiste unten", modus: .hell) { BaukastenSeite() },
            eintrag("baukasten_gross_dunkel", seite: "Baukasten", zustand: "größte Schrift (Bedienungshilfen)", modus: .dunkel) {
                BaukastenSeite().dynamicTypeSize(.accessibility3)
            },
            eintrag("baukasten_knoepfe_gross_dunkel", seite: "Baukasten", zustand: "Knöpfe, größte Schrift", modus: .dunkel) {
                BaukastenKnoepfe().dynamicTypeSize(.accessibility3)
            },
            eintrag("baukasten_stand_dunkel", seite: "Baukasten", zustand: "Stand-Füllung, Folge-Plakette", modus: .dunkel) { BaukastenStand() },
            eintrag("baukasten_stand_hell", seite: "Baukasten", zustand: "Stand-Füllung, Folge-Plakette", modus: .hell) { BaukastenStand() },
            eintrag("baukasten_anzeigen_dunkel", seite: "Baukasten", zustand: "Symbol + Wert, Warn-Zeile, Rückgängig", modus: .dunkel) {
                BaukastenAnzeigen()
            },
            eintrag("baukasten_anzeigen_hell", seite: "Baukasten", zustand: "Symbol + Wert, Warn-Zeile, Rückgängig", modus: .hell) {
                BaukastenAnzeigen()
            },
            eintrag("baukasten_anzeigen_gross_dunkel", seite: "Baukasten", zustand: "Anzeigen, größte Schrift", modus: .dunkel) {
                BaukastenAnzeigen().dynamicTypeSize(.accessibility3)
            },
        ]
    }

    @MainActor
    private static var baukastenTeile: [KatalogEintrag] {
        [
            eintrag("baukasten_knoepfe_dunkel", seite: "Baukasten", zustand: "Knöpfe", modus: .dunkel) { BaukastenKnoepfe() },
            eintrag("baukasten_knoepfe_hell", seite: "Baukasten", zustand: "Knöpfe", modus: .hell) { BaukastenKnoepfe() },
            eintrag("baukasten_farben_dunkel", seite: "Baukasten", zustand: "Farben", modus: .dunkel) { BaukastenFarben() },
            eintrag("baukasten_farben_hell", seite: "Baukasten", zustand: "Farben", modus: .hell) { BaukastenFarben() },
            eintrag("baukasten_schrift_dunkel", seite: "Baukasten", zustand: "Schriften", modus: .dunkel) { BaukastenSchrift() },
            eintrag("baukasten_schrift_hell", seite: "Baukasten", zustand: "Schriften", modus: .hell) { BaukastenSchrift() },
            eintrag("baukasten_blatt_dunkel", seite: "Baukasten", zustand: "Blatt", modus: .dunkel) { BaukastenBlatt() },
            eintrag("baukasten_blatt_hell", seite: "Baukasten", zustand: "Blatt", modus: .hell) { BaukastenBlatt() },
            eintrag("baukasten_uebersicht_dunkel", seite: "Baukasten", zustand: "Bereich, Säulen, Aufklapp-Zeile, Eingang, Aktions-Leiste", modus: .dunkel) {
                BaukastenUebersicht()
            },
            eintrag("baukasten_uebersicht_hell", seite: "Baukasten", zustand: "Bereich, Säulen, Aufklapp-Zeile, Eingang, Aktions-Leiste", modus: .hell) {
                BaukastenUebersicht()
            },
            eintrag("baukasten_plattformen_dunkel", seite: "Baukasten", zustand: "Plattform-Zeichen, Filter, Vergleich, Format-Kacheln", modus: .dunkel) {
                BaukastenPlattformen()
            },
            eintrag("baukasten_plattformen_hell", seite: "Baukasten", zustand: "Plattform-Zeichen, Filter, Vergleich, Format-Kacheln", modus: .hell) {
                BaukastenPlattformen()
            },
            eintrag("baukasten_plattform_zeichen", seite: "Baukasten", zustand: "D12: YT, IG, TT, PI groß, normal und klein nebeneinander; TT und PI als echte Glyphen (Simple Icons), gleich groß und kräftig", modus: .dunkel) {
                BaukastenPlattformZeichen()
            },
        ]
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
            // Ein Eintrag, der selbst einen Zustand mitgibt (z. B. „leer“), behält ihn: der innere gilt.
            AnyView(baue().environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
        }
    }

    /// Die Beispiel-Daten mit einer Einstellung (Filter, Ansicht, Zeitraum …); mit `hervor` ist das erste Format hervorgehoben.
    @MainActor
    private static func beispiel(hervor: Bool = false, _ einstellen: (AppZustand) -> Void = { _ in }) -> AppZustand {
        let zustand = AppZustand.beispiel()
        einstellen(zustand)
        if hervor {
            zustand.hebeHervor(formatId: zustand.kacheln.first?.formatId)
        }
        return zustand
    }

    /// Die Beispiel-Daten mit sieben Formaten (die zwei Beispiel-Formate und fünf erfundene) und je Format einem erfundenen Takt,
    /// damit die Format-Übersicht im Tab Dreh mit der größten Zahl an Kacheln zu sehen ist (Auftrag D7). Feste Kennungen.
    @MainActor
    private static func mitSiebenFormaten(_ daten: AppDaten) -> AppDaten {
        var neu = daten
        guard let kanalId = daten.formate.first?.kanalId ?? daten.kanaele.first?.id else { return neu }
        let erfunden: [(String, String, FormatFarbe, Int, Zeitraum)] = [
            ("Werkstatt-Tipps", "W", .tuerkis, 2, .woche),
            ("Material-Check", "M", .gruen, 1, .woche),
            ("Fragen an Nathan", "F", .sand, 4, .monat),
            ("Vorher Nachher", "V", .pink, 1, .monat),
            ("Wortlos Extra", "X", .blau, 2, .woche),
        ]
        for (nummer, zeile) in erfunden.enumerated() {
            let kennung = Kennung(text: "d7f0a1b2-0000-4000-8000-4000000000" + String(10 + nummer))
            neu.formate.append(Format(
                id: kennung ?? Kennung(), kanalId: kanalId, name: zeile.0, farbe: zeile.2, kuerzel: zeile.1,
                taktZiel: TaktZiel(anzahl: zeile.3, zeitraum: zeile.4),
                vorlage: Vorlage(bildformat: .hoch, zielLaengeMs: 60_000)))
        }
        return neu
    }

    /// Die Beispiel-Daten mit sieben Formaten (siehe `mitSiebenFormaten`) und den Beispiel-Zahlen.
    @MainActor
    private static func siebenFormate() -> AppZustand {
        AppZustand(daten: mitSiebenFormaten(BeispielDaten.laden(bundle: .main)), festesJetzt: BeispielDaten.jetzt, mitBeispielZahlen: true)
    }

    /// Die Beispiel-Daten mit erfundenen Videos in der laufenden Woche: 1 bis 9 Videos je Tag (Mo bis Fr, Sa, So), damit die Punkte
    /// je Tag in allen Fällen zu sehen sind. Feste Kennungen, damit die Reihenfolge in jedem Bild gleich ist.
    @MainActor
    private static func volleWoche(_ einstellen: (AppZustand) -> Void = { _ in }) -> AppZustand {
        var daten = mitSiebenFormaten(BeispielDaten.laden(bundle: .main))
        let kanalId = daten.videos.first?.kanalId ?? Kennung()
        let formatId = daten.formate.first?.id
        let heute = AppZustand(daten: daten, festesJetzt: BeispielDaten.jetzt, mitBeispielZahlen: false).heute
        let montag = heute.montag
        let anzahlen = [1, 3, 4, 6, 7, 9, 2]
        for (versatz, anzahl) in anzahlen.enumerated() {
            for nummer in 1...anzahl {
                let kennung = Kennung(text: "e7a0b1c2-0000-4000-8000-3" + String(versatz) + String(nummer) + "000000000")
                daten.videos.append(Video(
                    id: kennung ?? Kennung(), kanalId: kanalId, formatId: formatId,
                    titel: "Probe " + String(versatz + 1) + "." + String(nummer), art: .short, folgeNummer: 20 + nummer,
                    termin: montag.plus(tage: versatz), angelegtAm: Zeitpunkt(millisekunden: 1_796_800_000_000)))
            }
        }
        let zustand = AppZustand(daten: daten, festesJetzt: BeispielDaten.jetzt, mitBeispielZahlen: false)
        einstellen(zustand)
        return zustand
    }

    /// Auftrag SL: Die Beispiel-Daten mit drei erfundenen offenen Videos ohne Termin; „Shop questions“ wurde vor zwei Stunden
    /// gedreht und steht darum unter „Ohne Termin“ zuerst. Mit `nurOhneTermin` sind es nur diese drei (kein Video hat einen
    /// Termin). Feste Kennungen, damit die Reihenfolge in jedem Bild gleich ist.
    @MainActor
    private static func mitOhneTermin(nurOhneTermin: Bool = false) -> AppZustand {
        let basis = BeispielDaten.laden(bundle: .main)
        var daten = nurOhneTermin
            ? AppDaten(nutzer: basis.nutzer, kanaele: basis.kanaele, formate: basis.formate, videos: [], plaene: [])
            : basis
        let kanalId = basis.videos.first?.kanalId ?? Kennung()
        let formatId = basis.formate.first?.id
        let jetzt = BeispielDaten.jetzt.millisekunden
        let tag = 86_400_000
        let titel = ["Sanding the edges", "Melting the scrap", "Shop questions"]
        for (stelle, name) in titel.enumerated() {
            let kennung = Kennung(text: "e7a0b1c2-0000-4000-8000-5" + String(stelle) + "0000000000") ?? Kennung()
            daten.videos.append(Video(
                id: kennung, kanalId: kanalId, formatId: formatId, titel: name, art: .short,
                angelegtAm: Zeitpunkt(millisekunden: jetzt - (stelle + 3) * tag)))
            guard stelle == titel.count - 1 else { continue }
            let start = Zeitpunkt(millisekunden: jetzt - 2 * 3_600_000)
            daten.drehs.append(DrehMitEreignissen(
                dreh: Dreh(
                    id: Kennung(text: "e7a0b1c2-0000-4000-8000-590000000000") ?? Kennung(), videoId: kennung, nummer: 1,
                    art: .inEinemDurch, teilIds: [], start: start,
                    ende: Zeitpunkt(millisekunden: start.millisekunden + 300_000)),
                ereignisse: []))
        }
        return AppZustand(daten: daten, festesJetzt: BeispielDaten.jetzt, mitBeispielZahlen: !nurOhneTermin)
    }

    /// Das Format mit den meisten Videos der Beispiel-Daten (für das Bild der Format-Seite).
    @MainActor
    private static func erstesFormat() -> Kennung? {
        AppZustand.beispiel().kacheln.first?.formatId
    }

    /// Der Weg zu einem Video mit Shorts in den Beispiel-Daten: sein Ordner, dann das Video. Gibt es keins, bleibt es beim ersten Format.
    @MainActor
    private static func shortsPfad() -> [ArchivSchritt] {
        let alle = AppZustand.beispiel().archivVideos
        guard let originalId = alle.compactMap(\.originalId).first,
            let original = alle.first(where: { $0.videoId == originalId })
        else { return [.ordner(erstesFormat()?.text ?? Archiv.ordnerEinzeln)] }
        return [.ordner(original.formatId?.text ?? Archiv.ordnerEinzeln), .video(originalId)]
    }

    /// Der Name des ersten Formats im Archiv der Beispiel-Daten (für das Bild „auf ein Format gefiltert“).
    @MainActor
    private static func ersterFormatName() -> String? {
        Archiv.gruppen(AppZustand.beispiel().archivVideos).first?.name
    }

    /// Ein Konto mit einem Kanal, dessen Name nicht in den Kopf passt, ohne Video.
    @MainActor
    private static func langerName() -> AppZustand {
        let kanal = Kanal(name: "Werkstatt am Fluss mit Nathan", spracheVideos: "de")
        let daten = AppDaten(nutzer: nil, kanaele: [kanal], formate: [], videos: [], plaene: [])
        return AppZustand(daten: daten, festesJetzt: BeispielDaten.jetzt)
    }

    /// Auftrag PE: Die Beispiel-Daten (Kanal, Videos), aber ohne eine einzige Zahl, wie auf dem iPhone vor dem ersten Abruf.
    @MainActor
    private static func ohneZahlen() -> AppZustand {
        AppZustand(daten: BeispielDaten.laden(bundle: .main), festesJetzt: BeispielDaten.jetzt, mitBeispielZahlen: false)
    }

    /// Ein Konto ohne Kanal und ohne Video, mit derselben festen Uhr.
    @MainActor
    private static func leer() -> AppZustand {
        AppZustand(daten: .leer, festesJetzt: BeispielDaten.jetzt)
    }
}
