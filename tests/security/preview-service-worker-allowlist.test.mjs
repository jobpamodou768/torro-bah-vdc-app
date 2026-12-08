import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const worker = await readFile(new URL("../../preview/sw-v95.js", import.meta.url), "utf8");
const html = await readFile(new URL("../../preview/index.html", import.meta.url), "utf8");

function fetchHandler() {
  const start = worker.indexOf('self.addEventListener("fetch"');
  assert.notEqual(start, -1, "missing service-worker fetch handler");
  return worker.slice(start);
}

test("runtime cache is derived from the explicit precache asset list", () => {
  assert.match(worker, /const STATIC_PATHS = new Set\\(FILES\\.map\\(path => new URL\\(path, self\\.location\\.href\\)\\.pathname\\)\\)/);
  for (const asset of [
    "./index.html", "./styles-v60.css", "./app-v80.js", "./config-v51.js",
    "./qrcode-generator.js", "./qr-canvas-adapter.js",
    "./manifest.webmanifest", "./assets/torro-bah-vdc-icon.svg"
  ]) assert.ok(worker.includes('"'+asset+'"'), `missing static asset: ${asset}`);
});

test("every local asset referenced by the active preview HTML is precached", () => {
  const filesMatch = worker.match(/const FILES = \\[([\\s\\S]*?)\\];/);
  assert.ok(filesMatch, "missing FILES declaration");
  const precache = filesMatch[1];
  const references = [
    ...[...html.matchAll(/(?:src|href)="([^"]+)"/g)].map(match => match[1])
  ].filter(path => !/^(?:https?:|data:|#|mailto:)/i.test(path));
  for (const path of references) {
    const normalized = path.startsWith("./") ? path : "./"+path;
    assert.ok(precache.includes('"'+normalized+'"'), `active HTML asset is not precached: ${path}`);
  }
});

test("unknown same-origin paths bypass Cache Storage", () => {
  const handler = fetchHandler();
  const guard = handler.indexOf("if (!STATIC_PATHS.has(url.pathname)) return;");
  const respond = handler.indexOf("event.respondWith(");
  assert.notEqual(guard, -1, "missing static-path allowlist guard");
  assert.notEqual(respond, -1, "missing static asset response handler");
  assert.ok(guard < respond, "cache interception must occur only after allowlist validation");
  assert.match(handler, /if \\(request\\.method !== "GET"\\) return/);
  assert.match(handler, /if \\(url\\.origin !== self\\.location\\.origin\\) return/);
});

test("only successful allowlisted responses are written to Cache Storage", () => {
  const handler = fetchHandler();
  assert.match(handler, /if \\(response && response\\.ok\\) await cache\\.put\\(request, response\\.clone\\(\\)\\)/);
  // Cache versions are deliberately monotonic and may change as assets are added.
  assert.match(worker, /const CACHE = CACHE_PREFIX \\+ "v\\d+"/);
});
