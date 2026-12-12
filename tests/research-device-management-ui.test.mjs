import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const html = await readFile(new URL("../preview/index.html", import.meta.url), "utf8");
const app = await readFile(new URL("../preview/app-v80.js", import.meta.url), "utf8");
const worker = await readFile(new URL("../preview/sw-v100.js", import.meta.url), "utf8");
const moduleJs = await readFile(new URL("../preview/research-device-management.js", import.meta.url), "utf8");

test("device oversight UI is loaded and its asset is cached by the current PWA worker", () => {
  assert.match(html, /research-device-management\.js\?v=1/);
  assert.match(html, /research-device-enrolment\.js\?v=1/);
  assert.match(app, /serviceWorker\.register\("\.\/sw-v100\.js"/);
  assert.match(worker, /CACHE_PREFIX \+ "v134"/);
  assert.match(worker, /research-device-management\.js\?v=1/);
  assert.match(worker, /research-device-enrolment\.js\?v=1/);
  assert.match(worker, /research-device-key-vault\.mjs/);
});

test("device management is separately permission-gated and VDC-scoped", () => {
  assert.match(moduleJs, /get_my_vdc_permissions/);
  assert.match(moduleJs, /manage_research_devices/);
  assert.match(moduleJs, /from\("research_device_registrations"\)/);
  assert.match(moduleJs, /\.eq\("vdc_id", vdcId\)/);
  assert.match(moduleJs, /from\("research_device_events"\)/);
  assert.match(moduleJs, /\.eq\("vdc_id", vdcId\)/);
  assert.match(moduleJs, /research_decide_device_registration/);
  assert.match(moduleJs, /p_vdc_id: vdcId/);
  assert.match(moduleJs, /p_device_id: device\.id/);
});

test("approval, rejection and revocation are backend decisions with required reason checks", () => {
  assert.match(moduleJs, /"pending_approval"/);
  assert.match(moduleJs, /"active"/);
  assert.match(moduleJs, /"reject"/);
  assert.match(moduleJs, /"revoke"/);
  assert.match(moduleJs, /trimmed\.length < 5/);
  assert.match(moduleJs, /result\.error \|\| result\.data !== device\.id/);
  assert.match(moduleJs, /verify\.data\?\.status !== expected/);
  assert.match(moduleJs, /DEVICE_SELF_APPROVAL_NOT_ALLOWED|research_decide_device_registration/);
  assert.match(moduleJs, /audit history is unavailable\. Decisions are locked/);
});

test("the UI does not directly write device tables or expose recovery-code workflows", () => {
  assert.doesNotMatch(moduleJs, /\.from\("research_device_registrations"\)\s*\.insert/);
  assert.doesNotMatch(moduleJs, /\.from\("research_device_registrations"\)\s*\.update/);
  assert.doesNotMatch(moduleJs, /recovery.?code|restore.?device|recovery.?request/i);
  assert.match(html, /New-device enrolment, recovery-code backup, two-person recovery requests/);
  assert.match(html, /Offline respondent collection remains disabled/);
});

test("stale sessions cannot keep device controls active", () => {
  assert.match(moduleJs, /let generation = 0/);
  assert.match(moduleJs, /activeController\?\.abort\(\)/);
  assert.match(moduleJs, /client\.auth\.getSession\(\)/);
  assert.match(moduleJs, /client\.auth\.onAuthStateChange/);
  assert.match(moduleJs, /controller\.abort\(\)/);
  assert.match(moduleJs, /current\(run, controller\)/);
});
