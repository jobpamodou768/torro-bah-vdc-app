import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";

const base = process.env.SUPABASE_URL;
const anonKey = process.env.SUPABASE_ANON_KEY;
const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
assert.ok(base && anonKey && serviceKey, "Local Supabase URL and keys must be provided by the test runner.");

async function request(path, { key = anonKey, token = key, method = "GET", body, headers = {} } = {}) {
  const response = await fetch(new URL(path, base), {
    method,
    headers: {
      apikey: key,
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
      ...headers
    },
    body: body === undefined ? undefined : JSON.stringify(body)
  });
  const text = await response.text();
  let data = null;
  try { data = text ? JSON.parse(text) : null; } catch { data = text; }
  return { response, data };
}

async function createUser(label) {
  const email = `research-${label}-${randomUUID()}@example.test`;
  const password = randomBytes(32).toString("base64url");
  const { response, data } = await request("/auth/v1/admin/users", {
    key: serviceKey,
    method: "POST",
    body: { email, password, email_confirm: true }
  });
  assert.ok(response.ok, `Auth admin user creation failed for ${label}: ${JSON.stringify(data)}`);
  const id = data?.id || data?.user?.id;
  assert.ok(id, `Auth did not return a user id for ${label}.`);
  return { id, email, password };
}

async function signIn(user) {
  const { response, data } = await request("/auth/v1/token?grant_type=password", {
    key: anonKey,
    method: "POST",
    body: { email: user.email, password: user.password }
  });
  assert.equal(response.status, 200, `Supabase Auth password sign-in failed: ${JSON.stringify(data)}`);
  assert.ok(data?.access_token, "Supabase Auth did not return a JWT access token.");
  return data.access_token;
}

async function insert(table, rows) {
  const { response, data } = await request(`/rest/v1/${table}`, {
    key: serviceKey,
    method: "POST",
    body: rows,
    headers: { Prefer: "return=representation" }
  });
  assert.ok(response.ok, `Service-role fixture insert failed for ${table}: ${JSON.stringify(data)}`);
  return data;
}

async function patch(table, filter, values) {
  const { response, data } = await request(`/rest/v1/${table}?${filter}`, {
    key: serviceKey,
    method: "PATCH",
    body: values,
    headers: { Prefer: "return=minimal" }
  });
  assert.ok(response.ok, `Service-role fixture update failed for ${table}: ${JSON.stringify(data)}`);
}

async function rows(table, token, query = "select=*", key = anonKey) {
  const { response, data } = await request(`/rest/v1/${table}?${query}`, { key, token });
  assert.ok(response.ok, `PostgREST SELECT failed for ${table}: ${JSON.stringify(data)}`);
  return data;
}

async function rpc(token, args) {
  return request("/rest/v1/rpc/research_withdraw_participant_consent", {
    token,
    method: "POST",
    body: args
  });
}

const vdc = "00000000-0000-4000-8000-000000000001";
const study = "00000000-0000-4000-8000-000000000010";
const currentAuth = "00000000-0000-4000-8000-000000000020";
const oldAuth = "00000000-0000-4000-8000-000000000021";
const consentA = "00000000-0000-4000-8000-000000000030";
const consentB = "00000000-0000-4000-8000-000000000031";
const consentOld = "00000000-0000-4000-8000-000000000032";
const today = new Date();
const date = (offset) => {
  const d = new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth(), today.getUTCDate() + offset));
  return d.toISOString().slice(0, 10);
};

const enumeratorA = await createUser("enumerator-a");
const enumeratorB = await createUser("enumerator-b");
const manager = await createUser("manager");
const auditor = await createUser("auditor");
const [tokenA, tokenB, managerToken, auditorToken] = await Promise.all([
  signIn(enumeratorA), signIn(enumeratorB), signIn(manager), signIn(auditor)
]);

await insert("test_vdc_permissions", [
  { user_id: manager.id, vdc_id: vdc, permission_code: "manage_research_enumerator_assignments" },
  { user_id: auditor.id, vdc_id: vdc, permission_code: "audit_research_history" }
]);

await insert("research_fieldwork_authorizations", [
  { id: currentAuth, vdc_id: vdc, study_id: study, status: "authorized", fieldwork_start: date(-1), fieldwork_end: date(1) },
  { id: oldAuth, vdc_id: vdc, study_id: study, status: "revoked", fieldwork_start: date(-10), fieldwork_end: date(-5) }
]);

await insert("research_enumerator_assignments", [
  { id: "00000000-0000-4000-8000-000000000040", vdc_id: vdc, study_id: study, fieldwork_authorization_id: currentAuth, enumerator_user_id: enumeratorA.id, status: "active", assignment_start: date(-1), assignment_end: date(1) },
  { id: "00000000-0000-4000-8000-000000000041", vdc_id: vdc, study_id: study, fieldwork_authorization_id: currentAuth, enumerator_user_id: enumeratorB.id, status: "active", assignment_start: date(-1), assignment_end: date(1) },
  { id: "00000000-0000-4000-8000-000000000042", vdc_id: vdc, study_id: study, fieldwork_authorization_id: oldAuth, enumerator_user_id: enumeratorA.id, status: "active", assignment_start: date(-10), assignment_end: date(-5) }
]);

await insert("research_participant_consents", [
  { id: consentA, vdc_id: vdc, study_id: study, fieldwork_authorization_id: currentAuth, recorded_by: enumeratorA.id, participant_ref: "PSEUDO-LOCAL-A", consent_decision: "agreed" },
  { id: consentB, vdc_id: vdc, study_id: study, fieldwork_authorization_id: currentAuth, recorded_by: enumeratorA.id, participant_ref: "PSEUDO-LOCAL-B", consent_decision: "agreed" },
  { id: consentOld, vdc_id: vdc, study_id: study, fieldwork_authorization_id: oldAuth, recorded_by: enumeratorA.id, participant_ref: "PSEUDO-LOCAL-OLD", consent_decision: "agreed" }
]);

await insert("research_participant_consent_events", [
  { vdc_id: vdc, consent_id: consentA, actor_user_id: enumeratorA.id, event_type: "consent_agreed", event_data: {} },
  { vdc_id: vdc, consent_id: consentB, actor_user_id: enumeratorA.id, event_type: "consent_agreed", event_data: {} },
  { vdc_id: vdc, consent_id: consentOld, actor_user_id: enumeratorA.id, event_type: "consent_agreed", event_data: {} }
]);

const aRows = await rows("research_participant_consents", tokenA, `select=id,participant_ref&vdc_id=eq.${vdc}`);
assert.deepEqual(new Set(aRows.map(x => x.id)), new Set([consentA, consentB]), "Enumerator A must see only own records for current authorised fieldwork.");
const bRows = await rows("research_participant_consents", tokenB, `select=id&vdc_id=eq.${vdc}`);
assert.equal(bRows.length, 0, "Enumerator B must not see another enumerator's consent records.");
const oldAuthRows = await rows("research_fieldwork_authorizations", tokenA, `select=id&id=eq.${oldAuth}`);
assert.equal(oldAuthRows.length, 0, "Enumerator must not read revoked/expired authorization.");
const bEvents = await rows("research_participant_consent_events", tokenB, `select=id&vdc_id=eq.${vdc}`);
assert.equal(bEvents.length, 0, "Enumerator B must not see another enumerator's consent events.");

const deniedOtherEnumerator = await rpc(tokenB, {
  p_vdc_id: vdc, p_consent_id: consentA,
  p_scope: "future_collection_only", p_channel: "participant"
});
assert.equal(deniedOtherEnumerator.response.status, 403, "Another assigned enumerator's withdrawal must be denied.");
const unchangedAfterDenied = await rows("research_participant_consents", serviceKey, `select=id,withdrawn_at&id=eq.${consentA}`, serviceKey);
assert.equal(unchangedAfterDenied[0]?.withdrawn_at, null, "Denied withdrawal must not mutate consent history.");

const ownWithdrawal = await rpc(tokenA, {
  p_vdc_id: vdc, p_consent_id: consentA,
  p_scope: "future_collection_only", p_channel: "participant"
});
assert.ok(ownWithdrawal.response.ok, `Enumerator must be able to withdraw their own current record: ${JSON.stringify(ownWithdrawal.data)}`);
const ownEvents = await rows("research_participant_consent_events", tokenA, `select=id&consent_id=eq.${consentA}`);
assert.equal(ownEvents.length, 2, "Enumerator must see their own consent and withdrawal events.");

await patch("research_fieldwork_authorizations", `id=eq.${currentAuth}`, { status: "revoked" });
const hiddenAfterRevocation = await rows("research_participant_consents", tokenA, `select=id&vdc_id=eq.${vdc}`);
assert.equal(hiddenAfterRevocation.length, 0, "Enumerator must lose consent-register access when fieldwork is revoked.");
const hiddenAuthorization = await rows("research_fieldwork_authorizations", tokenA, `select=id&id=eq.${currentAuth}`);
assert.equal(hiddenAuthorization.length, 0, "Enumerator must lose authorization access after revocation.");

const deniedAfterRevocation = await rpc(tokenA, {
  p_vdc_id: vdc, p_consent_id: consentB,
  p_scope: "future_collection_only", p_channel: "participant"
});
assert.equal(deniedAfterRevocation.response.status, 403, "Enumerator withdrawal must be denied after fieldwork revocation.");

const managerWithdrawal = await rpc(managerToken, {
  p_vdc_id: vdc, p_consent_id: consentB,
  p_scope: "future_and_existing_data_review", p_channel: "participant"
});
assert.ok(managerWithdrawal.response.ok, `VDC manager must retain withdrawal capability after fieldwork closure: ${JSON.stringify(managerWithdrawal.data)}`);

const managerRows = await rows("research_participant_consents", managerToken, `select=id&vdc_id=eq.${vdc}`);
assert.equal(managerRows.length, 3, "VDC assignment manager must retain VDC-wide consent register access.");
const auditRows = await rows("research_participant_consents", auditorToken, `select=id&vdc_id=eq.${vdc}`);
assert.equal(auditRows.length, 3, "Auditor must retain VDC-wide consent register visibility.");
const auditEvents = await rows("research_participant_consent_events", auditorToken, `select=id&vdc_id=eq.${vdc}`);
assert.equal(auditEvents.length, 5, "Auditor must retain full consent lifecycle audit visibility.");

console.log("PASS: real local Supabase Auth sign-in, JWT identity, PostgREST RLS, cross-enumerator privacy, live authorization, withdrawal RPC and manager/auditor access.");
