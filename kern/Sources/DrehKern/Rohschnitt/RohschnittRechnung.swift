import Foundation

/// Die Regeln des Rohschnitts (Auftrag S23). Eine Stelle für alle Regeln dazu.
///
/// 0. Zeiten: Take-Zeiten sind Dreh-Zeit und werden nie verschoben. Wo ein Stück im Clip liegt, rechnet allein
///    `DrehZeit` (dieselbe Funktion wie in der Übergabe).
/// 1. Reihenfolge wie im Plan, je Teil der beste Take aus `TakeAbleitung.teile`; vorn und hinten 300 ms Zugabe,
///    höchstens bis zum Rand des Clips der Regie (`DrehZeit.regieStueck`) und dann des Bild- und des Ton-Clips.
/// 2. Kamera: entscheidet `Kamerawahl.waehlen` (dieselbe Funktion wie in der Übergabe): Wunsch B/C/D, wenn sie den
///    ganzen Take hat (`plan`; die Zugabe ist nicht Pflicht, sie wird auf den Clip gekürzt); ohne Wunsch oder bei Wunsch A die Haupt-Kamera (`vorgabe`; bei A dazu Marker „KAMERA A“).
///    Hat die gesuchte Kamera es nicht: die Haupt-Kamera, sonst die erste aus D, B, C (`ersatz`, „?“). Hat keine
///    ein Bild: die Haupt-Kamera ohne Bild und „?“.
/// 3. Zoom: Folgen Stücke derselben Kamera aufeinander, bekommt jedes zweite 1080 Promille.
/// 4. Ton vom Ton-Gerät; fehlt dessen Clip, der Ton der gewählten Kamera und „?“.
/// 5. Overlay, B-Roll und Sound aus `dazu` an den Anfang des Teils; Tafeln nicht.
/// 6. Korrekturen von Hand (S24): Kamera, Take, Schnitt, Übergang und Overlay-Text (je Zugabe) – die neueste gilt;
///    B-Roll, Sound, Effekt, Kritzelei sammeln sich. Fehlt Teil, Take, Zugabe oder Material, wird die Korrektur
///    übersprungen („verwaist“) und bleibt im Dokument. Kamera ohne Bild: übersprungen („kein Bild“).
/// 7. Auslassungen (DA20, Regeln in `Auslassungen`): Stille, weitere gerechnete Spannen und Auslassungen mit Zustand
///    „gilt“ fallen aus dem Stück heraus, nachdem Take, Kamera und Schnitt feststehen. Das Stück bleibt eins (je Teil
///    eins); seine Länge im Film ist die Länge im Dreh ohne die Auslassungen.
/// Gleiche Eingabe ergibt immer dasselbe Ergebnis; Zeiten in ganzen ms.
extension Rohschnitt {
    /// Zugabe vorn und hinten an jedem Take: dieselbe Regel wie in der Übergabe (eine Stelle).
    public static var zugabeMs: Int { Uebergabe.zugabeMs }
    /// Zoom jedes zweiten Stücks derselben Kamera hintereinander.
    public static let zoomPromille = 1080
    public static let ohneZoomPromille = 1000
    /// Ungenauer als das (oder nicht gemessen): Bild und Ton können versetzt sein. Dieselbe Regel wie in Bereit.
    public static var uhrGrenzeMs: Int { Bereit.uhrTonMarkeAbMs }
    /// Weniger Text erkannt als das (in Prozent, wie `Take.abdeckung`): „?“. Dieselbe Regel wie im Text-Abgleich.
    public static var abdeckungGrenzeProzent: Int { Zuordnen.sicherAb }
    /// So kurz wird ein Stück durch eine Schnitt-Korrektur höchstens.
    public static let mindestStueckMs = 500
    /// Satz, wenn es seit der Take-Wahl von Hand einen neueren guten Take gibt.
    public static let neuerTakeSatz = "Seit deiner Wahl gibt es einen neueren Take."

    /// Den Rohschnitt aus der Eingabe rechnen.
    public static func rechnen(_ eingabe: RohschnittEingabe) -> Rohschnitt {
        RohschnittRechner(eingabe).rechnen()
    }
}

/// Die Rechnung des Rohschnitts (intern; Zugang über `Rohschnitt.rechnen`).
struct RohschnittRechner {
    let e: RohschnittEingabe
    /// Ergebnis der Take-Ableitung je Teil.
    let ergebnisse: [Kennung: TeilErgebnis]
    let drehs: [Kennung: DrehMitEreignissen]
    /// Dreh-Zeit und Stelle im Clip je Dreh (eine Stelle mit der Übergabe).
    let zeiten: [Kennung: DrehZeit]
    /// Geräte je Buchstabe, nach Kennung geordnet.
    let geraete: [KameraBuchstabe: [Geraet]]
    /// Korrekturen je Teil (S24).
    let korrekturen: [Kennung: TeilKorrekturen]
    /// Korrekturen zu Teilen, die es im Plan nicht gibt.
    let ohneTeil: [Korrektur]
    /// Stelle jeder Korrektur in der Reihenfolge, in der sie angelegt wurden.
    let reihe: [Kennung: Int]
    /// Kennungen des Materials, das es gibt (nicht im Papierkorb); `nil` = nicht geprüft.
    let materialIds: Set<Kennung>?
    /// Die wirksamen Auslassungen der Korrekturen (je Kette die neueste, DA20).
    let auslassungKorrekturen: [Korrektur]

    /// Die Korrekturen eines Teils, nach Art aufgeteilt.
    struct TeilKorrekturen {
        /// Je Art gilt die neueste.
        var kamera: Korrektur?
        var take: Korrektur?
        var schnitt: Korrektur?
        var uebergang: Korrektur?
        /// Overlay-Text: die neueste je Zugabe.
        var overlay: [Kennung: Korrektur] = [:]
        /// B-Roll, Sound, Effekt, Kritzelei: alle, in der Reihenfolge, in der sie angelegt wurden.
        var sammeln: [Korrektur] = []
        /// Auftrag SN: was die Stücke des Teils ändert, in der Reihenfolge, in der es angelegt wurde (`TeilStuecke`).
        var stuecke: [Korrektur] = []

        /// Alle, die gelten (ohne die von neueren überholten).
        var wirksam: [Korrektur] {
            var alle: [Korrektur] = [kamera, take, schnitt, uebergang].compactMap { $0 }
            alle += overlay.values
            alle += sammeln
            return alle
        }
    }

    init(_ eingabe: RohschnittEingabe) {
        e = eingabe
        var ergebnisse: [Kennung: TeilErgebnis] = [:]
        for r in TakeAbleitung.teile(eingabe.drehs, teilIds: eingabe.plan.alleTeile.map(\.id)) where ergebnisse[r.teilId] == nil {
            ergebnisse[r.teilId] = r
        }
        self.ergebnisse = ergebnisse
        var drehs: [Kennung: DrehMitEreignissen] = [:]
        for d in eingabe.drehs where drehs[d.dreh.id] == nil {
            drehs[d.dreh.id] = d
        }
        self.drehs = drehs
        // Hat ein Dreh keine Ereignisse, aus denen die Regie folgt, gilt das Gerät mit Rolle Regie.
        let regieGeraet = eingabe.geraete.filter { $0.rolle == .regie }.sorted { $0.id < $1.id }.first?.id
        var zeiten: [Kennung: DrehZeit] = [:]
        for d in eingabe.drehs where zeiten[d.dreh.id] == nil {
            let ausEreignissen = TakeAbleitung.regieGeraet(d)
            zeiten[d.dreh.id] = DrehZeit(dreh: d, clips: eingabe.clips, uhren: eingabe.uhren[d.dreh.id],
                                         regieId: ausEreignissen == nil ? regieGeraet : nil)
        }
        self.zeiten = zeiten
        var geraete: [KameraBuchstabe: [Geraet]] = [:]
        for b in KameraBuchstabe.allCases {
            geraete[b] = eingabe.geraete.filter { $0.buchstabe == b }.sorted { $0.id < $1.id }
        }
        self.geraete = geraete

        let geordnet = eingabe.korrekturen.sorted(by: Korrektur.frueher)
        let teilIds = Set(eingabe.plan.alleTeile.map(\.id))
        var reihe: [Kennung: Int] = [:]
        var jeTeil: [Kennung: TeilKorrekturen] = [:]
        var ohneTeil: [Korrektur] = []
        for (i, k) in geordnet.enumerated() where reihe[k.id] == nil {
            reihe[k.id] = i
            // Eine Auslassung gehört zu keinem Teil; sie wirkt über `auslassungKorrekturen` (DA20).
            // Ohne Teil bei jeder anderen Art ist ungültig (das Daten-Format nimmt es nicht an) und wird übergangen.
            guard k.art != .auslassen, let teil = k.teilId else { continue }
            guard teilIds.contains(teil) else {
                ohneTeil.append(k)
                continue
            }
            var t = jeTeil[teil] ?? TeilKorrekturen()
            switch k.art {
            case .kamera: t.kamera = k
            case .take: t.take = k
            case .schnitt: t.schnitt = k
            case .uebergang:
                if k.stueckId == nil { t.uebergang = k }
                t.stuecke.append(k)
            case .trennen, .entfernen, .rand, .ton: t.stuecke.append(k)
            case .overlayText: t.overlay[k.dazuId ?? k.id] = k
            case .bRoll, .sound, .effekt, .kritzelei: t.sammeln.append(k)
            case .auslassen: break
            }
            jeTeil[teil] = t
        }
        self.korrekturen = jeTeil
        self.ohneTeil = ohneTeil
        self.reihe = reihe
        self.materialIds = eingabe.material.map { Set($0.filter { !$0.imPapierkorb }.map(\.id)) }
        self.auslassungKorrekturen = Korrektur.wirksameAuslassungen(geordnet)
    }

    /// Ein Gerät, das einen Bereich ganz aufgenommen hat, mit dem Stück im Clip.
    struct Treffer {
        var geraet: Geraet
        var stueck: ClipStueck
    }

    func rechnen() -> Rohschnitt {
        var film = 0
        var stuecke: [RohschnittStueck] = []
        var unsicher: [UnsichereStelle] = []
        var marker: [RohschnittMarker] = []
        var abschnitte: [RohschnittAbschnitt] = []
        var lauf: (buchstabe: KameraBuchstabe, zahl: Int)?
        var uebersprungen: [RohschnittUebersprungen] = []
        func ueberspringen(_ k: Korrektur, _ grund: UebersprungenGrund) {
            guard let teil = k.teilId else { return }
            uebersprungen.append(RohschnittUebersprungen(korrekturId: k.id, teilId: teil, grund: grund))
        }
        for k in ohneTeil {
            ueberspringen(k, .verwaist)
        }
        // Kamera-Wünsche je Take aus `take_kamera` (SC1, Konzept DA 2.9).
        let kameraWuensche = KameraSpur.wuensche(e.drehs)

        for abschnitt in e.plan.abschnitte {
            let abschnittVon = film
            for teil in abschnitt.teile {
                let kor = korrekturen[teil.id] ?? TeilKorrekturen()
                var wahl = takeWaehlen(teil)
                if let k = kor.take {
                    if let vonHand = takeVonHand(teil, k) { wahl = vonHand } else { ueberspringen(k, .verwaist) }
                }
                guard let take = wahl.take else {
                    if !wahl.gruende.isEmpty {
                        unsicher.append(UnsichereStelle(teilId: teil.id, filmMs: film, gruende: wahl.gruende))
                    }
                    // Ohne Stück hat keine Korrektur dieses Teils ein Ziel.
                    for k in kor.wirksam where k.art != .take {
                        ueberspringen(k, .verwaist)
                    }
                    continue
                }
                var gruende = wahl.gruende
                let zeit = drehZeit(take.drehId)

                if let prozent = take.abdeckung, prozent < Rohschnitt.abdeckungGrenzeProzent {
                    gruende.append(RohschnittGrund(art: .abdeckung, satz: "Nur \(max(prozent, 0)) % des Textes erkannt."))
                }

                // Kamera und Ton: eine Regel (`Kamerawahl`); „hat“ = die Kamera hat den ganzen Take (nicht die Zugabe).
                let wunsch = PlanErbe.kamera(in: e.plan, stelle: ErbeStelle(kapitel: abschnitt, szene: teil)).wert
                var vonHand: KameraBuchstabe?
                if let k = kor.kamera {
                    if let b = k.kamera, deckt(b, take, zeit) != nil {
                        vonHand = b
                    } else {
                        ueberspringen(k, k.kamera == nil ? .verwaist : .keinBild)
                    }
                }
                let wuensche = take.takeId.flatMap { kameraWuensche[$0] } ?? []
                if kor.kamera == nil, let geraetId = KameraSpur.ganzerTake(wuensche),
                   let b = e.geraete.first(where: { $0.id == geraetId })?.buchstabe,
                   deckt(b, take, zeit) != nil {
                    vonHand = b
                }
                let teilTreffer = Kamerawahl.dateiDesTakes(take, in: e.geraete, zeit: zeit).map { Treffer(geraet: $0.geraet, stueck: $0.stueck) }
                let kamerawahl = Kamerawahl.waehlen(
                    wunsch: wunsch, haupt: e.hauptKamera, tonGeraet: e.tonGeraet, vonHand: vonHand,
                    teil: teilTreffer?.geraet.buchstabe, hat: { deckt($0, take, zeit) != nil })
                let buchstabe = kamerawahl.kamera
                let grund = kamerawahl.grund
                var bildTreffer = kamerawahl.keinBild ? nil : deckt(buchstabe, take, zeit)
                var tonTreffer = deckt(e.tonGeraet, take, zeit)
                if kamerawahl.nurTeil {
                    // Auftrag AF: Die Datei hat nicht den ganzen Take: zeigen, was sie hat (das Stück wird unten darauf gekürzt).
                    bildTreffer = teilTreffer
                    if tonTreffer == nil, kamerawahl.ton == e.tonGeraet { tonTreffer = teilTreffer }
                }

                // Das Stück: Take mit Zugabe, gekürzt auf den Clip der Regie, dann auf den Bild-Clip und den Ton-Clip
                // (S23). Take-Zeiten sind Dreh-Zeit, nichts wird abgezogen.
                var (von, bis) = stueckZeiten(take, zeit)
                for t in [bildTreffer, tonTreffer].compactMap({ $0 }) {
                    if let clip = zeit.clip(id: t.stueck.clipId),
                       let gekuerzt = zeit.stelle(clip: clip, vonMs: von, bisMs: bis).stueck, gekuerzt.dauerImClipMs > 0 {
                        von = gekuerzt.vonDrehMs
                        bis = gekuerzt.bisDrehMs
                    }
                }
                // Die Hülle für Korrekturen von Hand: das Stück (Take mit Zugabe, auf die Clips gekürzt).
                let huelleVon = von
                let huelleBis = bis
                if kamerawahl.nurTeil {
                    gruende.append(RohschnittGrund(
                        art: .kamera, satz: "Die Aufnahme hat nur \(max(bis - von, 0)) von \(take.bisMs - take.vonMs) ms des Takes."))
                }
                if grund == .ersatz, !kamerawahl.nurTeil {
                    if kamerawahl.keinBild {
                        gruende.append(RohschnittGrund(art: .keinBild, satz: "Keine Kamera hat den ganzen Take aufgenommen."))
                    } else {
                        gruende.append(RohschnittGrund(
                            art: .kamera,
                            satz: "Kamera \(kamerawahl.gesucht.rawValue) war nicht da – \(buchstabe.rawValue) genommen."))
                    }
                }

                // Schnitt von Hand: Ränder verschieben, aber im Stück bleiben (Take mit Zugabe, auf die Clips gekürzt), sonst übersprungen
                if let k = kor.schnitt {
                    if let a = k.anfangMs, let z = k.endeMs {
                        let neuVon = von + a
                        let neuBis = max(bis + z, neuVon + Rohschnitt.mindestStueckMs)
                        if neuVon >= huelleVon && neuBis <= huelleBis {
                            von = neuVon
                            bis = neuBis
                        } else {
                            ueberspringen(k, .keinBild)
                        }
                    } else {
                        ueberspringen(k, .verwaist)
                    }
                }

                // Auftrag SN: die Stücke des Teils (ohne Trennung eins). Gründe, Zugaben und Effekte stehen am ersten im Film.
                let teilStuecke = TeilStuecke(vonMs: von, bisMs: bis, huelle: DrehSpanne(vonMs: huelleVon, bisMs: huelleBis),
                                              drehId: take.drehId, nummer: take.nummer, korrekturen: kor.stuecke).imFilm
                let teilZugaben = teilStuecke.isEmpty ? nil : zugabenRechnen(teil, kor, ueberspringen: ueberspringen)
                if let k = kor.uebergang, k.name == nil { ueberspringen(k, .verwaist) }
                for (stelleImTeil, einStueck) in teilStuecke.enumerated() {
                    let erstes = stelleImTeil == 0
                    (von, bis) = (einStueck.vonMs, einStueck.bisMs)

                    // Bild je Kamera, die das ganze Stück hat
                    var bild: [StelleImClip] = []
                    var bildStelle: StelleImClip?
                    for b in KameraBuchstabe.allCases {
                        for g in geraete[b] ?? [] {
                            let gewaehlt = g.id == bildTreffer?.geraet.id
                            let stelle = Self.stelle(gewaehlt ? bildTreffer : nil, geraet: g, zeit: zeit, vonMs: von, bisMs: bis)
                            var stueck: ClipStueck?
                            if case .ganz(let s) = stelle { stueck = s } else if gewaehlt { stueck = stelle.stueck }
                            guard let s = stueck else { continue }
                            let eintrag = Self.stelleImClip(s, g)
                            bild.append(eintrag)
                            if gewaehlt { bildStelle = eintrag }
                            break
                        }
                    }

                    // Ton
                    var ton: StelleImClip?
                    if let t = tonTreffer {
                        let stelle = Self.stelle(t, geraet: t.geraet, zeit: zeit, vonMs: von, bisMs: bis)
                        ton = Self.stelleImClip(stelle.stueck ?? t.stueck, t.geraet)
                    } else if kamerawahl.tonErsatz, let b = bildStelle {
                        ton = b
                        if erstes {
                            gruende.append(RohschnittGrund(
                                art: .tonFehlt, satz: "Ton von \(e.tonGeraet.rawValue) fehlt – Ton von \(b.kamera.rawValue) genommen."))
                        }
                    }

                    // Uhr: nur, wenn Bild und Ton von verschiedenen Geräten kommen
                    if erstes, let b = bildStelle, let t = ton, b.geraetId != t.geraetId {
                        for s in [b, t] {
                            if let satz = Self.uhrSatz(s) { gruende.append(RohschnittGrund(art: .uhr, satz: satz)) }
                        }
                    }

                    // Kamera-Spur (SC1): Wechsel im Stück aus `take_kamera` mit Zeitraum; je Strecke nur eine Kamera, die sie ganz hat.
                    let kameraSpur = KameraSpur.rechnen(
                        vonMs: von, bisMs: bis,
                        basis: RohschnittKameraStrecke(vonMs: von, bisMs: bis, buchstabe: buchstabe, geraetId: bildTreffer?.geraet.id,
                                                       bild: bildStelle),
                        wuensche: wuensche,
                        strecke: { geraetId, v, b in
                            guard let g = e.geraete.first(where: { $0.id == geraetId }),
                                  case .ganz(let s) = zeit.stelle(geraetId: geraetId, vonMs: v, bisMs: b) else { return nil }
                            return RohschnittKameraStrecke(vonMs: v, bisMs: b, buchstabe: g.buchstabe, geraetId: geraetId,
                                                           bild: Self.stelleImClip(s, g))
                        })

                    // Zoom
                    let zahl = lauf?.buchstabe == buchstabe ? (lauf?.zahl ?? 0) + 1 : 1
                    lauf = (buchstabe, zahl)

                    // Auslassungen (DA20): erst jetzt, Take, Kamera und Schnitt stehen fest.
                    let auslassungen = auslassungenRechnen(take, zeit, vonMs: von, bisMs: bis)
                    let ausgelassen = auslassungen.reduce(0) { $0 + $1.dauerMs }
                    let filmVon = film
                    let dauer = bis - von - ausgelassen
                    film += dauer

                    // Zugaben aus dem Plan (Overlay-Text von Hand) und aus Korrekturen
                    let zugaben = erstes ? teilZugaben : nil

                    let geraet = bildTreffer?.geraet ?? geraete[buchstabe]?.first
                    let stueck = RohschnittStueck(
                        teilId: teil.id, abschnittId: abschnitt.id,
                        take: RohschnittTake(drehId: take.drehId, nummer: take.nummer, vonMs: take.vonMs, bisMs: take.bisMs),
                        filmVonMs: filmVon, filmBisMs: film, drehVonMs: von, drehBisMs: bis,
                        kamera: RohschnittKamera(
                            buchstabe: buchstabe,
                            platz: geraet.map(GeraeteListe.platz) ?? GeraeteListe.vorgabePlatz(buchstabe),
                            grund: grund, geraetId: bildTreffer?.geraet.id),
                        zoomPromille: zahl % 2 == 0 ? Rohschnitt.zoomPromille : Rohschnitt.ohneZoomPromille,
                        bild: bild, ton: ton,
                        dazu: zugaben?.dazu ?? [], zusatz: zugaben?.zusatz ?? [], auslassungen: auslassungen, kameraSpur: kameraSpur,
                        eigenes: einStueck.eigenes)
                    stuecke.append(stueck)
                    if erstes, !gruende.isEmpty {
                        unsicher.append(UnsichereStelle(teilId: teil.id, filmMs: filmVon, gruende: gruende))
                    }

                    // Marker (an derselben Stelle: Übergang, KAMERA A, Merken, Effekt)
                    var hier: [RohschnittMarker] = []
                    if let name = einStueck.eigenes.uebergang {
                        hier.append(RohschnittMarker(art: .uebergang, text: name, filmMs: filmVon, teilId: teil.id))
                    }
                    if erstes, wunsch == .a && grund != .korrektur {
                        hier.append(RohschnittMarker(art: .kameraA, text: "KAMERA A", filmMs: filmVon, teilId: teil.id))
                    }
                    for merk in merkStellen(take) where !einStueck.eigenes.getrennt || (merk >= von && merk < bis) {
                        hier.append(RohschnittMarker(art: .merken, text: "Merken", filmMs: stueck.filmMs(drehMs: merk), teilId: teil.id))
                    }
                    for k in kor.sammeln where erstes && k.art == .effekt {
                        if let name = k.name, let stelle = k.stelleMs {
                            hier.append(RohschnittMarker(art: .effekt, text: name, filmMs: filmVon + min(max(stelle, 0), dauer),
                                                         teilId: teil.id))
                        } else {
                            ueberspringen(k, .verwaist)
                        }
                    }
                    marker += hier.enumerated()
                        .sorted { ($0.element.filmMs, $0.offset) < ($1.element.filmMs, $1.offset) }
                        .map(\.element)
                }
            }
            abschnitte.append(RohschnittAbschnitt(abschnittId: abschnitt.id, filmVonMs: abschnittVon, filmBisMs: film))
        }
        uebersprungen.sort { (reihe[$0.korrekturId] ?? 0) < (reihe[$1.korrekturId] ?? 0) }
        return Rohschnitt(dauerMs: film, abschnitte: abschnitte, stuecke: stuecke, unsicher: unsicher, marker: marker,
                          uebersprungen: uebersprungen)
    }

    // MARK: - Zugaben (S24)

    /// Overlay, B-Roll und Sound aus dem Plan (Tafeln nicht) mit Overlay-Texten von Hand, ohne getauschte oder
    /// entfernte B-Roll; dazu B-Roll, Sounds und Kritzeleien aus Korrekturen. Effekte sind Marker (in `rechnen`).
    func zugabenRechnen(_ teil: Teil, _ kor: TeilKorrekturen,
                        ueberspringen: (Korrektur, UebersprungenGrund) -> Void) -> (dazu: [Dazu], zusatz: [RohschnittZusatz]) {
        var dazu: [Dazu] = []
        /// Zugabe-Kennung einer B-Roll aus dem Plan → Stelle in `dazu`.
        var planBRoll: [Kennung: Int] = [:]
        var genutzt = Set<Kennung>()
        for (i, d) in teil.dazu.enumerated() where d.art != .tafel {
            let id = d.festeKennung(teil: teil.id, stelle: i)
            var d = d
            if d.art == .overlay, let k = kor.overlay[id], let text = k.text {
                d.text = text
                genutzt.insert(k.id)
            }
            if d.art == .bRoll { planBRoll[id] = dazu.count }
            dazu.append(d)
        }
        for k in kor.overlay.values where !genutzt.contains(k.id) {
            ueberspringen(k, .verwaist)
        }

        var zusatz: [RohschnittZusatz?] = []
        /// Kennung (Zugabe aus dem Plan oder B-Roll-Korrektur) → Stelle in `zusatz`.
        var bRollZiel: [Kennung: Int] = [:]
        var planWeg = Set<Int>()
        for k in kor.sammeln {
            switch k.art {
            case .bRoll:
                guard let aktion = k.aktion, let von = k.vonMs, let dauer = k.dauerMs,
                      aktion == .entfernen || k.materialId.map({ materialDa($0) }) == true
                else {
                    ueberspringen(k, .verwaist)
                    continue
                }
                let neu = RohschnittZusatz(art: .bRoll, korrekturId: k.id, materialId: k.materialId, vonMs: von, dauerMs: dauer)
                if aktion == .hinzufuegen {
                    bRollZiel[k.id] = zusatz.count
                    zusatz.append(neu)
                    continue
                }
                guard let ziel = k.dazuId else {
                    ueberspringen(k, .verwaist)
                    continue
                }
                if let stelle = bRollZiel[ziel], zusatz[stelle] != nil {
                    zusatz[stelle] = aktion == .tauschen ? neu : nil
                    if aktion == .tauschen { bRollZiel[k.id] = stelle }
                } else if let stelle = planBRoll[ziel], !planWeg.contains(stelle) {
                    planWeg.insert(stelle)
                    if aktion == .tauschen {
                        bRollZiel[ziel] = zusatz.count
                        bRollZiel[k.id] = zusatz.count
                        zusatz.append(neu)
                    }
                } else {
                    ueberspringen(k, .verwaist)
                }
            case .sound:
                guard let m = k.materialId, let stelle = k.stelleMs, materialDa(m) else {
                    ueberspringen(k, .verwaist)
                    continue
                }
                zusatz.append(RohschnittZusatz(art: .sound, korrekturId: k.id, materialId: m, vonMs: stelle))
            case .kritzelei:
                guard let stelle = k.stelleMs, let dauer = k.dauerMs, let striche = k.striche else {
                    ueberspringen(k, .verwaist)
                    continue
                }
                zusatz.append(RohschnittZusatz(art: .kritzelei, korrekturId: k.id, vonMs: stelle, dauerMs: dauer, striche: striche))
            case .effekt, .kamera, .take, .schnitt, .overlayText, .uebergang, .auslassen, .trennen, .entfernen, .rand, .ton:
                continue
            }
        }
        let planDazu = dazu.enumerated().filter { !planWeg.contains($0.offset) }.map(\.element)
        return (planDazu, zusatz.compactMap { $0 })
    }

    /// Gibt es dieses Material (nicht im Papierkorb)? Ohne Material-Liste: ja.
    func materialDa(_ id: Kennung) -> Bool {
        materialIds?.contains(id) ?? true
    }

    // MARK: - Auslassungen (DA20)

    /// Die Auslassungen eines Stücks `[vonMs, bisMs]` (Dreh-Zeit): Stille aus den Wörtern des Clips der Regie und den
    /// weiteren Sprechstellen, eingerastet am Pegel dieses Clips (DA16), dazu die weiteren gerechneten Spannen und die
    /// Korrekturen (`Auslassungen.imStueck`).
    func auslassungenRechnen(_ take: Take, _ zeit: DrehZeit, vonMs: Int, bisMs: Int) -> [RohschnittAuslassung] {
        var stille: [DrehSpanne] = []
        if e.stille.an {
            var sprechen = e.sprechstellen.filter { $0.drehId == take.drehId }
            var gemessen: [DrehSpanne] = []
            if let clip = zeit.regieClip(nummer: take.clip) {
                let start = clip.startDrehMs ?? take.clipStartMs
                if let transkript = e.transkripte.first(where: { $0.clipId == clip.id }) {
                    sprechen += Auslassungen.sprechstellen(transkript, drehId: take.drehId, startDrehMs: start)
                }
                if let pegel = e.pegel[clip.id] { gemessen = pegel.stille(abMs: start) }
            }
            stille = Auslassungen.stille(sprechen, vonMs: vonMs, bisMs: bisMs, einstellung: e.stille, gemessen: gemessen)
        }
        return Auslassungen.imStueck(drehId: take.drehId, vonMs: vonMs, bisMs: bisMs, stille: stille,
                                     weitere: e.weitereAuslassungen, korrekturen: auslassungKorrekturen)
    }

    // MARK: - Take

    /// Der Take eines Teils und die Gründe für ein „?“, die schon aus der Wahl folgen.
    func takeWaehlen(_ teil: Teil) -> (take: Take?, gruende: [RohschnittGrund]) {
        let r = ergebnisse[teil.id]
        let takes = r?.takes ?? []
        let titel = "‚\(teil.titel)‘"
        switch r?.zeichen ?? .nachdrehen {
        case .gut:
            guard let take = r?.besterTake ?? takes.last else {
                return (nil, [RohschnittGrund(art: .teilFehlt, satz: "Teil \(titel) hat keinen Take.")])
            }
            return (take, take.sicher ? [] : [Self.zuordnungGrund(take)])
        case .pruefen:
            guard let take = takes.last(where: { $0.urteil == .gut }) ?? takes.last else {
                return (nil, [RohschnittGrund(art: .teilFehlt, satz: "Teil \(titel) hat keinen Take.")])
            }
            if !take.sicher { return (take, [Self.zuordnungGrund(take)]) }
            return (take, [RohschnittGrund(art: .takeFrage, satz: "Teil \(titel) hat ein ? – Take \(take.nummer) genommen.")])
        case .nachdrehen:
            if takes.isEmpty {
                // B-Roll-Teile werden oft nicht gedreht (wie beim Stand „gedreht“): kein „?“.
                if teil.art == .bRoll { return (nil, []) }
                return (nil, [RohschnittGrund(art: .teilFehlt, satz: "Teil \(titel) hat keinen Take.")])
            }
            return (nil, [RohschnittGrund(art: .teilFehlt, satz: "Teil \(titel) soll nachgedreht werden.")])
        }
    }

    /// Der Take, den eine Korrektur gewählt hat (`nil` = gibt es nicht). Ein „?“ der Wahl fällt weg; neu kommt eins,
    /// wenn es einen guten Take gibt, der nach der Korrektur geendet hat.
    func takeVonHand(_ teil: Teil, _ k: Korrektur) -> (take: Take?, gruende: [RohschnittGrund])? {
        let takes = ergebnisse[teil.id]?.takes ?? []
        guard let take = takes.first(where: { $0.drehId == k.drehId && $0.nummer == k.takeNummer }) else { return nil }
        var gruende: [RohschnittGrund] = []
        // Ein Zeitmaß: Dreh-Zeit des Drehs, in dem der andere Take liegt. Die Uhrzeit der Korrektur wird in sie umgerechnet.
        let neuer = takes.contains { t in
            t != take && t.urteil == .gut && t.bisMs > drehZeit(t.drehId).drehMs(uhrzeit: k.angelegtAm)
        }
        if neuer { gruende.append(RohschnittGrund(art: .neuerTake, satz: Rohschnitt.neuerTakeSatz)) }
        if !take.sicher { gruende.append(Self.zuordnungGrund(take)) }
        return (take, gruende)
    }

    static func zuordnungGrund(_ take: Take) -> RohschnittGrund {
        RohschnittGrund(art: .zuordnung, satz: "Zuordnung von Take \(take.nummer) nicht bestätigt.")
    }

    // MARK: - Geräte und Clips

    /// Dreh-Zeit und Stelle im Clip eines Drehs. Ein Dreh ohne Eintrag (kommt bei Takes nicht vor) hat nichts.
    func drehZeit(_ drehId: Kennung) -> DrehZeit {
        zeiten[drehId] ?? DrehZeit(drehId: drehId, ereignisse: [], clips: [])
    }

    /// Das Stück zu einem Take in Dreh-Zeit: Take mit Zugabe, gekürzt auf den Clip der Regie. Hat die Regie keinen
    /// Clip dazu (oder bleibt nichts übrig), gilt der Take mit Zugabe ungekürzt.
    func stueckZeiten(_ take: Take, _ zeit: DrehZeit) -> (von: Int, bis: Int) {
        if let s = zeit.regieStueck(take: take, zugabeMs: Rohschnitt.zugabeMs), s.dauerMs > 0 {
            return (s.vonDrehMs, s.bisDrehMs)
        }
        return (take.vonMs - Rohschnitt.zugabeMs, take.bisMs + Rohschnitt.zugabeMs)
    }

    /// Das erste Gerät mit diesem Buchstaben, das den Take ganz aufgenommen hat.
    func deckt(_ buchstabe: KameraBuchstabe, _ take: Take, _ zeit: DrehZeit) -> Treffer? {
        Kamerawahl.geraetDasGanzHat(buchstabe, in: geraete[buchstabe] ?? [], zeit: zeit, take: take)
            .map { Treffer(geraet: $0.geraet, stueck: $0.stueck) }
    }

    /// Wo ein Bereich in den Dateien eines Geräts liegt. Steht die Datei schon fest (`treffer`), zählt nur sie (Auftrag AF): Nach
    /// einem Neustart kann eine andere Datei desselben Geräts dieselbe Dreh-Zeit überdecken.
    static func stelle(_ treffer: Treffer?, geraet: Geraet, zeit: DrehZeit, vonMs: Int, bisMs: Int) -> ClipStelle {
        if let t = treffer, let clip = zeit.clip(id: t.stueck.clipId) { return zeit.stelle(clip: clip, vonMs: vonMs, bisMs: bisMs) }
        return zeit.stelle(geraetId: geraet.id, vonMs: vonMs, bisMs: bisMs)
    }

    static func stelleImClip(_ s: ClipStueck, _ g: Geraet) -> StelleImClip {
        StelleImClip(kamera: g.buchstabe, geraetId: g.id, clipId: s.clipId,
                     vonImClipMs: s.vonImClipMs, bisImClipMs: s.bisImClipMs, genauigkeitMs: s.genauigkeitMs)
    }

    /// Satz, wenn die Uhr eines Geräts ungenauer als die Grenze oder nicht gemessen ist; sonst `nil`.
    static func uhrSatz(_ s: StelleImClip) -> String? {
        guard let g = s.genauigkeitMs else {
            return "Kamera \(s.kamera.rawValue): Uhr nicht gemessen – Bild und Ton können versetzt sein."
        }
        guard g > Rohschnitt.uhrGrenzeMs else { return nil }
        return "Kamera \(s.kamera.rawValue): Uhr nur auf \(g) ms genau – Bild und Ton können versetzt sein."
    }

    // MARK: - Merken

    /// Zeiten (Dreh-Zeit) der „Merken“ der Regie während des Takes, Anfang und Ende eingeschlossen (nur gültige Ereignisse).
    func merkStellen(_ take: Take) -> [Int] {
        TakeAbleitung.gueltig(drehs[take.drehId]?.ereignisse ?? [])
            .filter { $0.art == .merken && $0.zeitMs >= take.vonMs && $0.zeitMs <= take.bisMs }
            .map(\.zeitMs)
            .sorted()
    }
}
