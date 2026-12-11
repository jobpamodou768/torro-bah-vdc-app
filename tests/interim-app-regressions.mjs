import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const source = readFileSync(new URL("../interim-app/app.js", import.meta.url), "utf8");

const helper = source.match(/function findUnsavedForms\(\)\s*\{([\s\S]*?)\n\}/);
assert.ok(helper, "navigation guards must have a defined findUnsavedForms helper");
assert.match(helper[1], /querySelectorAll\(['"]form\[data-dirty=['"]true['"]\]['"]\)/,
  "only forms explicitly marked dirty should block navigation");

const helperIndex = source.indexOf("function findUnsavedForms");
const unloadIndex = source.indexOf('window.addEventListener("beforeunload"');
const clickGuardIndex = source.indexOf('document.addEventListener("click"');
assert.ok(helperIndex >= 0 && helperIndex < unloadIndex && helperIndex < clickGuardIndex,
  "unsaved-form helper must be defined before navigation and click guards run");

assert.match(source, /form\.dataset\.dirty\s*=\s*"true"/,
  "editing a form must mark it as unsaved");
assert.match(source, /form\.dataset\.dirty\s*=\s*"false"/,
  "resetting a form must clear its unsaved marker");
assert.match(source, /findUnsavedForms\(\)\.filter\(form\s*=>\s*!form\.contains\(button\)\)/,
  "saving within the edited form must not trigger the discard warning");

console.log("Interim app navigation and unsaved-form regression checks passed.");
