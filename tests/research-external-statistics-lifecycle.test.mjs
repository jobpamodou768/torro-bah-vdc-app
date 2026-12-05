import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const path = new URL("../docs/sql-drafts/research-external-statistics-lifecycle-rpc-draft.sql", import.meta.url);
const source = await readFile(path, "utf8");
const sql = source.replace(/--[^\n]*/g, " ").replace(/\s+/g, " ").toLowerCase();

test("lifecycle RPC layer is an explicitly non-deployment transaction", () => {
  assert.match(source, /DESIGN DRAFT ONLY/i);
  assert.match(sql, /^\s*begin;/);
  assert.match(sql, /commit;\s*$/);
  assert.match(sql, /set search_path=''/);
});

test("all lifecycle RPCs use authenticated identity and VDC-scoped capabilities", () => {
  for (const fn of [
    "research_external_register_source", "research_external_transition_source",
    "research_external_update_source_metadata", "research_external_submit_observation", "research_external_begin_review",
    "research_external_return_observation", "research_external_complete_review",
    "research_external_approve_observation", "research_external_reject_observation",
    "research_external_archive_observation"
  ]) {
    assert.match(sql, new RegExp("create or replace function public\\." + fn + "\\b"));
  }
  assert.ok((sql.match(/auth\.uid\(\)/g) || []).length >= 9);
  assert.match(sql, /has_vdc_permission\('manage_external_statistics',p_vdc_id\)/);
  assert.match(sql, /has_vdc_permission\('review_external_statistics',p_vdc_id\)/);
  assert.match(sql, /has_vdc_permission\('approve_external_statistics',p_vdc_id\)/);
});

test("source registration validates source classification and safe URLs", () => {
  assert.match(sql, /external_source_input_invalid/);
  assert.match(sql, /p_source_url !~ '\^https\?:\/\/'/);
  assert.match(sql, /on conflict\(vdc_id,source_code\) do nothing/);
  assert.match(sql, /external_source_code_already_registered/);
  assert.match(sql, /source_registered/);
  assert.match(sql, /source_activated/);
  assert.match(sql, /source_archived/);
});

test("observation submission validates provenance, geography, periods and numeric consistency", () => {
  for (const token of [
    "source_geography_label", "reference_period_label", "evidence_type",
    "methodology_notes", "source_locator", "local_relevance",
    "active_external_source_required", "external_observation_input_invalid"
  ]) assert.ok(sql.includes(token), "missing validation " + token);
  assert.match(sql, /p_numerator>p_denominator/);
  assert.match(sql, /p_reference_period_end<p_reference_period_start/);
  assert.match(sql, /p_local_relevance='village_geography_verified'/);
  assert.match(sql, /p_geography_level<>'settlement_village'/);
  assert.match(sql, /valid_prior_approved_revision_required/);
});

test("review handoff requires reviewer distinct from creator and submitter", () => {
  assert.match(sql, /creator_cannot_review_own_observation/);
  assert.match(sql, /if v_row\.workflow_status<>'submitted' then/);
  assert.match(sql, /v_row\.created_by=v_actor or v_row\.submitted_by=v_actor/);
  assert.match(sql, /only_assigned_reviewer_can_return_observation/);
  assert.match(sql, /only_assigned_reviewer_can_complete_review/);
  assert.match(sql, /workflow_status='pending_approval'/);
  assert.match(sql, /reviewed_at=now\(\)/);
});

test("approval and rejection require a separate approver and a completed review", () => {
  assert.match(sql, /reviewed_observation_required_for_approval/);
  assert.match(sql, /creator_and_reviewer_cannot_approve_observation/);
  assert.match(sql, /creator_and_reviewer_cannot_reject_observation/);
  assert.match(sql, /rejection_reason_required/);
  assert.match(sql, /approved_by=v_actor,approved_at=now\(\)/);
});

test("all lifecycle changes write append-only audit events in the same function transaction", () => {
  for (const event of [
    "source_registered", "source_activated", "source_archived", "submitted",
    "review_started", "returned", "reviewed", "approved", "rejected", "archived"
  ]) assert.ok(sql.includes("'" + event + "'"), "missing event " + event);
  assert.match(sql, /research_external_statistics_events/);
  assert.match(sql, /research_external_events_target_check/);
  assert.match(sql, /alter column observation_id drop not null/);
  assert.match(sql, /foreign key\(source_id,vdc_id\)/);
});

test("all RPC execute grants are explicitly revoked then granted only to authenticated", () => {
  const functions = [
    "research_external_register_source", "research_external_transition_source",
    "research_external_submit_observation", "research_external_begin_review",
    "research_external_return_observation", "research_external_complete_review",
    "research_external_approve_observation", "research_external_reject_observation",
    "research_external_archive_observation"
  ];
  for (const fn of functions) {
    assert.match(sql, new RegExp("revoke all on function public\\." + fn + "\\("));
    assert.match(sql, new RegExp("grant execute on function public\\." + fn + "\\("));
  }
  assert.doesNotMatch(sql, /grant execute on function public\.research_external_[^;]+ to public/);
});


test("source lifecycle and review notes are captured as audit events, not overwritten data", () => {
  assert.match(sql, /values\(p_vdc_id,v_id,'source_registered','draft',v_actor/);
  assert.match(sql, /values\(p_vdc_id,p_source_id,[\s\S]*?source_activated/);
  assert.match(sql, /values\(p_vdc_id,p_observation_id,'reviewed','under_review','pending_approval',btrim\(p_review_notes\),v_actor\)/);
  assert.doesNotMatch(sql, /quality_notes=concat_ws/);
});

test("returned observations can be corrected through a linked new revision", () => {
  assert.match(sql, /workflow_status in \('approved','archived','returned'\) for update/);
  assert.match(sql, /supersedes_observation_id/);
  assert.match(sql, /revision_number/);
});


test("audit-only permission cannot archive or otherwise mutate observations", () => {
  const archive = sql.slice(sql.indexOf("create or replace function public.research_external_archive_observation"));
  assert.match(archive, /has_vdc_permission\('manage_external_statistics',p_vdc_id\)/);
  assert.doesNotMatch(archive, /has_vdc_permission\('audit_research_history'/);
});


test("source metadata maintenance validates, snapshots and stamps source checks", () => {
  assert.match(sql, /research_external_update_source_metadata/);
  assert.match(sql, /external_source_metadata_invalid/);
  assert.match(sql, /archived_external_source_immutable/);
  assert.match(sql, /last_checked_at=case when p_mark_checked then now\(\)/);
  assert.match(sql, /last_checked_by=case when p_mark_checked then v_actor/);
  assert.match(sql, /'source_metadata_updated'/);
  assert.match(sql, /'before',[\s\S]*?'after'/);
  assert.match(sql, /grant execute on function public\.research_external_update_source_metadata\(/);
});

const comparisonContractPath = new URL("../docs/research-external-statistics-indicator-register.md", import.meta.url);
const comparisonContract = (await readFile(comparisonContractPath, "utf8")).toLowerCase();

test("statistical comparisons require approved, genuinely comparable observations", () => {
  for (const token of [
    "statistical comparison safeguards", "both are approved",
    "exact canonical unit and scale", "geographic level and geographic identity",
    "reference-period type and exact start/end dates",
    "compatible evidence basis and target population",
    "comparison is blocked", "machine-readable reason",
    "context_only", "village_geography_verified",
    "strict same-period pairwise comparison only",
    "no comparison may create a village-level estimate"
  ]) assert.ok(comparisonContract.includes(token), "missing comparison safeguard: " + token);
});

const comparisonSqlPath = new URL("../docs/sql-drafts/research-external-statistics-comparison-rpc-draft.sql", import.meta.url);
const comparisonSqlSource = await readFile(comparisonSqlPath, "utf8");
const comparisonSql = comparisonSqlSource.replace(/--[^\n]*/g, " ").replace(/\s+/g, " ").toLowerCase();

test("comparison metadata is submitter-controlled before review and fully audited", () => {
  assert.match(comparisonSql, /canonical_unit_code text/);
  assert.match(comparisonSql, /unit_scale numeric/);
  assert.match(comparisonSql, /reference_period_type text/);
  assert.match(comparisonSql, /target_population text/);
  assert.match(comparisonSql, /methodology_code text/);
  assert.match(comparisonSql, /workflow_status<>'submitted'/);
  assert.match(comparisonSql, /only_submitter_can_set_comparison_metadata/);
  assert.match(comparisonSql, /comparison_metadata_set/);
});

test("pairwise comparison blocks missing or incompatible geography, units, periods, methods and approval", () => {
  for (const token of [
    "workflow_status<>'approved'", "indicator_definition_mismatch_or_missing",
    "unit_or_scale_mismatch_or_missing", "geography_mismatch_or_unverified",
    "reference_period_mismatch_or_missing", "target_population_mismatch_or_missing",
    "evidence_basis_mismatch", "methodology_mismatch_or_missing",
    "local_relevance_mismatch", "comparison blocked"
  ]) assert.ok(comparisonSql.includes(token), "missing comparison guard: " + token);
  assert.match(comparisonSql, /security definer/);
  assert.match(comparisonSql, /set search_path=''/);
  assert.match(comparisonSql, /revoke all on function public\.research_external_check_pairwise_comparability/);
  assert.match(comparisonSql, /grant execute on function public\.research_external_check_pairwise_comparability[^;]*to authenticated/);
  assert.doesNotMatch(comparisonSql, /grant execute on function public\.research_external_check_pairwise_comparability[^;]*to anon/);
});
