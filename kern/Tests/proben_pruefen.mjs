// FKA (M5): prüft die kaputten Kern-Proben in kern/Tests/Proben/falsch/ gegen das Daten-Format in schema/.
// Jede Probe muss abgelehnt werden. Der Swift-Test „PruefenTests“ prüft dieselben Dateien gegen den Kern
// (`maengel`): so urteilen Kern und Daten-Format an denselben Dokumenten gleich.
// Aufruf (Repo-Wurzel, einmal vorher `npm install --prefix schema`): node kern/Tests/proben_pruefen.mjs
// Ende-Code 0 = alle Proben abgelehnt, 1 = mindestens eine angenommen (oder kein Schema).
import { readFileSync, readdirSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';

const hier = dirname(fileURLToPath(import.meta.url));
const schemaOrdner = join(hier, '..', '..', 'schema');
const ausSchema = createRequire(join(schemaOrdner, 'package.json'));
const Ajv2020 = ausSchema('ajv/dist/2020.js').default;
const addFormats = ausSchema('ajv-formats').default;

const ajv = new Ajv2020({ allErrors: true, strict: true });
addFormats(ajv);
const dateien = readdirSync(schemaOrdner).filter((n) => n.endsWith('.schema.json')).sort();
for (const name of dateien) ajv.addSchema(JSON.parse(readFileSync(join(schemaOrdner, name), 'utf8')));

const probenOrdner = join(hier, 'Proben', 'falsch');
let fehler = 0;
for (const name of readdirSync(probenOrdner).filter((n) => n.endsWith('.json')).sort()) {
  const ding = name.split('__')[0];
  const schema = JSON.parse(readFileSync(join(schemaOrdner, `${ding}.schema.json`), 'utf8'));
  const pruefe = ajv.getSchema(schema.$id);
  if (!pruefe) { console.log(`  ✗ ${name}: kein Schema für „${ding}“`); fehler++; continue; }
  if (pruefe(JSON.parse(readFileSync(join(probenOrdner, name), 'utf8')))) {
    console.log(`  ✗ ${name}: angenommen, sollte abgelehnt werden`);
    fehler++;
  } else {
    console.log(`  ✓ ${name}: abgelehnt (${pruefe.errors.map((f) => `${f.instancePath || '/'} ${f.message}`).join('; ')})`);
  }
}
if (fehler > 0) { console.log(`ROT: ${fehler} Fehler.`); process.exit(1); }
console.log('GRÜN: alle Kern-Proben vom Daten-Format abgelehnt.');
