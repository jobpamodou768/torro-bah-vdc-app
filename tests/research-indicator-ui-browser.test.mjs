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
  rpc: async(name,params)=>{
   (window.__indicatorRpcCalls ||= []).push({name,params});
   if(name==="get_my_vdc_permissions") return {data:window.__indicatorPermissions||[],error:null};
   if(name==="research_list_studies") return {data:[],error:null};
   if(name==="research_indicator_create_draft") return {data:"synthetic-indicator-version",error:null};
   return {data:null,error:null};
  },
  from:(table)=>{
   const q={
    select(){return this;},eq(){return this;},order(){return this;},in(){return this;},limit(){return this;},
    then(resolve,reject){
     const rows=table==="research_indicator_definitions"?(window.__indicatorDefinitions||[])
      :table==="research_indicator_versions"?(window.__indicatorVersions||[])
      :table==="research_indicator_source_bindings"?(window.__indicatorSources||[])
      :table==="research_instruments"?(window.__indicatorInstruments||[])
      :[];
     return Promise.resolve({data:rows,error:null}).then(resolve,reject);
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
  await page.route("https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2",route=>
   route.fulfill({status:200,contentType:"application/javascript",body:supabaseStub})
  );
  await page.addInitScript(()=>Object.defineProperty(navigator,"serviceWorker",{configurable:true,value:{register:async()=>({})}}));
  await page.goto("http://127.0.0.1:4174/index.html",{waitUntil:"domcontentloaded"});
  await page.waitForSelector("#loginScreen");
  await page.evaluate(async()=>{
   window.__indicatorPermissions=[
    {permission_code:"create_research_projects"},
    {permission_code:"manage_research_indicators"}
   ];
   window.__indicatorRpcCalls=[];
   window.__indicatorDefinitions=[];
   window.__indicatorVersions=[];
   window.__indicatorSources=[];
   window.__indicatorInstruments=[];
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
  await page.locator('#researchIndicatorCreateForm [name="missing_value_rules"]').fill('{"missing":"exclude","refused":"exclude"}');
  await page.locator('#researchIndicatorCreateForm [name="quality_rules"]').fill('{"minimum_valid_denominator":10}');
  await page.locator('#researchIndicatorCreateForm [name="disclosure_rules"]').fill('{"small_cell_suppression":true}');
  await page.locator('#researchIndicatorCreateForm [name="formula_spec"]').fill('{"operation":"ratio","scale":100}');
  page.on("dialog",dialog=>dialog.accept());
  await page.locator("#researchIndicatorCreateForm button[type=submit]").click();
  await page.getByText(/Success: indicator draft created/).waitFor();
  const calls=await page.evaluate(()=>window.__indicatorRpcCalls);
  const create=calls.find(x=>x.name==="research_indicator_create_draft");
  assert.ok(create,"draft creation must call the permission-gated database RPC");
  assert.equal(create.params.p_vdc_id,"synthetic-vdc");
  assert.equal(create.params.p_indicator_code,"WATER_ACCESS");
  assert.deepEqual(create.params.p_disaggregation_schema,["sex"]);
  assert.deepEqual(create.params.p_missing_value_rules,{missing:"exclude",refused:"exclude"});
  assert.deepEqual(create.params.p_formula_spec,{operation:"ratio",scale:100});
  assert.deepEqual(pageErrors,[]);
 }finally{
  if(browser)await browser.close();
  await new Promise(resolveClose=>server.close(resolveClose));
 }
});
