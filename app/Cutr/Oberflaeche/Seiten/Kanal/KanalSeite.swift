import SwiftUI
import DrehKern

/// Anfangs-Zustand des Tabs Kanal, für die Bilder: ans Ende gescrollt.
struct KanalAnfang: Equatable, Sendable {
    var unten: Bool

    init(unten: Bool = false) {
        self.unten = unten
    }
}

/// Kanal (Version 7): Der Kopf sieht aus wie auf der Plattform (`KanalKopfAnsicht`). Oben „Gesamt“ und die Plattformen, die der Kanal hat (nur die, die verbunden sind oder Posts haben).
/// Der Tab zeigt, was gepostet ist: die Videos, die online sind, als Raster mit Vorschau, Titel und Aufrufen – „Gesamt“ über alle
/// Plattformen, sonst die der gewählten Plattform. Darüber das Profil (Kreis, Name, Follower); „Gesamt“ hat unten je Plattform eine
/// Zeile, eine einzelne Plattform eine Zeile „Konto öffnen“: Beide öffnen das echte Konto, wenn die Verbindung eine https-Adresse
/// hat. Einen Rhythmus gibt es hier nicht (er steht auf Dashboard und Dreh). Der Kanal wird über die Pille oben gewechselt.
/// Die Seite rechnet nichts: Plattformen, Reihenfolge, Aufrufe und Texte kommen aus dem Kern (`PlattformArt.angeboten`,
/// `Verlauf`, `ZahlenText`).
struct KanalSeite: View {
    @Environment(AppZustand.self) private var zustand
    @Environment(\.openURL) private var oeffneAdresse
    private let unten: Bool
    private let oeffne: (Ziel) -> Void

    /// - Parameters:
    ///   - oeffne: geht tiefer (Seite von rechts).
    init(anfang: KanalAnfang = KanalAnfang(), oeffne: @escaping (Ziel) -> Void) {
        self.unten = anfang.unten
        self.oeffne = oeffne
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.rand) {
                if zustand.gewaehlterKanal == nil {
                    Eingang("Kanal anlegen", kennung: Bedienkennung.kanalNeu) {
                        zustand.zeigeAnlegen(.kanal)
                    }
                } else {
                    wahl
                    if zustand.kanalZeigtGesamt {
                        gesamt
                    } else {
                        profil
                        videos(fuer: zustand.kanalPlattform)
                    }
                    aendernKarte
                }
            }
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .defaultScrollAnchor(unten ? .bottom : nil)
    }

    // MARK: - Ändern (Auftrag E09)

    /// „Kanal ändern“ öffnet das Blatt (Name, Sprache der Videos).
    @ViewBuilder
    private var aendernKarte: some View {
        if let kanal = zustand.gewaehlterKanal {
            Karte {
                Taste(haptik: .leicht, stil: .zeile, aktion: { zustand.zeigeAendern(.kanalAendern(kanal.id)) }) {
                    Zeile("Kanal ändern", hinten: {
                        ZeilenPfeil()
                    })
                }
                .accessibilityIdentifier(Bedienkennung.kanalAendern)
            }
        }
    }

    // MARK: - Plattform

    @ViewBuilder
    private var wahl: some View {
        let arten = zustand.kanalArten
        // Mit nur einer Plattform gäbe es nichts zu wählen.
        if arten.count > 1 {
            KanalPlattformWahl(
                arten: arten,
                gewaehlt: zustand.kanalZeigtGesamt ? nil : zustand.kanalPlattform,
                waehleGesamt: { zustand.waehleKanalGesamt() },
                waehle: { zustand.waehle(kanalPlattform: $0) })
        }
    }

    // MARK: - Profil

    /// Der Kopf im Stil der Plattform (Kern: `KanalKopf`), darunter – wenn es ein echtes Konto gibt – der Link dorthin.
    private var profil: some View {
        VStack(alignment: .leading, spacing: Abstand.rand) {
            KanalKopfAnsicht(kopf: zustand.kanalKopf(fuer: zustand.kanalPlattform), art: zustand.kanalPlattform)
            if let art = zustand.kanalPlattform, let adresse = zustand.kontoAdresse(fuer: art) {
                kontoZeile(art: art, adresse: adresse, text: zustand.kanalKopf(fuer: art).linkText)
            }
        }
    }

    /// Der Link in der Bio: zeigt die Adresse des Kontos und öffnet das echte Konto des Kanals auf der Plattform.
    private func kontoZeile(art: PlattformArt, adresse: URL, text: String?) -> some View {
        Taste(haptik: .leicht, stil: .zeile, aktion: { oeffneAdresse(adresse) }) {
            Zeile(
                text ?? "Konto auf \(art.name) öffnen",
                hinten: {
                    Image(systemName: "arrow.up.right")
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .accessibilityHidden(true)
                })
        }
        .accessibilityLabel("Konto auf \(art.name) öffnen")
        .accessibilityIdentifier(Bedienkennung.kanalKonto(art.rawValue))
    }

    // MARK: - Gesamt

    /// Der Kanal über alle Plattformen: Follower, die Videos, die online sind, und je Plattform eine Zeile mit dem Konto.
    @ViewBuilder
    private var gesamt: some View {
        gesamtProfil
        videos(fuer: nil)
        gesamtPlattformen
    }

    private var gesamtProfil: some View {
        KanalKopfAnsicht(kopf: zustand.kanalKopf(fuer: nil), art: nil)
            .accessibilityIdentifier(Bedienkennung.kanalGesamtProfil)
    }

    /// Je Plattform eine Zeile mit den Followern; hat die Verbindung eine Adresse, öffnet die Zeile das echte Konto.
    private var gesamtPlattformen: some View {
        Karte("Plattformen") {
            ForEach(zustand.kanalArten, id: \.self) { art in
                if let adresse = zustand.kontoAdresse(fuer: art) {
                    Taste(haptik: .leicht, stil: .zeile, aktion: { oeffneAdresse(adresse) }) {
                        plattformZeile(art, mitLink: true)
                    }
                    .accessibilityIdentifier(Bedienkennung.kanalKonto(art.rawValue))
                } else {
                    plattformZeile(art, mitLink: false)
                }
            }
        }
    }

    private func plattformZeile(_ art: PlattformArt, mitLink: Bool) -> some View {
        Zeile(
            art.name,
            vorne: {
                PlattformZeichen(art: art, groesse: Mass.plattformKlein + Abstand.klein, farbe: Farbe.text.wert)
                    .frame(width: Mass.stempel)
            },
            unten: { Nebentext(zustand.followerText(fuer: art) + " Follower") },
            hinten: {
                if mitLink {
                    Image(systemName: "arrow.up.right")
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .accessibilityHidden(true)
                }
            })
    }

    // MARK: - Videos

    /// Die Videos, die online sind (D8): YouTube wie in der YouTube-App als Liste (kleines Bild 16:9 links, rechts Titel, Aufrufe und
    /// Alter), Instagram, TikTok und Pinterest als Raster mit 3 Spalten und hohen Bildern, „Gesamt“ als Raster quer. Wie sie stehen,
    /// sagt der Kern (`KanalKopfBau.videoAnsicht`). Ohne Video steht der Eingang zum ersten.
    @ViewBuilder
    private func videos(fuer art: PlattformArt?) -> some View {
        let eintraege = zustand.onlineEintraege(fuer: art)
        let ansicht = KanalKopfBau.videoAnsicht(art)
        if eintraege.isEmpty {
            Eingang("Neues Video", kennung: Bedienkennung.neuesVideoImKanal) {
                zustand.zeigeAnlegen(.video(formatId: nil))
            }
        } else if ansicht == .liste {
            Karte {
                ForEach(eintraege, id: \.video.id) { eintrag in
                    KanalVideoZeile(
                        video: eintrag.video, aufrufe: zustand.aufrufeText(zu: eintrag.video),
                        alter: zustand.alterText(zu: eintrag), oeffne: { oeffne(.video(eintrag.video.id)) })
                }
            }
            .accessibilityIdentifier(Bedienkennung.kanalTab("videos"))
        } else {
            FeldRaster(
                felder: eintraege.map { feld($0, quer: ansicht == .rasterQuer, kompakt: ansicht == .rasterHoch) },
                spalten: ansicht.spalten,
                abstand: ansicht == .rasterHoch ? Abstand.mittel : Abstand.rand)
                .accessibilityIdentifier(Bedienkennung.kanalTab("videos"))
        }
    }

    private func feld(_ eintrag: VerlaufEintrag, quer: Bool, kompakt: Bool) -> AnyView {
        let aufrufe = zustand.aufrufeText(zu: eintrag.video)
        return AnyView(
            VideoFeldAnsicht(
                video: eintrag.video,
                stand: .online,
                seitenverhaeltnis: quer ? Mass.rasterQuer : Mass.rasterHoch,
                // Im 3er-Raster zeigt das Bild die Aufrufe selbst (wie Instagram); darunter stünde kein Platz für Titel.
                mitTitel: !kompakt,
                angabe: aufrufe,
                oeffne: { oeffne(.video(eintrag.video.id)) }))
    }
}

/// Eine Zeile wie in der YouTube-App (D8): links das kleine Bild im echten Seitenverhältnis (16:9 ist die Fläche), rechts der Titel,
/// darunter „3,2k Aufrufe · vor 3 Tagen“ und das Zeichen fürs Bildformat. Antippen öffnet die Seite des Videos.
struct KanalVideoZeile: View {
    @Environment(AppZustand.self) private var zustand
    let video: Video
    let aufrufe: String
    let alter: String
    let oeffne: () -> Void

    var body: some View {
        Taste(haptik: .leicht, stil: .zeile, aktion: oeffne) {
            HStack(alignment: .top, spacing: Abstand.normal) {
                Color.clear
                    .aspectRatio(Mass.rasterQuer, contentMode: .fit)
                    .frame(width: Mass.kanalZeilenBild)
                    .overlay {
                        TitelBild(
                            farbe: zustand.formatFarbe(video.formatId), bildformat: video.art.bildformat, radius: Radius.kachelBild)
                    }
                VStack(alignment: .leading, spacing: Abstand.winzig) {
                    Text(video.titel)
                        .font(Schrift.zeilenTitel.font)
                        .foregroundStyle(Farbe.text.wert)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Nebentext(aufrufe + " · " + alter)
                    BildformatZeichen(bildformat: video.art.bildformat)
                }
                Spacer(minLength: 0)
            }
            // D9, Grundregel 3: Bild und Text halten Abstand zum Rand und zum Eckradius der Karte (früher klebte das Bild links).
            .padding(Abstand.normal)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(video.titel + ", " + aufrufe + ", " + alter)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(Bedienkennung.video(kennung: video.id.text))
    }
}

extension Mass {
    /// Breite des kleinen Bilds in der Video-Zeile des Kanals (YouTube-Liste).
    static let kanalZeilenBild: CGFloat = 132
}
