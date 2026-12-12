import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const source = await readFile(new URL("../preview/research-module.js", import.meta.url), "utf8");
const start = source.indexOf("// Delegated research administrative authority workspace.");
const end = source.indexOf("// Statistical Indicator Catalogue UI extension.", start);
assert.ok(start >= 0 && end > start, "delegated authority workspace boundaries must remain identifiable");
const workspace = source.slice(start, end);

test("delegated authority initialization invalidates prior sessions and ignores stale permission/register reads", () => {
  assert.match(workspace, /let generation=0/);
  assert.match(workspace, /activeController\?\.abort\(\)/);
  assert.match(workspace, /const current=\+\+generation/);
  assert.match(workspace, /const isCurrent=\(\)=>generation===current&&!controller\.signal\.aborted/);
  assert.match(workspace, /if\(!isCurrent\(\)\)return/);
  assert.match(workspace, /if\(!isCurrent\(\)\|\|own\.error\|\|!Array\.isArray\(own\.data\)\)return/);
});

test("delegated authority form and decision listeners are bound to the active session", () => {
  assert.match(workspace, /form\.addEventListener\("submit",[\s\S]*?\{signal:controller\.signal\}\)/);
  assert.match(workspace, /record\.addEventListener\("submit",[\s\S]*?\{signal:controller\.signal\}\)/);
  assert.match(workspace, /approve\.addEventListener\("click",[\s\S]*?\{signal:controller\.signal\}\)/);
  assert.match(workspace, /reject\.addEventListener\("click",[\s\S]*?\{signal:controller\.signal\}\)/);
  assert.match(workspace, /revoke\.addEventListener\("click",[\s\S]*?\{signal:controller\.signal\}\)/);
});

test("delegated authority actions never claim success after stale requests or failed register refresh", () => {
  assert.match(workspace, /catch\{if\(isCurrent\(\)\)say\("Authority register could not be loaded/);
  assert.match(workspace, /if\(!refreshed\)\{say\("The proposal may have been submitted/);
  assert.match(workspace, /if\(!refreshed\)\{say\("The decision may have been recorded/);
  assert.match(workspace, /const refreshed=await refresh\(\)/);
  assert.match(workspace, /if\(!isCurrent\(\)\)return/);
  assert.match(workspace, /catch\{say\("The delegation decision could not be confirmed/);
});
