import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const schemaPath = new URL("../docs/sql-drafts/research-community-intelligence-schema-draft.sql", import.meta.url);
const rpcPath = new URL("../docs/sql-drafts/research-community-intelligence-rpc-draft.sql", import.meta.url);
const eligibilityPath = new URL("../docs/sql-drafts/research-question-eligibility-ledger-patch.sql", import.meta.url);
const storageGuardPath = new URL("../docs/sql-drafts/research-response-storage-classification-guard-patch.sql", import.meta.url);
const calculatorPath = new URL("../docs/sql-drafts/research-community-intelligence-automatic-calculator.sql", import.meta.url);
const studyManagementPath = new URL("../docs/sql-drafts/research-study-management-rpc-draft.sql", import.meta.url);
const questionnaireAuthoringPath = new URL("../docs/sql-drafts/research-questionnaire-authoring-rpc-draft.sql", import.meta.url);
const statisticsReviewPath = new URL("../docs/sql-drafts/research-statistics-review-rpc-draft.sql", import.meta.url);
const publicationGatePath = new URL("../docs/sql-drafts/research-disclosure-publication-gate.sql", import.meta.url);
const deviceBoundResponsePath = new URL("../docs/sql-drafts/research-device-bound-encrypted-response-rpc.sql", import.meta.url);
const studyKeyEnvelopePath = new URL("../docs/sql-drafts/research-study-key-envelope-lifecycle.sql", import.meta.url);
const researchUiPath = new URL("../preview/research-module.js", import.meta.url);
const researchIndexPath = new URL("../preview/index.html", import.meta.url);
const researchAppPath = new URL("../preview/app-v86.js", import.meta.url);
const researchStylesPath = new URL("../preview/styles-v61.css", import.meta.url);
const researchSwPath = new URL("../preview/sw-v101.js", import.meta.url);
const researchCatalogueSourcePath = new URL("../research-client/questionnaire-catalogue.mjs", import.meta.url);
const researchCataloguePreviewPath = new URL("../preview/research-questionnaire-catalogue.mjs", import.meta.url);
const postgresAssertionsPath = new URL("../tests/research-postgres-assertions.sql", import.meta.url);
const publicationGate = await readFile(publicationGatePath, "utf8");
const deviceBoundResponse = await readFile(deviceBoundResponsePath, "utf8");
const studyKeyEnvelope = await readFile(studyKeyEnvelopePath, "utf8");
const studyManagement = await readFile(studyManagementPath, "utf8");
const researchUi = await readFile(researchUiPath, "utf8");
const researchIndex = await readFile(researchIndexPath, "utf8");
const researchApp = await readFile(researchAppPath, "utf8");
const researchStyles = await readFile(researchStylesPath, "utf8");
const researchSw = await readFile(researchSwPath, "utf8");
const researchCatalogueSource = await readFile(researchCatalogueSourcePath, "utf8");
const researchCataloguePreview = await readFile(researchCataloguePreviewPath, "utf8");
const postgresAssertions = await readFile(postgresAssertionsPath, "utf8");
const schema = await readFile(schemaPath, "utf8");
const rpc = await readFile(rpcPath, "utf8");
const eligibility = await readFile(eligibilityPath, "utf8");
const storageGuard = await readFile(storageGuardPath, "utf8");
const calculator = await readFile(calculatorPath, "utf8");
const questionnaireAuthoring = await readFile(questionnaireAuthoringPath, "utf8");
const statisticsReview = await readFile(statisticsReviewPath, "utf8");
const compact = (sql) => sql.replace(/--[^\n]*/g, " ").replace(/\s+/g, " ").toLowerCase();

const expectedTables = [
  "research_studies", "research_questionnaires", "research_questionnaire_versions",
  "research_study_instruments", "research_questions", "research_question_options",
  "research_question_rules", "research_assignments", "research_respondents_private",
  "research_interviews", "research_responses", "research_sensitive_responses",
  "research_response_batches", "research_review_events", "research_findings",
  "research_finding_events", "research_aggregate_snapshots", "research_snapshot_events",
  "research_access_events", "research_device_registrations",
  "research_device_enrolment_challenges", "research_device_events"
];
const internalHelpers = new Set([
  "research_rule_matches", "research_question_is_visible",
  "research_question_is_required_visible", "research_validate_response_value",
  "research_complete_device_proof", "research_fail_device_proof",
  "research_create_aggregate_snapshot", "research_update_aggregate_snapshot"
]);

function declarations(sql, pattern) {
  return [...sql.matchAll(pattern)].map((match) => match[1]);
}

test("schema defines the approved 22 research and device-trust tables", () => {
  const sql = compact(schema);
  const names = declarations(sql, /create\s+table\s+public\.([a-z0-9_]+)/gi);
  assert.equal(names.length, expectedTables.length, "unexpected table count");
  assert.deepEqual([...names].sort(), [...expectedTables].sort());
  assert.equal(new Set(names).size, names.length, "duplicate table declaration");
});

test("row-level security is enabled for every research table", () => {
  const sql = compact(schema);
  for (const table of expectedTables) {
    assert.match(sql, new RegExp("alter table public\\." + table + "\\s+enable row level security"),
      `RLS is not enabled on ${table}`);
  }
  assert.equal((sql.match(/create policy /g) || []).length, 34,
    "policy count changed; inspect the policy coverage before updating this guard");
});

test("private identity and sensitive-response tables have no direct grants", () => {
  const sql = compact(schema);
  for (const table of ["research_respondents_private", "research_sensitive_responses"]) {
    assert.doesNotMatch(sql, new RegExp("grant [^;]* on public\\." + table + "\\b"),
      `direct table grant found for ${table}`);
  }
});

test("interview and response lifecycle tables are read-only by direct authenticated grants", () => {
  const sql = compact(schema);
  const grants = [...sql.matchAll(/grant\s+([^;]+?)\s+on\s+([\s\S]*?)\s+to authenticated;/g)];
  for (const table of ["research_interviews", "research_responses"]) {
    const matching = grants.filter((match) =>
      match[2].split(",").some((item) => item.trim() === "public." + table)
    );
    assert.ok(matching.length > 0, `missing explicit grant for ${table}`);
    assert.ok(matching.every((match) => match[1].trim() === "select"),
      `unexpected direct write privilege on ${table}`);
  }
});

test("schema and RPC drafts each have one balanced transaction", () => {
  for (const [name, source] of [["schema", schema], ["RPC", rpc]]) {
    const sql = compact(source);
    assert.equal((sql.match(/\bbegin\s*;/gi) || []).length, 1, `${name} BEGIN count`);
    assert.equal((sql.match(/\bcommit\s*;/gi) || []).length, 1, `${name} COMMIT count`);
  }
});

test("all 45 RPC functions are SECURITY DEFINER with an empty search_path", () => {
  const starts = [...rpc.matchAll(/create\s+or\s+replace\s+function\s+public\.([a-z0-9_]+)/gi)];
  assert.equal(starts.length, 45, "RPC function count changed");
  for (const start of starts) {
    const end = rpc.indexOf("as $function$", start.index);
    assert.notEqual(end, -1, `function body marker missing for ${start[1]}`);
    const header = rpc.slice(start.index, end).toLowerCase();
    assert.match(header, /security\s+definer/, `${start[1]} is not SECURITY DEFINER`);
    assert.match(header, /set\s+search_path\s*=\s*''/, `${start[1]} lacks empty search_path`);
  }
});


test("device registry is VDC-scoped, RLS-protected and has no direct authenticated writes", () => {
  const sql = compact(schema);
  for (const table of ["research_device_registrations", "research_device_enrolment_challenges", "research_device_events"]) {
    assert.ok(sql.includes("alter table public." + table + " enable row level security"),
      `RLS missing on ${table}`);
    assert.doesNotMatch(sql, new RegExp("grant (?!select)[^;]* on public\\." + table + "\\b"));
  }
  assert.ok(sql.includes("proof_algorithm text not null check (proof_algorithm='ecdsa-p256-sha256')"));
  assert.ok(sql.includes("key_algorithm text not null check (key_algorithm='ecdh-p256')"));
  assert.ok(sql.includes("attempt_count integer not null default 0 check (attempt_count between 0 and 5)"));
  assert.match(sql, /research_device_events_append_only/);
  assert.match(sql, /manage_research_devices/);
});

test("device proof completion and failed-proof RPCs are service-role-only", () => {
  const sql = compact(rpc);
  for (const name of ["research_complete_device_proof", "research_fail_device_proof"]) {
    assert.match(sql, new RegExp("if coalesce\\(auth\\.role\\(\\),''\\)<>'service_role'"));
    assert.match(sql, new RegExp("grant execute on function public\\." + name + "\\([^;]+ to service_role"));
    assert.doesNotMatch(sql, new RegExp("grant execute on function public\\." + name + "\\([^;]+ to authenticated"));
  }
  assert.match(sql, /research_approve_device_enrolment/);
  assert.match(sql, /self_approval_not_allowed/);
  assert.match(sql, /research_revoke_device_registration/);
});

test("every RPC is revoked from PUBLIC and anon", () => {
  const sql = compact(rpc);
  const names = declarations(rpc, /create\s+or\s+replace\s+function\s+public\.([a-z0-9_]+)/gi);
  for (const name of names) {
    assert.match(sql, new RegExp("revoke execute on function public\\." + name + "\\("),
      `missing EXECUTE revoke for ${name}`);
  }
});

test("only intended public RPCs are executable by authenticated; helper RPCs stay private", () => {
  const sql = compact(rpc);
  const names = declarations(rpc, /create\s+or\s+replace\s+function\s+public\.([a-z0-9_]+)/gi);
  const granted = new Set([...sql.matchAll(/grant execute on function public\.([a-z0-9_]+)\([^;]+ to authenticated;/g)].map((m) => m[1]));
  for (const name of names) {
    if (internalHelpers.has(name)) {
      assert.equal(granted.has(name), false, `internal helper ${name} must not be granted to authenticated`);
    } else {
      assert.equal(granted.has(name), true, `authenticated EXECUTE grant missing for ${name}`);
    }
  }
  assert.equal(granted.size, names.length - internalHelpers.size,
    "unexpected authenticated RPC grant or duplicate function name");
});

test("PostgreSQL workflow grants the internal aggregate helper only inside its disposable assertion and revokes it", () => {
  const sql = compact(postgresAssertions);
  assert.match(sql, /grant execute on function public\.research_create_aggregate_snapshot\(uuid,uuid,uuid,text,date,date,text,integer,jsonb\) to authenticated/);
  assert.match(sql, /revoke execute on function public\.research_create_aggregate_snapshot\(uuid,uuid,uuid,text,date,date,text,integer,jsonb\) from authenticated/);
  assert.ok(sql.indexOf("grant execute on function public.research_create_aggregate_snapshot") <
    sql.indexOf("revoke execute on function public.research_create_aggregate_snapshot"));
  assert.ok(sql.includes("end $$; reset role; revoke execute on function public.research_create_aggregate_snapshot"));
});

test("question storage classification defaults to protected and guards plaintext/ciphertext writes", () => {
  const sql = compact(storageGuard);
  assert.match(sql, /add column if not exists storage_classification text not null default 'protected_encrypted'/);
  assert.match(sql, /update public\.research_questions[\s\S]*where is_sensitive=true/);
  assert.match(sql, /research_enforce_question_storage_classification/);
  assert.match(sql, /published_storage_classification_immutable/);
  assert.match(sql, /question_not_eligible_for_aggregate_safe_storage/);
  assert.match(sql, /research_guard_plaintext_response_storage/);
  assert.match(sql, /plaintext_response_storage_forbidden/);
  assert.match(sql, /research_guard_encrypted_response_storage/);
  assert.match(sql, /encrypted_response_classification_mismatch/);
  assert.match(sql, /sensitive_response_consent_required/);
  assert.match(compact(rpc), /q\.storage_classification='aggregate_safe'/);
  assert.match(compact(calculator), /q\.storage_classification='aggregate_safe'/);
});

test("protected and sensitive answers use ciphertext storage with distinct consent requirements", () => {
  const schemaSql = compact(schema);
  const rpcSql = compact(rpc);
  const tableStart = schemaSql.indexOf("create table public.research_sensitive_responses");
  const tableEnd = schemaSql.indexOf("create table public.research_response_batches", tableStart);
  const encryptedTable = schemaSql.slice(tableStart, tableEnd);
  assert.ok(tableStart >= 0 && tableEnd > tableStart, "encrypted response table definition must exist");
  assert.match(encryptedTable, /consent_purpose text,/);
  assert.match(encryptedTable, /consent_scope text,/);
  assert.match(encryptedTable, /consent_confirmed=false and consent_confirmed_at is null/);
  assert.match(encryptedTable, /octet_length\(ciphertext\) between 32 and 2097152/);

  const start = rpcSql.indexOf("create or replace function public.research_save_encrypted_response");
  const end = rpcSql.indexOf("$function$;", start + 40);
  const saveRpc = rpcSql.slice(start, end);
  assert.ok(start >= 0 && end > start, "encrypted-response RPC must exist");
  assert.match(saveRpc, /security definer/);
  assert.match(saveRpc, /set search_path = ''/);
  assert.match(saveRpc, /auth\.uid\(\)/);
  assert.match(saveRpc, /has_vdc_permission\('collect_research'/);
  assert.match(saveRpc, /storage_classification/);
  assert.match(saveRpc, /protected_encrypted/);
  assert.match(saveRpc, /sensitive_encrypted/);
  assert.match(saveRpc, /specific_sensitive_data_consent_required/);
  assert.match(saveRpc, /research_question_is_visible/);
  assert.match(saveRpc, /research_response_batches/);
  assert.match(saveRpc, /revision_conflict/);
  assert.match(saveRpc, /insert into public\.research_sensitive_responses/);
  assert.doesNotMatch(saveRpc, /insert into public\.research_responses/);
  assert.match(rpcSql, /revoke execute on function public\.research_save_encrypted_response/);
  assert.match(rpcSql, /grant execute on function public\.research_save_encrypted_response/);
});

test("questionnaire authoring RPCs are hardened, version-scoped and audit immutable changes", () => {
  const sql = compact(questionnaireAuthoring);
  for (const name of [
    "research_create_questionnaire",
    "research_create_questionnaire_version",
    "research_save_questionnaire_draft"
  ]) {
    const start = sql.indexOf("create or replace function public." + name);
    const end = sql.indexOf("as $function$", start);
    assert.ok(start >= 0 && end > start, name + " definition missing");
    const header = sql.slice(start, end);
    assert.match(header, /security definer/, name + " must be SECURITY DEFINER");
    assert.match(header, /set search_path = ''/, name + " must use an empty search_path");
    assert.match(sql, new RegExp("grant execute on function public\\." + name + "\\([^;]+ to authenticated"));
  }
  assert.match(sql, /create table public\.research_questionnaire_events/);
  assert.match(sql, /alter table public\.research_questionnaire_events enable row level security/);
  assert.match(sql, /create trigger research_questionnaire_events_immutable/);
  assert.match(sql, /create trigger research_questionnaire_publish_event/);
  assert.doesNotMatch(sql, /grant (insert|update|delete|all)[^;]*on public\.research_questionnaire_events/);
  assert.doesNotMatch(sql, /grant execute on function public\.research_record_questionnaire_publish_event/);
});

test("questionnaire authoring SQL draft has one balanced transaction", () => {
  const sql = compact(questionnaireAuthoring);
  assert.equal((sql.match(/\bbegin\s*;/gi) || []).length, 1);
  assert.equal((sql.match(/\bcommit\s*;/gi) || []).length, 1);
});

test("research SQL does not assign new permissions to VDC roles", () => {
  assert.doesNotMatch(compact(schema), /insert\s+into\s+public\.role_permissions/);
  assert.doesNotMatch(compact(rpc), /insert\s+into\s+public\.role_permissions/);
});

test("sensitive reads require a purpose and append an access event", () => {
  const sql = compact(rpc);
  const start = sql.indexOf("create or replace function public.research_read_sensitive_response");
  assert.notEqual(start, -1);
  const end = sql.indexOf("as $function$", start);
  const next = sql.indexOf("$function$;", end);
  const body = sql.slice(end, next);
  assert.match(body, /access_purpose_required/);
  assert.match(body, /insert into public\.research_access_events/);
  assert.match(body, /view_restricted_research/);
});

test("aggregate snapshot insertion and editing helpers are not callable by authenticated clients", () => {
  const sql = compact(rpc);
  assert.match(sql, /revoke execute on function public\.research_create_aggregate_snapshot\(uuid,uuid,uuid,text,date,date,text,integer,jsonb\) from public, anon, authenticated/);
  assert.match(sql, /revoke execute on function public\.research_update_aggregate_snapshot\(uuid,text,integer,jsonb\) from public, anon, authenticated/);
  assert.doesNotMatch(sql, /grant execute on function public\.research_create_aggregate_snapshot[^;]*to authenticated/);
  assert.doesNotMatch(sql, /grant execute on function public\.research_update_aggregate_snapshot[^;]*to authenticated/);
});

test("question eligibility ledger is tenant-scoped, RLS-protected and excludes sensitive answers", () => {
  const sql = compact(eligibility);
  assert.match(sql, /create table public\.research_question_exposures/);
  assert.match(sql, /alter table public\.research_question_exposures enable row level security/);
  assert.match(sql, /foreign key \(interview_id, vdc_id\)/);
  assert.match(sql, /foreign key \(question_id, vdc_id, questionnaire_version_id\)/);
  assert.match(sql, /not q\.is_sensitive/);
  assert.doesNotMatch(sql, /from public\.research_sensitive_responses/);
  assert.match(sql, /revoke all on public\.research_question_exposures from public, anon, authenticated/);
  assert.match(sql, /revoke execute on function public\.research_capture_question_eligibility\(uuid,integer\) from public, anon, authenticated/);
  assert.match(sql, /security definer/);
  assert.match(sql, /set search_path = ''/);
});

test("interview submission records eligibility for the exact next revision", () => {
  const sql = compact(rpc);
  const start = sql.indexOf("create or replace function public.research_submit_interview");
  const end = sql.indexOf("$function$;", start);
  assert.notEqual(start, -1);
  assert.notEqual(end, -1);
  const body = sql.slice(start, end);
  assert.match(body, /research_capture_question_eligibility\( v_interview\.id,v_interview\.revision_number\+1 \)/);
  assert.ok(body.indexOf("research_capture_question_eligibility") < body.indexOf("update public.research_interviews"));
});

test("automatic calculator is verified-only, version-scoped and excludes sensitive/free-text values", () => {
  const sql = compact(calculator);
  assert.match(sql, /create or replace function public\.research_calculate_aggregate_snapshot/);
  assert.match(sql, /security definer/);
  assert.match(sql, /set search_path = ''/);
  assert.match(sql, /has_vdc_permission\('manage_research'/);
  assert.match(sql, /i\.status='verified'/);
  assert.match(sql, /e\.interview_revision_number=i\.revision_number/);
  assert.match(sql, /e\.eligibility_status='eligible'/);
  assert.match(sql, /q\.storage_classification='aggregate_safe'/);
  assert.doesNotMatch(sql, /research_sensitive_responses/);
  assert.match(sql, /research_create_aggregate_snapshot/);
  assert.match(sql, /source_data_fingerprint/);
  assert.match(sql, /md5\(coalesce\(string_agg/);
  assert.match(sql, /revoke execute on function public\.research_calculate_aggregate_snapshot/);
  assert.match(sql, /grant execute on function public\.research_calculate_aggregate_snapshot[^;]*to authenticated/);
  assert.doesNotMatch(sql, /grant execute on function public\.research_calculate_aggregate_snapshot[^;]*to anon/);
});

test("offline response batch ledger stores the expected revision used by its RPC", () => {
  const sql = compact(schema);
  assert.match(sql, /create table public\.research_response_batches\s*\([\s\S]*?expected_revision integer not null check \(expected_revision >= 0\)/);
  assert.match(compact(rpc), /expected_revision/);
});

test("offline response batch fingerprint constraint validates a 32-character hexadecimal MD5", () => {
  const sql = compact(schema);
  const expected = "payload_fingerprint text not null check (" +
    "length(payload_fingerprint)=32 and payload_fingerprint !~ " + "'[^a-f0-9]'" + ")";
  assert.ok(sql.includes(expected));
});

test("respondent privacy lifecycle supports withdrawal, scheduled retention and anonymisation", () => {
  const sql = compact(rpc);
  for (const name of [
    "research_withdraw_respondent_consent",
    "research_schedule_respondent_retention",
    "research_anonymise_expired_respondent"
  ]) {
    assert.ok(sql.includes("create or replace function public." + name + "("),
      `missing privacy lifecycle RPC ${name}`);
    assert.ok(sql.includes("revoke execute on function public." + name + "("),
      `missing PUBLIC/anon revoke for ${name}`);
    assert.ok(sql.includes("grant execute on function public." + name + "("),
      `missing authenticated grant for ${name}`);
  }
  const withdrawal = sql.slice(
    sql.indexOf("create or replace function public.research_withdraw_respondent_consent"),
    sql.indexOf("create or replace function public.research_schedule_respondent_retention")
  );
  assert.match(withdrawal, /consent_withdrawn_at/);
  assert.match(withdrawal, /delete from public\.research_responses/);
  assert.match(withdrawal, /delete from public\.research_sensitive_responses/);
  assert.match(withdrawal, /consent_withdrawal/);
  const createIdentity = sql.slice(
    sql.indexOf("create or replace function public.research_create_private_respondent"),
    sql.indexOf("create or replace function public.research_read_private_respondent")
  );
  assert.match(createIdentity, /consent_questionnaire_version_id/);
  assert.match(createIdentity, /consent_text_snapshot/);
  assert.match(createIdentity, /consent_text_must_match_published_study_questionnaire/);
  const anonymise = sql.slice(
    sql.indexOf("create or replace function public.research_anonymise_expired_respondent"),
    sql.indexOf("-- validate response json")
  );
  assert.match(anonymise, /retention_review_at/);
  assert.match(anonymise, /identity_anonymisation/);
  assert.match(anonymise, /gen_random_uuid\(\)/);
});


test("study management uses permission-gated RPCs, published instruments and append-only history", () => {
  const sql = compact(studyManagement);
  for (const name of [
    "research_list_studies",
    "research_create_study",
    "research_update_study",
    "research_attach_study_instrument",
    "research_transition_study"
  ]) {
    assert.ok(sql.includes("create or replace function public." + name + "("), `missing study RPC ${name}`);
    assert.ok(sql.includes("revoke all on function public." + name + "("), `missing revoke for ${name}`);
    assert.ok(sql.includes("grant execute on function public." + name + "("), `missing authenticated grant for ${name}`);
  }
  assert.match(sql, /security definer/);
  assert.match(sql, /set search_path = ''/);
  assert.match(sql, /has_vdc_permission\('manage_research'/);
  assert.match(sql, /qv\.status='published'/);
  assert.match(sql, /study_requires_published_instrument/);
  assert.match(sql, /study_must_be_draft_or_paused_to_edit/);
  assert.match(sql, /research_study_events_immutable/);
  assert.match(sql, /revoke insert,update,delete on public\.research_studies from authenticated/);
  assert.match(sql, /revoke insert,update,delete on public\.research_study_instruments from authenticated/);
  assert.match(sql, /research_study_events/);
});


test("statistics review RPCs enforce VDC scope and hide drafts from aggregate-only viewers", () => {
  const sql = compact(statisticsReview);
  for (const name of ["research_list_aggregate_snapshots","research_list_snapshot_events"]) {
  assert.match(researchUi, /p_status: "published"/);
  assert.match(researchIndex, /id="researchMasterRecordPage"/);
  assert.match(researchIndex, /Device enrolment and key recovery are not enabled in this preview/);
  assert.match(researchUi, /No research contributions have been formally published/);
    assert.ok(sql.includes("create or replace function public." + name + "("), `missing statistics review RPC ${name}`);
    assert.ok(sql.includes("revoke all on function public." + name + "("), `missing revoke for ${name}`);
    assert.ok(sql.includes("grant execute on function public." + name + "("), `missing authenticated grant for ${name}`);
  }
  assert.match(sql, /security definer/);
  assert.match(sql, /set search_path = ''/);
  assert.match(sql, /has_vdc_permission\('view_research_aggregates'/);
  assert.match(sql, /s\.status in \('approved','published'\)/);
  assert.match(sql, /s\.vdc_id=p_vdc_id/);
  assert.match(sql, /aggregate_snapshot_read_not_authorised/);
  assert.match(sql, /snapshot_event_read_not_authorised/);
  assert.match(sql, /p_limit>100/);
});


test("aggregate publication fails closed until approved disclosure policy and independent enforcement review exist", () => {
  const sql = compact(publicationGate);
  assert.match(sql, /create schema if not exists research_private/);
  assert.match(sql, /create table if not exists research_private\.disclosure_publication_policies/);
  assert.match(sql, /publication_enabled boolean not null default false/);
  assert.match(sql, /approval_document_sha256/);
  assert.match(sql, /enforcement_verified_by/);
  assert.match(sql, /approved_by <> enforcement_verified_by/);
  assert.match(sql, /revoke all on schema research_private from public, anon, authenticated/);
  assert.match(sql, /revoke all on research_private\.disclosure_publication_policies from public, anon, authenticated/);
  assert.match(sql, /security definer set search_path = ''/);
  assert.match(sql, /disclosure_publication_policy_not_approved/);
  assert.match(sql, /before insert or update on public\.research_aggregate_snapshots/);
  assert.doesNotMatch(sql, /grant .*research_private/i);
});


test("encrypted response submission requires a live device owned by the authenticated VDC member", () => {
  const sql = compact(deviceBoundResponse);
  assert.match(sql, /revoke execute on function public\.research_save_encrypted_response\([^;]+ from public, anon, authenticated/);
  assert.match(sql, /create or replace function public\.research_save_encrypted_response_from_device/);
  assert.match(sql, /d\.id=p_device_registration_id/);
  assert.match(sql, /d\.vdc_id=v_interview_vdc/);
  assert.match(sql, /d\.user_id=v_actor/);
  assert.match(sql, /d\.status='active'/);
  assert.match(sql, /ua\.account_status='active'/);
  assert.match(sql, /m\.status='approved'/);
  assert.match(sql, /for share of d/);
  assert.match(sql, /research_save_encrypted_response\(/);
  assert.match(sql, /grant execute on function public\.research_save_encrypted_response_from_device\([^;]+ to authenticated/);
  assert.doesNotMatch(sql, /grant execute on function public\.research_save_encrypted_response\([^;]+ to authenticated/);
  assert.match(sql, /revoke execute on function public\.research_save_sensitive_response\([^;]+ from public, anon, authenticated/);
  assert.match(sql, /create or replace function public\.research_save_sensitive_response_from_device/);
  assert.match(sql, /grant execute on function public\.research_save_sensitive_response_from_device\([^;]+ to authenticated/);
  assert.doesNotMatch(sql, /grant execute on function public\.research_save_sensitive_response\([^;]+ to authenticated/);
  assert.match(sql, /revoke execute on function public\.research_create_private_respondent\([^;]+ from public, anon, authenticated/);
  assert.match(sql, /create or replace function public\.research_create_private_respondent_from_device/);
  assert.match(sql, /grant execute on function public\.research_create_private_respondent_from_device\([^;]+ to authenticated/);
  assert.match(sql, /revoke execute on function public\.research_read_private_respondent\([^;]+ from public, anon, authenticated/);
  assert.match(sql, /create or replace function public\.research_read_private_respondent_from_device/);
  assert.match(sql, /grant execute on function public\.research_read_private_respondent_from_device\([^;]+ to authenticated/);
  assert.match(sql, /revoke execute on function public\.research_read_sensitive_response\([^;]+ from public, anon, authenticated/);
  assert.match(sql, /create or replace function public\.research_read_sensitive_response_from_device/);
  assert.match(sql, /grant execute on function public\.research_read_sensitive_response_from_device\([^;]+ to authenticated/);
});


test("all protected-data device wrappers lock device and membership state before delegation", () => {
  const sql = compact(deviceBoundResponse);
  const wrappers = [
    "research_save_encrypted_response_from_device",
    "research_save_sensitive_response_from_device",
    "research_create_private_respondent_from_device",
    "research_read_private_respondent_from_device",
    "research_read_sensitive_response_from_device"
  ];
  for (const name of wrappers) {
    const start = sql.indexOf("create or replace function public." + name);
    const end = sql.indexOf("$function$;", start);
    assert.notEqual(start, -1, "missing wrapper " + name);
    assert.notEqual(end, -1, "missing body terminator for " + name);
    const body = sql.slice(start, end);
    assert.match(body, /security definer/);
    assert.match(body, /set search_path = ''/);
    assert.match(body, /d\.status='active'/);
    assert.match(body, /d\.user_id=v_actor/);
    assert.match(body, /d\.vdc_id=/);
    assert.match(body, /ua\.account_status='active'/);
    assert.match(body, /m\.status='approved'/);
    assert.match(body, /for share of d, ua, m/);
  }
});


test("device enrolment never trusts client-asserted hardware assurance", () => {
  const sql = compact(rpc);
  const start = sql.indexOf("create or replace function public.research_request_device_enrolment");
  const end = sql.indexOf("$function$;", start);
  assert.notEqual(start, -1, "missing device enrolment RPC");
  assert.notEqual(end, -1, "missing device enrolment function terminator");
  const body = sql.slice(start, end);
  assert.match(body, /p_proof_signing_fingerprint,'unverified','pending_proof'/);
  assert.doesNotMatch(body, /assurance_level,p_assurance_level/);
});


test("study key envelope storage is device-scoped, RLS-protected and stores no plaintext data key", () => {
  const sql = compact(studyKeyEnvelope);
  const tables = [
    "research_study_key_versions",
    "research_study_key_envelopes"
  ];
  for (const table of tables) {
    assert.ok(sql.includes("create table public." + table));
    assert.ok(sql.includes("alter table public." + table + " enable row level security"));
    assert.ok(sql.includes("create policy " + table.replace("research_", "research_") + "_no_direct_client_access"));
    assert.ok(sql.includes("on public." + table + " for all to authenticated using (false) with check (false)"));
    assert.ok(sql.includes("revoke all on table public." + table + " from public,anon,authenticated"));
  }
  assert.match(sql, /unique \(key_version_id,device_registration_id\)/);
  assert.match(sql, /recipient_key_fingerprint text not null/);
  assert.match(sql, /wrapped_study_key text not null/);
  assert.doesNotMatch(sql, /data_key/);
});

test("study key lifecycle RPCs are hardened and have explicit client ACLs", () => {
  const sql = compact(studyKeyEnvelope);
  const names = [
    "research_create_study_key_version",
    "research_store_study_key_envelope",
    "research_activate_study_key_version",
    "research_get_study_key_envelope",
    "research_revoke_study_key_version"
  ];
  const starts = [...sql.matchAll(/create or replace function public\.(research_[a-z0-9_]+)/g)]
    .map(match => match[1]);
  assert.deepEqual(starts, names);
  for (const name of names) {
    const start = sql.indexOf("create or replace function public." + name);
    const end = sql.indexOf("$function$;", start);
    assert.notEqual(end, -1, "missing function body terminator for " + name);
    const body = sql.slice(start, end);
    assert.match(body, /security definer/);
    assert.match(body, /set search_path = ''/);
    assert.match(body, /auth\.uid\(\)/);
    assert.ok(sql.includes("revoke all on function public." + name));
    assert.ok(sql.includes("grant execute on function public." + name));
  }
  assert.match(sql, /d\.status='active'/);
  assert.match(sql, /d\.public_key_fingerprint=p_recipient_key_fingerprint/);
  assert.match(sql, /d\.user_id=v_actor/);
  assert.match(sql, /m\.status='approved'/);
  assert.match(sql, /study_key_envelope_missing_for_assigned_device/);
  assert.match(sql, /study_key_version_still_protects_stored_data/);
  assert.match(sql, /v_status not in \('active','retired'\)/);
});


test("protected data RPCs require and lock the matching active device study-key envelope", () => {
  const sql = compact(deviceBoundResponse);
  const envelopeJoins = sql.split("join public.research_study_key_envelopes e on e.key_version_id=k.id").length - 1;
  assert.equal(envelopeJoins, 5);
  const locks = sql.split("for share of k,e").length - 1;
  assert.equal(locks, 5);
  assert.ok(sql.includes("k.status='active'"));
  assert.ok(sql.includes("k.status in ('active','retired')"));
  assert.ok(sql.includes("active_study_key_envelope_required"));
  assert.ok(sql.includes("study_key_envelope_not_available_for_device"));
});


test("Research UI is integrated into the authenticated VDC app with permission and privacy gates", () => {
  assert.match(researchIndex, /id="researchTab"/);
  assert.match(researchIndex, /styles-v61\.css/);
  assert.match(researchIndex, /app-v86\.js/);
  assert.match(researchApp, /sw-v101\.js/);
  assert.match(researchSw, /v111/);
  assert.match(researchSw, /research-module\.js/);
  assert.match(researchSw, /research-questionnaire-catalogue\.mjs/);
  assert.match(researchUi, /research-questionnaire-catalogue\.mjs/);
  assert.equal(researchCataloguePreview, researchCatalogueSource, "offline questionnaire catalogue must match the canonical source");
  assert.match(researchIndex, /<section id="research" class="panel">/);
  assert.match(researchIndex, /src="research-module\.js"/);
  assert.ok(researchIndex.indexOf('src="research-module.js"') < researchIndex.indexOf('src="app-v86.js"'),
    "Research hooks must load before authenticated app initialization");
  assert.match(researchApp, /getTorroBahResearchContext/);
  assert.match(researchApp, /initializeResearchPanel/);
  assert.match(researchUi, /get_my_vdc_permissions/);
  assert.match(researchUi, /researchCanManage/);
  assert.match(researchUi, /researchCanCollect/);
  assert.match(researchUi, /researchCanReview/);
  assert.match(researchUi, /research_create_study/);
  assert.match(researchUi, /research_create_questionnaire/);
  assert.match(researchUi, /research_save_questionnaire_draft/);
  assert.match(researchUi, /research_publish_questionnaire_version/);
  assert.match(researchUi, /research_attach_study_instrument/);
  assert.match(researchUi, /researchCanViewReports/);
  assert.match(researchUi, /research_list_aggregate_snapshots/);
  assert.match(researchIndex, /id="researchReportsPage"/);
  assert.match(researchUi, /option\.disabled = approvalRequired/);
  assert.match(researchIndex, /id="researchQuestionnairePreview"/);
  assert.match(researchUi, /ADAPTIVE_OCCUPATION_QUESTIONS/);
  assert.match(researchUi, /separately encrypted/);
  assert.match(researchUi, /Review wording, answer options, consent and sensitive-data necessity/);
  assert.doesNotMatch(researchUi, /from\(["']research_respondents_private["']\)/);
  assert.doesNotMatch(researchUi, /from\(["']research_sensitive_responses["']\)/);
  assert.match(researchStyles, /#research \.module-subnav/);
});


test("research enumerator assignment is audited, device-ready and RPC-only", () => {
  const sql = compact(studyManagement);
  assert.match(sql, /create or replace function public\.research_assign_enumerator/);
  assert.match(sql, /security definer/);
  assert.match(sql, /set search_path = ''/);
  assert.match(sql, /active_approved_vdc_member_required/);
  assert.match(sql, /active_research_device_required_before_assignment/);
  assert.match(sql, /latest_study_key_envelope_required_for_assignee/);
  assert.match(sql, /overlapping_active_research_assignment_exists/);
  assert.match(sql, /enumerator_assigned/);
  assert.match(sql, /revoke insert,update,delete on public\.research_assignments from authenticated/);
  assert.match(sql, /grant execute on function public\.research_assign_enumerator/);
});
