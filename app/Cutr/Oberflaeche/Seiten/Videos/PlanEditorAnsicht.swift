import SwiftUI
import DrehKern

// Auftrag PE: Die Plan-Seite zum Anfassen. Eine Karte, darin der Plan als Zeilen wie in der Notizen-App: die leere Zeile antippen
// und schreiben, jede neue Zeile ist ein neues Stück. Ein angetipptes Stück klappt auf (Art, Kamera, Dauer, Ort, Umstellen). Ziehen
// am Griff verschiebt, Wischen nach links löscht (mit Rückgängig). Kapitelzeilen erst ab zwei Kapiteln. Jede Bearbeitung rechnet
// der Kern (`PlanEditor`, `PlanTafel`); die Seite schickt die Schritte über `AppZustand.planBearbeiten` in den Abgleich
// (sofort gespeichert, danach gesendet). Pläne aus „ohne Plan drehen“ sind ganz normale Pläne und gehen hier genauso.

/// Welches Feld der Plan-Seite die Schreibmarke hat.
enum PlanEditorFeld: Hashable {
    case stueck(Kennung)
    /// Die leere Zeile an dieser Stelle (am Ende oder zwischen zwei Stücken).
    case zeile(PlanEinfuegeStelle)
    case kapitel(Kennung)
}

/// Die Plan-Seite eines Videos zum Anfassen. Ohne Plan steht dort nur die leere Zeile „Schreib die erste Zeile“; unten führt
/// „Claude planen lassen“ zur Seite „Plan erstellen“. Wartet ein Vorschlag von Claude, steht oben der Weg dorthin.
struct PlanSeiteAnsicht: View {
    @Environment(AppZustand.self) private var zustand
    @Environment(\.scenePhase) private var szene
    let videoId: Kennung
    let oeffne: (Ziel) -> Void

    /// Das aufgeklappte Stück.
    @State private var offen: Kennung?
    @FocusState private var fokus: PlanEditorFeld?
    /// Eine leere Zeile zwischen zwei Stücken (nach Enter mitten im Plan); nil = nur die Zeile am Ende.
    @State private var einschub: PlanEinfuegeStelle?
    @State private var endText = ""
    @State private var einschubText = ""
    @State private var rueckgaengig: RueckgaengigEintrag?
    /// Die Schritte, die die letzte Bearbeitung mit Hinweis zurücknehmen.
    @State private var zurueck: [Schritt] = []
    /// Eine Bearbeitung, die vorher fragt (an dem Stück hängen Aufnahmen).
    @State private var frage: PlanBearbeitung?
    @State private var frageOffen = false
    /// Für dieses Stück ist die Wahl des Orts offen.
    @State private var ortFuer: Kennung?
    /// Das Stück, das gerade am Griff gezogen wird, und wie weit.
    @State private var gezogen: Kennung?
    @State private var zug: CGFloat = 0
    @State private var zugStart: CGFloat?
    /// Wo jede Zeile steht (für das Ziel beim Ziehen), nach `PlanTafelEintrag.id`.
    @State private var rahmen: [String: CGRect] = [:]

    private static let raum = "plan_editor"
    /// Wie lange die Seite wartet, bis ein neues Feld gezeichnet ist, ehe sie die Schreibmarke hineinsetzt.
    private static let fokusWarten = Duration.milliseconds(60)

    /// - Parameter offen: ein Stück, das schon aufgeklappt ist (für Bilder).
    init(videoId: Kennung, offen: Kennung? = nil, oeffne: @escaping (Ziel) -> Void = { _ in }) {
        self.videoId = videoId
        self.oeffne = oeffne
        _offen = State(initialValue: offen)
    }

    private var plan: Plan? { zustand.planZumBearbeiten(videoId: videoId) }
    private var aufnahmen: Set<Kennung> { zustand.planAufnahmen(videoId: videoId) }

    var body: some View {
        let tafel = zustand.planTafel(videoId: videoId)
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.box) {
                if zustand.planVorschlag(videoId: videoId) != nil {
                    Eingang(PlanVergleich.titel, symbol: "sparkles", kennung: Bedienkennung.planSeite("vorschlag")) {
                        oeffne(.planErstellen(videoId))
                    }
                }
                Karte(tafel.istLeer ? nil : tafel.laengeText) {
                    reihe(tafel)
                        .padding(.horizontal, Abstand.rand)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .coordinateSpace(.named(Self.raum))
        .scrollDismissesKeyboard(.interactively)
        .background(Farbe.hintergrund.wert)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FussLeiste {
                if fokus != nil {
                    Knopf("Fertig", symbol: "checkmark", art: .neben) { fokus = nil }
                        .accessibilityIdentifier(Bedienkennung.planSeite("fertig"))
                } else {
                    Knopf(tafel.istLeer ? "Claude planen lassen" : "Neu planen lassen", symbol: "sparkles", art: .neben) {
                        oeffne(.planErstellen(videoId))
                    }
                    .accessibilityIdentifier(Bedienkennung.planSeite("claude"))
                }
            }
        }
        .onChange(of: fokus) { alt, neu in fokusWechsel(von: alt, zu: neu) }
        .onChange(of: endText) { _, neu in
            if neu.contains("\n") { zeileFestschreiben(.ende, neu, folgen: true) }
        }
        .onChange(of: einschubText) { _, neu in
            if neu.contains("\n"), let einschub { zeileFestschreiben(einschub, neu, folgen: true) }
        }
        // Geht die App weg, wird festgeschrieben, was gerade getippt ist.
        .onChange(of: szene) { _, neu in
            if neu != .active { fokus = nil }
        }
        .onDisappear { offeneZeilenFestschreiben() }
        .rueckgaengigHinweis($rueckgaengig) { _ in
            let schritte = zurueck
            zurueck = []
            Task { await zustand.planBearbeiten(schritte) }
        }
        .bestaetigung(
            istOffen: $frageOffen, titel: frage?.frage?.titel ?? "", text: frage?.frage?.zeile ?? "",
            bestaetigenTitel: frage?.frage?.knopf ?? "", kennung: Bedienkennung.planSeite("frage_ja")
        ) {
            if let wartend = frage {
                frage = nil
                los(wartend, folgen: false)
            }
        }
        .blatt(istOffen: Binding(get: { ortFuer != nil }, set: { if !$0 { ortFuer = nil } }), titel: "Ort") {
            ortWahl(tafel.orte)
        }
        .navigationTitle("Plan")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Die Reihe

    private func reihe(_ tafel: PlanTafel) -> some View {
        let letzte = Self.letztesStueck(tafel)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(tafel.eintraege.enumerated()), id: \.element.id) { index, eintrag in
                switch eintrag {
                case .kopf(let kapitel):
                    kapitelZeile(kapitel, eintragId: eintrag.id)
                case .stueck(let stueck):
                    if einschub == .vor(stueck.id) {
                        leereZeile(.vor(stueck.id), platzhalter: PlanTafel.neueZeile)
                    }
                    stueckZeile(stueck, index: index, eintragId: eintrag.id, tafel: tafel)
                    if einschub == .nach(stueck.id), stueck.id != letzte {
                        leereZeile(.nach(stueck.id), platzhalter: PlanTafel.neueZeile)
                    }
                }
            }
            leereZeile(.ende, platzhalter: tafel.istLeer ? PlanTafel.ersteZeile : PlanTafel.neueZeile)
        }
    }

    private func kapitelZeile(_ kapitel: PlanTafelKapitel, eintragId: String) -> some View {
        let raum = Self.raum
        return PlanKapitelZeile(
            kapitel: kapitel, fokus: $fokus, hatFokus: fokus == .kapitel(kapitel.id),
            umbenennen: { name in
                mitPlan { PlanEditor.kapitelUmbenennen(kapitel.id, zu: name, plan: $0, video: videoId) }
            },
            aufloesen: { mitPlan { PlanEditor.kapitelAufloesen(kapitel.id, plan: $0, video: videoId) } })
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(raum)) }) { rahmen[eintragId] = $0 }
    }

    private func stueckZeile(_ stueck: PlanTafelStueck, index: Int, eintragId: String, tafel: PlanTafel) -> some View {
        let id = stueck.id
        let istGezogen = gezogen == id
        let raum = Self.raum
        return VStack(alignment: .leading, spacing: 0) {
            PlanStueckZeile(
                stueck: stueck, fokus: $fokus, hatFokus: fokus == .stueck(id),
                festschreiben: { text in textFestschreiben(id, text) },
                antippen: { Bewegung.mit(.aufklappen) { offen = offen == id ? nil : id } },
                wegwischen: { mitPlan { PlanEditor.loeschen(id, plan: $0, video: videoId, mitAufnahmen: aufnahmen) } },
                ziehen: { weg in ziehen(eintragId, stueck: id, um: weg) },
                losgelassen: { weg in loslassen(index: index, um: weg, tafel: tafel) })
            if offen == id {
                PlanStueckAngaben(
                    stueck: stueck, mitOrten: !tafel.orte.isEmpty,
                    setzen: { feld in mitPlan { PlanEditor.setzen(feld, teil: id, plan: $0, video: videoId) } },
                    dauer: { schritte in
                        mitPlan {
                            PlanEditor.dauerAendern(
                                id, um: schritte, plan: $0, video: videoId, tempo: zustand.planTempo(videoId: videoId))
                        }
                    },
                    ortWaehlen: { ortFuer = id },
                    hoch: { mitPlan { PlanEditor.verschieben(id, um: -1, plan: $0, video: videoId) } },
                    runter: { mitPlan { PlanEditor.verschieben(id, um: 1, plan: $0, video: videoId) } },
                    zusammenlegen: {
                        mitPlan { PlanEditor.zusammenlegen(id, plan: $0, video: videoId, mitAufnahmen: aufnahmen) }
                    },
                    kapitelAbHier: { mitPlan { PlanEditor.kapitelAbHier(id, plan: $0, video: videoId) } },
                    loeschen: { mitPlan { PlanEditor.loeschen(id, plan: $0, video: videoId, mitAufnahmen: aufnahmen) } })
                    .transition(.opacity)
            }
            Rectangle()
                .fill(Farbe.trennlinie.wert)
                .frame(height: Mass.trennlinie)
                .accessibilityHidden(true)
        }
        .background(Farbe.karte.wert)
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(raum)) }) { neu in
            if !istGezogen { rahmen[eintragId] = neu }
        }
        .offset(y: istGezogen ? zug : 0)
        .zIndex(istGezogen ? 1 : 0)
    }

    /// Die leere Zeile: antippen und schreiben. Enter (oder eingefügter Text mit Zeilen) macht daraus Stücke.
    private func leereZeile(_ stelle: PlanEinfuegeStelle, platzhalter: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
            Image(systemName: "plus")
                .font(Schrift.nebentext.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .frame(minWidth: Mass.planNummerBreite, alignment: .trailing)
                .accessibilityHidden(true)
            TextField(platzhalter, text: stelle == .ende ? $endText : $einschubText, axis: .vertical)
                .font(Schrift.text.font)
                .foregroundStyle(Farbe.text.wert)
                .focused($fokus, equals: .zeile(stelle))
                .accessibilityIdentifier(Bedienkennung.planSeite(stelle == .ende ? "neue_zeile" : "einschub"))
        }
        .padding(.vertical, Abstand.normal)
        .frame(maxWidth: .infinity, minHeight: Mass.zeileMin, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { fokus = .zeile(stelle) }
    }

    /// Die Wahl des Orts für ein Stück (ohne Ort: es gilt der Ort des Kapitels oder Plans).
    private func ortWahl(_ orte: [PlanOrtWahl]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ortZeile("Kein eigener Ort", wert: nil, kennung: Bedienkennung.planSeite("ort_keiner"))
            ForEach(orte) { ort in
                ortZeile(ort.name, wert: ort.id, kennung: Bedienkennung.planSeite("ort_" + ort.id.text))
            }
        }
    }

    private func ortZeile(_ name: String, wert: Kennung?, kennung: String) -> some View {
        Taste(haptik: .auswahl, stil: .zeile, aktion: {
            if let teil = ortFuer {
                mitPlan { PlanEditor.setzen(.ortId(wert), teil: teil, plan: $0, video: videoId) }
            }
            ortFuer = nil
        }) {
            Zeile(name, vorne: { Image(systemName: wert == nil ? "mappin.slash" : "mappin").foregroundStyle(Farbe.nebentext.wert) })
        }
        .accessibilityIdentifier(kennung)
    }

    // MARK: Bearbeiten

    private func mitPlan(_ bearbeitung: (Plan) -> PlanBearbeitung) {
        guard let plan else { return }
        ausfuehren(bearbeitung(plan), folgen: true)
    }

    /// Der Text eines Stücks wird festgeschrieben. Leer = das Stück geht (mit Rückgängig).
    private func textFestschreiben(_ id: Kennung, _ text: String) {
        guard let plan else { return }
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            ausfuehren(PlanEditor.loeschen(id, plan: plan, video: videoId, mitAufnahmen: aufnahmen), folgen: false)
        } else {
            ausfuehren(PlanEditor.textAendern(id, zu: text, plan: plan, video: videoId), folgen: true)
        }
    }

    /// Was in einer leeren Zeile steht, wird zu Stücken. `folgen`: Die Schreibmarke geht danach dorthin, wo der Kern sie hinsetzt.
    private func zeileFestschreiben(_ stelle: PlanEinfuegeStelle, _ text: String, folgen: Bool) {
        if stelle == .ende {
            endText = ""
        } else {
            einschubText = ""
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        ausfuehren(PlanEditor.einfuegen(text, an: stelle, plan: plan, video: videoId), folgen: folgen)
    }

    private func offeneZeilenFestschreiben() {
        if !endText.isEmpty { zeileFestschreiben(.ende, endText, folgen: false) }
        if let einschub, !einschubText.isEmpty { zeileFestschreiben(einschub, einschubText, folgen: false) }
    }

    private func fokusWechsel(von alt: PlanEditorFeld?, zu neu: PlanEditorFeld?) {
        if case .stueck(let id) = neu, offen != id {
            Bewegung.mit(.aufklappen) { offen = id }
        }
        guard case .zeile(let stelle) = alt, alt != neu else { return }
        // Die Schreibmarke verlässt eine leere Zeile: Was darin steht, wird ein Stück; die Marke bleibt, wo man hingetippt hat.
        zeileFestschreiben(stelle, stelle == .ende ? endText : einschubText, folgen: false)
        if stelle != .ende { einschub = nil }
    }

    private func ausfuehren(_ bearbeitung: PlanBearbeitung, folgen: Bool) {
        guard !bearbeitung.aendertNichts else { return }
        if bearbeitung.frage != nil {
            frage = bearbeitung
            frageOffen = true
            return
        }
        los(bearbeitung, folgen: folgen)
    }

    private func los(_ bearbeitung: PlanBearbeitung, folgen: Bool) {
        Task {
            guard await zustand.planBearbeiten(bearbeitung.schritte) else { return }
            if let hinweis = bearbeitung.hinweis {
                zurueck = bearbeitung.zurueck
                rueckgaengig = RueckgaengigEintrag(text: hinweis)
            }
            if folgen, let ziel = bearbeitung.fokus {
                await fokusSetzen(ziel)
            }
        }
    }

    /// Setzt die Schreibmarke, wohin der Kern sie nach einer Bearbeitung schickt. Eine leere Zeile hinter dem letzten Stück ist
    /// die Zeile am Ende.
    private func fokusSetzen(_ ziel: PlanFokus) async {
        let feld: PlanEditorFeld
        switch ziel {
        case .stueck(let id):
            einschub = nil
            feld = .stueck(id)
        case .neueZeile(let stelle):
            let letzte = Self.letztesStueck(zustand.planTafel(videoId: videoId))
            let amEnde: Bool
            switch stelle {
            case .ende: amEnde = true
            case .nach(let id): amEnde = id == letzte
            case .vor: amEnde = false
            }
            einschubText = ""
            einschub = amEnde ? nil : stelle
            feld = .zeile(amEnde ? .ende : stelle)
        }
        // Das neue Feld steht erst nach dem nächsten Zeichnen da.
        try? await Task.sleep(for: Self.fokusWarten)
        fokus = feld
    }

    private static func letztesStueck(_ tafel: PlanTafel) -> Kennung? {
        for eintrag in tafel.eintraege.reversed() {
            if case .stueck(let stueck) = eintrag { return stueck.id }
        }
        return nil
    }

    // MARK: Ziehen

    private func ziehen(_ eintragId: String, stueck: Kennung, um weg: CGFloat) {
        if gezogen != stueck {
            gezogen = stueck
            zugStart = rahmen[eintragId]?.midY
            Haptik.gib(.mittel)
        }
        zug = weg
    }

    /// Losgelassen: Das Stück landet vor der ersten Zeile, deren Mitte unter seiner neuen Mitte liegt (wie `onMove`).
    private func loslassen(index: Int, um weg: CGFloat, tafel: PlanTafel) {
        let start = zugStart
        Bewegung.mit(.tipp) {
            gezogen = nil
            zug = 0
        }
        zugStart = nil
        guard let start else { return }
        let mitte = start + weg
        var ziel = 0
        for (stelle, eintrag) in tafel.eintraege.enumerated() where stelle != index {
            if let r = rahmen[eintrag.id], r.midY < mitte { ziel += 1 }
        }
        let nach = ziel >= index ? ziel + 1 : ziel
        mitPlan { PlanEditor.verschieben(von: index, nach: nach, plan: $0, video: videoId) }
    }
}

// MARK: - Ein Stück

/// Eine Stück-Zeile: Nummer, (eigener Titel), der Text zum Schreiben, darunter klein Art · Dauer · Kamera · Ort · gedreht,
/// rechts der Griff zum Ziehen. Nach links wischen löscht.
struct PlanStueckZeile: View {
    let stueck: PlanTafelStueck
    let fokus: FocusState<PlanEditorFeld?>.Binding
    let hatFokus: Bool
    let festschreiben: (String) -> Void
    let antippen: () -> Void
    let wegwischen: () -> Void
    let ziehen: (CGFloat) -> Void
    let losgelassen: (CGFloat) -> Void

    @State private var text: String
    @State private var wisch: CGFloat = 0

    /// So weit nach links gewischt, geht das Stück.
    private static var loeschWeg: CGFloat { Mass.tippMin * 2 }
    /// Nach dieser Pause beim Tippen wird festgeschrieben.
    private static let tippPause = Duration.milliseconds(1500)

    init(
        stueck: PlanTafelStueck, fokus: FocusState<PlanEditorFeld?>.Binding, hatFokus: Bool,
        festschreiben: @escaping (String) -> Void, antippen: @escaping () -> Void, wegwischen: @escaping () -> Void,
        ziehen: @escaping (CGFloat) -> Void, losgelassen: @escaping (CGFloat) -> Void
    ) {
        self.stueck = stueck
        self.fokus = fokus
        self.hatFokus = hatFokus
        self.festschreiben = festschreiben
        self.antippen = antippen
        self.wegwischen = wegwischen
        self.ziehen = ziehen
        self.losgelassen = losgelassen
        _text = State(initialValue: stueck.zeile)
    }

    var body: some View {
        HStack(alignment: .top, spacing: Abstand.mittel) {
            Text(String(stueck.nummer))
                .font(Schrift.nebentext.font)
                .monospacedDigit()
                .foregroundStyle(Farbe.nebentext.wert)
                .frame(minWidth: Mass.planNummerBreite, alignment: .trailing)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Abstand.klein) {
                if let titel = stueck.titel {
                    Text(titel)
                        .font(Schrift.zeilenTitel.font)
                        .foregroundStyle(Farbe.text.wert)
                }
                TextField(PlanEditor.titelOhneText, text: $text, axis: .vertical)
                    .font(Schrift.text.font)
                    .foregroundStyle(Farbe.text.wert)
                    .focused(fokus, equals: .stueck(stueck.id))
                    .accessibilityIdentifier(Bedienkennung.planSeite("stueck_" + String(stueck.nummer)))
                angaben
                    .contentShape(Rectangle())
                    .onTapGesture(perform: antippen)
            }
            Spacer(minLength: 0)
            griff
        }
        .padding(.vertical, Abstand.normal)
        .frame(maxWidth: .infinity, minHeight: Mass.zeileMin, alignment: .leading)
        .background(Farbe.karte.wert)
        .offset(x: wisch)
        .background(alignment: .trailing) {
            if wisch < 0 {
                Image(systemName: "trash")
                    .font(Schrift.knopf.font)
                    .foregroundStyle(Farbe.rot.wert)
                    .accessibilityHidden(true)
            }
        }
        .simultaneousGesture(wischen)
        .accessibilityAction(named: "Löschen", wegwischen)
        .onChange(of: text) { _, neu in
            guard neu.contains("\n") else { return }
            festschreiben(neu)
            text = PlanEditor.stuecke(aus: neu).first ?? ""
        }
        .onChange(of: hatFokus) { _, neu in
            if !neu, text != stueck.zeile { festschreiben(text) }
        }
        .onChange(of: stueck.zeile) { _, neu in
            if !hatFokus { text = neu }
        }
        .onDisappear {
            if text != stueck.zeile, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { festschreiben(text) }
        }
        .task(id: text) {
            try? await Task.sleep(for: Self.tippPause)
            guard !Task.isCancelled, text != stueck.zeile, !text.contains("\n"),
                  !text.trimmingCharacters(in: .whitespaces).isEmpty
            else { return }
            festschreiben(text)
        }
    }

    /// Klein unter dem Text: Art und Dauer, Kamera, Ort, ein Haken, wenn schon gedreht.
    private var angaben: some View {
        HStack(spacing: Abstand.mittel) {
            Label {
                Text(stueck.dauerText).monospacedDigit()
            } icon: {
                Image(systemName: stueck.artSymbol)
            }
            if let kamera = stueck.kamera {
                Label(kamera.rawValue, systemImage: "video")
            }
            if let ort = stueck.ortName {
                Label(ort, systemImage: "mappin")
                    .lineLimit(1)
            }
            if stueck.hatAufnahmen {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(StandFarbe.erledigt.wert)
            }
            Spacer(minLength: 0)
        }
        .font(Schrift.nebentext.font)
        .foregroundStyle(Farbe.nebentext.wert)
        .frame(minHeight: Mass.tippMin / 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(stueck.artWort + ", " + stueck.dauerText)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(Bedienkennung.planSeite("angaben_" + String(stueck.nummer)))
    }

    private var griff: some View {
        Image(systemName: "line.3.horizontal")
            .font(Schrift.nebentext.font)
            .foregroundStyle(Farbe.nebentext.wert)
            .frame(width: Mass.tippMin, height: Mass.tippMin)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { zug in ziehen(zug.translation.height) }
                    .onEnded { zug in losgelassen(zug.translation.height) })
            .accessibilityHidden(true)
    }

    private var wischen: some Gesture {
        DragGesture(minimumDistance: Mass.tippMin / 2)
            .onChanged { zug in
                let breite = zug.translation.width
                guard breite < 0, abs(breite) > abs(zug.translation.height) else { return }
                wisch = breite
            }
            .onEnded { zug in
                let breite = zug.translation.width
                if breite < -Self.loeschWeg, abs(breite) > abs(zug.translation.height) {
                    wegwischen()
                }
                Bewegung.mit(.tipp) { wisch = 0 }
            }
    }
}

/// Die Angaben eines aufgeklappten Stücks: Art, Kamera, Dauer (nur wo sie nicht aus dem Text kommt), Ort und das Umstellen.
struct PlanStueckAngaben: View {
    let stueck: PlanTafelStueck
    let mitOrten: Bool
    let setzen: (TeilFeld) -> Void
    let dauer: (Int) -> Void
    let ortWaehlen: () -> Void
    let hoch: () -> Void
    let runter: () -> Void
    let zusammenlegen: () -> Void
    let kapitelAbHier: () -> Void
    let loeschen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            Schalter(
                plaetze: TeilArt.allCases.map { art in
                    SchalterPlatz<TeilArt>(
                        PlanSeite.artWort(art), wert: art, symbol: PlanTafel.artSymbol(art),
                        kennung: Bedienkennung.planSeite("art_" + art.rawValue))
                },
                gewaehlt: Binding(get: { stueck.art }, set: { setzen(.art($0)) }))
            Schalter(plaetze: kameraPlaetze, gewaehlt: Binding(get: { stueck.kamera }, set: { setzen(.kameraWunsch($0)) }))
            if !stueck.dauerAusText {
                HStack(spacing: Abstand.normal) {
                    SymbolKnopf(symbol: "minus", vorlesen: "Kürzer", kennung: Bedienkennung.planSeite("dauer_kuerzer")) {
                        dauer(-1)
                    }
                    Text(stueck.dauerText)
                        .font(Schrift.zeilenTitel.font)
                        .monospacedDigit()
                        .foregroundStyle(Farbe.text.wert)
                        .frame(minWidth: Mass.knopfHoehe)
                    SymbolKnopf(symbol: "plus", vorlesen: "Länger", kennung: Bedienkennung.planSeite("dauer_laenger")) {
                        dauer(1)
                    }
                }
            }
            if mitOrten {
                Taste(haptik: .leicht, stil: .zeile, aktion: ortWaehlen) {
                    HStack(spacing: Abstand.mittel) {
                        Image(systemName: "mappin")
                        Text(stueck.ortName ?? "Ort")
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        ZeilenPfeil()
                    }
                    .font(Schrift.text.font)
                    .foregroundStyle(Farbe.text.wert)
                    .frame(minHeight: Mass.tippMin)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier(Bedienkennung.planSeite("ort"))
            }
            HStack(spacing: Abstand.mittel) {
                SymbolKnopf(symbol: "arrow.up", vorlesen: "Nach oben", kennung: Bedienkennung.planSeite("hoch"), aktion: hoch)
                SymbolKnopf(symbol: "arrow.down", vorlesen: "Nach unten", kennung: Bedienkennung.planSeite("runter"), aktion: runter)
                SymbolKnopf(
                    symbol: "arrow.merge", vorlesen: "Mit dem Stück davor zusammenlegen",
                    kennung: Bedienkennung.planSeite("zusammenlegen"), aktion: zusammenlegen)
                SymbolKnopf(
                    symbol: "text.insert", vorlesen: "Ab hier neues Kapitel",
                    kennung: Bedienkennung.planSeite("kapitel_ab_hier"), aktion: kapitelAbHier)
                SymbolKnopf(symbol: "trash", vorlesen: "Löschen", kennung: Bedienkennung.planSeite("loeschen"), aktion: loeschen)
            }
        }
        .padding(.leading, Mass.planNummerBreite + Abstand.mittel)
        .padding(.bottom, Abstand.normal)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var kameraPlaetze: [SchalterPlatz<KameraBuchstabe?>] {
        [SchalterPlatz<KameraBuchstabe?>(
            "Keine Kamera", wert: nil, symbol: "video.slash", kennung: Bedienkennung.planSeite("kamera_keine"))]
            + KameraBuchstabe.allCases.map { kamera in
                SchalterPlatz<KameraBuchstabe?>(
                    kamera.rawValue, wert: kamera, vorlesen: "Kamera " + kamera.rawValue,
                    kennung: Bedienkennung.planSeite("kamera_" + kamera.rawValue))
            }
    }
}

// MARK: - Ein Kapitel

/// Eine Kapitelzeile (erst ab zwei Kapiteln): Farbpunkt, Name zum Schreiben (leer = „Kapitel 2“), Dauer, auflösen.
struct PlanKapitelZeile: View {
    let kapitel: PlanTafelKapitel
    let fokus: FocusState<PlanEditorFeld?>.Binding
    let hatFokus: Bool
    let umbenennen: (String) -> Void
    let aufloesen: () -> Void

    @State private var name: String

    init(
        kapitel: PlanTafelKapitel, fokus: FocusState<PlanEditorFeld?>.Binding, hatFokus: Bool,
        umbenennen: @escaping (String) -> Void, aufloesen: @escaping () -> Void
    ) {
        self.kapitel = kapitel
        self.fokus = fokus
        self.hatFokus = hatFokus
        self.umbenennen = umbenennen
        self.aufloesen = aufloesen
        _name = State(initialValue: kapitel.eigenerName)
    }

    var body: some View {
        HStack(spacing: Abstand.mittel) {
            Circle()
                .fill(KapitelFarbe.wert(kapitel.farbe))
                .frame(width: Abstand.mittel, height: Abstand.mittel)
                .frame(minWidth: Mass.planNummerBreite, alignment: .trailing)
                .accessibilityHidden(true)
            TextField(kapitel.name, text: $name)
                .font(Schrift.zeilenTitel.font)
                .foregroundStyle(Farbe.text.wert)
                .focused(fokus, equals: .kapitel(kapitel.id))
                .submitLabel(.done)
                .onSubmit { umbenennen(name) }
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(Bedienkennung.planSeite("kapitel_" + String(kapitel.nummer)))
            Text(kapitel.dauerText)
                .font(Schrift.nebentext.font)
                .monospacedDigit()
                .foregroundStyle(Farbe.nebentext.wert)
                .fixedSize()
            Taste(haptik: .leicht, aktion: aufloesen) {
                Image(systemName: "xmark")
                    .font(Schrift.nebentext.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .frame(width: Mass.tippMin, height: Mass.tippMin)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Kapitel auflösen")
            .accessibilityIdentifier(Bedienkennung.planSeite("aufloesen_" + String(kapitel.nummer)))
        }
        .padding(.top, Abstand.normal)
        .frame(maxWidth: .infinity, minHeight: Mass.zeileMin, alignment: .leading)
        .background(Farbe.karte.wert)
        .onChange(of: hatFokus) { _, neu in
            if !neu, name != kapitel.eigenerName { umbenennen(name) }
        }
        .onChange(of: kapitel.eigenerName) { _, neu in
            if !hatFokus { name = neu }
        }
    }
}
