#!/usr/bin/env bash
# Bau-Schritte der App auf einem Mac (GitHub Actions `.github/workflows/ios.yml` und Codemagic `codemagic.yaml` rufen beide diese Datei auf).
#
#   app/ci.sh projekt        Xcode-Projekt aus app/project.yml erzeugen (XcodeGen, lädt es bei Bedarf herunter)
#   app/ci.sh bauen          App für den Simulator bauen
#   app/ci.sh bauen-tests    App und Bilder-Test für den Simulator bauen
#   app/ci.sh bilder         Bilder-Test laufen lassen → _lauf/bilder/<name>__<geraet>.png (je Block ein eigener xcodebuild-Aufruf, Zahl der Blöcke aus dem Katalog, Logs bilder_block_<n>.log)
#                            Welche Seiten: Datei app/bilder_auswahl.txt (leer = alle, sonst nur diese Seiten und dashboard)
#   app/ci.sh auswahl        druckt, was aus app/bilder_auswahl.txt an den Test und an „video“ ginge (BILDER_AUSWAHL, VIDEO)
#   app/ci.sh start          App im Simulator starten; grün nur, wenn binnen 30 s „CUTR_START ok“ im Log steht
#   app/ci.sh video          Vorführung (app/CutrVorfuehrung) bedient die App, der Bildschirm wird aufgenommen
#                            → _lauf/video/ablauf.mp4 (höchstens 30 s); fehlende Elemente stehen in _lauf/video/fehlt.txt;
#                            danach echte Bildschirm-Fotos _lauf/video/echt_*.png
#                            Mit Auswahl in app/bilder_auswahl.txt läuft „video“ nur, wenn dort die Zeile +video steht.
#   app/ci.sh rundgang       Rundgang (app/CutrRundgang) bedient die App wie ein Mensch → _lauf/rundgang/ (Fotos, rundgang.md);
#                            höchstens 12 min; rot, wenn ein Weg nicht durchgeht (Auftrag RG)
#   app/ci.sh ohne-rundgang [.ipa]  Release-Bau (oder die .ipa) enthält den Start-Schalter des Rundgangs nicht
# „start“ und „video“ stellen den Simulator auf Dunkel (Hauptmodus der App).
#
# Logs, Bilder und Video liegen unter _lauf/ (Ergebnis-Dateien des Laufs).
# Jeder Schritt hängt seine Dauer an _lauf/logs/zeit.txt an („<Schritt> <Sekunden>“); „video“ (letzter Schritt) druckt die Tabelle.
set -euo pipefail
cd "$(dirname "$0")/.."

XCODEGEN_VERSION=2.49.0
LAUF="$PWD/_lauf"
ABGELEITET="$PWD/build/dd"
BUNDLE_ID=at.desteny.cutr
mkdir -p "$LAUF/logs" "$LAUF/bilder" "$LAUF/video"
AUSWAHL_DATEI="$PWD/app/bilder_auswahl.txt"

# Dauer dieses Schritts (und Ende-Code, wenn nicht 0) in die Zeit-Tabelle; „video“ und jeder Fehler drucken sie.
SCHRITT="${1:-}"
SCHRITT_START=$SECONDS
zeit_tabelle() {
  local ende=$?
  if [ -n "$SCHRITT" ] && [ "$SCHRITT" != auswahl ]; then
    local zusatz=""
    if [ "$ende" -ne 0 ]; then zusatz=" (Ende-Code $ende)"; fi
    echo "$SCHRITT $((SECONDS - SCHRITT_START))$zusatz" >> "$LAUF/logs/zeit.txt"
    if [ "$SCHRITT" = video ] || [ "$ende" -ne 0 ]; then
      echo "===== Zeit je Schritt (Sekunden, _lauf/logs/zeit.txt) ====="
      cat "$LAUF/logs/zeit.txt"
    fi
  fi
}
trap zeit_tabelle EXIT

# Auswahl der Seiten lesen (app/bilder_auswahl.txt): je Zeile ein Anfang eines Seiten-Namens, „#“ = Kommentar,
# „+video“ = Vorführung auch bei Auswahl. Setzt AUSWAHL (kommagetrennt, leer = alle Seiten) und VIDEO_LAEUFT (ja|nein).
auswahl_lesen() {
  AUSWAHL=""
  local wunsch=nein zeile
  if [ -f "$AUSWAHL_DATEI" ]; then
    while IFS= read -r zeile || [ -n "$zeile" ]; do
      zeile=${zeile//$'\r'/}
      zeile=$(printf '%s' "$zeile" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
      case "$zeile" in
        ''|'#'*) ;;
        '+video') wunsch=ja ;;
        *) AUSWAHL="${AUSWAHL:+$AUSWAHL,}$zeile" ;;
      esac
    done < "$AUSWAHL_DATEI"
  fi
  if [ -z "$AUSWAHL" ]; then VIDEO_LAEUFT=ja; else VIDEO_LAEUFT=$wunsch; fi
}

# Simulator: zuerst das iPhone 18 Pro Max (größte der drei Bild-Größen), sonst ein anderes Pro Max, sonst irgendein iPhone.
# Nur Laufzeiten, die das gewählte Xcode kennt (iOS-Version <= Simulator-SDK), davon die neueste.
simulator() {
  local re='[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}' sdk liste muster version zeile kandidaten wahl
  sdk=$(xcrun --sdk iphonesimulator --show-sdk-version)
  # Zeilen „<iOS-Version> <Gerät (UDID) (Zustand)>“
  liste=$(xcrun simctl list devices available | awk '/^-- iOS [0-9.]+ --/ { v=$3; next } /^-- / { v=""; next } v != "" { print v, $0 }')
  for muster in 'iPhone 18 Pro Max \(' 'iPhone 1[0-9] Pro Max \(' 'iPhone'; do
    kandidaten=""
    while read -r version zeile; do
      [ -n "$version" ] || continue
      echo "$zeile" | grep -qE "$muster" || continue
      # nur Laufzeiten bis zur SDK-Version
      [ "$(printf '%s %s' "$version" "$sdk" | tr ' ' '\n' | sort -V | tail -n 1)" = "$sdk" ] || continue
      kandidaten="$kandidaten$version $(echo "$zeile" | grep -oE "$re" | head -n 1)"$'\n'
    done <<< "$liste"
    wahl=$(printf '%s' "$kandidaten" | grep -v '^$' | sort -V | tail -n 1 || true)
    if [ -n "$wahl" ]; then break; fi
  done
  if [ -z "$wahl" ]; then echo "FEHLER: kein passender iPhone-Simulator (SDK $sdk)" >&2; xcrun simctl list devices available >&2; exit 1; fi
  echo "Simulator iOS $wahl: $(xcrun simctl list devices available | grep "${wahl#* }" | sed 's/^ *//')" >&2
  echo "${wahl#* }"
}

# Zeitstempel je Schritt (in jedem Log): „ZEIT <Schritt> <Sekunden seit Start des Skripts>“.
START_ZEIT=$SECONDS
zeit() { echo "ZEIT $1 $((SECONDS - START_ZEIT)) s"; }

# Simulator hochfahren und warten, bis er bereit ist (Kaltstart dauert auf dem Mac mehrere Minuten; im Hintergrund
# gestartet läuft er schon während des Baus). `simctl boot` auf einem laufenden Gerät ist harmlos.
simulator_bereit() { # $1 = UDID
  xcrun simctl boot "$1" 2>/dev/null || true
  xcrun simctl bootstatus "$1" -b
}

xcodebuild_log() { # $1 = Name des Logs, Rest = Argumente für xcodebuild
  local name=$1; shift
  local formatieren=cat
  if command -v xcbeautify >/dev/null 2>&1; then formatieren=xcbeautify; fi
  set -o pipefail
  if ! xcodebuild "$@" 2>&1 | tee "$LAUF/logs/$name.log" | $formatieren; then
    echo "===== letzte Zeilen von $name.log ====="
    tail -n 60 "$LAUF/logs/$name.log"
    echo "FEHLER: xcodebuild ($name) ist fehlgeschlagen"
    exit 1
  fi
}

# Wie xcodebuild_log, aber ohne „exit“: gibt den Ende-Code von xcodebuild zurück (der Aufrufer sammelt Fehler und macht weiter).
xcodebuild_versuch() { # $1 = Name des Logs, Rest = Argumente für xcodebuild
  local name=$1; shift
  local formatieren=cat code=0
  if command -v xcbeautify >/dev/null 2>&1; then formatieren=xcbeautify; fi
  set -o pipefail
  xcodebuild "$@" 2>&1 | tee "$LAUF/logs/$name.log" | $formatieren || code=$?
  if [ "$code" -ne 0 ]; then
    echo "===== letzte Zeilen von $name.log ====="
    tail -n 40 "$LAUF/logs/$name.log"
    echo "FEHLER: xcodebuild ($name) ist fehlgeschlagen (Ende-Code $code)"
  fi
  return "$code"
}

case "${1:-}" in
  projekt)
    if command -v xcodegen >/dev/null 2>&1; then
      XG=xcodegen
    else
      curl -fsSL --retry 5 --retry-all-errors -o /tmp/xcodegen.zip "https://github.com/yonaskolb/XcodeGen/releases/download/$XCODEGEN_VERSION/xcodegen.zip"
      rm -rf /tmp/xcodegen && unzip -q -o /tmp/xcodegen.zip -d /tmp
      XG=/tmp/xcodegen/bin/xcodegen
    fi
    "$XG" --version
    "$XG" generate --spec app/project.yml
    # Fremde Pakete hier laden und bei Netz-Aussetzern neu versuchen. Der Bau selbst braucht danach kein Netz mehr dafür
    # (Lauf 51821694558, 25.12.: „Could not resolve host: github.com“ ließ einen ganzen Teil ausfallen).
    for versuch in 1 2 3 4; do
      if xcodebuild -resolvePackageDependencies -project app/Cutr.xcodeproj -scheme Cutr -derivedDataPath "$ABGELEITET" \
        > "$LAUF/logs/pakete.log" 2>&1; then echo "Pakete da (Versuch $versuch)"; break; fi
      echo "Pakete nicht geladen (Versuch $versuch)"; tail -n 5 "$LAUF/logs/pakete.log"
      if [ "$versuch" -lt 4 ]; then sleep $((versuch * 20)); fi
    done
    ;;
  bauen|bauen-tests)
    UDID=$(simulator)
    echo "Simulator: $UDID"
    AKTION=build
    if [ "$1" = bauen-tests ]; then AKTION=build-for-testing; fi
    # Mit Tests: Der Simulator fährt schon während des Baus hoch (der Bilder-Test wartete sonst rund 8 min auf den Kaltstart).
    if [ "$1" = bauen-tests ]; then
      (xcrun simctl boot "$UDID" 2>/dev/null || true; xcrun simctl bootstatus "$UDID" -b > "$LAUF/logs/simulator_start.log" 2>&1) &
    fi
    xcodebuild_log bau -project app/Cutr.xcodeproj -scheme Cutr -configuration Debug \
      -destination "id=$UDID" -derivedDataPath "$ABGELEITET" $AKTION
    ;;
  bilder)
    UDID=$(simulator)
    echo "Simulator: $UDID"
    # xcodebuild reicht Umgebungs-Variablen mit TEST_RUNNER_ an den Test weiter (ohne den Vorsatz); als Argument wäre es nur eine Build-Einstellung.
    export TEST_RUNNER_BILDER_ORDNER="$LAUF/bilder"
    # Die Vorführung (Bedien-Test) läuft nur in „video“.
    auswahl_lesen
    echo "Auswahl: ${AUSWAHL:-alle Seiten}"
    export TEST_RUNNER_BILDER_AUSWAHL="$AUSWAHL"
    # Ohne parallele Klone (jeder Klon wäre ein weiterer Kaltstart); der Simulator ist vorher schon oben.
    simulator_bereit "$UDID"
    zeit "simulator bereit"
    # Auftrag D7: Der Bilder-Test zeichnete alle Seiten in einem Prozess; bei über 140 Seiten × 3 Größen lief der Speicher von
    # SwiftUI voll (Lauf 26: „exhausted data space“). Jetzt zeichnet jeder Block (`BilderTests.blockGroesse` Seiten) in einem
    # eigenen xcodebuild-Aufruf, also in einem frischen Prozess. Auftrag VB3: Es gibt nur einen Test `testSeitenBlock`; er liest
    # seinen Block aus `BILDER_BLOCK`. Wie viele Blöcke es gibt, meldet der Test selbst (`bloecke=` in der Zeile `CUTR_BILDER`,
    # gerechnet aus der Zahl der gewählten Seiten): keine Obergrenze für Seiten, keine zweite Zahl hier.
    # Schutz vor zu langen Läufen ist die Zeit, nicht die Seitenzahl: Der Job darf `BILDER_JOB_GRENZE_MIN` (Standard 75) dauern.
    # Vor jedem Block gilt: bisherige Zeit des Jobs (Schritte davor aus _lauf/logs/zeit.txt + dieser Schritt) + Dauer des letzten
    # Blocks + `BILDER_RESERVE_MIN` (Standard 8, für „start“ und „video“ danach) muss unter der Grenze liegen, sonst hört der
    # Schritt sauber auf (rot, mit Namen) statt vom Job abgebrochen zu werden, wobei nichts hochgeladen würde.
    # Teil 1 sind alle übrigen Tests (Katalog-Prüfung, Proben, App-Tests).
    JOB_GRENZE=$(( ${BILDER_JOB_GRENZE_MIN:-75} * 60 ))
    RESERVE=$(( ${BILDER_RESERVE_MIN:-8} * 60 ))
    VORHER=$(awk '{ s += $2 } END { print s + 0 }' "$LAUF/logs/zeit.txt" 2>/dev/null || echo 0)
    BILDER_START=$SECONDS
    LETZTER_BLOCK=0
    GESCHEITERT=""
    # Teile (20.12.): Ein Job schafft in 75 min nur etwa 8 Blöcke; der Katalog wächst darüber hinaus. Darum können mehrere Jobs
    # gleichzeitig zeichnen: Teil T von N zeichnet die Blöcke T, T+N, T+2N … (`BILDER_TEIL`, `BILDER_TEILE`, Standard 0 von 1).
    # Die übrigen Tests laufen nur in Teil 0. Kapazität wächst mit N, die Zeit-Grenze unten schützt weiterhin jeden Job.
    TEIL=${BILDER_TEIL:-0}
    TEILE=${BILDER_TEILE:-1}
    echo "Teil $TEIL von $TEILE"
    if [ "$TEIL" -eq 0 ]; then
      xcodebuild_versuch bilder_test -project app/Cutr.xcodeproj -scheme Cutr -configuration Debug \
          -destination "id=$UDID" -derivedDataPath "$ABGELEITET" -parallel-testing-enabled NO \
          -skip-testing:CutrVorfuehrung -skip-testing:CutrRundgang -skip-testing:CutrBilderTests/BilderTests/testSeitenBlock \
          test-without-building || GESCHEITERT="$GESCHEITERT übrige-Tests"
      zeit "bilder-test (ohne Seiten) fertig"
    fi
    BLOECKE=$((TEIL + 1))
    BLOCK=$TEIL
    while [ "$BLOCK" -lt "$BLOECKE" ]; do
      BISHER=$((VORHER + SECONDS - BILDER_START))
      if [ $((BISHER + LETZTER_BLOCK + RESERVE)) -gt "$JOB_GRENZE" ]; then
        echo "FEHLER: Zeit-Grenze: bisher $((BISHER / 60)) min + letzter Block $((LETZTER_BLOCK / 60)) min + Reserve $((RESERVE / 60)) min > $((JOB_GRENZE / 60)) min; Block $BLOCK von $BLOECKE nicht mehr gestartet (Auswahl in app/bilder_auswahl.txt verkleinern oder BILDER_JOB_GRENZE_MIN anheben)"
        GESCHEITERT="$GESCHEITERT zeit-grenze-vor-block_$BLOCK"
        break
      fi
      BLOCK_START=$SECONDS
      export TEST_RUNNER_BILDER_BLOCK="$BLOCK"
      xcodebuild_versuch "bilder_block_$BLOCK" -project app/Cutr.xcodeproj -scheme Cutr -configuration Debug \
        -destination "id=$UDID" -derivedDataPath "$ABGELEITET" -parallel-testing-enabled NO \
        "-only-testing:CutrBilderTests/BilderTests/testSeitenBlock" test-without-building \
        || GESCHEITERT="$GESCHEITERT block_$BLOCK"
      # Die Zeile des Blocks nennt, wie viele Blöcke es braucht (`bloecke=`); fehlt sie, ist der Block abgestürzt.
      GEMELDET=$(grep -h "CUTR_BILDER block=$BLOCK " "$LAUF/logs/bilder_block_$BLOCK.log" | grep -o 'bloecke=[0-9]*' | tail -n 1 | cut -d= -f2 || true)
      if [ -n "$GEMELDET" ]; then
        BLOECKE=$GEMELDET
        if [ "$BLOECKE" -lt 1 ]; then BLOECKE=1; fi
        if [ "$BLOCK" -ge "$BLOECKE" ]; then echo "Teil $TEIL: Block $BLOCK liegt hinter dem letzten Block ($BLOECKE), nichts zu zeichnen"; fi
      else
        echo "WARNUNG: Block $BLOCK meldete keine Zeile „CUTR_BILDER block=${BLOCK}“; die Zahl der Blöcke bleibt $BLOECKE"
        GESCHEITERT="$GESCHEITERT block_${BLOCK}-ohne-Meldung"
      fi
      LETZTER_BLOCK=$((SECONDS - BLOCK_START))
      zeit "bilder-block $BLOCK von $BLOECKE fertig"
      BLOCK=$((BLOCK + TEILE))
    done
    zeit "bilder-test fertig"
    grep -h "CUTR_BILDER block=" "$LAUF"/logs/bilder_block_*.log || echo "WARNUNG: keine Zeile „CUTR_BILDER block=“ im Log"
    # Seiten, die fehlschlugen, mit Namen (der Test schreibt „Seite ‚<name>‘ (<größe>) fehlgeschlagen“).
    grep -h "Seite ‚.*fehlgeschlagen" "$LAUF"/logs/bilder_block_*.log | sort -u || true
    echo "Bilder:"; find "$LAUF/bilder" -type f | sort
    ANZAHL=$(find "$LAUF/bilder" -maxdepth 1 -name '*__*.png' | wc -l | tr -d ' ')
    if [ "$TEIL" -eq 0 ] && [ "$ANZAHL" -lt 3 ]; then echo "FEHLER: nur $ANZAHL Bilder entstanden"; exit 1; fi
    if [ -n "$GESCHEITERT" ]; then echo "FEHLER: gescheitert sind:$GESCHEITERT (Logs: _lauf/logs/bilder_*.log)"; exit 1; fi
    ;;
  start)
    UDID=$(simulator)
    echo "Simulator: $UDID"
    LOG="$LAUF/logs/start.log"
    APP="$ABGELEITET/Build/Products/Debug-iphonesimulator/Cutr.app"
    if [ ! -d "$APP" ]; then echo "FEHLER: $APP fehlt (zuerst app/ci.sh bauen)"; exit 1; fi
    xcrun simctl boot "$UDID" 2>/dev/null || true
    xcrun simctl bootstatus "$UDID" -b
    xcrun simctl ui "$UDID" appearance dark || true
    xcrun simctl install "$UDID" "$APP"
    : > "$LOG"
    xcrun simctl launch --console-pty "$UDID" "$BUNDLE_ID" > "$LOG" 2>&1 &
    GEFUNDEN=""
    for _ in $(seq 1 30); do
      if grep -q "CUTR_START ok" "$LOG"; then GEFUNDEN=ja; break; fi
      sleep 1
    done
    # Erst das Bild, wenn die Seite steht (Bau 5: nach 1 s war sie noch halb eingeblendet).
    sleep 3
    xcrun simctl io "$UDID" screenshot "$LAUF/logs/start_bild.png" || true
    xcrun simctl terminate "$UDID" "$BUNDLE_ID" || true
    echo "===== Log der App ====="; cat "$LOG"
    if [ -z "$GEFUNDEN" ]; then echo "FEHLER: keine Zeile „CUTR_START ok“ binnen 30 s"; exit 1; fi
    echo "Start ok: $(grep -m 1 -o 'CUTR_START ok.*' "$LOG")"
    ;;
  auswahl)
    auswahl_lesen
    echo "BILDER_AUSWAHL=$AUSWAHL"
    echo "VIDEO=$VIDEO_LAEUFT"
    ;;
  video)
    auswahl_lesen
    if [ "$VIDEO_LAEUFT" != ja ]; then
      echo "Vorführung übersprungen: Auswahl ($AUSWAHL) ohne Zeile +video in app/bilder_auswahl.txt"
      exit 0
    fi
    # Die Vorführung (app/CutrVorfuehrung) bedient die App; währenddessen nimmt simctl den Bildschirm auf.
    # Absprache über leere Dateien in _lauf/video: start (App steht) → aufnahme (Aufnahme läuft) → ende (stoppen).
    UDID=$(simulator)
    echo "Simulator: $UDID"
    VIDEO="$LAUF/video"
    DATEI="$VIDEO/ablauf.mp4"
    LOG="$LAUF/logs/video_test.log"
    AUFNAHME_LOG="$LAUF/logs/video_aufnahme.log"
    rm -f "$VIDEO/start" "$VIDEO/aufnahme" "$VIDEO/ende" "$VIDEO/fehlt.txt" "$VIDEO/ersatz.txt" "$VIDEO"/baum_*.txt "$DATEI" "$VIDEO"/echt_*.png
    simulator_bereit "$UDID"
    xcrun simctl ui "$UDID" appearance dark || true
    zeit "simulator bereit"
    export TEST_RUNNER_VIDEO_ORDNER="$VIDEO"
    xcodebuild -project app/Cutr.xcodeproj -scheme Cutr -configuration Debug \
      -destination "id=$UDID" -derivedDataPath "$ABGELEITET" \
      -parallel-testing-enabled NO \
      -only-testing:CutrVorfuehrung test-without-building > "$LOG" 2>&1 &
    TEST_PID=$!
    # Warten, bis die App steht (höchstens 5 min; der erste Start eines Bedien-Tests dauert).
    for _ in $(seq 1 300); do
      if [ -f "$VIDEO/start" ]; then break; fi
      if ! kill -0 "$TEST_PID" 2>/dev/null; then break; fi
      sleep 1
    done
    if [ ! -f "$VIDEO/start" ]; then
      kill "$TEST_PID" 2>/dev/null || true
      echo "===== letzte Zeilen von video_test.log ====="; tail -n 80 "$LOG"
      echo "FEHLER: die Vorführung ist nicht gestartet (keine Datei start)"
      exit 1
    fi
    : > "$AUFNAHME_LOG"
    # Ein Hintergrund-Befehl erbt in bash „SIGINT ignorieren“; perl stellt das Zeichen wieder her, damit die Aufnahme sauber endet.
    perl -e '$SIG{INT} = "DEFAULT"; exec @ARGV or die "exec: $!"' \
      xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$DATEI" > "$AUFNAHME_LOG" 2>&1 &
    AUFNAHME_PID=$!
    # simctl meldet „Recording started“; höchstens 10 s darauf warten.
    for _ in $(seq 1 50); do
      if grep -q "Recording started" "$AUFNAHME_LOG"; then break; fi
      sleep 0.2
    done
    : > "$VIDEO/aufnahme"
    # Höchstens 30 s: stoppen, sobald die Vorführung „ende“ meldet, spätestens nach 28 s.
    for _ in $(seq 1 56); do
      if [ -f "$VIDEO/ende" ]; then sleep 1; break; fi
      sleep 0.5
    done
    kill -INT "$AUFNAHME_PID" 2>/dev/null || true
    # Endet die Aufnahme nicht binnen 10 s von selbst, hart beenden (dann fehlt vielleicht das Video → FEHLER unten).
    for _ in $(seq 1 50); do
      if ! kill -0 "$AUFNAHME_PID" 2>/dev/null; then break; fi
      sleep 0.2
    done
    kill -TERM "$AUFNAHME_PID" 2>/dev/null || true
    wait "$AUFNAHME_PID" 2>/dev/null || true
    TEST_ENDE=0
    wait "$TEST_PID" || TEST_ENDE=$?
    rm -f "$VIDEO/start" "$VIDEO/aufnahme" "$VIDEO/ende"
    echo "===== Aufnahme ====="; cat "$AUFNAHME_LOG"
    if [ "$TEST_ENDE" -ne 0 ]; then
      echo "===== letzte Zeilen von video_test.log ====="; tail -n 60 "$LOG"
      echo "WARNUNG: xcodebuild (Vorführung) endete mit $TEST_ENDE"
    fi
    if [ -s "$VIDEO/fehlt.txt" ]; then
      echo "WARNUNG: Diese Elemente hat die Vorführung nicht gefunden (ihr Schritt fehlt im Video):"; cat "$VIDEO/fehlt.txt"
    fi
    if [ ! -s "$DATEI" ]; then echo "FEHLER: kein Video entstanden ($DATEI)"; exit 1; fi
    if [ -s "$VIDEO/ersatz.txt" ]; then
      echo "HINWEIS: Hier half sich die Vorführung über Beschriftung oder Ersatz-Punkt:"; cat "$VIDEO/ersatz.txt"
    fi
    zeit "video fertig"
    echo "Video: $DATEI ($(wc -c < "$DATEI" | tr -d ' ') Bytes)"
    echo "Bildschirm-Fotos:"; find "$VIDEO" -maxdepth 1 -name 'echt_*.png' | sort
    ;;
  rundgang)
    # Auftrag RG: Der Rundgang (app/CutrRundgang) bedient die echte App wie ein Mensch: leerer Speicher, Start-Schalter
    # -rundgang (nur Debug-Bau: Test-Konto, nachgebauter Server im Speicher), Rechte vorher erteilt. Ergebnis: _lauf/rundgang/
    # (nummerierte Fotos, rundgang.md). Höchstens RUNDGANG_GRENZE_MIN (Standard 30; RG2: der gemietete Mac ist langsam) Minuten, dann hart beendet; rundgang.md
    # schreibt der Test nach jedem Schritt neu, also bleibt auch dann ein Bericht. Rot, wenn ein Weg nicht durchgeht.
    UDID=$(simulator)
    echo "Simulator: $UDID"
    GRENZE=$(( ${RUNDGANG_GRENZE_MIN:-30} * 60 ))
    RUNDGANG="$LAUF/rundgang"
    LOG="$LAUF/logs/rundgang_test.log"
    APP="$ABGELEITET/Build/Products/Debug-iphonesimulator/Cutr.app"
    if [ ! -d "$APP" ]; then echo "FEHLER: $APP fehlt (zuerst app/ci.sh bauen-tests)"; exit 1; fi
    rm -rf "$RUNDGANG"; mkdir -p "$RUNDGANG"
    # Bildschirm-Tastatur statt Mac-Tastatur (typeText braucht sie); gilt für Simulatoren, die danach starten.
    defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool false || true
    simulator_bereit "$UDID"
    xcrun simctl ui "$UDID" appearance dark || true
    # Wie neu installiert: App und Schlüsselbund weg, dann installieren und die Rechte erteilen (Fotos für „Film sichern“).
    # RG2 (Nachtrag 5): Keine Einführungen und Vorschläge der Tastatur („Speed up your typing“), keine Autokorrektur.
    for schluessel in DidShowContinuousPathIntroduction DidShowGestureKeyboardIntroduction         KeyboardDidShowProductivityTutorial UIKeyboardDidShowInternationalInfoIntroduction; do
      xcrun simctl spawn "$UDID" defaults write com.apple.keyboard.preferences "$schluessel" -bool true || true
      xcrun simctl spawn "$UDID" defaults write com.apple.Preferences "$schluessel" -bool true || true
    done
    for schluessel in KeyboardContinuousPathEnabled KeyboardPrediction KeyboardAutocorrection KeyboardShowPredictionBar; do
      xcrun simctl spawn "$UDID" defaults write com.apple.Preferences "$schluessel" -bool false || true
    done
    xcrun simctl uninstall "$UDID" "$BUNDLE_ID" || true
    xcrun simctl keychain "$UDID" reset || true
    xcrun simctl install "$UDID" "$APP"
    # (Eine Kamera-Frage kennt simctl privacy nicht; der Simulator fragt danach auch nicht.)
    # Auftrag AF: „photos“ (lesen und schreiben) zuletzt; Versuch, falls „photos-add“ (nur hinzufügen) es wieder einschränkt.
    for recht in microphone photos-add photos; do
      xcrun simctl privacy "$UDID" grant "$recht" "$BUNDLE_ID" || echo "WARNUNG: Recht $recht nicht erteilt"
    done
    # RG2 (Nachtrag 2): Zeiten misst die App selbst (Protokoll, Zeilen „[zeit]“ und „[haupt-faden]“).
    # RG3: Der Test gibt der App beim Start einen festen Ort neben den Fotos mit (nur Debug-Bau); der Daten-Ordner der App war beim
    # Teststart nicht sicher bekannt. Er bleibt nur Rückfall zum Lesen, falls die App den festen Ort nicht beschreiben kann.
    export TEST_RUNNER_RUNDGANG_PROTOKOLL="$RUNDGANG/protokoll.txt"
    DATEN=$(xcrun simctl get_app_container "$UDID" "$BUNDLE_ID" data 2>/dev/null || true)
    if [ -n "$DATEN" ]; then export TEST_RUNNER_RUNDGANG_PROTOKOLL_APP="$DATEN/Documents/Cutr-Fehlerbericht.txt"; fi
    zeit "simulator bereit"
    # Der Test teilt seine Zeit nach dieser Frist ein (Rest der Grenze minus 90 s für Start und Ende von xcodebuild).
    FRIST=$(( GRENZE - (SECONDS - SCHRITT_START) - 90 ))
    if [ "$FRIST" -lt 120 ]; then FRIST=120; fi
    export TEST_RUNNER_RUNDGANG_ORDNER="$RUNDGANG"
    # Auftrag AF: Darf die App Fotos trotzdem nicht lesen, misst der Test den gesicherten Film in diesem Ordner selbst nach.
    export TEST_RUNNER_RUNDGANG_FOTOS="$HOME/Library/Developer/CoreSimulator/Devices/$UDID/data/Media/DCIM"
    export TEST_RUNNER_RUNDGANG_FRIST="$FRIST"
    export TEST_RUNNER_RUNDGANG_FAKTOR="${RUNDGANG_FAKTOR:-1}"
    echo "Rundgang: Frist $FRIST s, Grenze des Schritts $((GRENZE / 60)) min"
    # Auftrag AS: Marke für „neuer als der Start“: Absturzberichte dieses Laufs werden danach eingesammelt.
    ABSTURZ_MARKE="$LAUF/logs/rundgang_start.marke"
    mkdir -p "$LAUF/logs"; touch "$ABSTURZ_MARKE"
    xcodebuild -project app/Cutr.xcodeproj -scheme Cutr -configuration Debug \
      -destination "id=$UDID" -derivedDataPath "$ABGELEITET" -parallel-testing-enabled NO \
      -test-timeouts-enabled YES -default-test-execution-time-allowance "$((FRIST + 60))" \
      -maximum-test-execution-time-allowance "$((FRIST + 60))" \
      -only-testing:CutrRundgang test-without-building > "$LOG" 2>&1 &
    TEST_PID=$!
    # Wächter: nur der eigene xcodebuild (PID von oben), nie über ein Muster.
    ABGEBROCHEN=""
    while kill -0 "$TEST_PID" 2>/dev/null; do
      if [ $((SECONDS - SCHRITT_START)) -ge "$GRENZE" ]; then
        echo "FEHLER: Rundgang nach $((GRENZE / 60)) min hart beendet"
        kill -TERM "$TEST_PID" 2>/dev/null || true
        sleep 5
        kill -KILL "$TEST_PID" 2>/dev/null || true
        ABGEBROCHEN=ja
        break
      fi
      sleep 2
    done
    TEST_ENDE=0
    wait "$TEST_PID" 2>/dev/null || TEST_ENDE=$?
    zeit "rundgang fertig"
    # Auftrag AS: Absturzberichte (Apps im Simulator schreiben sie auf dem Mac nach ~/Library/Logs/DiagnosticReports) dieses
    # Laufs nach _lauf/rundgang/abstuerze/ und lesbar ans Ende von rundgang.md. Kein Bericht ist kein Fehler.
    ABSTUERZE="$RUNDGANG/abstuerze"
    mkdir -p "$ABSTUERZE"
    for ordner in "$HOME/Library/Logs/DiagnosticReports" "$HOME/Library/Logs/DiagnosticReports/Retired"; do
      [ -d "$ordner" ] || continue
      find "$ordner" -maxdepth 1 -type f \( -name 'Cutr*.ips' -o -name 'Cutr*.crash' \) -newer "$ABSTURZ_MARKE" \
        -exec cp {} "$ABSTUERZE/" \; 2>/dev/null || true
    done
    ABSTURZ_ZAHL=$(find "$ABSTUERZE" -maxdepth 1 -type f \( -name 'Cutr*.ips' -o -name 'Cutr*.crash' \) | wc -l | tr -d ' ')
    if [ -s "$RUNDGANG/rundgang.md" ]; then
      node werkzeug/absturz_lesbar.mjs "$ABSTUERZE" "$RUNDGANG/rundgang.md" > /dev/null 2>&1 \
        || echo "WARNUNG: Absturzberichte nicht lesbar gemacht (node fehlt?); sie liegen in $ABSTUERZE"
    fi
    echo "Absturzberichte dieses Laufs: $ABSTURZ_ZAHL"
    echo "===== Schritte (CUTR_RUNDGANG) ====="; grep -h "CUTR_RUNDGANG" "$LOG" || echo "(keine Zeile CUTR_RUNDGANG)"
    if [ -s "$RUNDGANG/rundgang.md" ]; then
      echo "===== _lauf/rundgang/rundgang.md ====="; cat "$RUNDGANG/rundgang.md"
    else
      echo "===== letzte Zeilen von rundgang_test.log ====="; tail -n 80 "$LOG"
      echo "FEHLER: kein rundgang.md entstanden"
      exit 1
    fi
    echo "Fotos: $(find "$RUNDGANG" -maxdepth 1 -name '*.png' | wc -l | tr -d ' ')"
    if [ -n "$ABGEBROCHEN" ]; then exit 1; fi
    if [ "$ABSTURZ_ZAHL" -gt 0 ]; then
      echo "FEHLER: Die App ist abgestürzt ($ABSTURZ_ZAHL Bericht(e), lesbar am Ende von rundgang.md)"
      exit 1
    fi
    if [ "$TEST_ENDE" -ne 0 ]; then
      echo "===== Fehler laut xcodebuild ====="; grep -E "error:|failed" "$LOG" | tail -n 30 || true
      echo "FEHLER: Rundgang rot (Ende-Code $TEST_ENDE) – welcher Weg wo stehen blieb, steht oben in rundgang.md"
      exit 1
    fi
    ;;
  ohne-rundgang)
    # Auftrag RG: Beweis, dass der Release-Bau den Start-Schalter nicht enthält. Ohne Argument baut dieser Schritt die App
    # in Release für den Simulator (ohne Signierung); mit Argument prüft er die angegebene .ipa (Codemagic, nach build-ipa).
    # Gegenprobe: Im Debug-Bau (falls vorhanden) müssen dieselben Zeichenketten stehen, sonst sucht die Prüfung falsch.
    MERKMALE=("rundgang.beispiel.test" "app.cutr.sitzung.rundgang" "CUTR_RUNDGANG" "-rundgang-frisch" "RundgangNetz" "RUNDGANG_PROTOKOLL")
    if [ -n "${2:-}" ]; then
      PRUEF="$LAUF/ohne_rundgang"
      rm -rf "$PRUEF"; mkdir -p "$PRUEF"
      unzip -q -o "$2" -d "$PRUEF"
      RELEASE=$(find "$PRUEF/Payload" -maxdepth 1 -name '*.app' | head -n 1)
    else
      UDID=$(simulator)
      xcodebuild_log release_bau -project app/Cutr.xcodeproj -scheme Cutr -configuration Release \
        -destination "id=$UDID" -derivedDataPath "$ABGELEITET" CODE_SIGNING_ALLOWED=NO build
      RELEASE="$ABGELEITET/Build/Products/Release-iphonesimulator/Cutr.app"
    fi
    if [ ! -d "$RELEASE" ]; then echo "FEHLER: Release-App fehlt ($RELEASE)"; exit 1; fi
    DEBUG_APP="$ABGELEITET/Build/Products/Debug-iphonesimulator/Cutr.app"
    GEFUNDEN=""
    for merkmal in "${MERKMALE[@]}"; do
      if grep -r -a -l -F -- "$merkmal" "$RELEASE" > /dev/null 2>&1; then
        echo "FEHLER: „${merkmal}“ steht im Release-Bau: $(grep -r -a -l -F -- "$merkmal" "$RELEASE" | head -n 3 | tr '\n' ' ')"
        GEFUNDEN=ja
      else
        echo "ok: „${merkmal}“ fehlt im Release-Bau"
      fi
      if [ -d "$DEBUG_APP" ]; then
        if grep -r -a -l -F -- "$merkmal" "$DEBUG_APP" > /dev/null 2>&1; then
          echo "   Gegenprobe ok: steht im Debug-Bau"
        else
          echo "WARNUNG: Gegenprobe: „${merkmal}“ fehlt auch im Debug-Bau (Merkmal veraltet?)"
        fi
      fi
    done
    if [ -n "$GEFUNDEN" ]; then exit 1; fi
    echo "Release-Bau ohne Rundgang: bewiesen ($RELEASE)"
    ;;
  *)
    echo "Aufruf: app/ci.sh projekt|bauen|bauen-tests|bilder|auswahl|start|video|rundgang|ohne-rundgang [.ipa]" >&2
    exit 2
    ;;
esac
