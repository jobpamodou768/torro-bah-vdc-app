import test from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";

const apiUrl = process.env.SUPABASE_URL;
const anonKey = process.env.SUPABASE_ANON_KEY;
const dbUrl = process.env.SUPABASE_DB_URL;

assert.ok(apiUrl && anonKey && dbUrl, "Local Supabase URL, anon key and DB URL are required");

const vdcA = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const vdcB = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";
const password = "LocalResearchTest!2026";
const stamp = Date.now();
const headers = (token = anonKey) => ({
  apikey: anonKey,
  Authorization: `Bearer ${token}`,
  "Content-Type": "application/json"
});

async function createUser(label) {
  const email = `research-${label}-${stamp}@example.test`;
  const response = await fetch(`${apiUrl}/auth/v1/signup`, {
    method: "POST",
    headers: headers(),
    body: JSON.stringify({ email, password, data: { test_fixture: true } })
  });
  const body = await response.json();
  assert.equal(response.ok, true, `Local Auth signup failed for ${label}: ${response.status}`);
  assert.ok(body.user?.id, "GoTrue must return a real local Auth user");
  assert.ok(body.access_token, "Local Auth must issue an access token");
  return { id: body.user.id, token: body.access_token };
}

async function rest(path, { token, method = "GET", body } = {}) {
  return fetch(`${apiUrl}/rest/v1/${path}`, {
    method,
    headers: {
      ...headers(token ?? anonKey),
      ...(body === undefined ? {} : { Prefer: "return=representation" })
    },
    ...(body === undefined ? {} : { body: JSON.stringify(body) })
  });
}

function seedFixture(userA, userB, userC, userD, userE, userF, userG, userH) {
  const sql = `
    insert into public.vdcs(id,name) values
      ('${vdcA}','Synthetic VDC A'), ('${vdcB}','Synthetic VDC B');

    insert into public.roles(id,role_code,role_name,is_active)
    values
      ('99999999-9999-4999-8999-999999999999','test_research_manager','Synthetic Research Manager',true),
      ('88888888-8888-4888-8888-888888888888','test_inactive_research_manager','Inactive Synthetic Research Manager',false);

    insert into public.members(id,full_name,status,user_id,vdc_id)
    values
      ('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee','Synthetic User A','approved','${userA.id}','${vdcA}'),
      ('ffffffff-ffff-4fff-8fff-ffffffffffff','Synthetic User B','approved','${userB.id}','${vdcB}'),
      ('11111111-1111-4111-8111-111111111111','Synthetic User C','approved','${userC.id}','${vdcA}'),
      ('22222222-2222-4222-8222-222222222222','Synthetic User D','approved','${userD.id}','${vdcA}'),
      ('33333333-3333-4333-8333-333333333333','Synthetic User E','approved','${userE.id}','${vdcA}'),
      ('44444444-4444-4444-8444-444444444444','Synthetic User F','pending','${userF.id}','${vdcA}'),
      ('55555555-5555-4555-8555-555555555555','Synthetic User G','approved','${userG.id}','${vdcA}'),
      ('66666666-6666-4666-8666-666666666666','Synthetic User H','approved','${userH.id}','${vdcA}');

    insert into public.user_accounts(id,member_id,account_status)
    values
      ('${userA.id}','eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee','active'),
      ('${userB.id}','ffffffff-ffff-4fff-8fff-ffffffffffff','active'),
      ('${userC.id}','11111111-1111-4111-8111-111111111111','active'),
      ('${userD.id}','22222222-2222-4222-8222-222222222222','active'),
      ('${userE.id}','33333333-3333-4333-8333-333333333333','active'),
      ('${userF.id}','44444444-4444-4444-8444-444444444444','active'),
      ('${userG.id}','55555555-5555-4555-8555-555555555555','pending'),
      ('${userH.id}','66666666-6666-4666-8666-666666666666','active');

    insert into public.role_permissions(role_id,permission_id)
    select role_id,id
    from public.permissions
    cross join (values
      ('99999999-9999-4999-8999-999999999999'::uuid),
      ('88888888-8888-4888-8888-888888888888'::uuid)
    ) roles(role_id)
    where permission_code='manage_research';

    insert into public.member_role_assignments(id,member_id,role_id,start_date,is_active,vdc_id)
    values
      ('12121212-1212-4121-8121-121212121212','eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee','99999999-9999-4999-8999-999999999999',current_date,true,'${vdcA}'),
      ('13131313-1313-4131-8131-131313131313','ffffffff-ffff-4fff-8fff-ffffffffffff','99999999-9999-4999-8999-999999999999',current_date,true,'${vdcB}'),
      ('14141414-1414-4141-8141-141414141414','22222222-2222-4222-8222-222222222222','99999999-9999-4999-8999-999999999999',current_date,false,'${vdcA}'),
      ('15151515-1515-4151-8151-151515151515','33333333-3333-4333-8333-333333333333','99999999-9999-4999-8999-999999999999',current_date,true,'${vdcA}'),
      ('16161616-1616-4161-8161-161616161616','44444444-4444-4444-8444-444444444444','99999999-9999-4999-8999-999999999999',current_date,true,'${vdcA}'),
      ('17171717-1717-4171-8171-171717171717','55555555-5555-4555-8555-555555555555','99999999-9999-4999-8999-999999999999',current_date,true,'${vdcA}'),
      ('18181818-1818-4181-8181-181818181818','66666666-6666-4666-8666-666666666666','88888888-8888-4888-8888-888888888888',current_date,true,'${vdcA}');

    update public.member_role_assignments
    set end_date = current_date - 1
    where id = '15151515-1515-4151-8151-151515151515';

    insert into public.research_studies(vdc_id,study_code,title,purpose,created_by)
    values
      ('${vdcA}','TEST-A','Synthetic Study A','RLS integration fixture','${userA.id}'),
      ('${vdcB}','TEST-B','Synthetic Study B','RLS integration fixture','${userB.id}');

    insert into public.research_questionnaires(id,vdc_id,questionnaire_code,title,category,created_by)
    values
      ('cccccccc-cccc-4ccc-8ccc-cccccccccccc','${vdcA}','FORM-A','Synthetic Form A','community','${userA.id}'),
      ('dddddddd-dddd-4ddd-8ddd-dddddddddddd','${vdcB}','FORM-B','Synthetic Form B','community','${userB.id}');
  `;
  execFileSync("psql", [dbUrl, "-X", "-v", "ON_ERROR_STOP=1", "-c", sql], {
    stdio: "pipe",
    env: { ...process.env, PGCONNECT_TIMEOUT: "10" }
  });
}


async function createStudyRpc(user, vdcId, studyCode) {
  return rest("rpc/research_create_study", {
    token: user.token,
    method: "POST",
    body: {
      p_vdc_id: vdcId,
      p_study_code: studyCode,
      p_title: "Synthetic denied study",
      p_purpose: "This synthetic request should be rejected by the permission engine",
      p_methodology: null,
      p_start_date: null,
      p_end_date: null
    }
  });
}
\nlet userA;
let userB;
let userC;\nlet userD;\nlet userE;\nlet userF;\nlet userG;\nlet userH;

test("local GoTrue issues real Auth users and JWTs", async () => {
  userA = await createUser("tenant-a");
  userB = await createUser("tenant-b");
  userC = await createUser("no-permission");
  userD = await createUser("inactive-assignment");
  userE = await createUser("expired-assignment");
  userF = await createUser("pending-member");
  userG = await createUser("pending-account");
  userH = await createUser("inactive-role");
  assert.notEqual(userA.id, userB.id);
  assert.notEqual(userB.id, userC.id);
  seedFixture(userA, userB, userC, userD, userE, userF, userG, userH);
});

test("PostgREST enforces VDC row isolation for authenticated users", async () => {
  const response = await rest("research_studies?select=study_code&order=study_code", { token: userA.token });
  assert.equal(response.status, 200);
  const rows = await response.json();
  assert.deepEqual(rows.map(row => row.study_code), ["TEST-A"]);
});

test("VDC B user sees only VDC B studies", async () => {
  const response = await rest("research_studies?select=study_code&order=study_code", { token: userB.token });
  assert.equal(response.status, 200);
  const rows = await response.json();
  assert.deepEqual(rows.map(row => row.study_code), ["TEST-B"]);
});

test("a user cannot insert a directly writable Research row into another VDC", async () => {
  const response = await rest("research_questionnaires", {
    token: userA.token,
    method: "POST",
    body: {
      vdc_id: vdcB,
      questionnaire_code: "CROSS-TENANT",
      title: "Must be rejected",
      category: "community",
      created_by: userA.id
    }
  });
  assert.ok(response.status === 401 || response.status === 403, `Expected RLS denial, got ${response.status}`);
});

test("a user cannot move an existing Research row into another VDC", async () => {
  const response = await rest("research_questionnaires?id=eq.cccccccc-cccc-4ccc-8ccc-cccccccccccc", {
    token: userA.token,
    method: "PATCH",
    body: { vdc_id: vdcB }
  });
  assert.ok(response.status === 401 || response.status === 403, `Expected RLS denial, got ${response.status}`);
});


test("authorised manager can create a study through the authenticated RPC and an audit event is recorded", async () => {
  const response = await rest("rpc/research_create_study", {
    token: userA.token,
    method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_study_code: "RPC-A",
      p_title: "RPC-created study",
      p_purpose: "A synthetic study created through the authenticated RPC",
      p_methodology: null,
      p_start_date: null,
      p_end_date: null
    }
  });
  assert.equal(response.status, 200);
  const studyId = await response.json();
  assert.ok(typeof studyId === "string" && studyId.length > 10);

  const events = await rest(`research_study_events?select=event_type&study_id=eq.${studyId}`, { token: userA.token });
  assert.equal(events.status, 200);
  const rows = await events.json();
  assert.ok(rows.some(row => row.event_type === "study_created"));
});

test("RPC rejects an authenticated user attempting to act in another VDC", async () => {
  const response = await rest("rpc/research_create_study", {
    token: userA.token,
    method: "POST",
    body: {
      p_vdc_id: vdcB,
      p_study_code: "RPC-CROSS",
      p_title: "Cross-tenant RPC",
      p_purpose: "This synthetic request must be rejected",
      p_methodology: null,
      p_start_date: null,
      p_end_date: null
    }
  });
  assert.ok(response.status === 401 || response.status === 403, `Expected permission denial, got ${response.status}`);
});

test("RPC rejects an authenticated user with no VDC permission", async () => {
  const response = await rest("rpc/research_create_study", {
    token: userC.token,
    method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_study_code: "RPC-NONE",
      p_title: "No permission",
      p_purpose: "This synthetic request must be rejected",
      p_methodology: null,
      p_start_date: null,
      p_end_date: null
    }
  });
  assert.ok(response.status === 401 || response.status === 403, `Expected permission denial, got ${response.status}`);
});


test("RPC rejects inactive role assignments", async () => {
  const response = await createStudyRpc(userD, vdcA, "RPC-INACTIVE");
  assert.ok(response.status === 401 || response.status === 403, `Expected inactive-assignment denial, got ${response.status}`);
});

test("RPC rejects expired role assignments", async () => {
  const response = await createStudyRpc(userE, vdcA, "RPC-EXPIRED");
  assert.ok(response.status === 401 || response.status === 403, `Expected expired-assignment denial, got ${response.status}`);
});

test("RPC rejects pending memberships", async () => {
  const response = await createStudyRpc(userF, vdcA, "RPC-PENDING-MEMBER");
  assert.ok(response.status === 401 || response.status === 403, `Expected pending-member denial, got ${response.status}`);
});

test("RPC rejects pending user accounts", async () => {
  const response = await createStudyRpc(userG, vdcA, "RPC-PENDING-ACCOUNT");
  assert.ok(response.status === 401 || response.status === 403, `Expected pending-account denial, got ${response.status}`);
});

test("RPC rejects inactive roles", async () => {
  const response = await createStudyRpc(userH, vdcA, "RPC-INACTIVE-ROLE");
  assert.ok(response.status === 401 || response.status === 403, `Expected inactive-role denial, got ${response.status}`);
});
\ntest("anonymous callers cannot execute a protected Research RPC", async () => {
  const response = await rest("rpc/research_create_study", {
    method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_study_code: "RPC-ANON",
      p_title: "Anonymous",
      p_purpose: "This synthetic request must be rejected",
      p_methodology: null,
      p_start_date: null,
      p_end_date: null
    }
  });
  assert.ok(response.status === 401 || response.status === 403, `Expected anonymous denial, got ${response.status}`);
});

test("anonymous callers cannot read Research tables", async () => {
  const response = await rest("research_studies?select=id");
  assert.ok(response.status === 401 || response.status === 403, `Expected denial, got ${response.status}`);
});

test("private respondent identity remains inaccessible through direct table API", async () => {
  const response = await rest("research_respondents_private?select=id", { token: userA.token });
  assert.ok(response.status === 401 || response.status === 403, `Expected denial, got ${response.status}`);
});

test("event ledger writes remain RPC-only for authenticated API callers", async () => {
  const response = await rest("research_study_events", {
    token: userA.token,
    method: "POST",
    body: {
      vdc_id: vdcA,
      study_id: "00000000-0000-4000-8000-000000000001",
      event_type: "created",
      actor_user_id: userA.id
    }
  });
  assert.ok(response.status === 401 || response.status === 403, `Expected denial, got ${response.status}`);
});
