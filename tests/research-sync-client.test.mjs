import test from "node:test";
import assert from "node:assert/strict";
import "fake-indexeddb/auto";
import { randomUUID } from "node:crypto";
import { generateResearchDeviceKeyMaterial } from "../research-client/device-keys.mjs";
import {
  createResearchDeviceSyncResponses,
  enqueueResearchInterviewResponses,
  syncResearchOfflineBatch,
  ResearchDeviceSyncError
} from "../research-client/sync-client.mjs";
import {
  loadResearchOfflineBatch,
  listResearchOfflineBatches,
  decryptResearchOfflineBatch
} from "../research-client/offline-queue.mjs";
import { decryptResearchResponseFromRpcCiphertext } from "../research-client/response-encryption.mjs";

const context = {
  vdcId: "synthetic-vdc",
  studyId: "synthetic-study",
  interviewId: "synthetic-interview",
  questionnaireVersionId: "synthetic-questionnaire-version",
  deviceRegistrationId: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
  clientBatchId: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
  keyVersion: 1,
  expectedRevision: 1,
  schemaVersion: 1
};
async function makeDataKey() {
  return crypto.subtle.generateKey({ name:"AES-GCM",length:256 },false,["encrypt","decrypt"]);
}
function jsonResponse(body,status=200) {
  return new Response(JSON.stringify(body),{status,headers:{"Content-Type":"application/json"}});
}
function baseOptions(queueId,dataKey,device,fetchImpl) {
  return {
    queueId,dataKey,
    signingPrivateKey:device.signingPrivateKey,
    accessToken:"synthetic-user-jwt",
    anonKey:"synthetic-anon-key",
    supabaseUrl:"http://127.0.0.1:54321",
    origin:"http://localhost:4173",
    fetchImpl
  };
}

test("response builder leaves only aggregate-safe answers plaintext and encrypts protected and sensitive answers", async()=>{
  const dataKey=await makeDataKey();
  const responses=await createResearchDeviceSyncResponses([
    {questionId:"q-aggregate",answerStatus:"answered",storageClassification:"aggregate_safe",value:true},
    {questionId:"q-protected",answerStatus:"answered",storageClassification:"protected_encrypted",value:"protected secret answer"},
    {questionId:"q-sensitive",answerStatus:"answered",storageClassification:"sensitive_encrypted",value:"sensitive secret answer",consentConfirmed:true,consentPurpose:"approved synthetic study",consentScope:"restricted research staff"},
    {questionId:"q-skipped",answerStatus:"prefer_not_to_answer",storageClassification:"sensitive_encrypted"}
  ],dataKey,context);
  assert.deepEqual(responses[0],{question_id:"q-aggregate",answer_status:"answered",answer_value:true});
  assert.equal(responses[1].answer_value,undefined);
  assert.equal(responses[1].ciphertext_base64.includes("protected secret answer"),false);
  assert.equal(responses[1].sensitive_consent_confirmed,false);
  assert.equal(responses[2].answer_value,undefined);
  assert.equal(responses[2].sensitive_consent_confirmed,true);
  assert.equal(responses[2].consent_purpose,"approved synthetic study");
  assert.deepEqual(responses[3],{question_id:"q-skipped",answer_status:"prefer_not_to_answer"});
  const protectedValue=await decryptResearchResponseFromRpcCiphertext(
    responses[1].ciphertext_base64,dataKey,{
      vdcId:context.vdcId,studyId:context.studyId,interviewId:context.interviewId,
      questionnaireVersionId:context.questionnaireVersionId,questionId:"q-protected",
      storageClassification:"protected_encrypted",keyVersion:1
    }
  );
  assert.equal(protectedValue,"protected secret answer");
});

test("response builder rejects missing consent, duplicate questions and client metadata injection",async()=>{
  const dataKey=await makeDataKey();
  await assert.rejects(createResearchDeviceSyncResponses([
    {questionId:"q1",answerStatus:"answered",storageClassification:"sensitive_encrypted",value:"private"}
  ],dataKey,context),/SENSITIVE_RESPONSE_CONSENT_REQUIRED/);
  await assert.rejects(createResearchDeviceSyncResponses([
    {questionId:"q1",answerStatus:"answered",storageClassification:"aggregate_safe",value:true},
    {questionId:"q1",answerStatus:"answered",storageClassification:"aggregate_safe",value:false}
  ],dataKey,context),/INVALID_RESEARCH_SYNC_RESPONSE_INPUT/);
  await assert.rejects(createResearchDeviceSyncResponses([
    {questionId:"q1",answerStatus:"answered",storageClassification:"aggregate_safe",value:true,actor_user_id:"spoof"}
  ],dataKey,context),/INVALID_RESEARCH_SYNC_RESPONSE_INPUT/);
  await assert.rejects(createResearchDeviceSyncResponses([
    {questionId:"q1",answerStatus:"answered",storageClassification:"aggregate_safe"}
  ],dataKey,context),/ANSWERED_RESEARCH_RESPONSE_VALUE_REQUIRED/);
  await assert.rejects(createResearchDeviceSyncResponses([
    {questionId:"q1",answerStatus:"answered",storageClassification:"aggregate_safe",value:undefined}
  ],dataKey,context),/ANSWERED_RESEARCH_RESPONSE_VALUE_REQUIRED/);
});

test("offline queue sync obtains challenge, signs, accepts and deletes only the committed batch",async()=>{
  const dataKey=await makeDataKey();
  const device=await generateResearchDeviceKeyMaterial();
  const batchContext={...context,clientBatchId:randomUUID()};
  const queueId=await enqueueResearchInterviewResponses({
    responses:[{questionId:"q-protected",answerStatus:"answered",storageClassification:"protected_encrypted",value:"never send plaintext"}],
    dataKey,context:batchContext
  });
  const local=await loadResearchOfflineBatch(queueId);
  assert.equal(local.payload,undefined);
  assert.equal(local.ciphertext.includes("never send plaintext"),false);

  const calls=[];
  const fetchImpl=async(url,options)=>{
    const body=JSON.parse(options.body);
    calls.push({url,headers:options.headers,body});
    if(calls.length===1)return jsonResponse({
      status:"challenge_issued",
      challenge_id:"cccccccc-cccc-4ccc-8ccc-cccccccccccc",
      nonce_base64:Buffer.alloc(32,7).toString("base64"),
      signing_message_base64:Buffer.from("synthetic domain-separated sync signing message").toString("base64")
    });
    return jsonResponse({status:"accepted",saved_count:1,new_revision:2});
  };
  const result=await syncResearchOfflineBatch(baseOptions(queueId,dataKey,device,fetchImpl));
  assert.deepEqual(result,{status:"accepted",saved_count:1,new_revision:2});
  assert.equal(calls.length,2);
  assert.equal(calls[0].body.action,"challenge");
  assert.equal(calls[0].body.responses[0].answer_value,undefined);
  assert.equal(calls[0].body.responses[0].ciphertext_base64.includes("never send plaintext"),false);
  assert.equal(calls[1].body.action,"accept");
  assert.match(calls[1].body.signature_base64,/^[A-Za-z0-9_-]+$/);
  assert.equal(await loadResearchOfflineBatch(queueId),null);
  assert.deepEqual(await listResearchOfflineBatches({
    vdcId:context.vdcId,studyId:context.studyId,interviewId:context.interviewId,
    deviceRegistrationId:context.deviceRegistrationId
  }),[]);
});

test("lost response retry recognises server-side exact commit without resending a signature",async()=>{
  const dataKey=await makeDataKey();
  const device=await generateResearchDeviceKeyMaterial();
  const batchContext={...context,clientBatchId:randomUUID()};
  const queueId=await enqueueResearchInterviewResponses({
    responses:[{questionId:"q1",answerStatus:"answered",storageClassification:"aggregate_safe",value:5}],
    dataKey,context:batchContext
  });
  let calls=0;
  const fetchImpl=async()=>{calls++;return jsonResponse({status:"already_committed",saved_count:1,new_revision:2});};
  const result=await syncResearchOfflineBatch(baseOptions(queueId,dataKey,device,fetchImpl));
  assert.deepEqual(result,{status:"already_committed",saved_count:1,new_revision:2});
  assert.equal(calls,1);
  assert.equal(await loadResearchOfflineBatch(queueId),null);
});

test("failed HTTP sync keeps only the encrypted batch and marks it failed for retry",async()=>{
  const dataKey=await makeDataKey();
  const device=await generateResearchDeviceKeyMaterial();
  const batchContext={...context,clientBatchId:randomUUID()};
  const queueId=await enqueueResearchInterviewResponses({
    responses:[{questionId:"q1",answerStatus:"answered",storageClassification:"aggregate_safe",value:5}],
    dataKey,context:batchContext
  });
  const fetchImpl=async()=>jsonResponse({error:"ACTIVE_APPROVED_DEVICE_REQUIRED"},403);
  await assert.rejects(syncResearchOfflineBatch(baseOptions(queueId,dataKey,device,fetchImpl)),error=>{
    assert.ok(error instanceof ResearchDeviceSyncError);
    assert.equal(error.code,"ACTIVE_APPROVED_DEVICE_REQUIRED");
    assert.equal(error.status,403);
    return true;
  });
  const retained=await loadResearchOfflineBatch(queueId);
  assert.equal(retained.status,"failed");
  assert.equal(retained.payload,undefined);
  assert.equal(retained.answer_value,undefined);
});
