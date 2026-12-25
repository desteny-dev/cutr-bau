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
    static let wiederRein = "Wieder rein"
    static let pausenRaus = "Alle Pausen raus"
    static let pausenRein = "Alle Pausen wieder rein"
    static let trennen = "Trennen"
    static let entfernen = "Entfernen"
    static let ton = "Ton"
    static let stumm = "Stumm"
    static let lautstaerke = "Lautstärke"
    static let uebergang = "Übergang"
    static let schnitt = "Schnitt"
    static let dauer = "Dauer"
    static let takes = "Takes"
    static let zurueck = "Zurück"
    static let uebersicht = "Ganzer Film"
    static let uebersichtHinweis = "Hoch- oder runterwischen verschiebt den Ausschnitt"
    static let gesichert = "In Fotos gesichert"
    static let ansehen = "Ansehen"
    static let nochmalKurz = "Nochmal"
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

    static func prozent(_ wert: Int) -> String { String(wert) + " %" }

    static func take(_ nummer: Int) -> String { "Take " + String(nummer) }

    /// „Kamera B“ (VoiceOver an einem Buchstaben).
    static func kameraVorlesen(_ kamera: KameraBuchstabe) -> String { "Kamera " + kamera.rawValue }

    /// „0:12 / 0:45“ über der Timeline.
    static func zeit(_ zeigerMs: Int, von dauerMs: Int) -> String {
        DauerText.uhr(ms: zeigerMs) + " / " + DauerText.uhr(ms: dauerMs)
    }

    /// „Schnittstelle · Harter Schnitt“ (VoiceOver und die Zeile zur gewählten Schnittstelle).
    static func naht(_ art: UebergangArt) -> String { "Schnittstelle \u{00B7} " + art.wort }

    /// „Raus: 0:13 bis 0:15 · 2,0 s“.
    static func rausSpanne(vonMs: Int, bisMs: Int) -> String {
        "Raus: " + DauerText.uhr(ms: vonMs) + " bis " + DauerText.uhr(ms: bisMs) + " \u{00B7} " + SchnittTexte.sekunden(bisMs - vonMs)
    }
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
    static let fertigSatz = "Der Film liegt in Fotos."
    static func fehlen(_ anzahl: Int) -> String {
        anzahl == 1 ? "1 Stück liegt nicht auf diesem iPhone und bleibt schwarz."
            : String(anzahl) + " Stücke liegen nicht auf diesem iPhone und bleiben schwarz."
    }
    /// Öffnet die App Fotos.
    static let fotosAdresse = "photos-redirect://"
}
