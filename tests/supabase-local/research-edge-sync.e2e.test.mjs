import test from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { randomUUID, webcrypto } from "node:crypto";
import "fake-indexeddb/auto";
import { generateResearchDeviceKeyMaterial } from "../../research-client/device-keys.mjs";
import { enqueueResearchInterviewResponses, syncResearchOfflineBatch } from "../../research-client/sync-client.mjs";

const api = process.env.SUPABASE_URL;
const anon = process.env.SUPABASE_ANON_KEY;
const db = process.env.SUPABASE_DB_URL;
const origin = process.env.RESEARCH_SYNC_TEST_ORIGIN ?? "http://localhost:4173";
const endpoint = `${api}/functions/v1/research-device-sync`;
const password = "LocalResearchTest!2026";
const vdc = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const role = "99999999-9999-4999-8999-999999999999";
const study = "a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1";
const version = "d1d1d1d1-d1d1-41d1-81d1-d1d1d1d1d1d1";
const question = "d2d2d2d2-d2d2-42d2-82d2-d2d2d2d2d2d2";
assert.ok(api && anon && db, "Local Supabase URL, anon key and DB URL are required");

const q = v => "'" + String(v).replaceAll("'", "''") + "'";
const psql = sql => execFileSync("psql",[db,"-X","-v","ON_ERROR_STOP=1","-At","-c",sql],{encoding:"utf8"}).trim();
const headers = token => ({apikey:anon,Authorization:`Bearer ${token}`,Origin:origin,"Content-Type":"application/json"});
const post = (body,token,originValue=origin) => fetch(endpoint,{method:"POST",headers:{...headers(token),Origin:originValue},body:JSON.stringify(body)});
const hex = b => Buffer.from(b).toString("hex");
async function createAuthUser(){
 const email=`research-edge-${randomUUID()}@example.test`;
 const r=await fetch(`${api}/auth/v1/signup`,{method:"POST",headers:{apikey:anon,"Content-Type":"application/json"},body:JSON.stringify({email,password,data:{test_fixture:true,purpose:"research_edge_gateway_e2e"}})});
 const b=await r.json();
 assert.equal(r.ok,true,`Local signup failed: ${r.status} ${JSON.stringify(b)}`);
 assert.ok(b.access_token&&b.user?.id);
 return {id:b.user.id,token:b.access_token};
}
async function seed(user){
 const member=randomUUID(),assignment=randomUUID(),interview=randomUUID(),device=randomUUID(),submission=randomUUID();
 const keys=await generateResearchDeviceKeyMaterial();
 const signJwk=keys.signingPublicKeyJwk;
 const wrapJwk=keys.encryptionPublicKeyJwk;
 const signFp=keys.signingKeyFingerprint,wrapFp=keys.encryptionKeyFingerprint;
 psql(`
  insert into public.members(id,full_name,status,user_id,vdc_id) values (${q(member)},'Synthetic Edge Enumerator','approved',${q(user.id)},${q(vdc)});
  insert into public.user_accounts(id,member_id,account_status) values (${q(user.id)},${q(member)},'active');
  insert into public.member_role_assignments(id,member_id,role_id,vdc_id,is_active,start_date)
   values (${q(randomUUID())},${q(member)},${q(role)},${q(vdc)},true,current_date);
  insert into public.research_assignments(id,vdc_id,study_id,assigned_to,assigned_by,status)
   values (${q(assignment)},${q(vdc)},${q(study)},${q(user.id)},${q(user.id)},'active');
  insert into public.research_interviews(
   id,vdc_id,study_id,questionnaire_version_id,assignment_id,respondent_type,
   consent_given,consent_at,consent_method,consent_text_snapshot,status,
   enumerator_user_id,client_submission_id,revision_number
  ) values (
   ${q(interview)},${q(vdc)},${q(study)},${q(version)},${q(assignment)},'household',
   true,now(),'verbal','Synthetic consent for isolated HTTP gateway test','draft',
   ${q(user.id)},${q(submission)},1
  );
  insert into public.research_device_registrations(
   id,vdc_id,user_id,device_label,platform,key_algorithm,public_key_jwk,
   public_key_fingerprint,proof_algorithm,proof_signing_public_key_jwk,
   proof_signing_fingerprint,key_version,assurance_level,status,
   proof_verified_at,approved_by,approved_at,approval_reason
  ) values (
   ${q(device)},${q(vdc)},${q(user.id)},'Synthetic E2E browser device','pwa','ECDH-P256',
   ${q(JSON.stringify(wrapJwk))}::jsonb,${q(wrapFp)},'ECDSA-P256-SHA256',
   ${q(JSON.stringify(signJwk))}::jsonb,${q(signFp)},1,'browser_non_hardware','active',
   now(),${q(user.id)},now(),'Synthetic local Edge gateway test approval'
  );
 `);
 return {interview,device,signingPrivateKey:keys.signingPrivateKey};
}
async function sign(privateKey,messageBase64){
 const sig=await webcrypto.subtle.sign({name:"ECDSA",hash:"SHA-256"},privateKey,Buffer.from(messageBase64,"base64"));
 return Buffer.from(sig).toString("base64");
}

test("HTTP Edge gateway verifies Auth, device signature, atomic sync and replay rejection",{timeout:90000},async()=>{
 const user=await createAuthUser();
 const fixture=await seed(user);

 const badOrigin=await post({action:"challenge"},user.token,"https://attacker.example");
 assert.equal(badOrigin.status,403);
 assert.equal((await badOrigin.json()).error,"ORIGIN_NOT_ALLOWED");

 const badToken=await post({action:"challenge"},"invalid.jwt.token");
 assert.equal(badToken.status,401);
 assert.equal((await badToken.json()).error,"INVALID_AUTH_TOKEN");

 const responses=[{question_id:question,answer_status:"answered",answer_value:true}];
 const batch=randomUUID();
 const issuedResponse=await post({
  action:"challenge",vdc_id:vdc,device_registration_id:fixture.device,
  interview_id:fixture.interview,expected_revision:1,client_batch_id:batch,responses
 },user.token);
 const issued=await issuedResponse.json();
 assert.equal(issuedResponse.status,200,JSON.stringify(issued));
 assert.equal(issued.status,"challenge_issued");
 assert.ok(issued.challenge_id&&issued.nonce_base64&&issued.signing_message_base64);

 const signature=await sign(fixture.signingPrivateKey,issued.signing_message_base64);
 const acceptBody={action:"accept",challenge_id:issued.challenge_id,nonce_base64:issued.nonce_base64,signature_base64:signature,responses};
 const invalidSignatureResponse=await post({
  ...acceptBody,signature_base64:Buffer.alloc(64).toString("base64")
 },user.token);
 const invalidSignature=await invalidSignatureResponse.json();
 assert.equal(invalidSignatureResponse.status,403);
 assert.equal(invalidSignature.error,"DEVICE_SIGNATURE_INVALID");
 assert.equal(psql(`select revision_number from public.research_interviews where id=${q(fixture.interview)}`),"1",
  "An invalid device signature must not advance the interview revision");

 const acceptedResponse=await post(acceptBody,user.token);
 const accepted=await acceptedResponse.json();
 assert.equal(acceptedResponse.status,200,JSON.stringify(accepted));
 assert.equal(accepted.status,"accepted");
 assert.equal(accepted.saved_count,1);
 assert.equal(accepted.new_revision,2);

 const replayResponse=await post(acceptBody,user.token);
 const replay=await replayResponse.json();
 assert.equal(replayResponse.status,403);
 assert.equal(replay.error,"SYNC_CHALLENGE_INVALID_OR_EXPIRED");

 const retryResponse=await post({
  action:"challenge",vdc_id:vdc,device_registration_id:fixture.device,
  interview_id:fixture.interview,expected_revision:1,client_batch_id:batch,responses
 },user.token);
 const retry=await retryResponse.json();
 assert.equal(retryResponse.status,200,JSON.stringify(retry));
 assert.equal(retry.status,"already_committed");
 assert.equal(retry.saved_count,1);
 assert.equal(retry.new_revision,2);

 const nextResponses=[{question_id:question,answer_status:"answered",answer_value:false}];
 const nextBatch=randomUUID();
 const nextChallengeResponse=await post({
  action:"challenge",vdc_id:vdc,device_registration_id:fixture.device,
  interview_id:fixture.interview,expected_revision:2,client_batch_id:nextBatch,responses:nextResponses
 },user.token);
 const nextChallenge=await nextChallengeResponse.json();
 assert.equal(nextChallengeResponse.status,200,JSON.stringify(nextChallenge));
 assert.equal(nextChallenge.status,"challenge_issued");

 const tamperedResponse=await post({
  action:"accept",challenge_id:nextChallenge.challenge_id,
  nonce_base64:nextChallenge.nonce_base64,
  signature_base64:await sign(fixture.signingPrivateKey,nextChallenge.signing_message_base64),
  responses
 },user.token);
 const tampered=await tamperedResponse.json();
 assert.equal(tamperedResponse.status,403);
 assert.equal(tampered.error,"SYNC_CHALLENGE_BINDING_MISMATCH");
 assert.equal(psql(`select revision_number from public.research_interviews where id=${q(fixture.interview)}`),"2",
  "A changed payload must not be committed under an earlier challenge");

 const nextSignature=await sign(fixture.signingPrivateKey,nextChallenge.signing_message_base64);
 const nextAcceptedResponse=await post({
  action:"accept",challenge_id:nextChallenge.challenge_id,
  nonce_base64:nextChallenge.nonce_base64,signature_base64:nextSignature,responses:nextResponses
 },user.token);
 const nextAccepted=await nextAcceptedResponse.json();
 assert.equal(nextAcceptedResponse.status,200,JSON.stringify(nextAccepted));
 assert.equal(nextAccepted.status,"accepted");
 assert.equal(nextAccepted.new_revision,3);

 const state=psql(`select revision_number||':'||
  (select count(*) from public.research_responses where interview_id=${q(fixture.interview)} and question_id=${q(question)})||':'||
  (select answer_value::text from public.research_responses where interview_id=${q(fixture.interview)} and question_id=${q(question)})
  from public.research_interviews where id=${q(fixture.interview)}`);
 assert.equal(state,"3:1:false","Only the two valid signed batches may commit; replay, bad signature and payload tampering must not write");

 const dataKey=await webcrypto.subtle.generateKey({name:"AES-GCM",length:256},false,["encrypt","decrypt"]);
 const queueContext={
  vdcId:vdc,studyId:study,interviewId:fixture.interview,
  questionnaireVersionId:version,deviceRegistrationId:fixture.device,clientBatchId:randomUUID(),
  keyVersion:1,expectedRevision:3,schemaVersion:1
 };
 const queueId=await enqueueResearchInterviewResponses({
  responses:[{questionId:question,answerStatus:"answered",storageClassification:"aggregate_safe",value:true}],
  dataKey,context:queueContext
 });
 const clientSync=await syncResearchOfflineBatch({
  queueId,dataKey,signingPrivateKey:fixture.signingPrivateKey,
  accessToken:user.token,anonKey:anon,supabaseUrl:api,origin,
  fetchImpl:fetch
 });
 assert.deepEqual(clientSync,{status:"accepted",saved_count:1,new_revision:4});
 const finalState=psql(`select revision_number||':'||
  (select count(*) from public.research_responses where interview_id=${q(fixture.interview)} and question_id=${q(question)})||':'||
  (select answer_value::text from public.research_responses where interview_id=${q(fixture.interview)} and question_id=${q(question)})
  from public.research_interviews where id=${q(fixture.interview)}`);
 assert.equal(finalState,"4:1:true","The encrypted offline queue must sync through the signed HTTP gateway and commit once");
});
