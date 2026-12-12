import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const source = await readFile(new URL("../preview/research-module.js", import.meta.url), "utf8");
const start = source.indexOf("// Governance Decision Register extension.");
const end = source.indexOf("// Fieldwork authorization extension.", start);
assert.ok(start >= 0 && end > start, "governance extension boundaries must remain identifiable");
const governance = source.slice(start, end);

test("governance initialization rejects stale permission responses", () => {
  assert.match(governance, /let governanceInitialization = 0/);
  assert.match(governance, /const initialization = \+\+governanceInitialization/);
  assert.match(governance, /if \(initialization !== governanceInitialization\) return/);
});

test("governance listeners are removed when the session workspace is replaced", () => {
  assert.match(governance, /page\.__governanceAbortController\?\.abort\(\)/);
  assert.match(governance, /const isCurrent = \(\) => !controller\.signal\.aborted/);
  const listeners = [...governance.matchAll(/\.addEventListener\(/g)];
  assert.equal(listeners.length, 5, "form, submit, endorse, reject and tab handlers should be explicitly accounted for");
  assert.match(governance, /submit\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
  assert.match(governance, /approve\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
  assert.match(governance, /reject\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
  assert.match(governance, /tab\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
});

test("governance reads and writes fail closed on rejected requests or stale sessions", () => {
  assert.match(governance, /decisionResult = await client\.from\("research_governance_decisions"\)[\s\S]*?catch/);
  assert.match(governance, /if \(!isCurrent\(\)\) return;[\s\S]*?const \{ data, error \} = decisionResult/);
  for (const rpc of ["research_governance_submit", "research_governance_endorse", "research_governance_reject", "research_governance_create"]) {
    assert.ok(governance.includes(rpc), rpc + " must remain covered");
  }
  assert.equal((governance.match(/if \(!isCurrent\(\)\) return;/g) || []).length >= 5, true);
  assert.match(governance, /Submission could not be confirmed because the connection failed/);
  assert.match(governance, /Endorsement could not be confirmed because the connection failed/);
  assert.match(governance, /Rejection could not be confirmed because the connection failed/);
  assert.match(governance, /The save could not be confirmed because of a connection error/);
});
