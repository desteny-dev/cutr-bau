import Foundation
import Observation
import DrehKern

/// Die Daten, die die App zeigt: Konto (Nutzer), Kanäle, Formate, Videos, Pläne, Post-Blätter und Post-Läufe.
/// Auf dem iPhone kommen sie aus dem Abgleich mit dem Server (Auftrag 11); für Bilder und Tests aus `beispiele/day13/`.
struct AppDaten: Sendable {
    var nutzer: Nutzer?
    var kanaele: [Kanal]
    var formate: [Format]
    var videos: [Video]
    var plaene: [Plan]
    /// Post-Blätter und Post-Läufe: Aus ihnen ergibt sich mit, welchen Stand das Bild eines Videos zeigt (`BildStand`).
    var postblaetter: [PostBlatt] = []
    var postlaeufe: [PostLauf] = []
    /// Aufrufe je Video (alle Plattformen); fehlt ein Video, gibt es zu ihm keine Zahlen.
    var videoAufrufe: [Kennung: Int] = [:]
    /// Die Drehs mit ihren Ereignissen; aus ihnen rechnet der Kern, welche Teile einen brauchbaren Take haben (`Bestand`).
    var drehs: [DrehMitEreignissen] = []
    /// Sätze zu Schritten, die der Server abgelehnt hat (Auftrag VA2): Sie stehen als Warn-Zeile, bis sie gelesen sind.
    var abgelehnt: [String] = []
    /// Auftrag E01: Die Aufträge an Claude (aus dem Abgleich); aus ihnen folgt der Stand der Seite „Plan erstellen“.
    var auftraege: [AuftragStand] = []
    /// Auftrag E06: Die Schnitt-Dokumente (Haupt-Kamera, Ton-Gerät, Korrekturen); aus ihnen und den Drehs rechnet der Kern den Film.
    var schnitte: [SchnittDokument] = []
    /// Auftrag PE: die Orte (aus dem Abgleich); der Plan-Editor bietet sie je Stück an.
    var orte: [Ort] = []

    static let leer = AppDaten(nutzer: nil, kanaele: [], formate: [], videos: [], plaene: [])

    /// Der Bestand dieser Daten: je Video der Stand und der Stand am Bild, vom Kern gerechnet (Auftrag VK1). Nichts davon wird
    /// gespeichert oder von Hand gesetzt.
    var bestand: Bestand {
        Bestand(videos: videos, plaene: plaene, drehs: drehs, blaetter: postblaetter, laeufe: postlaeufe)
    }

    /// Die Daten aus den Dokumenten des Abgleichs (`AbgleichDienst.dokumente`, Auftrag 11). Die Drehs mit ihren Ereignissen
    /// kommen aus `AbgleichDienst.drehsMitEreignissen()` (Auftrag E03); ohne sie zählen Drehs ohne Ereignisse.
    /// - Parameter drehs: die Drehs samt Ereignissen aus der Ereignis-Datei; nil = Drehs aus den Dokumenten, ohne Ereignisse.
    /// - Parameter abgelehnt: die Schritte, die der Server abgelehnt hat (`AbgleichDienst.nichtUebernommen`); gezeigt werden nur die
    ///   mit einem Satz, den man zeigen darf.
    static func aus(
        dokumente: [Dokument], nutzer: Nutzer?, abgelehnt: [NichtUebernommen] = [], auftraege: [AuftragStand] = [],
        drehs: [DrehMitEreignissen]? = nil
    ) -> AppDaten {
        var daten = AppDaten(nutzer: nutzer, kanaele: [], formate: [], videos: [], plaene: [])
        for dokument in dokumente {
            switch dokument {
            case .kanal(let kanal): daten.kanaele.append(kanal)
            case .format(let format): daten.formate.append(format)
            case .video(let video): daten.videos.append(video)
            case .plan(let plan): daten.plaene.append(plan)
            case .dreh(let dreh): daten.drehs.append(DrehMitEreignissen(dreh: dreh, ereignisse: []))
            case .schnitt(let schnitt): daten.schnitte.append(schnitt)
            case .ort(let ort): daten.orte.append(ort)
            case .postblatt: break
            }
        }
        if let drehs { daten.drehs = drehs }
        daten.abgelehnt = abgelehnt.compactMap(AnlegeSaetze.satz)
        daten.auftraege = auftraege
        return daten
    }
}

/// Ein Ordner auf der Seite Videos: ein Format (oder „Einzeln“) mit seinen Videos in der Reihenfolge des Kerns.
struct VideoOrdner: Identifiable, Sendable {
    /// Das Format; nil = „Einzeln“ (Videos ohne Format).
    let format: Format?
    let eintraege: [OrdnerEintrag]

    var id: Kennung? { format?.id }

    var name: String { format?.name ?? "Einzeln" }

    /// „1 Video“ · „8 Videos“ (Wortlaut aus dem Kern).
    var anzahlText: String {
        Formate.anzahlText(eintraege.count)
    }
}

/// Zustand der App: der gewählte Kanal, die Daten aus dem Abgleich und die Zahlen der Übersicht auf Start.
@MainActor
@Observable
final class AppZustand {
    private(set) var daten: AppDaten
    /// Der Bestand zu `daten` (Stand und Stand am Bild je Video, vom Kern). Wird mit jedem neuen Stand der Daten neu gerechnet.
    private(set) var bestand: Bestand
    private(set) var gewaehlteKanalId: Kennung?
    /// Auftrag WG: wo sich die App den selbst gewählten Kanal über den Neustart merkt (auf dem iPhone die Einstellungen);
    /// nil = nirgends (Katalog, Bilder, Beispiel).
    var kanalMerker: KanalMerker?
    /// Echte Zahlen der Übersicht (Follower, Aufrufe je Tag); nil, solange es keine gibt.
    private(set) var echteUebersicht: UebersichtZahlen?
    /// Was Start zeigt: alle Plattformen zusammen oder eine (der Filter, gilt für die ganze Seite).
    private(set) var zahlenAuswahl: ZahlenAuswahl = .gesamt
    /// Fester Zeitpunkt für Bilder, Tests und die Vorführung; nil = die Uhr des iPhones.
    let festesJetzt: Zeitpunkt?
    /// Wahr nur in Bildern, Tests und der Vorführung: Dann zeigt Start erfundene Zahlen (ohne Hinweis).
    /// Auf dem iPhone steht dort nie etwas Erfundenes: Ohne echte Zahlen bleibt die Box leer.
    let mitBeispielZahlen: Bool
    /// Anmeldung und Abgleich (Auftrag VA1). Nur auf dem iPhone; im Beispiel-Modus (`-beispiel`) und in den Bildern nil:
    /// Dort gibt es nie eine Anmeldung.
    var anmeldung: AnmeldeZustand?
    /// Auftrag E05: die Seite „Geräte“ (Rolle, Kopplung, Verbindung). In Bildern und im Beispiel-Modus nur ein Bild-Dienst ohne Netz.
    var geraete: GeraeteDienst
    /// Auftrag SN: „Film sichern“ je Video. Es lebt hier statt auf der Schnitt-Seite: Verlässt man sie, läuft das Sichern weiter,
    /// und kommt man zurück, sieht man den Fortschritt (`filmSicherer(fuer:)`).
    @ObservationIgnored var filmSichernJeVideo: [Kennung: FilmSicherer] = [:]

    // MARK: Ansichten (nur Darstellung, nichts davon wird gespeichert)

    /// Liste oder Raster auf der Seite Videos.
    private(set) var videosAnsicht: AnsichtArt = .raster
    /// Die Plattform im Tab Kanal; nil = die erste, die der Kanal hat.
    private(set) var kanalPlattformWahl: PlattformArt?
    /// Zeigt der Tab Kanal „Gesamt“ (alle Plattformen zusammen)? Beim Start und nach einem Kanalwechsel ja.
    private(set) var kanalGesamtGewaehlt = true
    /// Der Zeitraum auf der Seite Verlauf.
    private(set) var verlaufZeitraum: VerlaufZeitraum = .tage30
    /// Der Wert im Blick auf der Seite Verlauf: Aufrufe oder Follower (immer nur einer).
    private(set) var verlaufWert: VerlaufWert = .aufrufe
    /// Langes Drücken auf ein Video: Alle Videos dieses Formats stehen vorn, die übrigen sind gedimmt.
    private(set) var hervorhebung: Hervorhebung?
    /// Tab Dreh (Auftrag D5): Woche oder Monat, und der Tag, den man im Streifen oder Kalender gewählt hat (nil = heute).
    private(set) var drehAnsicht: KalenderAnsicht = .woche
    private(set) var drehTag: Kalendertag?
    /// Rhythmus (Dashboard und Tab Dreh): `false` = die heutige Ansicht („2 von 3 diese Woche“), `true` = Kalender oder Liste.
    private(set) var rhythmusKalender = false
    /// Der Zeitraum der Kalender-Ansicht; nil = der Zeitraum, den der Kern aus dem Rhythmus wählt (`RhythmusAnsicht.passend`).
    private(set) var rhythmusZeitraumWahl: KalenderAnsicht?
    /// Auftrag D10: Der Rhythmus der Ansicht „Heute“ als Woche oder Monat; nil = der Vorschlag des Kerns (`RhythmusZeitraum.vorschlag`).
    private(set) var rhythmusTaktWahl: Zeitraum?
    /// Welches Blatt zum Anlegen offen ist (Kanal, Format, Video); nil = keins. Die Blätter hängen am Gerüst.
    var anlegeBlatt: AnlegeBlatt?
    /// Auftrag PE: Wie viele Ordner im Archiv offen sind. Die Ordner liegen in der Seite, nicht im Navigations-Stapel; ohne diese
    /// Zahl wüsste die Leiste nicht, dass ein Tipp auf den Archiv-Tab zurück zur Grundansicht führen soll.
    var archivOrdnerTiefe = 0
    /// Auftrag PE: Steigt bei jedem Tipp auf den Archiv-Tab, der zurück zur Grundansicht führt; das Archiv schließt dann seine Ordner.
    var archivZurWurzel = 0
    /// Auftrag E09: Der Hinweis „… liegt jetzt im Papierkorb“ mit „Rückgängig“ (5 s) und was „Rückgängig“ tut. Er hängt am Gerüst,
    /// weil die Seite des Videos danach schon zu ist.
    var papierkorbHinweis: RueckgaengigEintrag?
    var papierkorbWende: PapierkorbWende?
    /// Das zuletzt angelegte Video: Das Gerüst öffnet seine Seite und setzt den Wert zurück.
    var angelegtesVideo: Kennung?
    /// Auftrag E01: Welche Seite nach dem Anlegen aufgeht (Wahl „Direkt drehen“ oder „Erst planen“); sonst die Seite des Videos.
    var angelegtesVideoWeg: NachAnlegen = .videoSeite
    /// Auftrag E01: „Drehen“ auf der Seite eines Videos: Das Gerüst wechselt in den Tab Dreh und setzt den Wert zurück.
    var drehWunsch: Kennung?
    /// Auftrag OP: „Stück dazufilmen“ auf der Seite eines Videos mit Plan: wie `drehWunsch`, aber jede Aufnahme wird ein neues Stück.
    var dazufilmenWunsch: Kennung?
    /// Auftrag WG: „Schneiden“ (oder „Ansehen“ ohne Link) auf der Seite eines Videos: dieselbe Film-Seite, gleich im Schnitt.
    var schnittWunsch: Kennung?

    init(daten: AppDaten, festesJetzt: Zeitpunkt? = nil, mitBeispielZahlen: Bool = false) {
        self.daten = daten
        self.bestand = daten.bestand
        self.festesJetzt = festesJetzt
        self.mitBeispielZahlen = mitBeispielZahlen
        self.gewaehlteKanalId = daten.kanaele.first(where: { $0.geloeschtAm == nil })?.id
        self.geraete = GeraeteDienst(bild: .regie)
    }

    /// Jetzt. Der Kern liest nie die Uhr; die Seiten geben ihm diesen Zeitpunkt mit.
    var jetzt: Zeitpunkt {
        festesJetzt ?? Zeitpunkt(Date())
    }

    /// Der heutige Tag (Europe/Vienna, wie überall im Kern).
    var heute: Kalendertag {
        Kalendertag(zeitpunkt: jetzt, zeitzone: Takt.standardZeitzone)
    }

    /// Kanäle, die nicht im Papierkorb liegen.
    var kanaele: [Kanal] {
        daten.kanaele.filter { $0.geloeschtAm == nil }
    }

    var gewaehlterKanal: Kanal? {
        kanaele.first { $0.id == gewaehlteKanalId }
    }

    /// Name für die Kanal-Pille oben; ohne Kanal steht dort „Kanal“ (die Pille öffnet dann die Auswahl mit „Kanal hinzufügen“).
    var kanalName: String {
        gewaehlterKanal?.name ?? "Kanal"
    }

    /// Erster Buchstabe des Kontos für den Kreis oben rechts.
    var kontoBuchstabe: String {
        guard let erster = daten.nutzer?.email.first else { return "?" }
        return String(erster).uppercased()
    }

    /// Erster Buchstabe des Kanal-Namens für den Kreis im Tab Kanal.
    var kanalBuchstabe: String {
        buchstabe(von: gewaehlterKanal?.name ?? "")
    }

    /// Erster Buchstabe eines Namens (groß) für einen Kreis; ohne Namen ein „?“. Auch der Kreis auf der Seite „Kanal hinzufügen“ nimmt ihn.
    func buchstabe(von name: String) -> String {
        guard let erster = name.trimmingCharacters(in: .whitespaces).first else { return "?" }
        return String(erster).uppercased()
    }

    /// Formate, Videos und Pläne des gewählten Kanals.
    var formate: [Format] {
        daten.formate.filter { $0.kanalId == gewaehlteKanalId && $0.geloeschtAm == nil }
    }

    var videos: [Video] {
        daten.videos.filter { $0.kanalId == gewaehlteKanalId && $0.geloeschtAm == nil }
    }

    /// Pläne der Videos des gewählten Kanals.
    var plaene: [Plan] {
        let kennungen = Set(videos.map(\.id))
        return daten.plaene.filter { $0.geloeschtAm == nil && kennungen.contains($0.videoId) }
    }

    /// Stand eines Videos: aus dem Bestand des Kerns. Ein Video, das nicht zum Bestand gehört (Papierkorb), steht beim Kern auf „Geplant“.
    func stand(von video: Video) -> Stand {
        bestand[video.id]?.stand ?? Stand.von(video: video, plan: nil)
    }

    /// Die Ordner der Seite Videos: je Format einer, danach „Einzeln“; nur Ordner, in denen ein Video liegt.
    /// Welche Videos in einem Ordner liegen und in welcher Reihenfolge, sagt der Kern (`Ordner.eintraege`).
    var ordner: [VideoOrdner] {
        let alle = videos
        var liste: [VideoOrdner] = []
        for format in formate {
            liste.append(VideoOrdner(format: format, eintraege: Ordner.eintraege(formatId: format.id, videos: alle)))
        }
        liste.append(VideoOrdner(format: nil, eintraege: Ordner.eintraege(formatId: nil, videos: alle)))
        return liste.filter { !$0.eintraege.isEmpty }
    }

    /// Der Stand, den das Bild eines Videos zeigt: aus dem Bestand des Kerns, nie von Hand gesetzt.
    func bildStand(von video: Video) -> BildStand {
        bestand[video.id]?.bildStand
            ?? BildStand.von(video: video, stand: stand(von: video), blaetter: daten.postblaetter, laeufe: daten.postlaeufe)
    }

    /// Die Videos des gewählten Kanals mit Stand und Aufrufen (für die Kacheln und die Format-Seite).
    var lagen: [VideoLage] {
        videos.map { VideoLage(video: $0, bildStand: bildStand(von: $0), aufrufe: daten.videoAufrufe[$0.id]) }
    }

    /// Die Kacheln der Seite Videos: je Format eine (auch ohne Video), danach „Einzeln“, wenn es solche Videos gibt.
    var kacheln: [FormatKachel] {
        let alle = lagen
        var liste = formate.map { Formate.kachel(formatId: $0.id, name: $0.name, lagen: alle) }
        let einzeln = Formate.kachel(formatId: nil, name: Formate.nameEinzeln, lagen: alle)
        if einzeln.anzahl > 0 { liste.append(einzeln) }
        return liste
    }

    /// Die Kachel eines Formats (oder „Einzeln“) für die Format-Seite.
    func kachel(formatId: Kennung?) -> FormatKachel {
        let name = formate.first(where: { $0.id == formatId })?.name ?? Formate.nameEinzeln
        return Formate.kachel(formatId: formatId, name: name, lagen: lagen)
    }

    /// Folge-Plakette eines Videos („D13“), aus dem Kern; nil ohne Folge-Nummer.
    func plakette(von video: Video) -> Plakette? {
        FolgeFarbe.plakette(von: video, formate: formate, videos: videos)
    }

    /// R13: die Kennzeichnung einer Video-Zeile (Format, Folge-Nummer, Bildformat, Ring) aus dem Kern; der Ring folgt dem Stand des
    /// Bilds (`VideoKennzeile.zeichen(bildStand:)`).
    func kennzeile(von video: Video, bildStand: BildStand) -> VideoKennzeile {
        VideoKennzeile.von(
            video: video, zeichen: VideoKennzeile.zeichen(bildStand: bildStand), formate: formate, videos: videos)
    }

    /// R13: die Kennzeichnung für einen Eintrag des Archivs; nil bei Clips und Sounds (und wenn das Video fehlt).
    func kennzeile(archiv eintrag: ArchivEintrag) -> VideoKennzeile? {
        guard let videoId = eintrag.videoId, let bildStand = eintrag.bildStand,
              let video = videos.first(where: { $0.id == videoId })
        else { return nil }
        return kennzeile(von: video, bildStand: bildStand)
    }

    /// Name eines Formats, ausgeschrieben (D12: Kennzeichnung ohne Kürzel); nil ohne Format (Einzeln) – dann steht keine Marke.
    func formatName(_ formatId: Kennung?) -> String? {
        formate.first(where: { $0.id == formatId })?.name
    }

    /// Farbe eines Formats; ohne Format (Einzeln) grau.
    func formatFarbe(_ formatId: Kennung?) -> FormatFarbe {
        formate.first(where: { $0.id == formatId })?.farbe ?? .grau
    }

    /// Zahlen für Start: die echten; in Bildern, Tests und der Vorführung erfundene; sonst keine (leer).
    var uebersicht: UebersichtZahlen {
        if let echteUebersicht { return echteUebersicht }
        return mitBeispielZahlen ? BeispielDaten.uebersicht(heute: heute) : UebersichtZahlen()
    }

    /// Was die Box „Zahlen“ für die gewählte Plattform zeigt (alle Rechnungen im Kern).
    var sicht: UebersichtSicht {
        Uebersicht.sicht(uebersicht, auswahl: zahlenAuswahl, heute: heute)
    }

    /// Die Auswahl im Filter: „Gesamt“ und die verbundenen Plattformen.
    var auswahlOptionen: [ZahlenAuswahl] {
        uebersicht.auswahlOptionen
    }

    /// Setzt den Filter (eine Auswahl, die es nicht gibt, ergibt „Gesamt“).
    func waehle(zahlen auswahl: ZahlenAuswahl) {
        zahlenAuswahl = auswahl.gueltig(in: auswahlOptionen)
    }

    /// Übernimmt echte Zahlen für die Übersicht (Anschluss an den Server: Aufträge P15 und S32).
    func uebernehmen(uebersicht: UebersichtZahlen) {
        echteUebersicht = uebersicht
    }

    /// Wechselt den Kanal. Beim Wechsel stehen die Filter wieder auf „Gesamt“ bzw. auf der ersten Plattform des neuen Kanals
    /// (eine Plattform des alten Kanals gibt es im neuen vielleicht nicht), und nichts ist hervorgehoben.
    func waehleKanal(_ id: Kennung) {
        guard kanaele.contains(where: { $0.id == id }) else { return }
        setzeKanal(id)
        kanalMerker?.merken(id)
    }

    private func setzeKanal(_ id: Kennung?) {
        guard id != gewaehlteKanalId else { return }
        gewaehlteKanalId = id
        zahlenAuswahl = .gesamt
        kanalPlattformWahl = nil
        kanalGesamtGewaehlt = true
        hervorhebung = nil
    }

    /// Setzt neue Daten und rechnet den Bestand neu. Der gewählte Kanal bleibt, solange es ihn noch gibt; sonst kommt der zuletzt
    /// selbst gewählte (Auftrag WG, Kern `KanalWahl`), sonst der erste.
    func uebernehmen(_ neu: AppDaten) {
        uebernehmen(neu, bestand: Protokoll.arbeit("Bestand rechnen") { neu.bestand })
    }

    /// Auftrag WG: Setzt neue Daten mit ihrem schon gerechneten Bestand (der Abgleich rechnet ihn abseits des Haupt-Fadens).
    func uebernehmen(_ neu: AppDaten, bestand neuerBestand: Bestand) {
        daten = neu
        bestand = neuerBestand
        if gewaehlterKanal == nil {
            setzeKanal(KanalWahl.waehle(kanaele: neu.kanaele, jetzt: gewaehlteKanalId, gemerkt: kanalMerker?.lesen()))
        }
    }

    /// Auftrag DA14: Hängt Ereignisse an einen Dreh in den Daten im Speicher (Beispiel-Modus und Bilder, wo es keinen Abgleich gibt).
    func ereignisseImSpeicher(_ ereignisse: [Ereignis], dreh: Kennung) {
        var neu = daten
        guard let stelle = neu.drehs.firstIndex(where: { $0.dreh.id == dreh }) else { return }
        neu.drehs[stelle].ereignisse.append(contentsOf: ereignisse)
        uebernehmen(neu)
    }

    /// Der laufende Dreh mit seinen neuesten Ereignissen. Sie stehen schon in der Ereignis-Datei; der nächste Abgleich liest
    /// dieselben von dort.
    func uebernehmen(laufend: DrehMitEreignissen) {
        var neu = daten
        neu.drehs = DrehSeite.mitLaufendem(daten.drehs, laufend: laufend)
        uebernehmen(neu)
    }

    /// Übernimmt die Dokumente aus dem Abgleich (Auftrag 11); das Konto bleibt.
    func uebernehmen(dokumente: [Dokument]) {
        uebernehmen(AppDaten.aus(dokumente: dokumente, nutzer: daten.nutzer))
    }

    // MARK: - Ansichten

    func waehle(videosAnsicht ansicht: AnsichtArt) { videosAnsicht = ansicht }
    func waehle(zeitraum: VerlaufZeitraum) { verlaufZeitraum = zeitraum }
    func waehle(verlaufWert wert: VerlaufWert) { verlaufWert = wert }
    func waehle(kanalPlattform art: PlattformArt) {
        kanalPlattformWahl = art
        kanalGesamtGewaehlt = false
    }
    func waehleKanalGesamt() { kanalGesamtGewaehlt = true }
    func waehle(drehAnsicht ansicht: KalenderAnsicht) { drehAnsicht = ansicht }
    /// Ein Tag im Streifen oder Kalender des Tabs Dreh; nil = zurück zu heute.
    func waehle(drehTag tag: Kalendertag?) { drehTag = tag }
    func waehle(rhythmusKalender kalender: Bool) { rhythmusKalender = kalender }
    func waehle(rhythmusZeitraum zeitraum: KalenderAnsicht?) { rhythmusZeitraumWahl = zeitraum }
    /// Woche oder Monat im Rhythmus „Heute“ (D10); nil = zurück zum Vorschlag.
    func waehle(rhythmusTakt zeitraum: Zeitraum?) { rhythmusTaktWahl = zeitraum }

    /// Die Zeitleiste der Seite Verlauf für die gewählte Plattform und den gewählten Zeitraum (alle Rechnungen im Kern).
    var verlauf: ZahlenVerlauf {
        Uebersicht.verlauf(uebersicht, auswahl: zahlenAuswahl, zeitraum: verlaufZeitraum, heute: heute)
    }

    /// Die Linie der Follower in der Box „Zahlen“: die letzten 30 Tage der gewählten Plattform.
    var followerLinie: ZahlenVerlauf {
        Uebersicht.verlauf(uebersicht, auswahl: zahlenAuswahl, zeitraum: .tage30, heute: heute)
    }

    // MARK: - Hervorheben

    /// Drückt man lang auf ein Video: sein Format wird hervorgehoben. Dasselbe Format noch einmal hebt die Hervorhebung auf.
    func hebeHervor(formatId: Kennung?) {
        if hervorhebung?.formatId == formatId, hervorhebung != nil {
            hervorhebung = nil
        } else {
            hervorhebung = Hervorhebung(formatId: formatId)
        }
    }

    func loeseHervorhebung() { hervorhebung = nil }

    /// Gehört dieses Video zum hervorgehobenen Format? Dann bekommt es einen Rahmen in der Farbe des Formats; die übrigen bleiben wie sie sind.
    func istHervorgehoben(_ video: Video) -> Bool {
        guard let hervorhebung else { return false }
        return video.formatId == hervorhebung.formatId
    }

    /// Name des hervorgehobenen Formats („Einzeln“ ohne Format); nil, wenn nichts hervorgehoben ist.
    var hervorhebungName: String? {
        guard let hervorhebung else { return nil }
        return formate.first { $0.id == hervorhebung.formatId }?.name ?? Formate.nameEinzeln
    }

    /// Farbe des hervorgehobenen Formats.
    var hervorhebungFarbe: FormatFarbe {
        formatFarbe(hervorhebung?.formatId)
    }

    // MARK: - Kanal-Tab

    /// Die Plattformen, die der gewählte Kanal hat (Verbindungen und Posts), in der festen Reihenfolge des Kerns.
    var kanalArten: [PlattformArt] {
        guard let kanal = gewaehlterKanal else { return [] }
        return PlattformArt.angeboten(kanal: kanal, videos: videos)
    }

    /// Die Plattform, die der Tab Kanal gerade zeigt: die gewählte, sonst die erste, die es gibt.
    var kanalPlattform: PlattformArt? {
        let arten = kanalArten
        if let wahl = kanalPlattformWahl, arten.contains(wahl) { return wahl }
        return arten.first
    }

    /// Zeigt der Tab Kanal gerade „Gesamt“? Nur wenn es mehr als eine Plattform gibt (mit einer gäbe es nichts zusammenzufassen).
    var kanalZeigtGesamt: Bool {
        kanalGesamtGewaehlt && kanalArten.count > 1
    }

    /// Follower des Kanals auf allen Plattformen zusammen im Kurz-Format; „–“ ohne Angabe.
    var followerGesamtText: String {
        Uebersicht.sicht(uebersicht, auswahl: .gesamt, heute: heute).followerText
    }

    /// Das beste Video des Kanals (Kern: `VideoVerlauf.bestes`); nil, solange keine Aufrufe bekannt sind.
    var bestesVideo: BestesVideo? {
        VideoVerlauf.bestes(videos: videos, aufrufe: daten.videoAufrufe)
    }

    /// Die zuletzt online gegangenen Videos über alle Plattformen (Kern: `VideoVerlauf.letzte`).
    var letztePosts: [VerlaufEintrag] {
        VideoVerlauf.letzte(videos: videos)
    }

    /// Die Zeilen des Rhythmus (Takt der Formate) für alle Plattformen oder eine einzelne.
    func taktZeilen(plattform: Plattform?) -> [TaktZeile] {
        guard let kanal = gewaehlterKanal else { return [] }
        return Takt.zeilen(kanal: kanal, formate: formate, videos: videos, jetzt: jetzt, plattform: plattform)
    }

    /// Die Adresse des echten Kontos des Kanals auf der Plattform (aus der Verbindung); nil ohne gültige https-Adresse.
    func kontoAdresse(fuer art: PlattformArt) -> URL? {
        guard let plattform = art.plattform,
            let text = gewaehlterKanal?.verbindungen.first(where: { $0.plattform == plattform })?.link,
            let adresse = URL(string: text), adresse.scheme == "https"
        else { return nil }
        return adresse
    }

    /// Die Videos, die online sind, das neueste zuerst: auf einer Plattform oder (nil) auf allen (Kern: `Verlauf.eintraege`).
    func onlineEintraege(fuer art: PlattformArt?) -> [VerlaufEintrag] {
        Verlauf.eintraege(videos: videos, plattform: art?.plattform)
    }

    /// „3,2k Aufrufe“ unter einem Video (Kern: `ZahlenText.kurz`); ohne bekannte Aufrufe „– Aufrufe“, nie eine geratene Zahl.
    func aufrufeText(zu video: Video) -> String {
        ZahlenText.kurz(daten.videoAufrufe[video.id]) + " Aufrufe"
    }

    /// „vor 3 Tagen“ unter einem Video im Tab Kanal: wie lange der erste Post her ist (Kern: `DrehUebersicht.vorText`).
    func alterText(zu eintrag: VerlaufEintrag) -> String {
        DrehUebersicht.vorText(Kalendertag(zeitpunkt: eintrag.zeit, zeitzone: Takt.standardZeitzone), heute: heute)
    }

    /// Die Felder des Rasters der Plattform (Kern: `KanalFeed`).
    func feed(fuer art: PlattformArt) -> [KanalFeedEintrag] {
        guard let plattform = art.plattform else { return [] }
        return KanalFeed.eintraege(plattform: plattform, lagen: lagen, laeufe: daten.postlaeufe, heute: heute)
    }

    /// Follower des Kanals auf einer Plattform im Kurz-Format („12k“); „–“ ohne Angabe.
    func followerText(fuer art: PlattformArt) -> String {
        guard let plattform = art.plattform else { return ZahlenText.fehlt }
        return Uebersicht.sicht(uebersicht, auswahl: .plattform(plattform), heute: heute).followerText
    }

    // MARK: - Neues Video

    /// Die Felder im Blatt „Neues Video“ (D10): die Formate des Kanals, „Ohne Format“ und „Neues Format“ (Kern: `NeuesVideoFeld`).
    var neuesVideoFelder: [NeuesVideoFeld] {
        NeuesVideoFeld.felder(formate: formate)
    }

    // MARK: - Dashboard

    // „Letzte Videos“ gibt es auf dem Dashboard nicht mehr (Auftrag D5): Die Videos stehen im Tab Kanal.

    // MARK: - Seite eines Videos

    /// Das Video mit dieser Kennung (auch eines anderen Kanals); nil, wenn es das nicht gibt.
    func video(kennung: Kennung) -> Video? {
        daten.videos.first { $0.id == kennung && $0.geloeschtAm == nil }
    }

    /// Der Plan eines Videos; nil ohne Plan.
    func plan(von video: Video) -> Plan? {
        daten.plaene.first { $0.videoId == video.id && $0.geloeschtAm == nil }
    }

    /// Die Teile des Plans mit ihrem Zeichen nach dem Dreh (Kern: `VideoVerlauf.teileZeilen`).
    func teileZeilen(von video: Video) -> [VideoTeilZeile] {
        VideoVerlauf.teileZeilen(plan: plan(von: video), video: video, drehs: daten.drehs)
    }

    /// Das Material eines Videos: Drehs und Takes (Kern: `VideoVerlauf.material`).
    func material(von video: Video) -> VideoMaterial {
        VideoVerlauf.material(video: video, drehs: daten.drehs)
    }

    /// Die fünf Schritte des Verlaufs eines Videos (Kern: `VideoVerlauf.schritte`).
    func verlaufSchritte(von video: Video) -> [VerlaufSchritt] {
        let plan = plan(von: video)
        let eigeneBestand = bestand[video.id]
            ?? VideoBestand(
                video: video, stand: stand(von: video), bildStand: bildStand(von: video), teileMitBrauchbaremTake: [])
        return VideoVerlauf.schritte(
            bestand: eigeneBestand, plan: plan, drehs: daten.drehs.map(\.dreh), jetzt: jetzt)
    }

    /// Zahlen je Post eines Videos (Kern: `VideoVerlauf.postZeilen`).
    func postZeilen(von video: Video) -> [VideoPostZeile] {
        VideoVerlauf.postZeilen(video: video, aufrufeGesamt: daten.videoAufrufe[video.id], jetzt: jetzt)
    }

    /// Die Aufrufe eines Videos im Kurz-Format („12k“), „–“ ohne Angabe.
    func aufrufeText(von video: Video) -> String {
        ZahlenText.kurz(daten.videoAufrufe[video.id])
    }

    /// Das Video, dessen Bild ein Format zeigt (Kern: `Formate.titelVideo`); nil ohne Video.
    func titelVideo(formatId: Kennung?) -> Video? {
        Formate.titelVideo(lagen.filter { $0.video.formatId == formatId })?.video
    }

    // MARK: - Neues Video

    // Ein neues Video legt `legeVideoAn(titel:formatId:)` an (`AppZustand+Anlegen.swift`), über einen Schritt des Kerns.

    /// Die Plakette, die ein neues Video eines Formats bekäme (z. B. „D14“); nil bei Einzeln. Der Kern baut dafür das Video, das
    /// `legeVideoAn` anlegen würde (`NeuesVideo`), ohne es zu speichern.
    func plaketteNeuesVideo(formatId: Kennung?) -> Plakette? {
        guard let kanalId = gewaehlteKanalId else { return nil }
        let format = formate.first { $0.id == formatId }
        let neu = NeuesVideo.anlegen(format: format, kanalId: kanalId, videos: daten.videos, jetzt: jetzt)
        return FolgeFarbe.plakette(von: neu, formate: formate, videos: videos + [neu])
    }

    /// Die Nummer der nächsten Folge eines Formats, wie sie ein neues Video bekäme (Kern: `Formate.naechsteFolge`).
    func naechsteFolge(formatId: Kennung?) -> Int {
        Formate.naechsteFolge(formatId: formatId, videos: daten.videos.filter { $0.kanalId == gewaehlteKanalId })
    }
}

/// Der Wert, den die Seite Verlauf gerade zeigt (immer nur einer).
enum VerlaufWert: String, CaseIterable, Sendable {
    case aufrufe
    case follower

    var titel: String {
        switch self {
        case .aufrufe: return "Aufrufe"
        case .follower: return "Follower"
        }
    }
}

/// Auftrag WG: wo der zuletzt selbst gewählte Kanal steht (Regel im Kern: `KanalWahl`).
struct KanalMerker {
    var lesen: @MainActor () -> Kennung?
    var merken: @MainActor (Kennung) -> Void

    /// Auf dem iPhone: in den Einstellungen der App (der Rundgang leert sie beim frischen Start mit).
    static var geraet: KanalMerker {
        KanalMerker(
            lesen: { KanalWahl.lesen(UserDefaults.standard.string(forKey: KanalWahl.speicherSchluessel)) },
            merken: { UserDefaults.standard.set($0.text, forKey: KanalWahl.speicherSchluessel) })
    }
}

/// Welches Format gerade hervorgehoben ist (langes Drücken auf ein Video). `formatId` nil = „Einzeln“.
struct Hervorhebung: Equatable, Sendable {
    let formatId: Kennung?
}

extension AppZustand {
    /// Fassung für das iPhone: startet leer; die Daten kommen aus dem Abgleich, den `AnmeldeZustand` führt (Auftrag VA1):
    /// erst die Anmeldung, dann bei jedem Start zuerst die gespeicherten Daten.
    static func geraet(umgebung: AnmeldeUmgebung = .geraet) -> AppZustand {
        let zustand = AppZustand(daten: .leer)
        zustand.kanalMerker = .geraet
        zustand.anmeldung = AnmeldeZustand(umgebung: umgebung, app: zustand)
        zustand.geraete = GeraeteDienst()
        return zustand
    }

    /// Fassung mit den erfundenen Beispiel-Daten aus `beispiele/day13/` (für Bilder und Tests).
    /// Die Uhr steht fest auf `BeispielDaten.jetzt`, damit Bilder und Vorführung jeden Tag gleich aussehen.
    static func beispiel(bundle: Bundle = .main) -> AppZustand {
        AppZustand(daten: BeispielDaten.laden(bundle: bundle), festesJetzt: BeispielDaten.jetzt, mitBeispielZahlen: true)
    }
}

/// Liest `beispiele/day13/` aus dem App-Paket (dort als Ordner „day13“ abgelegt).
enum BeispielDaten {
    /// Fester Zeitpunkt der Beispiel-Daten: Donnerstag, 10.12.2026, 12:00 in Wien.
    static let jetzt = Zeitpunkt(millisekunden: 1_796_900_400_000)

    /// Erfundene Aufrufe der letzten 14 Tage, der älteste Tag zuerst, der letzte ist heute (noch nicht zu Ende).
    private static let aufrufe = [1510, 1390, 1820, 1700, 1640, 1950, 1550, 1380, 1620, 2140, 1890, 2460, 2910, 1240]

    /// Erfundene Zahlen für die Übersicht auf Start (nur Bilder, Tests, Vorführung): vier Plattformen.
    static func uebersicht(heute: Kalendertag) -> UebersichtZahlen {
        // Die letzten 14 Tage sind fest (`aufrufe`); davor gehen die erfundenen Tage bis `followerTageAnzahl` zurück.
        let aelter = (1...(followerTageAnzahl - aufrufe.count)).reversed().map { aelterAufrufe(zurueck: $0 + aufrufe.count - 1) }
        let reihe = aelter + aufrufe
        let letzter = reihe.count - 1
        var tage: [TagesAufrufe] = []
        var jeTag: [Plattform: [TagesAufrufe]] = [:]
        for (stelle, wert) in reihe.enumerated() {
            let tag = heute.plus(tage: stelle - letzter)
            tage.append(TagesAufrufe(tag: tag, aufrufe: wert))
            // Aufgeteilt auf die Plattformen; Pinterest bekommt den Rest, damit die Summe stimmt.
            let youtube = wert * 50 / 100
            let instagram = wert * 25 / 100
            let tiktok = wert * 17 / 100
            let pinterest = wert - youtube - instagram - tiktok
            jeTag[.youtube, default: []].append(TagesAufrufe(tag: tag, aufrufe: youtube))
            jeTag[.instagram, default: []].append(TagesAufrufe(tag: tag, aufrufe: instagram))
            jeTag[.tiktok, default: []].append(TagesAufrufe(tag: tag, aufrufe: tiktok))
            jeTag[.pinterest, default: []].append(TagesAufrufe(tag: tag, aufrufe: pinterest))
        }
        return UebersichtZahlen(
            follower: [
                FollowerStand(plattform: .youtube, follower: 12_400, zuwachs: 120),
                FollowerStand(plattform: .instagram, follower: 8_900, zuwachs: 64),
                FollowerStand(plattform: .tiktok, follower: 3_100, zuwachs: 210),
                FollowerStand(plattform: .pinterest, follower: 1_800, zuwachs: 35),
            ],
            tage: tage,
            plattformTage: Plattform.allCases.map { PlattformAufrufe(plattform: $0, tage: jeTag[$0] ?? []) },
            followerTage: followerTage(heute: heute))
    }

    /// Erfundene Aufrufe eines Tages vor den letzten 14 (Auftrag D6, Punkt 3): schwanken stark von Tag zu Tag (halb bis fast doppelt so viel
    /// wie der Trend), mit einzelnen Spitzen; der Trend steigt langsam. `zurueck` = so viele Tage vor heute.
    static func aelterAufrufe(zurueck: Int) -> Int {
        let trend = 700 + (followerTageAnzahl - zurueck) * 2
        let prozent = 45 + zufall(zurueck, 3) % 100 * 13 / 10
        let spitze = zurueck % 23 == 5 ? 24 : 10
        return trend * prozent / 100 * spitze / 10
    }

    /// Ein fester „Zufall“ ohne Zustand: gleiche Eingabe, gleiche Zahl (die Bilder sehen jeden Tag gleich aus).
    private static func zufall(_ zahl: Int, _ salz: Int) -> Int {
        let mischung = (zahl &* 7919 &+ salz &* 104_729 &+ 17) &* 1_103_515_245 &+ 12_345
        return (mischung & 0x7fff_ffff) >> 8
    }

    /// Erfundene Follower je Tag für gut ein Jahr (für die Zeitleiste „Verlauf“): wachsen ungleichmäßig, mit Sprüngen (ein Video läuft gut),
    /// flachen Wochen und kleinen Rückgängen. Der letzte Tag ist heute; die letzten 7 Tage ergeben genau den Zuwachs je Plattform
    /// (`zuwachs` in `uebersicht`), verteilt auf ungleiche Tage. Der Endstand je Plattform steht in `wachstum`.
    static let followerTageAnzahl = 400
    private static let wachstum: [(plattform: Plattform, ende: Int, jeTag: Int, zuwachs: Int)] = [
        (.youtube, 12_400, 14, 120), (.instagram, 8_900, 8, 64), (.tiktok, 3_100, 7, 210), (.pinterest, 1_800, 3, 35),
    ]

    /// Wie viel die Follower am Tag `zurueck` vor heute gewachsen sind (Stand am Ende des Tages minus Stand am Ende des Tages davor).
    private static func zuwachsAm(zurueck: Int, stelle: Int) -> Int {
        let eintrag = wachstum[stelle]
        if zurueck < 7 {
            let gewichte = [3, 0, 2, 1, 0, 1, 1]
            let summe = gewichte.reduce(0, +)
            let anteil = eintrag.zuwachs * gewichte[zurueck] / summe
            // Der Rest der Teilung kommt auf den letzten Tag (heute), damit die Summe stimmt.
            let verteilt = gewichte.reduce(0) { $0 + eintrag.zuwachs * $1 / summe }
            return zurueck == 0 ? anteil + (eintrag.zuwachs - verteilt) : anteil
        }
        let wurf = zufall(zurueck, stelle + 1) % 100
        if (zurueck / 7 + stelle) % 5 == 2 { return wurf % 3 - 1 }
        if wurf < 8 { return -(1 + wurf % 3) }
        if wurf < 30 { return 0 }
        if wurf >= 96 { return eintrag.jeTag * (6 + wurf % 5) }
        return eintrag.jeTag * wurf / 50
    }

    private static func followerTage(heute: Kalendertag) -> [PlattformFollower] {
        wachstum.enumerated().map { stelle, eintrag in
            var staende: [Int] = [eintrag.ende]
            for zurueck in 0..<(followerTageAnzahl - 1) {
                staende.append(max((staende.last ?? 0) - zuwachsAm(zurueck: zurueck, stelle: stelle), 0))
            }
            let tage = staende.enumerated().reversed().map { zurueck, wert in
                TagesFollower(tag: heute.plus(tage: -zurueck), follower: wert)
            }
            return PlattformFollower(plattform: eintrag.plattform, tage: tage)
        }
    }

    /// Weitere erfundene Formate, nur in der App (nicht in `beispiele/day13/`): damit alle Format-Farben und alle Plattformen
    /// auf den Bildern vorkommen. Je Format zwei Videos mit Posts auf Instagram, TikTok oder Pinterest.
    static let zusatzFormate: [(name: String, kuerzel: String, farbe: FormatFarbe, id: String)] = [
        ("Details", "T", .blau, "a3c1e5f7-2b4d-4a68-9c0e-1f3b5d7a9c21"),
        ("Rohform", "R", .tuerkis, "b4d2f6a8-3c5e-4b79-8d1f-2a4c6e8b0d32"),
        ("Werkstatt", "K", .gruen, "c5e3a7b9-4d6f-4c8a-9e20-3b5d7f9c1e43"),
        ("Alltag", "A", .sand, "d6f4b8ca-5e7a-4d9b-8f31-4c6e8a0d2f54"),
    ]

    /// Die zusätzlichen Formate (ihre Videos: `zusatzVideos`).
    static func zusatzFormate(kanalId: Kennung) -> [Format] {
        zusatzFormate.map { eintrag in
            Format(
                id: Kennung(text: eintrag.id) ?? Kennung(), kanalId: kanalId, name: eintrag.name, farbe: eintrag.farbe,
                kuerzel: eintrag.kuerzel, taktZiel: TaktZiel(anzahl: 2, zeitraum: .monat),
                vorlage: Vorlage(bildformat: .hoch, zielLaengeMs: 45_000))
        }
    }

    /// Je zusätzlichem Format zwei Videos mit Posts auf anderen Plattformen als YouTube, plus ein geplantes im ersten Format.
    static func zusatzVideos(kanalId: Kennung, formate: [Format], jetzt: Zeitpunkt) -> [Video] {
        let tag = 86_400_000
        let plattformen: [Plattform] = [.instagram, .tiktok, .pinterest, .instagram]
        var videos: [Video] = []
        for (stelle, format) in formate.enumerated() {
            for nummer in 1...2 {
                let zurueck = stelle * 3 + nummer * 2
                let zeit = Zeitpunkt(millisekunden: jetzt.millisekunden - zurueck * tag)
                var posts = [Post(plattform: plattformen[stelle], zeit: zeit)]
                if nummer == 1 {
                    posts.append(Post(plattform: .instagram, zeit: zeit))
                }
                // Feste Kennung, damit die Reihenfolge gleicher Tage in jedem Bild gleich ist.
                let kennung = Kennung(text: "e7a0b1c2-0000-4000-8000-" + String(100_000_000_000 + stelle * 10 + nummer))
                videos.append(Video(
                    id: kennung ?? Kennung(), kanalId: kanalId, formatId: format.id, titel: format.name + " " + String(nummer), art: .short,
                    folgeNummer: nummer, posts: posts, angelegtAm: Zeitpunkt(millisekunden: jetzt.millisekunden - 20 * tag)))
            }
        }
        return videos
    }

    /// Zweiter erfundener Kanal, nur hier in der App (nicht in `beispiele/day13/`, das auch Kern und Server prüfen):
    /// damit die Kanal-Wahl in Bildern und Vorführung eine Auswahl zeigt. Er hat noch kein Video.
    static let zweiterKanal = Kanal(
        id: Kennung(text: "7d1f3a52-0c4e-4b8a-9e66-2f5a1c9b3d10") ?? Kennung(),
        name: "DESTENY",
        spracheVideos: "de")

    /// Nathans Kanal in `beispiele/day13/` (die Beispiel-Videos der App hängen sich daran).
    private static let nathan = Kennung(text: "dc6c5a96-6953-49fa-af3e-eef09a3913ed") ?? Kennung()

    /// Erfundenes Video nur für die App: fertig geschnitten, ein Post ist geplant (Stand „wartet“, Uhr am Bild).
    static let wartendesVideo = Kennung(text: "5b0c8f41-3a6d-4e27-9c15-a7d4e2b86f30") ?? Kennung()

    static func laden(bundle: Bundle) -> AppDaten {
        guard let wurzel = bundle.url(forResource: "day13", withExtension: nil) else { return .leer }
        var videos = lesen(Video.self, ordner: "video", wurzel: wurzel)
        let angelegt = Zeitpunkt(millisekunden: 1_796_800_000_000)
        // Alle fünf Stände des Bilds sind zu sehen (Auftrag D2, Punkt 13). Der Stand wird nie gesetzt, er ergibt sich:
        // „Workshop Tour“ ist gedreht und übergeben → im Schnitt.
        if let stelle = videos.firstIndex(where: { $0.titel == "Workshop Tour" }) {
            videos[stelle].zumSchnittUebergebenAm = angelegt
        }
        // Ein erfundenes Video, dessen Post wartet.
        // Ein Short aus der „Workshop Tour“: Er wird nicht eigens gedreht, seine fertige Datei genügt (`BildStand`, `VideoVerlauf`).
        let ausWorkshop = videos.first(where: { $0.titel == "Workshop Tour" })?.id
        videos.append(Video(
            id: wartendesVideo, kanalId: nathan, titel: "Cleaning the casting", art: .short,
            folgeNummer: 4, originalId: ausWorkshop, angelegtAm: angelegt))
        var blaetter: [PostBlatt] = []
        var laeufe: [PostLauf] = []
        // „Pouring in slow motion“ hat die fertige Datei, aber noch keinen Post → fertig (!).
        if let kurz = videos.first(where: { $0.titel == "Pouring in slow motion" }) {
            blaetter.append(PostBlatt(
                id: Kennung(text: "a1f20c33-6e5b-4d70-8c94-3b7e1d5a9f02") ?? Kennung(),
                videoId: kurz.id,
                dateiId: Kennung(text: "c7e9d184-2b3a-4f56-a081-9d6c3e7b5a14") ?? Kennung(),
                titel: kurz.titel))
        }
        // „Cleaning the casting“ hat Datei und einen geplanten Post → wartet (Uhr).
        let blatt = PostBlatt(
            id: Kennung(text: "d4a7b6e5-1c2f-4983-b0d6-5e8a9c3f7b21") ?? Kennung(),
            videoId: wartendesVideo,
            dateiId: Kennung(text: "e2b5c8a9-7d4f-4136-9a0e-6c1d8f3b4a57") ?? Kennung(),
            titel: "Cleaning the casting")
        blaetter.append(blatt)
        laeufe.append(PostLauf(
            id: Kennung(text: "f8c3d2a1-5b6e-4a79-8d04-2e9b7c1a6f35") ?? Kennung(),
            videoId: wartendesVideo,
            postblattId: blatt.id,
            dateiId: blatt.dateiId,
            plattform: .youtube,
            zustand: .freigegeben,
            geplantFuer: Zeitpunkt(millisekunden: 1_796_925_600_000),
            geaendertAm: angelegt))
        let formate = lesen(Format.self, ordner: "format", wurzel: wurzel) + zusatzFormate(kanalId: nathan)
        videos.append(contentsOf: zusatzVideos(
            kanalId: nathan, formate: Array(formate.suffix(zusatzFormate.count)), jetzt: jetzt))
        // Ein erfundenes Video im Verzug (Auftrag D5): Der Termin liegt 10 Tage zurück, es ist noch nicht gedreht.
        if let format = formate.first {
            videos.append(Video(
                id: verzugVideo, kanalId: nathan, formatId: format.id, titel: "Quenching test", art: .short,
                folgeNummer: 9, termin: verzugTag, angelegtAm: angelegt))
        }
        return AppDaten(
            nutzer: lesen(Nutzer.self, ordner: "nutzer", wurzel: wurzel).first,
            kanaele: lesen(Kanal.self, ordner: "kanal", wurzel: wurzel) + [zweiterKanal],
            formate: formate,
            videos: videos,
            plaene: lesen(Plan.self, ordner: "plan", wurzel: wurzel),
            postblaetter: blaetter,
            postlaeufe: laeufe,
            videoAufrufe: aufrufeJeVideo(videos),
            drehs: beispielDrehs(videos: videos, jetzt: jetzt))
    }

    /// Der Soll-Tag des Videos im Verzug: 10 Tage vor „heute“ der Beispiel-Daten.
    static let verzugTag = Kalendertag(jahr: 2026, monat: 11, tag: 30)

    /// Erfundenes Video im Verzug (Termin vor 10 Tagen, nicht gedreht, nicht online).
    static let verzugVideo = Kennung(text: "9e3b7d12-4f8a-4c65-b2a0-8d1f6e5c3a74") ?? Kennung()

    /// Zwei Drehs bereits online gegangener Videos (ohne Ereignisse), damit die Kacheln der Formate „zuletzt gedreht“ zeigen:
    /// Sie ändern den Stand dieser Videos nicht (online bleibt online).
    private static func beispielDrehs(videos: [Video], jetzt: Zeitpunkt) -> [DrehMitEreignissen] {
        let tag = 86_400_000
        var drehs: [DrehMitEreignissen] = []
        let vorher: [(String, Int)] = [("Day 12 · First Pour", 2), ("Day 11 · Sand Mould", 5)]
        for (titel, zurueck) in vorher {
            guard let video = videos.first(where: { $0.titel == titel }) else { continue }
            let start = Zeitpunkt(millisekunden: jetzt.millisekunden - zurueck * tag)
            let kennung = Kennung(text: "b3c4d5e6-0000-4000-8000-" + String(200_000_000_000 + zurueck))
            drehs.append(DrehMitEreignissen(
                dreh: Dreh(
                    id: kennung ?? Kennung(), videoId: video.id, nummer: 1, art: .inEinemDurch, teilIds: [],
                    start: start, ende: Zeitpunkt(millisekunden: start.millisekunden + 400_000)),
                ereignisse: []))
        }
        return drehs
    }

    /// Erfundene Aufrufe je Video: nur die, die online sind, haben Zahlen.
    private static func aufrufeJeVideo(_ videos: [Video]) -> [Kennung: Int] {
        var werte: [Kennung: Int] = [:]
        let reihe = [3_200, 2_100, 4_800, 2_600, 1_900, 1_500, 1_140]
        var stelle = 0
        for video in videos where !video.posts.isEmpty {
            werte[video.id] = reihe[stelle % reihe.count]
            stelle += 1
        }
        return werte
    }

    /// Alle JSON-Dateien eines Ordners, nach Dateinamen sortiert. Fehlerhafte Dateien werden übersprungen
    /// (die Prüfung der Beispiele macht `schema/pruefen.mjs`).
    private static func lesen<T: Decodable>(_ typ: T.Type, ordner: String, wurzel: URL) -> [T] {
        let verzeichnis = wurzel.appendingPathComponent(ordner, isDirectory: true)
        let dateien = (try? FileManager.default.contentsOfDirectory(at: verzeichnis, includingPropertiesForKeys: nil)) ?? []
        return dateien
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { url in
                guard let daten = try? Data(contentsOf: url) else { return nil }
                return try? Kodierung.lesen(typ, aus: daten)
            }
    }
}
