import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const path = new URL("../docs/sql-drafts/research-external-statistics-register-draft.sql", import.meta.url);
const source = await readFile(path, "utf8");
const sql = source.replace(/--[^\n]*/g, " ").replace(/\s+/g, " ").toLowerCase();

test("external statistics register is a documentation-only transactional draft", () => {
  assert.match(source, /DESIGN DRAFT ONLY/i);
  assert.match(sql, /^\s*begin;/);
  assert.match(sql, /commit;\s*$/);
  assert.doesNotMatch(sql, /insert\s+into\s+public\.role_permissions/);
});

test("external source, observation and event tables are VDC-scoped with RLS", () => {
  for (const table of [
    "research_external_sources",
    "research_external_observations",
    "research_external_statistics_events"
  ]) {
    assert.match(sql, new RegExp("create table public\\." + table + "\\b"));
    assert.match(sql, new RegExp("alter table public\\." + table + " enable row level security"));
    assert.match(sql, new RegExp("revoke all on public\\." + table + " from public,anon,authenticated"));
  }
  assert.match(sql, /foreign key\(source_id,vdc_id\)[\s\S]*?references public\.research_external_sources\(id,vdc_id\)/);
  assert.match(sql, /foreign key\(observation_id,vdc_id\)[\s\S]*?references public\.research_external_observations\(id,vdc_id\)/);
});

test("external observations preserve geography, periods, provenance and revision lineage", () => {
  for (const token of [
    "source_geography_label", "geography_level", "reference_period_label",
    "evidence_type", "source_locator", "methodology_notes", "accessed_at",
    "revision_number", "supersedes_observation_id", "local_relevance"
  ]) assert.ok(sql.includes(token), "missing provenance field " + token);
  assert.match(sql, /local_relevance<>'village_geography_verified'[\s\S]*?geography_level='settlement_village'/);
  assert.match(sql, /check\(numerator is null or denominator is not null\)/);
});

test("direct writes are revoked and reads remain permission-gated by RLS", () => {
  assert.match(sql, /grant select on public\.research_external_sources to authenticated/);
  assert.match(sql, /grant select on public\.research_external_observations to authenticated/);
  assert.match(sql, /create policy research_external_observations_read[\s\S]*?has_vdc_permission\('view_external_statistics'/);
  assert.match(sql, /workflow_status='approved'/);
  assert.match(sql, /create policy research_external_events_read[\s\S]*?audit_research_history/);
  assert.doesNotMatch(sql, /grant\s+(insert|update|delete|all)\s+on\s+public\.research_external_/);
});

test("external statistics event history is append-only", () => {
  assert.match(sql, /create trigger research_external_statistics_events_immutable[\s\S]*?before update or delete/);
  assert.match(sql, /external_statistics_event_immutable/);
  assert.match(sql, /revoke all on function public\.research_external_reject_event_mutation\(\) from public,anon,authenticated/);
});


test("source metadata distinguishes public, licensed and restricted access classes", () => {
  for (const classification of [
    "public_report_table", "public_dashboard_api", "registration_required",
    "request_or_licence_required", "restricted_non_public", "unknown"
  ]) assert.ok(sql.includes("'" + classification + "'"), "missing access class " + classification);
  assert.match(sql, /source_type text not null check/);
  assert.match(sql, /access_classification text not null check/);
  assert.match(sql, /check\(source_url ~ '\^https\?:\/\/'\)/);
  assert.match(sql, /check\(terms_url is null or terms_url ~ '\^https\?:\/\/'\)/);
});

test("observation values reject invalid numerator, denominator and period combinations", () => {
  assert.match(sql, /check\(denominator is null or denominator>0\)/);
  assert.match(sql, /check\(numerator is null or numerator>=0\)/);
  assert.match(sql, /check\(numerator is null or denominator is not null\)/);
  assert.match(sql, /check\(numerator is null or numerator<=denominator\)/);
  assert.match(sql, /reference_period_end>=reference_period_start/);
  assert.match(sql, /check\(original_value is not null or numeric_value is not null\)/);
});

test("submitted and approved observations require workflow timestamps and actors", () => {
  assert.match(sql, /submitted_at is not null/);
  assert.match(sql, /approved_at is not null and approved_by is not null and reviewed_at is not null and reviewed_by is not null/);
  assert.match(sql, /workflow_status in \('draft','submitted','under_review','returned','approved','rejected','archived'\)/);
});

test("source, observation and event records are tenant-linked by composite keys", () => {
  assert.match(sql, /unique\(id,vdc_id\)/);
  assert.match(sql, /unique\(vdc_id,source_code\)/);
  assert.match(sql, /foreign key\(source_id,vdc_id\)\s*references public\.research_external_sources\(id,vdc_id\)/);
  assert.match(sql, /foreign key\(supersedes_observation_id,vdc_id\)\s*references public\.research_external_observations\(id,vdc_id\)/);
  assert.match(sql, /foreign key\(observation_id,vdc_id\)\s*references public\.research_external_observations\(id,vdc_id\)/);
});

test("external statistics permissions are capabilities, not automatic role assignments", () => {
  for (const permission of [
    "manage_external_statistics", "review_external_statistics",
    "approve_external_statistics", "view_external_statistics"
  ]) assert.ok(sql.includes("'" + permission + "'"), "missing permission " + permission);
  assert.match(sql, /on conflict\(permission_code\) do nothing/);
  assert.doesNotMatch(sql, /insert\s+into\s+public\.role_permissions/);
});

test("external observation read policy keeps non-approved records behind workflow permissions", () => {
  const policy = sql.match(/create policy research_external_observations_read[\s\S]*?\);/);
  assert.ok(policy, "observation read policy missing");
  assert.match(policy[0], /workflow_status='approved'/);
  assert.match(policy[0], /has_vdc_permission\('view_external_statistics',vdc_id\)/);
  assert.match(policy[0], /has_vdc_permission\('manage_external_statistics',vdc_id\)/);
  assert.match(policy[0], /has_vdc_permission\('review_external_statistics',vdc_id\)/);
  assert.match(policy[0], /has_vdc_permission\('approve_external_statistics',vdc_id\)/);
});
