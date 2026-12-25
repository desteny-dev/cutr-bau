import Foundation
import DrehKern

// Auftrag D11/SN: die festen Wörter der Schnitt-Fläche und von „Film sichern“, an einer Stelle. Die Sätze der Änderungen
// (Rückgängig-Hinweis) und die Sekunden stehen im Kern (`SchnittTexte`); hier nur, was die Seite allein zeigt.

enum SchnittText {
    /// Der Eingang auf der Video-Seite: eine Zeile unter „Schneiden“.
    static let einstieg = "Film ansehen, Takes tauschen, sichern"
    static let imSchnitt = "Im Schnitt ansehen"

    static let stelleRaus = "Stelle raus"
    static let raus = "Raus"
    static let abbrechen = "Abbrechen"
    static let schliessen = "Schließen"
    static let alleTakes = "Alle Takes und Vorschau"
    static let zeiger = "Zeiger"
    static let rueckgaengig = "Rückgängig"
    static let wiederholen = "Wiederholen"
    static let anhalten = "Anhalten"
    static let bewertung = TakeSeitenText.bewertung
    static let griffAnfang = TakeSeitenText.griffAnfang
    static let griffEnde = TakeSeitenText.griffEnde
    static let zurueckholen = "Tippen holt die Stelle zurück"

    /// So weit rückt eine Kante oder ein Griff mit VoiceOver (ms).
    static let schrittMs = TakeSeitenText.griffSchrittMs
    /// So weit rückt der Zeiger mit VoiceOver (ms).
    static let zeigerSchrittMs = 1000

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

    /// „Kamera B“ (VoiceOver an einem Buchstaben).
    static func kameraVorlesen(_ kamera: KameraBuchstabe) -> String { "Kamera " + kamera.rawValue }

    /// „0:12 / 0:45“ über der Timeline.
    static func zeit(_ zeigerMs: Int, von dauerMs: Int) -> String {
        DauerText.uhr(ms: zeigerMs) + " / " + DauerText.uhr(ms: dauerMs)
    }

    /// Über dem großen Bild, solange eine Kante gezogen wird: „Ende · 1,2 s kürzer“, „Anfang · 0,5 s länger“, „Ende“.
    static func kantenHinweis(_ seite: RandSeite, umMs: Int) -> String {
        let wo = seite == .anfang ? griffAnfang : griffEnde
        guard umMs != 0 else { return wo }
        return wo + " \u{00B7} " + SchnittTexte.sekunden(abs(umMs)) + (umMs > 0 ? " länger" : " kürzer")
    }

    /// „Schnittstelle · Harter Schnitt“ (VoiceOver und die Zeile zur gewählten Schnittstelle).
    static func naht(_ art: UebergangArt) -> String { "Schnittstelle \u{00B7} " + art.wort }

    /// „Pause, 1,6 s, raus“ (VoiceOver an der Marke).
    static func pauseVorlesen(raus: Bool, ms: Int) -> String {
        "Pause, " + SchnittTexte.sekunden(ms) + (raus ? ", raus" : ", bleibt im Film")
    }

    /// „Stelle raus, 1,6 s“ (VoiceOver an der Schere).
    static func stelleVorlesen(ms: Int) -> String { stelleRaus + ", " + SchnittTexte.sekunden(ms) }

    /// „Raus: 0:13 bis 0:15 · 2,0 s“.
    static func rausSpanne(vonMs: Int, bisMs: Int) -> String {
        "Raus: " + DauerText.uhr(ms: vonMs) + " bis " + DauerText.uhr(ms: bisMs) + " \u{00B7} " + SchnittTexte.sekunden(bisMs - vonMs)
    }

    /// Zur gewählten Pause: „3 Pausen raus · 5,0 s kürzer“ oder „Pausen bleiben im Film“.
    static func stilleZeile(an: Bool, anzahl: Int, ms: Int) -> String {
        guard an else { return "Pausen bleiben im Film" }
        let pausen = anzahl == 1 ? "1 Pause raus" : String(anzahl) + " Pausen raus"
        return pausen + " \u{00B7} " + SchnittTexte.sekunden(ms) + " kürzer"
    }

    /// „Pause in 2.1 a · 1,6 s“.
    static func pause(_ stueck: String, ms: Int) -> String { "Pause in " + stueck + " \u{00B7} " + SchnittTexte.sekunden(ms) }

    /// „0:05 · Einen Tisch aus altem Holz“ unter einem Take in der Wahl.
    static func takeUnten(dauerMs: Int, inhalt: String?) -> String {
        guard let inhalt, !inhalt.isEmpty else { return DauerText.uhr(ms: dauerMs) }
        return DauerText.uhr(ms: dauerMs) + " \u{00B7} " + inhalt
    }

    /// „Takes für 1.1 b“ im Blatt.
    static func takesFuer(_ stueck: String) -> String { "Takes für " + stueck }
}

/// Die Wörter von „Film sichern“ (`FilmSicherer`; Knopf oben rechts auf der Film-Seite und im Schnitt). Auftrag SI: Der Nutzer
/// liest nur diese deutschen Sätze, nie den Text von AVFoundation; was technisch schiefging, steht im Protokoll.
enum FilmSichernText {
    static let sichern = "Film sichern"
    static let baut = "Film wird gesichert"
    static let abbrechen = "Abbrechen"
    static let nochmal = "Nochmal versuchen"
    static let inFotos = "In Fotos ansehen"
    static let fotosNichtErlaubt = "Cutr darf nichts in Fotos legen. Erlaub es in den Einstellungen."
    static let bauGingNicht = "Der Film ließ sich nicht sichern. Versuch es noch einmal."
    static let keinBild = "Im Film ist noch kein Bild, das sich sichern lässt."
    static let fotosGingNicht = "Der Film ist fertig, ließ sich aber nicht in Fotos legen. Ist auf dem iPhone noch Platz?"
    static let schliessen = "Schließen"
    /// Für VoiceOver: wie weit der Bau ist („40 %“).
    static func prozent(_ anteil: Double) -> String {
        String(Int((min(1, max(0, anteil)) * 100).rounded())) + " %"
    }
    /// Für VoiceOver und den Rundgang: so lang ist der Film in Fotos und so lang war er im Schnitt. Durfte Cutr Fotos nicht lesen,
    /// steht statt „In Fotos“ „Datei“ (die Länge der Datei, die nach Fotos ging).
    static func fertigWert(gesichertMs: Int?, filmMs: Int?, ausFotos: Bool) -> String {
        guard let gesichertMs, let filmMs else { return fertigSatz }
        return (ausFotos ? "In Fotos " : "Datei ") + String(gesichertMs) + " ms, im Schnitt " + String(filmMs) + " ms"
    }
    static let bildschirmBleibt = "Lass Cutr offen, bis der Film fertig ist."
    static let fertigSatz = "Der Film liegt in Fotos."
    static func fehlen(_ anzahl: Int) -> String {
        anzahl == 1 ? "1 Stück liegt nicht auf diesem iPhone und bleibt schwarz."
            : String(anzahl) + " Stücke liegen nicht auf diesem iPhone und bleiben schwarz."
    }
    /// Öffnet die App Fotos.
    static let fotosAdresse = "photos-redirect://"
}
