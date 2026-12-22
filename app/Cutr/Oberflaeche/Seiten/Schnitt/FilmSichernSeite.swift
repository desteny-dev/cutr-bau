import SwiftUI
import DrehKern

// Auftrag D11: die Seite „Film sichern“ (Konzept DA 4.12, Plan SC3). Was passiert, steht in drei Schritten: Stücke von den
// Kamera-iPhones holen (volle Qualität, von Gerät zu Gerät, nie über den Server) · Film bauen · in Fotos legen. Darunter je
// iPhone, wie weit es ist, und der Platz auf diesem iPhone. Abbrechen hält an; „Weitermachen“ holt nur, was noch fehlt.
// PLATZHALTER: Die Zustände wechseln hier nur auf der Seite (`FilmSichernLage`); SC3 baut das Holen, Bauen und Ablegen.

/// Wo das Sichern steht.
enum FilmSichernStand: Hashable {
    case bereit
    case laeuft
    case unterbrochen
    case nichtErreichbar(KameraBuchstabe)
    case zuWenigPlatz
    case fertig
}

/// Ein iPhone, das Stücke für den Film hat.
struct SichernGeraet: Identifiable, Hashable {
    let kamera: KameraBuchstabe
    /// Das ist dieses iPhone: seine Stücke liegen schon hier.
    let hier: Bool
    let stuecke: Int
    var geholt: Int

    var id: String { kamera.rawValue }
    var fertig: Bool { hier || geholt >= stuecke }
}

/// Alles, was die Seite zeigt (Platzhalter bis SC3).
struct FilmSichernLage: Hashable {
    var stand: FilmSichernStand
    var dauerMs: Int
    var geraete: [SichernGeraet]
    /// Platz in Zehntel-GB.
    var braucht: Int
    var frei: Int
    var mb: Int
    /// Beim Laufen: 0 = Stücke holen, 1 = Film bauen, 2 = in Fotos legen.
    var schritt: Int

    var dauer: String { DauerText.uhr(ms: dauerMs) }
    var holen: [SichernGeraet] { geraete.filter { !$0.hier } }
    var alleStuecke: Int { holen.reduce(0) { $0 + $1.stuecke } }
    var geholt: Int { holen.reduce(0) { $0 + $1.geholt } }
    /// Das iPhone, von dem gerade geholt wird (das erste, das noch nicht fertig ist).
    var aktuell: KameraBuchstabe? { holen.first { !$0.fertig }?.kamera }

    /// „Kamera B · 2 von 4 Stücken · läuft“.
    func zeile(_ g: SichernGeraet) -> String {
        if g.hier { return FilmSichernText.stueckeZahl(g.stuecke) + " \u{00B7} " + FilmSichernText.liegtHier }
        if case .nichtErreichbar(let kamera) = stand, kamera == g.kamera { return FilmSichernText.nichtErreichbar }
        switch stand {
        case .bereit:
            return FilmSichernText.stueckeZahl(g.stuecke) + " \u{00B7} " + FilmSichernText.bereit
        case .fertig:
            return FilmSichernText.stueckeVon(g.stuecke, g.stuecke) + " \u{00B7} " + FilmSichernText.fertig
        default:
            let wort: String
            if g.fertig {
                wort = FilmSichernText.fertig
            } else if stand == .laeuft, aktuell == g.kamera {
                wort = FilmSichernText.laeuft
            } else {
                wort = FilmSichernText.wartet
            }
            return FilmSichernText.stueckeVon(g.geholt, g.stuecke) + " \u{00B7} " + wort
        }
    }
}

struct FilmSichernSeite: View {
    @Environment(\.dismiss) private var schliessen
    @Environment(\.openURL) private var oeffneAdresse
    let videoId: Kennung
    @State private var lage: FilmSichernLage

    init(videoId: Kennung, lage: FilmSichernLage? = nil) {
        self.videoId = videoId
        _lage = State(initialValue: lage ?? FilmSichernBeispiel.lage(.bereit))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.box) {
                kopf
                schritte
                geraete
                platz
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { knoepfe }
        .background(Farbe.hintergrund.wert)
        .navigationTitle(FilmSichernText.titel)
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Kopf: was gerade wichtig ist

    @ViewBuilder
    private var kopf: some View {
        switch lage.stand {
        case .bereit:
            EmptyView()
        case .laeuft:
            Nebentext(FilmSichernText.beieinander)
                .accessibilityIdentifier(Bedienkennung.filmSichern("hinweis"))
        case .unterbrochen:
            meldung(FilmSichernText.unterbrochen(lage.geholt, lage.alleStuecke), FilmSichernText.geholtesBleibt, warnung: false)
        case .nichtErreichbar(let kamera):
            meldung(FilmSichernText.nichtErreichbarSatz(kamera), FilmSichernText.nichtErreichbarTun, warnung: true)
        case .zuWenigPlatz:
            meldung(FilmSichernText.zuWenigPlatz(fehlt: lage.braucht - lage.frei), FilmSichernText.zuWenigPlatzTun, warnung: true)
        case .fertig:
            Karte {
                Zeile(FilmSichernText.fertigSatz, vorne: {
                    zeichen("checkmark.circle.fill", farbe: Farbe.akzent.wert)
                }, unten: {
                    Nebentext(FilmSichernText.fertigZeile(dauer: lage.dauer, mb: lage.mb))
                })
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(Bedienkennung.filmSichern("fertig"))
        }
    }

    private func meldung(_ satz: String, _ tun: String, warnung: Bool) -> some View {
        Karte {
            KartenBlock {
                if warnung {
                    WarnZeile(satz)
                } else {
                    Text(satz)
                        .font(Schrift.zeilenTitel.font)
                        .foregroundStyle(Farbe.text.wert)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Nebentext(tun)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(Bedienkennung.filmSichern("meldung"))
    }

    // MARK: Drei Schritte

    private var schritte: some View {
        Karte {
            schrittZeile(0, FilmSichernText.schrittHolen, FilmSichernText.holenZeile(stuecke: lage.alleStuecke, geraete: lage.holen.count))
            schrittZeile(1, FilmSichernText.schrittBauen, FilmSichernText.bauenZeile(dauer: lage.dauer))
            schrittZeile(2, FilmSichernText.schrittFotos, FilmSichernText.fotosZeile)
        }
        .accessibilityIdentifier(Bedienkennung.filmSichern("schritte"))
    }

    private func schrittZeile(_ nummer: Int, _ titel: String, _ unten: String) -> some View {
        Zeile(titel, vorne: {
            schrittZeichen(nummer)
        }, unten: {
            Nebentext(unten)
        })
        .accessibilityElement(children: .combine)
    }

    /// Vor dem Start die Nummer; beim Laufen ✓ für Erledigtes, der Ladekreis für den Schritt jetzt; bei einer Störung das Dreieck.
    @ViewBuilder
    private func schrittZeichen(_ nummer: Int) -> some View {
        switch lage.stand {
        case .bereit:
            zeichen(String(nummer + 1) + ".circle", farbe: Farbe.nebentext.wert)
        case .fertig:
            zeichen("checkmark.circle.fill", farbe: Farbe.akzent.wert)
        case .laeuft:
            if nummer < lage.schritt {
                zeichen("checkmark.circle.fill", farbe: Farbe.akzent.wert)
            } else if nummer == lage.schritt {
                ProgressView()
                    .tint(Farbe.nebentext.wert)
                    .frame(width: Mass.tippMin)
            } else {
                zeichen("circle", farbe: Farbe.nebentext.wert)
            }
        case .unterbrochen:
            zeichen(nummer == lage.schritt ? "pause.circle" : (nummer < lage.schritt ? "checkmark.circle.fill" : "circle"),
                    farbe: nummer < lage.schritt ? Farbe.akzent.wert : Farbe.nebentext.wert)
        case .nichtErreichbar, .zuWenigPlatz:
            if nummer == lage.schritt {
                zeichen("exclamationmark.triangle.fill", farbe: Farbe.orange.wert)
            } else {
                zeichen(nummer < lage.schritt ? "checkmark.circle.fill" : "circle",
                        farbe: nummer < lage.schritt ? Farbe.akzent.wert : Farbe.nebentext.wert)
            }
        }
    }

    private func zeichen(_ symbol: String, farbe: Color) -> some View {
        Image(systemName: symbol)
            .font(Schrift.symbol.font)
            .foregroundStyle(farbe)
            .frame(width: Mass.tippMin)
            .accessibilityHidden(true)
    }

    // MARK: Je iPhone

    private var geraete: some View {
        Karte(FilmSichernText.geraete) {
            ForEach(lage.geraete) { g in
                Zeile(FilmSichernText.geraetName(g.kamera, hier: g.hier), vorne: {
                    zeichen(g.hier ? "iphone" : "iphone.radiowaves.left.and.right", farbe: Farbe.text.wert)
                }, unten: {
                    Nebentext(lage.zeile(g))
                    if !g.hier, lage.stand != .bereit {
                        balken(g)
                    }
                })
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(Bedienkennung.filmSichern("geraet_" + g.kamera.rawValue))
            }
        }
    }

    /// Ein Balken je Stück: geholt in Akzent, der Rest in der ruhigen Füllung (wie der Takt-Balken).
    private func balken(_ g: SichernGeraet) -> some View {
        HStack(spacing: Abstand.klein) {
            ForEach(0..<max(g.stuecke, 1), id: \.self) { stelle in
                RoundedRectangle(cornerRadius: Radius.taktBalken, style: .continuous)
                    .fill(stelle < g.geholt ? Farbe.akzent.wert : Farbe.fuellung.wert)
                    .frame(height: Mass.taktBalken)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    // MARK: Platz

    @ViewBuilder
    private var platz: some View {
        if lage.stand != .fertig {
            Karte(FilmSichernText.platz) {
                Zeile(FilmSichernText.platzZeile(braucht: lage.braucht, frei: lage.frei), vorne: {
                    zeichen(
                        lage.frei >= lage.braucht ? "internaldrive" : "exclamationmark.triangle.fill",
                        farbe: lage.frei >= lage.braucht ? Farbe.text.wert : Farbe.orange.wert)
                })
                .accessibilityElement(children: .combine)
            }
            .accessibilityIdentifier(Bedienkennung.filmSichern("platz"))
        }
    }

    // MARK: Knöpfe unten

    private var knoepfe: some View {
        FussLeiste {
            HStack(spacing: Abstand.mittel) {
                switch lage.stand {
                case .bereit:
                    Knopf(FilmSichernText.starten, symbol: "square.and.arrow.down") { setze(.laeuft) }
                        .accessibilityIdentifier(Bedienkennung.filmSichern("starten"))
                case .laeuft:
                    Knopf(FilmSichernText.abbrechen, art: .neben) { setze(.unterbrochen) }
                        .accessibilityIdentifier(Bedienkennung.filmSichern("abbrechen"))
                case .unterbrochen:
                    Knopf(FilmSichernText.abbrechen, art: .neben, kompakt: true) { schliessen() }
                        .accessibilityIdentifier(Bedienkennung.filmSichern("abbrechen"))
                    Knopf(FilmSichernText.weitermachen, kompakt: true) { setze(.laeuft) }
                        .accessibilityIdentifier(Bedienkennung.filmSichern("weitermachen"))
                case .nichtErreichbar, .zuWenigPlatz:
                    Knopf(FilmSichernText.abbrechen, art: .neben, kompakt: true) { schliessen() }
                        .accessibilityIdentifier(Bedienkennung.filmSichern("abbrechen"))
                    Knopf(FilmSichernText.nochmal, kompakt: true) { setze(.laeuft) }
                        .accessibilityIdentifier(Bedienkennung.filmSichern("nochmal"))
                case .fertig:
                    Knopf(FilmSichernText.zurueck, art: .neben, kompakt: true) { schliessen() }
                        .accessibilityIdentifier(Bedienkennung.filmSichern("zurueck"))
                    Knopf(FilmSichernText.inFotos, symbol: "photo.on.rectangle", kompakt: true) {
                        if let adresse = URL(string: FilmSichernText.fotosAdresse) { oeffneAdresse(adresse) }
                    }
                    .accessibilityIdentifier(Bedienkennung.filmSichern("fotos"))
                }
            }
        }
    }

    private func setze(_ stand: FilmSichernStand) {
        Bewegung.mit(.wechsel) { lage.stand = stand }
    }
}

/// Erfundene Zahlen für Katalog und Bilder (und bis SC3 für die Seite): das Video „Der Tisch“, Kamera D ist dieses iPhone,
/// Kamera B hat vier Stücke.
enum FilmSichernBeispiel {
    static func lage(_ stand: FilmSichernStand) -> FilmSichernLage {
        let geholt: Int
        let schritt: Int
        switch stand {
        case .bereit, .zuWenigPlatz: geholt = 0; schritt = 0
        case .laeuft, .unterbrochen, .nichtErreichbar: geholt = 2; schritt = 0
        case .fertig: geholt = 4; schritt = 3
        }
        return FilmSichernLage(
            stand: stand,
            dauerMs: SchnittBeispiel.modell().dauerMs,
            geraete: [
                SichernGeraet(kamera: .d, hier: true, stuecke: 4, geholt: 0),
                SichernGeraet(kamera: .b, hier: false, stuecke: 4, geholt: geholt),
            ],
            braucht: 12,
            frei: stand == .zuWenigPlatz ? 7 : 184,
            mb: 1180,
            schritt: schritt)
    }
}
