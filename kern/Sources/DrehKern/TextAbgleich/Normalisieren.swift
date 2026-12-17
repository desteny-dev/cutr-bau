import Foundation

/// Ein Wort nach dem Normalisieren: klein, ohne Satzzeichen, Zahlen ausgeschrieben, mit Lautschlüssel.
public struct Marke: Hashable, Sendable {
    public let wort: String
    /// Grober Lautschlüssel (z. B. „mould“ und „mold“ → „mlt“), für falsch erkannte Wörter.
    public let schluessel: String

    public init(_ wort: String) {
        self.wort = wort
        self.schluessel = Normalisieren.lautSchluessel(wort)
    }
}

/// Wörter vergleichbar machen: Groß-/Kleinschreibung, Satzzeichen, Zahlen als Wort oder Ziffer, Akzent.
/// Eine Stelle für alle Regeln dazu; Text und Stimme laufen durch dieselben Funktionen.
public enum Normalisieren {
    /// Ähnlichkeit, ab der ein Wort als „passend“ (gesagt) zählt.
    public static let passend = 0.7

    /// Zerlegt einen Text (Satz oder ein gehörtes Wort) in Marken. `wortNummern` sagt je Marke,
    /// aus welchem Wort des Texts (getrennt an Leerzeichen) sie stammt.
    public static func marken(_ text: String, sprache: String = "en") -> (marken: [Marke], wortNummern: [Int]) {
        var marken: [Marke] = []
        var nummern: [Int] = []
        let roh = text.split(whereSeparator: { $0.isWhitespace })
        for (nummer, wort) in roh.enumerated() {
            for teil in woerterIn(String(wort), sprache: sprache) {
                marken.append(Marke(teil))
                nummern.append(nummer)
            }
        }
        return (marken, nummern)
    }

    /// Zögerlaute („äh“, „uh“), die beim Hören übergangen werden (nur wenn sie nicht im Text stehen).
    /// Nicht zu verwechseln mit den Füllwörtern (`TextRegel.istFuellwort`: „mit“, „the“), die nie Tag oder Kurztitel werden.
    public static func istZoegerlaut(_ wort: String, sprache: String) -> Bool {
        zoegerlaute.contains(wort) || (sprache.hasPrefix("de") && zoegerlauteDe.contains(wort))
    }

    static let zoegerlaute: Set<String> = ["uh", "um", "uhm", "umm", "erm", "hmm", "hm", "mm", "mhm", "uhh", "ahm"]
    static let zoegerlauteDe: Set<String> = ["ah", "ahm", "ehm", "oh"]

    /// Ähnlichkeit zweier Marken: 1 gleich, 0,7 ähnlich (ein Buchstabe anders oder gleicher Lautschlüssel), sonst 0.
    /// Wörter bis 2 Buchstaben zählen nur gleich.
    public static func aehnlichkeit(_ a: Marke, _ b: Marke) -> Double {
        if a.wort == b.wort { return 1 }
        let la = a.wort.count, lb = b.wort.count
        if min(la, lb) < 3 { return 0 }
        if a.schluessel == b.schluessel && a.schluessel.count >= 2 { return passend }
        let erlaubt = max(la, lb) >= 7 ? 2 : (min(la, lb) >= 4 ? 1 : 0)
        if erlaubt > 0 && abs(la - lb) <= erlaubt && abstand(a.wort, b.wort, hoechstens: erlaubt) <= erlaubt {
            return passend
        }
        return 0
    }

    // MARK: - Wörter

    /// Ein Wort (ohne Leerzeichen) → Marken. Bindestriche trennen, Ziffern werden ausgeschrieben.
    static func woerterIn(_ wort: String, sprache: String) -> [String] {
        var text = TextRegel.falten(wort)
        // Tausender-Trenner zwischen Ziffern entfernen: 1,150 → 1150 (de: 1.150 → 1150).
        text = ohneTrenner(text, sprache: sprache)
        var ergebnis: [String] = []
        // An allem trennen, was kein Buchstabe, keine Ziffer, kein Dezimalpunkt und kein % ist.
        var stueck = ""
        func abschliessen() {
            if !stueck.isEmpty { ergebnis.append(contentsOf: stueckWoerter(stueck, sprache: sprache)) }
            stueck = ""
        }
        let zeichen = Array(text)
        for (i, z) in zeichen.enumerated() {
            if z == "'" || z == "’" { continue }  // don't → dont
            if z.isLetter || z.isNumber || z == "%" {
                stueck.append(z)
            } else if (z == "." || z == ","), i > 0, i + 1 < zeichen.count, zeichen[i - 1].isNumber, zeichen[i + 1].isNumber {
                stueck.append(".")
            } else {
                abschliessen()
            }
        }
        abschliessen()
        return ergebnis
    }

    /// Ein Stück aus Buchstaben, Ziffern, „.“ und „%“ → Wörter.
    static func stueckWoerter(_ stueck: String, sprache: String) -> [String] {
        var ergebnis: [String] = []
        var lauf = ""
        var laufZiffern = false
        var i = stueck.startIndex
        func lauffertig() {
            guard !lauf.isEmpty else { return }
            if laufZiffern {
                ergebnis.append(contentsOf: zahlWoerter(lauf, sprache: sprache))
            } else {
                ergebnis.append(lauf)
            }
            lauf = ""
        }
        while i < stueck.endIndex {
            let z = stueck[i]
            if z == "%" {
                lauffertig()
                ergebnis.append(sprache.hasPrefix("de") ? "prozent" : "percent")
            } else {
                let ziffer = z.isNumber || (z == "." && laufZiffern)
                if !lauf.isEmpty && ziffer != laufZiffern {
                    let rest = String(stueck[i...]).filter { $0.isLetter }
                    if laufZiffern, sprache.hasPrefix("en"), rest.count == 2, ["st", "nd", "rd", "th"].contains(rest) {
                        // 1st, 2nd, 47th → first, second, forty seventh
                        ergebnis.append(contentsOf: ordnungszahl(lauf))
                        lauf = ""
                        return ergebnis
                    }
                    lauffertig()
                }
                laufZiffern = ziffer
                lauf.append(z)
            }
            i = stueck.index(after: i)
        }
        lauffertig()
        return ergebnis.filter { !$0.isEmpty }
    }

    static func ohneTrenner(_ text: String, sprache: String) -> String {
        // „1,150“ (en) bzw. „1.150“ (de): Trenner zwischen Ziffern, gefolgt von genau drei Ziffern.
        let trenner: Character = sprache.hasPrefix("de") ? "." : ","
        let z = Array(text)
        var aus = ""
        for i in z.indices {
            if z[i] == trenner, i > 0, z[i - 1].isNumber, i + 3 < z.count,
               z[i + 1].isNumber, z[i + 2].isNumber, z[i + 3].isNumber,
               i + 4 == z.count || !z[i + 4].isNumber {
                continue
            }
            aus.append(z[i])
        }
        return aus
    }

    // MARK: - Zahlen

    /// Ziffern → Wörter. Englisch: 47 → forty seven, 1150 → eleven fifty, 3.5 → three point five.
    /// Deutsch: ein Wort, 47 → siebenundvierzig.
    static func zahlWoerter(_ ziffern: String, sprache: String) -> [String] {
        let teile = ziffern.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard let ganz = teile.first, !ganz.isEmpty else { return [] }
        let de = sprache.hasPrefix("de")
        var woerter: [String] = []
        if ganz.count > 9 || Int(ganz) == nil {
            woerter = ganz.map { ziffer($0, de: de) }
        } else if de {
            woerter = [deutsch(Int(ganz)!)]
        } else {
            woerter = englisch(Int(ganz)!)
        }
        if teile.count > 1 {
            woerter.append(de ? "komma" : "point")
            for rest in teile.dropFirst() { woerter.append(contentsOf: rest.map { ziffer($0, de: de) }) }
        }
        return woerter
    }

    static func ziffer(_ z: Character, de: Bool) -> String {
        guard let n = z.wholeNumberValue else { return String(z) }
        return de ? deutsch(n) : einer[n]
    }

    static let einer = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
                        "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
    static let zehner = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]

    static func unter100(_ n: Int) -> [String] {
        if n < 20 { return [einer[n]] }
        return [zehner[n / 10]] + (n % 10 > 0 ? [einer[n % 10]] : [])
    }

    static func unter1000(_ n: Int) -> [String] {
        if n < 100 { return unter100(n) }
        return [einer[n / 100], "hundred"] + (n % 100 > 0 ? unter100(n % 100) : [])
    }

    /// Englisch wie gesprochen. Vierstellige Zahlen mit Hunderter-Ziffer werden paarweise gesprochen
    /// (1150 → eleven fifty, 1907 → nineteen oh seven), sonst ganz (2026 → two thousand twenty six).
    static func englisch(_ n: Int) -> [String] {
        if n == 0 { return ["zero"] }
        if n >= 1100 && n <= 9999 && (n / 100) % 10 != 0 {
            let hoch = n / 100, tief = n % 100
            if tief == 0 { return unter100(hoch) + ["hundred"] }
            if tief < 10 { return unter100(hoch) + ["oh", einer[tief]] }
            return unter100(hoch) + unter100(tief)
        }
        var woerter: [String] = []
        var rest = n
        if rest >= 1_000_000 {
            woerter += unter1000(rest / 1_000_000) + ["million"]
            rest %= 1_000_000
        }
        if rest >= 1000 {
            woerter += unter1000(rest / 1000) + ["thousand"]
            rest %= 1000
        }
        if rest > 0 { woerter += unter1000(rest) }
        return woerter
    }

    static func ordnungszahl(_ ziffern: String) -> [String] {
        guard let n = Int(ziffern), n < 1_000_000_000 else { return [ziffern] }
        var woerter = englisch(n)
        let letztes = woerter.removeLast()
        let besonders = ["one": "first", "two": "second", "three": "third", "five": "fifth",
                         "eight": "eighth", "nine": "ninth", "twelve": "twelfth"]
        if let b = besonders[letztes] {
            woerter.append(b)
        } else if letztes.hasSuffix("y") {
            woerter.append(String(letztes.dropLast()) + "ieth")
        } else {
            woerter.append(letztes + "th")
        }
        return woerter
    }

    static let deEiner = ["null", "eins", "zwei", "drei", "vier", "funf", "sechs", "sieben", "acht", "neun", "zehn",
                          "elf", "zwolf", "dreizehn", "vierzehn", "funfzehn", "sechzehn", "siebzehn", "achtzehn", "neunzehn"]
    static let deZehner = ["", "", "zwanzig", "dreissig", "vierzig", "funfzig", "sechzig", "siebzig", "achtzig", "neunzig"]

    /// Deutsch als ein Wort, gefaltet (ü → u, ß → ss).
    static func deutsch(_ n: Int) -> String {
        func u100(_ n: Int) -> String {
            if n < 20 { return deEiner[n] }
            let e = n % 10
            return (e > 0 ? (e == 1 ? "ein" : deEiner[e]) + "und" : "") + deZehner[n / 10]
        }
        func u1000(_ n: Int) -> String {
            if n < 100 { return u100(n) }
            let h = n / 100
            return (h == 1 ? "ein" : deEiner[h]) + "hundert" + (n % 100 > 0 ? u100(n % 100) : "")
        }
        if n < 1000 { return u1000(n) }
        if n < 1_000_000 {
            let t = n / 1000
            return (t == 1 ? "ein" : u1000(t)) + "tausend" + (n % 1000 > 0 ? u1000(n % 1000) : "")
        }
        return String(n)
    }

    // MARK: - Lautschlüssel und Abstand

    /// Grober Lautschlüssel für Englisch mit deutschem Akzent: th → s, w → v, z → s, c → k, Vokale fallen weg
    /// (außer am Anfang), doppelte Laute einmal, am Ende d → t, g → k, b → p.
    public static func lautSchluessel(_ wort: String) -> String {
        var s = wort
        for (alt, neu) in [("x", "ks"), ("sch", "§"), ("th", "s"), ("ph", "f"), ("sh", "§"), ("ch", "§"),
                           ("ck", "k"), ("qu", "kv"), ("w", "v"), ("z", "s"), ("c", "k"), ("q", "k")] {
            s = s.replacingOccurrences(of: alt, with: neu)
        }
        let zeichen = Array(s)
        guard let erstes = zeichen.first else { return "" }
        var aus = [erstes]
        for z in zeichen.dropFirst() where !"aeiouyh".contains(z) {
            if aus.last != z { aus.append(z) }
        }
        let hart: [Character: Character] = ["d": "t", "g": "k", "b": "p"]
        if aus.count > 1, let letztes = aus.last, let h = hart[letztes] {
            aus[aus.count - 1] = h
        }
        return String(aus)
    }

    /// Levenshtein-Abstand, bricht ab, sobald er `hoechstens` sicher übersteigt.
    static func abstand(_ a: String, _ b: String, hoechstens: Int) -> Int {
        let x = Array(a), y = Array(b)
        if x.isEmpty { return y.count }
        if y.isEmpty { return x.count }
        var vorher = Array(0...y.count)
        var jetzt = [Int](repeating: 0, count: y.count + 1)
        for i in 1...x.count {
            jetzt[0] = i
            var kleinste = jetzt[0]
            for j in 1...y.count {
                let kosten = x[i - 1] == y[j - 1] ? 0 : 1
                jetzt[j] = min(vorher[j] + 1, jetzt[j - 1] + 1, vorher[j - 1] + kosten)
                kleinste = min(kleinste, jetzt[j])
            }
            if kleinste > hoechstens { return kleinste }
            swap(&vorher, &jetzt)
        }
        return vorher[y.count]
    }

    // MARK: - Sätze

    /// Teilt einen Fließtext in Sätze (nach . ! ? gefolgt von Leerraum). Für Probe-Texte ohne Plan.
    public static func saetze(_ text: String) -> [String] {
        var saetze: [String] = []
        var satz = ""
        let z = Array(text)
        for (i, c) in z.enumerated() {
            satz.append(c)
            if ".!?".contains(c), i + 1 == z.count || z[i + 1].isWhitespace {
                let fertig = satz.trimmingCharacters(in: .whitespacesAndNewlines)
                if !fertig.isEmpty { saetze.append(fertig) }
                satz = ""
            }
        }
        let rest = satz.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rest.isEmpty { saetze.append(rest) }
        return saetze
    }
}
