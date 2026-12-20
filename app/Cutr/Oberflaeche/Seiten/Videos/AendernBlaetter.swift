import SwiftUI
import DrehKern

// Auftrag E09: Die Blätter zum Ändern von Kanal, Format und Video. Sie sind vorausgefüllt mit dem, was jetzt gilt.
// „Speichern“ schickt nur, was sich geändert hat (Regeln, Auswahl und Sätze: `Bearbeiten` im Kern). Gilt die Eingabe nicht,
// stehen die Sätze des Kerns unter den Karten und die Eingabe bleibt. Hat jemand anderes (zum Beispiel Claude) dasselbe Feld
// inzwischen geändert, steht auf Videos und Dashboard ein Satz dazu (`AbgelehntHinweis`).

/// Ein Platz in einer Chip-Reihe: der Wert, das Wort darauf, was VoiceOver sagt, und die Kennung für die Vorführung.
private struct ChipPlatz<Wert: Hashable>: Identifiable {
    let wert: Wert
    let titel: String
    let vorlesen: String
    let kennung: String

    var id: Wert { wert }
}

/// Eine Reihe Chips zum Wischen (Takt-Anzahl, Länge): ein Chip je Wert, der gewählte ist gefüllt.
private struct ChipReihe<Wert: Hashable>: View {
    let plaetze: [ChipPlatz<Wert>]
    @Binding var gewaehlt: Wert

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Abstand.mittel) {
                ForEach(plaetze) { platz in
                    Chip(platz.titel, gewaehlt: platz.wert == gewaehlt) { gewaehlt = platz.wert }
                        .accessibilityLabel(platz.vorlesen)
                        .accessibilityIdentifier(platz.kennung)
                }
            }
        }
        .scrollClipDisabled()
    }
}

// MARK: - Kanal ändern

/// Blatt „Kanal ändern“: Name und Sprache der Videos.
struct KanalAendernBlatt: View {
    @Environment(AppZustand.self) private var zustand
    private let kanal: Kanal
    @State private var eingabe: KanalEingabe
    @State private var saetze: [String]
    @State private var laeuft = false

    /// `anfangSaetze`: Sätze, die schon beim Erscheinen dastehen (für den Katalog: der Zustand „Eingabe gilt nicht“).
    init(kanal: Kanal, anfangEingabe: KanalEingabe? = nil, anfangSaetze: [String] = []) {
        self.kanal = kanal
        _eingabe = State(initialValue: anfangEingabe ?? Bearbeiten.eingabe(kanal: kanal))
        _saetze = State(initialValue: anfangSaetze)
    }

    var body: some View {
        AnlegeRumpf(
            saetze: saetze, knopfTitel: "Speichern", knopfKennung: Bedienkennung.kanalAendernSpeichern,
            laeuft: laeuft, aktion: speichern
        ) {
            Karte("Name des Kanals") {
                Eingabefeld(
                    "Nathan", text: $eingabe.name, art: .name, vorlesen: "Name des Kanals",
                    kennung: Bedienkennung.kanalAendernName, abschicken: speichern)
            }
            Karte("Sprache der Videos") {
                KartenBlock {
                    Schalter(
                        plaetze: Bearbeiten.sprachen(aktuell: kanal.spracheVideos).map { sprache in
                            SchalterPlatz<String>(
                                sprache.name, wert: sprache.kuerzel,
                                kennung: Bedienkennung.kanalAendernSprache(sprache.kuerzel))
                        },
                        gewaehlt: $eingabe.sprache)
                }
            }
        }
    }

    private func speichern() {
        guard !laeuft else { return }
        laeuft = true
        Task {
            let ergebnis = await zustand.aendereKanal(kanal, eingabe: eingabe)
            laeuft = false
            switch ergebnis {
            case .gespeichert: zustand.anlegeBlatt = nil
            case .saetze(let neu): saetze = neu
            }
        }
    }
}

// MARK: - Format ändern

/// Blatt „Format ändern“: Name, Takt (Anzahl je Woche oder Monat), Länge und Hoch/Quer. Wo das Format steht, zeigen die Ringe im Dreh-Tab
/// sofort „x von <neue Anzahl>“.
struct FormatAendernBlatt: View {
    @Environment(AppZustand.self) private var zustand
    private let format: Format
    @State private var eingabe: FormatEingabe
    @State private var saetze: [String]
    @State private var laeuft = false

    init(format: Format, anfangEingabe: FormatEingabe? = nil, anfangSaetze: [String] = []) {
        self.format = format
        _eingabe = State(initialValue: anfangEingabe ?? Bearbeiten.eingabe(format: format))
        _saetze = State(initialValue: anfangSaetze)
    }

    var body: some View {
        AnlegeRumpf(
            saetze: saetze, knopfTitel: "Speichern", knopfKennung: Bedienkennung.formatAendernSpeichern,
            laeuft: laeuft, aktion: speichern
        ) {
            ScrollView {
                VStack(alignment: .leading, spacing: Abstand.normal) {
                    name
                    takt
                    laenge
                    bildformat
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var name: some View {
        Karte("Name des Formats") {
            Eingabefeld(
                "Wochenrückblick", text: $eingabe.name, art: .name, vorlesen: "Name des Formats",
                kennung: Bedienkennung.formatAendernName)
        }
    }

    private var takt: some View {
        Karte("Takt") {
            KartenBlock {
                Nebentext(Bearbeiten.taktText(eingabe.takt))
                ChipReihe(plaetze: taktPlaetze, gewaehlt: $eingabe.takt.anzahl)
                Schalter(
                    plaetze: Zeitraum.allCases.map { zeitraum in
                        SchalterPlatz<Zeitraum>(
                            "pro " + Bearbeiten.zeitraumWort(zeitraum), wert: zeitraum,
                            kennung: Bedienkennung.formatAendernZeitraum(zeitraum.rawValue))
                    },
                    gewaehlt: $eingabe.takt.zeitraum)
            }
        }
    }

    private var taktPlaetze: [ChipPlatz<Int>] {
        Bearbeiten.taktAnzahlen.map { anzahl in
            ChipPlatz(
                wert: anzahl, titel: String(anzahl),
                vorlesen: Bearbeiten.taktText(TaktZiel(anzahl: anzahl, zeitraum: eingabe.takt.zeitraum)),
                kennung: Bedienkennung.formatAendernTakt(anzahl))
        }
    }

    private var laengenPlaetze: [ChipPlatz<Int>] {
        Bearbeiten.laengenMinuten(aktuell: Bearbeiten.minuten(ms: format.vorlage.zielLaengeMs)).map { minuten in
            ChipPlatz(
                wert: minuten, titel: Bearbeiten.laengeText(minuten: minuten),
                vorlesen: Bearbeiten.laengeText(minuten: minuten), kennung: Bedienkennung.formatAendernLaenge(minuten))
        }
    }

    private var laenge: some View {
        Karte("Länge") {
            KartenBlock {
                ChipReihe(plaetze: laengenPlaetze, gewaehlt: $eingabe.laengeMinuten)
            }
        }
    }

    private var bildformat: some View {
        Karte("Bildformat") {
            KartenBlock {
                Schalter(
                    plaetze: Bearbeiten.bildformate(aktuell: format.vorlage.bildformat).map { form in
                        SchalterPlatz<Bildformat>(
                            BildformatForm.wort(form), wert: form,
                            kennung: Bedienkennung.formatAendernForm(form.rawValue))
                    },
                    gewaehlt: $eingabe.bildformat)
            }
        }
    }

    private func speichern() {
        guard !laeuft else { return }
        laeuft = true
        Task {
            let ergebnis = await zustand.aendereFormat(format, eingabe: eingabe)
            laeuft = false
            switch ergebnis {
            case .gespeichert: zustand.anlegeBlatt = nil
            case .saetze(let neu): saetze = neu
            }
        }
    }
}

// MARK: - Video ändern

/// Blatt „Video ändern“: Name, Termin (‹ früher, › später, „Kein Termin“) und Sprech-Art (Ablesen oder Frei).
struct VideoAendernBlatt: View {
    @Environment(AppZustand.self) private var zustand
    private let video: Video
    @State private var eingabe: VideoEingabe
    @State private var saetze: [String]
    @State private var laeuft = false

    init(video: Video, vorgabe: DrehTextModus, anfangEingabe: VideoEingabe? = nil, anfangSaetze: [String] = []) {
        self.video = video
        _eingabe = State(initialValue: anfangEingabe ?? Bearbeiten.eingabe(video: video, vorgabe: vorgabe))
        _saetze = State(initialValue: anfangSaetze)
    }

    var body: some View {
        AnlegeRumpf(
            saetze: saetze, knopfTitel: "Speichern", knopfKennung: Bedienkennung.videoAendernSpeichern,
            laeuft: laeuft, aktion: speichern
        ) {
            ScrollView {
                VStack(alignment: .leading, spacing: Abstand.normal) {
                    Karte("Name des Videos") {
                        Eingabefeld(
                            "Folge 1", text: $eingabe.titel, art: .name, vorlesen: "Name des Videos",
                            kennung: Bedienkennung.videoAendernName, abschicken: speichern)
                    }
                    termin
                    sprechArt
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var termin: some View {
        let heute = zustand.heute
        return Karte("Termin") {
            KartenBlock {
                HStack(spacing: Abstand.normal) {
                    RundKnopf(
                        symbol: "chevron.left", vorlesen: "Einen Tag früher", kennung: Bedienkennung.videoAendernTerminFrueher
                    ) {
                        eingabe.termin = Bearbeiten.terminFrueher(eingabe.termin, heute: heute)
                    }
                    .opacity(Bearbeiten.kannFrueher(eingabe.termin, heute: heute) ? 1 : 0)
                    .allowsHitTesting(Bearbeiten.kannFrueher(eingabe.termin, heute: heute))
                    .accessibilityHidden(!Bearbeiten.kannFrueher(eingabe.termin, heute: heute))
                    Text(Bearbeiten.terminText(eingabe.termin, heute: heute))
                        .font(Schrift.zeilenTitel.font)
                        .foregroundStyle(Farbe.text.wert)
                        .frame(maxWidth: .infinity)
                    RundKnopf(
                        symbol: "chevron.right", vorlesen: "Einen Tag später", kennung: Bedienkennung.videoAendernTerminSpaeter
                    ) {
                        eingabe.termin = Bearbeiten.terminSpaeter(eingabe.termin, heute: heute)
                    }
                }
                if eingabe.termin != nil {
                    Chip("Kein Termin", gewaehlt: false) { eingabe.termin = nil }
                        .accessibilityIdentifier(Bedienkennung.videoAendernTerminKein)
                }
            }
        }
    }

    private var sprechArt: some View {
        Karte("Sprech-Art") {
            KartenBlock {
                Schalter(
                    plaetze: DrehTextModus.allCases.map { art in
                        SchalterPlatz<DrehTextModus>(
                            Bearbeiten.sprechArtWort(art), wert: art,
                            kennung: Bedienkennung.videoAendernSprechArt(art.rawValue))
                    },
                    gewaehlt: $eingabe.sprechArt)
            }
        }
    }

    private func speichern() {
        guard !laeuft else { return }
        laeuft = true
        Task {
            let ergebnis = await zustand.aendereVideo(video, eingabe: eingabe)
            laeuft = false
            switch ergebnis {
            case .gespeichert: zustand.anlegeBlatt = nil
            case .saetze(let neu): saetze = neu
            }
        }
    }
}
