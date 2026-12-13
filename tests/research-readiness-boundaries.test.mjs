import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const html = await readFile(new URL("../preview/index.html", import.meta.url), "utf8");
function page(name) {
  const marker = `data-research-panel="${name}"`;
  const start = html.indexOf(marker);
  assert.ok(start >= 0, `Research ${name} page must remain present`);
  const sectionStart = html.lastIndexOf("<section", start);
  const end = html.indexOf("</section>", start);
  assert.ok(sectionStart >= 0 && end > start, `Research ${name} page must be a bounded section`);
  return html.slice(sectionStart, end + "</section>".length);
}

test("offline collection remains a visibly locked placeholder until the full workflow is implemented", () => {
  const offline = page("offline");
  assert.match(offline, /Offline collection/);
  assert.match(offline, /not connected yet|not implemented/i);
  assert.match(offline, /queue count|retry controls|conflict resolution/i);
  assert.doesNotMatch(offline, /<form\b|<input\b|<textarea\b|<select\b|type=["']file["']/i);
  assert.doesNotMatch(offline, /<button\b/i);
});

test("device enrolment and recovery remain locked; no unimplemented recovery action is exposed", () => {
  const devices = page("devices");
  assert.match(devices, /Devices & recovery/);
  assert.match(devices, /remain to be implemented/i);
  assert.match(devices, /device enrolment|recovery-code backup|replacement-device restore/i);
  assert.doesNotMatch(devices, /<form\b|<input\b|<textarea\b|<select\b|<button\b|type=["']file["']/i);
});

test("statistics, reports and public release remain unavailable until disclosure and publication controls exist", () => {
  const reports = page("reports");
  assert.match(reports, /Statistics & reports/);
  assert.match(reports, /No research statistics or reports are available/i);
  assert.match(reports, /Public release and Master Development Record integration remain disabled/i);
  assert.doesNotMatch(reports, /<form\b|<input\b|<textarea\b|<select\b|<button\b|download|export/i);
});

test("respondent-data collection is not exposed in the Research fieldwork shell", () => {
  const fieldwork = page("fieldwork");
  assert.match(fieldwork, /Interview and respondent-data entry are disabled/i);
  assert.doesNotMatch(fieldwork, /<form\b|<input\b|<textarea\b|<select\b|type=["']file["']/i);
});
