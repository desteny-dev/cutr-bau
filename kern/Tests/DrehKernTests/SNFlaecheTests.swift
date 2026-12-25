import Foundation
import Testing
@testable import DrehKern

/// Auftrag SN: was die Schnitt-Fläche aus dem Kern bekommt – Auswahl, Möglichkeiten je Auswahl, Schnittstellen, Einrasten,
/// Bild an der Kante, Vorschaubilder und der Maßstab der Timeline.
@Suite("Schnitt-Fläche (SN)")
struct SNFlaecheTests {
    typealias B = SchnittBeispiel

    @Test("Nichts gewählt: abspielen, mehr nicht (Film sichern steht oben rechts, Auftrag SI)")
    func nichtsGewaehlt() {
        let a = SchnittAnsicht(B.bauen().stand)
        #expect(a.moeglichkeiten(.nichts) == [.abspielen])
    }

    @Test("Stück: Take nur bei mehreren Takes, Kamera nur bei mehreren Kameras mit Bild, Bewerten bei dynamischem Dreh")
    func stueckMoeglichkeiten() {
        let b = B.bauen()
        let a = SchnittAnsicht(b.stand)
        // Stück 2: drei Takes, Kamera D und B.
        #expect(a.moeglichkeiten(.stueck(b.teile[1])) == [.takes, .raus, .kamera, .bewerten])
        // Stück 1: ein Take.
        #expect(!a.moeglichkeiten(.stueck(b.teile[0])).contains(.takes))
        #expect(a.moeglichkeiten(.stueck(b.teile[0])).contains(.raus))
        // Ein iPhone: keine Kamera-Wahl.
        let e = B.bauen(einIPhone: true)
        let ae = SchnittAnsicht(e.stand)
        #expect(ae.moeglichkeiten(.stueck(e.teile[1])) == [.takes, .raus, .bewerten])
        #expect(ae.kamerasMitBild(teil: e.teile[1]).count == 1)
        // Ein Teil, den es nicht gibt: wie nichts gewählt.
        #expect(a.moeglichkeiten(.stueck(Kennung())) == [.abspielen])
    }

    @Test("Ein iPhone: der Film hat nur Kamera D, die Dateien der Kamera B gibt es nicht")
    func einIPhone() {
        let e = B.bauen(einIPhone: true)
        let a = SchnittAnsicht(e.stand)
        #expect(!a.film.stuecke.isEmpty)
        #expect(a.film.stuecke.allSatisfy { $0.kamera == .d })
        #expect(!e.dateien.contains { $0.contains("_B_") })
        #expect(e.stand.geraete.count == 1)
    }

    @Test("Schnittstellen: eine zwischen je zwei Stücken, am Anfang des späteren; Übergänge zur Wahl")
    func naehte() throws {
        let b = B.bauen()
        let a = SchnittAnsicht(b.stand)
        let n = a.naehte
        #expect(n.count == a.stuecke.count - 1)
        for (i, naht) in n.enumerated() {
            #expect(naht.teilId == a.stuecke[i + 1].teilId)
            #expect(naht.vorherTeilId == a.stuecke[i].teilId)
            #expect(naht.filmMs == a.stuecke[i + 1].filmVonMs)
            #expect(naht.art == .schnitt)
        }
        let teil = try #require(n.first?.teilId)
        #expect(a.moeglichkeiten(.schnittstelle(teil)) == [.uebergang(.schnitt), .uebergang(.blende), .uebergang(.schwarz)])
        // Übergang gewählt: die Schnittstelle zeigt ihn.
        var arbeit = SchnittBearbeitung(b.stand)
        arbeit.ausfuehren(arbeit.ansicht.uebergang(teil: teil, .schwarz, jetzt: B.jetzt(1)))
        #expect(arbeit.ansicht.naehte.first?.art == .schwarz)
        // Das erste Stück hat keine Schnittstelle davor.
        #expect(SchnittAuswahl.schnittstelle(b.teile[0]).angepasst(an: a) == .nichts)
    }

    @Test("Pause: raus oder bleibt, und alle Pausen; die Auswahl bleibt beim Umschalten dieselbe")
    func pause() throws {
        let b = B.bauen()
        var arbeit = SchnittBearbeitung(b.stand)
        let p = try #require(arbeit.ansicht.pausen.first)
        let wahl = SchnittAuswahl.pause(teil: p.teilId, drehVonMs: p.drehVonMs)
        #expect(arbeit.ansicht.moeglichkeiten(wahl) == [.pause, .stilleUeberall])
        arbeit.ausfuehren(arbeit.ansicht.pauseUmschalten(p, jetzt: B.jetzt(1)))
        let danach = try #require(arbeit.ansicht.pause(teil: p.teilId, drehVonMs: p.drehVonMs))
        #expect(danach.raus != p.raus)
        #expect(wahl.angepasst(an: arbeit.ansicht) == wahl)
        #expect(wahl.teil == p.teilId)
        // Stille im ganzen Film aus: die Pausen bleiben sichtbar (alle „bleibt“), die Auswahl auch; einzeln umschalten geht dann
        // nicht, nur alle wieder heraus.
        arbeit.ausfuehren(arbeit.ansicht.stille(raus: false))
        #expect(wahl.angepasst(an: arbeit.ansicht) == wahl)
        #expect(arbeit.ansicht.pausen.allSatisfy { q in !q.raus })
        #expect(arbeit.ansicht.moeglichkeiten(wahl) == [.stilleUeberall])
        // Wieder an: dieselbe Pause ist wieder raus.
        arbeit.ausfuehren(arbeit.ansicht.stille(raus: true))
        #expect(arbeit.ansicht.pause(teil: p.teilId, drehVonMs: p.drehVonMs) != nil)
        #expect(SchnittAuswahl.pause(teil: p.teilId, drehVonMs: p.drehVonMs + 1).angepasst(an: arbeit.ansicht) == .nichts)
    }

    @Test("Einrasten: die Kante rastet an Wort- und Take-Grenzen, sonst bleibt sie frei")
    func einrasten() throws {
        let b = B.bauen()
        let a = SchnittAnsicht(b.stand)
        let teil = b.teile[1]
        let s = try #require(a.stueck(teil: teil))
        let takeId = try #require(s.takeId)
        let t = try #require(a.lage.take(takeId))
        let punkte = a.rastpunkte(teil: teil, seite: .ende)
        #expect(punkte.contains(0))
        #expect(punkte == punkte.sorted())
        // Das Ende des Gesprochenen im Take liegt vor dem Ende des Takes: dort rastet die Kante.
        let sprechEnde = try #require(b.stand.sprechstellen.filter { $0.drehId == s.drehId && $0.bisMs <= t.bisMs }.map { $0.bisMs }.max())
        let zumWort = sprechEnde - t.bisMs
        #expect(zumWort < 0)
        #expect(punkte.contains(zumWort))
        // Jeder Rastpunkt ist erreichbar (die Kante geht genau dorthin).
        for p in punkte {
            #expect(a.kantenZiel(teil: teil, seite: .ende, umMs: p)?.umMs == p)
        }
        // Nah dran: rastet ein. Weit weg: frei.
        let nah = SchnittAnsicht.einrasten(zumWort - 40, an: punkte, fangMs: 100)
        #expect(nah.umMs == zumWort)
        #expect(nah.rast == zumWort)
        let frei = SchnittAnsicht.einrasten(5_000, an: [0, -500], fangMs: 100)
        #expect(frei.umMs == 5_000)
        #expect(frei.rast == nil)
        // Anfang: nach rechts ziehen macht kürzer.
        #expect(SchnittAnsicht.kantenUm(seite: .anfang, bewegungMs: 300) == -300)
        #expect(SchnittAnsicht.kantenUm(seite: .ende, bewegungMs: 300) == 300)
        #expect(a.rastpunkte(teil: teil, seite: .anfang).contains(0))
    }

    @Test("Einrasten in der App: Wortgrenzen kommen aus den Transkripten der Clips (die App lädt keine Sprechstellen)")
    func einrastenTranskript() throws {
        let b = B.bauen()
        var stand = b.stand
        stand.sprechstellen = []
        let teil = b.teile[1]
        let ohne = SchnittAnsicht(stand)
        let s = try #require(ohne.stueck(teil: teil))
        let takeId = try #require(s.takeId)
        let t = try #require(ohne.lage.take(takeId))
        let clip = try #require(stand.clips.first { $0.drehId == s.drehId && $0.startDrehMs != nil })
        let start = try #require(clip.startDrehMs)
        let wortEnde = t.bisMs - 1_700
        #expect(!ohne.rastpunkte(teil: teil, seite: .ende).contains(-1_700))
        stand.transkripte = [Transkript(clipId: clip.id, sprache: "de",
                                        woerter: [Wort(wort: "Probe", vonMs: wortEnde - 400 - start, bisMs: wortEnde - start)])]
        let mit = SchnittAnsicht(stand)
        #expect(mit.rastpunkte(teil: teil, seite: .ende).contains(-1_700))
    }

    @Test("Bild an der Kante: folgt der gezogenen Kante, aus der Kamera, die dort zu sehen ist")
    func kantenBild() throws {
        let b = B.bauen()
        let a = SchnittAnsicht(b.stand)
        let teil = b.teile[1]
        let s = try #require(a.stueck(teil: teil))
        // Anfang ohne Ziehen: dasselbe Bild wie der Film am Anfang des Stücks.
        let anfang = try #require(a.kantenBild(teil: teil, seite: .anfang, umMs: 0))
        #expect(anfang == a.film.bild(beiMs: s.filmVonMs))
        #expect(anfang.dateiname.contains("_D_"))
        // Eine Sekunde länger: das Bild eine Sekunde früher in derselben Datei.
        let frueher = try #require(a.kantenBild(teil: teil, seite: .anfang, umMs: 1_000))
        #expect(frueher.dateiname == anfang.dateiname)
        #expect(anfang.ms - frueher.ms == 1_000)
        // Ende: das letzte Bild des Stücks, wie im Film. Das Stück wechselt nach 2,6 s auf Kamera B und am Ende (Zugabe nach dem
        // Take) zurück auf D; 1,2 s kürzer liegt die Kante in der Strecke von Kamera B.
        let vorKante = SchnittAnsicht.bildVorKanteMs
        let ende = try #require(a.kantenBild(teil: teil, seite: .ende, umMs: 0))
        #expect(ende == a.film.bild(beiMs: s.filmBisMs - vorKante))
        let kuerzer = try #require(a.kantenBild(teil: teil, seite: .ende, umMs: -1_200))
        #expect(kuerzer == a.film.bild(beiMs: s.filmBisMs - 1_200 - vorKante))
        #expect(kuerzer.dateiname.contains("_B_"))
        // Ein iPhone: Kamera D.
        let e = B.bauen(einIPhone: true)
        let endeD = try #require(SchnittAnsicht(e.stand).kantenBild(teil: e.teile[1], seite: .ende, umMs: 0))
        #expect(endeD.dateiname.contains("_D_"))
        // Die Aufnahme liegt nicht auf dem iPhone: kein Bild.
        let l = B.bauen(mitLuecke: true)
        #expect(SchnittAnsicht(l.stand).kantenBild(teil: l.teile[2], seite: .anfang, umMs: 0) == nil)
    }

    @Test("Vorschaubilder: lückenlos über den ganzen Film, jedes Bild in seinem Stück")
    func bildStellen() throws {
        let a = SchnittAnsicht(B.bauen().stand)
        let f = a.film
        let stellen = f.bildStellen(abstandMs: 1_000)
        // Nur ein Ausschnitt: genau die Bilder, die hineinreichen, an denselben Stellen.
        for sicht in [0..<1, 700..<3_300, 2_500..<2_501, 0..<f.dauerMs] {
            let teil = f.bildStellen(abstandMs: 1_000, sicht: sicht)
            let soll = stellen.filter { $0.filmMs < sicht.upperBound && $0.filmMs + $0.dauerMs > sicht.lowerBound }
            #expect(teil == soll)
        }
        #expect(!stellen.isEmpty)
        #expect(stellen.first?.filmMs == 0)
        let summe = stellen.reduce(0) { $0 + $1.dauerMs }
        #expect(summe == f.dauerMs)
        for (i, st) in stellen.enumerated() {
            #expect(st.dauerMs > 0)
            #expect(st.dauerMs <= 1_000)
            if i > 0 {
                let davor = stellen[i - 1]
                #expect(davor.filmMs + davor.dauerMs == st.filmMs)
            }
            let bild = try #require(st.bild)
            let mitte = st.filmMs + st.dauerMs / 2
            #expect(bild == f.bild(beiMs: mitte))
        }
        // Mit Lücke: an Stellen ohne Datei kein Bild.
        let l = SchnittAnsicht(B.bauen(mitLuecke: true).stand)
        #expect(l.film.bildStellen(abstandMs: 1_000).contains { $0.bild == nil })
    }

    @Test("Maßstab: zwei Finger zoomen in Grenzen, Punkte und ms passen zusammen, Bild-Abstand in festen Stufen")
    func massstab() {
        let m = SchnittMassstab()
        #expect(m.punkteJeSekunde == SchnittMassstab.anfang)
        #expect(m.ms(punkte: m.punkte(ms: 2_500)) == 2_500)
        #expect(m.gezoomt(2).punkteJeSekunde == SchnittMassstab.anfang * 2)
        #expect(m.gezoomt(1_000_000).punkteJeSekunde == SchnittMassstab.groesst)
        #expect(m.gezoomt(0).gezoomt(0).punkteJeSekunde == SchnittMassstab.kleinst)
        #expect(m.fangMs == m.ms(punkte: 12))
        for faktor in [0.1, 0.5, 1.0, 3.0, 10.0] {
            let z = m.gezoomt(faktor)
            let abstand = z.bildAbstandMs(bildBreite: 40)
            #expect(SchnittMassstab.bildStufen.contains(abstand))
            let wunsch = z.ms(punkte: 40)
            #expect(abstand >= wunsch || abstand == SchnittMassstab.bildStufen.last)
        }
    }

    @Test("Die Auswahl nach einer Änderung: ein Stück bleibt gewählt, auch nach einem anderen Take")
    func auswahlBleibt() throws {
        let b = B.bauen()
        var arbeit = SchnittBearbeitung(b.stand)
        let teil = b.teile[1]
        let wahl = SchnittAuswahl.stueck(teil)
        let zeile = try #require(arbeit.ansicht.takes(teil: teil).first { $0.wahl.nummer == 1 })
        arbeit.ausfuehren(arbeit.ansicht.tausche(teil: teil, drehId: zeile.wahl.drehId, nummer: 1, jetzt: B.jetzt(1)))
        #expect(wahl.angepasst(an: arbeit.ansicht) == wahl)
        #expect(SchnittAuswahl.nichts.teil == nil)
    }

    @Test("Die Dateiwahl ist dieselbe wie beim Bau: Vorschau vor Original, sonst keine")
    func dateiwahl() {
        let c = Clip(drehId: Kennung(), geraetId: Kennung(), dateiname: "o.mov", start: Zeitpunkt(millisekunden: 0), dauerMs: 1_000,
                     startDrehMs: 0, vorschauDateiname: "v.mov")
        #expect(BauPlan.dateiname(c, vorhanden: ["o.mov", "v.mov"]) == "v.mov")
        #expect(BauPlan.dateiname(c, vorhanden: ["o.mov"]) == "o.mov")
        #expect(BauPlan.dateiname(c, vorhanden: []) == nil)
        #expect(BauPlan.datei(c, vorhanden: ["v.mov"])?.quelle == .vorschau)
    }

    @Test("Take-Wahl mit Bildern: jeder Take hat ein Bild aus seiner Mitte, ohne Datei keins")
    func takeBilder() throws {
        let b = B.bauen()
        let a = SchnittAnsicht(b.stand)
        let teil = b.teile[1]
        let zeilen = a.takes(teil: teil)
        #expect(zeilen.count > 1)
        var bilder: [SchnittBild] = []
        for z in zeilen {
            let bild = try #require(a.takeBild(teil: teil, drehId: z.wahl.drehId, nummer: z.wahl.nummer))
            #expect(b.stand.vorhandeneDateien.contains(bild.dateiname))
            bilder.append(bild)
        }
        #expect(Set(bilder).count == bilder.count)
        // Mit Lücke fehlen die Dateien des Drehs von Stück 3: seine Takes haben kein Bild.
        let luecke = B.bauen(mitLuecke: true)
        let leer = SchnittAnsicht(luecke.stand)
        let fehlt = try #require(leer.stueck(teil: luecke.teile[2]))
        let ausDemDreh = leer.takes(teil: fehlt.teilId).filter { $0.wahl.drehId == fehlt.drehId }
        #expect(!ausDemDreh.isEmpty)
        for z in ausDemDreh {
            #expect(leer.takeBild(teil: fehlt.teilId, drehId: z.wahl.drehId, nummer: z.wahl.nummer) == nil)
        }
        #expect(a.takeBild(teil: teil, drehId: Kennung(), nummer: 1) == nil)
    }

    @Test("Über Schwarz: der Film bekommt den Schnitt, Bild und Ton blenden davor ab und danach auf; Rückgängig nimmt ihn weg")
    func ueberSchwarz() throws {
        let b = B.bauen()
        var arbeit = SchnittBearbeitung(b.stand)
        #expect(arbeit.ansicht.film.ueberSchwarz.isEmpty)
        #expect(arbeit.ansicht.film.blenden.isEmpty)
        let teil = b.teile[2]
        let w: SchnittWirkung = try #require(arbeit.ansicht.uebergang(teil: teil, .schwarz, jetzt: B.jetzt(1)))
        arbeit.ausfuehren(w)
        let s = try #require(arbeit.ansicht.stueck(teil: teil))
        let film = arbeit.ansicht.film
        let schnitt = s.filmVonMs
        #expect(film.ueberSchwarz == [schnitt])
        #expect(film.dauerMs == arbeit.ansicht.dauerMs)
        let blenden = film.blenden
        #expect(blenden.count == 2)
        #expect(blenden.first?.bisMs == schnitt)
        #expect(blenden.last?.vonMs == schnitt)
        #expect(film.deckkraft(beiMs: schnitt) == 0)
        #expect(film.deckkraft(beiMs: schnitt - Film.blendeMs - 1) == 1)
        #expect(film.deckkraft(beiMs: schnitt + Film.blendeMs) == 1)
        let ab = try #require(blenden.first)
        #expect(ab.bisMs - ab.vonMs <= Film.blendeMs)
        let mitte = film.deckkraft(beiMs: (ab.vonMs + ab.bisMs) / 2)
        #expect(mitte > 0 && mitte < 1)
        #expect(film.deckkraft(beiMs: ab.vonMs - 1) == 1)
        #expect(film.deckkraft(beiMs: 0) == 1)
        // Nie länger als das halbe Stück: ein Film aus zwei kurzen Stücken.
        let kurz = Film(dauerMs: 400, stuecke: [
            FilmStueck(teilId: b.teile[0], abschnittId: b.teile[0], kamera: .d, filmVonMs: 0, filmBisMs: 200, bild: nil, ton: nil),
            FilmStueck(teilId: b.teile[1], abschnittId: b.teile[1], kamera: .d, filmVonMs: 200, filmBisMs: 400, bild: nil, ton: nil),
        ], ueberSchwarz: [200])
        #expect(kurz.blenden.map { $0.bisMs - $0.vonMs } == [100, 100])
        _ = arbeit.rueckgaengig(jetzt: B.jetzt(2))
        #expect(arbeit.ansicht.film.ueberSchwarz.isEmpty)
    }

    @Test("Regler für die Dauer: nie länger als die Stücke daneben, der Wert liegt immer darin; Sätze der Seite")
    func reglerUndSaetze() throws {
        let b = B.bauen(einIPhone: true, kurz: true)
        var arbeit = SchnittBearbeitung(b.stand)
        for s in arbeit.ansicht.stuecke.dropFirst() {
            let spanne = arbeit.ansicht.uebergangSpanneMs(teil: s.id)
            #expect(spanne.upperBound <= SchnittDokument.uebergangMaxMs)
            #expect(spanne.upperBound % SchnittAnsicht.uebergangSchrittMs == 0)
            arbeit.ausfuehren(arbeit.ansicht.uebergang(teil: s.id, .blende, dauerMs: 500, jetzt: B.jetzt(1)))
            let wirkt = arbeit.ansicht.uebergangDauerMs(teil: s.id)
            #expect(spanne.contains(wirkt))
            if spanne.contains(500) { #expect(wirkt == 500) }
        }
        #expect(SchnittTexte.filmZeile(stuecke: 6, dauerMs: 58_000) == "6 Stücke · 0:58")
        #expect(SchnittTexte.filmZeile(stuecke: 1, dauerMs: 5_000) == "1 Stück · 0:05")
        #expect(SchnittTexte.pausen(4) == "4 Pausen")
        #expect(SchnittTexte.pausen(1) == "1 Pause")
        #expect(SchnittTexte.rausKnopf(1_800) == "1,8 s raus")
        #expect(SchnittTexte.aufloesung(breite: 3840, hoehe: 2160) == "4K")
        #expect(SchnittTexte.aufloesung(breite: 1080, hoehe: 1920) == "1080p")
        #expect(SchnittTexte.aufloesung(breite: 0, hoehe: 0) == nil)
        #expect(SchnittTexte.gesichertZeile(aufloesung: "4K", dauerMs: 58_000) == "4K · 0:58")
        #expect(SchnittTexte.gesichertZeile(aufloesung: nil, dauerMs: 58_000) == "0:58")
    }
}
