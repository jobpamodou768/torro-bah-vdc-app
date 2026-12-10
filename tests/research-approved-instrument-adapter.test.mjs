import test from "node:test";
import assert from "node:assert/strict";
import {
  adaptApprovedResearchInstrument,
  ResearchInstrumentAdapterError
} from "../research-client/approved-instrument-adapter.mjs";

const approvedInstrument=()=>({
  id:"34000000-0000-4000-8000-000000000014",
  vdc_id:"20000000-0000-4000-8000-000000000002",
  study_id:"33000000-0000-4000-8000-000000000014",
  instrument_version:"1.0",
  content_digest:"a".repeat(64),
  status:"approved",
  created_by:"10000000-0000-4000-8000-000000000001",
  approved_by:"12000000-0000-4000-8000-000000000012",
  approved_at:"2026-12-10T10:00:00.000Z",
  question_schema:[
    {
      id:"water_source",label:"What is the main water source?",type:"single_choice",
      required:true,is_sensitive:false,storage_classification:"aggregate_safe",
      allow_prefer_not_to_answer:true,validation_rules:{},
      options:["Piped supply","Well","Borehole"]
    },
    {
      id:"daily_cost",label:"What is the typical daily water cost?",type:"decimal",
      required:false,is_sensitive:false,storage_classification:"protected_encrypted",
      allow_prefer_not_to_answer:true,validation_rules:{min:0,max:100000}
    },
    {
      id:"health_note",label:"Optional health-related access note",type:"text",
      required:false,is_sensitive:true,sensitivity_category:"health",
      sensitivity_reason:"Only when an approved study needs this for safe service access.",
      storage_classification:"sensitive_encrypted",allow_prefer_not_to_answer:true,
      validation_rules:{max_length:500}
    }
  ]
});

test("approved current-schema instrument adapts to the encrypted questionnaire runtime",()=>{
  const result=adaptApprovedResearchInstrument(approvedInstrument());
  assert.equal(result.instrumentId,approvedInstrument().id);
  assert.equal(result.contentDigest,"a".repeat(64));
  assert.deepEqual(result.questions.map(q=>q.responseType),["single_choice","decimal","short_text"]);
  assert.deepEqual(result.questions.map(q=>q.displayOrder),[1,2,3]);
  assert.equal(result.questions[0].options[0].optionCode,"option_1");
  assert.equal(result.questions[0].options[0].optionLabel,"Piped supply");
  assert.equal(result.questions[2].storageClassification,"sensitive_encrypted");
  assert.equal(result.questions[2].allowPreferNotToAnswer,true);
  assert.deepEqual(result.rules,[]);
  assert.equal(Object.isFrozen(result.questions),true);
});

test("draft, rejected, malformed or self-approved instruments cannot enter the runtime",()=>{
  for(const mutate of [
    item=>{item.status="draft";},
    item=>{item.status="rejected";},
    item=>{item.approved_by=item.created_by;},
    item=>{item.content_digest="not-a-digest";},
    item=>{item.approved_at="not-a-date";}
  ]){
    const item=approvedInstrument();mutate(item);
    assert.throws(()=>adaptApprovedResearchInstrument(item),ResearchInstrumentAdapterError);
  }
});

test("missing privacy metadata and unsafe sensitive-question settings are rejected",()=>{
  const missing=approvedInstrument();
  delete missing.question_schema[0].storage_classification;
  assert.throws(()=>adaptApprovedResearchInstrument(missing),error=>
    error.code==="APPROVED_INSTRUMENT_RUNTIME_VALIDATION_FAILED");

  const requiredSensitive=approvedInstrument();
  requiredSensitive.question_schema[2].required=true;
  assert.throws(()=>adaptApprovedResearchInstrument(requiredSensitive),error=>
    error.code==="APPROVED_INSTRUMENT_RUNTIME_VALIDATION_FAILED");

  const unencryptedSensitive=approvedInstrument();
  unencryptedSensitive.question_schema[2].storage_classification="protected_encrypted";
  assert.throws(()=>adaptApprovedResearchInstrument(unencryptedSensitive),error=>
    error.code==="APPROVED_INSTRUMENT_RUNTIME_VALIDATION_FAILED");
});

test("free text cannot be marked aggregate-safe and duplicate option labels are rejected",()=>{
  const freeText=approvedInstrument();
  freeText.question_schema[1].storage_classification="aggregate_safe";
  assert.throws(()=>adaptApprovedResearchInstrument(freeText),error=>
    error.code==="APPROVED_INSTRUMENT_RUNTIME_VALIDATION_FAILED");

  const duplicateOptions=approvedInstrument();
  duplicateOptions.question_schema[0].options=["Piped","piped"];
  assert.throws(()=>adaptApprovedResearchInstrument(duplicateOptions),error=>
    error.code==="APPROVED_INSTRUMENT_RUNTIME_VALIDATION_FAILED");
});
