import Foundation

// Auftrag OP: „Einfach losfilmen – ohne Plan von Anfang bis Ende“. Jede Aufnahme wird ein eigenes Stück (eine Szene) im Plan des
// Videos; der Plan wächst so beim Drehen und ist ein ganz normaler, gespeicherter Plan (Takes, Rohschnitt, Schneiden, Abgleich und
// Claude arbeiten ohne Sonderweg damit). Diese Datei rechnet nur: Sie gibt den neuen Plan und die Schritte (`Schritt`), die die App
// speichert. Jede Regel dazu steht nur hier.
//
// - Ein Video ohne Plan bekommt beim ersten Stück den Plan mit den Kennungen des früheren Ersatz-Plans (`OhnePlanDrehen.ersatz`):
//   Kapitel „Frei“, das erste Stück mit der Ersatz-Kennung. So landen alte Aufnahmen und neues Losfilmen im selben Plan.
// - Ein Stück heißt zuerst „Stück 3“; aus den ersten gehörten Wörtern wird später sein Name, aus allen sein Text (`benennen`).
// - Alte Drehs ohne Plan (alle Aufnahmen in der einen Ersatz-Szene) werden umgeformt: jede Aufnahme ein Stück (`umformen`).

/// Ein neues Stück: der Plan danach, das Stück und die Schritte, die ihn speichern.
public struct NeuesStueck: Hashable, Sendable {
    public var plan: Plan
    public var teil: Teil
    public var schritte: [Schritt]
}

/// Ein Stück wird gelöscht: der Plan danach, der Schritt und der Schritt, der es zurückholt (an dieselbe Stelle, mit derselben
/// Kennung; seine Takes gehören danach wieder dazu).
public struct StueckGeloescht: Hashable, Sendable {
    public var plan: Plan
    public var schritt: Schritt
    public var rueckgaengig: Schritt
}

/// Was das Umformen eines alten Drehs ohne Plan schreibt: zuerst die Ereignisse (je Dreh), dann den Plan.
public struct LosfilmUmformung: Hashable, Sendable {
    public var plan: Plan
    public var ereignisse: [Kennung: [Ereignis]]
    public var schritt: Schritt
}

/// Was ein Knopf beim Losfilmen tut: der Befehl an die Steuerung und ob vorher ein neues Stück angelegt wird.
public struct LosfilmBefehl: Hashable, Sendable {
    public var befehl: DrehBefehl
    /// true: vor dem Start ein neues Stück (Start). false: dasselbe Stück noch einmal (Nochmal) oder kein Start.
    public var neuesStueck: Bool

    public init(befehl: DrehBefehl, neuesStueck: Bool) {
        self.befehl = befehl
        self.neuesStueck = neuesStueck
    }
}

public enum Losfilmen {
    /// Der Knopf im Dreh-Tab und beim Anlegen.
    public static let knopf = "Losfilmen"
    /// Die Zeile unter dem Knopf.
    public static let zeile = "Kamera auf, jede Aufnahme wird ein Stück"
    /// Der Knopf auf der Video-Seite (auch bei einem Video mit Plan): ein Stück dazufilmen.
    public static let dazuKnopf = "Stück dazufilmen"
    /// Der Satz unter dem Titel-Vorschlag auf der Video-Seite.
    public static let vorschlagErklaerung = "Aus dem Gesprochenen. Ein Tipp macht ihn zum Titel."
    /// So viele Wörter werden höchstens der Name eines Stücks.
    public static let nameWoerter = 5

    // MARK: - Titel und Namen

    /// Der Titel eines losgefilmten Videos aus Tag und Uhrzeit, z. B. „Video 24.12. 14:05“. Er lässt sich später ändern.
    public static func titel(jetzt: Zeitpunkt, zeitzone: TimeZone = Takt.standardZeitzone) -> String {
        var kalender = Calendar(identifier: .gregorian)
        kalender.timeZone = zeitzone
        let datum = Date(timeIntervalSince1970: Double(jetzt.millisekunden) / 1000)
        let t = kalender.dateComponents([.day, .month, .hour, .minute], from: datum)
        return "Video " + String(t.day ?? 1) + "." + String(t.month ?? 1) + ". "
            + zweistellig(t.hour ?? 0) + ":" + zweistellig(t.minute ?? 0)
    }

    /// Ist der Titel noch der aus Tag und Uhrzeit („Video 24.12. 14:05“)? Nur dann schlägt `titelVorschlag` einen Namen vor.
    public static func istZeitTitel(_ titel: String) -> Bool {
        let vorsatz = "Video "
        guard titel.hasPrefix(vorsatz) else { return false }
        let teile = titel.dropFirst(vorsatz.count).split(separator: " ", omittingEmptySubsequences: false)
        guard teile.count == 2 else { return false }
        let datum = teile[0].split(separator: ".", omittingEmptySubsequences: false)
        let zeit = teile[1].split(separator: ":", omittingEmptySubsequences: false)
        guard datum.count == 3, datum[2].isEmpty, zeit.count == 2 else { return false }
        return [datum[0], datum[1], zeit[0], zeit[1]].allSatisfy { teil in
            !teil.isEmpty && teil.allSatisfy { $0.isASCII && $0.isNumber }
        }
    }

    /// Der Vorschlag für den Titel eines losgefilmten Videos aus dem Gesprochenen: der Name des ersten Stücks, das schon einen
    /// Namen hat (aus den gehörten Wörtern oder von Hand). nil, wenn der Titel schon geändert ist oder noch kein Stück benannt ist.
    public static func titelVorschlag(video: Video, plan: Plan?) -> String? {
        guard istZeitTitel(video.titel), let plan, plan.videoId == video.id else { return nil }
        let name = plan.alleTeile.first { !istVorlaeufig($0.titel) && !$0.titel.isEmpty }?.titel
        return name == video.titel ? nil : name
    }

    /// Filmt „Drehen“ in diesem Video los? Ohne Plan (oder ohne Kapitel) ja, und auch, solange der Plan nur das Kapitel „Frei“ hat,
    /// das Losfilmen anlegt (ein gewachsener Plan). Ist geplant (andere Kapitel, auch von Claude), gilt der Plan; dann filmt
    /// „Stück dazufilmen“ los.
    public static func filmtLos(plan: Plan?) -> Bool {
        guard let plan, !plan.abschnitte.isEmpty else { return true }
        return plan.abschnitte.count == 1 && plan.abschnitte[0].id == OhnePlanDrehen.kapitelId(video: plan.videoId)
    }

    /// Die Zeile mit dem Titel-Vorschlag: „Als Titel: „Hier ist der Schalter““.
    public static func vorschlagZeile(_ vorschlag: String) -> String {
        "Als Titel: „" + vorschlag + "“"
    }

    /// Zeigt die Video-Seite „Stück dazufilmen“? Nur, wenn „Drehen“ nach dem Plan dreht (`filmtLos` ist falsch).
    public static func dazuMoeglich(plan: Plan?) -> Bool {
        !filmtLos(plan: plan)
    }

    /// „Stück 3“.
    public static func stueckName(_ nummer: Int) -> String {
        "Stück " + String(nummer)
    }

    /// Ist der Titel noch der vorläufige Name („Stück 3“)? Nur dann setzt `benennen` die gehörten Wörter als Namen.
    public static func istVorlaeufig(_ titel: String) -> Bool {
        let vorsatz = "Stück "
        guard titel.hasPrefix(vorsatz) else { return false }
        let rest = titel.dropFirst(vorsatz.count)
        return !rest.isEmpty && rest.allSatisfy { $0.isASCII && $0.isNumber }
    }

    /// Der Name aus gehörten Wörtern: die ersten `nameWoerter`, ohne Satzzeichen am Ende, groß angefangen; nil ohne Wörter.
    public static func name(aus woerter: [String]) -> String? {
        let teile = woerter.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !teile.isEmpty else { return nil }
        var name = teile.prefix(nameWoerter).joined(separator: " ")
        while let letztes = name.last, letztes.isPunctuation { name.removeLast() }
        guard let erstes = name.first else { return nil }
        return erstes.uppercased() + name.dropFirst()
    }

    // MARK: - Knöpfe

    /// Was ein Knopf beim Losfilmen tut. Start (auch nach einem fertigen Dreh) legt ein neues Stück an; „Nochmal“ in der Pause oder
    /// nach dem Dreh filmt dasselbe Stück noch einmal (ein weiterer Take). Während der Aufnahme gilt, was die Dreh-Seite sonst tut
    /// (`DrehSeite.befehl`; „Nochmal“ ist dort ein weiterer Take desselben Stücks).
    public static func befehl(knopf: AufnahmeKnopf, phase: SteuerungsPhase?) -> LosfilmBefehl {
        if knopf == .nochmal, phase == .pause || phase == .bereit {
            return LosfilmBefehl(befehl: .starten, neuesStueck: false)
        }
        // Auftrag FP2: „Nochmal“ am gewählten Stück geht auch, bevor in dieser Sitzung gedreht wurde (ein neuer Dreh, dasselbe Stück).
        if knopf == .nochmal, phase == nil {
            return LosfilmBefehl(befehl: .neuerDreh, neuesStueck: false)
        }
        let normal = DrehSeite.befehl(knopf: knopf, phase: phase)
        let startet = normal == .starten || normal == .neuerDreh
        return LosfilmBefehl(befehl: normal, neuesStueck: startet && knopf != .nochmal)
    }

    // MARK: - Neues Stück

    /// Ein neues Stück (Art Sprechen, ohne Text, Stichworte-Ansicht) hinter `nach` (im selben Kapitel) oder, ohne `nach`, am Ende des
    /// letzten Kapitels. Ohne Plan (oder ohne Kapitel) entsteht der Plan mit den Kennungen des Ersatz-Plans.
    /// Das erste Stück eines Videos ohne Plan (oder ohne Kapitel) hat die Ersatz-Kennung, jedes weitere `id`.
    /// `stichworte`: was der Nutzer schon vor der Aufnahme notiert hat (Auftrag FP2); sie gehören dann zu diesem Stück.
    public static func neuesStueck(plan: Plan?, video: Video, nach: Kennung? = nil, id: Kennung = Kennung(),
                                   stichworte: [String] = []) -> NeuesStueck {
        let ersatz = OhnePlanDrehen.ersatz(video: video)
        // Die Ersatz-Kennung nur, solange es kein Kapitel gibt (sonst käme ein gelöschtes erstes Stück mit seinen Takes zurück).
        let teilId = OhnePlanDrehen.istOhnePlan(gespeichert: plan) ? ersatz.alleTeile[0].id : id
        var teil = Teil(id: teilId, titel: freierName(plan: plan), art: .sprechen, imDrehZeigen: .stichworte)
        teil.stichworte = stichwortZeilen(stichworte)
        guard let plan else {
            var neu = ersatz
            neu.abschnitte[0].teile = [teil]
            return NeuesStueck(plan: neu, teil: teil, schritte: [Schritt(.planAnlegen(neu))])
        }
        var neu = plan
        var schritte: [Schritt] = []
        if neu.abschnitte.isEmpty {
            let kapitel = Abschnitt(id: ersatz.abschnitte[0].id, titel: OhnePlanDrehen.kapitelName, farbe: 1, zielDauerMs: 0)
            let s = Schritt(.abschnittEinfuegen(video: video.id, abschnitt: kapitel, nach: nil))
            neu = s.anwenden(auf: .plan(neu)).dokument?.plan ?? neu
            schritte.append(s)
        }
        let ort: (abschnitt: Kennung, nach: Kennung?)
        if let nach, let a = neu.abschnitte.first(where: { $0.teile.contains { $0.id == nach } }) {
            ort = (a.id, nach)
        } else {
            let letztes = neu.abschnitte[neu.abschnitte.count - 1]
            ort = (letztes.id, letztes.teile.last?.id)
        }
        let s = Schritt(.teilEinfuegen(video: video.id, abschnitt: ort.abschnitt, teil: teil, nach: ort.nach))
        neu = s.anwenden(auf: .plan(neu)).dokument?.plan ?? neu
        schritte.append(s)
        return NeuesStueck(plan: neu, teil: teil, schritte: schritte)
    }

    /// „Stück N“ mit N = Zahl der Szenen + 1; ist der Name schon vergeben, die nächste freie Zahl.
    static func freierName(plan: Plan?) -> String {
        let titel = Set((plan?.alleTeile ?? []).map { $0.titel })
        var n = (plan?.alleTeile.count ?? 0) + 1
        while titel.contains(stueckName(n)) { n += 1 }
        return stueckName(n)
    }

    // MARK: - Bearbeiten

    /// Ein Stück umbenennen (leerer Name: nichts). nil, wenn es das Stück nicht gibt.
    public static func umbenennen(plan: Plan, teil: Kennung, titel: String) -> (plan: Plan, schritt: Schritt)? {
        let name = titel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, plan.alleTeile.contains(where: { $0.id == teil }) else { return nil }
        return anwenden(Schritt(.teilAendern(video: plan.videoId, teil: teil, feld: .titel(name))), auf: plan)
    }

    /// Auftrag FP2: Die Stichworte gehören zum Stück und werden mit dem Plan gespeichert. nil, wenn es das Stück nicht gibt oder
    /// sich nichts ändert.
    public static func stichworte(plan: Plan, teil: Kennung, zeilen: [String]) -> (plan: Plan, schritt: Schritt)? {
        let neu = stichwortZeilen(zeilen)
        guard let alt = plan.alleTeile.first(where: { $0.id == teil }), alt.stichworte != neu else { return nil }
        return anwenden(Schritt(.teilAendern(video: plan.videoId, teil: teil, feld: .stichworte(neu))), auf: plan)
    }

    /// Die Zeilen aus dem Feld „Stichworte“: ohne Leerraum am Rand, leere Zeilen fallen weg.
    public static func stichwortZeilen(_ zeilen: [String]) -> [String] {
        zeilen.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// Ein Stück an die Stelle `stelle` (ab 0, über alle Kapitel gezählt, wie `plan.alleTeile`) verschieben. Es landet dort, wo
    /// danach in `alleTeile` die Stelle `stelle` ist (im Kapitel des Nachbarn davor; an Stelle 0 am Anfang des ersten Kapitels).
    /// nil, wenn es das Stück nicht gibt oder es schon dort steht.
    public static func verschieben(plan: Plan, teil: Kennung, zuStelle stelle: Int) -> (plan: Plan, schritt: Schritt)? {
        let alle = plan.alleTeile
        guard let jetzt = alle.firstIndex(where: { $0.id == teil }), !plan.abschnitte.isEmpty else { return nil }
        let ohne = alle.filter { $0.id != teil }
        let ziel = max(0, min(stelle, ohne.count))
        guard ziel != jetzt else { return nil }
        let abschnitt: Kennung
        let nach: Kennung?
        if ziel == 0 {
            abschnitt = plan.abschnitte[0].id
            nach = nil
        } else {
            let davor = ohne[ziel - 1].id
            abschnitt = plan.abschnitte.first { $0.teile.contains { $0.id == davor } }!.id
            nach = davor
        }
        return anwenden(Schritt(.teilVerschieben(video: plan.videoId, teil: teil, abschnitt: abschnitt, nach: nach)), auf: plan)
    }

    /// Ein Stück löschen. Seine Takes bleiben in den Ereignissen; sie zählen erst wieder, wenn das Stück zurückkommt (`rueckgaengig`).
    public static func loeschen(plan: Plan, teil: Kennung) -> StueckGeloescht? {
        guard let a = plan.abschnitte.first(where: { $0.teile.contains { $0.id == teil } }),
              let i = a.teile.firstIndex(where: { $0.id == teil }),
              let ergebnis = anwenden(Schritt(.teilLoeschen(video: plan.videoId, teil: teil)), auf: plan)
        else { return nil }
        let zurueck = Schritt(.teilEinfuegen(video: plan.videoId, abschnitt: a.id, teil: a.teile[i],
                                             nach: i > 0 ? a.teile[i - 1].id : nil))
        return StueckGeloescht(plan: ergebnis.plan, schritt: ergebnis.schritt, rueckgaengig: zurueck)
    }

    /// „Rückgängig“ nach dem Löschen: das Stück wieder an seiner Stelle, mit derselben Kennung (seine Takes zählen wieder).
    /// nil, wenn es schon wieder da ist.
    public static func zurueckholen(plan: Plan, geloescht: StueckGeloescht) -> (plan: Plan, schritt: Schritt)? {
        guard case .teilEinfuegen(_, _, let teil, _) = geloescht.rueckgaengig.aenderung,
              !plan.alleTeile.contains(where: { $0.id == teil.id }) else { return nil }
        return anwenden(geloescht.rueckgaengig, auf: plan)
    }

    static func anwenden(_ s: Schritt, auf plan: Plan) -> (plan: Plan, schritt: Schritt)? {
        guard let neu = s.anwenden(auf: .plan(plan)).dokument?.plan else { return nil }
        return (neu, s)
    }

    // MARK: - Benennen aus dem Gehörten

    /// Für jedes leere Stück (`istLeeresStueck`), zu dem schon Wörter gehört wurden (`take_woerter` seines
    /// ersten Takes mit Wörtern): Die Wörter werden sein Text; heißt es noch „Stück 3“, werden die ersten Wörter sein Name.
    /// Ein Stück, das schon Text hat, bleibt, wie es ist (auch nach Änderungen von Hand). Leer, wenn nichts zu tun ist.
    public static func benennen(plan: Plan, drehs: [DrehMitEreignissen]) -> [Schritt] {
        let woerter = gehoerteWoerter(plan: plan, drehs: drehs)
        var schritte: [Schritt] = []
        for teil in plan.alleTeile where istLeeresStueck(teil) {
            guard let liste = woerter[teil.id], !liste.isEmpty else { continue }
            let satz = liste.joined(separator: " ")
            schritte.append(Schritt(.teilAendern(video: plan.videoId, teil: teil.id, feld: .text([satz]))))
            if istVorlaeufig(teil.titel), let name = name(aus: liste) {
                schritte.append(Schritt(.teilAendern(video: plan.videoId, teil: teil.id, feld: .titel(name))))
            }
        }
        return schritte
    }

    /// Ein Stück, wie Losfilmen es anlegt und das noch keinen Text hat: Art Sprechen, Stichworte-Ansicht, ohne Text. Stichworte, die
    /// der Nutzer beim Drehen notiert (FP2), zählen nicht: Das Gehörte wird trotzdem sein Text.
    /// (Eine geplante Szene mit Text-Ansicht bleibt unberührt, auch wenn sie leer ist.)
    static func istLeeresStueck(_ teil: Teil) -> Bool {
        teil.art == .sprechen && teil.imDrehZeigen == .stichworte && teil.text.isEmpty
    }

    /// Je Bereich die Wörter seines ersten Takes mit Wörtern (Drehs nach Nummer, darin nach Aufnahme und Beginn).
    static func gehoerteWoerter(plan: Plan, drehs: [DrehMitEreignissen]) -> [Kennung: [String]] {
        var je: [Kennung: [String]] = [:]
        for d in drehs.sorted(by: { $0.dreh.nummer < $1.dreh.nummer }) where d.dreh.videoId == plan.videoId {
            guard d.dreh.art == .dynamisch else { continue }
            let gehoert = TakeWoerterAbleitung.zuletzt(d.ereignisse)
            for s in Belegung.aus(d).takes {
                guard let t = s.take, je[t.bereichId] == nil, let w = gehoert[t.takeId], !w.woerter.isEmpty else { continue }
                je[t.bereichId] = w.woerter.map { $0.wort }
            }
        }
        return je
    }

    // MARK: - Alte Drehs ohne Plan

    /// Formt die Drehs eines Videos ohne Plan (oder ohne Kapitel) um: Jede Aufnahme eines dynamischen Drehs wird ein Stück, nichts
    /// geht verloren. Die erste Aufnahme behält die Ersatz-Szene (als „Stück 1“), jede weitere bekommt ein Stück mit fester Kennung
    /// (aus Dreh und Aufnahme); ihre Takes ziehen mit einem neuen `takes_erkannt` dorthin um (`Belegung`: gleiche Take-Kennung,
    /// anderer Bereich; Kennung, Wörter und Bewertungen bleiben). Takes in einem Bereich, den kein Plan kennt (Absturz zwischen
    /// Aufnahme und Speichern des Plans), bekommen ein Stück mit genau dieser Kennung. Ein Bester Take von Hand zieht mit.
    /// Alles ist fest aus den Kennungen abgeleitet: Ein zweiter Lauf nach einem Abbruch schreibt dasselbe.
    /// nil, wenn das Video einen Plan mit Kapiteln hat oder es keinen Take gibt.
    public static func umformen(video: Video, plan: Plan?, drehs: [DrehMitEreignissen], jetzt: Zeitpunkt) -> LosfilmUmformung? {
        guard OhnePlanDrehen.istOhnePlan(gespeichert: plan) else { return nil }
        let ersatz = OhnePlanDrehen.ersatz(video: video)
        let ersatzTeil = ersatz.alleTeile[0].id
        var stuecke: [Kennung] = []
        var ereignisse: [Kennung: [Ereignis]] = [:]
        var ersteVergeben = false
        let eigene = drehs.filter { $0.dreh.videoId == video.id }.sorted { $0.dreh.nummer < $1.dreh.nummer }
        for d in eigene {
            let b = Belegung.aus(d)
            let alleTakes = (b.takes + b.verworfen).compactMap { s in s.take.map { (clip: s.clip, take: $0) } }
            if d.dreh.art != .dynamisch {
                if !alleTakes.isEmpty || !TakeAbleitung.takes(d).isEmpty, !stuecke.contains(ersatzTeil) { stuecke.append(ersatzTeil) }
                continue
            }
            guard let regie = TakeAbleitung.regieGeraet(d) else { continue }
            let zeitMs = max(d.ereignisse.map { $0.zeitMs }.max() ?? 0, jetzt.millisekunden - d.dreh.start.millisekunden)
            let besteVonHand = besteVonHand(d)
            var neue: [Ereignis] = []
            for aufnahme in b.aufnahmen {
                let hier = alleTakes.filter { $0.clip == aufnahme.nummer }.sorted { $0.take.vonMs < $1.take.vonMs }
                guard !hier.isEmpty else { continue }
                // Bereiche, die kein Plan kennt, werden ein Stück mit ihrer Kennung (in der Reihenfolge der Takes).
                for (_, t) in hier where t.bereichId != ersatzTeil && !stuecke.contains(t.bereichId) { stuecke.append(t.bereichId) }
                let imErsatz = hier.filter { $0.take.bereichId == ersatzTeil }
                guard !imErsatz.isEmpty else { continue }
                if !ersteVergeben {
                    ersteVergeben = true
                    if !stuecke.contains(ersatzTeil) { stuecke.append(ersatzTeil) }
                    continue
                }
                let stueck = kennung(d.dreh.id, salz: 0x6B, zahl: aufnahme.nummer)
                if !stuecke.contains(stueck) { stuecke.append(stueck) }
                let umgezogen = imErsatz.map { e -> ErkannterTake in
                    var t = e.take
                    t.bereichId = stueck
                    return t
                }
                neue.append(Ereignis.takesErkannt(
                    id: kennung(umgezogen[0].takeId, salz: 0x3C, zahl: 0), drehId: d.dreh.id, regieId: regie, zeitMs: zeitMs,
                    inhalt: TakesErkannt(clip: aufnahme.nummer, takes: umgezogen, pruefen: [])))
                for t in umgezogen where besteVonHand.contains(t.takeId) {
                    neue.append(Ereignis.besterTake(id: kennung(t.takeId, salz: 0x4D, zahl: 0), drehId: d.dreh.id, regieId: regie,
                                                    zeitMs: zeitMs, takeId: t.takeId, bereichId: stueck))
                }
            }
            if !neue.isEmpty { ereignisse[d.dreh.id] = neue }
        }
        guard !stuecke.isEmpty else { return nil }
        var neu = ersatz
        neu.abschnitte[0].teile = stuecke.enumerated().map { i, id in
            Teil(id: id, titel: stueckName(i + 1), art: .sprechen, imDrehZeigen: .stichworte)
        }
        let schritt: Schritt
        if let plan {
            // Ein Plan ohne Kapitel: Kennung und Version bleiben, nur das Kapitel kommt dazu.
            var mitKapitel = plan
            mitKapitel.abschnitte = neu.abschnitte
            neu = mitKapitel
            schritt = Schritt(.abschnittEinfuegen(video: video.id, abschnitt: neu.abschnitte[0], nach: nil))
        } else {
            schritt = Schritt(.planAnlegen(neu))
        }
        return LosfilmUmformung(plan: neu, ereignisse: ereignisse, schritt: schritt)
    }

    /// Takes, die von Hand Bester Take wurden (`bester_take` mit Kennung).
    static func besteVonHand(_ d: DrehMitEreignissen) -> Set<Kennung> {
        var ids: Set<Kennung> = []
        for e in TakeAbleitung.gueltig(d.ereignisse) {
            if case .besterTake(let takeId, _)? = e.dynamisch { ids.insert(takeId) }
        }
        return ids
    }

    /// Eine feste Kennung aus einer anderen, einem Salz und einer Zahl (die Zahl geht in die letzten vier Bytes; so bleibt sie auch
    /// über 255 eindeutig).
    static func kennung(_ basis: Kennung, salz: UInt8, zahl: Int) -> Kennung {
        let grund = OhnePlanDrehen.abgeleitet(basis, salz: salz)
        var b = grund.uuid.uuid
        let z = UInt32(truncatingIfNeeded: zahl)
        b.12 ^= UInt8(truncatingIfNeeded: z >> 24)
        b.13 ^= UInt8(truncatingIfNeeded: z >> 16)
        b.14 ^= UInt8(truncatingIfNeeded: z >> 8)
        b.15 ^= UInt8(truncatingIfNeeded: z)
        return Kennung(UUID(uuid: b))
    }

    private static func zweistellig(_ n: Int) -> String {
        n < 10 ? "0" + String(n) : String(n)
    }
}
