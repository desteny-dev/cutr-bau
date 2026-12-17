import SwiftUI
import DrehKern

// Die vier Fassungen der Video-Zeile, die mehrere Seiten brauchen. Welche Angaben unter dem Titel stehen,
// steht nur hier; die Werte selbst kommen aus dem Kern.

extension VideoZeile {
    /// Die Plattformen, auf denen ein Video online ist, in der festen Reihenfolge YouTube, Instagram, TikTok, Pinterest.
    static func plattformen(von video: Video) -> [Plattform] {
        let dabei = Set(video.posts.map(\.plattform))
        return Plattform.allCases.filter { dabei.contains($0) }
    }

    /// Zeile eines Videos, das online ist (Verlauf, „Zuletzt online“): „Mi 08:30“ und die Zeichen der Plattformen.
    init(verlauf eintrag: VerlaufEintrag, zustand: AppZustand, oeffne: @escaping () -> Void) {
        self.init(
            video: eintrag.video,
            stand: .online,
            plakette: zustand.plakette(von: eintrag.video),
            angaben: [Zahlen.zeitText(eintrag.zeit, jetzt: zustand.jetzt)],
            plattformen: VideoZeile.plattformen(von: eintrag.video),
            oeffne: oeffne
        )
    }

    /// Zeile eines Videos im Ordner (Seite Videos und Format-Seite): der Stand als Wort („Geplant“, „Im Schnitt“, „Fertig“,
    /// „Wartet“, „Online“), bei Videos, die online sind, dazu die Zeichen der Plattformen.
    init(ordner eintrag: OrdnerEintrag, zustand: AppZustand, oeffne: @escaping () -> Void) {
        let stand = zustand.bildStand(von: eintrag.video)
        self.init(
            video: eintrag.video,
            stand: stand,
            plakette: zustand.plakette(von: eintrag.video),
            angaben: [stand.kurzWort],
            plattformen: VideoZeile.plattformen(von: eintrag.video),
            oeffne: oeffne
        )
    }

    /// Zeile eines Videos, das noch nicht online ist („Als Nächstes“): „Morgen · Online eintragen“.
    init(naechstes eintrag: NaechstesVideo, zustand: AppZustand, oeffne: @escaping () -> Void) {
        var angaben: [String] = []
        if let termin = eintrag.terminText {
            angaben.append(termin)
        }
        angaben.append(eintrag.schritt.titel)
        self.init(
            video: eintrag.video,
            stand: zustand.bildStand(von: eintrag.video),
            plakette: zustand.plakette(von: eintrag.video),
            angaben: angaben,
            oeffne: oeffne
        )
    }

    /// Zeile eines Videos in der Vorschau des Dashboards: bei einem, das noch kommt, „Morgen · Geplant“; bei einem, das schon
    /// online ist, „Mi 08:30“ und die Zeichen der Plattformen.
    init(vorschau eintrag: VorschauEintrag, zustand: AppZustand, oeffne: @escaping () -> Void) {
        let stand = zustand.bildStand(von: eintrag.video)
        var angaben: [String] = []
        if eintrag.kommt {
            if let termin = eintrag.terminText {
                angaben.append(termin)
            }
            angaben.append(stand.kurzWort)
        } else if let zeit = eintrag.zeit {
            angaben.append(Zahlen.zeitText(zeit, jetzt: zustand.jetzt))
        }
        self.init(
            video: eintrag.video,
            stand: stand,
            plakette: zustand.plakette(von: eintrag.video),
            angaben: angaben,
            plattformen: eintrag.kommt ? [] : VideoZeile.plattformen(von: eintrag.video),
            oeffne: oeffne
        )
    }
}
