#!/usr/bin/env node
// Auftrag AS: Macht die Absturzberichte eines Rundgangs lesbar und hängt sie an rundgang.md an.
// Aufruf (app/ci.sh rundgang): node werkzeug/absturz_lesbar.mjs <Ordner mit .ips/.crash> <rundgang.md>
// .ips (seit iOS 15): erste Zeile ein JSON-Kopf, der Rest ein JSON-Körper (exception, termination, asi, faultingThread,
// threads[].frames[], usedImages[]). .crash (alte Text-Form): die ersten Zeilen bis zum abgestürzten Faden.
// Gibt es keinen Bericht, steht „(keiner)“ da. Endet immer mit 0 (ein Fehler hier darf den Lauf nicht verdecken).
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HOECHSTENS_BILDER = 20;

export function ipsLesen(text) {
  const umbruch = text.indexOf('\n');
  const kopfText = umbruch < 0 ? text : text.slice(0, umbruch);
  const koerperText = umbruch < 0 ? '' : text.slice(umbruch + 1);
  let kopf = {};
  let koerper = {};
  try { kopf = JSON.parse(kopfText); } catch { kopf = {}; }
  try { koerper = JSON.parse(koerperText); } catch { koerper = {}; }
  return { kopf, koerper };
}

function bildZeile(bild, bilder, nr) {
  const name = bilder[bild.imageIndex]?.name ?? '?';
  const wo = bild.symbol
    ? `${bild.symbol}${bild.symbolLocation !== undefined ? ' + ' + bild.symbolLocation : ''}`
    : `+${bild.imageOffset ?? '?'}`;
  const datei = bild.sourceFile ? ` (${bild.sourceFile}${bild.sourceLine ? ':' + bild.sourceLine : ''})` : '';
  return `${String(nr).padStart(2, ' ')}  ${name}  ${wo}${datei}`;
}

export function ipsAlsText(name, text) {
  const { kopf, koerper } = ipsLesen(text);
  const zeilen = [`### ${name}`, ''];
  const app = koerper.procName ?? kopf.app_name ?? kopf.name ?? '?';
  zeilen.push(`- Programm: ${app}${kopf.app_version ? ' ' + kopf.app_version : ''}${kopf.build_version ? ' (' + kopf.build_version + ')' : ''}`);
  if (kopf.timestamp || koerper.captureTime) zeilen.push(`- Zeit: ${kopf.timestamp ?? koerper.captureTime}`);
  const e = koerper.exception;
  if (e) {
    zeilen.push(`- Ausnahme: ${[e.type, e.signal, e.codes, e.subtype].filter(Boolean).join(' · ')}`);
  }
  const t = koerper.termination;
  if (t) {
    const gruende = Array.isArray(t.reasons) ? t.reasons.join(' / ') : '';
    zeilen.push(`- Ende: ${[t.namespace, t.indicator, gruende, t.byProc ? 'durch ' + t.byProc : ''].filter(Boolean).join(' · ')}`);
  }
  // Swift-Fehler („Fatal error: …“) und Meldungen von Apple stehen unter asi (application specific information).
  const asi = koerper.asi;
  if (asi && typeof asi === 'object') {
    for (const [wer, meldungen] of Object.entries(asi)) {
      const liste = Array.isArray(meldungen) ? meldungen : [String(meldungen)];
      for (const m of liste) zeilen.push(`- Meldung (${wer}): ${String(m).trim()}`);
    }
  }
  const bilder = Array.isArray(koerper.usedImages) ? koerper.usedImages : [];
  const faeden = Array.isArray(koerper.threads) ? koerper.threads : [];
  let nr = Number.isInteger(koerper.faultingThread) ? koerper.faultingThread : faeden.findIndex((f) => f.triggered);
  if (nr < 0) nr = 0;
  const faden = faeden[nr];
  if (faden) {
    const art = [faden.name, faden.queue].filter(Boolean).join(' · ');
    zeilen.push('', `Abgestürzter Faden ${nr}${art ? ' (' + art + ')' : ''}:`, '', '```');
    (faden.frames ?? []).slice(0, HOECHSTENS_BILDER).forEach((b, i) => zeilen.push(bildZeile(b, bilder, i)));
    zeilen.push('```');
  }
  if (Array.isArray(koerper.lastExceptionBacktrace) && koerper.lastExceptionBacktrace.length) {
    zeilen.push('', 'Letzte Ausnahme (Objective-C):', '', '```');
    koerper.lastExceptionBacktrace.slice(0, HOECHSTENS_BILDER).forEach((b, i) => zeilen.push(bildZeile(b, bilder, i)));
    zeilen.push('```');
  }
  if (!e && !faden) zeilen.push('- (Bericht nicht lesbar; die Datei liegt im Ordner abstuerze/)');
  return zeilen.join('\n');
}

export function crashAlsText(name, text) {
  const alle = text.split('\n');
  const ende = alle.findIndex((z, i) => i > 0 && /^Thread \d+ crashed/i.test(z));
  const bis = ende < 0 ? 60 : Math.min(alle.length, ende + HOECHSTENS_BILDER + 1);
  return [`### ${name}`, '', '```', ...alle.slice(0, bis), '```'].join('\n');
}

export function abschnitt(ordner) {
  const dateien = fs.existsSync(ordner)
    ? fs.readdirSync(ordner).filter((n) => /\.(ips|crash)$/.test(n)).sort()
    : [];
  const teile = ['', '## Absturzberichte', ''];
  if (!dateien.length) {
    teile.push('(keiner)');
    return { text: teile.join('\n') + '\n', zahl: 0 };
  }
  teile.push(`${dateien.length} Bericht(e), Dateien in abstuerze/.`, '');
  for (const n of dateien) {
    let text = '';
    try { text = fs.readFileSync(path.join(ordner, n), 'utf8'); } catch (fehler) { text = ''; }
    teile.push(n.endsWith('.ips') ? ipsAlsText(n, text) : crashAlsText(n, text), '');
  }
  return { text: teile.join('\n') + '\n', zahl: dateien.length };
}

const istHaupt = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (istHaupt) {
  const [ordner, md] = process.argv.slice(2);
  try {
    const { text, zahl } = abschnitt(ordner ?? '.');
    if (md && fs.existsSync(md)) fs.appendFileSync(md, text);
    process.stdout.write(text);
    console.log(`Absturzberichte: ${zahl}`);
  } catch (fehler) {
    console.log(`WARNUNG: Absturzberichte nicht lesbar: ${fehler.message}`);
  }
}
