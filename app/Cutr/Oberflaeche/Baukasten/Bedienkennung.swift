import Foundation

/// Alle Kennungen, unter denen der Bedien-Test (die Vorführung, `app/CutrVorfuehrung/`) Knöpfe der App findet.
/// Die Kennungen stehen **nur hier**: Die App setzt sie mit `.accessibilityIdentifier(Bedienkennung.…)`, die Vorführung
/// sucht mit denselben Namen (die Datei gehört auch zum Ziel `CutrVorfuehrung`, siehe `app/project.yml`).
/// So können beide nicht auseinanderlaufen. Nur Foundation, damit die Datei in beiden Zielen übersetzt.
enum Bedienkennung {
    static let tabDashboard = "tab_dashboard"
    static let tabVideos = "tab_videos"
    static let tabDreh = "tab_dreh"
    static let tabKanal = "tab_kanal"

    static let kanalWahl = "kanal_wahl"
    /// Ein Kanal in der aufgeklappten Pille (nur die anderen; der gewählte steht als `kanalWahl` oben). Die Kennung kommt aus der
    /// Kennung des Kanals (`Kennung.text`; diese Datei kennt den Kern nicht), nie aus seinem sichtbaren Namen (der ändert sich, kann doppelt sein und Sonderzeichen haben).
    static func kanal(kennung: String) -> String { kanalPraefix + kennung }
    static let kanalPraefix = "kanal_eintrag_"
    static let kanalHinzufuegen = "kanal_hinzufuegen"
    /// Die leere Fläche hinter der offenen Pille: Ein Tipp daneben schließt sie.
    static let kanalZu = "kanal_zu"
    static let konto = "konto"

    static let plattformFilter = "plattform_filter"
    /// Ein Chip des Filters; `plattform` ist der Wert von `Plattform.rawValue`, nil = „Gesamt“.
    static func plattform(_ plattform: String?) -> String { "plattform_" + (plattform ?? "gesamt") }
    static let plattformGesamt = Bedienkennung.plattform(nil)
    static let plattformInstagram = Bedienkennung.plattform("instagram")

    static let formatPraefix = "format_eintrag_"
    /// Die Kachel eines Formats; `nil` = „Einzeln“ (Videos ohne Format).
    static func format(kennung: String?) -> String { formatPraefix + (kennung ?? "einzeln") }

    static let weitere = "weitere"
    static let hauptknopfNaechstes = "hauptknopf_naechstes"

    /// Dashboard: der Knopf in der Ecke der Zahlen-Box, er führt zur Seite Verlauf.
    static let verlaufKnopf = "verlauf_knopf"
    /// Ein Zeitraum auf der Seite Verlauf; `roh` ist `VerlaufZeitraum.rawValue`.
    static func zeitraum(_ roh: String) -> String { "zeitraum_" + roh }
    static func verlaufWert(_ roh: String) -> String { "verlauf_wert_" + roh }
    static let zeitraum30Tage = zeitraum("tage30")
    /// Liste / Raster: auf der Seite Videos und im Tab Kanal.
    static let videosListe = "videos_liste"
    static let videosRaster = "videos_raster"
    /// Die Leiste „… hervorgehoben“ und ihr Knopf „Beenden“ (langes Drücken auf ein Video).
    static let hervorhebungLeiste = "hervorhebung_leiste"
    static let hervorhebungBeenden = "hervorhebung_beenden"
    /// Die Kachel „Neues Format“ (Raster) bzw. Zeile (Liste) auf der Seite Videos.
    static let neuesFormat = "format_neu"
    /// Auf der Seite eines Formats: ＋ bzw. Eingang „Neues Video“.
    static let neuesVideoImFormat = "format_neues_video"
    static let neuesVideoImKanal = "kanal_neues_video"
    /// Eine Plattform im Tab Kanal; `roh` ist `PlattformArt.rawValue`.
    static func kanalPlattform(_ roh: String) -> String { "kanal_plattform_" + roh }
    /// „Gesamt“ in der Wahl im Tab Kanal, die Zeile „Konto öffnen“ einer Plattform und der Eintrag „Bestes Video“.
    static let kanalGesamt = "kanal_gesamt"
    static let kanalGesamtProfil = "kanal_gesamt_profil"
    static func kanalKonto(_ roh: String) -> String { "kanal_konto_" + roh }
    static let kanalTikTok = kanalPlattform("tiktok")
    static let kanalInstagram = kanalPlattform("instagram")
    /// Ein Video (Zeile oder Feld): die Kennung des Videos, nicht sein Titel. Zum langen Drücken und Öffnen in der Vorführung.
    static func video(kennung: String) -> String { videoPraefix + kennung }
    static let videoPraefix = "video_eintrag_"

    /// Neues Video (Blatt): ein Format wählen (`nil` = Einzeln).
    static func drehFormat(kennung: String?) -> String { "dreh_format_" + (kennung ?? "einzeln") }

    static let rueckgaengig = "rueckgaengig"
    static let blattSchliessen = "blatt_schliessen"
    /// „Abbrechen“ in der Bestätigung (`bestaetigung(...)`); den Knopf für die Handlung benennt die Seite.
    static let bestaetigungAbbrechen = "bestaetigung_abbrechen"
    /// Die Bestätigungen auf der Konto-Seite: der Knopf, der wirklich abmeldet bzw. den Server ändert.
    static let kontoAbmeldenBestaetigen = "konto_abmelden_bestaetigen"
    static let kontoServerAendernBestaetigen = "konto_server_aendern_bestaetigen"

    /// Die Aufklapp-Zeile „weitere“ auf der Seite Dreh und die beiden Muster im Baukasten (kein Knopf der App).
    static let aufklapper = "aufklapper"
    static let musterPlus = "plus_muster"
    static let musterEingang = "muster_eingang"
    static let musterAdresse = "muster_adresse"
    static let musterEmail = "muster_email"
    static let musterZiffern = "muster_ziffern"
    /// Die Plätze der Muster-Schalter im Baukasten (Nummer 1 bis 5).
    static func musterSchalter(_ nummer: Int) -> String { "muster_schalter_\(nummer)" }

    // MARK: Anlegen (Auftrag VA2)

    /// Das Blatt „Kanal hinzufügen“: Name, eine Plattform (je Plattform ein Chip), Hauptknopf.
    static let kanalName = "kanal_name"
    static func kanalPlattformWahl(_ roh: String) -> String { "kanal_plattform_wahl_" + roh }
    static let kanalAnlegen = "kanal_anlegen"
    /// Erste Formate auf der Seite „Kanal hinzufügen“: Name und Kürzel je Zeile, „Format hinzufügen“.
    static func kanalFormatName(_ index: Int) -> String { "kanal_format_name_\(index)" }
    static func kanalFormatKuerzel(_ index: Int) -> String { "kanal_format_kuerzel_\(index)" }
    static let kanalFormatNeu = "kanal_format_neu"
    /// Auftrag PE: eine Zeile bei „Erste Formate“ wieder entfernen.
    static func kanalFormatWeg(_ index: Int) -> String { "kanal_format_weg_\(index)" }
    /// Der Eingang „Kanal anlegen“ auf den Seiten, wenn es noch keinen Kanal gibt (er öffnet das Blatt; der Hauptknopf im Blatt ist `kanalAnlegen`).
    static let kanalNeu = "kanal_neu"
    /// Das Blatt „Neues Format“: Name, Kürzel, Hauptknopf.
    static let formatName = "format_name"
    static let formatKuerzel = "format_kuerzel"
    static let formatAnlegen = "format_anlegen"
    /// Das Blatt „Neues Video“: Titel, Hauptknopf.
    static let videoTitel = "video_titel"
    static let videoAnlegen = "video_anlegen"
    /// Auftrag OP: „Losfilmen“ im Blatt „Neues Video“ (legt an und öffnet die Kamera).
    static let videoLosfilmen = "video_losfilmen"
    /// Der Satz „nicht übernommen“ auf der Seite und sein Knopf „Gelesen“.
    static let abgelehntGelesen = "abgelehnt_gelesen"

    // MARK: Ändern und Papierkorb (Auftrag E09)

    /// Die Einstiege „Ändern“ auf den Seiten von Kanal, Format und Video (sie öffnen je ein Blatt).
    static let kanalAendern = "kanal_aendern"
    static let formatAendern = "format_aendern"
    static let videoAendern = "video_aendern"
    /// Das Blatt „Kanal ändern“: Name, Sprache (je Sprache ein Platz), Hauptknopf.
    static let kanalAendernName = "kanal_aendern_name"
    static func kanalAendernSprache(_ roh: String) -> String { "kanal_aendern_sprache_" + roh }
    static let kanalAendernSpeichern = "kanal_aendern_speichern"
    /// Das Blatt „Format ändern“: Name, Takt (Anzahl und Zeitraum), Länge, Hoch/Quer, Hauptknopf.
    static let formatAendernName = "format_aendern_name"
    static func formatAendernTakt(_ anzahl: Int) -> String { "format_aendern_takt_\(anzahl)" }
    static func formatAendernZeitraum(_ roh: String) -> String { "format_aendern_zeitraum_" + roh }
    static func formatAendernLaenge(_ minuten: Int) -> String { "format_aendern_laenge_\(minuten)" }
    static func formatAendernForm(_ roh: String) -> String { "format_aendern_form_" + roh }
    static let formatAendernSpeichern = "format_aendern_speichern"
    /// Das Blatt „Video ändern“: Name, Termin (früher, später, kein Termin), Sprech-Art, Hauptknopf.
    static let videoAendernName = "video_aendern_name"
    static let videoAendernTerminFrueher = "video_aendern_termin_frueher"
    static let videoAendernTerminSpaeter = "video_aendern_termin_spaeter"
    static let videoAendernTerminKein = "video_aendern_termin_kein"
    static func videoAendernSprechArt(_ roh: String) -> String { "video_aendern_sprech_art_" + roh }
    static let videoAendernSpeichern = "video_aendern_speichern"
    /// Papierkorb: der Knopf auf der Seite des Videos, der Eingang zur Liste, „Zurückholen“ in der Liste.
    static let papierkorbHinein = "papierkorb_hinein"
    static let papierkorbListe = "papierkorb_liste"
    static func papierkorbZurueck(_ video: String) -> String { "papierkorb_zurueck_" + video }

    // MARK: Probe am iPhone (Auftrag VG1)

    static let probeVorschau = "probe_vorschau"
    static let probeWeg = "probe_weg"
    static let probeSchrift = "probe_schrift"
    /// Ein Platz in den Schaltern „Weg“ und „Schrift“ der Probe.
    static func probeWegPlatz(_ roh: String) -> String { "probe_weg_" + roh }
    static func probeSchriftPlatz(_ stufe: Int) -> String { "probe_schrift_\(stufe)" }
    /// Auswahl der Sprache und der Art des Durchgangs (E02) und ihre Plätze (Rohwerte: „de“, „en“; „ablesen“, „frei“, „lang“).
    static let probeSprache = "probe_sprache"
    static let probeArt = "probe_art"
    /// G2 (A13): der Satz, wozu die Probe-Seite da ist.
    static let probeErklaerung = "probe_erklaerung"
    static func probeSprachePlatz(_ roh: String) -> String { "probe_sprache_" + roh }
    static func probeArtPlatz(_ roh: String) -> String { "probe_art_" + roh }
    /// Die drei Schritte der Anleitung vor dem Start.
    static func probeAnleitungSchritt(_ nummer: Int) -> String { "probe_anleitung_\(nummer)" }
    static let probeText = "probe_text"
    static let probeStartStopp = "probe_start_stopp"
    static let probeNochmal = "probe_nochmal"
    static let probeWeiter = "probe_weiter"
    static let probeMerken = "probe_merken"
    static let probeWerte = "probe_werte"
    static let probeStatus = "probe_status"

    // MARK: Design-Runde 6 (Auftrag D5)

    /// Bedienstellen der neuen Seiten: je Ort ein Namensraum, die Stelle schreibt die Seite selbst („stand_gedreht“, „tag_3“ …).
    /// So bleibt jede Kennung an einer Stelle erklärt, und die Seiten stoßen sich nicht an dieser Datei.
    static func videoSeite(_ stelle: String) -> String { "video_seite_" + stelle }
    static func aufnahme(_ stelle: String) -> String { "aufnahme_" + stelle }
    /// Auftrag FP: die Film-Seite (Dreh und Schnitt).
    static func film(_ stelle: String) -> String { "film_" + stelle }
    static func drehTab(_ stelle: String) -> String { "dreh_tab_" + stelle }
    static func kanalTab(_ stelle: String) -> String { "kanal_tab_" + stelle }
    static func bibliothek(_ stelle: String) -> String { "bibliothek_" + stelle }
    /// Archiv: die Reihen der Filter-Chips (Ort/Format/Art und Tätigkeit) und ein Chip darin; ein Eintrag (Clip, Sound).
    static let archivReiheOrt = "ort"
    static let archivReiheTaetigkeit = "taetigkeit"
    static func archivFilter(reihe: String, wert: String) -> String { "archiv_filter_" + reihe + "_" + wert }
    static func archivEintrag(_ eintrag: String) -> String { "archiv_eintrag_" + eintrag }
    /// Ein Ordner im Archiv (Kennung aus dem Kern: Format, Tätigkeit, Ort oder Art).
    static func archivOrdner(_ ordner: String) -> String { "archiv_ordner_" + ordner }
    /// Der kleine Filter unter der Wahl der Art („ordner“, „ort“, „chronologisch“).
    static func archivSicht(_ sicht: String) -> String { "archiv_sicht_" + sicht }
    /// Ein Schritt zurück in der Ordner-Ansicht.
    static let archivZurueck = "archiv_zurueck"
    /// Die Kennung eines Eintrags im Archiv: ein Video hat die Kennung seiner Zeile, Clips und Sounds die ihres Eintrags.
    static func archivKennung(videoId: String?, eintrag: String) -> String {
        if let videoId { return video(kennung: videoId) }
        return archivEintrag(eintrag)
    }
    static func rhythmus(_ stelle: String) -> String { "rhythmus_" + stelle }

    // MARK: Anmelden und Konto (Auftrag VA1)

    /// Die Eingabefelder der drei Schritte.
    static let anmeldenServer = "anmelden_server"
    static let anmeldenEmail = "anmelden_email"
    static let anmeldenCode = "anmelden_code"
    /// Der Hauptknopf (in jedem Schritt derselbe Platz: „Weiter“, „Code senden“, „Anmelden“).
    static let anmeldenWeiter = "anmelden_weiter"
    static let anmeldenCodeNeu = "anmelden_code_neu"
    static let anmeldenAndereEmail = "anmelden_andere_email"
    static let anmeldenServerAendern = "anmelden_server_aendern"
    /// Auf der Konto-Seite.
    static let kontoAbmelden = "konto_abmelden"

    // MARK: Video-Seite löst aus (Auftrag E01)

    /// Der Eintrag „Claude verbinden“ und der Knopf „Server ändern“ auf der Konto-Seite.
    static let kontoClaude = "konto_claude"
    static let kontoServerAendern = "konto_server_aendern"
    /// Auftrag PE: „Fehlerbericht teilen“ im Konto.
    static let kontoFehlerbericht = "konto_fehlerbericht"
    /// Auftrag DN: Apples Teilen-Fenster, das danach aufgeht.
    static let kontoTeilenFenster = "konto_teilen_fenster"
    /// Im Schritt Server: die vorgegebene Adresse einsetzen.
    static let anmeldenServerVorgabe = "anmelden_server_vorgabe"
    /// Die Seite „Claude verbinden“; die Stelle schreibt die Seite selbst („adresse“, „kopieren“, „liste“, „trennen_<id>“).
    static func claudeVerbinden(_ stelle: String) -> String { "claude_verbinden_" + stelle }

    // MARK: Design-Runde 9 (Auftrag D9)

    /// Das ✕ im ⓘ-Pop-up (`InfoFenster`).
    static let infoZu = "info_zu"
    /// Der ⓘ-Knopf auf einer Seite; `ort` = „dreh“, „aufnahme“ …
    static func info(_ ort: String) -> String { "info_" + ort }
    /// Die Suchleiste ganz oben im Archiv.
    static let archivSuche = "archiv_suche"
    /// Der zurückhaltende Ort-Filter im Kopf des Archivs (nur Clips).
    static let archivOrtKnopf = "archiv_ort_knopf"
    /// Eine Zeile in der Liste des Ort-Filters; nil = „Alle Orte“.
    static func archivOrtWert(_ name: String?) -> String { "archiv_ort_" + (name ?? "alle") }
    /// Das ✕ in der Suchleiste (Suche leeren).
    static let archivSucheLeeren = "archiv_suche_leeren"

    // MARK: Design-Runde 10 (Auftrag D10)

    /// Die Plan-Seite (Kapitel → Szene → Abschnitt) und die Seite „Plan erstellen“; die Stelle schreibt die Seite selbst.
    static func planSeite(_ stelle: String) -> String { "plan_seite_" + stelle }
    static func planErstellen(_ stelle: String) -> String { "plan_erstellen_" + stelle }
    /// Die Seite „Schneiden“ (Schnitt-Seite, D11): `drehen`, `leer`, Reihen (`reihe_stuecke`, `stueck_<n>`, `zeiger`, `strich_<n>`),
    /// Knöpfe (`take`, `kamera`, `uebergang`, `teilen`, `stelle_raus`, `raus`, `sichern`), Blätter (`take_<n>`, `kamera_<k>`, …).
    static func schneiden(_ stelle: String) -> String { "schneiden_" + stelle }
    /// „Film sichern“ auf der Schnitt-Fläche (SN): `abbrechen`, `nochmal`, `fotos`.
    static func filmSichern(_ stelle: String) -> String { "film_sichern_" + stelle }
    /// Die Take-Seiten (DA14): Bibliothek (`takes_…`), Vorschau (`takes_vorschau_…`), Bitte prüfen (`takes_pruefen_…`).
    /// Die Stelle trägt, wo nötig, die Kennung des Takes oder Stücks (`takes_waehlen_<take>`).
    static func takes(_ stelle: String) -> String { "takes_" + stelle }
    /// Auftrag E06: der Spieler (Take auf der Dreh-Seite, Rohschnitt auf „Schneiden“): `spielen`, `regler`, `zeit`, `live`, `zurueck`, `weiter`, `bild`, `streifen`.
    static func wiedergabe(_ stelle: String) -> String { "wiedergabe_" + stelle }
    /// Ein Feld im Blatt „Neues Video“; `teil` ist `NeuesVideoFeld.kennungTeil`.
    static func neuesVideoFeld(_ teil: String) -> String { "neues_video_feld_" + teil }
    /// Der Umschalter Liste/Kacheln ganz oben im Archiv (gilt für Videos, Clips und Sounds).
    static let archivDarstellung = "archiv_darstellung"
    /// Der Umschalter Woche/Monat in der Rhythmus-Box; `roh` ist `Zeitraum.rawValue`.
    static func rhythmusZeitraum(_ roh: String) -> String { "rhythmus_zeitraum_" + roh }
    /// Ein Teil des Menüs „Weitere Optionen“ der Aufnahme; `roh` ist `AufnahmeMenueTeil.rawValue`.
    static func aufnahmeMenue(_ roh: String) -> String { "aufnahme_menue_" + roh }
    /// Ein Ziehgriff zwischen den Bereichen der Aufnahme; `roh` ist `AufnahmeGriff.rawValue`.
    static func aufnahmeGriff(_ roh: String) -> String { "aufnahme_griff_" + roh }
    /// Die Fläche, auf der die vier Tabs nebeneinander liegen (Wischen wechselt den Tab).
    static let tabSeiten = "tab_seiten"
    /// Die Pille, die zum Pop-up wächst, und das Pop-up selbst; `ort` = „archiv_ort“ …
    static func popupPille(_ ort: String) -> String { "popup_pille_" + ort }

    /// Auftrag E05: die Seite „Geräte“ (Regie und Kamera). Die Stelle schreibt die Seite selbst („koppeln“, „code“, „zeile_B“ …).
    static func geraete(_ stelle: String) -> String { "geraete_" + stelle }
}
