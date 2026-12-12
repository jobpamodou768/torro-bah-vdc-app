import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const source = await readFile(new URL("../preview/research-module.js", import.meta.url), "utf8");
const start = source.indexOf("let participantConsentInitialization=0;");
const end = source.indexOf("window.initializeResearchModule=async function(context={})", start);
assert.ok(start >= 0 && end > start, "participant consent workspace boundaries must remain identifiable");
const consent = source.slice(start, end);

test("participant consent rejects stale permission responses and revokes old workspace access", () => {
  assert.match(consent, /const initialization=\+\+participantConsentInitialization/);
  assert.match(consent, /if\(initialization!==participantConsentInitialization\)return/);
  assert.match(consent, /existing\?\.__consentAbortController\?\.abort\(\)/);
  assert.match(consent, /if\(existing\)existing\.hidden=true/);
});

test("consent and withdrawal listeners are tied to the active session", () => {
  assert.match(consent, /section\.__consentAbortController\?\.abort\(\)/);
  assert.match(consent, /const isCurrent=\(\)=>!controller\.signal\.aborted/);
  const listeners = [...consent.matchAll(/\.addEventListener\(/g)];
  assert.equal(listeners.length, 3, "assignment selector, consent form and withdrawal form listeners should be accounted for");
  assert.match(consent, /assignmentSelect\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
  assert.match(consent, /form\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
  assert.match(consent, /withdrawal\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
});

test("consent, assignment and authorization reads fail closed; writes cannot show stale receipts", () => {
  assert.match(consent, /assignmentsResult,authorizationResult,consentsResult\]=await Promise\.all/);
  assert.match(consent, /assignmentsResult\.error\|\|authorizationResult\.error\|\|consentsResult\.error/);
  assert.match(consent, /Consent and withdrawal actions are locked/);
  assert.match(consent, /if\(!isCurrent\(\)\)return/);
  assert.match(consent, /const refreshed=await loadConsentWorkspace\(\);if\(isCurrent\(\)&&refreshed\)/);
  assert.match(consent, /Consent could not be confirmed\. Refresh the register before retrying/);
  assert.match(consent, /Withdrawal could not be confirmed\. Refresh the register before retrying/);
});
