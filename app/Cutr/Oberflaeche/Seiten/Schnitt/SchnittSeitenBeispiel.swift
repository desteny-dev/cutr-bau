import Foundation
import DrehKern

// Auftrag D11: erfundene Beispiel-Daten für die Schnitt-Seite (Katalog und Bilder) und, bis SC1 kommt, das Modell aus dem
// Rohschnitt des Kerns. Alles erfunden: das Video „Der Tisch“ wie in `TakeBeispiel` (Kapitel „Einstieg“ mit der Szene „Begrüßung“,
// Kapitel „Bau“ mit der Szene „Leim“), Kamera D ist die Regie, Kamera B steht daneben.

enum SchnittSeitenBeispiel {
    static let titel = "Der Tisch"

    /// Das Video im normalen Zustand: 1.1 b ist gewählt (Take 3, Empfehlung), mitten darin wechselt die Kamera auf B,
    /// in 2.1 a und 2.2 a fehlt je eine Pause (Stille), in 2.1 b ist eine Stelle von Hand herausgenommen.
    static func modell() -> SchnittModell {
        let kapitel = [
            SchnittKapitel(nummer: 1, name: "Einstieg", ton: 1),
            SchnittKapitel(nummer: 2, name: "Bau", ton: 2),
        ]
        let stuecke = [
            stueck(1, "1.1 a", "Begrüßung", kapitel: 0, takes: [
                SchnittTake(nummer: 1, dauerMs: 5_000, inhalt: "Hallo, heute bauen wir", empfehlung: .gut, deine: nil),
            ], wahl: 1, kameras: [.d, .b], wechsel: [KameraWechsel(abMs: 0, kamera: .d)]),
            stueck(2, "1.1 b", "Begrüßung", kapitel: 0, takes: [
                SchnittTake(nummer: 1, dauerMs: 6_200, inhalt: "Einen Tisch aus, äh", empfehlung: .schlecht, deine: nil),
                SchnittTake(nummer: 2, dauerMs: 5_800, inhalt: "Einen Tisch aus altem Holz", empfehlung: .teilsGut, deine: .gut),
                SchnittTake(nummer: 3, dauerMs: 5_400, inhalt: "Einen Tisch aus altem Holz", empfehlung: .gut, deine: nil),
            ], wahl: 3, kameras: [.d, .b], wechsel: [KameraWechsel(abMs: 0, kamera: .d), KameraWechsel(abMs: 2_600, kamera: .b)]),
            stueck(3, "1.1 c", "Begrüßung", kapitel: 0, takes: [
                SchnittTake(nummer: 1, dauerMs: 4_900, inhalt: "Das braucht ihr dafür", empfehlung: .teilsGut, deine: nil),
                SchnittTake(nummer: 2, dauerMs: 4_600, inhalt: "Das braucht ihr dafür", empfehlung: .gut, deine: .gut),
            ], wahl: 2, kameras: [.d, .b], wechsel: [KameraWechsel(abMs: 0, kamera: .b)]),
            stueck(4, "2.1 a", "Leim", kapitel: 1, takes: [
                SchnittTake(nummer: 1, dauerMs: 7_400, inhalt: "Zuerst kommt der Leim", empfehlung: .teilsGut, deine: nil),
            ], wahl: 1, kameras: [.d, .b], wechsel: [KameraWechsel(abMs: 0, kamera: .d)]),
            stueck(5, "2.1 b", "Leim", kapitel: 1, takes: [
                SchnittTake(nummer: 1, dauerMs: 8_600, inhalt: "Dünn auftragen, dann", empfehlung: .gut, deine: nil),
                SchnittTake(nummer: 2, dauerMs: 8_200, inhalt: "Dünn auftragen, dann pressen", empfehlung: .gut, deine: nil),
            ], wahl: 2, kameras: [.d, .b], wechsel: [KameraWechsel(abMs: 0, kamera: .d), KameraWechsel(abMs: 4_000, kamera: .b)]),
            stueck(6, "2.2 a", "Leim", kapitel: 1, takes: [
                SchnittTake(nummer: 1, dauerMs: 6_800, inhalt: "Über Nacht trocknen lassen", empfehlung: .gut, deine: nil),
            ], wahl: 1, kameras: [.d, .b], wechsel: [KameraWechsel(abMs: 0, kamera: .b)]),
        ]
        let auslassungen = [
            SchnittAuslassung(id: 1, stueckId: 4, takeNummer: 1, vonMs: 3_000, bisMs: 4_600, quelle: .stille, gilt: true),
            SchnittAuslassung(id: 2, stueckId: 5, takeNummer: 2, vonMs: 5_400, bisMs: 6_600, quelle: .hand, gilt: true),
            SchnittAuslassung(id: 3, stueckId: 6, takeNummer: 1, vonMs: 2_200, bisMs: 4_200, quelle: .stille, gilt: true),
            SchnittAuslassung(id: 4, stueckId: 1, takeNummer: 1, vonMs: 3_600, bisMs: 4_400, quelle: .stille, gilt: false),
        ]
        var modell = SchnittModell(
            kapitel: kapitel, stuecke: stuecke, auslassungen: auslassungen, zielMs: 40_000, gewaehlt: 2, zeigerMs: 0)
        if let lage = modell.lage(2) { modell.zeigerMs = lage.vonMs + 2_000 }
        return modell
    }

    /// Wie `modell()`, aber bei 1.1 c liegt die Aufnahme nicht auf diesem iPhone.
    static func mitLuecke() -> SchnittModell {
        var ergebnis = Self.modell()
        if let stelle = ergebnis.stuecke.firstIndex(where: { $0.id == 3 }) { ergebnis.stuecke[stelle].fehlt = true }
        return ergebnis
    }

    private static func stueck(
        _ id: Int, _ name: String, _ szene: String, kapitel: Int, takes: [SchnittTake], wahl: Int,
        kameras: [KameraBuchstabe], wechsel: [KameraWechsel]
    ) -> SchnittStueck {
        SchnittStueck(
            id: id, name: name, szene: szene, kapitel: kapitel, takes: takes, takeNummer: wahl,
            rohMs: takes.first?.dauerMs ?? 0, kameras: kameras, wechsel: wechsel)
    }
}

extension SchnittModell {
    /// Bis SC1: das Modell aus dem Rohschnitt, den der Kern rechnet (`Film`). Ein Stück je Stück des Films, ohne Takes zur Wahl
    /// (die liegen auf der Seite „Takes“), ohne Kapitel-Namen und ohne Auslassungen; die Kamera ist die des Stücks.
    static func aus(film: Film) -> SchnittModell {
        let stuecke = film.stuecke.enumerated().map { (paar: (offset: Int, element: FilmStueck)) -> SchnittStueck in
            let stelle = paar.offset
            let teil = paar.element
            return SchnittStueck(
                id: stelle + 1, name: String(stelle + 1), szene: "", kapitel: 0, takes: [], takeNummer: 0,
                rohMs: max(0, teil.filmBisMs - teil.filmVonMs), kameras: [teil.kamera],
                wechsel: [KameraWechsel(abMs: 0, kamera: teil.kamera)], fehlt: teil.bild == nil)
        }
        return SchnittModell(
            kapitel: [SchnittKapitel(nummer: 1, name: "", ton: 1)], stuecke: stuecke, auslassungen: [],
            zielMs: nil, gewaehlt: 1, zeigerMs: 0)
    }
}
