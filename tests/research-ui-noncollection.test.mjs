import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const researchUiPath = new URL("../preview/research-v1.js", import.meta.url);
const researchUi = await readFile(researchUiPath, "utf8");
const serviceWorkerPath = new URL("../preview/sw-v95.js", import.meta.url);
const serviceWorker = await readFile(serviceWorkerPath, "utf8");

test("research UI remains explicitly non-collecting", () => {
  assert.match(researchUi, /non-collecting UI prototype/i);
  assert.match(researchUi, /data collection is not enabled/i);
  assert.match(researchUi, /does not collect, save, sync or publish/i);
  assert.match(researchUi, /Nothing entered here is stored or transmitted/i);
  assert.match(researchUi, /Live approvals are locked/i);
  assert.match(researchUi, /No calculated statistics are available in this preview/i);
  assert.match(researchUi, /Calculate draft statistics/i);
  assert.match(researchUi, /researchStatsStudy[\s\S]*disabled/i);
  assert.match(researchUi, /Sensitive questions, free-text answers and exact location values are excluded/i);
  assert.match(researchUi, /Draft questionnaire areas/);
  assert.match(researchUi, /Draft questionnaire catalogue/);
  assert.match(researchUi, /Draft — not approved for fieldwork/);
  assert.doesNotMatch(researchUi, /Approved questionnaire areas/);
  assert.doesNotMatch(researchUi, /Approved questionnaire catalogue/);
  assert.match(researchUi, /data-research-page="studies"/);
  assert.match(researchUi, /data-research-panel="studies"/);
  assert.match(researchUi, /No registered studies are connected/i);
  assert.match(researchUi, /data-research-page="calculation-review"/);
  assert.match(researchUi, /data-research-page="data-sources"/);
  assert.match(researchUi, /data-research-panel="data-sources"/);
  assert.match(researchUi, /Free public statistics and research sources/);
  assert.match(researchUi, /external context is not village data/i);
  assert.match(researchUi, /gbosdata\.org/);
  assert.match(researchUi, /microdata\.gbosdata\.org/);
  assert.match(researchUi, /unstats\.un\.org/);
  assert.match(researchUi, /data\.who\.int/);
  assert.match(researchUi, /target="_blank" rel="noopener noreferrer"/);
  assert.match(researchUi, /A public catalogue does not mean every underlying microdata file is freely downloadable/);
  assert.match(researchUi, /No calculation snapshots are available/i);
  assert.match(researchUi, /Generating a calculation cannot approve a finding/i);
  assert.match(researchUi, /Publication requires its own disclosure review/i);
  assert.match(researchUi, /disabled aria-disabled="true"/);
  assert.match(researchUi, /researchStudyPreviewForm/);
  assert.match(researchUi, /This preview only checks field formats/i);
  assert.match(researchUi, /No study was created, saved or transmitted/i);
  assert.match(researchUi, /researchStudyPreviewResult/);
});

test("research UI has no direct persistence, network or device-storage APIs", () => {
  const forbidden = [
    /localStorage\s*\./i,
    /sessionStorage\s*\./i,
    /indexedDB\s*\./i,
    /caches\s*\./i,
    /\bfetch\s*\(/i,
    /\bXMLHttpRequest\b/i,
    /\bWebSocket\s*\(/i,
    /\bsendBeacon\s*\(/i,
    /supabaseClient/i,
    /navigator\.serviceWorker/i
  ];
  for (const pattern of forbidden) {
    assert.doesNotMatch(researchUi, pattern, `research preview must not use ${pattern}`);
  }
});

test("active service worker caches only its explicit static asset allowlist", () => {
  assert.match(serviceWorker, /const STATIC_PATHS = new Set\(FILES\.map/);
  assert.match(serviceWorker, /if \(!STATIC_PATHS\.has\(url\.pathname\)\) return/);
  assert.match(serviceWorker, /if \(request\.method !== "GET"\) return/);
  assert.match(serviceWorker, /if \(url\.origin !== self\.location\.origin\) return/);
  assert.match(serviceWorker, /const CACHE = CACHE_PREFIX \+ "v110"/);
});

test("external statistics and pairwise comparison workspaces are present but safely locked", () => {
  assert.match(researchUi, /data-research-page="external-register"/);
  assert.match(researchUi, /data-research-panel="external-register"/);
  assert.match(researchUi, /data-research-page="comparisons"/);
  assert.match(researchUi, /data-research-panel="comparisons"/);
  assert.match(researchUi, /External statistics register/);
  assert.match(researchUi, /Statistical comparison workspace/);
  assert.match(researchUi, /No external sources or observations are connected/);
  assert.match(researchUi, /No comparison has been requested/);
  assert.match(researchUi, /researchCompareLeft[^>]*disabled/);
  assert.match(researchUi, /researchCompareRight[^>]*disabled/);
  assert.ok(researchUi.includes("Check comparability"), "comparison action label must remain visible");
  assert.match(researchUi, /Both observations must be approved/);
  assert.match(researchUi, /Trend analysis, unit conversion, geographic roll-up\/down/);
  assert.match(researchUi, /data collection is not enabled/i);
});

test("device-held crypto module remains disconnected from collection", async () => {
  const cryptoModule = await readFile(new URL("../preview/research-crypto-v1.mjs", import.meta.url), "utf8");
  const indexHtml = await readFile(new URL("../preview/index.html", import.meta.url), "utf8");
  assert.ok(serviceWorker.includes("research-crypto-v1.mjs"));
  assert.ok(!indexHtml.includes("research-crypto-v1.mjs"));
  assert.ok(!indexHtml.includes("research-key-vault-v1.mjs"));
  assert.ok(serviceWorker.includes("research-key-vault-v1.mjs"));
  assert.ok(!researchUi.includes("research-crypto-v1"));
  for (const forbidden of ["localStorage", "sessionStorage", "indexedDB", "fetch(", "XMLHttpRequest", "WebSocket", "supabaseClient"]) {
    assert.ok(!cryptoModule.includes(forbidden), "crypto primitives must not persist or transmit data: " + forbidden);
  }
  assert.ok(cryptoModule.includes("key.extractable !== false"));
  assert.ok(cryptoModule.includes("AES-GCM"));
  assert.ok(cryptoModule.includes("ECDH"));
});
