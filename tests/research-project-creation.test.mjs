import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../", import.meta.url);
const html = await readFile(new URL("preview/index.html", root), "utf8");
const client = await readFile(new URL("preview/research-module.js", root), "utf8");
const css = await readFile(new URL("preview/research-module.css", root), "utf8");
const sql = await readFile(new URL("docs/sql-drafts/research-study-management-rpc-draft.sql", root), "utf8");
const migration = await readFile(new URL("supabase/migrations/202612080001_research_project_creation.sql", root), "utf8");
const workflow = await readFile(new URL(".github/workflows/research-sql-static-checks.yml", root), "utf8");
const runtime = await readFile(new URL("tests/research-postgres-study-creation.sql", root), "utf8");

test("project creation UI is present but hidden until the authorised backend list RPC succeeds", () => {
  for (const id of [
    "researchStudyWorkspace", "researchStudyForm", "researchStudyCode",
    "researchStudyTitle", "researchStudyPurpose", "researchStudyMethodology",
    "researchStudyStartDate", "researchStudyEndDate", "researchCreateStudyButton",
    "researchStudiesList", "researchStudiesLockedNote"
  ]) assert.match(html, new RegExp('id="' + id + '"'));
  assert.match(html, /researchStudyWorkspace" hidden/);
  assert.match(client, /rpc\("research_list_studies"/);
  assert.match(client, /if \(workspace\) workspace\.hidden = false/);
  assert.match(client, /if \(locked\) locked\.hidden = true/);
});

test("project creation sends only validated fields to the permission-gated RPC", () => {
  assert.match(client, /rpc\("research_create_study"/);
  for (const field of ["p_vdc_id", "p_study_code", "p_title", "p_purpose", "p_methodology", "p_start_date", "p_end_date"]) {
    assert.ok(client.includes(field), "missing RPC argument " + field);
  }
  assert.match(client, /\^\[A-Z0-9\]\[A-Z0-9_-\]\{2,39\}\$/);
  assert.match(client, /endDate < startDate/);
  assert.match(client, /button\.disabled = true/);
  assert.match(client, /button\.disabled = false/);
  assert.match(client, /textContent = study\.title/);
  assert.doesNotMatch(client, /\.from\(["']research_studies["']\)\.insert/);
  assert.match(css, /research-study-date-grid/);
});

test("backend project creation is authenticated, VDC-scoped, validated and audited", () => {
  const create = sql.slice(
    sql.indexOf("create or replace function public.research_create_study"),
    sql.indexOf("create or replace function public.research_update_study")
  );
  assert.match(create, /auth\.uid\(\)/);
  assert.match(create, /has_vdc_permission\('manage_research',p_vdc_id\)/);
  assert.match(create, /p_study_code !~ '\^\[A-Z0-9\]/);
  assert.match(create, /length\(btrim\(p_title\)\) not between 3 and 160/);
  assert.match(create, /length\(btrim\(p_purpose\)\) not between 10 and 4000/);
  assert.match(create, /p_end_date<p_start_date/);
  assert.match(create, /insert into public\.research_study_events/);
  assert.match(sql, /set search_path = ''/);
  assert.match(sql, /revoke all on function public\.research_create_study/);
  assert.match(sql, /grant execute on function public\.research_create_study/);
});

test("runtime acceptance covers success, duplicates, invalid input, permissions and append-only history", () => {
  for (const phrase of [
    "Created study fields or tenant scope are incorrect",
    "Study creation event was not recorded",
    "Duplicate study code was accepted",
    "Invalid study code was accepted",
    "Invalid date range was accepted",
    "Study event history was mutable",
    "Unauthorised account created a study",
    "Cross-VDC study creation was allowed"
  ]) assert.ok(runtime.includes(phrase), "missing runtime assertion: " + phrase);
});

test("standalone migration installs only the project registry and keeps role assignment explicit", () => {
  assert.match(migration, /create table if not exists public\\.research_studies/);
  assert.match(migration, /create table if not exists public\\.research_study_events/);
  assert.match(migration, /alter table public\\.research_studies enable row level security/);
  assert.match(migration, /alter table public\\.research_study_events enable row level security/);
  assert.match(migration, /has_vdc_permission\\('manage_research'/);
  assert.match(migration, /revoke all on public\\.research_studies, public\\.research_study_events from public, anon, authenticated/);
  assert.match(migration, /revoke all on function public\\.research_create_study/);
  assert.match(migration, /set search_path = ''/);
  assert.doesNotMatch(migration, /insert into public\\.role_permissions/i);
  assert.match(workflow, /research_project_test/);
  assert.match(workflow, /202612080001_research_project_creation\\.sql/);
});
