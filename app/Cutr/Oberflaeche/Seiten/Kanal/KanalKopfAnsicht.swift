import SwiftUI
import DrehKern

/// Der Kopf des Tabs Kanal im Stil der Plattform (Auftrag D6 Punkt 5): So sieht man ihn, wenn man auf dem Kanal ist.
/// YouTube („breit“): Kopfbild, Profilkreis, Name, Handle, Abonnenten und Videos, Bio. Instagram, TikTok, Pinterest („profil“):
/// großer Kreis, daneben die Zahlen, darunter Name, Bio. Der Link zum echten Konto steht darunter (`link`), wenn es ihn gibt.
/// Die Ansicht rechnet nichts: Alle Texte und Zahlen kommen aus `KanalKopf` (Kern).
struct KanalKopfAnsicht: View {
    @Environment(AppZustand.self) private var zustand
    let kopf: KanalKopf
    /// Die Plattform des Kopfes; nil = „Gesamt“ (ohne Zeichen im Kopfbild).
    let art: PlattformArt?

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            if kopf.art == .breit {
                kopfbild
            }
            HStack(alignment: .center, spacing: Abstand.rand) {
                kreis
                if kopf.art == .profil {
                    zahlenReihe
                } else {
                    namenBlock
                }
            }
            if kopf.art == .profil {
                namenBlock
            }
            if let bio = kopf.bio {
                Text(bio)
                    .font(Schrift.text.font)
                    .foregroundStyle(Farbe.text.wert)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// Das Kopfbild der Plattform, solange es keins gibt: eine Fläche mit dem Zeichen der Plattform.
    private var kopfbild: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.kachelBild, style: .continuous)
                .fill(Farbe.vorschau.wert)
            if let art {
                PlattformZeichen(art: art, groesse: Mass.plattformGross, farbe: Farbe.vorschauFigur.wert)
            }
        }
        .frame(height: Mass.kanalKopfbild)
        .accessibilityHidden(true)
    }

    private var kreis: some View {
        Text(zustand.kanalBuchstabe)
            .font(Schrift.zahlGross.font)
            .foregroundStyle(Farbe.aufAkzent.wert)
            .frame(width: Mass.kanalKreisGross, height: Mass.kanalKreisGross)
            .background(Farbe.akzent.wert, in: Circle())
            .accessibilityHidden(true)
    }

    /// Name, darunter Handle und (bei „breit“) die Zahlen in einer Zeile.
    private var namenBlock: some View {
        VStack(alignment: .leading, spacing: Abstand.winzig) {
            Text(kopf.name)
                .font(Schrift.abschnitt.font)
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
            if let handle = kopf.handle {
                Nebentext(handle)
            }
            if kopf.art == .breit {
                Nebentext(kopf.zahlen.map(\.satz).joined(separator: " · "))
            }
        }
    }

    /// Die Zahlen nebeneinander: der Wert fett, darunter die Beschriftung.
    private var zahlenReihe: some View {
        HStack(spacing: 0) {
            ForEach(Array(kopf.zahlen.enumerated()), id: \.offset) { _, zahl in
                VStack(spacing: Abstand.winzig) {
                    Text(zahl.wert)
                        .font(Schrift.abschnitt.font.weight(.semibold))
                        .foregroundStyle(Farbe.text.wert)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(zahl.beschriftung)
                        .font(Schrift.nebentext.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}
