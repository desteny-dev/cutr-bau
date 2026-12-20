import SwiftUI
import DrehKern

/// Anmelden (Auftrag VA1): drei Schritte, je eine Seite mit einer Karte und einem Hauptknopf.
/// Vollbild ohne die Leiste unten. Oben der Titel, darunter die eine Karte (Kartenkopf + Eingabefeld), darunter bei Bedarf die
/// Warn-Zeile mit dem Fehl-Satz. Der Hauptknopf sitzt fest über der Tastatur, die Text-Verweise direkt darüber.
/// Die Seite rechnet nichts: Schritte, Sätze und Eingaben kommen aus `AnmeldeZustand`.
struct AnmeldeSeite: View {
    let anmeldung: AnmeldeZustand
    /// Nur für die Bilder: so viel Platz nimmt die Tastatur (nil = es gilt die echte Tastatur, und das Feld nimmt sie beim Erscheinen).
    let tastaturPlatz: CGFloat?
    /// Auftrag E05: „Dieses iPhone ist Kamera“ (Kamera ohne Anmeldung); nil = kein Verweis.
    let kameraWerden: (() -> Void)?

    init(anmeldung: AnmeldeZustand, tastaturPlatz: CGFloat? = nil, kameraWerden: (() -> Void)? = nil) {
        self.anmeldung = anmeldung
        self.tastaturPlatz = tastaturPlatz
        self.kameraWerden = kameraWerden
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                Text(titel)
                    .font(Schrift.grosserTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, Abstand.mittel)
                Karte(kartenKopf) {
                    feld
                        .id(anmeldung.schritt)
                }
                unterKarte
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.bereich)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .background(Farbe.hintergrund.wert)
        .safeAreaInset(edge: .bottom, spacing: 0) { fuss }
        .onChange(of: anmeldung.fehler) { _, neu in
            if let neu { AccessibilityNotification.Announcement(neu.satz).post() }
        }
    }

    private var live: Bool { tastaturPlatz == nil }

    // MARK: Texte je Schritt

    private var titel: String {
        switch anmeldung.schritt {
        case .server: return "Server"
        case .email: return "E-Mail"
        case .code: return "Code"
        }
    }

    private var kartenKopf: String {
        switch anmeldung.schritt {
        case .server: return "Adresse deines Cutr-Servers"
        case .email: return "Deine E-Mail"
        case .code: return "Code aus der Mail"
        }
    }

    private var knopfTitel: String {
        switch anmeldung.schritt {
        case .server: return "Weiter"
        case .email: return "Code senden"
        case .code: return "Anmelden"
        }
    }

    // MARK: Teile

    @ViewBuilder
    private var feld: some View {
        switch anmeldung.schritt {
        case .server:
            Eingabefeld(
                "cutr.desteny.at",
                text: Binding(get: { anmeldung.serverText }, set: { anmeldung.serverEingeben($0) }),
                art: .adresse,
                vorlesen: "Adresse deines Cutr-Servers",
                kennung: Bedienkennung.anmeldenServer,
                fokussieren: live,
                abschicken: { weiter() })
        case .email:
            Eingabefeld(
                "name@beispiel.at",
                text: Binding(get: { anmeldung.email }, set: { anmeldung.emailEingeben($0) }),
                art: .email,
                vorlesen: "E-Mail",
                kennung: Bedienkennung.anmeldenEmail,
                fokussieren: live,
                abschicken: { weiter() })
        case .code:
            Eingabefeld(
                "123456",
                text: Binding(get: { anmeldung.code }, set: { anmeldung.codeEingeben($0) }),
                art: .ziffern,
                vorlesen: "Code aus der Mail",
                kennung: Bedienkennung.anmeldenCode,
                fokussieren: live)
        }
    }

    /// Der Fehl-Satz (mit „Server ändern“, wo es hilft) oder ein ruhiger Hinweis.
    @ViewBuilder
    private var unterKarte: some View {
        if let fehler = anmeldung.fehler {
            VStack(alignment: .leading, spacing: Abstand.klein) {
                WarnZeile(fehler.satz)
                if fehler.serverAendern {
                    TextVerweis("Server ändern", kennung: Bedienkennung.anmeldenServerAendern) {
                        anmeldung.zurueck(zu: .server)
                    }
                    .padding(.leading, -Abstand.normal)
                }
            }
            .padding(.horizontal, Abstand.rand)
        } else if let hinweis = anmeldung.hinweis {
            Nebentext(hinweis)
                .padding(.horizontal, Abstand.rand)
        } else if anmeldung.schritt == .server, !ServerVorgabe.istVorgabe(anmeldung.serverText) {
            // Auftrag E01: Die Adresse ist fest vorgegeben; wer sie geändert hat, kommt mit einem Tipp zurück.
            TextVerweis("Vorgabe verwenden", kennung: Bedienkennung.anmeldenServerVorgabe) {
                anmeldung.serverVorgabeEinsetzen()
            }
            .padding(.horizontal, Abstand.mittel)
        }
    }

    /// Unten, über der Tastatur: im Schritt Code die beiden Verweise, darunter der Hauptknopf.
    private var fuss: some View {
        VStack(spacing: Abstand.klein) {
            if anmeldung.schritt == .code {
                HStack {
                    TextVerweis("Code neu senden", kennung: Bedienkennung.anmeldenCodeNeu) {
                        Task { await anmeldung.codeSenden(neu: true) }
                    }
                    Spacer(minLength: Abstand.mittel)
                    TextVerweis("Andere E-Mail", kennung: Bedienkennung.anmeldenAndereEmail) {
                        anmeldung.zurueck(zu: .email)
                    }
                }
            }
            Knopf(knopfTitel) { weiter() }
                .accessibilityIdentifier(Bedienkennung.anmeldenWeiter)
            if let kameraWerden, anmeldung.schritt == .server {
                TextVerweis(GeraeteSaetze.istKamera, kennung: Bedienkennung.geraete("kamera_werden"), aktion: kameraWerden)
            }
        }
        .padding(.horizontal, Abstand.seite)
        .padding(.top, Abstand.mittel)
        .padding(.bottom, Abstand.normal + (tastaturPlatz ?? 0))
        .frame(maxWidth: .infinity)
        .background(Farbe.hintergrund.wert)
    }

    private func weiter() {
        switch anmeldung.schritt {
        case .server:
            anmeldung.serverWeiter()
        case .email:
            Task { await anmeldung.codeSenden() }
        case .code:
            Task { await anmeldung.anmelden() }
        }
    }
}

/// Ein Verweis aus Text (Akzent-Farbe), 44 pt hoch: „Code neu senden“, „Andere E-Mail“, „Server ändern“.
struct TextVerweis: View {
    let titel: String
    let kennung: String
    let aktion: () -> Void

    init(_ titel: String, kennung: String, aktion: @escaping () -> Void) {
        self.titel = titel
        self.kennung = kennung
        self.aktion = aktion
    }

    var body: some View {
        Taste(haptik: .leicht, aktion: aktion) {
            Text(titel)
                .font(Schrift.chip.font)
                .foregroundStyle(Farbe.akzent.wert)
                .padding(.horizontal, Abstand.normal)
                .frame(minHeight: Mass.tippMin)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier(kennung)
    }
}
