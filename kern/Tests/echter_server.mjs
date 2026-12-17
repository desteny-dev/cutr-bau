// Auftrag 11: startet den Server lokal (wie die Server-Tests: frische lokale DB, Test-Postfach, nichts bei Cloudflare)
// und lässt dann die Swift-Tests „EchterServer“ dagegen laufen.
// Aufruf (Repo-Wurzel, nach `npm ci` in server/): node kern/Tests/echter_server.mjs
// Die Swift-Tests bekommen DREH_SERVER (Adresse des Servers) und DREH_POSTFACH (kleiner Helfer, der den Code aus dem
// Test-Postfach liefert; der Schlüssel des Postfachs bleibt hier und erscheint nirgends).
import { spawn } from "node:child_process";
import http from "node:http";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { starten } from "../../server/test/lauf.mjs";

const kern = join(dirname(fileURLToPath(import.meta.url)), "..");
const server = await starten();
console.log("Server läuft lokal auf", server.basis);

// Je E-Mail: wie viele Nachrichten schon abgeholt wurden (ein zweiter Code muss eine neue Nachricht sein).
const abgeholt = new Map();
const helfer = http.createServer(async (anfrage, antwort) => {
  const url = new URL(anfrage.url, "http://127.0.0.1");
  if (url.pathname !== "/code") { antwort.statusCode = 404; antwort.end(); return; }
  const email = url.searchParams.get("an") ?? "";
  try {
    for (let i = 0; i < 50; i++) {
      const { code, anzahl } = await server.code(email);
      if (anzahl > (abgeholt.get(email) ?? 0)) {
        abgeholt.set(email, anzahl);
        antwort.end(code);
        return;
      }
      await new Promise(f => setTimeout(f, 200));
    }
    throw new Error("Kein neuer Code für " + email);
  } catch (fehler) {
    antwort.statusCode = 500;
    antwort.end(String(fehler));
  }
});
await new Promise(f => helfer.listen(0, "127.0.0.1", f));
const postfach = `http://127.0.0.1:${helfer.address().port}`;

const kind = spawn("swift", ["test", "--package-path", kern, "--filter", "EchterServer"], {
  stdio: "inherit",
  env: { ...process.env, DREH_SERVER: server.basis, DREH_POSTFACH: postfach },
});
const ende = await new Promise(f => kind.on("exit", (code, signal) => f(code ?? (signal ? 1 : 0))));
helfer.close();
await server.beenden();
console.log(ende === 0 ? "Echter Server: grün" : `Echter Server: rot (Ende-Code ${ende})`);
process.exit(ende);
