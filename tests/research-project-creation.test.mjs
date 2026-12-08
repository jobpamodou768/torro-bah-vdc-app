import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../", import.meta.url);
const html = await readFile(new URL("preview/index.html", root), "utf8");
const client = await readFile(new URL("preview/research-module.js", root), "utf8");
const css = await readFile(new URL("preview/research-module.css", root), "utf8");
const sql = await readFile(new URL("docs/sql-drafts/research-study-management-rpc-draft.sql", root), "utf8");
const migration = await readFile(new URL("supabase/migrations/202612080001_research_project_creation.sql", root), "utf8");
const approvalMigration = await readFile(new URL("supabase/migrations/202612080002_research_project_separation_of_duties.sql", root), "utf8");
const workflow = await readFile(new URL(".github/workflows/research-sql-static-checks.yml", root), "utf8");
const runtime = await readFile(new URL("tests/research-postgres-study-creation.sql", root), "utf8");

test("project creation UI is hidden until the authorised backend list RPC succeeds", () => {
  for (const id of [
    "researchStudyWorkspace", "researchStudyForm", "researchStudyCode",
    "researchStudyTitle", "researchStudyPurpose", "researchStudyMethodology",
    "researchStudyStartDate", "researchStudyEndDate", "researchCreateStudyButton",
    "researchStudiesList", "researchStudiesLockedNote"
  ]) assert.match(html, new RegExp('id="' + id + '"'));
  assert.match(html, /researchStudyWorkspace" hidden/);
  assert.match(client, /rpc\("research_list_studies"/);
  assert.match(client, /if \(workspace\) workspace\.hidden = false/);
});

test("only the project creator permission can submit validated project fields", () => {
  assert.match(client, /rpc\("research_create_study"/);
  assert.match(client, /create_research_projects/);
  assert.match(client, /approve_research_projects/);
  assert.match(client, /audit_research_history/);
  assert.match(client, /rpc\("research_approve_study"/);
  assert.match(client, /study\.created_by !== activeResearchUserId/);
  assert.match(client, /endDate < startDate/);
  assert.match(client, /button\.disabled = true/);
  assert.match(client, /button\.disabled = false/);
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
  assert.match(migration, /set search_path = ''/);
  assert.match(migration, /revoke all on function public\.research_create_study/);
});

test("independent approval is enforced by distinct backend permissions and immutable audit events", () => {
  assert.match(approvalMigration, /role_code='secretary_general'/);
  assert.match(approvalMigration, /role_code='chairperson'/);
  assert.match(approvalMigration, /role_code='auditor'/);
  assert.match(approvalMigration, /status='pending_approval'/);
  assert.match(approvalMigration, /status='rejected'/);
  assert.match(approvalMigration, /RESEARCH_SELF_APPROVAL_NOT_ALLOWED/);
  assert.match(approvalMigration, /RESEARCH_REJECTION_REASON_REQUIRED/);
  assert.match(approvalMigration, /create or replace function public\\.research_reject_study/);
  assert.match(approvalMigration, /grant execute on function public\\.research_reject_study/);
  assert.match(approvalMigration, /create or replace function public\.research_approve_study/);
  assert.match(approvalMigration, /study_approved/);
  assert.match(approvalMigration, /research_study_events_read/);
  assert.match(approvalMigration, /revoke all on function public\.research_approve_study/);
  assert.match(workflow, /202612080002_research_project_separation_of_duties\.sql/);
});

test("runtime acceptance covers submission, independent approval, self-approval denial, audit-only access and isolation", () => {
  for (const phrase of [
    "Created project fields or pending status are incorrect",
    "Project submission event was not recorded",
    "Independent project approval returned the wrong identifier",
    "Project was not moved to approved status",
    "Project was not moved to rejected status",
    "Written rejection reason was not recorded",
    "Independent approval event was not recorded",
    "Project creator approved their own project",
    "Project event history was mutable",
    "Auditor created a research project",
    "Unauthorised account created a project",
    "Cross-VDC project creation was allowed"
  ]) assert.ok(runtime.includes(phrase), "missing runtime assertion: " + phrase);
});

test("standalone migrations keep tables protected and project creation out of direct client writes", () => {
  assert.match(migration, /create table if not exists public\.research_studies/);
  assert.match(migration, /create table if not exists public\.research_study_events/);
  assert.match(migration, /alter table public\.research_studies enable row level security/);
  assert.match(migration, /alter table public\.research_study_events enable row level security/);
  assert.match(migration, /has_vdc_permission\('manage_research'/);
  assert.match(migration, /revoke all on public\.research_studies, public\.research_study_events from public, anon, authenticated/);
  assert.doesNotMatch(migration, /insert into public\.role_permissions/i);
  assert.match(approvalMigration, /insert into public\.role_permissions/);
  assert.match(approvalMigration, /grant execute on function public\.research_approve_study/);
});
