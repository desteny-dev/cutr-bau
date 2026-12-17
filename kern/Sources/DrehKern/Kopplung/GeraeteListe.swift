import Foundation

// Regeln für die Geräte eines Drehs (Stufe 1, S01). Jede Funktion nimmt eine Liste und liefert
// eine neue Liste oder einen benannten Fehler. Die Reihenfolge der Liste bleibt erhalten.
//
// Regeln:
// - Höchstens 4 Geräte, höchstens eine Regie (für den Dreh: genau eine, `pruefen`).
// - Buchstaben A–D, jeder höchstens einmal. A gehört der Sony (Rolle `fremd`): fremd ⇔ A.
// - Vorgabe beim Hinzufügen: Regie D, Kamera der erste freie Buchstabe aus B, C, D;
//   ist D für die Regie schon vergeben, auch sie den ersten freien aus B, C, D.
// - Platz: kurzes Wort, höchstens 8 Zeichen; Vorgabe A „Totale“, B „nah“, C „oben“, D „vorne“.
// - Die Regie lässt sich nicht ausschalten und nicht entfernen (sie führt die Liste).
// - Gedächtnis (FK3B M11): Die Regie merkt sich je Gerät Buchstabe und Platz über Drehs hinweg. Ein bekanntes Gerät bekommt
//   beim Hinzufügen wieder seinen Buchstaben und Platz, wenn der Buchstabe frei ist; ein unbekanntes nimmt keinen Buchstaben,
//   den ein anderes bekanntes Gerät für sich hat (solange noch ein anderer frei ist). So hängt der Buchstabe nicht an der
//   Reihenfolge der `hallo`.

/// Benannte Fehler der Geräte-Regeln.
public enum GeraeteFehler: Error, Hashable, Sendable {
    /// Mehr als 4 Geräte.
    case zuVieleGeraete
    /// Für den Dreh fehlt die Regie.
    case keineRegie
    /// Eine zweite Regie.
    case mehrereRegien
    /// Der Buchstabe ist schon vergeben.
    case buchstabeDoppelt(KameraBuchstabe)
    /// Kein Buchstabe aus B, C, D frei.
    case keinBuchstabeFrei
    /// A gehört der Sony; ein anderes Gerät darf nicht A sein, die Sony nichts anderes.
    case aNurFuerFremd
    /// Ein Gerät mit dieser Kennung ist schon in der Liste.
    case geraetSchonDa(Kennung)
    /// Kein Gerät mit dieser Kennung.
    case unbekanntesGeraet(Kennung)
    /// Die Regie lässt sich nicht ausschalten oder entfernen.
    case regieBleibt
    /// Platz ist leer.
    case platzLeer
    /// Platz hat mehr als 8 Zeichen.
    case platzZuLang(String)
}

/// Regeln für die Geräte-Liste eines Drehs.
public enum GeraeteListe {
    public static let hoechstens = 4
    public static let platzHoechstens = 8
    /// Reihenfolge, in der freie Buchstaben vergeben werden.
    static let freieReihe: [KameraBuchstabe] = [.b, .c, .d]

    /// Vorgabe für den Platz je Buchstabe.
    public static func vorgabePlatz(_ buchstabe: KameraBuchstabe) -> String {
        switch buchstabe {
        case .a: return "Totale"
        case .b: return "nah"
        case .c: return "oben"
        case .d: return "vorne"
        }
    }

    /// Platz eines Geräts: eigenes Wort ohne Leerraum am Rand, sonst (auch wenn leer) die Vorgabe seines Buchstabens.
    public static func platz(_ geraet: Geraet) -> String {
        let eigenes = geraet.platz?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return eigenes.isEmpty ? vorgabePlatz(geraet.buchstabe) : eigenes
    }

    /// Anzeige-Name überall in der App: „B nah“.
    public static func anzeigeName(_ geraet: Geraet) -> String {
        geraet.buchstabe.rawValue + " " + platz(geraet)
    }

    /// Prüft eine ganze Liste für den Dreh: genau eine Regie, Buchstaben einmal, A ⇔ fremd, höchstens 4.
    public static func pruefen(_ liste: [Geraet]) throws {
        guard liste.count <= hoechstens else { throw GeraeteFehler.zuVieleGeraete }
        var ids = Set<Kennung>()
        var buchstaben = Set<KameraBuchstabe>()
        for g in liste {
            guard ids.insert(g.id).inserted else { throw GeraeteFehler.geraetSchonDa(g.id) }
            guard buchstaben.insert(g.buchstabe).inserted else { throw GeraeteFehler.buchstabeDoppelt(g.buchstabe) }
            guard (g.rolle == .fremd) == (g.buchstabe == .a) else { throw GeraeteFehler.aNurFuerFremd }
            if let p = g.platz { _ = try platzPruefen(p) }
        }
        let regien = liste.filter { $0.rolle == .regie }.count
        if regien == 0 { throw GeraeteFehler.keineRegie }
        if regien > 1 { throw GeraeteFehler.mehrereRegien }
    }

    /// Nimmt ein Gerät auf und vergibt Buchstabe und Platz nach der Vorgabe.
    public static func hinzufuegen(_ liste: [Geraet], id: Kennung, name: String, rolle: GeraetRolle) throws -> [Geraet] {
        guard liste.count < hoechstens else { throw GeraeteFehler.zuVieleGeraete }
        guard !liste.contains(where: { $0.id == id }) else { throw GeraeteFehler.geraetSchonDa(id) }
        let belegt = Set(liste.map(\.buchstabe))
        let buchstabe: KameraBuchstabe
        switch rolle {
        case .fremd:
            guard !belegt.contains(.a) else { throw GeraeteFehler.buchstabeDoppelt(.a) }
            buchstabe = .a
        case .regie:
            guard !liste.contains(where: { $0.rolle == .regie }) else { throw GeraeteFehler.mehrereRegien }
            if !belegt.contains(.d) {
                buchstabe = .d
            } else {
                guard let frei = freieReihe.first(where: { !belegt.contains($0) }) else { throw GeraeteFehler.keinBuchstabeFrei }
                buchstabe = frei
            }
        case .kamera:
            guard let frei = freieReihe.first(where: { !belegt.contains($0) }) else { throw GeraeteFehler.keinBuchstabeFrei }
            buchstabe = frei
        }
        var neu = liste
        neu.append(Geraet(id: id, name: name, rolle: rolle, buchstabe: buchstabe, platz: vorgabePlatz(buchstabe)))
        return neu
    }

    /// Wie `hinzufuegen`, mit dem Gedächtnis der Regie (Geräte früherer Drehs). Ein bekanntes Gerät bekommt seinen Buchstaben
    /// und Platz zurück, wenn der Buchstabe frei ist und zur Rolle passt (A ⇔ fremd). Sonst gilt die Vorgabe, nur ohne die
    /// Buchstaben anderer bekannter Geräte, die noch nicht da sind; bleibt nichts anderes frei, gilt die Vorgabe wie sie ist.
    public static func hinzufuegen(_ liste: [Geraet], id: Kennung, name: String, rolle: GeraetRolle,
                                   gedaechtnis: [Geraet]) throws -> [Geraet] {
        var neu = try hinzufuegen(liste, id: id, name: name, rolle: rolle)
        let belegt = Set(liste.map(\.buchstabe))
        let neuerIndex = neu.count - 1
        if let alt = gedaechtnis.first(where: { $0.id == id }),
           !belegt.contains(alt.buchstabe), (rolle == .fremd) == (alt.buchstabe == .a) {
            neu[neuerIndex].buchstabe = alt.buchstabe
            var platz = vorgabePlatz(alt.buchstabe)
            if let eigener = alt.platz, let geprueft = try? platzPruefen(eigener) { platz = geprueft }
            neu[neuerIndex].platz = platz
            return neu
        }
        guard rolle != .fremd else { return neu }
        let reserviert = Set(gedaechtnis.filter { g in g.id != id && !liste.contains(where: { $0.id == g.id }) }.map(\.buchstabe))
        let reihe: [KameraBuchstabe] = rolle == .regie ? [.d, .b, .c] : freieReihe
        if let frei = reihe.first(where: { !belegt.contains($0) && !reserviert.contains($0) }) {
            neu[neuerIndex].buchstabe = frei
            neu[neuerIndex].platz = vorgabePlatz(frei)
        }
        return neu
    }

    /// Ein Gerät mit gegebenem Buchstaben; der Platz kommt aus dem Gedächtnis, wenn es dasselbe Gerät mit demselben Buchstaben kennt,
    /// sonst ist es die Vorgabe des Buchstabens (zum Wiederherstellen aus dem Protokoll).
    static func erinnern(id: Kennung, name: String, rolle: GeraetRolle, buchstabe: KameraBuchstabe,
                         gedaechtnis: [Geraet]) -> Geraet {
        var platz = vorgabePlatz(buchstabe)
        if let alt = gedaechtnis.first(where: { $0.id == id }), alt.buchstabe == buchstabe,
           let eigener = alt.platz, let geprueft = try? platzPruefen(eigener) {
            platz = geprueft
        }
        return Geraet(id: id, name: name, rolle: rolle, buchstabe: buchstabe, platz: platz)
    }

    /// Das Gedächtnis nach einem Dreh: zuerst die Geräte der Liste (jetziger Buchstabe, Platz, Name), dann die früher bekannten,
    /// deren Buchstabe von keinem Gerät der Liste belegt ist. Jeder Buchstabe und jedes Gerät höchstens einmal.
    public static func merken(_ gedaechtnis: [Geraet], nach liste: [Geraet]) -> [Geraet] {
        var ergebnis = liste
        var buchstaben = Set(liste.map(\.buchstabe))
        var ids = Set(liste.map(\.id))
        for g in gedaechtnis {
            guard ids.insert(g.id).inserted, buchstaben.insert(g.buchstabe).inserted else { continue }
            ergebnis.append(g)
        }
        return ergebnis
    }

    /// Gibt einem Gerät einen anderen Buchstaben; hat ihn schon ein anderes Gerät, tauschen beide.
    /// Ein Platz, der noch die Vorgabe des alten Buchstabens ist, wird die Vorgabe des neuen; eigene Wörter bleiben.
    public static func buchstabeSetzen(_ liste: [Geraet], geraet id: Kennung, auf neu: KameraBuchstabe) throws -> [Geraet] {
        guard let i = liste.firstIndex(where: { $0.id == id }) else { throw GeraeteFehler.unbekanntesGeraet(id) }
        let alt = liste[i].buchstabe
        guard alt != neu else { return liste }
        var ergebnis = liste
        func setzen(_ index: Int, _ b: KameraBuchstabe) throws {
            var g = ergebnis[index]
            guard (g.rolle == .fremd) == (b == .a) else { throw GeraeteFehler.aNurFuerFremd }
            if g.platz == nil || g.platz == vorgabePlatz(g.buchstabe) { g.platz = vorgabePlatz(b) }
            g.buchstabe = b
            ergebnis[index] = g
        }
        if let j = liste.firstIndex(where: { $0.buchstabe == neu }) { try setzen(j, alt) }
        try setzen(i, neu)
        return ergebnis
    }

    /// Schaltet ein Gerät ein oder aus (aus = beim Dreh ausdrücklich weggelassen).
    public static func einSetzen(_ liste: [Geraet], geraet id: Kennung, ein: Bool) throws -> [Geraet] {
        guard let i = liste.firstIndex(where: { $0.id == id }) else { throw GeraeteFehler.unbekanntesGeraet(id) }
        guard ein || liste[i].rolle != .regie else { throw GeraeteFehler.regieBleibt }
        var ergebnis = liste
        ergebnis[i].ein = ein
        return ergebnis
    }

    /// Nimmt ein Gerät aus der Liste.
    public static func entfernen(_ liste: [Geraet], geraet id: Kennung) throws -> [Geraet] {
        guard let i = liste.firstIndex(where: { $0.id == id }) else { throw GeraeteFehler.unbekanntesGeraet(id) }
        guard liste[i].rolle != .regie else { throw GeraeteFehler.regieBleibt }
        var ergebnis = liste
        ergebnis.remove(at: i)
        return ergebnis
    }

    /// Setzt den Platz eines Geräts (Leerraum am Rand fällt weg).
    public static func platzSetzen(_ liste: [Geraet], geraet id: Kennung, platz: String) throws -> [Geraet] {
        guard let i = liste.firstIndex(where: { $0.id == id }) else { throw GeraeteFehler.unbekanntesGeraet(id) }
        var ergebnis = liste
        ergebnis[i].platz = try platzPruefen(platz)
        return ergebnis
    }

    static func platzPruefen(_ platz: String) throws -> String {
        let wort = platz.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wort.isEmpty else { throw GeraeteFehler.platzLeer }
        guard wort.count <= platzHoechstens else { throw GeraeteFehler.platzZuLang(wort) }
        return wort
    }
}
