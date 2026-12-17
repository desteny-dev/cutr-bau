import Foundation

/// Feste Liste: englische Kenn-Wörter der Erkennung am Gerät → deutscher Tag.
/// Bereiche: Werkstatt, Werkzeug, Metall, Feuer, Holz, Hände, Natur, Musik, Geräusche.
/// Unbekannte Wörter fallen weg (kein Raten).
public enum KennWoerter {
    /// Der deutsche Tag zu einem Kenn-Wort; nil = nicht in der Liste.
    /// Groß/Klein egal, `_` und `-` gelten als Leerzeichen („fire_crackle“ = „fire crackle“).
    public static func deutsch(_ englisch: String) -> String? {
        tabelle[schluessel(englisch)]
    }

    static func schluessel(_ text: String) -> String {
        text.lowercased()
            .map { $0 == "_" || $0 == "-" ? " " : $0 }
            .split(separator: " ", omittingEmptySubsequences: true)
            .map { String($0) }
            .joined(separator: " ")
    }

    static let tabelle: [String: String] = Dictionary(paare.map { (schluessel($0.0), $0.1) }, uniquingKeysWith: { erster, _ in erster })

    /// Die Liste (englisch, deutsch). Jedes englische Wort genau einmal.
    static let paare: [(String, String)] = [
        // Werkstatt und Werkzeug
        ("workshop", "werkstatt"), ("workbench", "werkbank"), ("garage", "garage"), ("tool", "werkzeug"),
        ("tools", "werkzeug"), ("hand tool", "werkzeug"), ("vise", "schraubstock"), ("vice", "schraubstock"),
        ("clamp", "zwinge"), ("drill", "bohrer"), ("power drill", "bohrer"), ("drilling", "bohren"),
        ("saw", "säge"), ("hand saw", "säge"), ("sawing", "sägen"), ("chainsaw", "kettensäge"),
        ("circular saw", "kreissäge"), ("hammer", "hammer"), ("mallet", "hammer"), ("hammering", "hämmern"),
        ("screwdriver", "schraubenzieher"), ("wrench", "schraubenschlüssel"), ("pliers", "zange"),
        ("file", "feile"), ("rasp", "raspel"), ("chisel", "meißel"), ("sandpaper", "schleifpapier"),
        ("grinder", "schleifer"), ("angle grinder", "flex"), ("grinding", "schleifen"), ("sanding", "schleifen"),
        ("welding", "schweißen"), ("welder", "schweißgerät"), ("soldering", "löten"), ("lathe", "drehbank"),
        ("tape measure", "maßband"), ("ruler", "lineal"), ("pencil", "bleistift"), ("screw", "schraube"),
        ("nail", "nagel"), ("bolt", "bolzen"), ("ladder", "leiter"), ("bucket", "eimer"), ("rope", "seil"),
        ("glue", "leim"), ("paint", "farbe"), ("brush", "pinsel"),
        // Metall
        ("metal", "metall"), ("steel", "stahl"), ("iron", "eisen"), ("copper", "kupfer"), ("brass", "messing"),
        ("aluminum", "aluminium"), ("aluminium", "aluminium"), ("anvil", "amboss"), ("forge", "schmiede"),
        ("forging", "schmieden"), ("blacksmith", "schmied"), ("blade", "klinge"), ("knife", "messer"),
        ("sword", "schwert"), ("axe", "axt"), ("chain", "kette"), ("sheet metal", "blech"), ("rust", "rost"),
        ("spark", "funken"), ("sparks", "funken"), ("metal clang", "metall"),
        // Feuer
        ("fire", "feuer"), ("flame", "flamme"), ("flames", "flamme"), ("campfire", "lagerfeuer"),
        ("bonfire", "lagerfeuer"), ("fireplace", "kamin"), ("ember", "glut"), ("embers", "glut"),
        ("smoke", "rauch"), ("ash", "asche"), ("match", "streichholz"), ("lighter", "feuerzeug"),
        ("candle", "kerze"), ("fireworks", "feuerwerk"), ("fire crackle", "knistern"), ("crackling", "knistern"),
        ("burning", "brennen"), ("heat", "hitze"), ("torch", "fackel"),
        // Holz
        ("wood", "holz"), ("wood processed", "holz"), ("lumber", "holz"), ("log", "holzscheit"),
        ("firewood", "brennholz"), ("plank", "brett"), ("sawdust", "sägespäne"), ("wood chips", "späne"),
        ("shavings", "späne"),
        // Hände
        ("hand", "hände"), ("hands", "hände"), ("finger", "finger"), ("fingers", "finger"), ("glove", "handschuh"),
        ("gloves", "handschuh"), ("arm", "arm"),
        // Natur
        ("nature", "natur"), ("forest", "wald"), ("tree", "baum"), ("trees", "baum"), ("leaf", "blatt"),
        ("leaves", "blätter"), ("grass", "gras"), ("flower", "blume"), ("river", "fluss"), ("stream", "bach"),
        ("water", "wasser"), ("lake", "see"), ("sea", "meer"), ("ocean", "meer"), ("waves", "wellen"),
        ("beach", "strand"), ("mountain", "berg"), ("sky", "himmel"), ("cloud", "wolke"), ("clouds", "wolke"),
        ("sun", "sonne"), ("sunrise", "sonnenaufgang"), ("sunset", "sonnenuntergang"), ("rain", "regen"),
        ("snow", "schnee"), ("wind", "wind"), ("storm", "sturm"), ("thunder", "donner"), ("fog", "nebel"),
        ("night", "nacht"), ("bird", "vogel"), ("birds", "vögel"), ("bird song", "vogelgesang"), ("dog", "hund"),
        ("dog bark", "hund"), ("cat", "katze"), ("insect", "insekt"), ("stone", "stein"), ("rock", "stein"),
        ("sand", "sand"), ("field", "feld"), ("garden", "garten"),
        // Musik
        ("music", "musik"), ("guitar", "gitarre"), ("acoustic guitar", "gitarre"), ("electric guitar", "e-gitarre"),
        ("piano", "klavier"), ("drum", "schlagzeug"), ("drums", "schlagzeug"), ("drum kit", "schlagzeug"),
        ("bass", "bass"), ("violin", "geige"), ("synthesizer", "synthesizer"), ("singing", "gesang"),
        ("choir", "chor"), ("whistling", "pfeifen"), ("beat", "beat"), ("orchestra", "orchester"),
        ("jingle", "jingle"), ("melody", "melodie"),
        // Geräusche
        ("applause", "applaus"), ("clapping", "klatschen"), ("laughter", "lachen"), ("laugh", "lachen"),
        ("footsteps", "schritte"), ("door", "tür"), ("knock", "klopfen"), ("knocking", "klopfen"),
        ("click", "klick"), ("beep", "piep"), ("whoosh", "whoosh"), ("swoosh", "whoosh"), ("impact", "schlag"),
        ("hit", "schlag"), ("explosion", "explosion"), ("crash", "krach"), ("glass", "glas"),
        ("scratching", "kratzen"), ("squeak", "quietschen"), ("creak", "knarren"), ("buzz", "summen"),
        ("hum", "brummen"), ("engine", "motor"), ("motor", "motor"), ("car", "auto"), ("traffic", "verkehr"),
        ("city", "stadt"), ("street", "straße"), ("camera shutter", "auslöser"), ("shutter", "auslöser"),
        ("typing", "tippen"), ("keyboard", "tastatur"), ("computer keyboard", "tastatur"), ("phone", "handy"),
        ("alarm", "alarm"), ("siren", "sirene"), ("bell", "glocke"), ("clock", "uhr"), ("ticking", "ticken"),
        ("dripping", "tropfen"), ("water drip", "tropfen"), ("splash", "platschen"), ("pouring", "gießen"),
        ("coffee", "kaffee"), ("cup", "tasse"), ("breathing", "atmen"), ("silence", "stille"),
        ("noise", "rauschen"), ("white noise", "rauschen"),
        // Dinge im Bild
        ("light", "licht"), ("lamp", "lampe"), ("dark", "dunkel"), ("table", "tisch"), ("window", "fenster"),
        ("box", "kiste"), ("bottle", "flasche"),
    ]
}
