import Foundation

// Auftrag E08: Die Regie nimmt die Vorschau-Stücke der Kameras entgegen und macht aus ihnen die Vorschau-Datei.
//
// Der Empfang lebt in der App und überdauert das Ende eines Drehs: Die Vorschau des letzten, langen Takes läuft erst nach
// „Dreh beenden“ ein, wenn die Seite „Geräte“ den Ablauf der Regie schon neu aufgestellt hat. Beide (die Kopplungs-Steuerung des
// Drehs und die Seite „Geräte“) geben ihm, was der Ablauf der Regie zum Speichern verlangt (`.clipSpeichern`, `.vorschauSpeichern`);
// er merkt sich, was da ist, und gibt der Seite „Geräte“ beim Neuaufstellen den Stand (`staende`), damit sie weiter nachfordert.
//
// Ein Teil liegt, bis alle da sind, in einem eigenen Ordner der Ablage. Erst wenn alle da sind, werden sie aneinandergehängt und in
// einem Zug unter dem endgültigen Namen abgelegt: Unter dem richtigen Namen liegt nie eine halbe Datei.

/// Wohin die Regie die Teile und die fertige Datei legt. Die App gibt Dateien dahinter; Tests einen Speicher.
public struct VorschauAblage: Sendable {
    /// Legt Teil `nr` des Clips ab (überschreibt). false, wenn es nicht ging (Speicher voll …).
    public var teilSchreiben: @Sendable (Kennung, Int, Data) async -> Bool
    /// Welche Teile des Clips liegen schon.
    public var teile: @Sendable (Kennung) async -> Set<Int>
    public var teilLesen: @Sendable (Kennung, Int) async -> Data?
    /// Legt die fertige Datei unter dem Namen im Film-Ordner ab, ganz oder gar nicht.
    public var dateiSchreiben: @Sendable (String, Data) async -> Bool
    /// Liegt die fertige Datei schon da?
    public var dateiDa: @Sendable (String) async -> Bool
    /// Räumt die Teile des Clips auf.
    public var teileLoeschen: @Sendable (Kennung) async -> Void

    public init(teilSchreiben: @escaping @Sendable (Kennung, Int, Data) async -> Bool,
                teile: @escaping @Sendable (Kennung) async -> Set<Int>,
                teilLesen: @escaping @Sendable (Kennung, Int) async -> Data?,
                dateiSchreiben: @escaping @Sendable (String, Data) async -> Bool,
                dateiDa: @escaping @Sendable (String) async -> Bool,
                teileLoeschen: @escaping @Sendable (Kennung) async -> Void) {
        self.teilSchreiben = teilSchreiben
        self.teile = teile
        self.teilLesen = teilLesen
        self.dateiSchreiben = dateiSchreiben
        self.dateiDa = dateiDa
        self.teileLoeschen = teileLoeschen
    }
}

public actor VorschauEmpfang {
    /// Die Vorschau eines Clips ist fertig: der Clip mit `vorschauDateiname` (die App trägt ihn in ihre Ablage ein).
    public typealias Fertig = @Sendable (Clip) async -> Void
    /// Sucht einen Clip, den der Empfang noch nicht gesehen hat (in der Ablage der App, z. B. nach einem Neustart).
    public typealias ClipSuchen = @Sendable (Kennung) async -> Clip?

    private let ablage: VorschauAblage
    private let clipSuchen: ClipSuchen?
    private let fertig: Fertig?
    private var clips: [Kennung: Clip] = [:]
    private var erhalten: [Kennung: Set<Int>] = [:]
    private var fertigeClips: Set<Kennung> = []

    public init(ablage: VorschauAblage, clipSuchen: ClipSuchen? = nil, fertig: Fertig? = nil) {
        self.ablage = ablage
        self.clipSuchen = clipSuchen
        self.fertig = fertig
    }

    /// Ein Clip einer Kamera ist bei der Regie angekommen (er sagt, wie viele Stücke zur Vorschau gehören).
    public func clip(_ c: Clip) async {
        if clips[c.id] == nil { clips[c.id] = c }
        await pruefen(c.id)
    }

    /// Ein Stück der Vorschau ist angekommen.
    public func stueck(geraet: Kennung, _ s: VorschauStueck, daten: Data) async {
        guard s.stueck >= 1, !daten.isEmpty, !fertigeClips.contains(s.clipId) else { return }
        // Gehört der Clip schon zu dieser Vorschau, zählen nur Nummern bis zur erwarteten Zahl.
        if let c = clips[s.clipId], s.stueck > VorschauRegel.anzahl(dauerMs: c.dauerMs) { return }
        guard await ablage.teilSchreiben(s.clipId, s.stueck, daten) else { return }
        erhalten[s.clipId, default: []].insert(s.stueck)
        await pruefen(s.clipId)
    }

    /// Der Stand für den Ablauf der Regie, den die Seite „Geräte“ nach einem Dreh neu aufstellt: je Kamera die Clips mit der
    /// erwarteten Zahl und den erhaltenen Stücken. Fertige Vorschauen zählen als vollständig.
    public func staende() -> [Kennung: [VorschauStand]] {
        var ergebnis: [Kennung: [VorschauStand]] = [:]
        for (id, c) in clips {
            let n = VorschauRegel.anzahl(dauerMs: c.dauerMs)
            var stand = VorschauStand(clipId: id)
            stand.erwartet = n
            stand.erhalten = fertigeClips.contains(id) ? Set(1...n) : (erhalten[id] ?? [])
            ergebnis[c.geraetId, default: []].append(stand)
        }
        return ergebnis
    }

    /// Für Tests und die Anzeige: Ist die Vorschau dieses Clips fertig?
    public func istFertig(_ id: Kennung) -> Bool { fertigeClips.contains(id) }

    private func pruefen(_ id: Kennung) async {
        guard !fertigeClips.contains(id) else { return }
        var c = clips[id]
        if c == nil, let gefunden = await clipSuchen?(id) {
            clips[id] = gefunden
            c = gefunden
        }
        guard var clip = c else { return }
        let n = VorschauRegel.anzahl(dauerMs: clip.dauerMs)
        let name = VorschauRegel.dateiname(zu: clip.dateiname)
        if !(await ablage.dateiDa(name)) {
            let da = await ablage.teile(id)
            erhalten[id, default: []].formUnion(da)
            guard (1...n).allSatisfy({ da.contains($0) }) else { return }
            var stuecke: [Int: Data] = [:]
            for s in 1...n {
                guard let d = await ablage.teilLesen(id, s) else { return }
                stuecke[s] = d
            }
            guard let ganz = VorschauRegel.zusammensetzen(stuecke, anzahl: n),
                  await ablage.dateiSchreiben(name, ganz) else { return }
        }
        fertigeClips.insert(id)
        await ablage.teileLoeschen(id)
        clip.vorschauDateiname = name
        clips[id] = clip
        await fertig?(clip)
    }
}

/// Wo die Kamera ihre Vorschau-Datei macht und liest. Die App gibt Export (kleine Auflösung) und Dateien dahinter.
public struct VorschauQuelle: Sendable {
    /// Größe der fertigen Vorschau-Datei des Clips in Bytes; nil, wenn es sie nicht gibt.
    public var vorhanden: @Sendable (Clip) async -> Int?
    /// Macht die Vorschau-Datei des Clips (ganz oder gar nicht) und liefert ihre Größe in Bytes. nil: ging nicht.
    public var machen: @Sendable (Clip) async -> Int?
    /// Liest Bytes der Vorschau-Datei des Clips. nil: ging nicht.
    public var lesen: @Sendable (Clip, Range<Int>) async -> Data?

    public init(vorhanden: @escaping @Sendable (Clip) async -> Int?,
                machen: @escaping @Sendable (Clip) async -> Int?,
                lesen: @escaping @Sendable (Clip, Range<Int>) async -> Data?) {
        self.vorhanden = vorhanden
        self.machen = machen
        self.lesen = lesen
    }
}
