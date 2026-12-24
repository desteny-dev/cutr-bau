import Foundation
import DrehKern

// Auftrag D11: die festen Wörter der Schnitt-Seite und von „Film sichern“, an einer Stelle. PLATZHALTER: Sie gehören in den Kern
// (wie `TakeSeitenText`); der Auftrag verbietet Änderungen am Kern, darum stehen sie bis SC1/SC3 hier. Wer sie in den Kern zieht,
// ersetzt `SchnittText.` und `FilmSichernText.` durch den Kern-Namen.

enum SchnittText {
    /// Der Eingang auf der Video-Seite: eine Zeile unter „Schneiden“.
    static let einstieg = "Film ansehen, Takes tauschen, sichern"

    static let reiheKapitel = "Kapitel"
    static let reiheStuecke = "Stücke"
    static let reiheKamera = "Kamera"

    static let take = "Take"
    static let kamera = "Kamera"
    static let uebergang = "Übergang"
    static let hierTeilen = "Hier teilen"
    static let stelleRaus = "Stelle raus"
    static let raus = "Raus"
    static let bleibt = "Bleibt"
    static let abbrechen = "Abbrechen"
    static let filmSichern = "Film sichern"
    static let stille = "Stille"
    static let stilleRausWort = "Stille raus"
    static let stilleBleibtWort = "Stille bleibt"
    static let alleTakes = "Alle Takes und Vorschau"
    static let imSchnitt = "Im Schnitt ansehen"
    static let zeiger = "Zeiger"
    static let rueckgaengig = "Rückgängig"
    static let bewertung = TakeSeitenText.bewertung
    static let griffAnfang = TakeSeitenText.griffAnfang
    static let griffEnde = TakeSeitenText.griffEnde

    /// So kurz darf ein Stück durch die Kanten höchstens werden (ms).
    static let kuerzesterTeilMs = 1000
    /// So weit liegen die zwei Griffe von „Stelle raus“ zuerst um den Zeiger (ms je Seite).
    static let griffeAnfangMs = 1000
    /// So weit rückt eine Kante oder ein Griff mit VoiceOver (ms).
    static let schrittMs = TakeSeitenText.griffSchrittMs
    /// So weit rückt der Zeiger mit VoiceOver (ms).
    static let zeigerSchrittMs = 1000
    /// So kurz darf eine Stelle bei „Stelle raus“ höchstens sein (ms).
    static let kuerzesteStelleMs = 200
    static let zurueckholen = "Tippen holt die Stelle zurück"

    /// „Stille, 1,6 s herausgenommen“ (VoiceOver am Strich).
    static func auslassungVorlesen(_ quelle: AuslassungQuelle, ms: Int) -> String {
        (quelle == .stille ? stille : stelleRaus) + ", " + sekunden(ms) + " herausgenommen"
    }

    /// „Kamera B ab 0:14“ (VoiceOver in der Kamera-Reihe).
    static func kameraVorlesen(_ kamera: KameraBuchstabe, abMs: Int) -> String {
        "Kamera " + kamera.rawValue + " ab " + DauerText.uhr(ms: abMs)
    }

    /// Was auf einem Platz der Dreier-Wahl steht: „◆ gut“, „◇ teils gut“, „◆◇ gut“ oder nur das Wort. PLATZHALTER: dieselbe
    /// Regel wie `BewertungsPlatz.beschriftung` im Kern (dessen Wert lässt sich in der App nicht bauen); SC1 nimmt die Kern-Stelle.
    static func bewertungsPlatz(_ wert: AufnahmeBewertung, empfehlung: AufnahmeBewertung?, deine: AufnahmeBewertung?) -> String {
        let du = deine == wert ? TakeBewertung(wert: wert, vomNutzer: true).zeichen : ""
        let ki = empfehlung == wert ? TakeBewertung(wert: wert, vomNutzer: false).zeichen : ""
        let zeichen = du + ki
        return zeichen.isEmpty ? wert.wort : zeichen + " " + wert.wort
    }

    // MARK: Sätze

    static func take(_ nummer: Int) -> String { "Take " + String(nummer) }

    /// „Film 0:34 · Ziel 0:40“.
    static func dauer(_ ms: Int, ziel: Int?) -> String {
        let film = "Film " + DauerText.uhr(ms: ms)
        guard let ziel else { return film }
        return film + " \u{00B7} Ziel " + DauerText.uhr(ms: ziel)
    }

    /// „Kam. B“.
    static func kameraName(_ kamera: KameraBuchstabe) -> String { "Kam. " + kamera.rawValue }

    /// „Kam. D · Regie“ für die erste Kamera eines Stücks.
    static func kameraWahl(_ kamera: KameraBuchstabe, regie: Bool) -> String {
        kameraName(kamera) + (regie ? " \u{00B7} Regie" : "")
    }

    /// „1.1 b · Begrüßung“.
    static func stueckTitel(_ s: SchnittStueck) -> String { s.name + " \u{00B7} " + s.szene }

    /// „Take 3 · 0:05 · Kam. D → B · Harter Schnitt“.
    static func stueckZeile(_ s: SchnittStueck, laengeMs: Int) -> String {
        var teile: [String] = []
        if let take = s.take { teile.append(take.titel) }
        teile.append(DauerText.uhr(ms: laengeMs))
        let kameras = s.wechsel.sorted { $0.abMs < $1.abMs }.map { $0.kamera.rawValue }
        teile.append("Kam. " + kameras.joined(separator: " \u{2192} "))
        teile.append(s.uebergang.wort)
        return teile.joined(separator: " \u{00B7} ")
    }

    /// „1,6 s“.
    static func sekunden(_ ms: Int) -> String {
        let zehntel = (max(0, ms) + 50) / 100
        return String(zehntel / 10) + "," + String(zehntel % 10) + " s"
    }

    /// „Raus: 0:13 bis 0:15 · 2,0 s“.
    static func rausSpanne(vonMs: Int, bisMs: Int) -> String {
        "Raus: " + DauerText.uhr(ms: vonMs) + " bis " + DauerText.uhr(ms: bisMs) + " \u{00B7} " + sekunden(bisMs - vonMs)
    }

    /// Unter „Stille“: „3 Pausen raus · 0:05 kürzer“ oder „Bleibt im Film“.
    static func stilleZeile(an: Bool, anzahl: Int, ms: Int) -> String {
        guard an else { return "Pausen bleiben im Film" }
        let pausen = anzahl == 1 ? "1 Pause raus" : String(anzahl) + " Pausen raus"
        return pausen + " \u{00B7} " + sekunden(ms) + " kürzer"
    }

    /// „Pause in 2.1 a · 1,6 s“.
    static func pause(_ stueck: String, ms: Int) -> String { "Pause in " + stueck + " \u{00B7} " + sekunden(ms) }

    /// „Gilt für 1.1 b“ / „Gilt ab 0:14“ im Blatt „Kamera“.
    static func kameraGilt(stueck: String, abMs: Int?) -> String {
        guard let abMs else { return "Gilt für " + stueck }
        return "Gilt ab " + DauerText.uhr(ms: abMs) + " in " + stueck
    }

    /// „Wie 1.1 b beginnt“ im Blatt „Übergang“.
    static func uebergangFrage(_ stueck: String) -> String { "Wie " + stueck + " beginnt" }

    /// „0:05 · Einen Tisch aus altem Holz“ unter einem Take im Blatt „Take“.
    static func takeZeile(_ take: SchnittTake) -> String { DauerText.uhr(ms: take.dauerMs) + " \u{00B7} " + take.inhalt }

    /// „Takes für 1.1 b“ im Blatt „Take“.
    static func takesFuer(_ stueck: String) -> String { "Takes für " + stueck }

    // MARK: Rückgängig-Hinweis

    static func takeGewaehlt(_ nummer: Int) -> String { take(nummer) + " gewählt" }
    static func kameraGewaehlt(_ kamera: KameraBuchstabe) -> String { kameraName(kamera) + " gewählt" }
    static func geteilt(_ zeit: String, _ kamera: KameraBuchstabe) -> String { "Geteilt bei " + zeit + ", ab hier " + kameraName(kamera) }
    static func herausgenommen(_ ms: Int) -> String { "Stelle raus (" + sekunden(ms) + ")" }
    static let zurueckgeholt = "Stelle zurückgeholt"
    static let pauseRaus = "Pause raus"
    static let pauseBleibt = "Pause bleibt"
    static let stilleRaus = "Stille raus"
    static let stilleBleibt = "Stille bleibt im Film"
    static func uebergangGewaehlt(_ art: SchnittUebergang) -> String { "Übergang: " + art.wort }
    static let kanteGezogen = "Kante gezogen"
}

/// Die Wörter von „Film sichern“ (Platzhalter bis SC3, siehe oben).
enum FilmSichernText {
    static let titel = "Film sichern"
    static let starten = "Film sichern"
    static let abbrechen = "Abbrechen"
    static let weitermachen = "Weitermachen"
    static let nochmal = "Nochmal versuchen"
    static let inFotos = "In Fotos ansehen"
    static let zurueck = "Zurück zum Schnitt"
    static let fotosNichtErlaubt = "Cutr darf nichts in Fotos legen. Erlaub es in den Einstellungen."
    static let bauGingNicht = "Der Film ließ sich nicht sichern."
    static let bildschirmBleibt = "Lass Cutr offen, bis der Film fertig ist."
    static func fehlen(_ anzahl: Int) -> String {
        anzahl == 1 ? "1 Stück liegt nicht auf diesem iPhone und bleibt schwarz."
            : String(anzahl) + " Stücke liegen nicht auf diesem iPhone und bleiben schwarz."
    }

    static let schrittHolen = "Stücke holen"
    static let schrittBauen = "Film bauen"
    static let schrittFotos = "In Fotos legen"
    static let geraete = "iPhones"
    static let platz = "Platz auf diesem iPhone"
    static let diesesIPhone = "dieses iPhone"
    static let beieinander = "Lass die iPhones beieinander und entsperrt."
    static let geholtesBleibt = "Was schon geholt ist, bleibt."

    static func holenZeile(stuecke: Int, geraete: Int) -> String {
        String(stuecke) + " Stücke in voller Qualität von " + (geraete == 1 ? "1 iPhone" : String(geraete) + " iPhones")
    }
    static func bauenZeile(dauer: String) -> String { dauer + " lang, aus allen Stücken" }
    static let fotosZeile = "Danach liegt der Film in Fotos"

    static func stueckeVon(_ fertig: Int, _ alle: Int) -> String { String(fertig) + " von " + String(alle) + " Stücken" }
    static func stueckeZahl(_ anzahl: Int) -> String { anzahl == 1 ? "1 Stück" : String(anzahl) + " Stücke" }
    /// „Kamera D · dieses iPhone“ oder „Kamera B“.
    static func geraetName(_ kamera: KameraBuchstabe, hier: Bool) -> String {
        "Kamera " + kamera.rawValue + (hier ? " \u{00B7} " + diesesIPhone : "")
    }
    /// Öffnet die App Fotos.
    static let fotosAdresse = "photos-redirect://"
    static func gb(_ zehntel: Int) -> String { String(zehntel / 10) + "," + String(zehntel % 10) + " GB" }
    static func platzZeile(braucht: Int, frei: Int) -> String { "Braucht " + gb(braucht) + " \u{00B7} frei " + gb(frei) }

    static let wartet = "wartet"
    static let laeuft = "läuft"
    static let fertig = "fertig"
    static let liegtHier = "liegt schon hier"
    static let bereit = "bereit"
    static let nichtErreichbar = "nicht erreichbar"

    static func unterbrochen(_ fertig: Int, _ alle: Int) -> String {
        "Unterbrochen bei " + String(fertig) + " von " + String(alle) + " Stücken."
    }
    static func nichtErreichbarSatz(_ kamera: KameraBuchstabe) -> String {
        "Das iPhone von Kamera " + kamera.rawValue + " antwortet nicht."
    }
    static let nichtErreichbarTun = "Entsperr es, öffne Cutr und leg es neben dieses iPhone."
    static func zuWenigPlatz(fehlt: Int) -> String { "Auf diesem iPhone fehlen " + gb(fehlt) + "." }
    static let zuWenigPlatzTun = "Lösch etwas in Fotos oder Dateien, dann nochmal versuchen."
    static let fertigSatz = "Der Film liegt in Fotos."
    static func fertigZeile(dauer: String, mb: Int) -> String { dauer + " \u{00B7} " + String(mb) + " MB \u{00B7} volle Qualität" }
}
