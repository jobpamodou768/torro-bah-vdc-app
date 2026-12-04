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
