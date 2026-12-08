import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const html = await readFile(new URL("../preview/index.html",import.meta.url),"utf8");
const app = await readFile(new URL("../preview/app-v80.js",import.meta.url),"utf8");
const moduleJs = await readFile(new URL("../preview/research-module.js",import.meta.url),"utf8");
const worker = await readFile(new URL("../preview/sw-v96.js",import.meta.url),"utf8");

test("Research navigation is a separate VDC workspace panel",()=>{
  assert.match(html,/data-tab="research" id="researchTab" hidden/);
  assert.match(html,/<section id="research" class="panel"/);
  assert.match(html,/research-module\.js\?v=1/);
  assert.match(html,/research-module\.css\?v=1/);
  for(const page of ["overview","studies","fieldwork","offline","devices","reports","privacy"]){
    assert.match(html,new RegExp(`data-research-page="${page}"`));
    assert.match(html,new RegExp(`data-research-panel="${page}"`));
  }
});

test("Research preview shell contains no respondent data-entry controls",()=>{
  const start=html.indexOf('<section id="research"');
  const end=html.indexOf('<section id="membership"',start);
  assert.ok(start>=0&&end>start);
  const panel=html.slice(start,end);
  assert.doesNotMatch(panel,/<form\b|<input\b|<textarea\b|<select\b/i);
  assert.match(panel,/no respondent-data entry/i);
  assert.match(panel,/disabled/i);
});

test("Research access is role and permission gated and database readiness is checked",()=>{
  assert.match(moduleJs,/visibleRoles/);
  assert.match(moduleJs,/visiblePermissions/);
  assert.match(moduleJs,/get_my_vdc_permissions/);
  assert.match(moduleJs,/research_list_studies/);
  assert.match(moduleJs,/research_create_study/);
  assert.match(moduleJs,/researchStudyWorkspace/);
  assert.match(moduleJs,/const client = context\.supabaseClient/);
  assert.match(moduleJs,/tab\.hidden = !canView/);
  assert.match(moduleJs,/group\.hidden = !canView/);
  assert.match(moduleJs,/availablePages = new Set/);
  assert.match(moduleJs,/granted\.has\("manage_research"\)/);
  assert.match(moduleJs,/granted\.has\("collect_research"\)/);
  assert.match(moduleJs,/button\.hidden = !allowed/);
});

test("Research module initializes only after the authenticated VDC context is loaded",()=>{
  assert.match(app,/await initializeDocumentsPanel\(\);\s*try \{ Promise\.resolve\(window\.initializeResearchModule\?\.\(\{ user, vdcId: currentVdcId, roleCodes: Array\.from\(currentRoleCodes\), supabaseClient \}\)\)\.catch/);
});

test("PWA worker caches the Research UI assets under a new cache version",()=>{
  assert.match(worker,/CACHE_PREFIX \+ "v106"/);
  assert.match(worker,/research-module\.js\?v=1/);
  assert.match(worker,/research-module\.css\?v=1/);
  assert.match(app,/sw-v96\.js/);
});
