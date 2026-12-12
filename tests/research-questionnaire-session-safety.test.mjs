import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const source = await readFile(new URL("../preview/research-module.js", import.meta.url), "utf8");
const start = source.indexOf("let researchInstrumentInitialization=0;");
const end = source.indexOf("// Delegated research administrative authority workspace.", start);
assert.ok(start >= 0 && end > start, "questionnaire authoring workspace boundaries must remain identifiable");
const instruments = source.slice(start, end);

test("questionnaire initialization invalidates the previous workspace and stale permission responses", () => {
  assert.match(instruments, /const initialization=\+\+researchInstrumentInitialization/);
  assert.match(instruments, /priorHost\?\.__researchInstrumentAbortController\?\.abort\(\)/);
  assert.match(instruments, /priorHost\?\.remove\(\)/);
  assert.match(instruments, /if\(initialization!==researchInstrumentInitialization\)return/);
  assert.match(instruments, /const isCurrent=\(\)=>!controller\.signal\.aborted/);
});

test("questionnaire builder listeners are cancelled with the active workspace", () => {
  const listeners = [...instruments.matchAll(/\.addEventListener\(/g)];
  assert.equal(listeners.length, 3, "question type, remove-question and draft form listeners should be accounted for");
  assert.match(instruments, /type\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
  assert.match(instruments, /rm\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
  assert.match(instruments, /form\.addEventListener\([\s\S]*?\},\{signal:controller\.signal\}\)/);
});

test("questionnaire reads and draft/approval actions fail closed on rejected or stale requests", () => {
  assert.match(instruments, /catch\{if\(isCurrent\(\)\)say\("Questionnaire register could not be verified/);
  assert.match(instruments, /if\(!isCurrent\(\)\)return false/);
  for (const rpc of ["research_create_instrument", "research_submit_instrument", "research_decide_instrument"]) {
    assert.ok(instruments.includes(rpc), rpc + " must remain covered");
  }
  assert.match(instruments, /Submission could not be confirmed because the connection failed/);
  assert.match(instruments, /Approval could not be confirmed because the connection failed/);
  assert.match(instruments, /Rejection could not be confirmed because the connection failed/);
  assert.match(instruments, /if\(isCurrent\(\)&&refreshed\)say\("Questionnaire draft saved/);
  assert.match(instruments, /if\(isCurrent\(\)&&refreshed\)say\("Questionnaire approved/);
  assert.match(instruments, /if\(isCurrent\(\)&&refreshed\)say\("Questionnaire rejected/);
});
