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

async function hasVdcPermission(token, permissionCode, vdcId) {
  const { response, data } = await request("/rest/v1/rpc/has_vdc_permission", {
    token,
    method: "POST",
    body: { p_permission_code: permissionCode, p_vdc_id: vdcId }
  });
  assert.ok(response.ok, `Permission check RPC failed for ${permissionCode}: ${JSON.stringify(data)}`);
  return data;
}

async function rpc(token, args) {
  return request("/rest/v1/rpc/research_withdraw_participant_consent", {
    token,
    method: "POST",
    body: args
  });
}

async function captureConsent(token, vdcId, studyId, authorizationId, protocolRef, participantRef) {
  return request("/rest/v1/rpc/research_record_participant_consent", {
    token,
    method: "POST",
    body: {
      p_vdc_id: vdcId,
      p_study_id: studyId,
      p_authorization_id: authorizationId,
      p_participant_ref: participantRef,
      p_protocol_ref: protocolRef,
      p_consent_version: "v1",
      p_decision: "agreed",
      p_method: "written"
    }
  });
}

const vdc = "00000000-0000-4000-8000-000000000001";
const study = "00000000-0000-4000-8000-000000000010";
const currentAuth = "00000000-0000-4000-8000-000000000020";
const vdcB = "00000000-0000-4000-8000-000000000002";
const studyB = "00000000-0000-4000-8000-000000000011";
const otherVdcAuth = "00000000-0000-4000-8000-000000000022";
const oldAuth = "00000000-0000-4000-8000-000000000021";
const dummyConsentId = "00000000-0000-4000-8000-000000000030";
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
const chairperson = await createUser("chairperson");
const otherVdcEnumerator = await createUser("other-vdc-enumerator");
const [tokenA, tokenB, managerToken, auditorToken, chairpersonToken, otherVdcToken] = await Promise.all([
  signIn(enumeratorA), signIn(enumeratorB), signIn(manager), signIn(auditor), signIn(chairperson), signIn(otherVdcEnumerator)
]);

const anonymousRead = await request(`/rest/v1/research_participant_consents?select=id`, { key: anonKey, token: anonKey });
assert.ok(!anonymousRead.response.ok, "Anonymous API role must not read the consent register.");
const anonymousWithdrawal = await request("/rest/v1/rpc/research_withdraw_participant_consent", {
  key: anonKey,
  token: anonKey,
  method: "POST",
  body: { p_vdc_id: vdc, p_consent_id: dummyConsentId, p_scope: "future_collection_only", p_channel: "participant" }
});
assert.ok(!anonymousWithdrawal.response.ok, "Anonymous API role must not execute the consent withdrawal RPC.");

await insert("members", [
  { id: "c0000000-0000-4000-8000-000000000001", user_id: enumeratorA.id, status: "approved", vdc_id: vdc },
  { id: "c0000000-0000-4000-8000-000000000002", user_id: enumeratorB.id, status: "approved", vdc_id: vdc },
  { id: "c0000000-0000-4000-8000-000000000003", user_id: manager.id, status: "approved", vdc_id: vdc },
  { id: "c0000000-0000-4000-8000-000000000004", user_id: auditor.id, status: "approved", vdc_id: vdc },
  { id: "c0000000-0000-4000-8000-000000000005", user_id: otherVdcEnumerator.id, status: "approved", vdc_id: vdcB },
  { id: "c0000000-0000-4000-8000-000000000006", user_id: chairperson.id, status: "approved", vdc_id: vdc }
]);
await insert("user_accounts", [
  { id: enumeratorA.id, member_id: "c0000000-0000-4000-8000-000000000001", account_status: "active" },
  { id: enumeratorB.id, member_id: "c0000000-0000-4000-8000-000000000002", account_status: "active" },
  { id: manager.id, member_id: "c0000000-0000-4000-8000-000000000003", account_status: "active" },
  { id: auditor.id, member_id: "c0000000-0000-4000-8000-000000000004", account_status: "active" },
  { id: otherVdcEnumerator.id, member_id: "c0000000-0000-4000-8000-000000000005", account_status: "active" },
  { id: chairperson.id, member_id: "c0000000-0000-4000-8000-000000000006", account_status: "active" }
]);
await insert("member_role_assignments", [
  { id: "d0000000-0000-4000-8000-000000000001", member_id: "c0000000-0000-4000-8000-000000000001", role_id: "b0000000-0000-4000-8000-000000000014", vdc_id: vdc, is_active: true, start_date: date(-1), end_date: null },
  { id: "d0000000-0000-4000-8000-000000000002", member_id: "c0000000-0000-4000-8000-000000000002", role_id: "b0000000-0000-4000-8000-000000000014", vdc_id: vdc, is_active: true, start_date: date(-1), end_date: null },
  { id: "d0000000-0000-4000-8000-000000000003", member_id: "c0000000-0000-4000-8000-000000000003", role_id: "b0000000-0000-4000-8000-000000000015", vdc_id: vdc, is_active: true, start_date: date(-1), end_date: null },
  { id: "d0000000-0000-4000-8000-000000000004", member_id: "c0000000-0000-4000-8000-000000000004", role_id: "b0000000-0000-4000-8000-000000000016", vdc_id: vdc, is_active: true, start_date: date(-1), end_date: null },
  { id: "d0000000-0000-4000-8000-000000000005", member_id: "c0000000-0000-4000-8000-000000000005", role_id: "b0000000-0000-4000-8000-000000000014", vdc_id: vdcB, is_active: true, start_date: date(-1), end_date: null },
  { id: "d0000000-0000-4000-8000-000000000006", member_id: "c0000000-0000-4000-8000-000000000006", role_id: "b0000000-0000-4000-8000-000000000017", vdc_id: vdc, is_active: true, start_date: date(-1), end_date: null }
]);

const expectedRolePermissions = [
  [managerToken, ["create_research_projects", "manage_research_enumerator_assignments", "manage_research_governance", "manage_research_indicators", "manage_research_instruments", "request_research_fieldwork"]],
  [chairpersonToken, ["approve_research_instruments", "approve_research_projects", "authorize_research_fieldwork", "review_research_indicators"]],
  [auditorToken, ["audit_research_history"]]
];
for (const [roleToken, permissions] of expectedRolePermissions) {
  for (const permissionCode of permissions) {
    assert.equal(await hasVdcPermission(roleToken, permissionCode, vdc), true,
      `Named-role fixture must receive its mapped permission: ${permissionCode}`);
  }
}
const roleSeparationChecks = [
  [managerToken, "audit_research_history"],
  [managerToken, "authorize_research_fieldwork"],
  [chairpersonToken, "manage_research_enumerator_assignments"],
  [chairpersonToken, "manage_research_instruments"],
  [auditorToken, "manage_research_enumerator_assignments"],
  [auditorToken, "approve_research_projects"]
];
for (const [roleToken, forbiddenPermission] of roleSeparationChecks) {
  assert.equal(await hasVdcPermission(roleToken, forbiddenPermission, vdc), false,
    `Role must not inherit an unrelated Research permission: ${forbiddenPermission}`);
}

await insert("research_studies", [
  { id: study, vdc_id: vdc, status: "approved", created_by: manager.id },
  { id: studyB, vdc_id: vdcB, status: "approved", created_by: manager.id }
]);

const questionSchema = [{ id: "Q1", type: "text", prompt: "Synthetic question" }];
const digestAResult = await request("/rest/v1/rpc/research_instrument_content_digest", {
  key: serviceKey, token: serviceKey, method: "POST",
  body: {
    p_code: "RESEARCH_TEST_050", p_version: "v1",
    p_title: "Synthetic consent instrument A",
    p_purpose: "Synthetic-only instrument for local Auth RLS acceptance.",
    p_schema: questionSchema
  }
});
assert.ok(digestAResult.response.ok, "Instrument A digest calculation failed.");
const digestBResult = await request("/rest/v1/rpc/research_instrument_content_digest", {
  key: serviceKey, token: serviceKey, method: "POST",
  body: {
    p_code: "RESEARCH_TEST_051", p_version: "v1",
    p_title: "Synthetic consent instrument B",
    p_purpose: "Synthetic-only instrument for local Auth RLS acceptance.",
    p_schema: questionSchema
  }
});
assert.ok(digestBResult.response.ok, "Instrument B digest calculation failed.");
const digestA = digestAResult.data;
const digestB = digestBResult.data;
const instrumentA = "00000000-0000-4000-8000-000000000050";
const instrumentB = "00000000-0000-4000-8000-000000000051";
await insert("research_instruments", [
  { id: instrumentA, vdc_id: vdc, study_id: study, instrument_code: "RESEARCH_TEST_050", instrument_version: "v1", title: "Synthetic consent instrument A", purpose: "Synthetic-only instrument for local Auth RLS acceptance.", question_schema: questionSchema, status: "approved", created_by: manager.id, approved_by: auditor.id, approved_at: new Date().toISOString(), content_digest: digestA },
  { id: instrumentB, vdc_id: vdcB, study_id: studyB, instrument_code: "RESEARCH_TEST_051", instrument_version: "v1", title: "Synthetic consent instrument B", purpose: "Synthetic-only instrument for local Auth RLS acceptance.", question_schema: questionSchema, status: "approved", created_by: manager.id, approved_by: auditor.id, approved_at: new Date().toISOString(), content_digest: digestB }
]);

await insert("research_fieldwork_authorizations", [
  { id: currentAuth, vdc_id: vdc, study_id: study, status: "authorized", fieldwork_start: date(-1), fieldwork_end: date(1), safeguards: { consent_protocol_ref: "CONSENT-PROTOCOL-A" }, instrument_id: instrumentA, instrument_version: "v1", instrument_digest: digestA },
  { id: oldAuth, vdc_id: vdc, study_id: study, status: "revoked", fieldwork_start: date(-10), fieldwork_end: date(-5), safeguards: { consent_protocol_ref: "CONSENT-PROTOCOL-A" }, instrument_id: instrumentA, instrument_version: "v1", instrument_digest: digestA },
  { id: otherVdcAuth, vdc_id: vdcB, study_id: studyB, status: "authorized", fieldwork_start: date(-1), fieldwork_end: date(1), safeguards: { consent_protocol_ref: "CONSENT-PROTOCOL-B" }, instrument_id: instrumentB, instrument_version: "v1", instrument_digest: digestB }
]);

await insert("research_enumerator_assignments", [
  { id: "00000000-0000-4000-8000-000000000040", vdc_id: vdc, study_id: study, fieldwork_authorization_id: currentAuth, enumerator_user_id: enumeratorA.id, status: "active", assignment_start: date(-1), assignment_end: date(1) },
  { id: "00000000-0000-4000-8000-000000000041", vdc_id: vdc, study_id: study, fieldwork_authorization_id: currentAuth, enumerator_user_id: enumeratorB.id, status: "active", assignment_start: date(-1), assignment_end: date(1) },
  { id: "00000000-0000-4000-8000-000000000042", vdc_id: vdc, study_id: study, fieldwork_authorization_id: oldAuth, enumerator_user_id: enumeratorA.id, status: "active", assignment_start: date(-10), assignment_end: date(-5) },
  { id: "00000000-0000-4000-8000-000000000043", vdc_id: vdcB, study_id: studyB, fieldwork_authorization_id: otherVdcAuth, enumerator_user_id: otherVdcEnumerator.id, status: "active", assignment_start: date(-1), assignment_end: date(1) }
]);

await insert("research_participant_consents", [
  { id: consentOld, vdc_id: vdc, study_id: study, fieldwork_authorization_id: oldAuth,
    instrument_id: instrumentA, instrument_version: "v1", instrument_digest: digestA,
    participant_ref: "PSEUDO-LOCAL-OLD", consent_protocol_ref: "CONSENT-PROTOCOL-A",
    consent_version: "v1", consent_decision: "agreed", consent_method: "written",
    recorded_by: enumeratorA.id }
]);
await insert("research_participant_consent_events", [
  { vdc_id: vdc, consent_id: consentOld, actor_user_id: enumeratorA.id, event_type: "consent_agreed", event_data: {} }
]);

const capturedA = await captureConsent(tokenA, vdc, study, currentAuth, "CONSENT-PROTOCOL-A", "PSEUDO-LOCAL-A");
assert.ok(capturedA.response.ok, `Real Auth consent capture failed for enumerator A (${capturedA.response.status}): ${JSON.stringify(capturedA.data)}`);
const consentAId = capturedA.data;
const capturedB = await captureConsent(tokenA, vdc, study, currentAuth, "CONSENT-PROTOCOL-A", "PSEUDO-LOCAL-B");
assert.ok(capturedB.response.ok, `Second real Auth consent capture failed for enumerator A (${capturedB.response.status}): ${JSON.stringify(capturedB.data)}`);
const consentBId = capturedB.data;
const capturedOtherVdc = await captureConsent(otherVdcToken, vdcB, studyB, otherVdcAuth, "CONSENT-PROTOCOL-B", "PSEUDO-LOCAL-OTHER-VDC");
assert.ok(capturedOtherVdc.response.ok, `Other-VDC consent capture failed (${capturedOtherVdc.response.status}): ${JSON.stringify(capturedOtherVdc.data)}`);
const consentOtherVdcId = capturedOtherVdc.data;

const deniedExpiredCapture = await captureConsent(tokenA, vdc, study, oldAuth, "CONSENT-PROTOCOL-A", "PSEUDO-LOCAL-EXPIRED-AUTH");
assert.equal(deniedExpiredCapture.response.status, 403, "Expired/revoked fieldwork must deny consent capture through Auth.");
const expiredCaptureRows = await rows("research_participant_consents", serviceKey,
  "select=id&participant_ref=eq.PSEUDO-LOCAL-EXPIRED-AUTH", serviceKey);
assert.equal(expiredCaptureRows.length, 0, "Denied expired-fieldwork capture must not persist a consent record.");

const aRows = await rows("research_participant_consents", tokenA, `select=id,participant_ref&vdc_id=eq.${vdc}`);
assert.deepEqual(new Set(aRows.map(x => x.id)), new Set([consentAId, consentBId]), "Enumerator A must see only own records for current authorised fieldwork.");
const bRows = await rows("research_participant_consents", tokenB, `select=id&vdc_id=eq.${vdc}`);
assert.equal(bRows.length, 0, "Enumerator B must not see another enumerator's consent records.");
const oldAuthRows = await rows("research_fieldwork_authorizations", tokenA, `select=id&id=eq.${oldAuth}`);
assert.equal(oldAuthRows.length, 0, "Enumerator must not read revoked/expired authorization.");
const bEvents = await rows("research_participant_consent_events", tokenB, `select=id&vdc_id=eq.${vdc}`);
assert.equal(bEvents.length, 0, "Enumerator B must not see another enumerator's consent events.");
const otherVdcRows = await rows("research_participant_consents", otherVdcToken, `select=id&vdc_id=eq.${vdcB}`);
assert.equal(otherVdcRows.length, 1, "Other-VDC enumerator must see their own VDC consent record.");
assert.equal(otherVdcRows[0]?.id, consentOtherVdcId, "Other-VDC consent must be created through its own Auth JWT.");
const otherVdcCannotSeeA = await rows("research_participant_consents", otherVdcToken, `select=id&vdc_id=eq.${vdc}`);
assert.equal(otherVdcCannotSeeA.length, 0, "Other-VDC enumerator must not read Torro Bah consent records.");
const aCannotSeeOtherVdc = await rows("research_participant_consents", tokenA, `select=id&vdc_id=eq.${vdcB}`);
assert.equal(aCannotSeeOtherVdc.length, 0, "Torro Bah enumerator must not read another VDC's consent records.");

const deniedOtherEnumerator = await rpc(tokenB, {
  p_vdc_id: vdc, p_consent_id: consentAId,
  p_scope: "future_collection_only", p_channel: "participant"
});
assert.equal(deniedOtherEnumerator.response.status, 403, "Another assigned enumerator's withdrawal must be denied.");
const unchangedAfterDenied = await rows("research_participant_consents", serviceKey, `select=id,withdrawn_at&id=eq.${consentAId}`, serviceKey);
assert.equal(unchangedAfterDenied[0]?.withdrawn_at, null, "Denied withdrawal must not mutate consent history.");

const ownWithdrawal = await rpc(tokenA, {
  p_vdc_id: vdc, p_consent_id: consentAId,
  p_scope: "future_collection_only", p_channel: "participant"
});
assert.ok(ownWithdrawal.response.ok, `Enumerator must be able to withdraw their own current record: ${JSON.stringify(ownWithdrawal.data)}`);
const ownEvents = await rows("research_participant_consent_events", tokenA, `select=id&consent_id=eq.${consentAId}`);
assert.equal(ownEvents.length, 2, "Enumerator must see their own consent and withdrawal events.");

await patch("research_fieldwork_authorizations", `id=eq.${currentAuth}`, { status: "revoked" });
const hiddenAfterRevocation = await rows("research_participant_consents", tokenA, `select=id&vdc_id=eq.${vdc}`);
assert.equal(hiddenAfterRevocation.length, 0, "Enumerator must lose consent-register access when fieldwork is revoked.");
const hiddenAuthorization = await rows("research_fieldwork_authorizations", tokenA, `select=id&id=eq.${currentAuth}`);
assert.equal(hiddenAuthorization.length, 0, "Enumerator must lose authorization access after revocation.");

const deniedAfterRevocation = await rpc(tokenA, {
  p_vdc_id: vdc, p_consent_id: consentBId,
  p_scope: "future_collection_only", p_channel: "participant"
});
assert.equal(deniedAfterRevocation.response.status, 403, "Enumerator withdrawal must be denied after fieldwork revocation.");

const chairpersonRows = await rows("research_participant_consents", chairpersonToken, `select=id&vdc_id=eq.${vdc}`);
assert.equal(chairpersonRows.length, 0, "Chairperson fieldwork-authorization permission must not grant consent-register access.");
const chairpersonCannotWithdraw = await rpc(chairpersonToken, {
  p_vdc_id: vdc, p_consent_id: consentBId,
  p_scope: "future_collection_only", p_channel: "participant"
});
assert.equal(chairpersonCannotWithdraw.response.status, 403, "Chairperson fieldwork-authorization permission must not grant consent-withdrawal authority.");

const managerWithdrawal = await rpc(managerToken, {
  p_vdc_id: vdc, p_consent_id: consentBId,
  p_scope: "future_and_existing_data_review", p_channel: "participant"
});
assert.ok(managerWithdrawal.response.ok, `VDC manager must retain withdrawal capability after fieldwork closure: ${JSON.stringify(managerWithdrawal.data)}`);

const managerRows = await rows("research_participant_consents", managerToken, `select=id&vdc_id=eq.${vdc}`);
assert.equal(managerRows.length, 3, "VDC assignment manager must retain VDC-wide consent register access.");
const managerCannotSeeOtherVdc = await rows("research_participant_consents", managerToken, `select=id&vdc_id=eq.${vdcB}`);
assert.equal(managerCannotSeeOtherVdc.length, 0, "Manager permission must remain scoped to the manager's VDC.");
const auditRows = await rows("research_participant_consents", auditorToken, `select=id&vdc_id=eq.${vdc}`);
assert.equal(auditRows.length, 3, "Auditor must retain VDC-wide consent register visibility.");
const auditorCannotSeeOtherVdc = await rows("research_participant_consents", auditorToken, `select=id&vdc_id=eq.${vdcB}`);
assert.equal(auditorCannotSeeOtherVdc.length, 0, "Auditor permission must remain scoped to the auditor's VDC.");
const auditEvents = await rows("research_participant_consent_events", auditorToken, `select=id&vdc_id=eq.${vdc}`);
assert.equal(auditEvents.length, 5, "Auditor must retain full consent lifecycle audit visibility.");

console.log("PASS: real local Supabase Auth sign-in, JWT identity, PostgREST RLS, cross-enumerator privacy, live authorization, withdrawal RPC and manager/auditor access.");
