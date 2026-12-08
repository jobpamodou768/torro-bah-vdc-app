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

function seedFixture(userA, userB, userC, userD, userE, userF, userG, userH, userI, userJ, userK, userL, userM) {
  const sql = `
    insert into public.vdcs(id,name) values
      ('${vdcA}','Synthetic VDC A'), ('${vdcB}','Synthetic VDC B');

    insert into public.roles(id,role_code,role_name,is_active)
    values
      ('99999999-9999-4999-8999-999999999999','test_research_manager','Synthetic Research Manager',true),
      ('88888888-8888-4888-8888-888888888888','test_inactive_research_manager','Inactive Synthetic Research Manager',false),
      ('77777777-7777-4777-8777-777777777777','test_reviewer_verifier','Synthetic Reviewer Verifier',true),
      ('66666666-6666-4666-8666-666666666666','test_verifier_approver','Synthetic Verifier Approver',true),
      ('55555555-5555-4555-8555-555555555555','test_approver','Synthetic Approver',true),
      ('44444444-4444-4444-8444-444444444444','test_disclosure_reviewer','Synthetic Disclosure Reviewer',true),
      ('33333333-3333-4333-8333-333333333333','test_publisher','Synthetic Publisher',true);

    insert into public.members(id,full_name,status,user_id,vdc_id)
    values
      ('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee','Synthetic User A','approved','${userA.id}','${vdcA}'),
      ('ffffffff-ffff-4fff-8fff-ffffffffffff','Synthetic User B','approved','${userB.id}','${vdcB}'),
      ('11111111-1111-4111-8111-111111111111','Synthetic User C','approved','${userC.id}','${vdcA}'),
      ('22222222-2222-4222-8222-222222222222','Synthetic User D','approved','${userD.id}','${vdcA}'),
      ('33333333-3333-4333-8333-333333333333','Synthetic User E','approved','${userE.id}','${vdcA}'),
      ('44444444-4444-4444-8444-444444444444','Synthetic User F','pending','${userF.id}','${vdcA}'),
      ('55555555-5555-4555-8555-555555555555','Synthetic User G','approved','${userG.id}','${vdcA}'),
      ('66666666-6666-4666-8666-666666666666','Synthetic User H','approved','${userH.id}','${vdcA}'),
      ('77777777-7777-4777-8777-777777777777','Synthetic User I','approved','${userI.id}','${vdcA}'),
      ('88888888-8888-4888-8888-888888888888','Synthetic User J','approved','${userJ.id}','${vdcA}'),
      ('99999999-9999-4999-8999-999999999998','Synthetic User K','approved','${userK.id}','${vdcA}'),
      ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaab','Synthetic User L','approved','${userL.id}','${vdcA}'),
      ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbc','Synthetic User M','approved','${userM.id}','${vdcA}');

    insert into public.user_accounts(id,member_id,account_status)
    values
      ('${userA.id}','eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee','active'),
      ('${userB.id}','ffffffff-ffff-4fff-8fff-ffffffffffff','active'),
      ('${userC.id}','11111111-1111-4111-8111-111111111111','active'),
      ('${userD.id}','22222222-2222-4222-8222-222222222222','active'),
      ('${userE.id}','33333333-3333-4333-8333-333333333333','active'),
      ('${userF.id}','44444444-4444-4444-8444-444444444444','active'),
      ('${userG.id}','55555555-5555-4555-8555-555555555555','pending'),
      ('${userH.id}','66666666-6666-4666-8666-666666666666','active'),
      ('${userI.id}','77777777-7777-4777-8777-777777777777','active'),
      ('${userJ.id}','88888888-8888-4888-8888-888888888888','active'),
      ('${userK.id}','99999999-9999-4999-8999-999999999998','active'),
      ('${userL.id}','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaab','active'),
      ('${userM.id}','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbc','active');

    -- Synthetic active devices are seeded only for tests that exercise device-bound protected-data RPCs.
    insert into public.research_device_registrations(
      id,vdc_id,user_id,device_label,platform,key_algorithm,public_key_jwk,public_key_fingerprint,
      proof_algorithm,proof_signing_public_key_jwk,proof_signing_fingerprint,assurance_level,
      status,proof_verified_at,approved_by,approved_at,approval_reason
    ) values
      ('19191919-1919-4191-8191-191919191911','${vdcA}','${userA.id}','Synthetic enumerator device','pwa','ECDH-P256',
       jsonb_build_object('kty','EC','crv','P-256','x',repeat('A',43),'y',repeat('B',43)),repeat('a',64),
       'ECDSA-P256-SHA256',jsonb_build_object('kty','EC','crv','P-256','x',repeat('C',43),'y',repeat('D',43)),repeat('b',64),
       'unverified','active',now(),'${userM.id}',now(),'Synthetic integration fixture'),
      ('19191919-1919-4191-8191-191919191913','${vdcA}','${userC.id}','Synthetic restricted viewer device','pwa','ECDH-P256',
       jsonb_build_object('kty','EC','crv','P-256','x',repeat('E',43),'y',repeat('F',43)),repeat('c',64),
       'ECDSA-P256-SHA256',jsonb_build_object('kty','EC','crv','P-256','x',repeat('G',43),'y',repeat('H',43)),repeat('d',64),
       'unverified','active',now(),'${userM.id}',now(),'Synthetic integration fixture'),
      ('19191919-1919-4191-8191-191919191912','${vdcB}','${userB.id}','Synthetic VDC B device','pwa','ECDH-P256',
       jsonb_build_object('kty','EC','crv','P-256','x',repeat('I',43),'y',repeat('J',43)),repeat('e',64),
       'ECDSA-P256-SHA256',jsonb_build_object('kty','EC','crv','P-256','x',repeat('K',43),'y',repeat('L',43)),repeat('f',64),
       'unverified','active',now(),'${userM.id}',now(),'Synthetic integration fixture');

    insert into public.role_permissions(role_id,permission_id)
    select rp.role_id,p.id
    from (values
      ('99999999-9999-4999-8999-999999999999'::uuid,'manage_research'),
      ('99999999-9999-4999-8999-999999999999'::uuid,'collect_research'),
      ('99999999-9999-4999-8999-999999999999'::uuid,'manage_external_statistics'),
      ('99999999-9999-4999-8999-999999999999'::uuid,'view_external_statistics'),
      ('99999999-9999-4999-8999-999999999999'::uuid,'review_external_statistics'),
      ('77777777-7777-4777-8777-777777777777'::uuid,'review_external_statistics'),
      ('55555555-5555-4555-8555-555555555555'::uuid,'approve_external_statistics'),
      ('88888888-8888-4888-8888-888888888888'::uuid,'manage_research'),
      ('77777777-7777-4777-8777-777777777777'::uuid,'review_research'),
      ('77777777-7777-4777-8777-777777777777'::uuid,'verify_research'),
      ('66666666-6666-4666-8666-666666666666'::uuid,'verify_research'),
      ('66666666-6666-4666-8666-666666666666'::uuid,'approve_research_findings'),
      ('55555555-5555-4555-8555-555555555555'::uuid,'approve_research_findings'),
      ('44444444-4444-4444-8444-444444444444'::uuid,'verify_research'),
      ('33333333-3333-4333-8333-333333333333'::uuid,'publish_research_statistics')
    ) rp(role_id,permission_code)
    join public.permissions p on p.permission_code=rp.permission_code;

    insert into public.member_role_assignments(id,member_id,role_id,start_date,is_active,vdc_id)
    values
      ('12121212-1212-4121-8121-121212121212','eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee','99999999-9999-4999-8999-999999999999',current_date,true,'${vdcA}'),
      ('13131313-1313-4131-8131-131313131313','ffffffff-ffff-4fff-8fff-ffffffffffff','99999999-9999-4999-8999-999999999999',current_date,true,'${vdcB}'),
      ('14141414-1414-4141-8141-141414141414','22222222-2222-4222-8222-222222222222','99999999-9999-4999-8999-999999999999',current_date,false,'${vdcA}'),
      ('15151515-1515-4151-8151-151515151515','33333333-3333-4333-8333-333333333333','99999999-9999-4999-8999-999999999999',current_date,true,'${vdcA}'),
      ('16161616-1616-4161-8161-161616161616','44444444-4444-4444-8444-444444444444','99999999-9999-4999-8999-999999999999',current_date,true,'${vdcA}'),
      ('17171717-1717-4171-8171-171717171717','55555555-5555-4555-8555-555555555555','99999999-9999-4999-8999-999999999999',current_date,true,'${vdcA}'),
      ('18181818-1818-4181-8181-181818181818','66666666-6666-4666-8666-666666666666','88888888-8888-4888-8888-888888888888',current_date,true,'${vdcA}'),
      ('19191919-1919-4191-8191-191919191919','77777777-7777-4777-8777-777777777777','77777777-7777-4777-8777-777777777777',current_date,true,'${vdcA}'),
      ('20202020-2020-4020-8020-202020202020','88888888-8888-4888-8888-888888888888','66666666-6666-4666-8666-666666666666',current_date,true,'${vdcA}'),
      ('21212121-2121-4121-8121-212121212121','99999999-9999-4999-8999-999999999998','55555555-5555-4555-8555-555555555555',current_date,true,'${vdcA}'),
      ('22222223-2222-4222-8222-222222222222','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaab','44444444-4444-4444-8444-444444444444',current_date,true,'${vdcA}'),
      ('23232323-2323-4323-8323-232323232323','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbc','33333333-3333-4333-8333-333333333333',current_date,true,'${vdcA}');

    update public.member_role_assignments
    set end_date = current_date - 1
    where id = '15151515-1515-4151-8151-151515151515';

    insert into public.research_studies(id,vdc_id,study_code,title,purpose,created_by)
    values
      ('a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1','${vdcA}','TEST-A','Synthetic Study A','RLS integration fixture','${userA.id}'),
      ('b2b2b2b2-b2b2-42b2-82b2-b2b2b2b2b2b2','${vdcB}','TEST-B','Synthetic Study B','RLS integration fixture','${userB.id}');

    insert into public.research_findings(id,vdc_id,study_id,title,finding_summary,status,prepared_by)
    values ('c3c3c3c3-c3c3-43c3-83c3-c3c3c3c3c3c3','${vdcA}',
      'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1','Synthetic finding',
      'A synthetic finding used to test independent review and approval transitions',
      'submitted','${userA.id}');

    insert into public.research_finding_events(vdc_id,finding_id,event_type,actor_user_id)
    values ('${vdcA}','c3c3c3c3-c3c3-43c3-83c3-c3c3c3c3c3c3','submitted','${userA.id}');

    insert into public.research_findings(id,vdc_id,study_id,title,finding_summary,status,prepared_by)
    values ('c4c4c4c4-c4c4-44c4-84c4-c4c4c4c4c4c4','${vdcB}',
      'b2b2b2b2-b2b2-42b2-82b2-b2b2b2b2b2b2','Synthetic finding B',
      'A synthetic VDC B finding used to test foreign target denial',
      'submitted','${userB.id}');

    insert into public.research_finding_events(vdc_id,finding_id,event_type,actor_user_id)
    values ('${vdcB}','c4c4c4c4-c4c4-44c4-84c4-c4c4c4c4c4c4','submitted','${userB.id}');

    insert into public.research_questionnaires(id,vdc_id,questionnaire_code,title,category,created_by)
    values
      ('cccccccc-cccc-4ccc-8ccc-cccccccccccc','${vdcA}','FORM-A','Synthetic Form A','community','${userA.id}'),
      ('dddddddd-dddd-4ddd-8ddd-dddddddddddd','${vdcB}','FORM-B','Synthetic Form B','community','${userB.id}');

    update public.research_studies
    set status='active'
    where id='a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';

    insert into public.research_questionnaire_versions(
      id,vdc_id,questionnaire_id,version_number,status,consent_text,created_by
    ) values (
      'd1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1','${vdcA}',
      'cccccccc-cccc-4ccc-8ccc-cccccccccccc',1,'draft',
      'I consent to participate in this synthetic study.','${userA.id}'
    );

    insert into public.research_questions(
      id,vdc_id,questionnaire_version_id,question_code,question_text,
      response_type,is_required,is_sensitive,sensitivity_reason,display_order
    ) values
      ('d2d2d2d2-d2d2-42d2-82d2-d2d2d2d2d2d2','${vdcA}',
       'd1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1','HAS_COWS',
       'Does this synthetic household own cattle?','boolean',true,false,null,1),
      ('d3d3d3d3-d3d3-43d3-83d3-d3d3d3d3d3d3','${vdcA}',
       'd1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1','COW_COUNT',
       'How many cattle does this synthetic household own?','integer',false,false,null,2),
      ('d4d4d4d4-d4d4-44d4-84d4-d4d4d4d4d4d4','${vdcA}',
       'd1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1','SENSITIVE_NOTE',
       'Synthetic sensitive note excluded from statistics','short_text',false,true,'Synthetic privacy exclusion test',3),
      ('d5d5d5d5-d5d5-45d5-85d5-d5d5d5d5d5d5','${vdcA}',
       'd1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1','FOLLOW_UP',
       'Synthetic follow-up question','short_text',false,false,null,4),
      ('d6d6d6d6-d6d6-46d6-86d6-d6d6d6d6d6d6','${vdcA}',
       'd1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1','HIDE_RULE',
       'Synthetic hide-rule question','short_text',false,false,null,5),
      ('d7d7d7d7-d7d7-47d7-87d7-d7d7d7d7d7d7','${vdcA}',
       'd1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1','SKIP_TARGET',
       'Synthetic skip destination question','short_text',false,false,null,6);
 
    -- The closed boolean answer is the only plaintext aggregate-safe fixture.
    update public.research_questions
    set storage_classification='aggregate_safe'
    where id='d2d2d2d2-d2d2-42d2-82d2-d2d2d2d2d2d2';

    insert into public.research_question_rules(
      vdc_id,questionnaire_version_id,source_question_id,target_question_id,
      rule_type,operator,comparison_value
    ) values
      ('${vdcA}','d1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1',
       'd2d2d2d2-d2d2-42d2-82d2-d2d2d2d2d2d2','d3d3d3d3-d3d3-43d3-83d3-d3d3d3d3d3d3',
       'show','equals','true'::jsonb),
      ('${vdcA}','d1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1',
       'd2d2d2d2-d2d2-42d2-82d2-d2d2d2d2d2d2','d5d5d5d5-d5d5-45d5-85d5-d5d5d5d5d5d5',
       'follow_up','equals','true'::jsonb),
      ('${vdcA}','d1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1',
       'd2d2d2d2-d2d2-42d2-82d2-d2d2d2d2d2d2','d6d6d6d6-d6d6-46d6-86d6-d6d6d6d6d6d6',
       'hide','equals','false'::jsonb),
      ('${vdcA}','d1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1',
       'd2d2d2d2-d2d2-42d2-82d2-d2d2d2d2d2d2','d7d7d7d7-d7d7-47d7-87d7-d7d7d7d7d7d7',
       'skip_to','equals','true'::jsonb);

    insert into public.research_study_instruments(
      vdc_id,study_id,questionnaire_id,questionnaire_version_id,is_required
    ) values (
      '${vdcA}','a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1',
      'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
      'd1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1',true
    );

    insert into public.research_assignments(
      id,vdc_id,study_id,assigned_to,assigned_by,status
    ) values (
      'e1e1e1e1-e1e1-41e1-81e1-e1e1e1e1e1e1','${vdcA}',
      'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1','${userA.id}','${userA.id}','active'
    );

    insert into public.research_interviews(
      id,vdc_id,study_id,questionnaire_version_id,assignment_id,
      respondent_type,consent_given,consent_at,consent_method,
      consent_text_snapshot,status,enumerator_user_id,client_submission_id,revision_number
    ) values
      ('f1f1f1f1-f1f1-41f1-81f1-f1f1f1f1f1f1','${vdcA}',
       'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1',
       'd1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1',
       'e1e1e1e1-e1e1-41e1-81e1-e1e1e1e1e1e1',
       'household',true,now(),'verbal',
       'I consent to participate in this synthetic study.','draft','${userA.id}',
       'f1f1f1f1-f1f1-41f1-81f1-f1f1f1f1f101',1),
      ('f2f2f2f2-f2f2-42f2-82f2-f2f2f2f2f2f2','${vdcA}',
       'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1',
       'd1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1',
       'e1e1e1e1-e1e1-41e1-81e1-e1e1e1e1e1e1',
       'household',true,now(),'verbal',
       'I consent to participate in this synthetic study.','draft','${userA.id}',
       'f2f2f2f2-f2f2-42f2-82f2-f2f2f2f2f202',1),
      ('f3f3f3f3-f3f3-43f3-83f3-f3f3f3f3f3f3','${vdcA}',
       'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1',
       'd1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1',
       'e1e1e1e1-e1e1-41e1-81e1-e1e1e1e1e1e1',
       'household',true,now(),'verbal',
       'I consent to participate in this synthetic study.','draft','${userA.id}',
       'f3f3f3f3-f3f3-43f3-83f3-f3f3f3f3f303',1);

    insert into public.research_responses(
      vdc_id,interview_id,questionnaire_version_id,question_id,
      answer_value,answer_status,answered_by
    ) values
      ('${vdcA}','f1f1f1f1-f1f1-41f1-81f1-f1f1f1f1f1f1',
       'd1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1',
       'd2d2d2d2-d2d2-42d2-82d2-d2d2d2d2d2d2','false'::jsonb,'answered','${userA.id}'),
      ('${vdcA}','f2f2f2f2-f2f2-42f2-82f2-f2f2f2f2f2f2',
       'd1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1',
       'd2d2d2d2-d2d2-42d2-82d2-d2d2d2d2d2d2','true'::jsonb,'answered','${userA.id}'),
      ('${vdcA}','f3f3f3f3-f3f3-43f3-83f3-f3f3f3f3f3f3',
       'd1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1',
       'd2d2d2d2-d2d2-42d2-82d2-d2d2d2d2d2d2','true'::jsonb,'answered','${userA.id}');

    insert into public.research_external_sources(
      id,vdc_id,source_code,publisher,title,source_type,access_classification,source_url,created_by
    ) values
      ('9a9a9a9a-9a9a-49a9-89a9-9a9a9a9a9a9a','${vdcA}','EXT-A',
       'Synthetic publisher A','Synthetic publication A','official_statistical_agency',
       'public_report_table','https://example.test/a','${userA.id}'),
      ('9b9b9b9b-9b9b-49b9-89b9-9b9b9b9b9b9b','${vdcB}','EXT-B',
       'Synthetic publisher B','Synthetic publication B','official_statistical_agency',
       'public_report_table','https://example.test/b','${userB.id}');

    insert into public.research_external_observations(
      id,vdc_id,source_id,indicator_code,indicator_name,indicator_definition,
      original_value,numeric_value,unit,geography_level,source_geography_label,
      normalized_geography_name,reference_period_start,reference_period_end,
      reference_period_label,evidence_type,created_by
    ) values
      ('8a8a8a8a-8a8a-48a8-88a8-8a8a8a8a8a8a','${vdcA}',
       '9a9a9a9a-9a9a-49a9-89a9-9a9a9a9a9a9a','EXT-TEST-A','Synthetic indicator A',
       'Synthetic definition A','42',42,'persons','district','Synthetic District A',
       'Synthetic District A',date '2025-01-01',date '2025-12-31','2025',
       'official_census','${userA.id}'),
      ('8b8b8b8b-8b8b-48b8-88b8-8b8b8b8b8b8b','${vdcB}',
       '9b9b9b9b-9b9b-49b9-89b9-9b9b9b9b9b9b','EXT-TEST-B','Synthetic indicator B',
       'Synthetic definition B','24',24,'persons','district','Synthetic District B',
       'Synthetic District B',date '2025-01-01',date '2025-12-31','2025',
       'official_census','${userB.id}');

    insert into public.research_external_statistics_events(
      vdc_id,observation_id,event_type,actor_user_id
    ) values
      ('${vdcA}','8a8a8a8a-8a8a-48a8-88a8-8a8a8a8a8a8a','created','${userA.id}'),
      ('${vdcB}','8b8b8b8b-8b8b-48b8-88b8-8b8b8b8b8b8b','created','${userB.id}');

    create or replace function public.test_fail_research_exposure_capture()
    returns trigger language plpgsql
    as $test$
    begin
      if new.interview_id='f3f3f3f3-f3f3-43f3-83f3-f3f3f3f3f3f3'::uuid then
        raise exception 'TEST_ELIGIBILITY_CAPTURE_FAILURE';
      end if;
      return new;
    end;
    $test$;

    create trigger test_fail_research_exposure_capture
    before insert on public.research_question_exposures
    for each row execute function public.test_fail_research_exposure_capture();
  `;
  execFileSync("psql", [dbUrl, "-X", "-v", "ON_ERROR_STOP=1", "-c", sql], {
    stdio: "pipe",
    env: { ...process.env, PGCONNECT_TIMEOUT: "10" }
  });
}



function querySql(sql) {
  return execFileSync("psql", [dbUrl, "-X", "-A", "-t", "-v", "ON_ERROR_STOP=1", "-c", sql], {
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
    env: { ...process.env, PGCONNECT_TIMEOUT: "10" }
  }).trim();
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

let userA;
let userB;
let userC;
let userD;
let userE;
let userF;
let userG;
let userH;
let userI;
let userJ;
let userK;
let userL;
let userM;

test("local GoTrue issues real Auth users and JWTs", async () => {
  userA = await createUser("tenant-a");
  userB = await createUser("tenant-b");
  userC = await createUser("no-permission");
  userD = await createUser("inactive-assignment");
  userE = await createUser("expired-assignment");
  userF = await createUser("pending-member");
  userG = await createUser("pending-account");
  userH = await createUser("inactive-role");
  userI = await createUser("reviewer");
  userJ = await createUser("verifier-approver");
  userK = await createUser("independent-approver");
  userL = await createUser("disclosure-reviewer");
  userM = await createUser("publisher");
  assert.notEqual(userA.id, userB.id);
  assert.notEqual(userB.id, userC.id);
  seedFixture(userA, userB, userC, userD, userE, userF, userG, userH, userI, userJ, userK, userL, userM);
});


test("study key envelopes are staged, activated and retrieved only by the approved assigned device owner", async () => {
  const studyId = "a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1";
  const deviceA = "19191919-1919-4191-8191-191919191911";
  const deviceB = "19191919-1919-4191-8191-191919191912";
  const ephemeral = { kty: "EC", crv: "P-256", x: "A".repeat(43), y: "B".repeat(43) };
  const version = await rest("rpc/research_create_study_key_version", {
    token: userA.token, method: "POST",
    body: { p_vdc_id: vdcA, p_study_id: studyId, p_key_version: 1, p_reason: "Synthetic local key test" }
  });
  const versionId = await version.json();
  assert.equal(version.status, 200);

  const envelopePayload = {
    p_vdc_id: vdcA,
    p_study_id: studyId,
    p_key_version: 1,
    p_device_registration_id: deviceA,
    p_recipient_key_fingerprint: "a".repeat(64),
    p_ephemeral_public_key_jwk: ephemeral,
    p_hkdf_salt: "A".repeat(43),
    p_wrapped_study_key: "B".repeat(54)
  };
  const stored = await rest("rpc/research_store_study_key_envelope", {
    token: userA.token, method: "POST", body: envelopePayload
  });
  const storedId = await stored.json();
  assert.equal(stored.status, 200);
  const retry = await rest("rpc/research_store_study_key_envelope", {
    token: userA.token, method: "POST", body: envelopePayload
  });
  assert.equal(retry.status, 200);
  assert.equal(await retry.json(), storedId);

  const viewerEnvelope = await rest("rpc/research_store_study_key_envelope", {
    token: userA.token, method: "POST",
    body: {
      ...envelopePayload,
      p_device_registration_id: "19191919-1919-4191-8191-191919191913",
      p_recipient_key_fingerprint: "c".repeat(64),
      p_hkdf_salt: "C".repeat(43),
      p_wrapped_study_key: "D".repeat(54)
    }
  });
  assert.equal(viewerEnvelope.status, 200);

  const activated = await rest("rpc/research_activate_study_key_version", {
    token: userA.token, method: "POST",
    body: { p_vdc_id: vdcA, p_study_id: studyId, p_key_version: 1, p_reason: "Synthetic activation test" }
  });
  assert.equal(activated.status, 204);

  const retrieved = await rest("rpc/research_get_study_key_envelope", {
    token: userA.token, method: "POST",
    body: { p_vdc_id: vdcA, p_study_id: studyId, p_key_version: 1, p_device_registration_id: deviceA }
  });
  const rows = await retrieved.json();
  assert.equal(retrieved.status, 200);
  assert.equal(rows.length, 1);
  assert.equal(rows[0].algorithm, "ECDH-P256-HKDF-SHA256-AES-KW-256");
  assert.equal(rows[0].key_algorithm, "AES-GCM-256");
  assert.equal(rows[0].recipient_device_registration_id, deviceA);
  assert.equal(rows[0].wrapped_study_key, "B".repeat(54));

  const noPermission = await rest("rpc/research_get_study_key_envelope", {
    token: userC.token, method: "POST",
    body: { p_vdc_id: vdcA, p_study_id: studyId, p_key_version: 1, p_device_registration_id: "19191919-1919-4191-8191-191919191913" }
  });
  assert.equal(noPermission.ok, false, "A device owner without study-key permission must be denied");

  const foreignDevice = await rest("rpc/research_get_study_key_envelope", {
    token: userB.token, method: "POST",
    body: { p_vdc_id: vdcA, p_study_id: studyId, p_key_version: 1, p_device_registration_id: deviceB }
  });
  assert.equal(foreignDevice.ok, false, "A VDC B device must not retrieve a VDC A envelope");

  const directTable = await rest("research_study_key_envelopes?select=id", { token: userA.token });
  assert.ok(directTable.status === 401 || directTable.status === 403);
  assert.ok(versionId);
});


test("research assignment RPC requires an active study, published instrument and registered device", async () => {
  const studyResponse = await rest("rpc/research_create_study", {
    token: userA.token, method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_study_code: "ASSIGNMENT-TEST",
      p_title: "Synthetic Assignment Test",
      p_purpose: "Verify device-ready enumerator assignment workflow",
      p_methodology: "Synthetic integration test",
      p_start_date: null,
      p_end_date: null
    }
  });
  assert.equal(studyResponse.status, 200);
  const studyId = await studyResponse.json();

  const questionnaireResponse = await rest("rpc/research_create_questionnaire", {
    token: userA.token, method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_questionnaire_code: "ASSIGNMENT-TEST-Q",
      p_title: "Synthetic Assignment Questionnaire",
      p_category: "population",
      p_description: "A synthetic questionnaire for assignment integration tests",
      p_consent_text: "I understand this is a synthetic test and consent to participate.",
      p_instrument_notes: "No real community information is used."
    }
  });
  assert.equal(questionnaireResponse.status, 200);
  const [questionnaire] = await questionnaireResponse.json();
  assert.ok(questionnaire?.version_id);

  querySql(`
    insert into public.research_questions(
      vdc_id,questionnaire_version_id,question_code,question_text,
      response_type,is_required,storage_classification
    ) values (
      '${vdcA}','${questionnaire.version_id}','ASSIGNMENT_TEST_Q1',
      'Synthetic assignment test question','boolean',false,'aggregate_safe'
    )
  `);

  const published = await rest("rpc/research_publish_questionnaire_version", {
    token: userA.token, method: "POST",
    body: { p_version_id: questionnaire.version_id }
  });
  assert.equal(published.status, 200);

  const attached = await rest("rpc/research_attach_study_instrument", {
    token: userA.token, method: "POST",
    body: { p_vdc_id: vdcA, p_study_id: studyId, p_questionnaire_version_id: questionnaire.version_id, p_is_required: true }
  });
  assert.equal(attached.status, 200);

  const activatedStudy = await rest("rpc/research_transition_study", {
    token: userA.token, method: "POST",
    body: { p_vdc_id: vdcA, p_study_id: studyId, p_new_status: "active", p_reason: "Synthetic assignment test" }
  });
  assert.equal(activatedStudy.status, 204);

  const startsAt = new Date(Date.now() - 60_000).toISOString();
  const endsAt = new Date(Date.now() + 3_600_000).toISOString();
  const assignmentResponse = await rest("rpc/research_assign_enumerator", {
    token: userA.token, method: "POST",
    body: {
      p_vdc_id: vdcA, p_study_id: studyId, p_assigned_to: userC.id,
      p_starts_at: startsAt, p_ends_at: endsAt, p_assignment_scope: { area: "synthetic-test" }
    }
  });
  assert.equal(assignmentResponse.status, 200);
  const assignmentId = await assignmentResponse.json();
  assert.ok(assignmentId);

  const duplicate = await rest("rpc/research_assign_enumerator", {
    token: userA.token, method: "POST",
    body: {
      p_vdc_id: vdcA, p_study_id: studyId, p_assigned_to: userC.id,
      p_starts_at: startsAt, p_ends_at: endsAt, p_assignment_scope: { area: "duplicate" }
    }
  });
  assert.equal(duplicate.ok, false, "Overlapping active assignments must be rejected");

  const noDevice = await rest("rpc/research_assign_enumerator", {
    token: userA.token, method: "POST",
    body: {
      p_vdc_id: vdcA, p_study_id: studyId, p_assigned_to: userD.id,
      p_starts_at: startsAt, p_ends_at: endsAt, p_assignment_scope: {}
    }
  });
  assert.equal(noDevice.ok, false, "A member without an active registered device cannot be assigned");

  const version = await rest("rpc/research_create_study_key_version", {
    token: userA.token, method: "POST",
    body: { p_vdc_id: vdcA, p_study_id: studyId, p_key_version: 1, p_reason: "Synthetic assignment key" }
  });
  assert.equal(version.status, 200);
  const storedEnvelope = await rest("rpc/research_store_study_key_envelope", {
    token: userA.token, method: "POST",
    body: {
      p_vdc_id: vdcA, p_study_id: studyId, p_key_version: 1,
      p_device_registration_id: "19191919-1919-4191-8191-191919191913",
      p_recipient_key_fingerprint: "c".repeat(64),
      p_ephemeral_public_key_jwk: { kty: "EC", crv: "P-256", x: "A".repeat(43), y: "B".repeat(43) },
      p_hkdf_salt: "C".repeat(43), p_wrapped_study_key: "D".repeat(54)
    }
  });
  assert.equal(storedEnvelope.status, 200);
  const activatedKey = await rest("rpc/research_activate_study_key_version", {
    token: userA.token, method: "POST",
    body: { p_vdc_id: vdcA, p_study_id: studyId, p_key_version: 1, p_reason: "Synthetic assignment key activation" }
  });
  assert.equal(activatedKey.status, 204);

  const assignedUserWithoutCollectionPermission = await rest("rpc/research_get_study_key_envelope", {
    token: userC.token, method: "POST",
    body: {
      p_vdc_id: vdcA, p_study_id: studyId, p_key_version: 1,
      p_device_registration_id: "19191919-1919-4191-8191-191919191913"
    }
  });
  assert.equal(assignedUserWithoutCollectionPermission.ok, false,
    "Assignment alone must not grant the separate collect_research permission");

  const directWrite = await rest("research_assignments", {
    token: userA.token, method: "POST",
    body: {
      vdc_id: vdcA, study_id: studyId, assigned_to: userC.id,
      assigned_by: userA.id, status: "active"
    }
  });
  assert.equal(directWrite.ok, false, "Assignment writes must use the audited RPC");
  assert.ok(assignmentId);
});


test("external statistics RLS isolates source, observation and event rows between VDCs", async () => {
  const aSource = await rest("research_external_sources?select=id&vdc_id=eq." + vdcA, { token: userA.token });
  const bSource = await rest("research_external_sources?select=id&vdc_id=eq." + vdcB, { token: userA.token });
  assert.equal(aSource.status, 200);
  assert.equal(bSource.status, 200);
  assert.deepEqual((await aSource.json()).map(row => row.id), ["9a9a9a9a-9a9a-49a9-89a9-9a9a9a9a9a9a"]);
  assert.deepEqual(await bSource.json(), []);

  const bOwnSource = await rest("research_external_sources?select=id&vdc_id=eq." + vdcB, { token: userB.token });
  assert.equal(bOwnSource.status, 200);
  assert.deepEqual((await bOwnSource.json()).map(row => row.id), ["9b9b9b9b-9b9b-49b9-89b9-9b9b9b9b9b9b"]);
  const aSourceAsB = await rest("research_external_sources?select=id&vdc_id=eq." + vdcA, { token: userB.token });
  assert.equal(aSourceAsB.status, 200);
  assert.deepEqual(await aSourceAsB.json(), [], "VDC B manager must not read VDC A sources");
  const allSourcesAsB = await rest("research_external_sources?select=id", { token: userB.token });
  assert.equal(allSourcesAsB.status, 200);
  assert.deepEqual((await allSourcesAsB.json()).map(row => row.id), ["9b9b9b9b-9b9b-49b9-89b9-9b9b9b9b9b9b"],
    "Unfiltered source reads must still be restricted to the caller's VDC");

  const aObservation = await rest("research_external_observations?select=id&vdc_id=eq." + vdcA, { token: userA.token });
  const bObservation = await rest("research_external_observations?select=id&vdc_id=eq." + vdcB, { token: userA.token });
  assert.equal(aObservation.status, 200);
  assert.equal(bObservation.status, 200);
  assert.deepEqual((await aObservation.json()).map(row => row.id), ["8a8a8a8a-8a8a-48a8-88a8-8a8a8a8a8a8a"]);
  assert.deepEqual(await bObservation.json(), []);

  const bOwnObservation = await rest("research_external_observations?select=id&vdc_id=eq." + vdcB, { token: userB.token });
  assert.equal(bOwnObservation.status, 200);
  assert.deepEqual((await bOwnObservation.json()).map(row => row.id), ["8b8b8b8b-8b8b-48b8-88b8-8b8b8b8b8b8b"]);
  const aObservationAsB = await rest("research_external_observations?select=id&vdc_id=eq." + vdcA, { token: userB.token });
  assert.equal(aObservationAsB.status, 200);
  assert.deepEqual(await aObservationAsB.json(), [], "VDC B manager must not read VDC A observations");
  const allObservationsAsB = await rest("research_external_observations?select=id", { token: userB.token });
  assert.equal(allObservationsAsB.status, 200);
  assert.deepEqual((await allObservationsAsB.json()).map(row => row.id), ["8b8b8b8b-8b8b-48b8-88b8-8b8b8b8b8b8b"],
    "Unfiltered observation reads must still be restricted to the caller's VDC");

  const aEvents = await rest("research_external_statistics_events?select=id&vdc_id=eq." + vdcA, { token: userA.token });
  const bEvents = await rest("research_external_statistics_events?select=id&vdc_id=eq." + vdcB, { token: userA.token });
  assert.equal(aEvents.status, 200);
  assert.equal(bEvents.status, 200);
  assert.equal((await aEvents.json()).length, 1);
  assert.deepEqual(await bEvents.json(), []);
  const aEventsAsB = await rest("research_external_statistics_events?select=id&vdc_id=eq." + vdcA, { token: userB.token });
  assert.equal(aEventsAsB.status, 200);
  assert.deepEqual(await aEventsAsB.json(), [], "VDC B manager must not read VDC A audit events");
  const allEventsAsB = await rest("research_external_statistics_events?select=id", { token: userB.token });
  assert.equal(allEventsAsB.status, 200);
  assert.equal((await allEventsAsB.json()).length, 1,
    "Unfiltered event reads must expose only the caller's VDC audit events");
});

test("external statistics tables reject direct authenticated writes", async () => {
  const sourceInsert = await rest("research_external_sources", {
    token: userA.token, method: "POST",
    body: {
      vdc_id: vdcA, source_code: "DIRECT-WRITE",
      publisher: "Synthetic publisher", title: "Synthetic publication",
      source_type: "official_statistical_agency", access_classification: "public_report_table",
      source_url: "https://example.test/direct", created_by: userA.id
    }
  });
  assert.ok(sourceInsert.status === 401 || sourceInsert.status === 403, "Expected source insert denial, got " + sourceInsert.status);

  const observationUpdate = await rest("research_external_observations?id=eq.8a8a8a8a-8a8a-48a8-88a8-8a8a8a8a8a8a", {
    token: userA.token, method: "PATCH",
    body: { quality_notes: "forged direct update" }
  });
  assert.ok(observationUpdate.status === 401 || observationUpdate.status === 403, "Expected observation update denial, got " + observationUpdate.status);

  const eventInsert = await rest("research_external_statistics_events", {
    token: userA.token, method: "POST",
    body: {
      vdc_id: vdcA, observation_id: "8a8a8a8a-8a8a-48a8-88a8-8a8a8a8a8a8a",
      event_type: "created", actor_user_id: userA.id
    }
  });
  assert.ok(eventInsert.status === 401 || eventInsert.status === 403, "Expected event insert denial, got " + eventInsert.status);
});

test("external statistics RPCs reject cross-VDC targets through real Auth JWTs", async () => {
  const response = await rest("rpc/research_external_check_pairwise_comparability", {
    token: userA.token, method: "POST",
    body: {
      p_vdc_id: vdcB,
      p_left_observation_id: "8a8a8a8a-8a8a-48a8-88a8-8a8a8a8a8a8a",
      p_right_observation_id: "8b8b8b8b-8b8b-48b8-88b8-8b8b8b8b8b8b"
    }
  });
  assert.equal(response.ok, false, "VDC A manager must not compare VDC B observations");
});

test("external statistics lifecycle RPCs fail closed for unprivileged, inactive and self-review actors", async () => {
  const sourceId = "9a9a9a9a-9a9a-49a9-89a9-9a9a9a9a9a9a";
  for (const [label, actor] of [
    ["member without permission", userC],
    ["inactive assignment", userD],
    ["expired assignment", userE],
    ["pending membership", userF],
    ["pending account", userG],
    ["inactive role", userH]
  ]) {
    const denied = await rest("rpc/research_external_transition_source", {
      token: actor.token,
      method: "POST",
      body: {
        p_vdc_id: vdcA,
        p_source_id: sourceId,
        p_new_status: "archived",
        p_reason: "Synthetic negative authorization test"
      }
    });
    assert.equal(denied.ok, false, label + " must not transition an external source");
  }

  const creatorSelfReview = await rest("rpc/research_external_begin_review", {
    token: userA.token,
    method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_observation_id: "8a8a8a8a-8a8a-48a8-88a8-8a8a8a8a8a8a"
    }
  });
  assert.equal(creatorSelfReview.ok, false, "Observation creator must not review their own observation");
});

test("external statistics source, observation and event tables deny anonymous reads", async () => {
  for (const table of ["research_external_sources", "research_external_observations", "research_external_statistics_events"]) {
    const anonymousRead = await rest(table + "?select=id");
    assert.ok(anonymousRead.status === 401 || anonymousRead.status === 403, "Anonymous caller must not read " + table + "; got " + anonymousRead.status);
  }
});

test("external statistics event ledger denies anonymous reads and direct mutation", async () => {
  const anonymousRead = await rest("research_external_statistics_events?select=id");
  assert.ok(
    anonymousRead.status === 401 || anonymousRead.status === 403,
    "Anonymous caller must not read external statistics events; got " + anonymousRead.status
  );

  const eventId = await rest(
    "research_external_statistics_events?select=id&vdc_id=eq." + vdcA,
    { token: userA.token }
  );
  assert.equal(eventId.status, 200);
  const eventRows = await eventId.json();
  assert.ok(eventRows.length > 0, "Synthetic VDC A event fixture must exist");

  const update = await rest("research_external_statistics_events?id=eq." + eventRows[0].id, {
    token: userA.token,
    method: "PATCH",
    body: { event_type: "forged_event" }
  });
  assert.ok(update.status === 401 || update.status === 403, "Event UPDATE must be denied; got " + update.status);

  const remove = await rest("research_external_statistics_events?id=eq." + eventRows[0].id, {
    token: userA.token,
    method: "DELETE"
  });
  assert.ok(remove.status === 401 || remove.status === 403, "Event DELETE must be denied; got " + remove.status);
});

test("questionnaire authoring creates immutable versions, adaptive rules and audit history through RPCs", async () => {
  const created = await rest("rpc/research_create_questionnaire", {
    token: userA.token,
    method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_questionnaire_code: "SYNTHETIC-AUTHORING-TEST",
      p_title: "Synthetic authoring test",
      p_category: "community",
      p_description: "Synthetic questionnaire authoring and version lifecycle test.",
      p_consent_text: "Synthetic test only. Participation is voluntary and answers may be skipped.",
      p_instrument_notes: "No real community data."
    }
  });
  assert.equal(created.status, 200);
  const createdBody = await created.json();
  const createdRow = Array.isArray(createdBody) ? createdBody[0] : createdBody;
  assert.ok(createdRow.questionnaire_id);
  assert.ok(createdRow.version_id);

  const questions = [
    {
      code: "PRIMARY_OCCUPATION", text: "Which occupation best describes your main work?",
      responseType: "single_choice", required: false, sensitive: false,
      allowPreferNotToAnswer: true, storageClassification: "aggregate_safe",
      validationRules: {}, options: [
        { code: "mason", label: "Mason", displayOrder: 1 },
        { code: "farmer", label: "Farmer", displayOrder: 2 }
      ], rules: []
    },
    {
      code: "MASON_WORK_TYPE", text: "Which construction work do you usually undertake?",
      responseType: "single_choice", required: false, sensitive: false,
      allowPreferNotToAnswer: true, storageClassification: "aggregate_safe",
      validationRules: {}, options: [
        { code: "blockwork", label: "Blockwork", displayOrder: 1 },
        { code: "plastering", label: "Plastering", displayOrder: 2 }
      ], rules: [{
        sourceQuestionCode: "PRIMARY_OCCUPATION", ruleType: "show",
        operator: "equals", comparisonValue: "mason"
      }]
    },
    {
      code: "SENSITIVE_OPTIONAL_NOTE", text: "Optional restricted research note.",
      responseType: "long_text", required: false, sensitive: true,
      sensitivityReason: "Synthetic test of restricted answer classification.",
      allowPreferNotToAnswer: true, storageClassification: "sensitive_encrypted",
      validationRules: {}, options: [], rules: []
    }
  ];

  const saved = await rest("rpc/research_save_questionnaire_draft", {
    token: userA.token,
    method: "POST",
    body: { p_vdc_id: vdcA, p_version_id: createdRow.version_id, p_questions: questions }
  });
  assert.equal(saved.status, 200);
  const savedBody = await saved.json();
  assert.equal(savedBody.question_count, 3);
  assert.equal(savedBody.option_count, 4);
  assert.equal(savedBody.rule_count, 1);

  const validate = await rest("rpc/research_validate_questionnaire_version", {
    token: userA.token,
    method: "POST",
    body: { p_version_id: createdRow.version_id }
  });
  assert.equal(validate.status, 200);

  const published = await rest("rpc/research_publish_questionnaire_version", {
    token: userA.token,
    method: "POST",
    body: { p_version_id: createdRow.version_id }
  });
  assert.equal(published.status, 200);

  const immutableSave = await rest("rpc/research_save_questionnaire_draft", {
    token: userA.token,
    method: "POST",
    body: { p_vdc_id: vdcA, p_version_id: createdRow.version_id, p_questions: questions }
  });
  assert.equal(immutableSave.ok, false, "Published questionnaire versions must reject edits");
  assert.equal(querySql(`select count(*) from public.research_questions where questionnaire_version_id='${createdRow.version_id}'`), "3");

  const nextVersion = await rest("rpc/research_create_questionnaire_version", {
    token: userA.token,
    method: "POST",
    body: {
      p_vdc_id: vdcA, p_questionnaire_id: createdRow.questionnaire_id,
      p_consent_text: "Synthetic version two. Participation is voluntary and answers may be skipped.",
      p_instrument_notes: "New empty draft; prior published version remains immutable."
    }
  });
  assert.equal(nextVersion.status, 200);
  const nextVersionId = await nextVersion.json();
  assert.ok(nextVersionId);
  assert.equal(querySql(`select version_number from public.research_questionnaire_versions where id='${nextVersionId}'`), "2");

  // A VDC B manager must not use a real VDC A version UUID with VDC B's
  // otherwise-valid management permission, nor may a rejected call append events.
  const beforeForeignQuestionCount = querySql(
    `select count(*) from public.research_questions where questionnaire_version_id='${nextVersionId}'`
  );
  const beforeForeignEventCount = querySql(
    `select count(*) from public.research_questionnaire_events where questionnaire_version_id='${nextVersionId}'`
  );

  const foreignDraftSave = await rest("rpc/research_save_questionnaire_draft", {
    token: userB.token,
    method: "POST",
    body: {
      p_vdc_id: vdcB,
      p_version_id: nextVersionId,
      p_questions: [{
        code: "FOREIGN_TENANT_INJECTION", text: "Must never be inserted into another VDC questionnaire.",
        responseType: "short_text", required: false, sensitive: false,
        allowPreferNotToAnswer: true, storageClassification: "protected_encrypted",
        validationRules: {}, options: [], rules: []
      }]
    }
  });
  assert.equal(foreignDraftSave.ok, false,
    "VDC B manager must not save a draft against a VDC A version UUID");

  const foreignValidation = await rest("rpc/research_validate_questionnaire_version", {
    token: userB.token,
    method: "POST",
    body: { p_version_id: nextVersionId }
  });
  assert.equal(foreignValidation.ok, false,
    "VDC B manager must not validate a VDC A questionnaire version");

  const foreignPublish = await rest("rpc/research_publish_questionnaire_version", {
    token: userB.token,
    method: "POST",
    body: { p_version_id: nextVersionId }
  });
  assert.equal(foreignPublish.ok, false,
    "VDC B manager must not publish a VDC A questionnaire version");

  const foreignCreateVersion = await rest("rpc/research_create_questionnaire_version", {
    token: userB.token,
    method: "POST",
    body: {
      p_vdc_id: vdcB,
      p_questionnaire_id: createdRow.questionnaire_id,
      p_consent_text: "Foreign version injection. Participation is voluntary and answers may be skipped.",
      p_instrument_notes: null
    }
  });
  assert.equal(foreignCreateVersion.ok, false,
    "VDC B manager must not create a version under a VDC A questionnaire UUID");

  assert.equal(
    querySql(`select count(*) from public.research_questions where questionnaire_version_id='${nextVersionId}'`),
    beforeForeignQuestionCount,
    "Rejected cross-VDC draft save must not insert questions"
  );
  assert.equal(
    querySql(`select count(*) from public.research_questionnaire_events where questionnaire_version_id='${nextVersionId}'`),
    beforeForeignEventCount,
    "Rejected cross-VDC questionnaire operations must not append audit events"
  );
  assert.equal(
    querySql(`select status from public.research_questionnaire_versions where id='${nextVersionId}'`),
    "draft",
    "Rejected cross-VDC validation/publication must leave the foreign version in draft"
  );

  const foreignVersion = await rest("rpc/research_create_questionnaire_version", {
    token: userB.token,
    method: "POST",
    body: {
      p_vdc_id: vdcA, p_questionnaire_id: createdRow.questionnaire_id,
      p_consent_text: "Foreign tenant attempt. Participation is voluntary and answers may be skipped.",
      p_instrument_notes: null
    }
  });
  assert.equal(foreignVersion.ok, false, "A VDC B manager must not create a VDC A questionnaire version");

  const events = await rest("research_questionnaire_events?questionnaire_id=eq." + createdRow.questionnaire_id, {
    token: userA.token, method: "GET"
  });
  assert.equal(events.status, 200);
  const eventRows = await events.json();
  assert.ok(eventRows.some(row => row.event_type === "questionnaire_created"));
  assert.ok(eventRows.some(row => row.event_type === "draft_saved"));
  assert.ok(eventRows.some(row => row.event_type === "version_published"));

  const foreignEvents = await rest("research_questionnaire_events?questionnaire_id=eq." + createdRow.questionnaire_id, {
    token: userB.token, method: "GET"
  });
  assert.equal(foreignEvents.status, 200);
  assert.equal((await foreignEvents.json()).length, 0, "Cross-VDC questionnaire history must remain invisible");

  const directDelete = await rest("research_questionnaire_events?id=eq." + eventRows[0].id, {
    token: userA.token, method: "DELETE"
  });
  assert.ok(directDelete.status === 401 || directDelete.status === 403, "Questionnaire history DELETE must be denied");
});

test("manager publishes the validated synthetic questionnaire version through its RPC", async () => {
  const response = await rest("rpc/research_publish_questionnaire_version", {
    token: userA.token,
    method: "POST",
    body: { p_version_id: "d1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1" }
  });
  assert.equal(response.status, 200);
  assert.equal(await response.json(), "d1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1");
});


test("show, follow_up, hide and skip_to rules produce correct route states", async () => {
  const hiddenResponse = await rest("rpc/research_get_question_states", {
    token: userA.token,
    method: "POST",
    body: { p_interview_id: "f1f1f1f1-f1f1-41f1-81f1-f1f1f1f1f1f1" }
  });
  assert.equal(hiddenResponse.status, 200);
  const hiddenStates = await hiddenResponse.json();
  const hiddenById = Object.fromEntries(hiddenStates.map(row => [row.question_id, row]));
  assert.equal(hiddenById["d3d3d3d3-d3d3-43d3-83d3-d3d3d3d3d3d3"].is_visible, false);
  assert.equal(hiddenById["d5d5d5d5-d5d5-45d5-85d5-d5d5d5d5d5d5"].is_visible, false);
  assert.equal(hiddenById["d6d6d6d6-d6d6-46d6-86d6-d6d6d6d6d6d6"].is_visible, false);
  assert.equal(hiddenById["d7d7d7d7-d7d7-47d7-87d7-d7d7d7d7d7d7"].is_visible, true);
  assert.equal(hiddenById["d2d2d2d2-d2d2-42d2-82d2-d2d2d2d2d2d2"].skip_to_question_id, null);

  const visibleResponse = await rest("rpc/research_get_question_states", {
    token: userA.token,
    method: "POST",
    body: { p_interview_id: "f2f2f2f2-f2f2-42f2-82f2-f2f2f2f2f2f2" }
  });
  assert.equal(visibleResponse.status, 200);
  const visibleStates = await visibleResponse.json();
  const visibleById = Object.fromEntries(visibleStates.map(row => [row.question_id, row]));
  assert.equal(visibleById["d3d3d3d3-d3d3-43d3-83d3-d3d3d3d3d3d3"].is_visible, true);
  assert.equal(visibleById["d5d5d5d5-d5d5-45d5-85d5-d5d5d5d5d5d5"].is_visible, true);
  assert.equal(visibleById["d6d6d6d6-d6d6-46d6-86d6-d6d6d6d6d6d6"].is_visible, true);
  assert.equal(visibleById["d7d7d7d7-d7d7-47d7-87d7-d7d7d7d7d7d7"].is_visible, true);
  assert.equal(visibleById["d2d2d2d2-d2d2-42d2-82d2-d2d2d2d2d2d2"].skip_to_question_id, "d7d7d7d7-d7d7-47d7-87d7-d7d7d7d7d7d7");
});

test("enumerator stores protected answers as ciphertext without sensitive-data consent and retries idempotently", async () => {
  const payload = {
    p_interview_id: "f2f2f2f2-f2f2-42f2-82f2-f2f2f2f2f2f2",
    p_expected_revision: 1,
    p_client_batch_id: "f5f5f5f5-f5f5-45f5-85f5-f5f5f5f5f505",
    p_question_id: "d3d3d3d3-d3d3-43d3-83d3-d3d3d3d3d3d3",
    p_ciphertext_base64: "QUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFB",
    p_key_version: "1",
    p_device_registration_id: "19191919-1919-4191-8191-191919191911",
    p_sensitive_consent_confirmed: false,
    p_consent_purpose: null,
    p_consent_scope: null
  };
  const saved = await rest("rpc/research_save_encrypted_response_from_device", {
    token: userA.token, method: "POST", body: payload
  });
  const savedBody = await saved.text();
  assert.equal(saved.status, 200, savedBody);
  const savedRows = JSON.parse(savedBody);
  assert.equal(savedRows.length, 1);
  assert.equal(savedRows[0].new_revision, 2);

  const stored = querySql(`
    select q.storage_classification || '|' || sr.consent_confirmed::text
      || '|' || coalesce(sr.consent_purpose,'<null>')
      || '|' || encode(sr.ciphertext,'base64')
    from public.research_sensitive_responses sr
    join public.research_questions q on q.id=sr.question_id and q.vdc_id=sr.vdc_id
    where sr.interview_id='f2f2f2f2-f2f2-42f2-82f2-f2f2f2f2f2f2'
      and sr.question_id='d3d3d3d3-d3d3-43d3-83d3-d3d3d3d3d3d3'
  `);
  assert.equal(stored, "protected_encrypted|false|<null>|QUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFB");

  const retry = await rest("rpc/research_save_encrypted_response_from_device", {
    token: userA.token, method: "POST", body: payload
  });
  const retryBody = await retry.text();
  assert.equal(retry.status, 200, retryBody);
  const retryRows = JSON.parse(retryBody);
  assert.equal(retryRows[0].response_id, savedRows[0].response_id);
  assert.equal(retryRows[0].new_revision, 2);
});

test("sensitive encrypted answers require separate purpose-specific consent", async () => {
  const response = await rest("rpc/research_save_encrypted_response_from_device", {
    token: userA.token,
    method: "POST",
    body: {
      p_interview_id: "f2f2f2f2-f2f2-42f2-82f2-f2f2f2f2f2f2",
      p_expected_revision: 2,
      p_client_batch_id: "f6f6f6f6-f6f6-46f6-86f6-f6f6f6f6f606",
      p_question_id: "d4d4d4d4-d4d4-44d4-84d4-d4d4d4d4d4d4",
      p_ciphertext_base64: "QkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJC",
      p_key_version: "1",
      p_device_registration_id: "19191919-1919-4191-8191-191919191911",
      p_sensitive_consent_confirmed: false,
      p_consent_purpose: null,
      p_consent_scope: null
    }
  });
  assert.equal(response.status, 400);
  assert.equal(querySql(`
    select count(*) from public.research_sensitive_responses
    where interview_id='f2f2f2f2-f2f2-42f2-82f2-f2f2f2f2f2f2'
      and question_id='d4d4d4d4-d4d4-44d4-84d4-d4d4d4d4d4d4'
  `), "0");
});

test("VDC B actor cannot mutate VDC A interview data by substituting a foreign interview UUID", async () => {
  const interviewId = "f3f3f3f3-f3f3-43f3-83f3-f3f3f3f3f3f3";
  const before = querySql(`
    select
      (select revision_number::text from public.research_interviews where id='${interviewId}'::uuid) || '|' ||
      (select count(*)::text from public.research_responses where interview_id='${interviewId}'::uuid) || '|' ||
      (select count(*)::text from public.research_sensitive_responses where interview_id='${interviewId}'::uuid) || '|' ||
      (select count(*)::text from public.research_response_batches where interview_id='${interviewId}'::uuid)
  `);

  const generalResponse = await rest("rpc/research_save_response_batch", {
    token: userB.token,
    method: "POST",
    body: {
      p_interview_id: interviewId,
      p_expected_revision: 1,
      p_client_batch_id: "f7f7f7f7-f7f7-47f7-87f7-f7f7f7f7f707",
      p_responses: [{
        question_id: "d2d2d2d2-d2d2-42d2-82d2-d2d2d2d2d2d2",
        answer_status: "answered",
        answer_value: false
      }]
    }
  });
  assert.equal(generalResponse.ok, false, "VDC B actor must not save general answers to a VDC A interview");

  const encryptedResponse = await rest("rpc/research_save_encrypted_response_from_device", {
    token: userB.token,
    method: "POST",
    body: {
      p_interview_id: interviewId,
      p_expected_revision: 1,
      p_client_batch_id: "f8f8f8f8-f8f8-48f8-88f8-f8f8f8f8f808",
      p_question_id: "d3d3d3d3-d3d3-43d3-83d3-d3d3d3d3d3d3",
      p_ciphertext_base64: "Q0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0ND",
      p_key_version: "1",
      p_device_registration_id: "19191919-1919-4191-8191-191919191912",
      p_sensitive_consent_confirmed: false,
      p_consent_purpose: null,
      p_consent_scope: null
    }
  });
  assert.equal(encryptedResponse.ok, false, "VDC B actor must not save encrypted answers to a VDC A interview");

  const after = querySql(`
    select
      (select revision_number::text from public.research_interviews where id='${interviewId}'::uuid) || '|' ||
      (select count(*)::text from public.research_responses where interview_id='${interviewId}'::uuid) || '|' ||
      (select count(*)::text from public.research_sensitive_responses where interview_id='${interviewId}'::uuid) || '|' ||
      (select count(*)::text from public.research_response_batches where interview_id='${interviewId}'::uuid)
  `);
  assert.equal(after, before, "Denied foreign interview attempts must leave revision, answers and batch ledger unchanged");
});

test("PostgREST enforces VDC row isolation for authenticated users", async () => {
  const response = await rest("research_studies?select=study_code&order=study_code", { token: userA.token });
  assert.equal(response.status, 200);
  const rows = await response.json();
  assert.deepEqual(rows.map(row => row.study_code), ["ASSIGNMENT-TEST", "TEST-A"]);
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



test("finding preparer cannot review their own submission", async () => {
  const response = await rest("rpc/research_start_finding_review", {
    token: userA.token,
    method: "POST",
    body: { p_finding_id: "c3c3c3c3-c3c3-43c3-83c3-c3c3c3c3c3c3" }
  });
  assert.ok(response.status === 401 || response.status === 403, `Expected self-review denial, got ${response.status}`);
});

test("independent reviewer can start finding review", async () => {
  const response = await rest("rpc/research_start_finding_review", {
    token: userI.token,
    method: "POST",
    body: { p_finding_id: "c3c3c3c3-c3c3-43c3-83c3-c3c3c3c3c3c3" }
  });
  assert.equal(response.status, 200);
  assert.equal(await response.json(), "under_review");
});

test("reviewer cannot verify the same finding they reviewed", async () => {
  const response = await rest("rpc/research_verify_finding", {
    token: userI.token,
    method: "POST",
    body: { p_finding_id: "c3c3c3c3-c3c3-43c3-83c3-c3c3c3c3c3c3" }
  });
  assert.ok(response.status === 401 || response.status === 403, `Expected reviewer/verifier separation, got ${response.status}`);
});

test("independent verifier can verify the finding", async () => {
  const response = await rest("rpc/research_verify_finding", {
    token: userJ.token,
    method: "POST",
    body: { p_finding_id: "c3c3c3c3-c3c3-43c3-83c3-c3c3c3c3c3c3" }
  });
  assert.equal(response.status, 200);
  assert.equal(await response.json(), "verified");
});

test("verifier cannot approve the same finding they verified", async () => {
  const response = await rest("rpc/research_approve_finding", {
    token: userJ.token,
    method: "POST",
    body: { p_finding_id: "c3c3c3c3-c3c3-43c3-83c3-c3c3c3c3c3c3" }
  });
  assert.ok(response.status === 401 || response.status === 403, `Expected verifier/approver separation, got ${response.status}`);
});

test("independent approver can approve the verified finding", async () => {
  const response = await rest("rpc/research_approve_finding", {
    token: userK.token,
    method: "POST",
    body: { p_finding_id: "c3c3c3c3-c3c3-43c3-83c3-c3c3c3c3c3c3" }
  });
  assert.equal(response.status, 200);
  assert.equal(await response.json(), "approved");
});

test("approver cannot perform disclosure review of the same finding", async () => {
  const response = await rest("rpc/research_review_finding_disclosure", {
    token: userK.token,
    method: "POST",
    body: { p_finding_id: "c3c3c3c3-c3c3-43c3-83c3-c3c3c3c3c3c3" }
  });
  assert.ok(response.status === 401 || response.status === 403, `Expected disclosure-review separation, got ${response.status}`);
});

test("independent disclosure reviewer can clear the finding", async () => {
  const response = await rest("rpc/research_review_finding_disclosure", {
    token: userL.token,
    method: "POST",
    body: { p_finding_id: "c3c3c3c3-c3c3-43c3-83c3-c3c3c3c3c3c3" }
  });
  assert.equal(response.status, 200);
  assert.equal(await response.json(), "disclosure_reviewed");
});

test("disclosure reviewer cannot publish the same finding", async () => {
  const response = await rest("rpc/research_publish_finding", {
    token: userL.token,
    method: "POST",
    body: { p_finding_id: "c3c3c3c3-c3c3-43c3-83c3-c3c3c3c3c3c3" }
  });
  assert.ok(response.status === 401 || response.status === 403, `Expected publication separation, got ${response.status}`);
});

test("independent publisher can publish the approved, disclosure-cleared finding", async () => {
  const response = await rest("rpc/research_publish_finding", {
    token: userM.token,
    method: "POST",
    body: { p_finding_id: "c3c3c3c3-c3c3-43c3-83c3-c3c3c3c3c3c3" }
  });
  assert.equal(response.status, 200);
  assert.equal(await response.json(), "published");
});


test("interview submission captures conditional eligibility at the committed revision", async () => {
  for (const [interviewId, expectedRevision] of [
    ["f1f1f1f1-f1f1-41f1-81f1-f1f1f1f1f1f1", 1],
    // f2 has one protected encrypted answer saved by the encrypted-response RPC.
    ["f2f2f2f2-f2f2-42f2-82f2-f2f2f2f2f2f2", 2]
  ]) {
    const response = await rest("rpc/research_submit_interview", {
      token: userA.token,
      method: "POST",
      body: { p_interview_id: interviewId, p_expected_revision: expectedRevision }
    });
    assert.equal(response.status, 200);
    assert.equal(await response.json(), "submitted");
  }

  const rows = querySql(`
    select interview_id::text || '|' || question_id::text || '|' ||
      interview_revision_number::text || '|' || eligibility_status
    from public.research_question_exposures
    where interview_id in (
      'f1f1f1f1-f1f1-41f1-81f1-f1f1f1f1f1f1',
      'f2f2f2f2-f2f2-42f2-82f2-f2f2f2f2f2f2'
    )
    order by interview_id,question_id
  `).split(/\r?\n/);

  assert.ok(rows.includes("f1f1f1f1-f1f1-41f1-81f1-f1f1f1f1f1f1|d2d2d2d2-d2d2-42d2-82d2-d2d2d2d2d2d2|2|eligible"));
  assert.ok(rows.includes("f1f1f1f1-f1f1-41f1-81f1-f1f1f1f1f1f1|d3d3d3d3-d3d3-43d3-83d3-d3d3d3d3d3d3|2|hidden_by_rule"));
  assert.ok(rows.includes("f2f2f2f2-f2f2-42f2-82f2-f2f2f2f2f2f2|d3d3d3d3-d3d3-43d3-83d3-d3d3d3d3d3d3|3|eligible"));
  assert.equal(querySql("select count(*) from public.research_question_exposures where question_id='d4d4d4d4-d4d4-44d4-84d4-d4d4d4d4d4d4'"), "0");
});

test("independent reviewer and verifier can verify an interview for statistics", async () => {
  const interviewId = "f2f2f2f2-f2f2-42f2-82f2-f2f2f2f2f2f2";
  const started = await rest("rpc/research_start_review", {
    token: userI.token,
    method: "POST",
    body: { p_interview_id: interviewId }
  });
  assert.equal(started.status, 200);
  assert.equal(await started.json(), "under_review");

  const verified = await rest("rpc/research_verify_interview", {
    token: userJ.token,
    method: "POST",
    body: { p_interview_id: interviewId }
  });
  const verifiedBody = await verified.text();
  assert.equal(verified.status, 200, verifiedBody);
  assert.equal(JSON.parse(verifiedBody), "verified");
  assert.equal(querySql(`select status from public.research_interviews where id='${interviewId}'`), "verified");
});

test("automatic calculator denies users without manager permission", async () => {
  const response = await rest("rpc/research_calculate_aggregate_snapshot", {
    token: userC.token,
    method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_study_id: "a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1",
      p_questionnaire_version_id: "d1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1",
      p_snapshot_code: "AUTO-UNAUTHORISED-MANAGER",
      p_period_start: null,
      p_period_end: null
    }
  });
  assert.ok(response.status === 401 || response.status === 403, `Expected manager permission denial, got ${response.status}`);
  assert.equal(querySql("select count(*) from public.research_aggregate_snapshots where snapshot_code='AUTO-UNAUTHORISED-MANAGER'"), "0");
});

test("automatic calculator denies a manager from another VDC", async () => {
  const response = await rest("rpc/research_calculate_aggregate_snapshot", {
    token: userB.token,
    method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_study_id: "a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1",
      p_questionnaire_version_id: "d1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1",
      p_snapshot_code: "AUTO-CROSS-TENANT",
      p_period_start: null,
      p_period_end: null
    }
  });
  assert.ok(response.status === 401 || response.status === 403, `Expected cross-VDC denial, got ${response.status}`);
  assert.equal(querySql("select count(*) from public.research_aggregate_snapshots where snapshot_code='AUTO-CROSS-TENANT'"), "0");
});

test("automatic calculator emits compatible, suppressed data and disclosure validator blocks a small denominator", async () => {
  const calculated = await rest("rpc/research_calculate_aggregate_snapshot", {
    token: userA.token,
    method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_study_id: "a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1",
      p_questionnaire_version_id: "d1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1",
      p_snapshot_code: "AUTO-COMPATIBILITY-TEST",
      p_period_start: null,
      p_period_end: null
    }
  });
  assert.equal(calculated.status, 200);
  const snapshotId = await calculated.json();
  assert.ok(typeof snapshotId === "string");

  const aggregate = JSON.parse(querySql(`select aggregate_data::text from public.research_aggregate_snapshots where id='${snapshotId}'`));
  assert.equal(aggregate.source_interview_count, 1);
  assert.ok(Array.isArray(aggregate.questions));
  assert.ok(aggregate.questions.some(question => question.question_code === "HAS_COWS"));
  assert.ok(!aggregate.questions.some(question => question.question_code === "SENSITIVE_NOTE"));
  const booleanQuestion = aggregate.questions.find(question => question.question_code === "HAS_COWS");
  assert.equal(booleanQuestion.counts_suppressed, true);
  assert.equal(booleanQuestion.eligible_n, null);
  assert.equal(booleanQuestion.results.suppressed, true);
  assert.equal(booleanQuestion.results.yes_count, null);
  assert.equal(booleanQuestion.results.no_count, null);
  assert.ok(!aggregate.questions.some(question => question.question_code === "COW_COUNT"),
    "Protected numeric answers must never enter the aggregate calculator");

  const validation = await rest("rpc/research_validate_aggregate_snapshot", {
    token: userA.token,
    method: "POST",
    body: { p_snapshot_id: snapshotId }
  });
  assert.equal(validation.status, 200);
  const issues = await validation.json();
  assert.ok(issues.some(issue => issue.issue_code === "DENOMINATOR_BELOW_MINIMUM"));
  assert.ok(!issues.some(issue => issue.issue_code === "CELLS_ARRAY_REQUIRED"));
});

test("aggregate publication fails closed without approved disclosure policy and opens only with synthetic dual-review evidence", async () => {
  // Seed this publication-gate-only snapshot as the disposable database owner.
  // Authenticated clients cannot call the internal snapshot insertion helper.
  const snapshotId = querySql(`
    with created as (
      insert into public.research_aggregate_snapshots(
        vdc_id,study_id,questionnaire_version_id,snapshot_code,period_start,period_end,
        methodology,denominator,aggregate_data,created_by
      ) values (
        '${vdcA}',
        'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1',
        'd1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1',
        'PUBLICATION-POLICY-GATE',date '2026-01-01',date '2026-12-31',
        'Synthetic publication gate test',10,
        '{"cells":[{"label":"Synthetic category","count":10,"percentage":100,"suppressed":false}]}'::jsonb,
        '${userA.id}'
      ) returning id,vdc_id
    ), event_insert as (
      insert into public.research_snapshot_events(vdc_id,snapshot_id,event_type,actor_user_id)
      select vdc_id,id,'created','${userA.id}' from created
      returning snapshot_id
    )
    select snapshot_id from event_insert
  `);

  const clientInsertDenied = await rest("rpc/research_create_aggregate_snapshot", {
    token: userA.token, method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_study_id: "a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1",
      p_questionnaire_version_id: "d1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1",
      p_snapshot_code: "CLIENT-FORGED-SNAPSHOT",
      p_period_start: null, p_period_end: null,
      p_methodology: "Must be rejected", p_denominator: 99,
      p_aggregate_data: { cells: [{ label: "Forged", count: 99, percentage: 100, suppressed: false }] }
    }
  });
  assert.equal(clientInsertDenied.ok, false, "Clients must not submit aggregate cells directly");
  assert.equal(querySql("select count(*) from public.research_aggregate_snapshots where snapshot_code='CLIENT-FORGED-SNAPSHOT'"), "0");

  const clientUpdateDenied = await rest("rpc/research_update_aggregate_snapshot", {
    token: userA.token, method: "POST",
    body: {
      p_snapshot_id: snapshotId,
      p_methodology: "Forged replacement",
      p_denominator: 999,
      p_aggregate_data: { cells: [{ label: "Forged", count: 999, percentage: 100, suppressed: false }] }
    }
  });
  assert.equal(clientUpdateDenied.ok, false, "Clients must not replace aggregate cells or denominators");
  assert.equal(querySql(`select denominator from public.research_aggregate_snapshots where id='${snapshotId}'`), "10");

  const reviewed = await rest("rpc/research_review_snapshot_disclosure", {
    token: userL.token,
    method: "POST",
    body: { p_snapshot_id: snapshotId }
  });
  const reviewedBody = await reviewed.text();
  assert.equal(reviewed.status, 200, reviewedBody);

  const approved = await rest("rpc/research_approve_aggregate_snapshot", {
    token: userK.token,
    method: "POST",
    body: { p_snapshot_id: snapshotId }
  });
  const approvedBody = await approved.text();
  assert.equal(approved.status, 200, approvedBody);

  const blocked = await rest("rpc/research_publish_aggregate_snapshot", {
    token: userM.token,
    method: "POST",
    body: { p_snapshot_id: snapshotId }
  });
  const blockedBody = await blocked.text();
  assert.equal(blocked.ok, false);
  assert.match(blockedBody, /DISCLOSURE_PUBLICATION_POLICY_NOT_APPROVED/);
  assert.equal(querySql(`select status from public.research_aggregate_snapshots where id='${snapshotId}'`), "approved");

  querySql(`
    insert into research_private.disclosure_publication_policies(
      vdc_id,policy_version,approval_reference,approval_document_sha256,
      approved_by,approved_at,enforcement_version,enforcement_review_reference,
      enforcement_verified_by,enforcement_verified_at,publication_enabled
    ) values (
      '${vdcA}','SYNTHETIC-LOCAL-POLICY-1','SYNTHETIC-LOCAL-RESOLUTION',
      repeat('b',64),'${userC.id}',now(),'SYNTHETIC-LOCAL-ENFORCEMENT-1',
      'SYNTHETIC-LOCAL-SECURITY-REVIEW','${userD.id}',now(),true
    )
  `);

  const published = await rest("rpc/research_publish_aggregate_snapshot", {
    token: userM.token,
    method: "POST",
    body: { p_snapshot_id: snapshotId }
  });
  const publishedBody = await published.text();
  assert.equal(published.status, 200, publishedBody);
  assert.equal(JSON.parse(publishedBody), "published");
  assert.equal(querySql(`select status from public.research_aggregate_snapshots where id='${snapshotId}'`), "published");
});

test("duplicate interview submission is rejected without duplicating eligibility rows", async () => {
  const response = await rest("rpc/research_submit_interview", {
    token: userA.token,
    method: "POST",
    body: { p_interview_id: "f1f1f1f1-f1f1-41f1-81f1-f1f1f1f1f1f1", p_expected_revision: 1 }
  });
  assert.equal(response.ok, false);
  assert.equal(querySql("select count(*) from public.research_question_exposures where interview_id='f1f1f1f1-f1f1-41f1-81f1-f1f1f1f1f1f1'"), "5");
});

test("eligibility capture failure rolls back interview submission and ledger writes", async () => {
  const response = await rest("rpc/research_submit_interview", {
    token: userA.token,
    method: "POST",
    body: { p_interview_id: "f3f3f3f3-f3f3-43f3-83f3-f3f3f3f3f3f3", p_expected_revision: 1 }
  });
  assert.equal(response.ok, false);
  assert.equal(querySql("select status || ':' || revision_number from public.research_interviews where id='f3f3f3f3-f3f3-43f3-83f3-f3f3f3f3f3f3'"), "draft:1");
  assert.equal(querySql("select count(*) from public.research_question_exposures where interview_id='f3f3f3f3-f3f3-43f3-83f3-f3f3f3f3f3f3'"), "0");
});

test("returned interview resubmission records a new eligibility revision without overwriting history", async () => {
  const interviewId = "f1f1f1f1-f1f1-41f1-81f1-f1f1f1f1f1f1";
  const start = await rest("rpc/research_start_review", {
    token: userI.token,
    method: "POST",
    body: { p_interview_id: interviewId }
  });
  assert.equal(start.status, 200);
  assert.equal(await start.json(), "under_review");

  const returned = await rest("rpc/research_return_interview", {
    token: userI.token,
    method: "POST",
    body: { p_interview_id: interviewId, p_reason: "Synthetic correction cycle" }
  });
  assert.equal(returned.status, 200);
  assert.equal(await returned.json(), "returned");

  const saved = await rest("rpc/research_save_response_batch", {
    token: userA.token,
    method: "POST",
    body: {
      p_interview_id: interviewId,
      p_expected_revision: 2,
      p_client_batch_id: "f4f4f4f4-f4f4-44f4-84f4-f4f4f4f4f404",
      p_responses: [
        { question_id: "d2d2d2d2-d2d2-42d2-82d2-d2d2d2d2d2d2", answer_status: "answered", answer_value: true },
      ]
    }
  });
  assert.equal(saved.status, 200);

  const resubmitted = await rest("rpc/research_submit_interview", {
    token: userA.token,
    method: "POST",
    body: { p_interview_id: interviewId, p_expected_revision: 3 }
  });
  assert.equal(resubmitted.status, 200);
  assert.equal(await resubmitted.json(), "submitted");

  const rows = querySql(`
    select interview_revision_number::text || '|' || eligibility_status
    from public.research_question_exposures
    where interview_id='${interviewId}'
      and question_id='d3d3d3d3-d3d3-43d3-83d3-d3d3d3d3d3d3'
    order by interview_revision_number
  `).split(/\r?\n/);
  assert.deepEqual(rows, ["2|hidden_by_rule", "4|eligible"]);
});


test("eligibility ledger is inaccessible through direct authenticated table reads", async () => {
  const response = await rest("research_question_exposures?select=id", { token: userA.token });
  assert.ok(response.status === 401 || response.status === 403, `Expected private-ledger denial, got ${response.status}`);
});

test("enumerator cannot call the private eligibility-capture helper directly", async () => {
  const response = await rest("rpc/research_capture_question_eligibility", {
    token: userA.token,
    method: "POST",
    body: { p_interview_id: "f1f1f1f1-f1f1-41f1-81f1-f1f1f1f1f1f1", p_submission_revision: 99 }
  });
  assert.equal(response.ok, false);
});

test("anonymous callers cannot execute a protected Research RPC", async () => {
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

test("VDC B manager cannot withdraw consent for a VDC A respondent by substituting its respondent UUID", async () => {
  const respondentKey = "abababab-abab-4bab-8bab-abababababac";
  querySql(`
    insert into public.research_respondents_private(
      vdc_id,study_id,client_identity_id,respondent_key,respondent_type,
      identity_ciphertext,identity_encryption_algorithm,identity_key_version,
      consent_recorded,consent_recorded_at,consent_method,consent_purpose,
      consent_scope,consent_questionnaire_version_id,consent_text_snapshot,created_by
    ) values (
      '${vdcA}','a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1',
      'abababab-abab-4bab-8bab-ababababab01','${respondentKey}',
      'individual',decode(repeat('ab',32),'hex'),'AES-256-GCM','1',
      true,now(),'verbal','synthetic cross-VDC security test','identity linkage only',
      'd1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1',
      'I consent to participate in this synthetic study.','${userA.id}'
    )
  `);
  const before = querySql(`
    select consent_recorded::text || ':' || encode(identity_ciphertext,'hex') || ':' ||
      (select count(*) from public.research_access_events
       where target_table='research_respondents_private'
         and target_record_id=(select id from public.research_respondents_private
           where respondent_key='${respondentKey}'::uuid and vdc_id='${vdcA}'::uuid))
    from public.research_respondents_private
    where respondent_key='${respondentKey}'::uuid and vdc_id='${vdcA}'::uuid
  `);
  const denied = await rest("rpc/research_withdraw_respondent_consent", {
    token: userB.token, method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_respondent_key: respondentKey,
      p_reason: "Synthetic foreign-tenant substitution attempt"
    }
  });
  assert.equal(denied.ok, false, "VDC B manager must not withdraw VDC A respondent consent");
  const after = querySql(`
    select consent_recorded::text || ':' || encode(identity_ciphertext,'hex') || ':' ||
      (select count(*) from public.research_access_events
       where target_table='research_respondents_private'
         and target_record_id=(select id from public.research_respondents_private
           where respondent_key='${respondentKey}'::uuid and vdc_id='${vdcA}'::uuid))
    from public.research_respondents_private
    where respondent_key='${respondentKey}'::uuid and vdc_id='${vdcA}'::uuid
  `);
  const unauthorisedRead = await rest("rpc/research_read_private_respondent_from_device", {
    token: userA.token, method: "POST",
    body: { p_vdc_id: vdcA, p_respondent_key: respondentKey, p_access_purpose: "Synthetic unauthorised access test", p_device_registration_id: "19191919-1919-4191-8191-191919191911" }
  });
  assert.equal(unauthorisedRead.ok, false, "Research manager without restricted-view permission must not read respondent identity");

  querySql(`
    insert into public.roles(id,role_code,role_name,is_active)
    values ('25252525-2525-4525-8525-252525252525','test_restricted_identity_viewer','Synthetic Restricted Identity Viewer',true);
    insert into public.role_permissions(role_id,permission_id)
    select '25252525-2525-4525-8525-252525252525'::uuid,id
    from public.permissions where permission_code='view_restricted_research';
    insert into public.member_role_assignments(id,member_id,role_id,start_date,is_active,vdc_id)
    values ('24242424-2424-4424-8424-242424242424',
      '11111111-1111-4111-8111-111111111111',
      '25252525-2525-4525-8525-252525252525',current_date,true,'${vdcA}');
  `);
  const authorisedRead = await rest("rpc/research_read_private_respondent_from_device", {
    token: userC.token, method: "POST",
    body: { p_vdc_id: vdcA, p_respondent_key: respondentKey, p_access_purpose: "Synthetic authorised identity access test", p_device_registration_id: "19191919-1919-4191-8191-191919191913" }
  });
  assert.equal(authorisedRead.status, 200, "Explicit restricted-view permission should allow the audited identity RPC");
  const identityRows = await authorisedRead.json();
  assert.ok(identityRows[0]?.ciphertext_base64, "Authorised identity RPC should return encrypted identity ciphertext");
  const accessEvents = querySql(`
    select count(*) from public.research_access_events
    where target_table='research_respondents_private' and action='view_identity'
      and target_record_id=(select id from public.research_respondents_private
        where vdc_id='${vdcA}'::uuid and respondent_key='${respondentKey}'::uuid)
  `);
  assert.equal(accessEvents, "1", "Restricted identity access must create an audit event");

  querySql(`
    insert into public.roles(id,role_code,role_name,is_active)
    values ('27272727-2727-4727-8727-272727272727','test_vdc_b_restricted_viewer','Synthetic VDC B Restricted Identity Viewer',true);
    insert into public.role_permissions(role_id,permission_id)
    select '27272727-2727-4727-8727-272727272727'::uuid,id
    from public.permissions where permission_code='view_restricted_research';
    insert into public.member_role_assignments(id,member_id,role_id,start_date,is_active,vdc_id)
    values ('28282828-2828-4828-8828-282828282828',
      'ffffffff-ffff-4fff-8fff-ffffffffffff',
      '27272727-2727-4727-8727-272727272727',current_date,true,'${vdcB}');
  `);
  const foreignRead = await rest("rpc/research_read_private_respondent_from_device", {
    token: userB.token, method: "POST",
    body: { p_vdc_id: vdcA, p_respondent_key: respondentKey, p_access_purpose: "Synthetic cross-VDC identity access attempt", p_device_registration_id: "19191919-1919-4191-8191-191919191912" }
  });
  assert.equal(foreignRead.ok, false, "VDC B restricted viewer must not read VDC A respondent identity");
  const accessEventsAfterForeignAttempt = querySql(`
    select count(*) from public.research_access_events
    where target_table='research_respondents_private' and action='view_identity'
      and target_record_id=(select id from public.research_respondents_private
        where vdc_id='${vdcA}'::uuid and respondent_key='${respondentKey}'::uuid)
  `);
  assert.equal(accessEventsAfterForeignAttempt, "1", "Denied cross-VDC identity reads must not create access events");

  const foreignSchedule = await rest("rpc/research_schedule_respondent_retention", {
    token: userB.token, method: "POST",
    body: { p_vdc_id: vdcA, p_respondent_key: respondentKey, p_review_at: new Date().toISOString().slice(0, 10) }
  });
  assert.equal(foreignSchedule.ok, false, "VDC B manager must not schedule retention for a VDC A respondent");

  const foreignAnonymise = await rest("rpc/research_anonymise_expired_respondent", {
    token: userB.token, method: "POST",
    body: { p_vdc_id: vdcA, p_respondent_key: respondentKey, p_reason: "Synthetic foreign-tenant anonymisation attempt" }
  });
  assert.equal(foreignAnonymise.ok, false, "VDC B manager must not anonymise a VDC A respondent");

  const authorisedSchedule = await rest("rpc/research_schedule_respondent_retention", {
    token: userA.token, method: "POST",
    body: { p_vdc_id: vdcA, p_respondent_key: respondentKey, p_review_at: new Date().toISOString().slice(0, 10) }
  });
  assert.equal(authorisedSchedule.ok, true, "VDC A manager should be able to schedule an explicit retention review");
  const anonymised = await rest("rpc/research_anonymise_expired_respondent", {
    token: userA.token, method: "POST",
    body: { p_vdc_id: vdcA, p_respondent_key: respondentKey, p_reason: "Synthetic retention lifecycle verification" }
  });
  assert.equal(anonymised.ok, true, "VDC A manager should be able to anonymise after the scheduled review date");
  const finalState = querySql(`
    select (identity_ciphertext is null)::text || ':' || (consent_recorded=false)::text || ':' ||
      (anonymised_at is not null)::text || ':' ||
      (nullif(anonymisation_reason,'') is not null)::text
    from public.research_respondents_private
    where vdc_id='${vdcA}'::uuid and id=(
      select id from public.research_respondents_private
      where vdc_id='${vdcA}'::uuid and anonymised_at is not null
      order by anonymised_at desc limit 1
    )
  `);
  assert.equal(finalState, "true:true:true:true", "Anonymisation must erase identity ciphertext and record the audited outcome");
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


test("external statistics lifecycle enforces manager, reviewer and approver separation through real Auth JWTs", async () => {
  const deniedNoPermission = await rest("rpc/research_external_register_source", {
    token: userC.token, method: "POST",
    body: {
      p_vdc_id: vdcA, p_source_code: "AUTH-DENIED",
      p_publisher: "Synthetic publisher", p_title: "Denied source",
      p_source_type: "official_statistical_agency",
      p_access_classification: "public_report_table",
      p_source_url: "https://example.test/denied"
    }
  });
  assert.equal(deniedNoPermission.ok, false, "user without the manage capability must not register a source");

  const deniedCrossTenant = await rest("rpc/research_external_register_source", {
    token: userA.token, method: "POST",
    body: {
      p_vdc_id: vdcB, p_source_code: "CROSS-VDC",
      p_publisher: "Synthetic publisher", p_title: "Cross-tenant source",
      p_source_type: "official_statistical_agency",
      p_access_classification: "public_report_table",
      p_source_url: "https://example.test/cross-tenant"
    }
  });
  assert.equal(deniedCrossTenant.ok, false, "VDC A manager must not register a source in VDC B");

  const registered = await rest("rpc/research_external_register_source", {
    token: userA.token, method: "POST",
    body: {
      p_vdc_id: vdcA, p_source_code: "AUTH-LIFECYCLE",
      p_publisher: "Synthetic publisher", p_title: "Synthetic lifecycle source",
      p_source_type: "official_statistical_agency",
      p_access_classification: "public_report_table",
      p_source_url: "https://example.test/auth-lifecycle",
      p_metadata_url: null, p_terms_summary: null, p_terms_url: null,
      p_update_frequency: "annual", p_coverage_notes: "Synthetic district coverage",
      p_limitations: "Synthetic test only"
    }
  });
  assert.equal(registered.status, 200);
  const sourceId = await registered.json();
  assert.match(sourceId, /^[0-9a-f-]{36}$/i);

  const activated = await rest("rpc/research_external_transition_source", {
    token: userA.token, method: "POST",
    body: { p_vdc_id: vdcA, p_source_id: sourceId, p_new_status: "active", p_reason: "Synthetic test activation" }
  });
  assert.equal(activated.status, 204);

  async function submitObservation(supersedesId = null) {
    return rest("rpc/research_external_submit_observation", {
      token: userA.token, method: "POST",
      body: {
        p_vdc_id: vdcA, p_source_id: sourceId,
        p_indicator_code: "AUTH-POP-01", p_indicator_name: "Synthetic population",
        p_indicator_definition: "Synthetic population count for lifecycle testing",
        p_original_value: "42", p_numeric_value: 42, p_unit: "persons",
        p_numerator: null, p_denominator: null,
        p_geography_level: "district", p_source_geography_label: "Synthetic District A",
        p_normalized_geography_name: "Synthetic District A", p_geography_code: "SYN-DIST-A",
        p_reference_period_start: "2025-01-01", p_reference_period_end: "2025-12-31",
        p_reference_period_label: "2025", p_release_date: "2026-01-15",
        p_evidence_type: "official_census", p_methodology_notes: "Synthetic method",
        p_sample_design_notes: null, p_weighting_notes: null,
        p_source_locator: "Synthetic table 1", p_caveats: null,
        p_quality_notes: "Synthetic test observation",
        p_local_relevance: "context_only",
        p_supersedes_observation_id: supersedesId
      }
    });
  }

  const submitted = await submitObservation();
  assert.equal(submitted.status, 200);
  const firstObservationId = await submitted.json();
  assert.match(firstObservationId, /^[0-9a-f-]{36}$/i);

  const reviewerStarts = await rest("rpc/research_external_begin_review", {
    token: userI.token, method: "POST",
    body: { p_vdc_id: vdcA, p_observation_id: firstObservationId }
  });
  assert.equal(reviewerStarts.status, 204);

  const managerCannotReview = await rest("rpc/research_external_begin_review", {
    token: userA.token, method: "POST",
    body: { p_vdc_id: vdcA, p_observation_id: firstObservationId }
  });
  assert.equal(managerCannotReview.ok, false, "manager without reviewer capability cannot take over review");

  const returned = await rest("rpc/research_external_return_observation", {
    token: userI.token, method: "POST",
    body: {
      p_vdc_id: vdcA, p_observation_id: firstObservationId,
      p_reason: "Please clarify the synthetic source locator"
    }
  });
  assert.equal(returned.status, 204);

  const revised = await submitObservation(firstObservationId);
  assert.equal(revised.status, 200);
  const revisedObservationId = await revised.json();
  assert.match(revisedObservationId, /^[0-9a-f-]{36}$/i);

  const comparisonMetadata = await rest("rpc/research_external_set_comparison_metadata", {
    token: userA.token, method: "POST",
    body: {
      p_vdc_id: vdcA, p_observation_id: revisedObservationId,
      p_canonical_unit_code: "persons",
      p_unit_scale: 1,
      p_reference_period_type: "annual",
      p_target_population: "Synthetic district resident population",
      p_methodology_code: "SYNTHETIC-CENSUS-1"
    }
  });
  assert.equal(comparisonMetadata.status, 204,
    "Submitting manager may set comparison metadata before review begins");

  const reviewerRestarts = await rest("rpc/research_external_begin_review", {
    token: userI.token, method: "POST",
    body: { p_vdc_id: vdcA, p_observation_id: revisedObservationId }
  });
  assert.equal(reviewerRestarts.status, 204);

  const reviewed = await rest("rpc/research_external_complete_review", {
    token: userI.token, method: "POST",
    body: {
      p_vdc_id: vdcA, p_observation_id: revisedObservationId,
      p_review_notes: "Synthetic evidence and period checks completed"
    }
  });
  assert.equal(reviewed.status, 204);

  const reviewerCannotApprove = await rest("rpc/research_external_approve_observation", {
    token: userI.token, method: "POST",
    body: { p_vdc_id: vdcA, p_observation_id: revisedObservationId }
  });
  assert.equal(reviewerCannotApprove.ok, false, "reviewer must not approve their own review");

  const approverCannotReview = await rest("rpc/research_external_begin_review", {
    token: userK.token, method: "POST",
    body: { p_vdc_id: vdcA, p_observation_id: revisedObservationId }
  });
  assert.equal(approverCannotReview.ok, false, "approver without reviewer capability cannot start review");

  const approved = await rest("rpc/research_external_approve_observation", {
    token: userK.token, method: "POST",
    body: { p_vdc_id: vdcA, p_observation_id: revisedObservationId }
  });
  assert.equal(approved.status, 204);

  const compatibleSubmitted = await submitObservation();
  assert.equal(compatibleSubmitted.status, 200);
  const compatibleObservationId = await compatibleSubmitted.json();
  assert.match(compatibleObservationId, /^[0-9a-f-]{36}$/i);

  const compatibleMetadata = await rest("rpc/research_external_set_comparison_metadata", {
    token: userA.token, method: "POST",
    body: {
      p_vdc_id: vdcA, p_observation_id: compatibleObservationId,
      p_canonical_unit_code: "persons",
      p_unit_scale: 1,
      p_reference_period_type: "annual",
      p_target_population: "Synthetic district resident population",
      p_methodology_code: "SYNTHETIC-CENSUS-1"
    }
  });
  assert.equal(compatibleMetadata.status, 204);

  const compatibleReviewStarted = await rest("rpc/research_external_begin_review", {
    token: userI.token, method: "POST",
    body: { p_vdc_id: vdcA, p_observation_id: compatibleObservationId }
  });
  assert.equal(compatibleReviewStarted.status, 204);

  const compatibleReviewed = await rest("rpc/research_external_complete_review", {
    token: userI.token, method: "POST",
    body: {
      p_vdc_id: vdcA, p_observation_id: compatibleObservationId,
      p_review_notes: "Synthetic compatible observation independently reviewed"
    }
  });
  assert.equal(compatibleReviewed.status, 204);

  const compatibleApproved = await rest("rpc/research_external_approve_observation", {
    token: userK.token, method: "POST",
    body: { p_vdc_id: vdcA, p_observation_id: compatibleObservationId }
  });
  assert.equal(compatibleApproved.status, 204);

  const compatibleGate = await rest("rpc/research_external_check_pairwise_comparability", {
    token: userA.token, method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_left_observation_id: revisedObservationId,
      p_right_observation_id: compatibleObservationId
    }
  });
  assert.equal(compatibleGate.status, 200);
  const compatibleRows = await compatibleGate.json();
  assert.equal(compatibleRows[0].comparison_allowed, true,
    "Two independently approved observations with matching strict metadata should pass");
  assert.deepEqual(compatibleRows[0].issue_codes, [],
    "A compatible approved pair must return no blocking issue codes");

  const crossTenantComparison = await rest("rpc/research_external_check_pairwise_comparability", {
    token: userA.token, method: "POST",
    body: {
      p_vdc_id: vdcB,
      p_left_observation_id: revisedObservationId,
      p_right_observation_id: compatibleObservationId
    }
  });
  assert.equal(crossTenantComparison.ok, false,
    "A VDC A manager must not compare VDC A observations through VDC B context");

  const foreignTenantComparison = await rest("rpc/research_external_check_pairwise_comparability", {
    token: userB.token, method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_left_observation_id: revisedObservationId,
      p_right_observation_id: compatibleObservationId
    }
  });
  assert.equal(foreignTenantComparison.ok, false,
    "A VDC B manager must not compare VDC A observations or use VDC A context");

  const unauthorisedComparison = await rest("rpc/research_external_check_pairwise_comparability", {
    token: userC.token, method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_left_observation_id: revisedObservationId,
      p_right_observation_id: compatibleObservationId
    }
  });
  assert.equal(unauthorisedComparison.ok, false,
    "A member without external-statistics permissions must not invoke the comparison gate");

  const comparisonGate = await rest("rpc/research_external_check_pairwise_comparability", {
    token: userA.token, method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_left_observation_id: firstObservationId,
      p_right_observation_id: revisedObservationId
    }
  });
  assert.equal(comparisonGate.status, 200,
    "An authorised manager may invoke the same-VDC pairwise comparison gate");
  const comparisonRows = await comparisonGate.json();
  assert.equal(comparisonRows[0].comparison_allowed, false,
    "A returned prior revision must not be treated as a comparable approved observation");
  assert.ok(comparisonRows[0].issue_codes.includes("OBSERVATIONS_NOT_BOTH_APPROVED"),
    "Comparison gate must explain that both observations are not approved");

  const lifecycleState = querySql(
    "select (select workflow_status || ':' || revision_number from public.research_external_observations where id='" + firstObservationId +
    "') || '|' || (select workflow_status || ':' || revision_number from public.research_external_observations where id='" + revisedObservationId + "')"
  );
  assert.equal(lifecycleState, "returned:1|approved:2");

  const actorSeparation = querySql(
    "select (created_by='" + userA.id + "'::uuid)::text || ':' || " +
    "(reviewed_by='" + userI.id + "'::uuid)::text || ':' || " +
    "(approved_by='" + userK.id + "'::uuid)::text " +
    "from public.research_external_observations where id='" + revisedObservationId + "'"
  );
  assert.equal(actorSeparation, "true:true:true", "The submitted, reviewed and approved actors must remain distinct");

  const revisedEvents = querySql(
    "select string_agg(event_type, ',' order by created_at, id) " +
    "from public.research_external_statistics_events " +
    "where vdc_id='" + vdcA + "' and observation_id='" + revisedObservationId + "'"
  );
  assert.equal(revisedEvents, "revision_created,comparison_metadata_set,review_started,reviewed,approved",
    "The approved revision must retain its complete append-only lifecycle trail");

  const eventCount = querySql(
    "select count(*) from public.research_external_statistics_events where vdc_id='" + vdcA +
    "' and (source_id='" + sourceId + "' or observation_id in ('" + firstObservationId + "','" + revisedObservationId + "'))"
  );
  assert.equal(Number(eventCount), 10, "source registration/activation and both observation revisions must append their expected audit events");
});





test("authenticated clients cannot read device challenges, write device records or invoke service-only proof helpers", async () => {
  const challengeRead = await rest("research_device_enrolment_challenges?select=id", { token: userA.token });
  assert.ok(challengeRead.status === 401 || challengeRead.status === 403,
    "Challenge records must not be directly readable by authenticated clients");

  const deviceInsert = await rest("research_device_registrations", {
    token: userA.token, method: "POST",
    body: {
      vdc_id: vdcA, user_id: userA.id, device_label: "Synthetic unauthorised device",
      platform: "pwa", key_algorithm: "ECDH-P256", public_key_jwk: {},
      public_key_fingerprint: "a".repeat(64), proof_algorithm: "ECDSA-P256-SHA256",
      proof_signing_public_key_jwk: {}, proof_signing_fingerprint: "b".repeat(64)
    }
  });
  assert.ok(deviceInsert.status === 401 || deviceInsert.status === 403,
    "Device registration must be created only through the controlled enrolment RPC");

  for (const [rpc, body] of [
    ["research_complete_device_proof", {
      p_challenge_id: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
      p_device_registration_id: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
    }],
    ["research_fail_device_proof", {
      p_challenge_id: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
      p_device_registration_id: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
    }]
  ]) {
    const denied = await rest("rpc/" + rpc, {
      token: userA.token, method: "POST", body
    });
    assert.equal(denied.ok, false, rpc + " must remain service-role-only");
  }
});

test("VDC B actor cannot revoke a VDC A device by substituting its registration UUID", async () => {
  const deviceId = "abababab-abab-4bab-8bab-abababababab";
  querySql(`
    insert into public.research_device_registrations(
      id,vdc_id,user_id,device_label,platform,key_algorithm,public_key_jwk,
      public_key_fingerprint,proof_algorithm,proof_signing_public_key_jwk,
      proof_signing_fingerprint,assurance_level,status,proof_verified_at,
      approved_by,approved_at,approval_reason
    ) values (
      '${deviceId}','${vdcA}','${userA.id}','Synthetic VDC A device','pwa',
      'ECDH-P256','{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}'::jsonb,
      repeat('a',64),'ECDSA-P256-SHA256',
      '{"kty":"EC","crv":"P-256","x":"CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC","y":"DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD"}'::jsonb,
      repeat('b',64),'browser_non_hardware','active',now(),
      '${userA.id}',now(),'Synthetic fixture approval'
    )
  `);
  const before = querySql(`
    select status || ':' || (
      select count(*) from public.research_device_events
      where device_registration_id='${deviceId}'::uuid
    )
    from public.research_device_registrations where id='${deviceId}'::uuid
  `);
  const denied = await rest("rpc/research_revoke_device_registration", {
    token: userB.token, method: "POST",
    body: {
      p_device_registration_id: deviceId,
      p_revocation_reason: "Synthetic cross-VDC substitution attempt"
    }
  });
  assert.equal(denied.ok, false, "VDC B actor must not revoke a VDC A device");
  const after = querySql(`
    select status || ':' || (
      select count(*) from public.research_device_events
      where device_registration_id='${deviceId}'::uuid
    )
    from public.research_device_registrations where id='${deviceId}'::uuid
  `);
  assert.equal(after, before, "Denied foreign device operation must leave device status and event history unchanged");
});

test("VDC B device manager cannot approve, suspend or reactivate VDC A devices by UUID substitution", async () => {
  const activeId = "acacacac-acac-4cac-8cac-acacacacacac";
  const suspendedId = "adadadad-adad-4dad-8dad-adadadadadad";
  const pendingId = "aeaeaeae-aeae-4eae-8eae-aeaeaeaeaeae";

  // Give the synthetic VDC B manager the relevant device-management permission
  // only in this disposable integration fixture.
  querySql(`
    insert into public.role_permissions(role_id,permission_id)
    select '99999999-9999-4999-8999-999999999999'::uuid,p.id
    from public.permissions p
    where p.permission_code='manage_research_devices'
    on conflict do nothing;

    insert into public.research_device_registrations(
      id,vdc_id,user_id,device_label,platform,key_algorithm,public_key_jwk,
      public_key_fingerprint,proof_algorithm,proof_signing_public_key_jwk,
      proof_signing_fingerprint,assurance_level,status,proof_verified_at,
      approved_by,approved_at,approval_reason
    ) values
      ('${activeId}','${vdcA}','${userA.id}','Synthetic active VDC A device','pwa',
       'ECDH-P256','{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}'::jsonb,
       repeat('a',64),'ECDSA-P256-SHA256',
       '{"kty":"EC","crv":"P-256","x":"CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC","y":"DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD"}'::jsonb,
       repeat('b',64),'browser_non_hardware','active',now(),
       '${userA.id}',now(),'Synthetic fixture approval'),
      ('${suspendedId}','${vdcA}','${userA.id}','Synthetic suspended VDC A device','pwa',
       'ECDH-P256','{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}'::jsonb,
       repeat('c',64),'ECDSA-P256-SHA256',
       '{"kty":"EC","crv":"P-256","x":"CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC","y":"DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD"}'::jsonb,
       repeat('d',64),'browser_non_hardware','suspended',now(),
       '${userA.id}',now(),'Synthetic fixture approval'),
      ('${pendingId}','${vdcA}','${userA.id}','Synthetic pending VDC A device','pwa',
       'ECDH-P256','{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}'::jsonb,
       repeat('e',64),'ECDSA-P256-SHA256',
       '{"kty":"EC","crv":"P-256","x":"CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC","y":"DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD"}'::jsonb,
       repeat('f',64),'browser_non_hardware','pending_approval',now(),null,null,null)
  `);

  const before = querySql(`
    select string_agg(id::text || ':' || status || ':' || event_count, ',' order by id)
    from (
      select d.id,d.status,
        (select count(*)::text from public.research_device_events e
         where e.device_registration_id=d.id) as event_count
      from public.research_device_registrations d
      where d.id in ('${activeId}','${suspendedId}','${pendingId}')
    ) state
  `);

  for (const [rpc, id, reason] of [
    ["research_suspend_device_registration", activeId, "Cross-VDC suspend attempt"],
    ["research_reactivate_device_registration", suspendedId, "Cross-VDC reactivate attempt"],
    ["research_approve_device_enrolment", pendingId, "Cross-VDC approval attempt"]
  ]) {
    const reasonField = rpc === "research_suspend_device_registration"
      ? "p_suspension_reason"
      : rpc === "research_reactivate_device_registration"
        ? "p_reactivation_reason"
        : "p_approval_reason";
    const denied = await rest("rpc/" + rpc, {
      token: userB.token,
      method: "POST",
      body: { p_device_registration_id: id, [reasonField]: reason }
    });
    assert.equal(denied.ok, false, "VDC B manager must not invoke " + rpc + " on a VDC A device");
  }

  const after = querySql(`
    select string_agg(id::text || ':' || status || ':' || event_count, ',' order by id)
    from (
      select d.id,d.status,
        (select count(*)::text from public.research_device_events e
         where e.device_registration_id=d.id) as event_count
      from public.research_device_registrations d
      where d.id in ('${activeId}','${suspendedId}','${pendingId}')
    ) state
  `);
  assert.equal(after, before,
    "Denied cross-VDC device transitions must not alter status or append device events");
});

test("reviewer from VDC A cannot transition a VDC B finding or append its audit history", async () => {
  const findingId = "c4c4c4c4-c4c4-44c4-84c4-c4c4c4c4c4c4";
  const before = querySql(`
    select status || ':' || (
      select count(*) from public.research_finding_events
      where finding_id='${findingId}'::uuid
    )
    from public.research_findings where id='${findingId}'::uuid
  `);
  const denied = await rest("rpc/research_start_finding_review", {
    token: userI.token,
    method: "POST",
    body: { p_finding_id: findingId }
  });
  assert.equal(denied.ok, false, "VDC A reviewer must not review a VDC B finding");
  const after = querySql(`
    select status || ':' || (
      select count(*) from public.research_finding_events
      where finding_id='${findingId}'::uuid
    )
    from public.research_findings where id='${findingId}'::uuid
  `);
  assert.equal(after, before, "Denied cross-VDC review must leave status and event history unchanged");
});

test("correct VDC paired with a foreign source or observation UUID is denied without changing the foreign tenant", async () => {
  const before = querySql(`
    select
      (select status from public.research_external_sources
       where id='9b9b9b9b-9b9b-49b9-89b9-9b9b9b9b9b9b') || '|' ||
      (select workflow_status from public.research_external_observations
       where id='8b8b8b8b-8b8b-48b8-88b8-8b8b8b8b8b8b') || '|' ||
      (select count(*)::text from public.research_external_statistics_events
       where vdc_id='${vdcB}')
  `);

  const foreignSourceAsA = await rest("rpc/research_external_transition_source", {
    token: userA.token,
    method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_source_id: "9b9b9b9b-9b9b-49b9-89b9-9b9b9b9b9b9b",
      p_new_status: "archived",
      p_reason: "Synthetic foreign-row substitution test"
    }
  });
  assert.equal(foreignSourceAsA.ok, false, "VDC A manager must not transition a VDC B source while claiming VDC A");

  const foreignObservationAsA = await rest("rpc/research_external_begin_review", {
    token: userI.token,
    method: "POST",
    body: {
      p_vdc_id: vdcA,
      p_observation_id: "8b8b8b8b-8b8b-48b8-88b8-8b8b8b8b8b8"
    }
  });
  assert.equal(foreignObservationAsA.ok, false, "VDC A reviewer must not begin review of a VDC B observation while claiming VDC A");

  const foreignSourceAsB = await rest("rpc/research_external_transition_source", {
    token: userB.token,
    method: "POST",
    body: {
      p_vdc_id: vdcB,
      p_source_id: "9a9a9a9a-9a9a-49a9-89a9-9a9a9a9a9a9a",
      p_new_status: "archived",
      p_reason: "Synthetic reverse foreign-row substitution test"
    }
  });
  assert.equal(foreignSourceAsB.ok, false, "VDC B manager must not transition a VDC A source while claiming VDC B");

  const after = querySql(`
    select
      (select status from public.research_external_sources
       where id='9b9b9b9b-9b9b-49b9-89b9-9b9b9b9b9b9b') || '|' ||
      (select workflow_status from public.research_external_observations
       where id='8b8b8b8b-8b8b-48b8-88b8-8b8b8b8b8b8b') || '|' ||
      (select count(*)::text from public.research_external_statistics_events
       where vdc_id='${vdcB}')
  `);
  assert.equal(after, before, "Denied foreign-row attempts must not change VDC B source/observation state or event count");
});
