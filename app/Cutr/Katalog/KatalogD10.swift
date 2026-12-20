import SwiftUI
import DrehKern

/// Katalog-Einträge der ganzen App aus Auftrag D10: weiche Kante (Bild-Test des Bausteins), Pop-up aus der Pille, Tabs mitten
/// im Gleiten. Die Seiten selbst stehen in ihren eigenen Katalog-Dateien.
enum KatalogD10 {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("baukasten_weiche_kante_dunkel", seite: "Baukasten", zustand: "Weiche Kante: Liste oben und unten, Reihe links und rechts; der Inhalt blendet in den Hintergrund aus, nie heller", modus: .dunkel) {
                BaukastenWeicheKante()
            },
            eintrag("baukasten_weiche_kante_hell", seite: "Baukasten", zustand: "Weiche Kante, hell", modus: .hell) {
                BaukastenWeicheKante()
            },
            eintrag("baukasten_pille_popup_dunkel", seite: "Baukasten", zustand: "Pop-up aus der Pille offen: Hintergrund unscharf und abgedunkelt", modus: .dunkel) {
                BaukastenPillePopup(offen: true)
            },
            eintrag("baukasten_pille_zu_dunkel", seite: "Baukasten", zustand: "dieselbe Pille zu (Ausgang des Pop-ups)", modus: .dunkel) {
                BaukastenPillePopup(offen: false)
            },
            eintrag("geruest_gleiten", seite: "Gerüst", zustand: "Tab-Wechsel mitten im Gleiten: Dashboard zur Hälfte nach links, Archiv kommt von rechts", modus: .dunkel) {
                Geruest(ort: .dashboard, gleiten: 0.5)
            },
            eintrag("geruest_gleiten_dreh", seite: "Gerüst", zustand: "Tab-Wechsel mitten im Gleiten: Archiv zu Dreh, ein Drittel des Wegs", modus: .dunkel) {
                Geruest(ort: .videos, gleiten: 0.33)
            },
        ]
    }

    @MainActor
    private static func eintrag<Seite: View>(
        _ name: String,
        seite: String,
        zustand: String,
        modus: KatalogEintrag.Modus,
        @ViewBuilder baue: @escaping @MainActor () -> Seite
    ) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: seite, zustand: zustand, modus: modus) {
            AnyView(baue().environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
        }
    }
}

/// Bild-Test der weichen Kante (`weicheKanten`): eine Liste, oben und unten abgeschnitten, und eine wischbare Reihe, links und
/// rechts abgeschnitten. Auf dem Bild muss der Inhalt zum Rand hin in den Hintergrund auslaufen und darf nirgends heller werden
/// als der Hintergrund (der Fehler bis D9: ein heller Schleier aus Material).
struct BaukastenWeicheKante: View {
    private let zeilen = (1...14).map { "Zeile " + String($0) + " · der Text läuft am Rand weich aus" }
    private let kacheln = (1...8).map { "Ring " + String($0) }

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.bereich) {
            Karte {
                ScrollView {
                    VStack(alignment: .leading, spacing: Abstand.normal) {
                        ForEach(zeilen, id: \.self) { zeile in
                            Text(zeile)
                                .font(Schrift.text.font)
                                .foregroundStyle(Farbe.text.wert)
                        }
                    }
                    .padding(.vertical, Mass.weicheKante)
                    .padding(.horizontal, Abstand.rand)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .defaultScrollAnchor(.center)
                .frame(height: Mass.weicheKanteMusterHoehe)
                .weicheKanten(.vertical)
            }
            ScrollView(.horizontal) {
                HStack(spacing: Abstand.normal) {
                    ForEach(kacheln, id: \.self) { kachel in
                        Text(kachel)
                            .font(Schrift.zeilenTitel.font)
                            .foregroundStyle(Farbe.text.wert)
                            .frame(width: Mass.formatWahlBild.width, height: Mass.formatWahlBild.width)
                            .background(Farbe.fuellung.wert, in: RoundedRectangle(cornerRadius: Radius.kachelBild, style: .continuous))
                    }
                }
                .padding(.horizontal, Mass.weicheKante)
            }
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(.center)
            .weicheKanten()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Abstand.seite)
        .padding(.top, Abstand.bereich)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Farbe.hintergrund.wert)
    }
}

/// Bild-Test des Pop-ups aus der Pille: eine Reihe mit der Pille, darunter Inhalt. Offen deckt das Pop-up die Seite;
/// sie ist unscharf und abgedunkelt.
struct BaukastenPillePopup: View {
    @State private var offen: Bool
    @Namespace private var raum
    private let orte = ["Alle Orte", "Küche", "Büro", "Draußen"]

    init(offen: Bool) {
        _offen = State(initialValue: offen)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            HStack(spacing: Abstand.mittel) {
                Text("Clips")
                    .font(Schrift.abschnitt.font)
                    .foregroundStyle(Farbe.text.wert)
                Spacer(minLength: Abstand.mittel)
                PopupPille(
                    offen: $offen, raum: raum, kennung: Bedienkennung.popupPille("muster"), vorlesen: "Ort wählen, Alle Orte"
                ) {
                    HStack(spacing: Abstand.klein) {
                        Text("Alle Orte")
                        Image(systemName: "chevron.down")
                    }
                }
            }
            ForEach(1...6, id: \.self) { nummer in
                Karte {
                    Text("Clip " + String(nummer))
                        .font(Schrift.text.font)
                        .foregroundStyle(Farbe.text.wert)
                        .padding(Abstand.rand)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Abstand.seite)
        .padding(.top, Abstand.bereich)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Farbe.hintergrund.wert)
        .pillenPopup(offen: $offen, titel: "Ort", raum: raum, kennung: Bedienkennung.popupPille("muster")) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(orte, id: \.self) { ort in
                    Text(ort)
                        .font(Schrift.text.font)
                        .foregroundStyle(Farbe.text.wert)
                        .frame(maxWidth: .infinity, minHeight: Mass.tippMin, alignment: .leading)
                }
            }
        }
    }
}

extension Mass {
    /// Höhe der Liste im Bild-Test der weichen Kante.
    static let weicheKanteMusterHoehe: CGFloat = 220
}
