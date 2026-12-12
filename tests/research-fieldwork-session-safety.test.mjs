import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const source = await readFile(new URL("../preview/research-module.js", import.meta.url), "utf8");
const start = source.indexOf("// Fieldwork authorization extension.");
const end = source.indexOf("async function initializeEnumeratorAssignmentControls", start);
assert.ok(start >= 0 && end > start, "fieldwork authorization extension boundaries must remain identifiable");
const fieldwork = source.slice(start, end);

test("fieldwork authorization rejects stale permission initializations", () => {
  assert.match(fieldwork, /let fieldworkInitialization = 0/);
  assert.match(fieldwork, /const initialization = \+\+fieldworkInitialization/);
  assert.match(fieldwork, /if \(initialization !== fieldworkInitialization\) return/);
});

test("fieldwork authorization listeners are tied to the active workspace", () => {
  assert.match(fieldwork, /workspace\.__fieldworkAbortController\?\.abort\(\)/);
  assert.match(fieldwork, /const isCurrent=\(\)=>!controller\.signal\.aborted/);
  const listeners = [...fieldwork.matchAll(/\.addEventListener\(/g)];
  assert.equal(listeners.length, 4, "request, revoke, authorize and reject listeners should be explicitly accounted for");
  assert.match(fieldwork, /form\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
  assert.match(fieldwork, /revoke\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
  assert.match(fieldwork, /approve\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
  assert.match(fieldwork, /reject\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
});

test("fieldwork authorization reads, audit history and decisions fail closed", () => {
  assert.match(fieldwork, /result=await client\.from\("research_fieldwork_authorizations"\)[\s\S]*?catch/);
  assert.match(fieldwork, /studyResult=await client\.rpc\("research_list_studies"/);
  assert.match(fieldwork, /authorization audit history could not be verified/);
  assert.match(fieldwork, /if\(!isCurrent\(\)\)return;/);
  for (const rpc of ["research_request_fieldwork", "research_revoke_fieldwork", "research_decide_fieldwork"]) {
    assert.ok(fieldwork.includes(rpc), rpc + " must remain covered");
  }
  assert.match(fieldwork, /Revocation could not be confirmed because the connection failed/);
  assert.match(fieldwork, /Authorization could not be confirmed because the connection failed/);
  assert.match(fieldwork, /Rejection could not be confirmed because the connection failed/);
});
