import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const source = await readFile(new URL("../preview/research-module.js", import.meta.url), "utf8");
const start = source.indexOf("async function initializeEnumeratorAssignmentControls");
const end = source.indexOf("async function initializeParticipantConsentWorkspace", start);
assert.ok(start >= 0 && end > start, "enumerator assignment workspace boundaries must remain identifiable");
const assignments = source.slice(start, end);

test("enumerator assignment initialization rejects stale permission responses", () => {
  assert.match(assignments, /let enumeratorAssignmentInitialization=0/);
  assert.match(assignments, /const initialization=\+\+enumeratorAssignmentInitialization/);
  assert.match(assignments, /if\(initialization!==enumeratorAssignmentInitialization\)return/);
});

test("enumerator assignment handlers are tied to the active workspace", () => {
  assert.match(assignments, /section\.__assignmentAbortController\?\.abort\(\)/);
  assert.match(assignments, /existing\?\.__assignmentAbortController\?\.abort\(\)/);
  assert.match(assignments, /const isCurrent=\(\)=>!controller\.signal\.aborted/);
  const listeners = [...assignments.matchAll(/\.addEventListener\(/g)];
  assert.equal(listeners.length, 3, "assignment submit, authorization selector and status action handlers should be accounted for");
  assert.match(assignments, /form\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
  assert.match(assignments, /authSelect\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
  assert.match(assignments, /button\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
});

test("enumerator eligibility, audit reads and assignment decisions fail closed", () => {
  assert.match(assignments, /\[authResult,memberResult,assignmentResult\]=await Promise\.all/);
  assert.match(assignments, /authResult\.error\|\|assignmentResult\.error\|\|\(canManage&&memberResult\.error\)/);
  assert.match(assignments, /Assignment audit history could not be verified/);
  assert.match(assignments, /catch \{ if\(isCurrent\(\)\)\{button\.disabled=false;status\.textContent="Assignment status could not be confirmed/);
  assert.match(assignments, /if\(!isCurrent\(\)\)return;/);
  assert.match(assignments, /p_authorization_id:item\.id/);
  assert.match(assignments, /Assignment could not be confirmed\. Refresh the register before retrying/);
});
