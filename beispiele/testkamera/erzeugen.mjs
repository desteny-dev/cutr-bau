// Erzeugt die erfundenen Beispiele für Auftrag VG1 (Probe am iPhone) in beispiele/testkamera/ mit ffmpeg:
//   testvideo.mp4        Test-Video für die Simulator-Kamera (Vorschau, wird beim „Aufnehmen“ kopiert), 30 s, ohne Ton
//   ergebnis/clip.mov    ein Durchgang wie ihn das iPhone liefert: 8 s, 25 Bilder/s, zwei Pieps (1 kHz, 0,2 s)
//   ergebnis/ereignisse.jsonl, transkript.json, messung.json
// Alles erfunden. Feste Kennungen (aus Namen abgeleitet): immer dasselbe Ergebnis.
// Aufruf aus dem Repo: node beispiele/testkamera/erzeugen.mjs   (braucht ffmpeg im Pfad oder FFMPEG)
import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ordner = dirname(fileURLToPath(import.meta.url));
const ergebnis = join(ordner, 'ergebnis');
const ffmpeg = process.env.FFMPEG ?? 'ffmpeg';
mkdirSync(ergebnis, { recursive: true });

function kennung(name) {
  const h = createHash('sha256').update('slate-testkamera:' + name).digest('hex').split('');
  h[12] = '4';
  h[16] = ['8', '9', 'a', 'b'][parseInt(h[16], 16) % 4];
  const s = h.join('');
  return `${s.slice(0, 8)}-${s.slice(8, 12)}-${s.slice(12, 16)}-${s.slice(16, 20)}-${s.slice(20, 32)}`;
}

function lauf(argumente) {
  const r = spawnSync(ffmpeg, ['-hide_banner', '-loglevel', 'error', '-y', ...argumente], { encoding: 'utf8' });
  if (r.error) throw r.error;
  if (r.status !== 0) throw new Error(`ffmpeg Ende-Code ${r.status}: ${r.stderr}`);
}

const bild = (dauer) => ['-f', 'lavfi', '-i', `testsrc2=size=640x360:rate=25:duration=${dauer}`];
const kodieren = ['-c:v', 'libx264', '-preset', 'veryfast', '-crf', '32', '-pix_fmt', 'yuv420p'];

// 1. Test-Video für den Simulator. Länger als jede Aufnahme im Rundgang: Eine echte Datei ist so lang wie gedreht; mit 6 s fehlte
//    nach einem „Nochmal“ das Ende (Auftrag AF).
lauf([...bild(30), ...kodieren, '-an', join(ordner, 'testvideo.mp4')]);

// 2. Der Clip eines Durchgangs: Pieps bei 1,020 s und 7,035 s im Ton (das Gerät braucht etwas, bis der Piep im Ton steht).
const PIEP_IM_TON_MS = [1020, 7035];
const piep = PIEP_IM_TON_MS.map((ms) => `between(t,${ms / 1000},${ms / 1000 + 0.2})`).join('+');
lauf([
  ...bild(8),
  '-f', 'lavfi', '-i', `aevalsrc=exprs='0.5*sin(2*PI*1000*t)*(${piep})':s=48000:d=8`,
  ...kodieren, '-c:a', 'aac', '-b:a', '64k', '-shortest', join(ergebnis, 'clip.mov'),
]);

// 3. Ereignisse (Zeiten in ms ab Start der Aufnahme; die Pieps wurden bei 1000 und 7000 ms „gespielt“).
const dreh = kennung('dreh');
const geraet = kennung('geraet');
const ereignisArten = [
  ['aufnahme_start', 0, {}],
  ['ton_marke', 1000, { stelle: 'start' }],
  ['stelle_im_text', 2500, { satz: 1 }],
  ['stelle_im_text', 6000, { satz: 2 }],
  ['merken', 6500, {}],
  ['ton_marke', 7000, { stelle: 'stopp' }],
  ['aufnahme_ende', 7800, {}],
];
const zeilen = ereignisArten.map(([art, zeit_ms, daten], i) => JSON.stringify({
  art, daten, dreh_id: dreh, geraet_id: geraet, id: kennung('ereignis' + i), schema_version: 1, zeit_ms,
}));
writeFileSync(join(ergebnis, 'ereignisse.jsonl'), zeilen.join('\n') + '\n');

// 4. Transkript: die ersten Wörter des Probetexts, ein Wort falsch gehört, ein Wort fehlt.
const text = readFileSync(join(ordner, '..', '..', 'app', 'Cutr', 'Probe', 'probetext_en.txt'), 'utf8');
const woerter = text.split(/\s+/).filter(Boolean).slice(0, 12).map((w) => w.replace(/[^A-Za-z']/g, ''));
woerter[3] = 'chanel';            // falsch gehört (Kanal → chanel)
woerter.splice(7, 1);             // „want“ überhört
const transkript = {
  id: kennung('transkript'),
  schema_version: 1,
  clip_id: kennung('clip'),
  sprache: 'en',
  woerter: woerter.map((wort, i) => ({ wort, von_ms: 1500 + i * 400, bis_ms: 1500 + i * 400 + 350 })),
};
writeFileSync(join(ergebnis, 'transkript.json'), JSON.stringify(transkript, null, 2) + '\n');

// 5. Messung (erfundene Zahlen).
const messung = {
  schema_version: 1,
  geraet: 'iPhone (erfunden)',
  system: 'iOS 26 (erfunden)',
  breite: 3840,
  hoehe: 2160,
  bildrate: 25,
  codec: 'hevc',
  ist_ziel: true,
  weg: 'A',
  sprache: 'en',
  dateiname: 'clip.mov',
  dauer_ms: 8000,
  dateigroesse_bytes: statSync(join(ergebnis, 'clip.mov')).size,
  akku_vorher: 80,
  akku_nachher: 79,
  hitze: [{ zeit_ms: 0, stufe: 'normal' }],
  verlorene_bilder: 0,
};
writeFileSync(join(ergebnis, 'messung.json'), JSON.stringify(messung, null, 2) + '\n');
console.log('Beispiele für VG1 erzeugt in', ordner);
