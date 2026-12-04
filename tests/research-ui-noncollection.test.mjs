import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const researchUiPath = new URL("../preview/research-v1.js", import.meta.url);
const researchUi = await readFile(researchUiPath, "utf8");

test("research UI remains explicitly non-collecting", () => {
  assert.match(researchUi, /non-collecting UI prototype/i);
  assert.match(researchUi, /data collection is not enabled/i);
  assert.match(researchUi, /does not collect, save, sync or publish/i);
  assert.match(researchUi, /Nothing entered here is stored or transmitted/i);
  assert.match(researchUi, /Live approvals are locked/i);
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
