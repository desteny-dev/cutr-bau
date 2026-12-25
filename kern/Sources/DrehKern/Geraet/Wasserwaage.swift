import Foundation

// Auftrag KB: die Wasserwaage im Bild. Aus der Richtung der Schwerkraft wird eine Linie, die in der Welt immer waagrecht liegt;
// daneben stehen feste Marken am Bild. Liegt beides aufeinander, steht das iPhone gerade. Die Linie zittert nicht (geglättet) und
// rastet bei „gerade“ ein, statt um die Null zu tanzen.

/// Was die Wasserwaage jetzt zeigt.
public struct WaageAnzeige: Hashable, Sendable {
    /// Um so viel ist das iPhone im Uhrzeigersinn verdreht (Grad, eine Nachkommastelle); 0, solange es gerade steht.
    public var abweichung: Double
    /// Das iPhone steht quer: Marken und Linie liegen auf dem Schirm senkrecht.
    public var quer: Bool
    public var gerade: Bool

    public init(abweichung: Double, quer: Bool, gerade: Bool) {
        self.abweichung = abweichung
        self.quer = quer
        self.gerade = gerade
    }

    /// Drehung der festen Marken auf dem Schirm (Grad im Uhrzeigersinn, 0 = waagrecht).
    public var markenGrad: Double { quer ? 90 : 0 }
    /// Drehung der beweglichen Linie: gegen das iPhone gedreht, damit sie in der Welt liegen bleibt.
    public var linieGrad: Double { markenGrad - abweichung }

    public var wort: String {
        if gerade { return "Gerade" }
        let grad = String(format: "%.0f", abs(abweichung).rounded(.up))
        return "\(grad) Grad nach \(abweichung > 0 ? "rechts" : "links") gekippt"
    }
}

/// Rechnet die Anzeige aus der Schwerkraft, Messung für Messung.
public struct Wasserwaage: Sendable {
    /// So oft wird gemessen.
    public static let messungenJeSekunde = 30
    static let glaettungS = 0.15
    /// Gerade ab hier, wieder schief erst dort: dazwischen bleibt, was war.
    static let geradeAb = 0.7
    static let schiefAb = 1.2
    /// Hoch oder quer wechselt erst klar hinter der Diagonalen.
    static let wechselAb = 50.0
    /// Liegt das iPhone fast flach, gibt es kein Oben: Dann zeigt die Waage nichts.
    static let flachUnter = 0.3
    static let stehtAb = 0.4

    private var x = 0.0
    private var y = 0.0
    private var letzteS: Double?
    private var viertel: Int?
    private var steht = false
    private var gerade = false

    public init() {}

    /// Eine Messung: Schwerkraft in Achsen des iPhones (x nach rechts, y nach oben; aufrecht = 0/−1) und die Uhr in Sekunden.
    /// nil = das iPhone liegt.
    public mutating func messen(x neuX: Double, y neuY: Double, zeitS: Double) -> WaageAnzeige? {
        let schritt = letzteS.map { zeitS - $0 } ?? .infinity
        // Nach einer Pause (oder rückwärts laufender Uhr) zählt nur die neue Messung.
        let anteil = schritt >= 0 && schritt < 1 ? 1 - exp(-schritt / Self.glaettungS) : 1
        letzteS = zeitS
        x += (neuX - x) * anteil
        y += (neuY - y) * anteil

        let laenge = (x * x + y * y).squareRoot()
        steht = laenge >= (steht ? Self.flachUnter : Self.stehtAb)
        guard steht else {
            viertel = nil
            gerade = false
            return nil
        }
        let winkel = atan2(x, -y) * 180 / .pi
        var platz = viertel ?? Int((winkel / 90).rounded())
        if abs(Self.kurz(winkel - Double(platz) * 90)) > Self.wechselAb { platz = Int((winkel / 90).rounded()) }
        viertel = platz
        let ab = Self.kurz(winkel - Double(platz) * 90)
        gerade = abs(ab) <= (gerade ? Self.schiefAb : Self.geradeAb)
        return WaageAnzeige(abweichung: gerade ? 0 : (ab * 10).rounded() / 10, quer: platz % 2 != 0, gerade: gerade)
    }

    /// Ein Winkel zwischen −180 und 180 Grad.
    private static func kurz(_ grad: Double) -> Double {
        grad - 360 * (grad / 360).rounded()
    }
}
