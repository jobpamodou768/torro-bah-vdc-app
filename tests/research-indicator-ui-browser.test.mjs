import test from "node:test";
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { extname, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright";

const previewRoot = resolve(fileURLToPath(new URL("../preview/", import.meta.url)));
const mime = { ".html":"text/html; charset=utf-8", ".js":"text/javascript; charset=utf-8", ".css":"text/css; charset=utf-8" };
const supabaseStub = `
window.supabase = {
 createClient: () => ({
  auth: {
   getSession: async()=>({data:{session:null},error:null}),
   onAuthStateChange:()=>({data:{subscription:{unsubscribe(){}}}}),
   signOut:async()=>({error:null})
  },
  rpc:(name,params)=>{
   let signal=null;
   const request=(async()=>{
   (window.__indicatorRpcCalls ||= []).push({name,params});
   if(name==="get_my_vdc_permissions"&&window.__indicatorPermissionDelays?.[params?.target_vdc_id]) {
    await window.__indicatorPermissionDelays[params.target_vdc_id];
   }
   if(window.__indicatorRpcDelays?.[name]) await window.__indicatorRpcDelays[name];
   if(signal?.aborted) throw new Error("synthetic RPC aborted");
   if(window.__indicatorRpcThrows?.[name]) throw new Error(window.__indicatorRpcThrows[name]);
   if(window.__indicatorRpcErrors?.[name]) return {data:null,error:{message:window.__indicatorRpcErrors[name]}};
   if(name==="get_my_vdc_permissions") return {data:window.__indicatorPermissions||[],error:null};
   if(name==="research_list_studies") return {data:[],error:null};
   if(name==="research_indicator_create_draft") {
    (window.__indicatorDefinitions ||= []).push({id:"synthetic-indicator-definition",indicator_code:params.p_indicator_code,created_by:"synthetic-indicator-author",created_at:"2026-12-10T00:00:00Z"});
    (window.__indicatorVersions ||= []).push({id:"synthetic-indicator-version",vdc_id:params.p_vdc_id,indicator_id:"synthetic-indicator-definition",version_no:1,title:params.p_title,domain_code:params.p_domain_code,definition_text:params.p_definition_text,unit_code:params.p_unit_code,numerator_definition:params.p_numerator_definition,denominator_definition:params.p_denominator_definition,population_definition:params.p_population_definition,reference_period:params.p_reference_period,geography_level:params.p_geography_level,status:"draft",quality_rules:params.p_quality_rules,created_by:"synthetic-indicator-author"});
    return {data:"synthetic-indicator-version",error:null};
   }
   if(name==="research_indicator_update_draft") {
    const v=(window.__indicatorVersions||[]).find(x=>x.id===params.p_version_id);
    if(v)Object.assign(v,{title:params.p_title,domain_code:params.p_domain_code,definition_text:params.p_definition_text,unit_code:params.p_unit_code,numerator_definition:params.p_numerator_definition,denominator_definition:params.p_denominator_definition,population_definition:params.p_population_definition,reference_period:params.p_reference_period,geography_level:params.p_geography_level,disaggregation_schema:params.p_disaggregation_schema,missing_value_rules:params.p_missing_value_rules,quality_rules:params.p_quality_rules,disclosure_rules:params.p_disclosure_rules,methodology_ref:params.p_methodology_ref,formula_spec:params.p_formula_spec});
    (window.__indicatorEvents ||= []).unshift({id:"event-edit",indicator_id:"synthetic-indicator-definition",indicator_version_id:params.p_version_id,actor_user_id:"synthetic-indicator-author",event_type:"version_updated",event_data:{},occurred_at:"2026-12-10T01:00:00Z"});
    return {data:params.p_version_id,error:null};
   }
   if(name==="research_indicator_bind_source") {
    (window.__indicatorSources ||= []).push({id:"source-"+window.__indicatorSources.length,vdc_id:params.p_vdc_id,indicator_version_id:params.p_version_id,instrument_id:params.p_instrument_id,study_id:params.p_study_id,instrument_version:params.p_instrument_version,instrument_digest:params.p_instrument_digest,question_id:params.p_question_id,source_role:params.p_source_role});
    return {data:"synthetic-source-binding",error:null};
   }
   if(name==="research_indicator_unbind_source") {
    const idx=(window.__indicatorSources||[]).findIndex(x=>x.id===params.p_source_binding_id);
    if(idx>=0)window.__indicatorSources.splice(idx,1);
    (window.__indicatorEvents ||= []).unshift({id:"event-unbind",indicator_id:"synthetic-indicator-definition",indicator_version_id:"synthetic-indicator-version",actor_user_id:"synthetic-indicator-author",event_type:"source_unbound",event_data:{},occurred_at:"2026-12-10T01:01:00Z"});
    return {data:params.p_source_binding_id,error:null};
   }
   if(name==="research_indicator_validate_draft") {
    const result=window.__indicatorValidationResult||{valid:true,status:"pass",blocking_count:0,warning_count:0,candidate_digest:"b".repeat(64),findings:[]};
    const runId="validation-run-"+(window.__indicatorValidationRuns||[]).length;
    const run={id:runId,vdc_id:params.p_vdc_id,indicator_id:"synthetic-indicator-definition",indicator_version_id:params.p_version_id,actor_user_id:"synthetic-indicator-author",candidate_digest:result.candidate_digest||"c".repeat(64),validator_version:"metadata-v1",rule_set_version:"metadata-rules-v1",rule_set_digest:"d".repeat(64),status:result.valid?"passed":"blocked",blocking_count:result.blocking_count,warning_count:result.warning_count,findings:result.findings,created_at:new Date(Date.now()+window.__indicatorValidationRuns.length).toISOString()};
    (window.__indicatorValidationRuns ||= []).unshift(run);
    (window.__indicatorEvents ||= []).unshift({id:"event-validation-"+runId,indicator_id:"synthetic-indicator-definition",indicator_version_id:params.p_version_id,actor_user_id:"synthetic-indicator-author",event_type:"version_validated",event_data:{validation_run_id:runId,status:run.status},validation_run_id:runId,occurred_at:run.created_at});
    return {data:{...result,validation_run_id:runId,rule_set_version:"metadata-rules-v1",rule_set_digest:"d".repeat(64)},error:null};
   }
   if(name==="research_indicator_submit") {
    const v=(window.__indicatorVersions||[]).find(x=>x.id===params.p_version_id);if(v)v.status="submitted";return {data:params.p_version_id,error:null};
   }
   if(name==="research_indicator_decide") {
    const v=(window.__indicatorVersions||[]).find(x=>x.id===params.p_version_id);if(v)v.status=params.p_decision==="approve"?"approved":"rejected";return {data:params.p_version_id,error:null};
   }
   return {data:null,error:null};
   })();
   request.abortSignal = nextSignal => {
    signal=nextSignal;
    (window.__indicatorAbortBindings ||= []).push({name,signal});
    return request;
   };
   return request;
  },
  from:(table)=>{
   const q={
    select(){return this;},eq(key,value){if(key==="vdc_id")this.vdcId=value;return this;},order(){return this;},in(){return this;},limit(){return this;},abortSignal(signal){this.signal=signal;return this;},
    then(resolve,reject){
     const query=this;
     const rows=table==="research_indicator_definitions"?(window.__indicatorDefinitions||[])
      :table==="research_indicator_versions"?(window.__indicatorVersions||[])
      :table==="research_indicator_source_bindings"?(window.__indicatorSources||[])
      :table==="research_instruments"?(window.__indicatorInstruments||[])
      :table==="research_indicator_events"?(window.__indicatorEvents||[])
      :table==="research_indicator_validation_runs"?(window.__indicatorValidationRuns||[])
      :[];
     (window.__indicatorReadCalls ||= []).push({table,vdcId:this.vdcId||null});
     const delay=table==="research_indicator_definitions"?window.__indicatorReadDelays?.[this.vdcId]:null;
     return (async()=>{
      if(delay)await delay;
      if(query.signal?.aborted)throw new Error("synthetic read aborted");
      if(window.__indicatorReadThrows?.[table])throw new Error(window.__indicatorReadThrows[table]);
      return {data:rows,error:null};
     })().then(resolve,reject);
    }
   };
   return q;
  }
 })
};
`;

test("Indicator catalogue is permission-gated and can submit a draft through the secured RPC", {timeout:60000}, async()=>{
 const server=createServer(async(req,res)=>{
  try{
   const pathname=decodeURIComponent(new URL(req.url,"http://127.0.0.1").pathname);
   const relative=pathname==="/"?"index.html":pathname.replace(/^\/+/, "");
   const target=resolve(previewRoot,relative);
   if(target!==previewRoot&&!target.startsWith(previewRoot+sep)){res.writeHead(403);res.end("Forbidden");return;}
   const body=await readFile(target);
   res.writeHead(200,{"Content-Type":mime[extname(target)]||"application/octet-stream"});
   res.end(body);
  }catch{res.writeHead(404);res.end("Not found");}
 });
 await new Promise(resolveListen=>server.listen(4174,"127.0.0.1",resolveListen));
 let browser;
 const pageErrors=[];
 try{
  browser=await chromium.launch({headless:true,args:["--no-sandbox"]});
  const page=await browser.newPage();
  page.on("pageerror",e=>pageErrors.push(e.message));
  await page.route("https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.120.0",route=>
   route.fulfill({status:200,contentType:"application/javascript",body:supabaseStub})
  );
  await page.addInitScript(()=>Object.defineProperty(navigator,"serviceWorker",{configurable:true,value:{register:async()=>({})}}));
  await page.goto("http://127.0.0.1:4174/index.html",{waitUntil:"domcontentloaded"});
  await page.waitForSelector("#loginScreen");
  await page.evaluate(async()=>{
   window.__indicatorPermissions=[
    {permission_code:"create_research_projects"},
    {permission_code:"manage_research_indicators"},
    {permission_code:"audit_research_history"}
   ];
   window.__indicatorRpcCalls=[];
   window.__indicatorDefinitions=[];
   window.__indicatorVersions=[];
   window.__indicatorSources=[];
   window.__indicatorEvents=[];
   window.__indicatorValidationRuns=[];
   window.__indicatorInstruments=[{id:"synthetic-approved-instrument",study_id:"synthetic-approved-study",instrument_code:"WATER-01",instrument_version:"1.0",title:"Approved water questionnaire",content_digest:"a".repeat(64),question_schema:[{id:"water_reliability",label:"Is water reliably available?",type:"boolean",required:true}]}];
   await window.initializeResearchModule({
    user:{id:"synthetic-indicator-author"},vdcId:"synthetic-vdc",
    roleCodes:["secretary_general"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   });
   document.getElementById("loginScreen").hidden=true;
   document.getElementById("appShell").hidden=false;
  });
  await page.locator("#researchTab").evaluate(el=>{el.closest("details").open=true;});
  await page.locator("#researchTab").click();
  await page.locator('[data-research-page="indicators"]').click();
  assert.equal(await page.locator('[data-research-panel="indicators"]').isVisible(),true);
  assert.equal(await page.locator("#researchIndicatorCreateForm").isVisible(),true);
  await page.locator('#researchIndicatorCreateForm [name="indicator_code"]').fill("WATER_ACCESS");
  await page.locator('#researchIndicatorCreateForm [name="title"]').fill("Households with reliable water");
  await page.locator('#researchIndicatorCreateForm [name="domain_code"]').fill("water");
  await page.locator('#researchIndicatorCreateForm [name="definition_text"]').fill("Share of households reporting reliable access to their primary water source.");
  await page.locator('#researchIndicatorCreateForm [name="unit_code"]').fill("percent");
  await page.locator('#researchIndicatorCreateForm [name="numerator_definition"]').fill("Households reporting reliable water access.");
  await page.locator('#researchIndicatorCreateForm [name="denominator_definition"]').fill("Households with a valid response.");
  await page.locator('#researchIndicatorCreateForm [name="population_definition"]').fill("Households in the VDC covered by the approved study.");
  await page.locator('#researchIndicatorCreateForm [name="reference_period"]').fill("annual");
  await page.locator('#researchIndicatorCreateForm [name="disaggregation_schema"]').fill('["sex"]');
  await page.locator('#researchIndicatorCreateForm [name="missing_value_rules"]').fill('{"missing":"exclude","refused":"exclude","not_applicable":"exclude"}');
  await page.locator('#researchIndicatorCreateForm [name="quality_rules"]').fill('{"policy_version":"research-quality-v1","minimum_valid_denominator":10,"maximum_missing_rate":0.1,"maximum_invalid_rate":0.02,"minimum_valid_count":10}');
  const disclosureField=page.locator('#researchIndicatorCreateForm [name="disclosure_rules"]');
  const defaultDisclosure=JSON.parse(await disclosureField.inputValue());
  assert.equal(defaultDisclosure.small_cell_suppression,true);
  assert.equal(defaultDisclosure.minimum_cell_size,5);
  await disclosureField.fill('{"small_cell_suppression":true,"minimum_cell_size":5}');
  await page.locator('#researchIndicatorCreateForm [name="formula_spec"]').fill('{"operation":"ratio","scale":100}');
  page.on("dialog",dialog=>dialog.accept());
  await page.locator("#researchIndicatorCreateForm button[type=submit]").click();
  await page.waitForTimeout(500);
  const createReceipt=await page.locator("#researchIndicatorsStatus").innerText();
  assert.match(createReceipt,/Success: indicator draft created/, "unexpected draft creation receipt: "+createReceipt+"; page errors: "+pageErrors.join(" | "));
  await page.getByRole("button",{name:"Edit draft details"}).click();
  await page.locator('#researchIndicatorCreateForm [name="title"]').fill("Households with reliable water — revised");
  await page.locator("#researchIndicatorCreateForm button[type=submit]").click();
  await page.getByText(/Success: draft changes saved/).waitFor();
  const updateCall=await page.evaluate(()=>window.__indicatorRpcCalls.find(x=>x.name==="research_indicator_update_draft"));
  assert.equal(updateCall.params.p_version_id,"synthetic-indicator-version");
  assert.equal(updateCall.params.p_title,"Households with reliable water — revised");
  assert.equal(await page.locator("#researchIndicatorAuditSection").isVisible(),true);
  await page.getByText("version updated").waitFor();
  const calls=await page.evaluate(()=>window.__indicatorRpcCalls);
  const create=calls.find(x=>x.name==="research_indicator_create_draft");
  assert.ok(create,"draft creation must call the permission-gated database RPC");
  assert.deepEqual(create.params.p_disclosure_rules,{small_cell_suppression:true,minimum_cell_size:5});
  assert.equal(create.params.p_vdc_id,"synthetic-vdc");
  assert.equal(create.params.p_indicator_code,"WATER_ACCESS");
  assert.deepEqual(create.params.p_disaggregation_schema,["sex"]);
  assert.deepEqual(create.params.p_missing_value_rules,{missing:"exclude",refused:"exclude",not_applicable:"exclude"});
  assert.deepEqual(create.params.p_formula_spec,{operation:"ratio",scale:100});

  await page.locator('#researchIndicatorBindingForm [name="indicator_version_id"]').selectOption("synthetic-indicator-version");
  await page.locator('#researchIndicatorBindingForm [name="instrument_id"]').selectOption("synthetic-approved-instrument");
  await page.locator('#researchIndicatorBindingForm [name="question_id"]').fill("water_reliability");
  await page.locator('#researchIndicatorBindingForm [name="source_role"]').selectOption("numerator");
  await page.locator("#researchIndicatorBindingForm button[type=submit]").click();
  await page.getByText(/Success: exact approved questionnaire question bound/).waitFor();
  await page.getByRole("button",{name:"Remove binding"}).first().click();
  await page.getByText(/Success: source binding removed/).waitFor();
  await page.getByText("source unbound").waitFor();
  const unbindCall=await page.evaluate(()=>window.__indicatorRpcCalls.find(x=>x.name==="research_indicator_unbind_source"));
  assert.equal(unbindCall.params.p_source_binding_id,"source-0");
  await page.locator('#researchIndicatorBindingForm [name="indicator_version_id"]').selectOption("synthetic-indicator-version");
  await page.locator('#researchIndicatorBindingForm [name="question_id"]').fill("water_reliability");
  await page.locator('#researchIndicatorBindingForm [name="source_role"]').selectOption("numerator");
  await page.locator("#researchIndicatorBindingForm button[type=submit]").click();
  await page.waitForTimeout(500);
  const reboundState=await page.evaluate(()=>({sources:window.__indicatorSources,calls:window.__indicatorRpcCalls.filter(x=>x.name==="research_indicator_bind_source")}));
  assert.equal(reboundState.sources.length,1,"source rebind did not complete: "+JSON.stringify(reboundState)+"; receipt: "+await page.locator("#researchIndicatorsStatus").innerText());
  await page.locator('#researchIndicatorBindingForm [name="indicator_version_id"]').selectOption("synthetic-indicator-version");
  await page.locator('#researchIndicatorBindingForm [name="question_id"]').fill("water_reliability");
  await page.locator('#researchIndicatorBindingForm [name="source_role"]').selectOption("denominator");
  await page.locator("#researchIndicatorBindingForm button[type=submit]").click();
  await page.waitForFunction(()=>window.__indicatorSources?.length===2);
  await page.getByRole("button",{name:"Submit for independent review"}).waitFor();
  const boundSources=await page.evaluate(()=>window.__indicatorSources);
  assert.deepEqual(boundSources.map(x=>x.source_role),["numerator","denominator"]);
  assert.ok(boundSources.every(x=>x.indicator_version_id==="synthetic-indicator-version"));
  await page.evaluate(()=>{window.__indicatorValidationResult={valid:false,status:"blocked",blocking_count:13,warning_count:0,findings:[{"code":"formula_operation_unsupported","severity":"block","message":"Unsupported formula operation."},{"code":"ratio_denominator_missing","severity":"block","message":"ratio denominator missing"},{"code":"missing_states_not_distinct","severity":"block","message":"missing states not distinct"},{"code":"quality_rules_missing","severity":"block","message":"quality rules missing"},{"code":"small_cell_suppression_missing","severity":"block","message":"small cell suppression missing"},{"code":"small_cell_threshold_invalid","severity":"block","message":"minimum cell size must be at least five"},{"code":"disaggregation_identifier_invalid","severity":"block","message":"disaggregation identifier invalid"},{"code":"disaggregation_identifier_duplicated","severity":"block","message":"disaggregation identifier duplicated"},{"code":"numerator_source_missing","severity":"block","message":"numerator source missing"},{"code":"denominator_source_missing","severity":"block","message":"denominator source missing"},{"code":"source_binding_missing","severity":"block","message":"source binding missing"},{"code":"source_lineage_invalid","severity":"block","message":"source lineage invalid"},{"code":"future_rule_not_yet_classified","severity":"block","message":"future rule not yet classified"}]};});
  await page.getByRole("button",{name:"Run metadata quality checks"}).click();
  await page.getByText(/Blocked: correct the following metadata issues/).waitFor();
  await page.getByText("Unsupported formula operation.").waitFor();
  await page.evaluate(()=>{window.__indicatorValidationResult={valid:true,status:"pass",blocking_count:0,warning_count:0,candidate_digest:"b".repeat(64),findings:[]};});
  await page.getByRole("button",{name:"Run metadata quality checks"}).click();
  await page.getByText(/Passed: metadata checks completed/).waitFor();
  const validationsBeforePolicyGuard=await page.evaluate(()=>window.__indicatorRpcCalls.filter(x=>x.name==="research_indicator_validate_draft").length);
  await page.evaluate(()=>{
   const version=window.__indicatorVersions.find(x=>x.id==="synthetic-indicator-version");
   version.quality_rules={policy_version:"research-quality-v0",minimum_valid_denominator:10,maximum_missing_rate:0.1,maximum_invalid_rate:0.02,minimum_valid_count:10};
  });
  await page.getByRole("button",{name:"Submit for independent review"}).click();
  await page.getByText(/Submission blocked: Unsupported quality policy version/).waitFor();
  const validationsAfterPolicyGuard=await page.evaluate(()=>window.__indicatorRpcCalls.filter(x=>x.name==="research_indicator_validate_draft").length);
  assert.equal(validationsAfterPolicyGuard,validationsBeforePolicyGuard,"invalid quality policy must be blocked before metadata RPC");
  await page.evaluate(()=>{
   const version=window.__indicatorVersions.find(x=>x.id==="synthetic-indicator-version");
   version.quality_rules={policy_version:"research-quality-v1",minimum_valid_denominator:10,maximum_missing_rate:0.1,maximum_invalid_rate:0.02,minimum_valid_count:10};
   window.__indicatorValidationResult={valid:false,status:"blocked",blocking_count:1,warning_count:0,findings:[{code:"formula_operation_unsupported",severity:"block",message:"Unsupported formula operation."}]};
  });
  await page.getByRole("button",{name:"Submit for independent review"}).click();
  await page.getByText(/Submission blocked by metadata validation: Unsupported formula operation/).waitFor();
  const blockedSubmit=await page.evaluate(()=>window.__indicatorRpcCalls.some(x=>x.name==="research_indicator_submit"));
  assert.equal(blockedSubmit,false,"a blocking metadata finding must prevent submission");
  await page.evaluate(()=>{window.__indicatorValidationResult={valid:true,status:"pass",blocking_count:0,warning_count:0,candidate_digest:"b".repeat(64),findings:[]};});
  await page.getByRole("button",{name:"Submit for independent review"}).click();
  await page.waitForTimeout(250);
  const submissionReceipt=await page.locator("#researchIndicatorsStatus").innerText();
  assert.match(submissionReceipt,/Success: metadata validation passed; indicator version submitted/, "unexpected submission receipt: "+submissionReceipt);
  await page.getByText(/Metadata quality overview/).waitFor();
  await page.getByText(/Validation attempts:/).waitFor();
  await page.getByText(/Passed:/).waitFor();
  await page.getByText("Most frequent recorded metadata findings").waitFor();
  await page.getByText(/formula_operation_unsupported · [1-9][0-9]* occurrence/).waitFor();
  await page.getByText("Findings by quality dimension").waitFor();
  for(const dimension of ["methodology","missingness","validity","disclosure","disaggregation","source lineage","unclassified"]){
    await page.getByText(new RegExp(dimension+" · [1-9][0-9]* occurrence")).waitFor();
  }
  const expectedRuleDimensions={
    methodology:["formula_operation_unsupported","ratio_denominator_missing"],
    missingness:["missing_states_not_distinct"],
    validity:["quality_rules_missing"],
    disclosure:["small_cell_suppression_missing","small_cell_threshold_invalid"],
    disaggregation:["disaggregation_identifier_invalid","disaggregation_identifier_duplicated"],
    "source lineage":["numerator_source_missing","denominator_source_missing","source_binding_missing","source_lineage_invalid"],
    unclassified:["future_rule_not_yet_classified"]
  };
  for(const [dimension,codes] of Object.entries(expectedRuleDimensions)){
    for(const code of codes){
      await page.getByText(new RegExp(dimension+".*rules:.*"+code)).waitFor();
    }
  }
  await page.getByText(/Finding counts are occurrences, not unique indicators/).waitFor();
  await page.getByText(/Based on the latest .* accessible validation runs/).waitFor();
  await page.getByText(/Metadata validation history/).waitFor();
  await page.getByText(/blocked ·/).first().waitFor();
  await page.getByText(/passed ·/).first().waitFor();
  const blockedValidationDetails=page.locator("#researchIndicatorList details").filter({hasText:"blocked"}).first();
  await blockedValidationDetails.locator("summary").click();
  await blockedValidationDetails.getByText(/Unsupported formula operation\./).waitFor();
  const validationCall=await page.evaluate(()=>window.__indicatorRpcCalls.find(x=>x.name==="research_indicator_validate_draft"));
  assert.equal(validationCall.params.p_vdc_id,"synthetic-vdc");
  assert.equal(validationCall.params.p_version_id,"synthetic-indicator-version");
  const submitCall=await page.evaluate(()=>window.__indicatorRpcCalls.find(x=>x.name==="research_indicator_submit"));
  assert.equal(submitCall.params.p_version_id,"synthetic-indicator-version");
  const rpcOrder=await page.evaluate(()=>window.__indicatorRpcCalls.map(x=>x.name));
  assert.ok(rpcOrder.indexOf("research_indicator_validate_draft")<rpcOrder.indexOf("research_indicator_submit"),"validation must run before submission");

  await page.evaluate(async()=>{
   window.__indicatorPermissions=[{permission_code:"review_research_indicators"}];
   await window.initializeResearchModule({
    user:{id:"synthetic-independent-reviewer"},vdcId:"synthetic-vdc",
    roleCodes:["chairperson"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   });
  });
  await page.locator('[data-research-page="indicators"]').click();
  assert.equal(await page.locator("#researchIndicatorCreateForm").isHidden(),true);
  await page.getByRole("button",{name:"Run metadata quality checks"}).click();
  await page.getByText(/Passed: metadata checks completed/).waitFor();
  await page.getByRole("button",{name:"Approve version"}).click();
  await page.getByText(/Success: indicator version approved/).waitFor();
  await page.evaluate(async()=>{
   window.__indicatorPermissions=[{permission_code:"audit_research_history"}];
   await window.initializeResearchModule({
    user:{id:"synthetic-indicator-auditor"},vdcId:"synthetic-vdc",
    roleCodes:["auditor"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   });
  });
  await page.locator('[data-research-page="indicators"]').click();
  assert.equal(await page.locator("#researchIndicatorCreateForm").isHidden(),true);
  assert.equal(await page.locator("#researchIndicatorAuditSection").isVisible(),true);
  await page.getByText(/Metadata validation history/).waitFor();
  assert.equal(await page.getByRole("button",{name:"Run metadata quality checks"}).count(),0);
  assert.equal(await page.getByRole("button",{name:"Approve version"}).count(),0);
  const decisionCall=await page.evaluate(()=>window.__indicatorRpcCalls.find(x=>x.name==="research_indicator_decide"));
  assert.equal(decisionCall.params.p_decision,"approve");

  // Rapid repeated clicks must not submit the same draft twice.
  await page.evaluate(async()=>{
   window.__indicatorPermissions=[{permission_code:"manage_research_indicators"}];
   await window.initializeResearchModule({
    user:{id:"synthetic-indicator-author"},vdcId:"synthetic-vdc",
    roleCodes:["secretary_general"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   });
  });
  await page.locator('[data-research-page="indicators"]').click();
  await page.locator('#researchIndicatorCreateForm [name="indicator_code"]').fill("DUPLICATE_SUBMIT_TEST");
  await page.locator('#researchIndicatorCreateForm [name="title"]').fill("Duplicate submission protection");
  await page.locator('#researchIndicatorCreateForm [name="domain_code"]').fill("water");
  await page.locator('#researchIndicatorCreateForm [name="definition_text"]').fill("Synthetic duplicate submission test.");
  await page.locator('#researchIndicatorCreateForm [name="unit_code"]').fill("percent");
  await page.locator('#researchIndicatorCreateForm [name="numerator_definition"]').fill("Synthetic numerator.");
  await page.locator('#researchIndicatorCreateForm [name="population_definition"]').fill("Synthetic population.");
  await page.locator('#researchIndicatorCreateForm [name="reference_period"]').fill("annual");
  const duplicateButton=page.locator("#researchIndicatorCreateForm button[type=submit]");
  await duplicateButton.dblclick({delay:5});
  await page.getByText(/Success: indicator draft created/).waitFor();
  const duplicateCalls=await page.evaluate(()=>window.__indicatorRpcCalls.filter(x=>x.name==="research_indicator_create_draft"&&x.params.p_indicator_code==="DUPLICATE_SUBMIT_TEST").length);
  assert.equal(duplicateCalls,1,"rapid repeated submission must create only one draft");

  // Exercise a real UI error path: a denied backend write must never display
  // a success receipt or fabricate a saved indicator record.
  await page.evaluate(async()=>{
   window.__indicatorPermissions=[{permission_code:"manage_research_indicators"}];
   window.__indicatorRpcErrors={research_indicator_create_draft:"permission denied"};
   await window.initializeResearchModule({
    user:{id:"synthetic-indicator-author"},vdcId:"synthetic-vdc",
    roleCodes:["secretary_general"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   });
  });
  await page.locator('[data-research-page="indicators"]').click();
  await page.locator('#researchIndicatorCreateForm [name="indicator_code"]').fill("FAILED_WRITE_TEST");
  await page.locator('#researchIndicatorCreateForm [name="title"]').fill("Must not be saved");
  await page.locator('#researchIndicatorCreateForm [name="domain_code"]').fill("water");
  await page.locator('#researchIndicatorCreateForm [name="definition_text"]').fill("Synthetic failure-path test definition.");
  await page.locator('#researchIndicatorCreateForm [name="unit_code"]').fill("percent");
  await page.locator('#researchIndicatorCreateForm [name="numerator_definition"]').fill("Synthetic numerator.");
  await page.locator('#researchIndicatorCreateForm [name="population_definition"]').fill("Synthetic population.");
  await page.locator('#researchIndicatorCreateForm [name="reference_period"]').fill("annual");
  await page.locator("#researchIndicatorCreateForm button[type=submit]").click();
  await page.getByText(/Draft was not created\. Check the code, definition fields and your VDC permission\./).waitFor();
  assert.equal(await page.locator("#researchIndicatorCreateForm").isVisible(),true);
  const failedWrite=await page.evaluate(()=>({
   count:window.__indicatorDefinitions.length,
   success:document.getElementById("researchIndicatorsStatus").textContent.includes("Success: indicator draft created")
  }));
  assert.equal(failedWrite.count,2,"a denied create RPC must not add a local indicator definition");
  assert.equal(failedWrite.success,false,"a denied create RPC must not show a success receipt");

  // A rejected fetch/RPC promise must also produce a recoverable error receipt.
  await page.evaluate(async()=>{
   window.__indicatorRpcErrors={};
   window.__indicatorRpcThrows={research_indicator_create_draft:"synthetic network interruption"};
   await window.initializeResearchModule({
    user:{id:"synthetic-indicator-author"},vdcId:"synthetic-vdc",
    roleCodes:["secretary_general"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   });
  });
  await page.locator('[data-research-page="indicators"]').click();
  await page.locator('#researchIndicatorCreateForm [name="indicator_code"]').fill("FAILED_NETWORK_TEST");
  await page.locator('#researchIndicatorCreateForm [name="title"]').fill("Network failure must not save");
  await page.locator('#researchIndicatorCreateForm [name="domain_code"]').fill("water");
  await page.locator('#researchIndicatorCreateForm [name="definition_text"]').fill("Synthetic network failure definition.");
  await page.locator('#researchIndicatorCreateForm [name="unit_code"]').fill("percent");
  await page.locator('#researchIndicatorCreateForm [name="numerator_definition"]').fill("Synthetic numerator.");
  await page.locator('#researchIndicatorCreateForm [name="population_definition"]').fill("Synthetic population.");
  await page.locator('#researchIndicatorCreateForm [name="reference_period"]').fill("annual");
  await page.locator("#researchIndicatorCreateForm button[type=submit]").click();
  await page.getByText(/Draft was not created because the connection failed/).waitFor();
  assert.equal(await page.locator("#researchIndicatorCreateForm button[type=submit]").isEnabled(),true);
  assert.equal(await page.evaluate(()=>window.__indicatorDefinitions.length),2);

  // A pending static form submission must not leave its button disabled or
  // carry unsaved data into a replacement VDC/session.
  await page.evaluate(async()=>{
   window.__indicatorRpcThrows={};
   window.__indicatorRpcDelays={research_indicator_create_draft:new Promise(resolve=>{window.__releasePendingCreate=resolve;})};
   window.__indicatorPermissions=[{permission_code:"manage_research_indicators"}];
   await window.initializeResearchModule({
    user:{id:"synthetic-indicator-author"},vdcId:"synthetic-vdc",
    roleCodes:["secretary_general"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   });
  });
  await page.locator('[data-research-page="indicators"]').click();
  await page.locator('#researchIndicatorCreateForm [name="indicator_code"]').fill("PENDING_SWITCH_TEST");
  await page.locator('#researchIndicatorCreateForm [name="title"]').fill("Pending request session switch");
  await page.locator('#researchIndicatorCreateForm [name="domain_code"]').fill("water");
  await page.locator('#researchIndicatorCreateForm [name="definition_text"]').fill("Synthetic pending request test.");
  await page.locator('#researchIndicatorCreateForm [name="unit_code"]').fill("percent");
  await page.locator('#researchIndicatorCreateForm [name="numerator_definition"]').fill("Synthetic numerator.");
  await page.locator('#researchIndicatorCreateForm [name="population_definition"]').fill("Synthetic population.");
  await page.locator('#researchIndicatorCreateForm [name="reference_period"]').fill("annual");
  await page.locator("#researchIndicatorCreateForm button[type=submit]").click();
  await page.waitForFunction(()=>window.__indicatorRpcCalls?.some(call=>call.name==="research_indicator_create_draft"&&call.params?.p_indicator_code==="PENDING_SWITCH_TEST"));
  await page.evaluate(async()=>{
   window.__indicatorPermissions=[];
   await window.initializeResearchModule({
    user:{id:"synthetic-replacement-user"},vdcId:"synthetic-replacement-vdc",
    roleCodes:["member"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   });
  });
  assert.equal(await page.locator("#researchIndicatorCreateForm button[type=submit]").isEnabled(),true,"a session switch must restore the static submit button");
  assert.equal(await page.locator('#researchIndicatorCreateForm [name="title"]').inputValue(),"","unsaved values from the previous VDC must be cleared");
  await page.evaluate(()=>window.__releasePendingCreate?.());
  await page.waitForTimeout(40);
  assert.equal(await page.locator("#researchIndicatorCreateForm button[type=submit]").isEnabled(),true,"a late completion from the old session must not disable the replacement form");
  assert.equal(await page.evaluate(()=>window.__indicatorDefinitions.some(item=>item.indicator_code==="PENDING_SWITCH_TEST")),false,"a pending request aborted by the VDC switch must not reach the synthetic mutation");
  await page.evaluate(()=>{window.__indicatorRpcDelays={};});

  // A rejected database read must produce a clear connection error and no browser exception.
  await page.evaluate(async()=>{
   window.__indicatorPermissions=[{permission_code:"manage_research_indicators"}];
   window.__indicatorReadThrows={research_indicator_definitions:"synthetic database read rejection"};
   await window.initializeResearchModule({
    user:{id:"synthetic-read-error-user"},vdcId:"synthetic-read-error-vdc",
    roleCodes:["secretary_general"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   });
  });
  await page.locator("#researchIndicatorsStatus").waitFor({state:"attached"});
  assert.match(await page.locator("#researchIndicatorsStatus").textContent(),/indicator register could not be reached/i);
  await page.evaluate(async()=>{
   window.__indicatorReadThrows={};
   await window.initializeResearchModule({
    user:{id:"synthetic-read-error-user"},vdcId:"synthetic-read-error-vdc",
    roleCodes:["secretary_general"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   });
  });
  await page.locator('[data-research-page="indicators"]').click();

  // Rejected validation requests must be reported without an unhandled browser error.
  await page.evaluate(()=>{window.__indicatorRpcThrows={research_indicator_validate_draft:"synthetic validation network interruption"};});
  await page.locator("#researchIndicatorList button").filter({hasText:"Run metadata quality checks"}).first().click();
  await page.getByText(/Metadata validation could not be completed/).waitFor();
  await page.evaluate(()=>{window.__indicatorRpcThrows={};});

  // Dynamically rendered action controls must be detached when the session changes.
  await page.evaluate(async()=>{
   window.__indicatorPermissions=[{permission_code:"manage_research_indicators"}];
   await window.initializeResearchModule({
    user:{id:"synthetic-indicator-author"},vdcId:"synthetic-vdc",
    roleCodes:["secretary_general"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   });
   window.__staleIndicatorAction=[...document.querySelectorAll("#researchIndicatorList button")].find(button=>button.textContent.includes("Run metadata quality checks"));
   window.__validationCallsBeforeStaleClick=window.__indicatorRpcCalls.filter(call=>call.name==="research_indicator_validate_draft").length;
   window.__indicatorPermissions=[];
   await window.initializeResearchModule({
    user:{id:"synthetic-new-session"},vdcId:"synthetic-vdc-no-access",
    roleCodes:["member"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   });
   window.__staleIndicatorAction?.click();
  });
  assert.equal(await page.evaluate(()=>window.__indicatorRpcCalls.filter(call=>call.name==="research_indicator_validate_draft").length),await page.evaluate(()=>window.__validationCallsBeforeStaleClick),"a detached action from an expired session must not issue another RPC");

  // A delayed permission response from an older VDC/session must not
  // initialize the indicator workspace after a newer context has completed.
  await page.evaluate(()=>{
   window.__indicatorPermissions=[{permission_code:"manage_research_indicators"}];
   window.__indicatorPermissionDelays={"synthetic-vdc-slow":new Promise(resolve=>{window.__releaseSlowPermission=resolve;})};
   window.__indicatorRpcCalls=[];
   window.__slowInitialization=window.initializeResearchModule({
    user:{id:"synthetic-slow-user"},vdcId:"synthetic-vdc-slow",
    roleCodes:["secretary_general"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   }).catch(error=>{window.__slowInitializationError=error.message;});
  });
  await page.waitForFunction(()=>window.__indicatorRpcCalls?.some(x=>x.name==="get_my_vdc_permissions"&&x.params?.target_vdc_id==="synthetic-vdc-slow"),{timeout:10000});
  await page.evaluate(async()=>{
   window.__indicatorPermissions=[];
   await window.initializeResearchModule({
    user:{id:"synthetic-current-user"},vdcId:"synthetic-vdc-current",
    roleCodes:["member"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   });
  });
  await page.evaluate(()=>window.__releaseSlowPermission?.());
  await page.evaluate(()=>window.__slowInitialization);
  await page.waitForTimeout(30);
  assert.equal(await page.locator('[data-research-page="indicators"]').isHidden(),true,"stale initialization must not expose the old VDC tab");
  assert.equal(await page.locator("#researchIndicatorList article").count(),0,"stale initialization must not restore old VDC records");

  // A catalogue read already in flight must not render after the user
  // switches to a different VDC with no indicator permission.
  await page.evaluate(()=>{
   window.__indicatorPermissions=[{permission_code:"manage_research_indicators"}];
   window.__indicatorReadDelays={"synthetic-vdc-slow-read":new Promise(resolve=>{window.__releaseSlowRead=resolve;})};
   window.__indicatorReadCalls=[];
   window.__slowReadInitialization=window.initializeResearchModule({
    user:{id:"synthetic-slow-read-user"},vdcId:"synthetic-vdc-slow-read",
    roleCodes:["secretary_general"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   }).catch(error=>{window.__slowReadInitializationError=error.message;});
  });
  await page.waitForFunction(()=>window.__indicatorReadCalls?.some(x=>x.table==="research_indicator_definitions"&&x.vdcId==="synthetic-vdc-slow-read"),{timeout:10000});
  await page.evaluate(async()=>{
   window.__indicatorPermissions=[];
   await window.initializeResearchModule({
    user:{id:"synthetic-new-read-session"},vdcId:"synthetic-vdc-no-access",
    roleCodes:["member"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   });
  });
  await page.evaluate(()=>window.__releaseSlowRead?.());
  await page.evaluate(()=>window.__slowReadInitialization);
  await page.waitForTimeout(30);
  assert.equal(await page.locator('[data-research-page="indicators"]').isHidden(),true,"a completed stale read must not reopen the previous VDC tab");
  assert.equal(await page.locator("#researchIndicatorList article").count(),0,"a completed stale read must not render previous VDC records");

  // Revoking catalogue permissions in a new session must hide the workspace
  // and clear previously rendered VDC records from the page.
  await page.evaluate(async()=>{
   window.__indicatorPermissions=[];
   window.__indicatorRpcThrows={};
   await window.initializeResearchModule({
    user:{id:"synthetic-no-access-user"},vdcId:"synthetic-vdc",
    roleCodes:["member"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
   });
  });
  assert.equal(await page.locator('[data-research-page="indicators"]').isHidden(),true);
  assert.equal(await page.locator("#researchIndicatorList").locator("article").count(),0);

  // An expired or signed-out session has no authenticated context. It must
  // still abort the previous session handlers and clear the old workspace.
  await page.evaluate(()=>window.initializeResearchModule({user:null,vdcId:null,supabaseClient:null}));
  assert.equal(await page.locator('[data-research-page="indicators"]').isHidden(),true);
  assert.equal(await page.locator("#researchIndicatorList article").count(),0);
  assert.deepEqual(pageErrors,[]);
 }finally{
  if(browser)await browser.close();
  await new Promise(resolveClose=>server.close(resolveClose));
 }
});
