// SUPABASE CONFIGURATION (public client key only; service-role keys never belong in the app)
const SUPABASE_URL = window.TORRO_BAH_CONFIG?.supabaseUrl;
const SUPABASE_PUBLISHABLE_KEY = window.TORRO_BAH_CONFIG?.supabasePublishableKey;
if (!SUPABASE_URL || !SUPABASE_PUBLISHABLE_KEY) {
  throw new Error("Supabase client configuration is missing. Check config.js.");
}

// INITIALISE SUPABASE CLIENT
const supabaseClient = window.supabase.createClient(
  SUPABASE_URL,
  SUPABASE_PUBLISHABLE_KEY
 
);
const $ = s => document.querySelector(s);

// Register login immediately, before optional modules initialise.
window.handleLoginSubmit = async event => {
  event.preventDefault();
  const email = $("#loginEmail").value.trim();
  const password = $("#loginPassword").value;
  if (!email || !password) {
    showLoginMessage("Enter both your email address and password.");
    return false;
  }
  showLoginMessage("Signing in...");
  const submitButton = $("#loginForm button[type='submit']");
  if (submitButton) submitButton.disabled = true;
  try {
    const { data, error } = await supabaseClient.auth.signInWithPassword({ email, password });
    if (error) {
      showLoginMessage("Sign-in failed: " + error.message);
      return false;
    }
    await openUserAccount(data.user);
  } catch (error) {
    showLoginMessage("Sign-in could not complete: " + (error?.message || String(error)));
  } finally {
    if (submitButton) submitButton.disabled = false;
  }
  return false;
};
const STORAGE_KEY_BASE = "torroBahVdcPreviewRecordsV1";
let STORAGE_KEY = STORAGE_KEY_BASE;

const templates = [
 {role:"Chairperson", items:[
  ["Executive oversight report","Oversight and leadership","date","Date"],["Decision follow-up record","Governance and follow-up","text","Decision / resolution reference"],["Official representation log","External representation","text","Organisation / authority represented to"]
 ]},
 {role:"Vice Chairperson",items:[
  ["Delegated duty report","Record duties carried out on behalf of the Chairperson","date","Date"],["Committee supervision note","Record supervision and issues referred","textarea","Observations and actions"]
 ]},
 {role:"Secretary General",items:[
  ["Meeting minutes","Formal record of a VDC or Executive Committee meeting","text","Meeting title"],["Attendance register","Record meeting or consultation attendance","text","Meeting / activity"],["Resolution register","Record decisions and assigned responsibilities","text","Resolution title"],["Correspondence register","Track incoming and outgoing letters","select","Direction"],["Action-point tracker","Track tasks, responsible officers and deadlines","text","Action / task"]
 ]},
 {role:"Assistant Secretary",items:[
  ["Administrative activity log","Record administrative support provided","text","Activity"],["Document dispatch register","Track letters and documents sent","text","Document / reference"],["Meeting preparation checklist","Prepare notices, agenda and attendance materials","date","Meeting date"]
 ]},
 {role:"Treasurer",items:[
  ["Income receipt","Record money received by the VDC","text","Payer / source"],["Expenditure voucher","Document an approved payment request or payment","text","Payee / supplier"],["Cashbook entry","Record a financial transaction","select","Transaction type"],["Donation register","Record donations and any stated restrictions","text","Donor / source"],["Monthly financial report","Summarise income, expenditure and balances","month","Reporting month"],["Budget proposal","Prepare proposed income and expenditure","text","Budget period"],["Bank reconciliation","Compare cashbook with bank statement","month","Reconciliation month"]
 ]},
 {role:"Assistant Treasurer",items:[
  ["Financial support activity log","Record administrative and monitoring support provided to the Treasurer","text","Activity"],["Ledger posting register","Record the reference and date of an approved transaction posted to the ledger; do not recreate or alter ledger entries","text","Transaction reference"],["Monthly finance support report","Summarise reconciliations supported, records checked and posting duties completed","month","Reporting month"]
 ]},
 {role:"Auditor",items:[
  ["Financial inspection checklist","Independently inspect financial records","date","Inspection date"],["Audit findings report","Document findings, evidence and recommendations","text","Area reviewed"],["Recommendation follow-up","Track responses to audit recommendations","text","Finding reference"]
 ]},
 {role:"Project Officer",items:[
  ["Project proposal","Describe need, objectives, activities and estimated resources","text","Project title"],["Project work plan","Set activities, responsibilities and target dates","text","Project title"],["Project progress report","Record implementation progress and challenges","text","Project title"],["Site inspection report","Document site observations and photographs referenced","text","Project / site"],["Project completion report","Record outputs, handover and lessons","text","Project title"]
 ]},
 {role:"Procurement Officer",items:[
  ["Purchase requisition","Record a request for goods or services","text","Requesting officer / unit"],["Quotation comparison","Compare supplier quotations fairly","text","Goods / services"],["Procurement evaluation","Record evaluation against approved criteria","text","Procurement reference"],["Purchase order","Document an authorised order","text","Supplier"],["Goods received note","Record delivery and inspection of goods","text","Supplier / delivery"]
 ]},
 {role:"Mobilisation Officer",items:[
  ["Community mobilisation report","Record mobilisation activity and participation","text","Activity"],["Consultation attendance","Record attendance at a community consultation","text","Consultation topic"],["Community feedback form","Capture issues, suggestions and referrals","textarea","Feedback / issue"],["Contribution register","Record community contributions and receipts reference","text","Contributor / source"]
 ]},
 {role:"Welfare Officer",items:[
  ["Welfare assistance request","Record a request for support; restrict access","text","Case reference (avoid public names)"],["Beneficiary assessment","Record assessment and recommended support; confidential","textarea","Assessment summary"],["Assistance distribution record","Record approved assistance and acknowledgement","text","Assistance reference"],["Welfare activity report","Summarise non-identifying welfare activities","text","Activity"]
 ]},
 {role:"PRO",items:[
  ["Public announcement","Prepare an approved public notice","text","Announcement title"],["Press statement","Prepare a statement for authorised release","text","Subject"],["Communication register","Track public communications","select","Communication channel"],["Event coverage report","Record event coverage and media materials","text","Event"]
 ]},
 {role:"Assistant PRO",items:[
  ["Communication support log","Record communication tasks completed","text","Activity"],["Media materials register","Track photos, videos and publications","text","Event / subject"]
 ]}
];

const commonFields = [
 ["recordTitle","Record title","text",true],
 ["reference","Reference number (optional)","text",false],
 ["recordDate","Date","date",true],
 ["preparedBy","Prepared by","text",true],
 ["details","Details / description","textarea",true],
 ["actionRequired","Action required / next steps","textarea",false],
 ["relatedDocuments","Supporting documents / receipt references","text",false],
 ["status","Record status","select",true]
];
let records = [];
let localRecords = [];
let currentRecordId = null;
let deferredInstall = null;
let currentUser = null;
let currentMemberFullName = "";
let currentVdcId = null;
let currentRoleCodes = new Set();
let authLifecycleGeneration = 0;
let accountRevalidationInProgress = false;

function loadRecords(){try{return JSON.parse(localStorage.getItem(STORAGE_KEY)||"[]")}catch{return []}}
function persist(){localStorage.setItem(STORAGE_KEY,JSON.stringify(localRecords));updateCounts()}
function updateCounts(){$("#recordCount").textContent=records.length;$("#draftCount").textContent=records.filter(r=>r.status==="Draft").length;$("#roleCount").textContent=templates.length}
let toastTimer=null;
function toast(msg,type="info"){
 const t=$("#toast");if(!t)return;
 t.textContent=msg;t.dataset.state=type;t.setAttribute("role","status");t.setAttribute("aria-live",type==="error"?"assertive":"polite");
 t.classList.add("show");clearTimeout(toastTimer);toastTimer=setTimeout(()=>t.classList.remove("show"),type==="error"?6500:4500);
}
function showActionFeedback(message,type="info"){
 const banner=$("#actionFeedbackBanner"),label=$("#actionFeedbackText");
 if(!banner||!label)return;
 label.textContent=message;
 banner.dataset.state=type;
 banner.hidden=false;
}
$("#dismissActionFeedback")?.addEventListener("click",()=>{
 const banner=$("#actionFeedbackBanner");
 if(banner)banner.hidden=true;
});
function beginAction(button,pendingLabel){
 if(!button||button.dataset.actionBusy==="true")return false;
 button.dataset.actionBusy="true";
 button.dataset.actionOriginalText=button.textContent;
 button.dataset.actionWasDisabled=button.disabled?"true":"false";
 button.disabled=true;button.setAttribute("aria-busy","true");button.textContent=pendingLabel;
 return true;
}
function finishAction(button,state,message,options={}){
 if(button){
  const original=button.dataset.actionOriginalText||button.textContent;
  const wasDisabled=button.dataset.actionWasDisabled==="true";
  const feedbackToken=String(Date.now())+String(Math.random());
  button.dataset.actionFeedbackToken=feedbackToken;
  button.textContent=options.finalLabel||(state==="success"?"Completed ✓":state==="error"?"Not completed":"Completed");
  button.disabled=options.keepDisabled===true?true:wasDisabled;
  button.removeAttribute("aria-busy");button.dataset.actionBusy="false";
  delete button.dataset.actionOriginalText;delete button.dataset.actionWasDisabled;
  window.setTimeout(()=>{if(button.dataset.actionFeedbackToken===feedbackToken){button.textContent=original;delete button.dataset.actionFeedbackToken;}},2200);
 }
 if(message){
  showActionFeedback(message,state);
  toast(message,state);
 }
}
function today(){return new Date().toISOString().slice(0,10)}
function escapeHtml(s){return String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]))}
function confirmActionReview(title,fields){
 const lines=(fields||[]).map(([label,value])=>label+": "+(value===null||value===undefined||String(value).trim()===""?"Not supplied":String(value))).join("\n");
 return window.confirm("REVIEW BEFORE SUBMISSION\n"+title+"\n\n"+lines+"\n\nNothing will be submitted unless you confirm. Continue?");
}
function selectedTemplate(){const role=templates.find(t=>t.role===$("#roleSelect").value);return role?.items[Number($("#templateSelect").value)]}
const templateRoleCodes = {
 "Chairperson":"chairperson",
 "Vice Chairperson":"vice_chairperson",
 "Secretary General":"secretary_general",
 "Assistant Secretary":"assistant_secretary",
 "Treasurer":"treasurer",
 "Assistant Treasurer":"assistant_treasurer",
 "Auditor":"auditor",
 "Project Officer":"project_officer",
 "Procurement Officer":"procurement_officer",
 "Mobilisation Officer":"mobilisation_officer",
 "Welfare Officer":"welfare_officer",
 "PRO":"pro",
 "Assistant PRO":"assistant_pro"
};
function populateRoles(){
 const allowedTemplates = templates.filter(t => currentRoleCodes.has(templateRoleCodes[t.role]));
 $("#roleSelect").innerHTML = allowedTemplates.map(t=>`<option>${escapeHtml(t.role)}</option>`).join("");
 const canUseTemplates = allowedTemplates.length > 0;
 $("#roleSelect").disabled = !canUseTemplates;
 $("#templateSelect").disabled = !canUseTemplates;
 $("#recordForm").hidden = !canUseTemplates;
 $("#templateAccessMessage").textContent = canUseTemplates
   ? "Only templates for your active VDC appointments are available in this account."
   : "No active operational role is assigned to this account. Officer templates are unavailable.";
 if (canUseTemplates) populateTemplates();
 else {
   $("#templateSelect").innerHTML = "";
   $("#templateDescription").textContent = "";
   $("#formFields").innerHTML = "";
 }
}
function populateTemplates(){
 const role=templates.find(t=>t.role===$("#roleSelect").value);
 if (!role || !currentRoleCodes.has(templateRoleCodes[role.role])) {
   $("#templateSelect").innerHTML = "";
   $("#formFields").innerHTML = "";
   return;
 }
 $("#templateSelect").innerHTML=role.items.map((x,i)=>`<option value="${i}">${escapeHtml(x[0])}</option>`).join("");
 renderFields();
}
function renderFields(){
 const item=selectedTemplate(); if(!item)return;
 $("#templateDescription").textContent=item[1];
 const extraType=item[2],extraLabel=item[3];
 const fields=[...commonFields.slice(0,4),["templateSpecific",extraLabel,extraType,false],...commonFields.slice(4)];
 $("#formFields").innerHTML=fields.map(([name,label,type,required])=>{
  let input="";
  if(type==="textarea") input=`<textarea id="${name}" name="${name}" ${required?"required":""}></textarea>`;
  else if(type==="select"){
   const options=name==="status"?["Draft","Submitted","Approved","Completed","Closed"]:name==="templateSpecific"&&extraLabel==="Direction"?["Incoming","Outgoing"]:name==="templateSpecific"&&extraLabel==="Transaction type"?["Income","Expenditure"]:["In person","Telephone","WhatsApp","Email","Other"];
   input=`<select id="${name}" name="${name}" ${required?"required":""}>${options.map(v=>`<option>${v}</option>`).join("")}</select>`;
  } else input=`<input id="${name}" name="${name}" type="${type}" ${required?"required":""} ${name==="recordDate"?`value="${today()}"`:""}>`;
  return `<div class="field ${type==="textarea"?"full":""}"><label for="${name}">${escapeHtml(label)}${required?" *":""}</label>${input}</div>`;
 }).join("");
}
function formData(status){
 const data=Object.fromEntries(new FormData($("#recordForm")).entries());
 const item=selectedTemplate();
 return {id:currentRecordId||crypto.randomUUID(),role:$("#roleSelect").value,template:item[0],description:item[1],createdAt:new Date().toISOString(),status,...data,status:status||data.status||"Submitted"};
}
function resetForm(){currentRecordId=null;$("#recordForm").reset();$("#recordDate").value=today();$("#status").value="Submitted"}
async function save(status){
 const button=status==="Draft"?$("#saveDraftBtn"):$("#recordForm button[type='submit']");
 if(!selectedTemplate()){const message="No authorised officer template is available.";toast(message,"error");finishAction(button,"error",message);return;}
 const data=formData(status);
 if(!confirmActionReview(status==="Draft"?"Save officer record draft":"Submit officer record",Object.entries(data).filter(([key])=>!["id","createdAt","description"].includes(key)).map(([key,value])=>[key.replace(/([A-Z])/g," $1"),value])))return;
 if(!beginAction(button,status==="Draft"?"Saving…":"Submitting…"))return;
 const idx=localRecords.findIndex(r=>r.id===data.id);
 if(idx>=0)localRecords[idx]={...localRecords[idx],...data,updatedAt:new Date().toISOString()};
 else localRecords.unshift(data);
 records=[...records.filter(r=>r._cloudRecord),...localRecords];
 persist();renderRecords();resetForm();
 let message=status==="Draft"?"Draft saved on this device":"Record saved on this device";
 if(currentVdcId&&currentUser){
   const synced=await syncOfficerToolkitRecords(false);
   message=synced?(status==="Draft"?"Draft saved to the shared VDC register":"Record saved to the shared VDC register"):message+"; cloud sync will retry when available";
 }
 finishAction(button,"success",message);
}
function renderRecords(){
 const q=$("#searchRecords").value.toLowerCase();
 const filtered=records.filter(r=>[r.recordTitle,r.role,r.template,r.reference].join(" ").toLowerCase().includes(q));
 $("#recordsList").innerHTML=filtered.length?filtered.map(r=>`<article class="record-card"><div class="meta"><strong>${escapeHtml(r.recordTitle||r.template)}</strong><small>${escapeHtml(r.role)} • ${escapeHtml(r.recordDate||"No date")} • ${escapeHtml(r.status)}${r._cloudRecord?" • Shared: "+escapeHtml(r._createdByName||"VDC officer"): " • Local record"}</small></div><button data-open="${r.id}">Open</button></article>`).join(""):`<p class="hint">No saved records yet. Create a record in the Officer Toolkit.</p>`;
}
function openRecord(id){
 const r=records.find(x=>x.id===id);if(!r)return;
 currentRecordId=id;
 $("#deleteRecordBtn").hidden=!!r._cloudRecord;
 $("#dialogTitle").textContent=r.recordTitle||r.template;
 const skip=new Set(["id","createdAt","updatedAt","description","_cloudRecord","_legacyRecordId","_createdBy","_createdByName","_createdRoleCode","_cloudCreatedAt"]);
 $("#dialogBody").innerHTML=Object.entries(r).filter(([k])=>!skip.has(k)).map(([k,v])=>`<div class="detail-row"><small>${escapeHtml(k.replace(/([A-Z])/g," $1").replace(/^./,s=>s.toUpperCase()))}</small><div>${escapeHtml(v||"—")}</div></div>`).join("");
 $("#recordDialog").showModal();
}
function printHtmlDocument(title, bodyHtml){
 const printWindow=window.open("","_blank");
 if(!printWindow){toast("Printing window was blocked. Allow pop-ups for this VDC app and try again.");return false;}
 const logoUrl=new URL("assets/torro-bah-vdc-icon.svg",window.location.href).href;
 const safeTitle=escapeHtml(title||"VDC Record");
 printWindow.document.open();
 printWindow.document.write(`<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${safeTitle}</title><style>
 @page{size:A4;margin:18mm}*{box-sizing:border-box}body{font-family:Arial,Helvetica,sans-serif;color:#17251d;background:#fff;margin:0;font-size:11pt;line-height:1.5}
 .print-header{display:flex;align-items:center;gap:14px;border-bottom:2px solid #245b43;padding-bottom:12px;margin-bottom:20px}
 .print-header img{width:54px;height:54px;object-fit:contain}.print-brand{font-size:14pt;font-weight:700;color:#174b38}.print-subtitle{font-size:9pt;color:#52645a;margin-top:3px}
 h1{font-size:18pt;margin:0 0 16px;color:#173d2e;overflow-wrap:anywhere}
 .print-content{overflow-wrap:anywhere}.detail-row{padding:9px 0;border-bottom:1px solid #d9e2dc;break-inside:avoid}
 .detail-row small{display:block;font-size:8.5pt;font-weight:700;color:#52645a;text-transform:uppercase;margin-bottom:3px}
 .detail-row div{white-space:pre-wrap;overflow-wrap:anywhere}
 .finance-receipt-grid{display:grid;grid-template-columns:1fr 1fr;gap:10px}
 .finance-receipt-card,.finance-receipt-grid>div{border:1px solid #d9e2dc;border-radius:6px;padding:9px;break-inside:avoid}
 button{display:none!important}img{max-width:100%}
 .print-footer{margin-top:24px;padding-top:8px;border-top:1px solid #d9e2dc;color:#68786e;font-size:8pt}
 @media print{body{-webkit-print-color-adjust:exact;print-color-adjust:exact}}
 </style></head><body><header class="print-header"><img src="${escapeHtml(logoUrl)}" alt="Torro Bah VDC emblem"><div><div class="print-brand">TORRO BAH VILLAGE DEVELOPMENT COMMITTEE</div><div class="print-subtitle">Institutional records and administration</div></div></header><main><h1>${safeTitle}</h1><section class="print-content">${bodyHtml}</section></main><footer class="print-footer">Generated from the Torro Bah VDC Management System • ${escapeHtml(new Date().toLocaleString())}</footer><script>window.addEventListener("load",function(){setTimeout(function(){window.focus();window.print();},350);});<\/script></body></html>`);
 printWindow.document.close();
 return true;
}
function printRecord(){
 const r=records.find(x=>x.id===currentRecordId);if(!r)return;
 const skip=new Set(["id","createdAt","updatedAt"]);
 const rows=Object.entries(r).filter(([k])=>!skip.has(k)).map(([k,v])=>{
  const label=k.replace(/([A-Z])/g," $1").replace(/^./,s=>s.toUpperCase());
  return `<div class="detail-row"><small>${escapeHtml(label)}</small><div>${escapeHtml(v||"—")}</div></div>`;
 }).join("");
 printHtmlDocument(r.recordTitle||r.template,rows);
}
function printDialogContent(selector,title){
 const node=$(selector);
 if(!node){toast("The record details are not available to print.");return;}
 printHtmlDocument(title,node.innerHTML);
}
function exportBackup(){
 try{
  const blob=new Blob([JSON.stringify({app:"Torro Bah VDC",version:1,exportedAt:new Date().toISOString(),records},null,2)],{type:"application/json"});
  const url=URL.createObjectURL(blob),a=document.createElement("a");a.href=url;a.download=`torro-bah-vdc-backup-${today()}.json`;a.click();
  setTimeout(()=>URL.revokeObjectURL(url),1000);toast("Backup export started successfully.");
 }catch(error){toast("Backup export failed: "+(error?.message||"Unexpected error"),"error");}
}
function importBackup(file){
 const reader=new FileReader();
 reader.onload=()=>{
  try{
   const parsed=JSON.parse(reader.result);if(!Array.isArray(parsed.records))throw Error("Invalid backup file: records list is missing.");
   const incoming=parsed.records.filter(r=>r&&r.id&&!r._cloudRecord), existingIds=new Set(localRecords.map(r=>r.id));
   const replacing=incoming.filter(r=>existingIds.has(r.id)).length, adding=incoming.length-replacing;
   if(!confirmActionReview("Import local records backup",[["Backup file",file.name],["Valid records in backup",incoming.length],["Existing records to replace",replacing],["New records to add",adding],["Effect","Matching record IDs will be replaced; other existing records will be kept"]]))return;
   const map=new Map(localRecords.map(r=>[r.id,r]));incoming.forEach(r=>map.set(r.id,r));
   localRecords=[...map.values()].sort((a,b)=>(b.createdAt||"").localeCompare(a.createdAt||""));
   records=[...records.filter(r=>r._cloudRecord),...localRecords];persist();renderRecords();toast("Backup imported locally. Shared records remain unchanged.");
  }catch(error){toast("Backup import failed: "+(error?.message||"Could not read that file."),"error");}
 };
 reader.onerror=()=>toast("Backup import failed: the selected file could not be read.","error");
 try{reader.readAsText(file);}catch(error){toast("Backup import failed: "+(error?.message||"Could not read that file."),"error");}
}
function switchTab(tab){
 if(tab==="reports")setReportSubpage("menu");
 document.querySelectorAll(".tab").forEach(b=>b.classList.toggle("active",b.dataset.tab===tab));
 document.querySelectorAll(".panel").forEach(p=>p.classList.toggle("active",p.id===tab));
 const panel=document.getElementById(tab);
 if(panel)requestAnimationFrame(()=>panel.scrollIntoView({behavior:"smooth",block:"start"}));
}
function setModuleSubpage(module,page){
 const config=module==="membership"
  ? {buttons:"[data-membership-page]",pages:{register:"#membershipRegisterSection",applications:"#membershipApplicationsSection",officers:"#officerAppointmentsSection",groups:"#membershipGroupsSection",cards:"#membershipCardsSection"}}
  : {buttons:"[data-finance-page]",pages:{payments:"#financePaymentsPage",accounts:"#financeAccountsPage",transactions:"#financeTransactionsPage",currencies:"#financeCurrenciesPage","approval-limits":"#financeApprovalLimitsPage"}};
 Object.entries(config.pages).forEach(([key,selector])=>{
  const node=$(selector);
  if(node) node.hidden=key!==page;
 });
 document.querySelectorAll(config.buttons).forEach(button=>{
  const active=button.dataset[module+"Page"]===page;
  button.classList.toggle("active",active);
  button.setAttribute("aria-selected",String(active));
 });
 const selectedPage=$(config.pages[page]);
 if(selectedPage)requestAnimationFrame(()=>selectedPage.scrollIntoView({behavior:"smooth",block:"start"}));
}
function refreshFinanceSubpages(){
 // Keep every Finance area discoverable. Restricted areas display an access
 // notice instead of disappearing; database permissions still protect data.
 document.querySelectorAll("[data-finance-page]").forEach(button=>{button.hidden=false;});
 setModuleSubpage("finance","approval-limits");
}
document.querySelectorAll("[data-membership-page]").forEach(button=>
 button.addEventListener("click",()=>{const page=button.dataset.membershipPage;setModuleSubpage("membership",page);if(page==="cards"&&canIssueMembershipCards)renderMembershipCardList();}));
document.querySelectorAll("[data-finance-page]").forEach(button=>
 button.addEventListener("click",()=>setModuleSubpage("finance",button.dataset.financePage)));
// Capture Finance navigation at the panel level as a resilient fallback for mobile taps.
document.addEventListener("click",event=>{
 const button=event.target.closest("#finance [data-finance-page]");
 if(!button)return;
 event.preventDefault();
 setModuleSubpage("finance",button.dataset.financePage);
},true);

document.querySelectorAll("[data-go]").forEach(b=>b.addEventListener("click",()=>document.querySelector(`.tab[data-tab="${b.dataset.go}"]`)?.click()));
$("#roleSelect").addEventListener("change",populateTemplates);
$("#templateSelect").addEventListener("change",renderFields);
$("#recordForm").addEventListener("submit",e=>{e.preventDefault();save("Submitted")});
$("#saveDraftBtn").addEventListener("click",()=>save("Draft"));
document.querySelectorAll(".tab").forEach(b=>b.addEventListener("click",()=>switchTab(b.dataset.tab)));
$("#searchRecords").addEventListener("input",renderRecords);
$("#recordsList").addEventListener("click",e=>{const id=e.target.dataset.open;if(id)openRecord(id)});
$("#closeDialog").addEventListener("click",()=>$("#recordDialog").close());
$("#printRecordBtn").addEventListener("click",printRecord);
$("#deleteRecordBtn").addEventListener("click",()=>{
 if(!currentRecordId)return;
 const record=records.find(r=>r.id===currentRecordId);if(!record)return;
 if(confirmActionReview("Delete local officer record",[["Record",record.recordTitle||record.template||"Selected record"],["Created",record.createdAt||"Not recorded"],["Effect","This removes the record from this device only. It does not delete VDC database records."],["Backup advice","Export a backup first if you may need this record later."]])){
  if(record._cloudRecord){toast("Shared VDC records cannot be deleted from this screen.","error");return;}
  localRecords=localRecords.filter(r=>r.id!==currentRecordId);
  records=[...records.filter(r=>r._cloudRecord),...localRecords];persist();renderRecords();$("#recordDialog").close();toast("Record deleted from this device");
 }
});
$("#exportBtn").addEventListener("click",exportBackup);
$("#importFile").addEventListener("change",e=>{if(e.target.files[0])importBackup(e.target.files[0]);e.target.value=""});
window.addEventListener("beforeinstallprompt",e=>{e.preventDefault();deferredInstall=e;$("#installBtn").hidden=false});
$("#installBtn").addEventListener("click",async()=>{if(!deferredInstall)return;deferredInstall.prompt();await deferredInstall.userChoice;deferredInstall=null;$("#installBtn").hidden=true});
populateRoles();updateCounts();renderRecords();
if("serviceWorker" in navigator && location.protocol.startsWith("http"))navigator.serviceWorker.register("./sw-v95.js",{updateViaCache:"none"}).catch(()=>{});

// SUPABASE LOGIN AND ACCOUNT ACCESS
function showLoginMessage(message) {
  $("#loginMessage").textContent = message;
}

async function syncOfficerToolkitRecords(showFeedback=true){
 if(!currentUser||!currentVdcId)return false;
 const {data:existing,error:existingError}=await supabaseClient
  .from("vdc_officer_toolkit_records")
  .select("legacy_record_id")
  .eq("vdc_id",currentVdcId)
  .eq("created_by",currentUser.id);
 if(existingError){if(showFeedback)toast("Shared records are temporarily unavailable. Your device copies remain safe.","error");return false;}
 const known=new Set((existing||[]).map(row=>row.legacy_record_id));
 const pending=localRecords.filter(record=>record&&record.id&&!known.has(String(record.id)));
 const payload=pending.map(record=>({
  vdc_id:currentVdcId,
  legacy_record_id:String(record.id),
  record_data:record,
  created_by:currentUser.id,
  created_role_code:templateRoleCodes[record.role]||""
 })).filter(row=>row.created_role_code);
 if(payload.length){
  const {error:insertError}=await supabaseClient.from("vdc_officer_toolkit_records").insert(payload);
  if(insertError){if(showFeedback)toast("Some records remain saved only on this device. Cloud sync will retry later.","error");return false;}
 }
 const {data:cloudRows,error:readError}=await supabaseClient
  .from("vdc_officer_toolkit_records")
  .select("id,legacy_record_id,record_data,created_by,created_role_code,created_at")
  .eq("vdc_id",currentVdcId)
  .order("created_at",{ascending:false});
 if(readError){if(showFeedback)toast("The shared register could not be refreshed. Local copies remain safe.","error");return false;}
 const creatorIds=[...new Set((cloudRows||[]).map(row=>row.created_by).filter(Boolean))];
 const {data:creatorRows}=creatorIds.length
  ?await supabaseClient.from("members").select("user_id,full_name").eq("vdc_id",currentVdcId).in("user_id",creatorIds)
  :{data:[]};
 const creatorNames=new Map((creatorRows||[]).map(member=>[member.user_id,member.full_name]));
 const shared=(cloudRows||[]).map(row=>({
  ...row.record_data,
  id:row.id,
  _cloudRecord:true,
  _legacyRecordId:row.legacy_record_id,
  _createdBy:row.created_by,
  _createdByName:creatorNames.get(row.created_by)||"VDC officer",
  _createdRoleCode:row.created_role_code,
  _cloudCreatedAt:row.created_at
 }));
 const ownCloudIds=new Set((cloudRows||[]).filter(row=>row.created_by===currentUser.id).map(row=>row.legacy_record_id));
 const unsyncedLocal=localRecords.filter(record=>!ownCloudIds.has(String(record.id)));
 records=[...shared,...unsyncedLocal];
 updateCounts();renderRecords();
 if(showFeedback&&payload.length)toast(payload.length+" saved record(s) copied to the shared VDC register.");
 return true;
}

let signedInPhotoRequest = 0;
function resetSignedInPhoto() {
  signedInPhotoRequest++;
  const image = $("#signedInPhoto");
  const placeholder = $("#signedInPhotoPlaceholder");
  if (image) { image.hidden = true; image.removeAttribute("src"); }
  if (placeholder) placeholder.hidden = false;
}
async function loadSignedInPhoto(photoPath) {
  resetSignedInPhoto();
  const request = signedInPhotoRequest;
  if (!photoPath) return;
  try {
    const { data, error } = await supabaseClient.storage
      .from("vdc-member-photos")
      .createSignedUrl(photoPath, 3600);
    if (error || !data?.signedUrl || request !== signedInPhotoRequest) return;
    const image = $("#signedInPhoto");
    const placeholder = $("#signedInPhotoPlaceholder");
    if (!image || !placeholder) return;
    image.onload = () => {
      if (request !== signedInPhotoRequest) return;
      image.hidden = false;
      placeholder.hidden = true;
    };
    image.onerror = () => {
      image.hidden = true;
      placeholder.hidden = false;
      image.removeAttribute("src");
    };
    image.src = data.signedUrl;
  } catch (error) {
    console.warn("Signed-in member photograph is unavailable.", error);
  }
}

function renderSignedInIdentity() {
  const nameNode = $("#signedInName");
  const rolesNode = $("#signedInRoles");
  if (!nameNode || !rolesNode) return;
  nameNode.textContent = currentMemberFullName || "Member name unavailable";
  const roleNames = [...new Set([...currentRoleCodes].map(code => {
    const value = String(code || "").trim();
    if (!value) return "";
    if (value.toLowerCase() === "pro" || value.toLowerCase().endsWith("_pro")) {
      return value.toLowerCase() === "pro" ? "PRO" :
        value.split("_").map((part, index, parts) => index === parts.length - 1 ? "PRO" : part.charAt(0).toUpperCase() + part.slice(1)).join(" ");
    }
    return value.split("_").map(part => part.charAt(0).toUpperCase() + part.slice(1)).join(" ");
  }).filter(Boolean))].sort((x,y) => x.localeCompare(y));
  rolesNode.innerHTML = roleNames.length
    ? roleNames.map(name => '<span class="signed-in-role-chip">' + escapeHtml(name) + '</span>').join("")
    : '<span class="signed-in-no-role">No active VDC role assignment is recorded.</span>';
}

async function openUserAccount(user) {
  // A new account bootstrap supersedes any older asynchronous account load.
  const generation = ++authLifecycleGeneration;
  const { data: account, error } = await supabaseClient
    .from("user_accounts")
    .select("account_status")
    .eq("id", user.id)
    .maybeSingle();

  if (generation !== authLifecycleGeneration) return;
  if (error) {
    lockProtectedSession("Could not verify your account. Please sign in again.");
    void supabaseClient.auth.signOut();
    return;
  }

  if (!account) {
    lockProtectedSession("No VDC account is linked to this login. Contact the administrator.");
    void supabaseClient.auth.signOut();
    return;
  }

  if (account.account_status !== "active") {
    lockProtectedSession("Your account is not active. Please contact the VDC administrator.");
    void supabaseClient.auth.signOut();
    return;
  }

  currentUser = user;
  STORAGE_KEY = STORAGE_KEY_BASE + "_" + user.id;
  localRecords = loadRecords();
  records = [...localRecords];
  updateCounts();
  renderRecords();

  $("#loginScreen").hidden = true;
  $("#appShell").hidden = false;
  $("#signOutBtn").hidden = false;
  const opportunityStatus = $("#officerOpportunitiesMessage");
  if (opportunityStatus) opportunityStatus.textContent = "Step 1 of 3: identifying your VDC membership...";
  try {
    await Promise.race([
      initializeUserContext(user),
      new Promise((_, reject) => setTimeout(() => reject(new Error("VDC membership lookup timed out. Please check your connection.")), 15000))
    ]);
    if (generation !== authLifecycleGeneration || currentUser?.id !== user.id) return;
    if (!currentVdcId) {
      lockProtectedSession("Your approved VDC membership could not be verified. Please contact the administrator.");
      void supabaseClient.auth.signOut();
      return;
    }
  } catch (error) {
    if (generation !== authLifecycleGeneration || currentUser?.id !== user.id) return;
    console.error("VDC context initialisation failed", error);
    lockProtectedSession("Your VDC membership could not be verified. Please sign in again or contact the administrator.");
    void supabaseClient.auth.signOut();
    return;
  }
  renderSignedInIdentity();
  populateRoles();
  if (opportunityStatus && currentVdcId) opportunityStatus.textContent = "Step 2 of 3: checking officer opportunity access...";
  try {
    await Promise.race([
      initializeOfficerOpportunities(),
      new Promise((_, reject) => setTimeout(() => reject(new Error("Officer opportunity loading timed out. Please check your connection.")), 15000))
    ]);
    if (generation !== authLifecycleGeneration || currentUser?.id !== user.id) return;
  } catch (error) {
    if (generation !== authLifecycleGeneration || currentUser?.id !== user.id) return;
    if (opportunityStatus) opportunityStatus.textContent = "Officer opportunities stopped during access/data loading: " + (error?.message || String(error));
    console.error("Officer opportunities initialisation failed", error);
  }
  if (opportunityStatus && opportunityStatus.textContent.startsWith("Officer opportunities are ready")) {
    opportunityStatus.textContent += " (Step 3 of 3 complete.)";
  }
  try {
    await Promise.race([
      syncOfficerToolkitRecords(true),
      new Promise((_, reject) => setTimeout(() => reject(new Error("Officer toolkit sync timed out.")), 15000))
    ]);
    if (generation !== authLifecycleGeneration || currentUser?.id !== user.id) return;
  } catch (error) {
    if (generation !== authLifecycleGeneration || currentUser?.id !== user.id) return;
    console.error("Officer toolkit sync failed", error);
  }
  await initializeMembershipPanel();
  if (generation !== authLifecycleGeneration || currentUser?.id !== user.id) return;
  await initializeApprovalPanel(user);
  if (generation !== authLifecycleGeneration || currentUser?.id !== user.id) return;
  await initializeFinancePanel();
  if (generation !== authLifecycleGeneration || currentUser?.id !== user.id) return;
  await initializeReportsPanel();
  if (generation !== authLifecycleGeneration || currentUser?.id !== user.id) return;
  await initializeDocumentsPanel();
  if (generation !== authLifecycleGeneration || currentUser?.id !== user.id) return;
}

async function initializeUserContext(user) {
  currentVdcId = null;
  currentMemberFullName = "";
  currentRoleCodes = new Set();
  mayManageVdcCurrencies = false;
  mayAuditFinance = false;
  vdcMainCurrency = null;
  vdcEnabledCurrencies = [];
  financeTransactionAccountLabels = new Map();
  $("#financeAccountsSection").hidden = true;
  $("#currencyAdminSection").hidden = true;
  $("#paymentRequestEntrySection").hidden = true;
  $("#financeTransactionEntrySection").hidden = true;
  const { data: ownAccount, error: accountError } = await supabaseClient
    .from("user_accounts")
    .select("member_id")
    .eq("id", user.id)
    .maybeSingle();

  if (currentUser?.id !== user.id) return;
  if (accountError || !ownAccount?.member_id) {
    const detail = accountError?.message || "No member_id was returned for this login.";
    const message = $("#financeMessage");
    if (message) message.textContent = "VDC account lookup failed: " + detail;
    const opportunityMessage = $("#officerOpportunitiesMessage");
    if (opportunityMessage) opportunityMessage.textContent = "VDC membership lookup failed at user account: " + detail;
    console.error("VDC account lookup failed", accountError, ownAccount);
    return;
  }

  const { data: ownMember, error: memberError } = await supabaseClient
    .from("members")
    .select("vdc_id,full_name,photo_path")
    .eq("id", ownAccount.member_id)
    .maybeSingle();

  if (currentUser?.id !== user.id) return;
  if (memberError || !ownMember?.vdc_id) {
    const detail = memberError?.message || "The linked member record did not return a VDC ID.";
    const message = $("#financeMessage");
    if (message) message.textContent = "VDC member lookup failed: " + detail;
    const opportunityMessage = $("#officerOpportunitiesMessage");
    if (opportunityMessage) opportunityMessage.textContent = "VDC membership lookup failed at member record: " + detail;
    console.error("VDC member lookup failed", memberError, ownMember);
    return;
  }

  currentVdcId = ownMember.vdc_id;
  currentMemberFullName = ownMember.full_name || "";
  loadSignedInPhoto(ownMember.photo_path);
  const { data: roleRows, error: roleError } = await supabaseClient.rpc(
    "get_my_vdc_role_codes",
    { target_vdc_id: currentVdcId }
  );
  if (currentUser?.id !== user.id) return;
  currentRoleCodes = new Set(
    !roleError && Array.isArray(roleRows)
      ? roleRows.map(row => row.role_code).filter(Boolean)
      : []
  );
  renderSignedInIdentity();
}



// OFFICER VACANCIES & POSITION APPLICATIONS
let currentVdcMemberId=null, currentOfficerVacancyId=null, officerVacancies=[], officerPositionApplications=[];
let canManageOfficerVacancies=false, canReviewOfficerApplications=false;
async function initializeOfficerOpportunities(){
 const message=$("#officerOpportunitiesMessage");
 if(!currentUser?.id){message.textContent="Please sign in again to identify your VDC membership.";return;}
 // Resolve the signed-in user's member link here as well. Do not stop merely
 // because the shared VDC context has not yet populated currentVdcId.
 const {data:account,error:accountError}=await supabaseClient.from("user_accounts").select("member_id").eq("id",currentUser.id).maybeSingle();
 if(accountError){message.textContent="VDC membership lookup failed at user account: "+accountError.message;return;}
 if(!account?.member_id){message.textContent="This login has no linked VDC member ID. The VDC administrator must verify the account-to-member link.";return;}
 currentVdcMemberId=account.member_id;
 if(!currentVdcId){
  const {data:member,error:memberError}=await supabaseClient.from("members").select("vdc_id").eq("id",currentVdcMemberId).maybeSingle();
  if(memberError){message.textContent="VDC membership lookup failed at member record: "+memberError.message;return;}
  if(!member?.vdc_id){message.textContent="The linked member record has no VDC ID. Please ask the VDC administrator to check the member record.";return;}
  currentVdcId=member.vdc_id;
 }
 if(!$("#vacancyOpenDate").value)$("#vacancyOpenDate").value=today();
 const {data:permissions,error:permissionError}=await supabaseClient.rpc("get_my_vdc_permissions",{target_vdc_id:currentVdcId});
 if(permissionError){message.textContent="Officer opportunity permissions could not be checked: "+permissionError.message;return;}
 const granted=new Set((permissions||[]).map(x=>x.permission_code));
 canManageOfficerVacancies=granted.has("manage_members");
 canReviewOfficerApplications=granted.has("approve_members");
 $("#createOfficerVacancySection").hidden=!canManageOfficerVacancies;
 $("#officerApplicationsReviewSection").hidden=!(canManageOfficerVacancies||canReviewOfficerApplications);
 await loadOfficerOpportunityOptions();
 await Promise.all([loadOfficerVacancies(),loadOfficerPositionApplications(),loadOfficerVacancyNotifications()]);
 message.textContent="Officer opportunities are ready. Applications are limited to approved VDC members.";
}
async function loadOfficerOpportunityOptions(){
 if(!membershipRoles.length){const {data}=await supabaseClient.from("roles").select("id,role_code,role_name").eq("is_active",true).order("role_name");membershipRoles=(data||[]).filter(r=>!["system_admin","restricted_reviewer","general_member"].includes(r.role_code));}
 if(!membershipCustomPositions.length&&canManageOfficerVacancies){const {data}=await supabaseClient.from("vdc_custom_positions").select("id,position_name").eq("vdc_id",currentVdcId).eq("is_active",true).order("position_name");membershipCustomPositions=data||[];}
 $("#vacancyRole").innerHTML=membershipRoles.map(r=>'<option value="'+escapeHtml(r.id)+'">'+escapeHtml(r.role_name)+'</option>').join("")||'<option value="">No standard roles available</option>';
 $("#vacancyCustomPosition").innerHTML=membershipCustomPositions.map(p=>'<option value="'+escapeHtml(p.id)+'">'+escapeHtml(p.position_name)+'</option>').join("")||'<option value="">No additional positions available</option>';
}
async function loadOfficerVacancies(){
 const list=$("#officerVacanciesList");
 const {data,error}=await supabaseClient.from("vdc_officer_vacancies").select("id,position_title,description,eligibility_criteria,application_open_date,application_close_date,vacancy_status,roles(role_name),vdc_custom_positions(position_name)").eq("vdc_id",currentVdcId).order("created_at",{ascending:false});
 if(error){list.innerHTML='<p class="empty-state">Vacancies could not be loaded: '+escapeHtml(error.message)+'</p>';return;}
 officerVacancies=data||[];
 const today=new Date().toISOString().slice(0,10);
 list.innerHTML=officerVacancies.length?officerVacancies.map(v=>{
  const open=v.vacancy_status==="open"&&v.application_open_date<=today&&(!v.application_close_date||v.application_close_date>=today);
  const title=v.position_title||v.roles?.role_name||v.vdc_custom_positions?.position_name||"VDC position";
  const own=officerPositionApplications.find(a=>a.vacancy_id===v.id&&a.applicant_user_id===currentUser.id);
  return '<article class="record-card"><div class="application-review-top"><strong>'+escapeHtml(title)+'</strong><span class="application-status-chip status-'+escapeHtml(v.vacancy_status)+'">'+escapeHtml(v.vacancy_status.replace(/_/g," "))+'</span></div>'+
   '<p>'+escapeHtml(v.description||"No additional description provided.")+'</p><div class="application-detail-rows">'+
   '<div class="application-detail-row"><small>Applications open</small><strong>'+escapeHtml(v.application_open_date||"—")+'</strong></div>'+
   '<div class="application-detail-row"><small>Closing date</small><strong>'+escapeHtml(v.application_close_date||"Not specified")+'</strong></div>'+
   '<div class="application-detail-row"><small>Eligibility</small><strong>'+escapeHtml(v.eligibility_criteria||"See vacancy details")+'</strong></div></div>'+
   (own?'<p class="hint">Your application: <strong>'+escapeHtml(own.application_status.replace(/_/g," "))+'</strong></p>':
    open&&currentVdcMemberId?'<button type="button" class="primary" data-apply-officer-vacancy="'+escapeHtml(v.id)+'">Apply for this position</button>':'')+
   '</article>';
 }).join(""):'<p class="empty-state">There are no published officer vacancies at present.</p>';
}
async function loadOfficerVacancyNotifications(){
 const lists=[$("#officerVacancyNotificationsList"),$("#dashboardVacancyNotificationsList")].filter(Boolean);
 if(!lists.length||!currentUser?.id)return;
 const {data,error}=await supabaseClient.from("vdc_officer_vacancy_notifications")
  .select("id,title,message,created_at,read_at")
  .eq("user_id",currentUser.id)
  .order("created_at",{ascending:false})
  .limit(20);
 if(error){
  lists.forEach(list=>list.innerHTML='<p class="empty-state">Vacancy notifications are temporarily unavailable. Please refresh and try again.</p>');
  return;
 }
 const notifications=data||[];
 const markup=notifications.length?notifications.map(n=>
  '<article class="record-card dashboard-notification-card"><div class="meta"><div class="application-review-top"><strong>'+escapeHtml(n.title||"VDC vacancy notice")+'</strong><span class="application-status-chip '+(n.read_at?'':'status-open')+'">'+(n.read_at?'Read':'New')+'</span></div>'+
  '<p>'+escapeHtml(n.message||"A new VDC vacancy has been published. Open Officer Opportunities to review it.")+'</p>'+
  '<small>'+escapeHtml(new Date(n.created_at).toLocaleString())+'</small></div></article>'
 ).join(""):'<p class="empty-state">You have no vacancy notifications at present.</p>';
 lists.forEach(list=>list.innerHTML=markup);
 const dashboardCard=$("#dashboardVacancyNotificationsCard");
 if(dashboardCard)dashboardCard.hidden=!notifications.length;
 const unread=notifications.filter(n=>!n.read_at).length;
 const count=$("#dashboardVacancyNotificationsCount");
 if(count)count.textContent=unread?unread+" new":notifications.length+" notices";
}
async function loadOfficerPositionApplications(){
 const list=$("#officerPositionApplicationsList");
 if(!currentVdcId)return;
 const {data,error}=await supabaseClient.from("vdc_officer_position_applications").select("id,vacancy_id,applicant_member_id,applicant_user_id,motivation_statement,relevant_experience,qualifications,application_status,submitted_at,review_notes,members(full_name,membership_id),vdc_officer_vacancies(position_title)").eq("vdc_id",currentVdcId).order("submitted_at",{ascending:false});
 if(error){if(canManageOfficerVacancies||canReviewOfficerApplications)list.innerHTML='<p class="empty-state">Applications could not be loaded: '+escapeHtml(error.message)+'</p>';return;}
 officerPositionApplications=data||[];
 if(canManageOfficerVacancies||canReviewOfficerApplications){
  list.innerHTML=officerPositionApplications.length?officerPositionApplications.map(a=>{
   const canDecide=canReviewOfficerApplications&&a.applicant_user_id!==currentUser.id&&["submitted","under_review","shortlisted"].includes(a.application_status);
   const applicant=a.members?.full_name||"Member";
   return '<article class="record-card"><div class="application-review-top"><strong>'+escapeHtml(applicant)+'</strong><span class="application-status-chip status-'+escapeHtml(a.application_status)+'">'+escapeHtml(a.application_status.replace(/_/g," "))+'</span></div>'+
    '<p><strong>Position:</strong> '+escapeHtml(a.vdc_officer_vacancies?.position_title||"VDC vacancy")+'</p>'+
    '<p><strong>Membership ID:</strong> '+escapeHtml(a.members?.membership_id||"Unavailable")+'</p>'+
    '<p><strong>Motivation:</strong> '+escapeHtml(a.motivation_statement)+'</p>'+
    (a.relevant_experience?'<p><strong>Experience:</strong> '+escapeHtml(a.relevant_experience)+'</p>':'')+
    (a.qualifications?'<p><strong>Qualifications:</strong> '+escapeHtml(a.qualifications)+'</p>':'')+
    (a.review_notes?'<p><strong>Review notes:</strong> '+escapeHtml(a.review_notes)+'</p>':'')+
    (canDecide?'<div class="button-row"><button type="button" class="secondary" data-review-position-app="'+escapeHtml(a.id)+'" data-position-decision="under_review">Under review</button><button type="button" class="secondary" data-review-position-app="'+escapeHtml(a.id)+'" data-position-decision="shortlisted">Shortlist</button><button type="button" class="primary" data-review-position-app="'+escapeHtml(a.id)+'" data-position-decision="selected">Select</button><button type="button" class="danger" data-review-position-app="'+escapeHtml(a.id)+'" data-position-decision="not_selected">Not selected</button></div>':'')+
    '</article>';
  }).join(""):'<p class="empty-state">No applications have been received.</p>';
 }
}
function openOfficerPositionApplication(vacancyId){
 const vacancy=officerVacancies.find(v=>v.id===vacancyId);if(!vacancy||!currentVdcMemberId)return;
 if(officerPositionApplications.some(a=>a.vacancy_id===vacancyId&&a.applicant_user_id===currentUser.id)){toast("You have already applied for this vacancy.","error");return;}
 currentOfficerVacancyId=vacancyId;
 $("#officerPositionApplyVacancy").textContent=(vacancy.position_title||vacancy.roles?.role_name||"Officer position")+" • Closing date: "+(vacancy.application_close_date||"Not specified");
 $("#officerPositionApplyMessage").textContent="";
 $("#officerPositionApplyForm").reset();
 $("#officerPositionApplyDialog").showModal();
}
async function submitOfficerPositionApplication(e){
 e.preventDefault();if(!currentOfficerVacancyId||!currentVdcMemberId)return;
 const motivation=$("#positionApplicationMotivation").value.trim();
 if(motivation.length<20){$("#officerPositionApplyMessage").textContent="Please provide at least 20 characters explaining your motivation.";return;}
 const btn=$("#officerPositionApplyForm").querySelector('button[type="submit"]');if(!beginAction(btn,"Submitting…"))return;
 try{
  const {error}=await supabaseClient.from("vdc_officer_position_applications").insert({vdc_id:currentVdcId,vacancy_id:currentOfficerVacancyId,applicant_member_id:currentVdcMemberId,applicant_user_id:currentUser.id,motivation_statement:motivation,relevant_experience:$("#positionApplicationExperience").value.trim()||null,qualifications:$("#positionApplicationQualifications").value.trim()||null,application_status:"submitted"});
  if(error){$("#officerPositionApplyMessage").textContent="Application not submitted: "+error.message;finishAction(btn,"error","Application not submitted. "+error.message);return;}
  finishAction(btn,"success","Officer position application submitted.");
  $("#officerPositionApplyDialog").close();currentOfficerVacancyId=null;
  await Promise.all([loadOfficerVacancies(),loadOfficerPositionApplications()]);
 }catch(error){$("#officerPositionApplyMessage").textContent="Application not submitted: "+(error?.message||String(error));finishAction(btn,"error","Application not submitted. "+(error?.message||String(error)));}
}
async function createOfficerVacancy(e){
 e.preventDefault();if(!canManageOfficerVacancies||!currentVdcId)return;
 const type=$("#vacancyPositionType").value,roleId=type==="standard"?$("#vacancyRole").value:null,customId=type==="custom"?$("#vacancyCustomPosition").value:null;
 const role=membershipRoles.find(r=>r.id===roleId),custom=membershipCustomPositions.find(p=>p.id===customId),title=role?.role_name||custom?.position_name;
 const opening=$("#vacancyOpenDate").value,closing=$("#vacancyCloseDate").value;
 if(!title||!opening||!closing||closing<opening){$("#officerOpportunitiesMessage").textContent="Select a position and valid opening and closing dates.";return;}
 if(!confirmActionReview("Publish officer vacancy",[["Position",title],["Opening date",opening],["Closing date",closing],["Eligibility",$("#vacancyEligibility").value.trim()],["Publication","Visible to approved VDC members"]]))return;
 const btn=$("#officerVacancyForm").querySelector('button[type="submit"]');if(!beginAction(btn,"Publishing…"))return;
 try{
  const {data,error}=await supabaseClient.from("vdc_officer_vacancies").insert({vdc_id:currentVdcId,role_id:roleId,custom_position_id:customId,position_title:title,description:$("#vacancyDescription").value.trim(),eligibility_criteria:$("#vacancyEligibility").value.trim(),application_open_date:opening,application_close_date:closing,vacancy_status:"draft"}).select("id").single();
  if(error){$("#officerOpportunitiesMessage").textContent="Vacancy not saved: "+error.message;finishAction(btn,"error","Vacancy not published. "+error.message);return;}
  const published=await supabaseClient.rpc("publish_vdc_officer_vacancy",{p_vacancy_id:data.id});
  if(published.error){$("#officerOpportunitiesMessage").textContent="Vacancy saved as a draft but could not be published: "+published.error.message;finishAction(btn,"error","Vacancy saved as draft; publication failed.");await loadOfficerVacancies();return;}
  $("#officerVacancyForm").reset();$("#vacancyOpenDate").value=today();$("#vacancyCloseDate").value="";
  $("#officerOpportunitiesMessage").textContent="Vacancy published. Approved VDC members can now view and apply.";
  finishAction(btn,"success","Officer vacancy published successfully.");
  await loadOfficerVacancies();
 }catch(error){$("#officerOpportunitiesMessage").textContent="Vacancy could not be published: "+(error?.message||String(error));finishAction(btn,"error","Vacancy publication failed.");}
}
async function reviewOfficerPositionApplication(id,decision,button){
 if(!canReviewOfficerApplications)return;
 const app=officerPositionApplications.find(a=>a.id===id);if(!app||app.applicant_user_id===currentUser.id)return;
 let notes="";
 if(decision==="not_selected"){notes=(window.prompt("Enter the written reason for not selecting this applicant:")||"").trim();if(!notes)return;}
 else if(decision==="selected"){notes=(window.prompt("Optional selection notes:")||"").trim();}
 if(!confirmActionReview("Record officer application decision",[["Applicant",app.members?.full_name||"VDC member"],["Position",app.vdc_officer_vacancies?.position_title||"Officer position"],["Decision",decision.replace(/_/g," ")],["Notes",notes||"None"],["Next step",decision==="selected"?"A separate formal appointment and approval is still required.":"No appointment or permissions will be created."]]))return;
 if(!beginAction(button,"Saving…"))return;
 const {data,error}=await supabaseClient.rpc("review_vdc_officer_position_application",{p_application_id:id,p_decision:decision,p_notes:notes||null});
 if(error){$("#officerOpportunitiesMessage").textContent="Decision not saved: "+error.message;finishAction(button,"error","Application decision failed. "+error.message);return;}
 finishAction(button,"success","Application status updated: "+data+".");
 await Promise.all([loadOfficerPositionApplications(),loadOfficerVacancies()]);
}
function bindOfficerOpportunityEvents(){
 const vacancyForm=$("#officerVacancyForm");
 if(vacancyForm)vacancyForm.addEventListener("submit",createOfficerVacancy);
 const positionType=$("#vacancyPositionType");
 if(positionType)positionType.addEventListener("change",()=>{const custom=positionType.value==="custom";$("#vacancyStandardRoleField").hidden=custom;$("#vacancyCustomPositionField").hidden=!custom;$("#vacancyRole").required=!custom;$("#vacancyCustomPosition").required=custom;});
 const vacancyList=$("#officerVacanciesList");
 if(vacancyList)vacancyList.addEventListener("click",e=>{const b=e.target.closest("[data-apply-officer-vacancy]");if(b)openOfficerPositionApplication(b.dataset.applyOfficerVacancy);});
 const applyForm=$("#officerPositionApplyForm");
 if(applyForm)applyForm.addEventListener("submit",submitOfficerPositionApplication);
 const applyClose=$("#officerPositionApplyClose");
 if(applyClose)applyClose.addEventListener("click",()=>$("#officerPositionApplyDialog").close());
 const applicationList=$("#officerPositionApplicationsList");
 if(applicationList)applicationList.addEventListener("click",e=>{const b=e.target.closest("[data-review-position-app]");if(b)reviewOfficerPositionApplication(b.dataset.reviewPositionApp,b.dataset.positionDecision,b);});
}
if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",bindOfficerOpportunityEvents,{once:true});
else bindOfficerOpportunityEvents();


// MEMBERSHIP & OFFICERS
let canViewMembership=false,canManageMembership=false,canApproveMembership=false;
let canIssueMembershipCards=false,selectedCardMemberId=null,currentIssuedMembershipCard=null,selectedCardIssueCount=0;
let membershipMembers=[],membershipApplications=[],membershipVerifications=[],membershipRoles=[],membershipAssignments=[],membershipCustomPositions=[],membershipAppointmentRequests=[];
let selectedMembershipApplicationId=null;
let canViewGroups=false,canManageGroups=false,canApproveGroupAppointments=false;
let vdcGroups=[],vdcGroupMemberships=[];
let selectedVdcGroupId=null;

async function initializeMembershipPanel(){
 if(!currentVdcId){$("#membershipMessage").textContent="Your VDC could not be identified.";return;}
 $("#groupsMessage").textContent="Checking group permissions...";
 const {data:permissionRows,error:permissionError}=await supabaseClient.rpc("get_my_vdc_permissions",{target_vdc_id:currentVdcId});
 if(permissionError){
  console.error("VDC permission loading failed",permissionError);
  $("#groupsMessage").textContent="Group permissions could not be checked: "+permissionError.message;
  $("#membershipMessage").textContent="Membership permissions could not be checked: "+permissionError.message;
  return;
 }
 const granted=new Set((permissionRows||[]).map(row=>row.permission_code));
 const view=granted.has("view_members"),manage=granted.has("manage_members"),approve=granted.has("approve_members");
 const groupView=granted.has("view_groups"),groupManage=granted.has("manage_groups"),groupApprove=granted.has("approve_group_appointments");
 canViewGroups=groupView;canManageGroups=groupManage;canApproveGroupAppointments=groupApprove;
 canViewMembership=view;canManageMembership=manage;canApproveMembership=approve;canIssueMembershipCards=granted.has("issue_membership_cards");
 const groupsTab=document.querySelector('[data-membership-page="groups"]');
 if(groupsTab) groupsTab.hidden=!groupView;
 $("#membershipGroupsSection").hidden=!groupView;
 $("#vdcGroupForm").hidden=!groupManage;
 $("#vdcGroupMemberForm").hidden=!groupManage;
 $("#membershipCardsTab").hidden=!canIssueMembershipCards;$("#membershipCardsSection").hidden=!canIssueMembershipCards;
 $("#membershipTab").hidden=!view;
 if(view){
  $("#membershipMessage").textContent="Loading the VDC membership register...";
  await loadMembershipMembers();
 }
 if(groupView){
  $("#groupsMessage").textContent="Permissions confirmed. Loading the six VDC groups...";
  await loadVdcGroups();
 }else{
  $("#groupsMessage").textContent="This account does not have permission to view VDC groups.";
 }
 if(!view){$("#membershipMessage").textContent="Your account cannot view the membership register.";return;}
 setModuleSubpage("membership","register");
 $("#newMembershipApplicationBtn").hidden=!manage;$("#officerAppointmentForm").hidden=!manage;$("#customPositionForm").hidden=!manage;
 $("#membershipApplicationsSection").hidden=!(manage||approve);
 const applicationsTab=document.querySelector('[data-membership-page="applications"]');
 if(applicationsTab) applicationsTab.hidden=!(manage||approve);
 $("#membershipMessage").textContent="Membership access verified. Applications require separate Secretary General and Chairperson decisions.";
 await Promise.all([loadMembershipApplications(),loadMembershipRoles()]);
 await loadOfficerAssignments();

}

async function loadMembershipApplications(){
 const list=$("#membershipApplicationsList");
 const {data,error}=await supabaseClient.from("membership_applications").select("id,full_name,phone,email,residential_status,current_residence,village_connection,category,application_status,submitted_at,rejection_reason,submitted_by").eq("vdc_id",currentVdcId).order("submitted_at",{ascending:false});
 if(error){list.innerHTML='<p class="empty-state">Applications could not be loaded: '+escapeHtml(error.message)+'</p>';return;}
 membershipApplications=data||[];membershipVerifications=[];
 const ids=membershipApplications.map(x=>x.id);
 if(ids.length){
  const v=await supabaseClient.from("membership_verifications").select("id,application_id,officer_role,decision,comments,verified_at,verified_by").in("application_id",ids).order("verified_at",{ascending:true});
  if(v.error){list.innerHTML='<p class="empty-state">Verification history could not be loaded: '+escapeHtml(v.error.message)+'</p>';return;}
  membershipVerifications=v.data||[];
 }
 const decisionText=v=>!v?"Awaiting decision":v.decision==="approved"?"Approved":"Rejected";
 list.innerHTML=membershipApplications.length?membershipApplications.map(x=>{
  const checks=membershipVerifications.filter(v=>v.application_id===x.id);
  const secretary=checks.find(v=>v.officer_role==="secretary");
  const chairperson=checks.find(v=>v.officer_role==="chairperson");
  const status=(x.application_status||"pending").toLowerCase();
  const stage=status==="pending"?(secretary&&chairperson?"Final processing":secretary?"Awaiting Chairperson":chairperson?"Awaiting Secretary General":"Awaiting first review"):status==="approved"?"Application approved":status==="rejected"?"Application rejected":status.replace(/_/g," ");
  const submitted=x.submitted_at?new Date(x.submitted_at).toLocaleDateString():"Date unavailable";
  return '<article class="application-review-card">'+
   '<div class="application-review-top"><div class="application-review-person"><strong>'+escapeHtml(x.full_name)+'</strong><small>'+escapeHtml((x.category||"Membership applicant").replace(/_/g," "))+'</small></div>'+
   '<span class="application-status-chip status-'+escapeHtml(status)+'">'+escapeHtml(status.replace(/_/g," "))+'</span></div>'+
   '<div class="application-review-stage"><span>Current stage</span><strong>'+escapeHtml(stage)+'</strong></div>'+
   '<div class="application-detail-rows">'+
    '<div class="application-detail-row"><small>Phone number</small><strong>'+escapeHtml(x.phone||"Not provided")+'</strong></div>'+
    '<div class="application-detail-row"><small>Email address</small><strong>'+escapeHtml(x.email||"Not provided")+'</strong></div>'+
    '<div class="application-detail-row"><small>Residential status</small><strong>'+escapeHtml((x.residential_status||"Not provided").replace(/_/g," "))+'</strong></div>'+
    '<div class="application-detail-row"><small>Current residence</small><strong>'+escapeHtml(x.current_residence||"Not provided")+'</strong></div>'+
    '<div class="application-detail-row"><small>Connection to Torro Bah</small><strong>'+escapeHtml(x.village_connection||"Not provided")+'</strong></div>'+
   '</div>'+
   '<div class="application-review-steps">'+
    '<div class="application-review-step '+(secretary?'is-done':'is-waiting')+'"><span class="step-mark">'+(secretary?(secretary.decision==="approved"?"✓":"!"):"1")+'</span><span><strong>Secretary General</strong><small>'+escapeHtml(decisionText(secretary))+'</small></span></div>'+
    '<div class="application-review-step '+(chairperson?'is-done':'is-waiting')+'"><span class="step-mark">'+(chairperson?(chairperson.decision==="approved"?"✓":"!"):"2")+'</span><span><strong>Chairperson</strong><small>'+escapeHtml(decisionText(chairperson))+'</small></span></div>'+
   '</div>'+
   '<div class="application-review-footer"><small>Submitted '+escapeHtml(submitted)+'</small><button type="button" class="primary" data-review-membership="'+escapeHtml(x.id)+'">Open application review</button></div>'+
  '</article>';
 }).join(""):'<div class="application-review-empty"><strong>No applications yet</strong><span>New membership applications will appear here when they are submitted.</span></div>';
}
async function openMembershipReview(id){
 const app=membershipApplications.find(x=>x.id===id);if(!app)return;selectedMembershipApplicationId=id;
 const rows=[["Applicant",app.full_name],["Phone",app.phone],["Email",app.email],["Category",app.category],["Residential status",app.residential_status],["Current residence",app.current_residence],["Village connection",app.village_connection],["Submitted",app.submitted_at?new Date(app.submitted_at).toLocaleString():"—"],["Status",app.application_status],["Rejection reason",app.rejection_reason]];
 $("#membershipReviewDetails").innerHTML=rows.map(([k,v])=>'<div><small>'+escapeHtml(k)+'</small><strong>'+escapeHtml(v||"—")+'</strong></div>').join("");
 const checks=membershipVerifications.filter(v=>v.application_id===id);
 $("#membershipVerificationStatus").innerHTML=checks.length?checks.map(v=>'<article class="record-card"><strong>'+escapeHtml(v.officer_role==="secretary"?"Secretary General":"Chairperson")+'</strong><small>'+escapeHtml(v.decision)+' • '+escapeHtml(v.verified_at?new Date(v.verified_at).toLocaleString():"")+'</small>'+(v.comments?'<p>'+escapeHtml(v.comments)+'</p>':'')+'</article>').join(""):'<p class="hint">No officer verifications have been recorded yet.</p>';
 $("#membershipDecisionComments").value="";
 const isSecretary=currentRoleCodes.has("secretary_general"),isChairperson=currentRoleCodes.has("chairperson");
 const hasBoth=isSecretary&&isChairperson;
 const myOfficerRole=isSecretary?"secretary":isChairperson?"chairperson":null;
 const alreadyDecided=!!myOfficerRole&&checks.some(v=>v.officer_role===myOfficerRole);
 const pending=app.application_status==="pending";
 const mayDecide=pending&&canApproveMembership&&!!myOfficerRole&&!hasBoth&&!alreadyDecided;
 $("#approveMembershipApplication").hidden=!mayDecide;$("#rejectMembershipApplication").hidden=!mayDecide;
 if(!pending)$("#membershipReviewMessage").textContent="This application is "+app.application_status+". No further decisions can be submitted.";
 else if(hasBoth)$("#membershipReviewMessage").textContent="This account has both officer roles. Separate Secretary General and Chairperson accounts are required.";
 else if(alreadyDecided)$("#membershipReviewMessage").textContent="Your "+(myOfficerRole==="secretary"?"Secretary General":"Chairperson")+" decision is already recorded. The other officer must make the independent decision.";
 else if(mayDecide)$("#membershipReviewMessage").textContent="Review all details before deciding. Your decision will be recorded under your officer role.";
 else $("#membershipReviewMessage").textContent="This account can view the application but cannot make an approval decision.";
 $("#membershipReviewDialog").showModal();
}
async function recordMembershipDecision(decision){
 if(!selectedMembershipApplicationId||!canApproveMembership)return;const comments=$("#membershipDecisionComments").value.trim();
 if(decision==="rejected"&&!comments){$("#membershipReviewMessage").textContent="A written rejection reason is required.";return;}
 const promptText=decision==="approved"?"Confirm that you have reviewed the applicant's details and are satisfied with your independent verification.":"Confirm rejection. The written reason will be saved in the official application history.";
 if(!window.confirm(promptText))return;
 const button=decision==="approved"?$("#approveMembershipApplication"):$("#rejectMembershipApplication");
 const pending=decision==="approved"?"Verifying…":"Rejecting…";if(!beginAction(button,pending))return;
 try{
  const {data,error}=await supabaseClient.rpc("record_membership_verification",{p_application_id:selectedMembershipApplicationId,p_decision:decision,p_comments:comments||null});
  if(error){$("#membershipReviewMessage").textContent="Decision not recorded: "+error.message;finishAction(button,"error","Membership decision not recorded. "+error.message);return;}
  const applicationId=selectedMembershipApplicationId;
  $("#membershipReviewDialog").close();
  await loadMembershipApplications();
  await openMembershipReview(applicationId);
  const message=data==="pending"?"Your decision has been recorded. The application is awaiting the other officer's independent decision.":"Application status: "+data+". The decision is recorded and no further action is available.";
  $("#membershipReviewMessage").textContent=message;finishAction(button,"success",decision==="approved"?"Verification recorded successfully.":"Rejection recorded successfully.");
 }catch(error){$("#membershipReviewMessage").textContent="Decision not recorded: "+(error?.message||String(error));finishAction(button,"error","Membership decision not recorded. "+(error?.message||String(error)));}
}
async function loadMembershipRoles(){
 const [{data:roles,error:roleError},{data:positions,error:positionError}]=await Promise.all([
  supabaseClient.from("roles").select("id,role_code,role_name,description").eq("is_active",true).order("role_name"),
  supabaseClient.from("vdc_custom_positions").select("id,position_name,description").eq("vdc_id",currentVdcId).eq("is_active",true).order("position_name")
 ]);
 if(roleError){$("#membershipMessage").textContent="Officer role list could not be loaded: "+roleError.message;return;}
 membershipRoles=(roles||[]).filter(r=>!["system_admin","restricted_reviewer","general_member"].includes(r.role_code));membershipCustomPositions=positionError?[]:(positions||[]);
 const vacancyOptions=await supabaseClient.from("vdc_officer_vacancies").select("id,position_title").eq("vdc_id",currentVdcId).eq("vacancy_status","open").order("created_at",{ascending:false});
 const sourceSelect=$("#appointmentSourceVacancy");
 if(sourceSelect)sourceSelect.innerHTML='<option value="">Not linked to a published vacancy</option>'+((vacancyOptions.data||[]).map(v=>'<option value="'+escapeHtml(v.id)+'">'+escapeHtml(v.position_title)+'</option>').join(""));
 $("#appointmentRole").innerHTML=membershipRoles.map(r=>'<option value="'+escapeHtml(r.id)+'">'+escapeHtml(r.role_name)+'</option>').join("")||'<option value="">No standard roles available</option>';
 $("#appointmentCustomPosition").innerHTML=membershipCustomPositions.map(p=>'<option value="'+escapeHtml(p.id)+'">'+escapeHtml(p.position_name)+'</option>').join("")||'<option value="">No additional positions available</option>';
}
async function loadOfficerAssignments(){
 const {data,error}=await supabaseClient.from("vdc_officer_appointments").select("id,member_id,role_id,custom_position_id,source_vacancy_id,start_date,end_date,appointment_reference,notes,status,appointed_by,appointed_at,approved_by,approved_at,approval_notes,record_scope,roles(role_name,role_code),vdc_custom_positions(position_name),members(full_name,membership_id),vdc_officer_vacancies(position_title)").eq("vdc_id",currentVdcId).order("appointed_at",{ascending:false});
 if(error){$("#officerPendingList").innerHTML='<p class="empty-state">Officer appointments could not be loaded: '+escapeHtml(error.message)+'</p>';return;}
 membershipAppointmentRequests=data||[];
 const pending=membershipAppointmentRequests.filter(x=>x.status==="pending"),history=membershipAppointmentRequests.filter(x=>x.status!=="pending");
 const render=x=>{
  const name=x.members?.full_name||"Member record unavailable";
  const role=x.roles?.role_name||x.vdc_custom_positions?.position_name||"Position unavailable";
  const mayDecide=canApproveMembership&&x.appointed_by!==currentUser?.id;
  const scopeLabel=x.record_scope==="official"?"OFFICIAL VDC RECORD":"PREVIEW TEST — NOT OFFICIAL";
  const statusLabel=x.record_scope==="official"?x.status.toUpperCase():"TEST "+x.status.toUpperCase();
  return '<article class="record-card"><strong>'+escapeHtml(name)+'</strong><small>'+escapeHtml(role)+' • '+escapeHtml(scopeLabel)+' • '+escapeHtml(statusLabel)+'</small><p class="hint">Membership ID: '+escapeHtml(x.members?.membership_id||"Not available")+' • Start: '+escapeHtml(x.start_date||"—")+' • End: '+escapeHtml(x.end_date||"No end date")+'</p>'+(x.appointment_reference?'<p>Reference: '+escapeHtml(x.appointment_reference)+'</p>':'')+(x.status==="pending"&&mayDecide?'<button type="button" class="secondary" data-review-appointment="'+escapeHtml(x.id)+'">Review full appointment</button>':'<button type="button" class="secondary" data-review-appointment="'+escapeHtml(x.id)+'">View appointment record</button>')+'</article>';
 };
 $("#officerPendingList").innerHTML=pending.length?pending.map(render).join(""):'<p class="empty-state">No officer appointments are awaiting approval.</p>';
 $("#officerHistoryList").innerHTML=history.length?history.map(render).join(""):'<p class="empty-state">No completed appointment history is recorded.</p>';
}
function openOfficerAppointmentReview(id){
 const x=membershipAppointmentRequests.find(row=>row.id===id);if(!x)return;
 const role=x.roles?.role_name||x.vdc_custom_positions?.position_name||"Position unavailable";
 const rows=[["Member",x.members?.full_name],["Membership ID",x.members?.membership_id],["Position",role],["Position type",x.role_id?"Standard system role":"Additional VDC position"],["Linked vacancy",x.vdc_officer_vacancies?.position_title||"Not linked to a published vacancy"],["Start date",x.start_date],["End date",x.end_date||"No end date"],["Appointment reference",x.appointment_reference],["Appointment notes",x.notes],["Record classification",x.record_scope==="official"?"Official VDC appointment":"PREVIEW / TEST — NOT an official VDC appointment"],["Submitted",x.appointed_at?new Date(x.appointed_at).toLocaleString():"—"],["Status",x.record_scope==="official"?x.status:"TEST "+x.status],["Decision date",x.approved_at?new Date(x.approved_at).toLocaleString():"—"],["Decision notes",x.approval_notes]];
 $("#officerAppointmentReviewDetails").innerHTML=rows.map(([k,v])=>'<div><small>'+escapeHtml(k)+'</small><strong>'+escapeHtml(v||"—")+'</strong></div>').join("");
 const mayDecide=x.status==="pending"&&canApproveMembership&&x.appointed_by!==currentUser?.id;
 $("#officerAppointmentReviewComments").value="";
 $("#officerAppointmentReviewComments").hidden=!mayDecide;
 $("#officerAppointmentReviewDecisionActions").hidden=!mayDecide;$("#officerAppointmentReviewDecisionButtons").hidden=!mayDecide;
 $("#officerAppointmentReviewMessage").textContent=x.record_scope!=="official"?(x.status==="pending"?(mayDecide?"PREVIEW TEST ONLY: review this sample request to test the approval workflow. It cannot create an official VDC appointment.":"This preview request is pending; only an authorised officer other than the submitter may test the decision."):"This is a historical PREVIEW / TEST record. Its decision tested the workflow and is not an official VDC appointment."):(x.status==="pending"?(mayDecide?"Check the member, position, dates and supporting reference before making an independent decision.":"This request is pending. Only an authorised officer other than the person who submitted it may decide."):"This is a historical official appointment record. No further decision can be made.");
 $("#officerAppointmentReviewDialog").dataset.appointmentId=id;
 $("#officerAppointmentReviewDialog").showModal();
}

function getMemberCardPosition(memberId){
 const today=new Date().toISOString().slice(0,10);
 const row=membershipAppointmentRequests.find(x=>x.member_id===memberId&&x.record_scope==="official"&&x.status==="approved"&&(!x.start_date||x.start_date<=today)&&(!x.end_date||x.end_date>=today));
 return row?.roles?.role_name||row?.vdc_custom_positions?.position_name||"VDC Member";
}
function renderMembershipCardList(){
 if(!canIssueMembershipCards)return;
 const rows=membershipMembers.filter(m=>m.status==="approved");
 $("#membershipCardsList").innerHTML=rows.length?rows.map(m=>{
  const ready=!!m.photo_path&&!!m.membership_id;
  return '<article class="record-card membership-card-choice"><div><strong>'+escapeHtml(m.full_name)+'</strong><small>'+escapeHtml(m.membership_id||"Membership number missing")+' • Approved</small><span class="membership-card-meta">'+(m.photo_path?"Photograph recorded":"Photograph required")+'</span></div><button type="button" class="secondary" data-preview-membership-card="'+escapeHtml(m.id)+'" '+(ready?"":"disabled")+'>'+(ready?"Preview card":"Not ready")+'</button></article>';
 }).join(""):'<p class="empty-state">No approved members are available for card issuance.</p>';
 $("#membershipCardsMessage").textContent=rows.length?"Only approved members are listed. Members without a photograph or membership number cannot be issued a card.":"No approved members are available yet.";
}
async function previewMembershipCard(memberId){
 if(!canIssueMembershipCards)return;
 const member=membershipMembers.find(m=>m.id===memberId);
 if(!member||member.status!=="approved"||!member.photo_path||!member.membership_id)return;
 selectedCardMemberId=memberId;currentIssuedMembershipCard=null;selectedCardIssueCount=0;
 $("#membershipCardPreview").hidden=false;$("#printMembershipCardBtn").hidden=true;
 $("#membershipCardIssueReason").value="";
 $("#cardVdcName").textContent="TORRO BAH VILLAGE DEVELOPMENT COMMITTEE";
 $("#cardVdcLocation").textContent="LOWER BADDIB DISTRICT • NORTH BANK REGION • THE GAMBIA";
 $("#cardMemberName").textContent=member.full_name;
 $("#cardMemberNumber").textContent=member.membership_id;
 $("#cardMemberPosition").textContent=getMemberCardPosition(memberId);
 $("#cardMemberStatus").textContent="APPROVED MEMBER";
 $("#cardSerialFront").textContent="PREVIEW — NOT ISSUED";
 $("#cardSerialBack").textContent="To be assigned";
 $("#cardIssueDate").textContent="After issue";
 $("#cardExpiry").textContent="Not set";
 $("#cardSampleWatermark").hidden=false;
 $("#cardQrCaption").textContent="QR generated on issue";
 const qrCanvas=$("#membershipCardQrCanvas");
 if(qrCanvas){const qrContext=qrCanvas.getContext("2d");qrContext?.clearRect(0,0,qrCanvas.width,qrCanvas.height);}
 $("#membershipCardIssueReason").closest(".field").hidden=false;
 $("#issueMembershipCardBtn").hidden=false;
 const photo=await supabaseClient.storage.from("vdc-member-photos").createSignedUrl(member.photo_path,600);
 if(photo.error||!photo.data?.signedUrl){$("#membershipCardsMessage").textContent="The private member photograph could not be loaded. Check photo access; no card has been issued.";return;}
 $("#cardMemberPhoto").src=photo.data.signedUrl;
 const history=await supabaseClient.rpc("get_vdc_membership_card_history",{target_member_id:memberId});
 if(history.error){$("#membershipCardHistory").innerHTML='<p class="empty-state">Card history could not be loaded: '+escapeHtml(history.error.message)+'</p>';return;}
 const records=history.data||[];selectedCardIssueCount=records.length;
 renderMembershipCardHistory(records);
 $("#membershipCardsMessage").textContent=records.some(x=>x.card_status==="active")?"An active card exists. Open it from card history to view or print it. Issuing another card requires a written reason.":"Preview only. Review the card details before issuing.";
}
function renderMembershipCardHistory(records){
 const container=$("#membershipCardHistory");
 container.replaceChildren();
 if(!Array.isArray(records)||records.length===0){
  const empty=document.createElement("p");empty.className="empty-state";empty.textContent="No card has been issued to this member yet.";container.append(empty);return;
 }
 records.forEach(record=>{
  const issueId=record.issue_id||record.id;
  const article=document.createElement("article");article.className="membership-card-history-item";
  const details=document.createElement("div");details.className="membership-card-history-details";
  const serial=document.createElement("strong");serial.textContent=record.card_serial||"Card serial unavailable";
  const meta=document.createElement("small");meta.textContent=String(record.card_status||"").toUpperCase()+" • "+(record.issued_at?new Date(record.issued_at).toLocaleString():"Issue date unavailable");
  const reason=document.createElement("p");reason.className="hint";reason.textContent=record.issue_reason||"No reason recorded";
  details.append(serial,meta,reason);
  const button=document.createElement("button");button.type="button";button.className="primary membership-card-open-button";button.textContent="OPEN / VIEW ISSUED CARD";
  button.dataset.viewIssuedCard=String(issueId||"");button.disabled=!issueId;
  button.style.cssText="display:block;visibility:visible;opacity:1;width:100%;min-height:48px;padding:12px 14px;background:var(--green);color:#fff;font-weight:800;white-space:normal";
  article.append(details,button);container.append(article);
 });
}
async function viewIssuedMembershipCard(issueId){
 const message=$("#membershipCardsMessage");
 message.textContent="Loading the issued membership card…";
 try{
  const result=await supabaseClient.rpc("get_vdc_membership_card_details",{target_issue_id:issueId});
  if(result.error)throw result.error;
  const card=Array.isArray(result.data)?result.data[0]:result.data;
  if(!card)throw new Error("The issued card could not be found.");
  const photo=await supabaseClient.storage.from("vdc-member-photos").createSignedUrl(card.member_photo_path,600);
  if(photo.error||!photo.data?.signedUrl)throw new Error("The member photograph could not be loaded.");
  selectedCardMemberId=card.member_id;
  currentIssuedMembershipCard=card;
  $("#membershipCardPreview").hidden=false;
  $("#cardVdcName").textContent=card.vdc_name||"TORRO BAH VILLAGE DEVELOPMENT COMMITTEE";
  $("#cardVdcLocation").textContent=[card.vdc_district,card.vdc_region,card.vdc_country].filter(Boolean).join(" • ").toUpperCase();
  $("#cardMemberName").textContent=card.member_name;
  $("#cardMemberNumber").textContent=card.membership_number;
  $("#cardMemberPosition").textContent=getMemberCardPosition(card.member_id);
  $("#cardMemberStatus").textContent=String(card.member_status||"").toUpperCase()+" MEMBER";
  $("#cardMemberPhoto").src=photo.data.signedUrl;
  $("#cardSerialFront").textContent=card.card_serial;
  $("#cardSerialBack").textContent=card.card_serial;
  $("#cardIssueDate").textContent=new Date(card.issued_at).toLocaleDateString();
  $("#cardExpiry").textContent="No expiry policy set";
  $("#cardSampleWatermark").hidden=true;
  $("#membershipCardIssueReason").closest(".field").hidden=true;
  $("#issueMembershipCardBtn").hidden=true;
  $("#printMembershipCardBtn").hidden=false;
  const verifyUrl=new URL("index.html",window.location.href);
  verifyUrl.searchParams.set("verify-card",card.verification_token);
  await QRCode.toCanvas($("#membershipCardQrCanvas"),verifyUrl.toString(),{width:132,margin:1,errorCorrectionLevel:"M"});
  $("#cardQrCaption").textContent=card.card_status==="active"?"Scan to verify membership":"This card is "+String(card.card_status||"not active")+". Scan to check status.";
  message.textContent="Issued card loaded. You can print it or save it as PDF. Card status: "+String(card.card_status||"unknown").toUpperCase()+".";
 }catch(error){
  console.error("Issued membership card could not be displayed",error);
  message.textContent="The issued card could not be displayed: "+(error?.message||String(error));
  toast(message.textContent,"error");
 }
}
function confirmMembershipCardReview(member,reason){
 return new Promise(resolve=>{
  const dialog=document.createElement("dialog");
  dialog.setAttribute("aria-labelledby","membershipCardIssueReviewTitle");
  dialog.style.cssText="width:min(92vw,520px);max-height:85vh;overflow:auto;border:1px solid var(--border,#ccd3dc);border-radius:16px;padding:20px;color:var(--text,#172033);box-shadow:0 18px 60px rgba(0,0,0,.28)";
  const title=document.createElement("h2");title.id="membershipCardIssueReviewTitle";title.textContent="Review membership card issuance";
  const intro=document.createElement("p");intro.textContent="Check these details carefully. The card register will only be changed after you confirm.";
  const details=document.createElement("dl");details.style.cssText="display:grid;grid-template-columns: minmax(110px, .8fr) 1.2fr;gap:10px;margin:18px 0";
  [["Member",member.full_name],["Membership ID",member.membership_id],["Issue reason",reason||"Initial issuance"],["Effect","A new active card will be recorded. Any previous active card may be superseded."]].forEach(([label,value])=>{
   const dt=document.createElement("dt");dt.textContent=label;dt.style.fontWeight="700";
   const dd=document.createElement("dd");dd.textContent=value;dd.style.margin="0";dd.style.overflowWrap="anywhere";
   details.append(dt,dd);
  });
  const actions=document.createElement("div");actions.style.cssText="display:flex;gap:10px;justify-content:flex-end;flex-wrap:wrap;margin-top:20px";
  const cancel=document.createElement("button");cancel.type="button";cancel.className="secondary";cancel.textContent="Cancel";
  const confirm=document.createElement("button");confirm.type="button";confirm.className="primary";confirm.textContent="Confirm & issue card";
  actions.append(cancel,confirm);dialog.append(title,intro,details,actions);document.body.append(dialog);
  let settled=false;
  const finish=value=>{if(settled)return;settled=true;if(dialog.open)dialog.close();dialog.remove();resolve(value);};
  cancel.addEventListener("click",()=>finish(false));
  confirm.addEventListener("click",()=>finish(true));
  dialog.addEventListener("cancel",event=>{event.preventDefault();finish(false);});
  dialog.addEventListener("click",event=>{if(event.target===dialog)finish(false);});
  dialog.addEventListener("close",()=>{if(!settled)finish(false);});
  dialog.showModal();confirm.focus();
 });
}
async function issueMembershipCard(){
 const button=$("#issueMembershipCardBtn");
 const message=$("#membershipCardsMessage");
 if(!canIssueMembershipCards){message.textContent="Your account does not currently have permission to issue membership cards. No card was issued.";toast(message.textContent,"error");return;}
 if(!selectedCardMemberId){message.textContent="Select an approved member and preview the card before issuing. No card was issued.";toast(message.textContent,"error");return;}
 const member=membershipMembers.find(m=>m.id===selectedCardMemberId);
 if(!member||member.status!=="approved"||!member.photo_path||!member.membership_id){message.textContent="The selected member is not eligible for card issuance. Check approval status, membership number and photograph. No card was issued.";toast(message.textContent,"error");return;}
 if(typeof QRCode==="undefined"){message.textContent="The QR generator has not loaded. Check your internet connection and try again; no card was issued.";toast(message.textContent,"error");return;}
 const reason=$("#membershipCardIssueReason").value.trim();
 if(selectedCardIssueCount>0&&!reason){message.textContent="Please enter a reason before reissuing this card.";$("#membershipCardIssueReason").focus();return;}
 if(!beginAction(button,"Preparing review…"))return;
 message.textContent="Preparing the membership card review. Nothing has been submitted yet.";
 try{
  const confirmed=await confirmMembershipCardReview(member,reason);
  if(!confirmed){message.textContent="Issuance cancelled. No card was issued.";finishAction(button,"info","Card issuance cancelled.",{finalLabel:"Issue card & create verification QR"});return;}
  button.textContent="Issuing securely…";
  message.textContent="Confirmation received. Recording the card in the official VDC register…";
  const result=await supabaseClient.rpc("issue_vdc_membership_card",{target_member_id:selectedCardMemberId,issue_reason:reason||null});
  if(result.error)throw result.error;
  const issued=Array.isArray(result.data)?result.data[0]:result.data;
  if(!issued||!issued.verification_token)throw new Error("The database did not return the required verification details. Please check the card register before retrying.");
  currentIssuedMembershipCard=issued;
  $("#cardSerialFront").textContent=issued.card_serial;
  $("#cardSerialBack").textContent=issued.card_serial;
  $("#cardIssueDate").textContent=new Date(issued.issued_at).toLocaleDateString();
  $("#cardExpiry").textContent="No expiry policy set";
  $("#cardSampleWatermark").hidden=true;
  const verifyUrl=new URL("index.html",window.location.href);
  verifyUrl.searchParams.set("verify-card",issued.verification_token);
  try{
   await QRCode.toCanvas($("#membershipCardQrCanvas"),verifyUrl.toString(),{width:132,margin:1,errorCorrectionLevel:"M"});
   $("#cardQrCaption").textContent="Scan to verify membership";
  }catch(qrError){
   console.error("Card issued but QR rendering failed",qrError);
   $("#cardQrCaption").textContent="Card issued; QR could not be displayed. Reload card history and contact the administrator.";
  }
  $("#printMembershipCardBtn").hidden=false;
  message.textContent="Card issued successfully. It is recorded in the VDC card register. You can print it or save it as PDF.";
  finishAction(button,"success","Membership card issued successfully.",{finalLabel:"Issued ✓"});
  await refreshMembershipCardHistory(selectedCardMemberId);
 }catch(error){
  console.error("Membership card issuance failed",error);
  message.textContent="Card could not be issued: "+(error?.message||String(error))+". Check the card history before trying again.";
  finishAction(button,"error","Membership card could not be issued. "+(error?.message||String(error)),{finalLabel:"Issue card & create verification QR"});
 }finally{
  if(button.dataset.actionBusy==="true")finishAction(button,"error","Card issuance did not complete. Check the message and card history before retrying.",{finalLabel:"Issue card & create verification QR"});
 }
}
async function refreshMembershipCardHistory(memberId){
 const result=await supabaseClient.rpc("get_vdc_membership_card_history",{target_member_id:memberId});
 if(result.error)return;
 const records=result.data||[];selectedCardIssueCount=records.length;
 renderMembershipCardHistory(records);
}
async function verifyPublicMembershipCard(token){
 $("#publicCardVerification").hidden=false;$("#loginScreen").hidden=true;$("#appShell").hidden=true;
 const target=$("#publicCardVerificationResult");
 try{
  const result=await supabaseClient.rpc("verify_vdc_membership_card",{card_token:token});
  if(result.error)throw result.error;
  const row=Array.isArray(result.data)?result.data[0]:result.data;
  if(!row){target.innerHTML='<p class="membership-verification-invalid">CARD NOT FOUND</p><p>This verification code is not recognised. Contact the VDC for confirmation.</p>';return;}
  const valid=row.verification_status==="VALID";
  target.innerHTML='<p class="'+(valid?"membership-verification-valid":"membership-verification-invalid")+'">'+(valid?"VALID MEMBERSHIP CARD":"CARD NOT VALID")+'</p><dl class="public-verification-details"><dt>VDC</dt><dd>'+escapeHtml(row.vdc_name)+'</dd><dt>Member</dt><dd>'+escapeHtml(row.member_name)+'</dd><dt>Membership number</dt><dd>'+escapeHtml(row.membership_number)+'</dd><dt>Membership status</dt><dd>'+escapeHtml(row.membership_status)+'</dd><dt>Card serial</dt><dd>'+escapeHtml(row.card_serial)+'</dd><dt>Issued</dt><dd>'+escapeHtml(new Date(row.issued_at).toLocaleDateString())+'</dd></dl>';
 }catch(error){target.textContent="Verification could not be completed. Please try again later.";}
}

let selectedProfileMemberId=null;
async function openMembershipProfile(memberId){
 const member=membershipMembers.find(m=>m.id===memberId);if(!member)return;selectedProfileMemberId=memberId;
 $("#membership .module-subnav").hidden=true;["membershipRegisterSection","membershipApplicationsSection","officerAppointmentsSection","membershipGroupsSection","groupDetailPage","groupMembersPage"].forEach(id=>$("#"+id).hidden=true);$("#membershipProfilePage").hidden=false;
 $("#memberProfileTitle").textContent=member.full_name+" — Member Profile";$("#memberProfileName").textContent=member.full_name;$("#memberProfileNumber").textContent=(member.membership_id||"Membership number pending")+" • "+(member.status||"Status unavailable");
 const hasPhoto=!!member.photo_path;$("#memberProfileCompletion").textContent=hasPhoto?"Photograph recorded":"Profile incomplete — photograph required";$("#memberPhotoRequirementStatus").textContent=hasPhoto?"A member photograph is recorded in the private VDC photo store.":"Required: no member photograph has been uploaded for this record.";$("#memberProfilePhoto").hidden=true;$("#memberProfilePhotoPlaceholder").hidden=hasPhoto;$("#memberProfilePhotoPlaceholder").textContent=hasPhoto?"":"Photograph required";
 if(hasPhoto){const signed=await supabaseClient.storage.from("vdc-member-photos").createSignedUrl(member.photo_path,300);if(!signed.error&&signed.data?.signedUrl){$("#memberProfilePhoto").src=signed.data.signedUrl;$("#memberProfilePhoto").hidden=false;$("#memberProfilePhotoPlaceholder").hidden=true;}else{$("#memberProfilePhotoPlaceholder").hidden=false;$("#memberProfilePhotoPlaceholder").textContent="Photograph unavailable";}}
 const field=(label,value)=>'<div><small>'+escapeHtml(label)+'</small><strong>'+escapeHtml(value||"Not recorded")+'</strong></div>';
 $("#memberProfilePersonal").innerHTML=field("Full name",member.full_name)+field("Phone",member.phone)+field("Email",member.email);
 $("#memberProfileResidence").innerHTML=field("Residential status",member.residential_status)+field("Current village / town / city",member.current_residence)+field("District",member.residence_district)+field("Region",member.residence_region)+field("Country",member.residence_country)+field("Connection to Torro Bah",member.village_connection);
 $("#memberProfileMembership").innerHTML=field("Membership number",member.membership_id)+field("Category",String(member.category||"").replace(/_/g," "))+field("Status",member.status)+field("Registration date",member.registration_date);
 const appointments=membershipAppointmentRequests.filter(x=>x.member_id===memberId);
 const roleAssignmentResult=await supabaseClient.from("member_role_assignments")
  .select("id,role_id,start_date,end_date,is_active,notes,roles(role_name,role_code)")
  .eq("member_id",memberId).eq("vdc_id",currentVdcId).eq("is_active",true)
  .order("start_date",{ascending:false});
 const activeRoleAssignments=roleAssignmentResult.error?[]:(roleAssignmentResult.data||[]);
 const roleAssignmentSection='<section class="member-profile-role-assignments"><h4>Active system role assignments</h4><p class="hint">These assignments control application permissions. They are shown separately from formal appointment history.</p>'+
  (roleAssignmentResult.error?'<p class="empty-state">System role assignments could not be loaded: '+escapeHtml(roleAssignmentResult.error.message)+'</p>':
   activeRoleAssignments.length?activeRoleAssignments.map(x=>'<article class="record-card"><strong>'+escapeHtml(x.roles?.role_name||x.roles?.role_code||"Role unavailable")+'</strong><small>ACTIVE SYSTEM ROLE • '+escapeHtml(x.start_date||"Start date unavailable")+(x.end_date?" to "+escapeHtml(x.end_date):" • No end date recorded")+'</small>'+(x.notes?'<p class="hint">'+escapeHtml(x.notes)+'</p>':'')+'</article>').join(""):'<p class="empty-state">No active system role assignments are recorded.</p>')+'</section>';
 const appointmentSection='<section class="member-profile-appointment-history"><h4>Formal appointment history</h4>'+
  (appointments.length?appointments.map(x=>'<article class="record-card"><strong>'+escapeHtml(x.roles?.role_name||x.vdc_custom_positions?.position_name||"Position unavailable")+'</strong><small>'+escapeHtml(x.record_scope==="official"?x.status.toUpperCase():"PREVIEW TEST — NOT OFFICIAL • "+x.status.toUpperCase())+' • '+escapeHtml(x.start_date||"Date unavailable")+(x.end_date?" to "+escapeHtml(x.end_date):"")+'</small>'+(x.appointment_reference?'<p>Reference: '+escapeHtml(x.appointment_reference)+'</p>':'')+(x.approval_notes?'<p>'+escapeHtml(x.approval_notes)+'</p>':'')+'</article>').join(""):'<p class="empty-state">No formal officer appointments are recorded for this member.</p>')+'</section>';
 $("#memberProfilePositions").innerHTML=roleAssignmentSection+appointmentSection;
 const groupRows=vdcGroupMemberships.filter(x=>x.member_id===memberId);
 $("#memberProfileGroups").innerHTML=groupRows.length?groupRows.map(x=>{const g=vdcGroups.find(y=>y.id===x.group_id);return '<article class="record-card"><strong>'+escapeHtml(g?.group_name||"Group unavailable")+'</strong><small>'+escapeHtml(x.position||"Member")+' • '+escapeHtml(x.approval_status)+'</small><p class="hint">Start: '+escapeHtml(x.start_date||"—")+' • End: '+escapeHtml(x.end_date||"Not specified")+'</p></article>';}).join(""):'<p class="empty-state">No group affiliations are recorded for this member.</p>';
 if(canManageMembership||canApproveMembership){
  const audit=await supabaseClient.from("membership_audit_logs").select("action,details,created_at").eq("member_id",memberId).order("created_at",{ascending:false}).limit(20);
  const fieldNames={full_name:"Full name",phone:"Phone number",email:"Email address",category:"Membership category",status:"Membership status",residential_status:"Residential status",current_residence:"Current residence",residence_district:"District",residence_region:"Region",residence_country:"Country",village_connection:"Connection to Torro Bah",photo_path:"Member photograph",photo_uploaded_at:"Photograph record"};
  $("#memberProfileHistory").innerHTML=!audit.error&&audit.data?.length?audit.data.map(x=>{
   const details=x.details||{},keys=Object.keys(details),action=String(x.action||"").toLowerCase();
   let summary=action.includes("created")?"Member record created.":keys.some(k=>k==="photo_path"||k==="photo_uploaded_at")?"Member photograph uploaded or replaced.":keys.length?"Updated: "+keys.map(k=>fieldNames[k]||"Member information").filter((v,i,a)=>a.indexOf(v)===i).join(", "):"Member record activity recorded.";
   return '<article class="record-card"><strong>'+escapeHtml(summary)+'</strong><small>'+escapeHtml(new Date(x.created_at).toLocaleString())+'</small></article>';
  }).join(""):'<p class="empty-state">No profile change history is available.</p>';
 }else{$("#memberProfileHistory").innerHTML='<p class="hint">Profile change history is restricted to authorised reviewers.</p>';}
 $("#memberProfileActions").hidden=!canManageMembership;
 $("#memberProfileEditSection").hidden=true;
 $("#toggleMemberProfileEditBtn").setAttribute("aria-expanded","false");
 $("#toggleMemberProfileEditBtn").textContent="Manage member record";
 if(canManageMembership){$("#profilePhone").value=member.phone||"";$("#profileEmail").value=member.email||"";$("#profileResidentialStatus").value=member.residential_status||"";$("#profileCurrentResidence").value=member.current_residence||"";$("#profileResidenceDistrict").value=member.residence_district||"";$("#profileResidenceRegion").value=member.residence_region||"";$("#profileResidenceCountry").value=member.residence_country||"";$("#profileVillageConnection").value=member.village_connection||"";$("#memberPhotoFile").required=!hasPhoto;}
 $("#memberProfileMessage").textContent="Details are shown from the VDC register. Missing information is marked as not recorded; no details have been assumed.";
}
function closeMembershipProfile(){selectedProfileMemberId=null;$("#membershipProfilePage").hidden=true;$("#membership .module-subnav").hidden=false;setModuleSubpage("membership","register");}
async function saveMemberProfile(event){
 event.preventDefault();if(!canManageMembership||!selectedProfileMemberId)return;
 const payload={phone:$("#profilePhone").value.trim()||null,email:$("#profileEmail").value.trim()||null,residential_status:$("#profileResidentialStatus").value||null,current_residence:$("#profileCurrentResidence").value.trim()||null,residence_district:$("#profileResidenceDistrict").value.trim()||null,residence_region:$("#profileResidenceRegion").value.trim()||null,residence_country:$("#profileResidenceCountry").value.trim()||null,village_connection:$("#profileVillageConnection").value.trim()||null};
 const member=membershipMembers.find(m=>m.id===selectedProfileMemberId); if(!confirmActionReview("Update member profile",[["Member",member?.full_name||"Selected member"],...Object.entries(payload).map(([k,v])=>[k.replace(/_/g," "),v])]))return;
  const btn=$("#memberProfileForm").querySelector('button[type="submit"]');if(!beginAction(btn,"Saving…"))return;
 try{
  const {error}=await supabaseClient.from("members").update(payload).eq("id",selectedProfileMemberId).eq("vdc_id",currentVdcId);
  if(error){$("#memberProfileMessage").textContent="Profile changes were not saved: "+error.message;finishAction(btn,"error","Profile not saved. "+error.message);return;}
  await loadMembershipMembers();$("#memberProfileMessage").textContent="Profile updated. Changes are recorded in the membership audit log.";finishAction(btn,"success","Member profile saved successfully.");await openMembershipProfile(selectedProfileMemberId);
 }catch(error){$("#memberProfileMessage").textContent="Profile changes were not saved: "+(error?.message||String(error));finishAction(btn,"error","Profile not saved. "+(error?.message||String(error)));}
}
async function uploadMemberPhoto(event){
 event.preventDefault();if(!canManageMembership||!selectedProfileMemberId)return;const file=$("#memberPhotoFile").files?.[0];if(!file){$("#memberProfileMessage").textContent="Choose a member photograph first.";return;}
 if(!["image/jpeg","image/png","image/webp"].includes(file.type)||file.size>5*1024*1024){$("#memberProfileMessage").textContent="Use JPG, PNG or WebP, maximum 5 MB.";return;}
 const member=membershipMembers.find(m=>m.id===selectedProfileMemberId);if(!member)return;const ext=file.type==="image/png"?"png":file.type==="image/webp"?"webp":"jpg",path=currentVdcId+"/"+member.id+"/"+crypto.randomUUID()+"."+ext;
 if(!confirmActionReview("Upload member photograph",[["Member",member.full_name],["File",file.name],["File type",file.type],["File size",Math.round(file.size/1024)+" KB"],["Effect","The photograph will be linked to this member record"]]))return;
  const btn=$("#memberPhotoForm").querySelector('button[type="submit"]');if(!beginAction(btn,"Uploading…"))return;
 try{
  const uploaded=await supabaseClient.storage.from("vdc-member-photos").upload(path,file,{upsert:false,contentType:file.type});
  if(uploaded.error)throw uploaded.error;
  const saved=await supabaseClient.from("members").update({photo_path:path,photo_uploaded_at:new Date().toISOString()}).eq("id",member.id).eq("vdc_id",currentVdcId);
  if(saved.error){await supabaseClient.storage.from("vdc-member-photos").remove([path]);throw saved.error;}
  if(member.photo_path)await supabaseClient.storage.from("vdc-member-photos").remove([member.photo_path]);
  $("#memberPhotoForm").reset();await loadMembershipMembers();await openMembershipProfile(member.id);
  $("#memberProfileMessage").textContent="Photograph uploaded and linked to the member profile.";finishAction(btn,"success","Member photograph uploaded successfully.");
 }catch(error){const message=error?.message||"Unexpected upload error.";$("#memberProfileMessage").textContent="Photograph upload failed: "+message;finishAction(btn,"error","Photograph upload failed. "+message);}
}

async function loadMembershipMembers(){
 const {data,error}=await supabaseClient.from("members").select("id,full_name,phone,email,category,status,membership_id,residential_status,current_residence,residence_district,residence_region,residence_country,village_connection,photo_path,photo_uploaded_at,registration_date").eq("vdc_id",currentVdcId).order("membership_id");
 if(error){$("#membershipMessage").textContent="Could not load the membership register. Check access policies.";return;}
 membershipMembers=data||[];renderMembershipMembers();
}
function renderMembershipMembers(){
 const q=(($("#membershipSearch")?.value)||"").trim().toLowerCase();
 const statusFilter=$("#membershipStatusFilter")?.value||"all";
 const categoryFilter=$("#membershipCategoryFilter")?.value||"all";
 const approvedCount=membershipMembers.filter(m=>m.status==="approved").length;
 const pendingCount=membershipMembers.filter(m=>m.status==="pending").length;
 $("#memberTotalCount").textContent=String(membershipMembers.length);
 $("#memberApprovedCount").textContent=String(approvedCount);
 $("#memberPendingCount").textContent=String(pendingCount);
 $("#memberOtherCount").textContent=String(membershipMembers.length-approvedCount-pendingCount);
 const rows=membershipMembers.filter(m=>{
  const searchable=[m.full_name,m.membership_id,m.phone,m.email,m.category,m.status].join(" ").toLowerCase();
  return searchable.includes(q)&&(statusFilter==="all"||m.status===statusFilter)&&(categoryFilter==="all"||m.category===categoryFilter);
 });
 $("#membersList").innerHTML=rows.length?rows.map(m=>`
 <button type="button" class="record-card membership-card membership-profile-open" data-open-member="${escapeHtml(m.id)}"><strong>${escapeHtml(m.full_name)}</strong><small>${escapeHtml(m.membership_id||"Membership number pending")} • ${escapeHtml(m.status||"Unknown")}</small><span class="membership-card-meta">${escapeHtml(m.category||"Category not recorded")} • ${m.photo_path?"Photograph recorded":"Photograph required"}</span><span class="group-card-open-hint">Open member profile →</span></button>`).join(""):`<p class="hint">No member records match the selected search and filters.</p>`;
 const sel=$("#appointmentMember");
 if(sel){const approved=membershipMembers.filter(m=>m.status==="approved");sel.innerHTML=approved.map(m=>`<option value="${escapeHtml(m.id)}">${escapeHtml(m.full_name)} — ${escapeHtml(m.membership_id||"No ID")}</option>`).join("")||`<option value="">No approved members</option>`;}
}

async function loadVdcGroups(){
 const message=$("#groupsMessage"),groupsList=$("#vdcGroupsList");
 message.textContent="Loading the six VDC groups...";
 const groupsResult=await supabaseClient.from("vdc_groups").select("id,group_name,group_category,description,mandate,status,date_established,created_at").eq("vdc_id",currentVdcId).order("group_name");
 if(groupsResult.error){
  console.error("VDC group register loading failed",{error:groupsResult.error,vdcId:currentVdcId});
  message.textContent="The VDC group register could not be loaded: "+(groupsResult.error.message||"Unknown database error");
  groupsList.innerHTML="";
  return;
 }
 vdcGroups=groupsResult.data||[];
 const renderGroupCards=()=>{
  const counts=new Map();
  vdcGroupMemberships.filter(x=>x.approval_status==="approved"&&x.is_active&&(!x.end_date||x.end_date>=today())).forEach(x=>counts.set(x.group_id,(counts.get(x.group_id)||0)+1));
  groupsList.innerHTML=vdcGroups.length?vdcGroups.map(g=>`
   <button type="button" class="record-card group-card group-card-button" data-open-group="${escapeHtml(g.id)}"><span class="meta"><strong>${escapeHtml(g.group_name)}</strong><small>${escapeHtml(String(g.group_category||"group").replace(/_/g," "))} • ${escapeHtml(g.status)} • ${counts.get(g.id)||0} approved participant(s)</small><span class="group-card-description">${escapeHtml(g.description||"No description recorded.")}</span>${g.mandate?`<small>Mandate: ${escapeHtml(g.mandate)}</small>`:""}<span class="group-card-open-hint">Tap to view group details →</span></span></button>`).join(""):`<p class="empty-state">No groups have been registered yet.</p>`;
 };
 renderGroupCards();
 groupsList.onclick=event=>{
  const target=event.target instanceof Element?event.target:null;
  const card=target?.closest("[data-open-group]");
  if(!card)return;
  event.preventDefault();
  event.stopPropagation();
  renderVdcGroupDetail(card.dataset.openGroup);
 };
 const activeGroups=vdcGroups.filter(g=>g.status==="active");
 $("#groupMemberGroup").innerHTML=activeGroups.map(g=>`<option value="${escapeHtml(g.id)}">${escapeHtml(g.group_name)}</option>`).join("")||'<option value="">No active groups</option>';
 const approvedMembers=membershipMembers.filter(m=>m.status==="approved");
 $("#groupMemberPerson").innerHTML=approvedMembers.map(m=>`<option value="${escapeHtml(m.id)}">${escapeHtml(m.full_name)} — ${escapeHtml(m.membership_id||"No membership ID")}</option>`).join("")||'<option value="">No approved members available</option>';
 message.textContent=vdcGroups.length?"VDC group register loaded. Select any group to view its details.":"No groups are registered for this VDC.";
 const membersResult=await supabaseClient.from("vdc_group_members").select("id,group_id,member_id,external_member_name,position,start_date,end_date,is_active,approval_status,appointed_by,created_at,approved_by,approved_at,approval_notes,notes").eq("vdc_id",currentVdcId).order("created_at",{ascending:false});
 if(membersResult.error){
  console.error("VDC group membership loading failed",{error:membersResult.error,vdcId:currentVdcId});
  vdcGroupMemberships=[];
  renderGroupCards();
  $("#groupPendingList").innerHTML='<p class="empty-state">Group membership records could not be loaded. '+escapeHtml(membersResult.error.message||"Please retry.")+'</p>';
  $("#groupHistoryList").innerHTML="";
  message.textContent="The six groups are displayed. Membership records could not be loaded: "+(membersResult.error.message||"Unknown database error");
  return;
 }
 vdcGroupMemberships=membersResult.data||[];
 renderGroupCards();
 const memberMap=new Map(membershipMembers.map(m=>[m.id,m]));
 const card=x=>{
  const g=vdcGroups.find(y=>y.id===x.group_id),m=memberMap.get(x.member_id);
  const canDecide=canApproveGroupAppointments&&x.approval_status==="pending"&&x.appointed_by!==currentUser?.id;
  const details=[["Group",g?.group_name||"Group unavailable"],["Member",m?.full_name||x.external_member_name||"Member unavailable"],["Membership ID",m?.membership_id||(x.external_member_name?"Community participant — not a formal VDC member":"Unavailable")],["Group title / responsibility",x.position||"Member"],["Start date",x.start_date],["End date",x.end_date||"Not specified"],["Submitted",x.created_at?new Date(x.created_at).toLocaleString():"Unavailable"],["Decision",x.approval_status],["Decision notes",x.approval_notes||"—"],["Other notes",x.notes||"—"]];
  return `<article class="appointment-record group-membership-record"><details><summary><span class="appointment-summary-main"><strong>${escapeHtml(m?.full_name||x.external_member_name||"Member unavailable")}</strong><small>${escapeHtml(g?.group_name||"Group unavailable")} • ${escapeHtml(x.position||"Member")}</small></span><span class="appointment-status ${x.approval_status==="pending"?"is-pending":""}">${escapeHtml(String(x.approval_status||"").toUpperCase())}</span><span class="appointment-expand-label">Tap to view full details</span></summary><div class="appointment-record-details">${details.map(([k,v])=>`<div class="appointment-detail"><small>${escapeHtml(k)}</small><span>${escapeHtml(v||"—")}</span></div>`).join("")}${canDecide?`<div class="appointment-decision-actions"><button type="button" class="primary" data-group-decision="approved" data-group-membership-id="${escapeHtml(x.id)}">Approve</button><button type="button" class="danger" data-group-decision="rejected" data-group-membership-id="${escapeHtml(x.id)}">Reject</button></div>`:""}</div></details></article>`;
 };
 const pending=vdcGroupMemberships.filter(x=>x.approval_status==="pending"),history=vdcGroupMemberships.filter(x=>x.approval_status!=="pending");
 $("#groupPendingList").innerHTML=pending.length?pending.map(card).join():`<p class="empty-state">No group appointments are awaiting approval.</p>`;
 $("#groupHistoryList").innerHTML=history.length?history.map(card).join():`<p class="empty-state">No completed group membership decisions yet.</p>`;
 message.textContent="VDC group register loaded. Group membership appointments require independent Chairperson approval.";
}
async function saveVdcGroupDetails(event){
 event?.preventDefault?.();
 const message=$("#groupEditMessage")||$("#groupsMessage"),form=$("#vdcGroupEditForm"),button=$("#saveVdcGroupChangesBtn");
 if(!message){alert("The group status message area is missing. Please refresh Preview.");return;}
 if(!canManageGroups||!selectedVdcGroupId){message.textContent="Your account does not currently have permission to manage VDC groups.";return;}
 const name=$("#groupEditName").value.trim();
 if(!name){message.textContent="Enter a group name before saving.";$("#groupEditName").focus();return;}
 if(vdcGroups.some(g=>g.id!==selectedVdcGroupId&&g.group_name.trim().toLowerCase()===name.toLowerCase())){message.textContent="Another group already uses that name.";return;}
 const payload={group_name:name,group_category:$("#groupEditCategory").value,description:$("#groupEditDescription").value.trim()||null,mandate:$("#groupEditMandate").value.trim()||null,date_established:$("#groupEditEstablished").value||null,status:$("#groupEditStatus").value};
 if(!payload.group_category||!payload.status){message.textContent="Please select a valid group type and status.";return;}
 if(!confirmActionReview("Save VDC group changes",Object.entries(payload).map(([k,v])=>[k.replace(/_/g," "),v])))return;
  if(!beginAction(button,"Saving…"))return;message.textContent="Saving group details...";
 try{
  const {data,error}=await supabaseClient.from("vdc_groups").update(payload).eq("id",selectedVdcGroupId).eq("vdc_id",currentVdcId).select("id").maybeSingle();
  if(error||!data){const detail=error?.message||"No matching authorised group record was updated.";message.textContent="Group details were not saved: "+detail;finishAction(button,"error","Group details were not saved. "+detail);return;}
  await loadVdcGroups();renderVdcGroupDetail(selectedVdcGroupId);
  message.textContent="Saved successfully. The group details and status have been updated; existing membership history is preserved.";
  finishAction(button,"success","Group details saved successfully.");
 }catch(error){
  console.error("Group details save failed",error);
  message.textContent="Group details could not be saved: "+(error?.message||String(error));
  finishAction(button,"error","Group details could not be saved. "+(error?.message||String(error)));
 }finally{if(button.dataset.actionBusy==="true")finishAction(button,"error","Group details were not confirmed. Please review the message and retry.");}
}
function renderVdcGroupDetail(groupId){
 const group=vdcGroups.find(g=>g.id===groupId);if(!group)return;selectedVdcGroupId=groupId;
 const esc=escapeHtml;
 $("#groupDetailSummary").innerHTML="<h3>"+esc(group.group_name)+"</h3><p>"+esc(String(group.group_category||"group").replace(/_/g," "))+" • "+esc(group.status)+"</p><p>"+esc(group.description||"No description recorded.")+"</p>"+(group.mandate?"<p><strong>Mandate / responsibilities:</strong> "+esc(group.mandate)+"</p>":"")+"<div class=\"group-detail-count\">"+vdcGroupMemberships.filter(x=>x.group_id===groupId&&x.approval_status==="approved"&&x.is_active&&(!x.end_date||x.end_date>=today())).length+" current approved participant(s)</div>";
 $("#groupEditSection").hidden=!canManageGroups;
 $("#groupEditName").value=group.group_name||"";
 $("#groupEditCategory").value=group.group_category||"other";
 $("#groupEditDescription").value=group.description||"";
 $("#groupEditMandate").value=group.mandate||"";
 $("#groupEditEstablished").value=group.date_established||"";
 $("#groupEditStatus").value=group.status||"active";
 const editForm=$("#vdcGroupEditForm");if(editForm)editForm.onsubmit=event=>{event.preventDefault();saveVdcGroupDetails(event);};
 $("#membershipGroupsSection").hidden=true;$("#groupMembersPage").hidden=true;$("#membership .module-subnav").hidden=true;$("#groupDetailPage").hidden=false;
 $("#groupDetailPageTitle").textContent=group.group_name;$("#viewGroupMembersBtn").textContent="View Members & Membership Records";
}
function renderVdcGroupMembers(){
 const group=vdcGroups.find(g=>g.id===selectedVdcGroupId);if(!group)return;
 const esc=escapeHtml,records=vdcGroupMemberships.filter(x=>x.group_id===selectedVdcGroupId);
 const current=records.filter(x=>x.approval_status==="approved"&&x.is_active&&(!x.end_date||x.end_date>=today()));
 const history=records.filter(x=>x.approval_status!=="pending"&&current.indexOf(x)===-1);
 const nameFor=x=>{const m=membershipMembers.find(y=>y.id===x.member_id);return m?m.full_name:(x.external_member_name||"Member details unavailable");};
 const cardFor=x=>{const m=membershipMembers.find(y=>y.id===x.member_id);let s="<article class=\"group-person-card\"><strong>"+esc(nameFor(x))+"</strong><small>"+esc((m&&m.membership_id)||(x.external_member_name?"Community participant — not a formal VDC member":"Membership ID unavailable"))+" • "+esc(x.position||"Member")+"</small><span>Start: "+esc(x.start_date||"Not recorded")+" • End: "+esc(x.end_date||"Not specified")+"</span>";if(x.notes)s+="<p>"+esc(x.notes)+"</p>";return s+"</article>";};
 $("#groupMembersPageTitle").textContent=group.group_name+" — Members";
 $("#groupMembersPageCount").textContent=current.length+" current approved participant(s)";
 $("#groupDetailMembers").innerHTML=current.length?current.map(cardFor).join(""):"<p class=\"empty-state\">No current approved participants are recorded in this group.</p>";
 $("#groupDetailHistory").innerHTML=history.length?history.map(x=>{const m=membershipMembers.find(y=>y.id===x.member_id);return "<article class=\"group-person-card\"><strong>"+esc(nameFor(x))+"</strong><small>"+esc(x.position||"Member")+" • "+esc(String(x.approval_status||"").toUpperCase())+"</small><span>Start: "+esc(x.start_date||"Not recorded")+" • End: "+esc(x.end_date||"Not specified")+"</span>"+(x.approval_notes?"<p>Decision: "+esc(x.approval_notes)+"</p>":"")+(x.notes?"<p>"+esc(x.notes)+"</p>":"")+"</article>";}).join(""):"<p class=\"empty-state\">No previous group membership records.</p>";
 $("#groupDetailPage").hidden=true;$("#groupMembersPage").hidden=false;$("#addMemberToCurrentGroupBtn").hidden=!canManageGroups;
}
function closeVdcGroupMembers(){if(!selectedVdcGroupId)return;$("#groupMembersPage").hidden=true;$("#groupDetailPage").hidden=false;}
function closeVdcGroupDetail(){selectedVdcGroupId=null;$("#groupMembersPage").hidden=true;$("#groupDetailPage").hidden=true;$("#membership .module-subnav").hidden=false;setModuleSubpage("membership","groups");}
async function createVdcGroup(event){
 event.preventDefault();if(!canManageGroups)return;
 const name=$("#vdcGroupName").value.trim();
 if(!name){$("#groupsMessage").textContent="Enter a group name.";return;}
 if(vdcGroups.some(g=>g.group_name.trim().toLowerCase()===name.toLowerCase())){$("#groupsMessage").textContent="A group with that name already exists.";return;}
 if(!confirmActionReview("Create VDC group",[["Group name",name],["Group type",$("#vdcGroupCategory").value],["Description",$("#vdcGroupDescription").value.trim()],["Mandate",$("#vdcGroupMandate").value.trim()],["Date established",$("#vdcGroupEstablished").value],["Status","Active"]]))return;
  const button=$("#vdcGroupForm").querySelector('button[type="submit"]');if(!beginAction(button,"Saving…"))return;
 try{
  const payload={vdc_id:currentVdcId,group_name:name,group_category:$("#vdcGroupCategory").value,description:$("#vdcGroupDescription").value.trim()||null,mandate:$("#vdcGroupMandate").value.trim()||null,date_established:$("#vdcGroupEstablished").value||null,status:"active"};
  const {error}=await supabaseClient.from("vdc_groups").insert(payload);
  if(error){$("#groupsMessage").textContent="Group not saved: "+error.message;finishAction(button,"error","Group not saved. "+error.message);return;}
  $("#vdcGroupForm").reset();$("#groupsMessage").textContent="Group saved successfully.";finishAction(button,"success","Group saved successfully.");await loadVdcGroups();
 }catch(error){$("#groupsMessage").textContent="Group not saved: "+(error?.message||String(error));finishAction(button,"error","Group not saved. "+(error?.message||String(error)));}
}
function syncGroupMemberType(){
 const type=$("#groupMemberType").value;
 const memberField=$("#groupMemberPersonField"),externalField=$("#groupExternalMemberField");
 const memberSelect=$("#groupMemberPerson"),externalInput=$("#groupExternalMemberName");
 memberField.hidden=type!=="vdc_member";externalField.hidden=type!=="community_participant";
 memberSelect.required=type==="vdc_member";externalInput.required=type==="community_participant";
}
async function submitGroupMembership(event){
 event.preventDefault();if(!canManageGroups)return;
 const groupId=$("#groupMemberGroup").value,type=$("#groupMemberType").value;
 const memberId=type==="vdc_member"?$("#groupMemberPerson").value:null;
 const externalName=type==="community_participant"?$("#groupExternalMemberName").value.trim():null;
 if(!groupId||(!memberId&&!externalName)){$("#groupsMessage").textContent="Select an active group and enter the required member details.";return;}
 const duplicate=vdcGroupMemberships.some(x=>{
  if(x.group_id!==groupId||x.approval_status==="rejected"||(x.end_date!==null&&x.end_date<today()))return false;
  return memberId?x.member_id===memberId:(!x.member_id&&(x.external_member_name||"").trim().toLowerCase()===externalName.toLowerCase());
 });
 if(duplicate){$("#groupsMessage").textContent="This person already has a pending or current appointment in that group.";return;}
 const start=$("#groupMemberStartDate").value,end=$("#groupMemberEndDate").value||null;
 if(!start||(end&&end<start)){$("#groupsMessage").textContent="Check the group appointment dates.";return;}
 const group=vdcGroups.find(g=>g.id===groupId), member=memberId?membershipMembers.find(m=>m.id===memberId):null; if(!confirmActionReview("Submit group membership appointment",[["Group",group?.group_name||"Selected group"],["Person",member?.full_name||externalName],["Person type",type],["Position",$("#groupMemberPosition").value.trim()||"Member"],["Start date",start],["End date",end],["Notes",$("#groupMemberNotes").value.trim()]]))return;
  const button=$("#vdcGroupMemberForm").querySelector('button[type="submit"]');if(!beginAction(button,"Submitting…"))return;
 try{
  const payload={vdc_id:currentVdcId,group_id:groupId,member_id:memberId,external_member_name:externalName,position:$("#groupMemberPosition").value.trim()||"Member",start_date:start,end_date:end,notes:$("#groupMemberNotes").value.trim()||null,approval_status:"pending",approved_by:null,approved_at:null};
  const {error}=await supabaseClient.from("vdc_group_members").insert(payload);
  if(error){$("#groupsMessage").textContent="Group appointment not submitted: "+error.message;finishAction(button,"error","Appointment not submitted. "+error.message);return;}
  $("#vdcGroupMemberForm").reset();$("#groupMemberType").value="vdc_member";syncGroupMemberType();$("#groupMemberPosition").value="Member";$("#groupMemberStartDate").value=today();
  $("#groupsMessage").textContent="Group appointment submitted for independent approval.";finishAction(button,"success","Appointment submitted for independent approval.");await loadVdcGroups();
 }catch(error){$("#groupsMessage").textContent="Group appointment not submitted: "+(error?.message||String(error));finishAction(button,"error","Appointment not submitted. "+(error?.message||String(error)));}
}
async function decideGroupMembership(id,decision,button){
 if(!canApproveGroupAppointments||!id)return;
 let notes=null;
 if(decision==="rejected"){notes=prompt("Enter the written reason for rejecting this group appointment:");if(!notes||!notes.trim())return;}
 if(!confirm(decision==="approved"?"Approve this group membership appointment?":"Confirm rejection of this group membership appointment?"))return;
 if(!beginAction(button,decision==="approved"?"Approving…":"Rejecting…"))return;
 try{
  const {error}=await supabaseClient.rpc("decide_vdc_group_appointment",{p_membership_id:id,p_decision:decision,p_notes:notes});
  if(error)throw error;
  $("#groupsMessage").textContent="Group appointment "+decision+". Decision recorded.";
  finishAction(button,"success","Group appointment "+decision+" successfully.");
  await loadVdcGroups();
 }catch(error){
  const message=error?.message||"Unexpected decision error.";
  $("#groupsMessage").textContent="Group appointment decision not saved: "+message;
  finishAction(button,"error","Group appointment decision failed. "+message);
 }
}
$("#vdcGroupForm").addEventListener("submit",createVdcGroup);
// Save handler is attached when the group detail screen is rendered.
$("#groupMemberType").addEventListener("change",syncGroupMemberType);
$("#vdcGroupMemberForm").addEventListener("submit",submitGroupMembership);
document.addEventListener("input",e=>{const form=e.target instanceof Element?e.target.closest("#vdcGroupEditForm"):null;if(form){const b=$("#saveVdcGroupChangesBtn");if(b){b.textContent="Save group changes";b.classList.remove("is-saved");}}});
document.addEventListener("click",async e=>{
 const target=e.target instanceof Element?e.target:null;if(!target)return;
 const saveGroup=target.closest("#saveVdcGroupChangesBtn");
 if(saveGroup){e.preventDefault();e.stopPropagation();await saveVdcGroupDetails(e);return;}
 const open=target.closest("#membershipGroupsSection [data-open-group]");
 if(open){e.preventDefault();renderVdcGroupDetail(open.dataset.openGroup);return;}
 if(target.closest("#backToGroupsBtn")){e.preventDefault();closeVdcGroupDetail();return;}
 if(target.closest("#viewGroupMembersBtn")){e.preventDefault();renderVdcGroupMembers();return;}
 if(target.closest("#backToGroupDetailsBtn")){e.preventDefault();closeVdcGroupMembers();return;}
 if(target.closest("#addMemberToCurrentGroupBtn")){e.preventDefault();const id=selectedVdcGroupId;closeVdcGroupDetail();if(id)$("#groupMemberGroup").value=id;setModuleSubpage("membership","groups");$("#vdcGroupMemberForm").scrollIntoView({behavior:"smooth",block:"start"});$("#groupMemberPerson").focus();return;}
 const b=target.closest("#membershipGroupsSection [data-group-decision]");if(b)await decideGroupMembership(b.dataset.groupMembershipId,b.dataset.groupDecision,b);
 });
 async function submitMembershipApplication(e){
 e.preventDefault();if(!canManageMembership||!currentVdcId||!currentUser?.id)return;
 if(!confirmActionReview("Submit membership application",[["Full name",$("#applicationFullName").value.trim()],["Phone",$("#applicationPhone").value.trim()],["Email",$("#applicationEmail").value.trim()],["Category",$("#applicationCategory").value],["Residential status",$("#applicationResidentialStatus").value],["Current residence",$("#applicationResidence").value.trim()],["Village connection",$("#applicationVillageConnection").value.trim()]]))return;
  const btn=$("#membershipApplicationForm").querySelector('button[type="submit"]');if(!beginAction(btn,"Submitting…"))return;
 try{
  const {error}=await supabaseClient.from("membership_applications").insert({full_name:$("#applicationFullName").value.trim(),phone:$("#applicationPhone").value.trim()||null,email:$("#applicationEmail").value.trim()||null,category:$("#applicationCategory").value,residential_status:$("#applicationResidentialStatus").value||null,current_residence:$("#applicationResidence").value.trim()||null,village_connection:$("#applicationVillageConnection").value.trim()||null,application_status:"pending",vdc_id:currentVdcId,submitted_by:currentUser.id,applicant_user_id:null});
  if(error){$("#membershipApplicationMessage").textContent="Application not saved: "+error.message;finishAction(btn,"error","Application not submitted. "+error.message);return;}
  $("#membershipApplicationMessage").textContent="Application submitted successfully.";finishAction(btn,"success","Membership application submitted successfully.");$("#membershipApplicationForm").reset();$("#membershipApplicationDialog").close();await loadMembershipApplications();
 }catch(error){$("#membershipApplicationMessage").textContent="Application not saved: "+(error?.message||String(error));finishAction(btn,"error","Application not submitted. "+(error?.message||String(error)));}
}
async function submitOfficerAppointment(e){
 e.preventDefault();if(!canManageMembership||!currentVdcId)return;
 const memberId=$("#appointmentMember").value,type=$("#appointmentPositionType").value;
 const roleId=type==="standard"?$("#appointmentRole").value:null;
 const customPositionId=type==="custom"?$("#appointmentCustomPosition").value:null;
 if(!memberId||(!roleId&&!customPositionId)){ $("#membershipMessage").textContent="Select an approved member and a valid position.";return; }
 const member=membershipMembers.find(m=>m.id===memberId), role=type==="standard"?membershipRoles.find(r=>r.id===roleId):membershipCustomPositions.find(p=>p.id===customPositionId); if(!confirmActionReview("Submit officer appointment",[["Member",member?.full_name||"Selected member"],["Position",role?.role_name||role?.position_name||"Selected position"],["Start date",$("#appointmentStartDate").value||today()],["End date",$("#appointmentEndDate").value],["Reference",$("#appointmentReference").value.trim()],["Notes",$("#appointmentNotes").value.trim()],["Record classification","PREVIEW TEST — NOT an official VDC appointment"],["Next step","Independent approval is required; preview approval will not activate an official role"]]))return;
  const btn=$("#officerAppointmentForm").querySelector('button[type="submit"]');if(!beginAction(btn,"Submitting…"))return;
 try{
  const {error}=await supabaseClient.from("vdc_officer_appointments").insert({
   member_id:memberId,role_id:roleId,custom_position_id:customPositionId,vdc_id:currentVdcId,
   source_vacancy_id:$("#appointmentSourceVacancy").value||null,
   start_date:$("#appointmentStartDate").value||today(),end_date:$("#appointmentEndDate").value||null,
   appointment_reference:$("#appointmentReference").value.trim()||null,notes:$("#appointmentNotes").value.trim()||null,
   record_scope:"preview_test"
  });
  if(error){$("#membershipMessage").textContent="Appointment request not saved: "+error.message;finishAction(btn,"error","Appointment not submitted. "+error.message);return;}
  $("#officerAppointmentForm").reset();$("#appointmentStartDate").value=today();$("#membershipMessage").textContent="Appointment submitted and is awaiting independent approval. No role permissions are activated until approval.";finishAction(btn,"success","Officer appointment submitted for independent approval.");await loadOfficerAssignments();
 }catch(error){$("#membershipMessage").textContent="Appointment request not saved: "+(error?.message||String(error));finishAction(btn,"error","Appointment not submitted. "+(error?.message||String(error)));}
}
async function saveCustomPosition(e){
 e.preventDefault();if(!canManageMembership||!currentVdcId)return;
 const name=$("#customPositionName").value.trim();if(!name)return;
 if(!confirmActionReview("Create custom VDC position",[["Position name",name],["Description",$("#customPositionDescription").value.trim()],["System permissions","None are granted automatically"]]))return;
  const btn=$("#customPositionForm").querySelector('button[type="submit"]');if(!beginAction(btn,"Saving…"))return;
 try{
  const {error}=await supabaseClient.from("vdc_custom_positions").insert({vdc_id:currentVdcId,position_name:name,description:$("#customPositionDescription").value.trim()||null});
  if(error){$("#membershipMessage").textContent="Position not saved: "+error.message;finishAction(btn,"error","Position not saved. "+error.message);return;}
  $("#customPositionForm").reset();$("#membershipMessage").textContent="New VDC position created. It carries no system permissions unless separately authorised through the role-permissions process.";finishAction(btn,"success","VDC position saved successfully.");await loadMembershipRoles();
 }catch(error){$("#membershipMessage").textContent="Position not saved: "+(error?.message||String(error));finishAction(btn,"error","Position not saved. "+(error?.message||String(error)));}
}
async function decideOfficerAppointment(id,decision,button){
 if(!canApproveMembership||!id)return;
 const comments=$("#officerAppointmentReviewComments").value.trim();
 if(decision==="rejected"&&!comments){$("#officerAppointmentReviewMessage").textContent="A written reason is required before rejection.";return;}
 const promptText=decision==="approved"?"Recording approval…":"Recording rejection…";
 if(!beginAction(button,decision==="approved"?"Approving…":"Rejecting…"))return;
 $("#officerAppointmentReviewMessage").textContent=promptText+" Please wait for the database confirmation.";
 try{
  const {data,error}=await supabaseClient.rpc("record_officer_appointment_decision",{p_appointment_id:id,p_decision:decision,p_comments:decision==="rejected"?comments:null});
  if(error){$("#officerAppointmentReviewMessage").textContent="Decision not recorded: "+error.message;finishAction(button,"error","Appointment decision not recorded. "+error.message);return;}
  $("#officerAppointmentReviewDialog").close();
  $("#membershipMessage").textContent="Appointment "+data+". The decision and officer identity have been recorded.";
  finishAction(button,"success","Appointment "+data+" successfully.");await loadOfficerAssignments();
 }catch(error){$("#officerAppointmentReviewMessage").textContent="Decision not recorded: "+(error?.message||String(error));finishAction(button,"error","Appointment decision not recorded. "+(error?.message||String(error)));}
}
$("#refreshMembershipBtn").addEventListener("click",async()=>{await Promise.all([loadMembershipMembers(),loadMembershipApplications(),loadMembershipRoles(),loadOfficerAssignments()]);if(canViewGroups)await loadVdcGroups();});
$("#membersList").addEventListener("click",e=>{const b=e.target.closest("[data-open-member]");if(b)openMembershipProfile(b.dataset.openMember);});
$("#membershipSearch").addEventListener("input",renderMembershipMembers); $("#membershipStatusFilter").addEventListener("change",renderMembershipMembers); $("#membershipCategoryFilter").addEventListener("change",renderMembershipMembers);
$("#printMembershipRegisterBtn").addEventListener("click",()=>{
 const q=(($("#membershipSearch")?.value)||"").trim().toLowerCase();
 const statusFilter=$("#membershipStatusFilter")?.value||"all";
 const categoryFilter=$("#membershipCategoryFilter")?.value||"all";
 const rows=membershipMembers.filter(m=>{
  const searchable=[m.full_name,m.membership_id,m.phone,m.email,m.category,m.status].join(" ").toLowerCase();
  return searchable.includes(q)&&(statusFilter==="all"||m.status===statusFilter)&&(categoryFilter==="all"||m.category===categoryFilter);
 });
 if(!rows.length){$("#membershipMessage").textContent="There are no member records matching the current filters to print.";return;}
 const report=$("#membershipRegisterPrint");
 const date=new Date().toLocaleString();
 const safe=escapeHtml;
 report.innerHTML='<div class="membership-print-brand"><img src="assets/torro-bah-vdc-icon.svg" alt=""><div><h1>TORRO BAH VILLAGE DEVELOPMENT COMMITTEE</h1><p>Membership Register • Lower Baddib District • North Bank Region, The Gambia</p></div></div><div class="membership-print-meta"><strong>Membership register</strong><span>Generated: '+safe(date)+'</span><span>Records shown: '+rows.length+'</span></div><table><thead><tr><th>No.</th><th>Member name</th><th>Membership number</th><th>Category</th><th>Status</th></tr></thead><tbody>'+rows.map((m,i)=>'<tr><td>'+String(i+1)+'</td><td>'+safe(m.full_name||"")+'</td><td>'+safe(m.membership_id||"Pending")+'</td><td>'+safe(String(m.category||"Not recorded").replace(/_/g," "))+'</td><td>'+safe(m.status||"Unknown")+'</td></tr>').join("")+'</tbody></table><p class="membership-print-footnote">Confidential VDC administrative record. This printout intentionally excludes personal phone numbers, email addresses and residential details.</p>';
 document.body.classList.add("printing-membership-register");
 const cleanup=()=>{document.body.classList.remove("printing-membership-register");window.removeEventListener("afterprint",cleanup);};
 window.addEventListener("afterprint",cleanup);
 window.print();
 setTimeout(cleanup,1500);
});
$("#newMembershipApplicationBtn").addEventListener("click",()=>{$("#membershipApplicationForm").reset();$("#membershipApplicationDialog").showModal();});
$("#closeMembershipApplication").addEventListener("click",()=>$("#membershipApplicationDialog").close());
$("#cancelMembershipApplication").addEventListener("click",()=>$("#membershipApplicationDialog").close());
$("#membershipApplicationForm").addEventListener("submit",submitMembershipApplication);
$("#membershipApplicationsList").addEventListener("click",e=>{const b=e.target.closest("[data-review-membership]");if(b)openMembershipReview(b.dataset.reviewMembership);});
$("#closeMembershipReview").addEventListener("click",()=>$("#membershipReviewDialog").close());
$("#approveMembershipApplication").addEventListener("click",()=>recordMembershipDecision("approved"));
$("#rejectMembershipApplication").addEventListener("click",()=>recordMembershipDecision("rejected"));
$("#officerAppointmentForm").addEventListener("submit",submitOfficerAppointment);
$("#backToMemberRegisterBtn").addEventListener("click",closeMembershipProfile);
$("#membershipCardsList").addEventListener("click",e=>{const b=e.target.closest("[data-preview-membership-card]");if(b)previewMembershipCard(b.dataset.previewMembershipCard);});
$("#membershipCardHistory").addEventListener("click",e=>{const b=e.target.closest("[data-view-issued-card]");if(b)viewIssuedMembershipCard(b.dataset.viewIssuedCard);});
$("#issueMembershipCardBtn").addEventListener("click",issueMembershipCard);
$("#printMembershipCardBtn").addEventListener("click",()=>{if(currentIssuedMembershipCard)window.print();});

$("#toggleMemberProfileEditBtn").addEventListener("click",()=>{if(!canManageMembership)return;const section=$("#memberProfileEditSection"),opening=section.hidden;section.hidden=!opening;$("#toggleMemberProfileEditBtn").setAttribute("aria-expanded",String(opening));$("#toggleMemberProfileEditBtn").textContent=opening?"Close member management":"Manage member record";});
$("#memberProfileForm").addEventListener("submit",saveMemberProfile);
$("#memberPhotoForm").addEventListener("submit",uploadMemberPhoto);
$("#customPositionForm").addEventListener("submit",saveCustomPosition);
$("#appointmentPositionType").addEventListener("change",()=>{
 const custom=$("#appointmentPositionType").value==="custom";
 $("#standardRoleField").hidden=custom;$("#customPositionField").hidden=!custom;
 $("#appointmentRole").required=!custom;$("#appointmentCustomPosition").required=custom;
});
$("#officerAppointmentsSection").addEventListener("click",e=>{
 const b=e.target.closest("[data-review-appointment]");
 if(b)openOfficerAppointmentReview(b.dataset.reviewAppointment);
});
$("#officerAppointmentReviewClose")?.addEventListener("click",()=>$("#officerAppointmentReviewDialog")?.close());
$("#officerAppointmentReviewApprove")?.addEventListener("click",()=>{const dialog=$("#officerAppointmentReviewDialog");const button=$("#officerAppointmentReviewApprove");if(dialog&&button)decideOfficerAppointment(dialog.dataset.appointmentId,"approved",button);});
$("#officerAppointmentReviewReject")?.addEventListener("click",()=>{const dialog=$("#officerAppointmentReviewDialog");const button=$("#officerAppointmentReviewReject");if(dialog&&button)decideOfficerAppointment(dialog.dataset.appointmentId,"rejected",button);});

async function initializeApprovalPanel(user) {
  const tab = $("#approvalsTab");
  const message = $("#approvalMessage");
  const list = $("#pendingAccountsList");
  // Show the tab to signed-in users so permission/deployment problems are visible.
  // Pending applicant data and approval actions remain permission-gated below.
  tab.hidden = false;
  list.innerHTML = "";
  message.textContent = "Checking approval permissions...";

  const { data: allowed, error: permissionError } = await supabaseClient.rpc(
    "has_permission",
    { requested_permission: "approve_accounts" }
  );
  if (permissionError || allowed !== true) {
    message.textContent = "Your account does not have permission to approve accounts.";
    return;
  }

  if (!currentVdcId) {
    message.textContent = "Could not identify your VDC. Please contact the system administrator.";
    return;
  }
  tab.hidden = false;
  await loadPendingAccounts();
}



// VDC CURRENCY ADMINISTRATION — settings and append-only exchange-rate history
let vdcCurrencyCatalog = [];
let vdcEnabledCurrencies = [];
let vdcMainCurrency = null;
let mayManageVdcCurrencies = false;
let mayAuditFinance = false;
let mayViewFinances = false;

function currencyAdminMessage(message) {
  const node = $("#currencyAdminMessage");
  if (node) node.textContent = message;
}

function currencyOption(code, name) {
  return `<option value="${escapeHtml(code)}">${escapeHtml(code)} — ${escapeHtml(name)}</option>`;
}

function updatePaymentRequestAmountPrecision() {
  const currency = $("#paymentRequestCurrency")?.value;
  const precision = vdcCurrencyCatalog.find(item => item.currency_code === currency)?.minor_unit ?? 2;
  const amount = $("#paymentRequestAmount");
  if (!amount) return;
  const step = precision === 0 ? "1" : "0." + "0".repeat(Math.max(0, precision - 1)) + "1";
  amount.step = step;
  amount.min = step;
}

$("#paymentRequestCurrency")?.addEventListener("change", updatePaymentRequestAmountPrecision);

async function initializeVdcCurrencyAdmin() {
  if (!currentVdcId) {
    currencyAdminMessage("Your VDC membership could not be identified. Currency settings are unavailable.");
    return;
  }
  const [
    { data: manageAllowed, error: manageError },
    { data: auditAllowed, error: auditError },
    { data: viewAllowed, error: viewError }
  ] = await Promise.all([
    supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId, requested_permission: "manage_finances"
    }),
    supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId, requested_permission: "audit_records"
    }),
    supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId, requested_permission: "view_finances"
    })
  ]);
  mayManageVdcCurrencies = !manageError && manageAllowed === true;
  mayAuditFinance = !auditError && auditAllowed === true;
  mayViewFinances = !viewError && viewAllowed === true;

  const canViewFinanceAccounts = mayManageVdcCurrencies || mayAuditFinance || mayViewFinances;
  $("#financeAccountsSection").hidden = !canViewFinanceAccounts;
  $("#currencyAdminSection").hidden = !canViewFinanceAccounts;
  $("#paymentRequestEntrySection").hidden = !mayManageVdcCurrencies;
  $("#financeTransactionEntrySection").hidden = !mayManageVdcCurrencies;

  const { data: catalog, error: catalogError } = await supabaseClient
    .from("currency_catalog")
    .select("currency_code,currency_name,minor_unit")
    .eq("is_active", true)
    .order("currency_code");
  if (catalogError) {
    currencyAdminMessage("Currency catalogue could not be loaded. Check database migration and read permissions.");
    return;
  }
  vdcCurrencyCatalog = catalog || [];

  if (!mayManageVdcCurrencies && !mayAuditFinance && !mayViewFinances) {
    vdcMainCurrency = null;
    vdcEnabledCurrencies = [];
    $("#financeAccountsSection").hidden = false;
    $("#currencyAdminSection").hidden = false;
    $("#bankAccountForm").hidden = true;
    $("#cashbookForm").hidden = true;
    $("#financeAccountsMessage").textContent = "Restricted area: bank account and cashbook details are available only to authorised finance officers, the Auditor and officers with read-only finance access.";
    $("#bankAccountsList").innerHTML = "";
    $("#cashbooksList").innerHTML = "";
    $("#currencyAdminSection").querySelectorAll(".form-grid,.form-actions,h4").forEach(node=>{node.hidden=true;});
    currencyAdminMessage("Restricted area: currency settings and exchange-rate history are available only to authorised finance officers and the Auditor.");
    $("#paymentRequestCurrency").innerHTML = '<option value="">Not available for this role</option>';
    $("#paymentRequestCurrency").disabled = true;
    $("#submitPaymentRequestBtn").disabled = true;
    return;
  }

  const [{ data: settings, error: settingsError }, { data: enabled, error: enabledError }] = await Promise.all([
    supabaseClient.from("vdc_currency_settings").select("main_currency").eq("vdc_id", currentVdcId).maybeSingle(),
    supabaseClient.from("vdc_enabled_currencies").select("currency_code,is_enabled,enabled_at").eq("vdc_id", currentVdcId).eq("is_enabled", true).order("currency_code")
  ]);
  if (settingsError || enabledError) {
    currencyAdminMessage("VDC currency settings are not visible to this account. Check finance permissions and database policies.");
    return;
  }
  vdcMainCurrency = settings?.main_currency || null;
  vdcEnabledCurrencies = enabled || [];

  const paymentCurrencySelect = $("#paymentRequestCurrency");
  if (paymentCurrencySelect) {
    const previousCurrency = paymentCurrencySelect.value;
    paymentCurrencySelect.innerHTML = '<option value="">Select an enabled currency</option>' +
      vdcEnabledCurrencies.map(row => {
        const item = vdcCurrencyCatalog.find(c => c.currency_code === row.currency_code);
        return currencyOption(row.currency_code, item?.currency_name || row.currency_code);
      }).join("");
    const defaultCurrency = vdcEnabledCurrencies.some(row => row.currency_code === previousCurrency)
      ? previousCurrency
      : (vdcEnabledCurrencies.some(row => row.currency_code === vdcMainCurrency)
        ? vdcMainCurrency
        : (vdcEnabledCurrencies[0]?.currency_code || ""));
    paymentCurrencySelect.value = defaultCurrency;
    paymentCurrencySelect.disabled = !mayManageVdcCurrencies || !vdcMainCurrency || !vdcEnabledCurrencies.length;
    updatePaymentRequestAmountPrecision();
  }
  $("#submitPaymentRequestBtn").disabled = !mayManageVdcCurrencies || !vdcMainCurrency || !vdcEnabledCurrencies.length;

  $("#currencyCatalogSelect").innerHTML = vdcCurrencyCatalog
    .filter(c => !vdcEnabledCurrencies.some(e => e.currency_code === c.currency_code))
    .map(c => currencyOption(c.currency_code, c.currency_name)).join("");
  $("#mainCurrencySelect").innerHTML = vdcEnabledCurrencies.map(e => {
    const c = vdcCurrencyCatalog.find(x => x.currency_code === e.currency_code);
    return currencyOption(e.currency_code, c?.currency_name || e.currency_code);
  }).join("");
  if (vdcMainCurrency) $("#mainCurrencySelect").value = vdcMainCurrency;

  for (const id of ["rateSourceCurrency", "rateTargetCurrency"]) {
    $(`#${id}`).innerHTML = vdcEnabledCurrencies.map(e => {
      const c = vdcCurrencyCatalog.find(x => x.currency_code === e.currency_code);
      return currencyOption(e.currency_code, c?.currency_name || e.currency_code);
    }).join("");
  }
  if ($("#rateTargetCurrency").options.length > 1) $("#rateTargetCurrency").selectedIndex = 1;

  for (const id of ["enableCurrencyBtn", "saveMainCurrencyBtn", "saveExchangeRateBtn"]) {
    $(`#${id}`).disabled = !mayManageVdcCurrencies;
  }
  $("#currencyCatalogSelect").disabled = !mayManageVdcCurrencies || $("#currencyCatalogSelect").options.length === 0;
  $("#mainCurrencySelect").disabled = !mayManageVdcCurrencies || vdcEnabledCurrencies.length === 0;
  $("#rateSourceCurrency").disabled = !mayManageVdcCurrencies || vdcEnabledCurrencies.length < 2;
  $("#rateTargetCurrency").disabled = !mayManageVdcCurrencies || vdcEnabledCurrencies.length < 2;
  for (const id of ["exchangeRateValue", "exchangeRateEffectiveAt", "exchangeRateSource", "exchangeRateReference"]) {
    $("#"+id).disabled = !mayManageVdcCurrencies;
  }

  $("#enabledCurrenciesList").innerHTML = vdcEnabledCurrencies.length
    ? vdcEnabledCurrencies.map(e => {
        const c = vdcCurrencyCatalog.find(x => x.currency_code === e.currency_code);
        return `<article class="record-card finance-account-card"><strong>${escapeHtml(e.currency_code)} — ${escapeHtml(c?.currency_name || e.currency_code)}</strong><div class="finance-account-rows"><div><small>Currency code</small><span>${escapeHtml(e.currency_code)}</span></div><div><small>VDC setting</small><span>${e.currency_code === vdcMainCurrency ? "Main currency" : "Enabled currency"}</span></div></div></article>`;
      }).join("")
    : '<p class="hint">No currencies have been enabled for this VDC yet.</p>';

  if (!mayManageVdcCurrencies) {
    currencyAdminMessage("Read-only audit access. Only the Treasurer can change currency settings or exchange rates.");
  } else if (!vdcEnabledCurrencies.length) {
    currencyAdminMessage("No currencies are enabled yet. Enable the VDC's approved main currency first.");
  } else if (!vdcMainCurrency) {
    currencyAdminMessage("Currencies are loaded. Select and save the VDC main currency.");
  } else {
    currencyAdminMessage(`Main currency: ${vdcMainCurrency}. ${vdcEnabledCurrencies.length} currency/currencies enabled.`);
  }
  await loadVdcExchangeRates();
  await loadFinanceAccounts();
}

// VDC BANK ACCOUNTS AND CASHBOOKS — account currency is validated by database triggers
async function loadFinanceAccounts() {
  if (!currentVdcId) return;
  $("#bankAccountForm").hidden = !mayManageVdcCurrencies;
  $("#cashbookForm").hidden = !mayManageVdcCurrencies;
  if (!mayManageVdcCurrencies && !mayAuditFinance && !mayViewFinances) {
    $("#financeAccountsSection").hidden = false;
    $("#financeAccountsMessage").textContent = "Restricted area: bank account and cashbook details are available only to authorised finance officers, the Auditor and officers with read-only finance access.";
    $("#bankAccountsList").innerHTML = "";
    $("#cashbooksList").innerHTML = "";
    return;
  }
  const message = $("#financeAccountsMessage");
  const enabledCodes = vdcEnabledCurrencies.map(row => row.currency_code);
  for (const id of ["bankAccountCurrency", "cashbookCurrency"]) {
    $(`#${id}`).innerHTML = enabledCodes.map(code => {
      const item = vdcCurrencyCatalog.find(c => c.currency_code === code);
      return currencyOption(code, item?.currency_name || code);
    }).join("");
    $(`#${id}`).disabled = !mayManageVdcCurrencies || !enabledCodes.length;
  }
  $("#saveBankAccountBtn").disabled = !mayManageVdcCurrencies || !enabledCodes.length;
  $("#saveCashbookBtn").disabled = !mayManageVdcCurrencies || !enabledCodes.length;

  const [{ data: banks, error: bankError }, { data: books, error: bookError }] = await Promise.all([
    supabaseClient.from("vdc_bank_accounts")
      .select("id,account_name,bank_name,account_name_on_bank,account_number,currency,opening_balance,opening_date,is_active")
      .eq("vdc_id", currentVdcId).order("account_name"),
    supabaseClient.from("vdc_cashbooks")
      .select("id,cashbook_name,purpose,currency,opening_balance,opening_date,is_active")
      .eq("vdc_id", currentVdcId).order("cashbook_name")
  ]);
  if (bankError || bookError) {
    message.textContent = "Account details are restricted or unavailable for this role. Account creation requires manage-finances permission.";
    $("#bankAccountsList").innerHTML = "";
    $("#cashbooksList").innerHTML = "";
    return;
  }
  $("#bankAccountsList").innerHTML = banks?.length ? banks.map(row => {
    const suffix = row.account_number ? "•••• " + String(row.account_number).slice(-4) : "Not recorded";
    return `<article class="record-card finance-account-card">
      <strong>${escapeHtml(row.account_name)}</strong>
      <div class="finance-account-rows">
        <div><small>Bank</small><span>${escapeHtml(row.bank_name)}</span></div>
        <div><small>Account holder</small><span>${escapeHtml(row.account_name_on_bank || "Not specified")}</span></div>
        <div><small>Account number</small><span>${escapeHtml(suffix)}</span></div>
        <div><small>Currency</small><span>${escapeHtml(row.currency)}</span></div>
        <div><small>Opening balance</small><span>${escapeHtml(row.currency)} ${Number(row.opening_balance).toLocaleString()}</span></div>
        <div><small>Account status</small><span>${row.is_active ? "Active" : "Inactive"}</span></div>
      </div>
    </article>`;
  }).join("") : '<p class="hint">No bank accounts registered.</p>';
  $("#cashbooksList").innerHTML = books?.length ? books.map(row =>
    `<article class="record-card finance-account-card">
      <strong>${escapeHtml(row.cashbook_name)}</strong>
      <div class="finance-account-rows">
        <div><small>Purpose</small><span>${escapeHtml(row.purpose || "Not specified")}</span></div>
        <div><small>Currency</small><span>${escapeHtml(row.currency)}</span></div>
        <div><small>Opening balance</small><span>${escapeHtml(row.currency)} ${Number(row.opening_balance).toLocaleString()}</span></div>
        <div><small>Cashbook status</small><span>${row.is_active ? "Active" : "Inactive"}</span></div>
      </div>
    </article>`
  ).join("") : '<p class="hint">No cashbooks registered.</p>';
  message.textContent = mayManageVdcCurrencies
    ? "Accounts are loaded. New accounts can use only currencies enabled for this VDC."
    : mayViewFinances && !mayAuditFinance
      ? "Read-only access: you can view bank accounts and cashbooks but cannot create or change them."
      : "Read-only audit access: account balances and details can be viewed but not changed.";
}

$("#cashbookForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  if (!mayManageVdcCurrencies || !currentVdcId || !currentUser) return;
  const form = event.currentTarget;
  if (!form.reportValidity()) return;
  if(!confirmActionReview("Register cashbook",[["Name",$("#cashbookName").value.trim()],["Purpose",$("#cashbookPurpose").value.trim()],["Currency",$("#cashbookCurrency").value],["Opening balance",$("#cashbookOpeningBalance").value],["Opening date",$("#cashbookOpeningDate").value]]))return;
  const button = $("#saveCashbookBtn");
  if(!beginAction(button,"Saving…"))return;
  let error;
  try {
    ({ error } = await supabaseClient.from("vdc_cashbooks").insert({
      vdc_id: currentVdcId,
      cashbook_name: $("#cashbookName").value.trim(),
      purpose: $("#cashbookPurpose").value.trim() || null,
      currency: $("#cashbookCurrency").value,
      opening_balance: Number($("#cashbookOpeningBalance").value),
      opening_date: $("#cashbookOpeningDate").value || null,
      created_by: currentUser.id
    }));
  } catch (requestError) {
    const message=requestError?.message||"Unexpected database error.";
    $("#financeAccountsMessage").textContent="Cashbook was not saved: "+message;
    finishAction(button,"error","Cashbook was not saved. "+message);return;
  }
  if (error) {
    $("#financeAccountsMessage").textContent = "Cashbook was not saved: " + error.message;
    finishAction(button,"error","Cashbook was not saved. "+error.message);return;
  }
  form.reset();
  $("#cashbookOpeningBalance").value = "0";
  $("#financeAccountsMessage").textContent = "Cashbook registered successfully.";
  finishAction(button,"success","Cashbook registered successfully.");
  await loadFinanceAccounts();
});

$("#bankAccountForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  if (!mayManageVdcCurrencies || !currentVdcId || !currentUser) return;
  const form = event.currentTarget;
  const values = {
    account_name: $("#bankAccountName").value.trim(),
    bank_name: $("#bankAccountBankName").value.trim(),
    account_name_on_bank: $("#bankAccountHolder").value.trim() || null,
    account_number: $("#bankAccountNumber").value.trim() || null,
    currency: $("#bankAccountCurrency").value,
    opening_balance: Number($("#bankAccountOpeningBalance").value),
    opening_date: $("#bankAccountOpeningDate").value || null
  };
  if (!values.account_name || !values.bank_name || !values.currency || !Number.isFinite(values.opening_balance) || values.opening_balance < 0) {
    $("#financeAccountsMessage").textContent = "Complete the required bank account fields with a valid non-negative opening balance.";
    return;
  }
  if(!confirmActionReview("Register bank account",Object.entries(values).map(([key,value])=>[key.replace(/_/g," "),value])))return;
  const button = $("#saveBankAccountBtn");
  if(!beginAction(button,"Saving…"))return;
  let error;
  try {
    ({ error } = await supabaseClient.from("vdc_bank_accounts").insert({
      vdc_id: currentVdcId, ...values, created_by: currentUser.id
    }));
  } catch (requestError) {
    const message=requestError?.message||"Unexpected database error.";
    $("#financeAccountsMessage").textContent="Bank account was not saved: "+message;
    finishAction(button,"error","Bank account was not saved. "+message);return;
  }
  if (error) {
    $("#financeAccountsMessage").textContent = "Bank account was not saved: " + error.message;
    finishAction(button,"error","Bank account was not saved. "+error.message);return;
  }
  ["bankAccountName","bankAccountBankName","bankAccountHolder","bankAccountNumber","bankAccountOpeningDate"].forEach(id => $(`#${id}`).value = "");
  $("#bankAccountOpeningBalance").value = "0";
  $("#financeAccountsMessage").textContent = "Bank account registered successfully.";
  finishAction(button,"success","Bank account registered successfully.");
  await loadFinanceAccounts();
});

async function loadVdcExchangeRates() {
  const list = $("#exchangeRatesList");
  if (!currentVdcId) return;
  const { data, error } = await supabaseClient
    .from("vdc_exchange_rates")
    .select("id,source_currency,target_currency,rate,effective_at,rate_source,reference_note,recorded_at")
    .eq("vdc_id", currentVdcId)
    .order("effective_at", { ascending: false })
    .limit(50);
  if (error) {
    list.innerHTML = '<p class="hint">Exchange-rate history is not available to this account.</p>';
    return;
  }
  list.innerHTML = data?.length ? data.map(row => `
    <article class="record-card finance-account-card">
      <strong>1 ${escapeHtml(row.source_currency)} = ${escapeHtml(row.rate)} ${escapeHtml(row.target_currency)}</strong>
      <div class="finance-account-rows">
        <div><small>Effective date</small><span>${escapeHtml(new Date(row.effective_at).toLocaleString())}</span></div>
        <div><small>Rate source</small><span>${escapeHtml(row.rate_source || "Not specified")}</span></div>
        ${row.reference_note ? `<div><small>Reference note</small><span>${escapeHtml(row.reference_note)}</span></div>` : ""}
      </div>
    </article>`).join("") : '<p class="hint">No exchange rates have been recorded for this VDC.</p>';
}

$("#enableCurrencyBtn")?.addEventListener("click", async () => {
  if (!mayManageVdcCurrencies || !currentVdcId) return;
  const code = $("#currencyCatalogSelect").value;
  if (!code) { currencyAdminMessage("There are no additional currencies to enable."); return; }
  if(!confirmActionReview("Enable currency for this VDC",[["Currency",code]]))return;
  const button=$("#enableCurrencyBtn");if(!beginAction(button,"Saving…"))return;
  let currencySave; try { currencySave = await supabaseClient.from("vdc_enabled_currencies").upsert({
    vdc_id: currentVdcId, currency_code: code, is_enabled: true,
    enabled_by: currentUser.id, enabled_at: new Date().toISOString(),
    disabled_by: null, disabled_at: null
  }, { onConflict: "vdc_id,currency_code" }); } catch(requestError) { const detail=requestError?.message||String(requestError); currencyAdminMessage("Currency was not enabled: "+detail); finishAction(button,"error","Currency was not enabled. "+detail); return; }
  const { error } = currencySave;
  if (error) { currencyAdminMessage("Currency was not enabled: " + error.message);finishAction(button,"error","Currency was not enabled. "+error.message); return; }
  currencyAdminMessage(code + " enabled for this VDC.");finishAction(button,"success",code+" enabled successfully.");
  await initializeVdcCurrencyAdmin();
});

$("#saveMainCurrencyBtn")?.addEventListener("click", async () => {
  if (!mayManageVdcCurrencies || !currentVdcId) return;
  const code = $("#mainCurrencySelect").value;
  if (!code || !vdcEnabledCurrencies.some(e => e.currency_code === code)) {
    currencyAdminMessage("Choose a currency that is already enabled for this VDC.");
    return;
  }
  if(!confirmActionReview("Set VDC main currency",[["Main currency",code],["Effect","This becomes the default currency for VDC financial records"]]))return;
  const button=$("#saveMainCurrencyBtn");if(!beginAction(button,"Saving…"))return;
  let currencySave; try { currencySave = await supabaseClient.from("vdc_currency_settings").upsert({
    vdc_id: currentVdcId, main_currency: code, updated_by: currentUser.id,
    updated_at: new Date().toISOString()
  }, { onConflict: "vdc_id" }); } catch(requestError) { const detail=requestError?.message||String(requestError); currencyAdminMessage("Main currency was not saved: "+detail); finishAction(button,"error","Main currency was not saved. "+detail); return; }
  const { error } = currencySave;
  if (error) { currencyAdminMessage("Main currency was not saved: " + error.message);finishAction(button,"error","Main currency was not saved. "+error.message); return; }
  currencyAdminMessage("VDC main currency saved as " + code + ".");finishAction(button,"success","Main currency saved successfully.");
  await initializeVdcCurrencyAdmin();
});

$("#saveExchangeRateBtn")?.addEventListener("click", async () => {
  if (!mayManageVdcCurrencies || !currentVdcId) return;
  const source = $("#rateSourceCurrency").value;
  const target = $("#rateTargetCurrency").value;
  const rate = Number($("#exchangeRateValue").value);
  const effective = $("#exchangeRateEffectiveAt").value;
  const rateSource = $("#exchangeRateSource").value.trim();
  if (!source || !target || source === target || !Number.isFinite(rate) || rate <= 0 || !effective || !rateSource) {
    currencyAdminMessage("Choose two different enabled currencies and provide a positive rate, effective date/time and rate source.");
    return;
  }
  if(!confirmActionReview("Record exchange rate",[["Source currency",source],["Target currency",target],["Rate",rate],["Effective date/time",effective],["Rate source",rateSource],["Reference",$("#exchangeRateReference").value.trim()]]))return;
  const button=$("#saveExchangeRateBtn");if(!beginAction(button,"Saving…"))return;
  let rateSave; try { rateSave = await supabaseClient.from("vdc_exchange_rates").insert({
    vdc_id: currentVdcId, source_currency: source, target_currency: target,
    rate, effective_at: new Date(effective).toISOString(), rate_source: rateSource,
    reference_note: $("#exchangeRateReference").value.trim() || null,
    recorded_by: currentUser.id
  }); } catch(requestError) { const detail=requestError?.message||String(requestError); currencyAdminMessage("Exchange rate was not recorded: "+detail); finishAction(button,"error","Exchange rate was not recorded. "+detail); return; }
  const { error } = rateSave;
  if (error) { currencyAdminMessage("Exchange rate was not recorded: " + error.message);finishAction(button,"error","Exchange rate was not recorded. "+error.message); return; }
  $("#exchangeRateValue").value = "";
  $("#exchangeRateSource").value = "";
  $("#exchangeRateReference").value = "";
  currencyAdminMessage("Exchange rate recorded. Historical rates cannot be edited or deleted.");finishAction(button,"success","Exchange rate recorded successfully.");
  await loadVdcExchangeRates();
});


/* INCOME & EXPENDITURE TRANSACTIONS — draft review, independent controls and ledger posting */
let financeTransactionCache = new Map();
let financeTransactionApprovalCache = new Map();
let financeTransactionAccountLabels = new Map();
let pendingTransactionAction = null;

function transactionAccountLabel(row, type) {
  return type === "bank"
    ? `Bank: ${row.account_name} — ${row.bank_name} (${row.currency})`
    : `Cashbook: ${row.cashbook_name} (${row.currency})`;
}

async function loadFinanceTransactions() {
  const message = $("#financeTransactionsMessage");
  const list = $("#financeTransactionsList");
  const section = $("#financeTransactionsSection");
  if (!message || !list || !currentVdcId) return;

  // The Secretary General must be able to view and independently verify
  // income/expenditure transactions. Database RLS and the verification RPC
  // enforce read-only verification access without granting approval or posting.
  const transactionViewPermissions = ["manage_finances", "view_finances", "post_financial_transactions", "verify_payments", "approve_payments", "reject_payments", "audit_records"];
  const transactionViewResults = await Promise.all(transactionViewPermissions.map(async permission => {
    const { data, error } = await supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId,
      requested_permission: permission
    });
    return { permission, data, error: error ? { message: error.message, code: error.code, details: error.details, hint: error.hint } : null };
  }));
  const transactionViewChecks = transactionViewResults.map(result => !result.error && result.data === true);
  if (!transactionViewChecks.some(Boolean)) {
    if (section) section.hidden = false;
    list.innerHTML = "";
    message.textContent = "Restricted area: the income and expenditure register is available to authorised finance officers, final approvers and the Auditor. Your payment-request verification duties remain available under Payment requests.";
    // Temporary diagnostic is available to signed-in Preview test accounts.
    // It reports identifiers and RPC outcomes only; never expose access/refresh tokens.
    if (currentUser?.id) {
      let authenticatedUserId = "unavailable";
      let authLookupError = null;
      try {
        const { data: authData, error: authError } = await supabaseClient.auth.getUser();
        authenticatedUserId = authData?.user?.id || "no authenticated user returned";
        authLookupError = authError?.message || null;
      } catch (diagnosticError) {
        authLookupError = diagnosticError?.message || String(diagnosticError);
      }
      const permissionLines = transactionViewResults.map(result =>
        result.permission + ": data=" + JSON.stringify(result.data) +
        (result.error ? "; error=" + JSON.stringify(result.error) : "")
      );
      const diagnostic = document.createElement("pre");
      diagnostic.style.whiteSpace = "pre-wrap";
      diagnostic.style.overflowWrap = "anywhere";
      diagnostic.textContent = "PREVIEW DIAGNOSTIC (temporary)\nApp user ID: " + String(currentUser.id) +
        "\nSupabase authenticated user ID: " + String(authenticatedUserId) +
        "\nVDC ID: " + String(currentVdcId) +
        "\nRole codes: " + Array.from(currentRoleCodes || []).join(", ") +
        (authLookupError ? "\nAuth lookup error: " + authLookupError : "") +
        "\nPermission RPC results:\n" + permissionLines.join("\n");
      message.append(diagnostic);
    }
    return;
  }
  if (section) section.hidden = false;

  if (!$("#transactionDate").value) $("#transactionDate").value = today();
  if (!$("#transferDate").value) $("#transferDate").value = today();

  const { data: accountLabels, error: accountLabelsError } = await supabaseClient.rpc(
    "get_financial_account_labels",
    { target_vdc_id: currentVdcId }
  );
  financeTransactionAccountLabels = new Map();
  if (!accountLabelsError) {
    for (const row of accountLabels || []) {
      const key = `${row.account_type}:${row.account_id}`;
      const label = row.account_type === "bank"
        ? `Bank: ${row.account_label}${row.institution_label ? " — " + row.institution_label : ""} (${row.currency})`
        : `Cashbook: ${row.account_label} (${row.currency})`;
      financeTransactionAccountLabels.set(key, label);
    }
  }

  const accountSelect = $("#transactionSourceAccount");
  if (mayManageVdcCurrencies) {
    const [{ data: banks, error: bankError }, { data: books, error: bookError }] = await Promise.all([
      supabaseClient.from("vdc_bank_accounts")
        .select("id,account_name,bank_name,currency,is_active")
        .eq("vdc_id", currentVdcId).eq("is_active", true).order("account_name"),
      supabaseClient.from("vdc_cashbooks")
        .select("id,cashbook_name,currency,is_active")
        .eq("vdc_id", currentVdcId).eq("is_active", true).order("cashbook_name")
    ]);
    if (!bankError && !bookError) {
      const options = [
        ...(banks || []).map(row => ({ value: `bank:${row.id}`, label: transactionAccountLabel(row, "bank"), currency: row.currency })),
        ...(books || []).map(row => ({ value: `cashbook:${row.id}`, label: transactionAccountLabel(row, "cashbook"), currency: row.currency }))
      ];
      for (const option of options) financeTransactionAccountLabels.set(option.value, option.label);
      accountSelect.innerHTML = '<option value="">Select an account</option>' + options.map(row =>
        `<option value="${escapeHtml(row.value)}" data-currency="${escapeHtml(row.currency)}">${escapeHtml(row.label)}</option>`
      ).join("");
      $("#transactionCurrencyDisplay").value = "Select an account";
      accountSelect.disabled = options.length === 0;
      $("#reviewFinancialTransactionBtn").disabled = options.length === 0;
      if (!options.length) message.textContent = "Register an active bank account or cashbook in a VDC-enabled currency before entering transactions.";
    } else {
      accountSelect.innerHTML = '<option value="">Accounts unavailable</option>';
      accountSelect.disabled = true;
      $("#reviewFinancialTransactionBtn").disabled = true;
      message.textContent = "Transaction accounts could not be loaded for this role.";
    }
  } else {
    accountSelect.innerHTML = '<option value="">Account selection restricted to Treasurer</option>';
    accountSelect.disabled = true;
    $("#reviewFinancialTransactionBtn").disabled = true;
  }

  const [{ data: transactions, error }, permissions] = await Promise.all([
    supabaseClient.from("financial_transactions").select("*")
      .eq("vdc_id", currentVdcId).order("created_at", { ascending: false }).limit(100),
    Promise.all(["verify_payments","approve_payments","reject_payments","manage_finances","post_financial_transactions"].map(async permission => {
      const { data, error } = await supabaseClient.rpc("has_vdc_financial_permission", {
        target_vdc_id: currentVdcId, requested_permission: permission
      });
      return { permission, allowed: !error && data === true };
    }))
  ]);
  if (error) {
    list.innerHTML = '<p class="hint">Transaction records are unavailable for this account.</p>';
    message.textContent = "The transaction register could not be loaded.";
    return;
  }
  const allowed = Object.fromEntries(permissions.map(p => [p.permission, p.allowed]));
  // The database makes the final posting-eligibility decision for each approved transaction.
  const postEligibility = await Promise.all((transactions || []).filter(t => t.status === "approved").map(async t => {
    const { data, error: eligibilityError } = await supabaseClient.rpc("can_post_financial_transaction", {
      target_transaction_id: t.id
    });
    return [t.id, !eligibilityError && data === true];
  }));
  const canPostTransaction = new Map(postEligibility);
  const approvalsResult = transactions?.length
    ? await supabaseClient.from("financial_transaction_approvals").select("*")
        .eq("vdc_id", currentVdcId).in("transaction_id", transactions.map(t => t.id))
        .order("decision_date", { ascending: true })
    : { data: [], error: null };
  const approvals = approvalsResult.data || [];
  financeTransactionApprovalCache = new Map();
  for (const approval of approvals) {
    const current = financeTransactionApprovalCache.get(approval.transaction_id) || [];
    current.push(approval);
    financeTransactionApprovalCache.set(approval.transaction_id, current);
  }
  await loadFinanceActorLabels(approvals.map(a => a.officer_id).concat((transactions || []).map(t => t.created_by)));

  financeTransactionCache = new Map((transactions || []).map(t => [t.id, t]));
  list.innerHTML = (transactions || []).map(t => {
    const typeLabel = t.transaction_type === "income" ? "Income" : t.transaction_type === "expense" ? "Expenditure" : "Transfer";
    const statusLabel = String(t.status || "").replace(/_/g, " ");
    const money = `${escapeHtml(t.currency)} ${Number(t.amount).toLocaleString()}`;
    const actions = [];
    const txApprovals = financeTransactionApprovalCache.get(t.id) || [];
    const currentIsCreator = t.created_by === currentUser?.id;
    const currentIsVerifier = txApprovals.some(a => a.approval_stage === "verification" && a.officer_id === currentUser?.id);
    const currentIsApprover = txApprovals.some(a => a.approval_stage === "approval" && a.officer_id === currentUser?.id);
    if (t.status === "pending_verification" && allowed.verify_payments && !currentIsCreator) {
      actions.push('<button type="button" class="secondary" data-tx-action="verify">Verify</button>');
      actions.push('<button type="button" class="danger" data-tx-action="verification-reject">Reject</button>');
    }
    if (t.status === "pending_approval" && !currentIsCreator && !currentIsVerifier) {
      if (allowed.approve_payments) actions.push('<button type="button" class="primary" data-tx-action="approve">Approve</button>');
      if (allowed.reject_payments) actions.push('<button type="button" class="danger" data-tx-action="approval-reject">Reject</button>');
    }
    if (t.status === "approved" && canPostTransaction.get(t.id) === true && !currentIsCreator && !currentIsVerifier && !currentIsApprover) {
      actions.push('<button type="button" class="primary" data-tx-action="post">Post to ledger</button>');
    }
    const history = (financeTransactionApprovalCache.get(t.id) || []).map(a =>
      `<div class="finance-detail-grid"><div><strong>${escapeHtml(a.approval_stage)}</strong><span>${escapeHtml(a.decision)} — ${escapeHtml(financeActorLabel(a.officer_id))}</span></div><div><strong>Recorded</strong><span>${escapeHtml(a.decision_date)}</span></div>${a.comments ? `<div class="wide"><strong>Comments</strong><span>${escapeHtml(a.comments)}</span></div>` : ""}</div>`
    ).join("") || '<p class="hint">No verification or approval decision has been recorded.</p>';
    return `<article class="record-card finance-card" data-transaction-id="${escapeHtml(t.id)}">
      <div class="meta"><strong>${escapeHtml(typeLabel)} — ${money}</strong>
        <small>${escapeHtml(t.transaction_date)} • ${escapeHtml(statusLabel)} • ${escapeHtml(t.reference_number || "No reference")}</small></div>
      <details class="finance-review">
        <summary>Review complete transaction details</summary>
        <div class="finance-detail-grid">
          <div><strong>Type</strong><span>${escapeHtml(typeLabel)}</span></div>
          <div><strong>Amount</strong><span>${money}</span></div>
          <div><strong>Transaction date</strong><span>${escapeHtml(t.transaction_date)}</span></div>
          <div><strong>Account</strong><span>${escapeHtml(financeTransactionAccountLabels.get(t.account_type === "bank" ? `bank:${t.bank_account_id}` : `cashbook:${t.cashbook_id}`) || t.account_type)}</span></div>
          <div><strong>Reference</strong><span>${escapeHtml(t.reference_number || "Not supplied")}</span></div>
          <div><strong>Status</strong><span>${escapeHtml(statusLabel)}</span></div>
          <div><strong>Created by</strong><span>${escapeHtml(financeActorLabel(t.created_by))}</span></div>
          <div class="wide"><strong>Description / purpose</strong><span>${escapeHtml(t.description)}</span></div>
          <div class="wide"><strong>Verification and approval history</strong>${history}</div>
        </div>
        <div class="finance-actions">${actions.join("")}</div>
      </details>
    </article>`;
  }).join("") || '<p class="hint">No income or expenditure transactions have been recorded yet.</p>';
  message.textContent = `Showing ${transactions?.length || 0} transaction(s). Actions are validated by the database; posting is blocked until independent verification and approval are complete.`;
  populateTransferAccounts();
  await loadFinancialTransactionReceipts();
}

$("#transactionSourceAccount")?.addEventListener("change", event => {
  const selected = event.currentTarget.selectedOptions[0];
  const currency = selected?.dataset.currency;
  $("#transactionCurrencyDisplay").value = currency || "Select an account";
  const precision = vdcCurrencyCatalog.find(c => c.currency_code === currency)?.minor_unit ?? 2;
  $("#transactionAmount").step = precision === 0 ? "1" : "0." + "0".repeat(Math.max(0, precision - 1)) + "1";
});

function financialTransactionFormData() {
  const accountValue = $("#transactionSourceAccount").value;
  const [accountType, accountId] = accountValue.split(":");
  const selected = $("#transactionSourceAccount").selectedOptions[0];
  return {
    transaction_type: $("#transactionType").value,
    account_type: accountType,
    bank_account_id: accountType === "bank" ? accountId : null,
    cashbook_id: accountType === "cashbook" ? accountId : null,
    currency: selected?.dataset.currency || null,
    amount: Number($("#transactionAmount").value),
    transaction_date: $("#transactionDate").value,
    reference_number: $("#transactionReference").value.trim() || null,
    description: $("#transactionDescription").value.trim()
  };
}

function reviewFinancialTransaction() {
  const form = $("#financialTransactionForm");
  if (!form.reportValidity()) return;
  if (!mayManageVdcCurrencies || !currentVdcId || !currentUser) {
    $("#financeTransactionsMessage").textContent = "Your account does not have permission to create and submit transactions.";
    return;
  }
  const data = financialTransactionFormData();
  if (!data.currency || !["bank","cashbook"].includes(data.account_type) || !Number.isFinite(data.amount) || data.amount <= 0) {
    $("#financeTransactionsMessage").textContent = "Select a valid account and enter an amount greater than zero.";
    return;
  }
  const type = data.transaction_type === "income" ? "Income received" : "Expenditure";
  $("#transactionReviewDetails").innerHTML = [
    financeField("Transaction type", type),
    financeField("Account", $("#transactionSourceAccount").selectedOptions[0]?.textContent),
    financeField("Currency", data.currency),
    financeField("Amount", data.currency + " " + data.amount.toLocaleString()),
    financeField("Transaction date", data.transaction_date),
    financeField("Receipt / voucher reference", data.reference_number || "Not supplied"),
    financeField("Description and purpose", data.description),
    financeField("Workflow", "Submit → independent verification → independent approval → ledger posting")
  ].join("");
  $("#transactionReviewMessage").textContent = "Review every detail. Nothing is saved or submitted until you confirm.";
  $("#transactionReviewDialog").showModal();
}

$("#reviewFinancialTransactionBtn")?.addEventListener("click", reviewFinancialTransaction);
$("#closeTransactionReview")?.addEventListener("click", () => $("#transactionReviewDialog").close());
$("#cancelTransactionReview")?.addEventListener("click", () => $("#transactionReviewDialog").close());
$("#confirmTransactionSubmit")?.addEventListener("click", async () => {
  const button = $("#confirmTransactionSubmit");
  const message = $("#transactionReviewMessage");
  const data = financialTransactionFormData();
  if (!mayManageVdcCurrencies || !currentVdcId || !currentUser) {
    message.textContent = "Your session or finance permission is no longer valid. Reopen the finance workspace.";
    return;
  }
  if (!beginAction(button,"Submitting…")) return;
  message.textContent = "Saving the draft and submitting it for verification...";
  const transactionId = crypto.randomUUID();
  const payload = {
    id: transactionId, vdc_id: currentVdcId,
    transaction_type: data.transaction_type,
    account_type: data.account_type,
    bank_account_id: data.bank_account_id,
    cashbook_id: data.cashbook_id,
    amount: data.amount, currency: data.currency,
    transaction_date: data.transaction_date,
    description: data.description,
    reference_number: data.reference_number,
    status: "draft", created_by: currentUser.id
  };
  try {
    const { error: insertError } = await supabaseClient.from("financial_transactions").insert(payload);
    if (insertError) throw new Error("Transaction draft was not saved: " + insertError.message);
    const { error: submitError } = await supabaseClient.rpc("submit_financial_transaction", {
      target_transaction_id: transactionId
    });
    if (submitError) {
      message.textContent = "A draft was saved, but submission failed: " + submitError.message + ". It remains a draft and has not entered verification.";
      finishAction(button,"error","Draft saved, but submission failed. "+submitError.message);
      await loadFinanceTransactions();
      return;
    }
    $("#transactionReviewDialog").close();
    $("#financialTransactionForm").reset();
    $("#transactionDate").value = today();
    $("#transactionCurrencyDisplay").value = "Select an account";
    $("#financeTransactionsMessage").textContent = "Transaction submitted for independent verification.";
    finishAction(button,"success","Transaction submitted for independent verification.");
    await loadFinanceTransactions();
    const { data: receipt } = await supabaseClient.from("financial_transaction_action_receipts")
      .select("*").eq("transaction_id", transactionId)
      .eq("event_type", "transaction_submitted").maybeSingle();
    if (receipt) await openFinancialTransactionReceipt(receipt);
  } catch (error) {
    message.textContent = error.message || String(error);
    finishAction(button,"error","Transaction submission failed. "+(error?.message||String(error)));
  } finally {
    if(button.dataset.actionBusy==="true")finishAction(button,"error","Transaction submission did not complete. Please review the message and retry.");
  }
});


/* ACCOUNT TRANSFERS — explicit, effective-dated exchange-rate snapshots */
let financeTransferRates = [];

function populateTransferAccounts() {
  const options = [...financeTransactionAccountLabels.entries()].map(([value,label]) =>
    `<option value="${escapeHtml(value)}">${escapeHtml(label)}</option>`
  ).join("");
  for (const id of ["transferSourceAccount","transferDestinationAccount"]) {
    const node = $("#"+id);
    if (!node) continue;
    node.innerHTML = '<option value="">Select account</option>' + options;
    node.disabled = !mayManageVdcCurrencies || !options;
  }
  $("#reviewFinancialTransferBtn").disabled = !mayManageVdcCurrencies || !options;
}

function selectedTransferAccount(selector) {
  const key = $(selector).value || "";
  const [type,id] = key.split(":");
  const label = financeTransactionAccountLabels.get(key) || "";
  const currency = label.match(/\(([A-Z]{3})\)$/)?.[1] || null;
  return {key,type,id,currency,label};
}

function exactRoundedProduct(amountText, rateText, places) {
  const parse = value => {
    const [whole="0",fraction=""] = String(value).split(".");
    return { integer: BigInt((whole || "0") + fraction), scale: fraction.length };
  };
  const a=parse(amountText), r=parse(rateText);
  let product=a.integer*r.integer;
  const scale=a.scale+r.scale;
  if (scale>places) {
    const divisor=10n**BigInt(scale-places);
    const quotient=product/divisor, remainder=product%divisor;
    product=quotient+(remainder*2n>=divisor?1n:0n);
  } else if (scale<places) {
    product*=10n**BigInt(places-scale);
  }
  const digits=product.toString().padStart(places+1,"0");
  return places ? digits.slice(0,-places)+"."+digits.slice(-places) : digits;
}

async function refreshTransferRates() {
  const source=selectedTransferAccount("#transferSourceAccount");
  const destination=selectedTransferAccount("#transferDestinationAccount");
  const select=$("#transferRateSelect");
  financeTransferRates=[];
  $("#transferDestinationAmount").value="";
  $("#transferRateSnapshot").value="";
  if (!source.id || !destination.id) {
    select.innerHTML='<option value="">Choose both accounts first</option>';
    select.disabled=true;
    return;
  }
  if (source.key===destination.key) {
    select.innerHTML='<option value="">Choose a different destination account</option>';
    select.disabled=true;
    $("#financeTransferMessage").textContent="Source and destination accounts must be different.";
    return;
  }
  if (source.currency===destination.currency) {
    select.innerHTML='<option value="same">Same currency — rate 1</option>';
    select.disabled=true;
    $("#transferRateSnapshot").value="1 (same currency)";
    calculateTransferDestinationAmount();
    $("#financeTransferMessage").textContent="Same-currency transfer. Destination amount equals source amount.";
    return;
  }
  const date=$("#transferDate").value || today();
  const {data,error}=await supabaseClient.from("vdc_exchange_rates")
    .select("id,source_currency,target_currency,rate,effective_at,rate_source,reference_note")
    .eq("vdc_id",currentVdcId).eq("source_currency",source.currency)
    .eq("target_currency",destination.currency)
    .lte("effective_at",date+"T23:59:59")
    .order("effective_at",{ascending:false}).limit(50);
  if (error) {
    select.innerHTML='<option value="">Rates unavailable</option>';
    select.disabled=true;
    $("#financeTransferMessage").textContent="Recorded exchange rates could not be loaded.";
    return;
  }
  financeTransferRates=data||[];
  select.innerHTML='<option value="">Select an effective recorded rate</option>'+financeTransferRates.map(r=>
    `<option value="${escapeHtml(r.id)}">${escapeHtml(r.rate)} • ${escapeHtml(r.source_currency)} → ${escapeHtml(r.target_currency)} • ${escapeHtml(r.effective_at)} • ${escapeHtml(r.rate_source)}</option>`
  ).join("");
  select.disabled=!financeTransferRates.length;
  $("#financeTransferMessage").textContent=financeTransferRates.length
    ? "Select the recorded rate. Its exact value, date and source will be saved with this transfer."
    : `No recorded ${source.currency} to ${destination.currency} rate is effective on this date. No estimated conversion will be used.`;
}

function calculateTransferDestinationAmount() {
  const source=selectedTransferAccount("#transferSourceAccount");
  const destination=selectedTransferAccount("#transferDestinationAccount");
  const amountText=$("#transferSourceAmount").value;
  if (!amountText || !(Number(amountText)>0) || !source.currency || !destination.currency) return;
  const places=vdcCurrencyCatalog.find(c=>c.currency_code===destination.currency)?.minor_unit ?? 2;
  if (source.currency===destination.currency) {
    $("#transferDestinationAmount").value=Number(amountText).toFixed(places);
    $("#transferRateSnapshot").value="1 (same currency)";
    return;
  }
  const rate=financeTransferRates.find(r=>r.id===$("#transferRateSelect").value);
  if (!rate) {
    $("#transferDestinationAmount").value="";
    $("#transferRateSnapshot").value="Select a recorded rate";
    return;
  }
  const rounded=exactRoundedProduct(amountText,String(rate.rate),places);
  $("#transferDestinationAmount").value=rounded;
  $("#transferRateSnapshot").value=`1 ${rate.source_currency} = ${rate.rate} ${rate.target_currency} • ${rate.effective_at} • ${rate.rate_source}`;
}

$("#transferSourceAccount")?.addEventListener("change",() => {
  const currency = selectedTransferAccount("#transferSourceAccount").currency;
  const precision = vdcCurrencyCatalog.find(c => c.currency_code === currency)?.minor_unit ?? 2;
  $("#transferSourceAmount").step = precision === 0 ? "1" : "0." + "0".repeat(Math.max(0, precision - 1)) + "1";
  refreshTransferRates();
});
$("#transferDestinationAccount")?.addEventListener("change",refreshTransferRates);
$("#transferDate")?.addEventListener("change",refreshTransferRates);
$("#transferRateSelect")?.addEventListener("change",calculateTransferDestinationAmount);
$("#transferSourceAmount")?.addEventListener("input",calculateTransferDestinationAmount);

function reviewFinancialTransfer() {
  if (!$("#financialTransferForm").reportValidity()) return;
  const source=selectedTransferAccount("#transferSourceAccount");
  const destination=selectedTransferAccount("#transferDestinationAccount");
  const amountText=$("#transferSourceAmount").value;
  const amount=Number(amountText);
  if (!source.id || !destination.id || source.key===destination.key || !Number.isFinite(amount) || amount<=0) {
    $("#financeTransferMessage").textContent="Choose two different accounts and enter a positive amount.";
    return;
  }
  let rate=null, destinationAmount=amountText;
  if (source.currency!==destination.currency) {
    rate=financeTransferRates.find(r=>r.id===$("#transferRateSelect").value);
    if (!rate) { $("#financeTransferMessage").textContent="Select a recorded effective exchange rate."; return; }
    const places=vdcCurrencyCatalog.find(c=>c.currency_code===destination.currency)?.minor_unit ?? 2;
    destinationAmount=exactRoundedProduct(amountText,String(rate.rate),places);
  }
  $("#transferReviewDetails").innerHTML=[
    financeField("From account",source.label),
    financeField("Source amount",source.currency+" "+amount.toLocaleString()),
    financeField("To account",destination.label),
    financeField("Destination amount",destination.currency+" "+Number(destinationAmount).toLocaleString()),
    financeField("Transfer date",$("#transferDate").value),
    financeField("Exchange rate",rate?`1 ${rate.source_currency} = ${rate.rate} ${rate.target_currency}`:"1 (same currency)"),
    financeField("Rate effective date",rate?.effective_at||"Not applicable"),
    financeField("Rate source",rate?.rate_source||"Not applicable"),
    financeField("Rate reference",rate?.reference_note||"Not supplied"),
    financeField("Transfer reference",$("#transferReference").value.trim()||"Not supplied"),
    financeField("Purpose",$("#transferDescription").value.trim())
  ].join("");
  $("#transferReviewMessage").textContent="Confirm only after checking both accounts, both amounts and the rate source.";
  $("#transferReviewDialog").showModal();
}

$("#reviewFinancialTransferBtn")?.addEventListener("click",reviewFinancialTransfer);
$("#closeTransferReview")?.addEventListener("click",()=>$("#transferReviewDialog").close());
$("#cancelTransferReview")?.addEventListener("click",()=>$("#transferReviewDialog").close());
$("#confirmTransferSubmit")?.addEventListener("click",async()=>{
  const button=$("#confirmTransferSubmit"), message=$("#transferReviewMessage");
  const source=selectedTransferAccount("#transferSourceAccount");
  const destination=selectedTransferAccount("#transferDestinationAccount");
  const amountText=$("#transferSourceAmount").value;
  const amount=Number(amountText);
  const date=$("#transferDate").value;
  let rate=null, destinationAmount=amountText;
  if (source.currency!==destination.currency) {
    rate=financeTransferRates.find(r=>r.id===$("#transferRateSelect").value);
    if (!rate) { message.textContent="The recorded exchange rate is no longer selected. Review the transfer again."; return; }
    const places=vdcCurrencyCatalog.find(c=>c.currency_code===destination.currency)?.minor_unit ?? 2;
    destinationAmount=exactRoundedProduct(amountText,String(rate.rate),places);
  }
  if (!mayManageVdcCurrencies || !currentVdcId || !currentUser) {
    message.textContent="Your session or finance permission is no longer valid.";
    return;
  }
  if(!beginAction(button,"Submitting…"))return;
  message.textContent="Saving the transfer and submitting it for verification...";
  const id=crypto.randomUUID();
  const payload={
    id,vdc_id:currentVdcId,transaction_type:"transfer",
    account_type:source.type,bank_account_id:source.type==="bank"?source.id:null,
    cashbook_id:source.type==="cashbook"?source.id:null,
    destination_account_type:destination.type,
    destination_bank_account_id:destination.type==="bank"?destination.id:null,
    destination_cashbook_id:destination.type==="cashbook"?destination.id:null,
    amount,currency:source.currency,destination_amount:destinationAmount,
    destination_currency:destination.currency,
    exchange_rate:rate?rate.rate:1,exchange_rate_id:rate?.id||null,
    exchange_rate_effective_at:rate?.effective_at||null,
    exchange_rate_source:rate?.rate_source||null,
    exchange_rate_reference:rate?.reference_note||null,
    transaction_date:date,description:$("#transferDescription").value.trim(),
    reference_number:$("#transferReference").value.trim()||null,
    status:"draft",created_by:currentUser.id
  };
  try {
    const {error:insertError}=await supabaseClient.from("financial_transactions").insert(payload);
    if (insertError) throw new Error("Transfer draft was not saved: "+insertError.message);
    const {error:submitError}=await supabaseClient.rpc("submit_financial_transaction",{target_transaction_id:id});
    if (submitError) {
      message.textContent="Transfer draft saved but not submitted: "+submitError.message+". It remains a draft.";
      finishAction(button,"error","Transfer draft saved, but submission failed. "+submitError.message);
      await loadFinanceTransactions();
      return;
    }
    $("#transferReviewDialog").close();
    $("#financialTransferForm").reset();
    $("#transferDate").value=today();
    $("#transferRateSelect").innerHTML='<option value="">Choose source and destination accounts first</option>';
    $("#transferRateSelect").disabled=true;
    $("#transferDestinationAmount").value="";
    $("#transferRateSnapshot").value="";
    $("#financeTransferMessage").textContent="Transfer submitted for independent verification.";
    finishAction(button,"success","Transfer submitted for independent verification.");
    await loadFinanceTransactions();
    const {data:receipt}=await supabaseClient.from("financial_transaction_action_receipts")
      .select("*").eq("transaction_id",id).eq("event_type","transaction_submitted").maybeSingle();
    if (receipt) await openFinancialTransactionReceipt(receipt);
  } catch(error) {
    message.textContent=error?.message||String(error);
    finishAction(button,"error","Transfer submission failed. "+(error?.message||String(error)));
  } finally {
    if(button.dataset.actionBusy==="true")finishAction(button,"error","Transfer submission did not complete. Please review the message and retry.");
  }
});

function transactionReviewMarkup(t) {
  const approvals = financeTransactionApprovalCache.get(t.id) || [];
  const history = approvals.map(a => `${a.approval_stage}: ${a.decision} — ${financeActorLabel(a.officer_id)}${a.comments ? `; ${a.comments}` : ""}`).join("\\n") || "No decisions recorded";
  const accountKey = t.account_type === "bank" ? `bank:${t.bank_account_id}` : `cashbook:${t.cashbook_id}`;
  return [
    financeField("Transaction type", t.transaction_type),
    financeField("Account", financeTransactionAccountLabels.get(accountKey) || t.account_type),
    financeField("Amount", t.currency + " " + Number(t.amount).toLocaleString()),
    financeField("Date", t.transaction_date),
    financeField("Reference", t.reference_number || "Not supplied"),
    financeField("Status", String(t.status).replace(/_/g, " ")),
    financeField("Description / purpose", t.description),
    financeField("Created by", financeActorLabel(t.created_by)),
    financeField("Verification / approval history", history)
  ].join("");
}

$("#financeTransactionsList")?.addEventListener("click", async event => {
  const button = event.target.closest("[data-tx-action]");
  if (!button) return;
  const card = button.closest(".finance-card");
  const tx = financeTransactionCache.get(card?.dataset.transactionId);
  if (!tx) return;
  const action = button.dataset.txAction;
  pendingTransactionAction = { transactionId: tx.id, action };
  $("#transactionDecisionDetails").innerHTML = transactionReviewMarkup(tx);
  $("#transactionDecisionComments").value = "";
  $("#transactionDecisionComments").required = action.includes("reject");
  $("#transactionDecisionPrompt").textContent = action === "verify"
    ? "Confirm only after checking the transaction and its supporting records."
    : action === "verification-reject"
      ? "A written reason is required. The Treasurer who submitted it will be notified through the receipt register."
      : action === "approve"
        ? "Confirm final approval only after independent verification and your full review."
        : action === "approval-reject"
          ? "A written rejection reason is required and will be recorded for the requester."
          : "Posting creates permanent ledger entries. Confirm only after checking the approval history and source account.";
  $("#transactionDecisionTitle").textContent = ({
    verify: "Verify transaction",
    "verification-reject": "Reject at verification",
    approve: "Approve transaction",
    "approval-reject": "Reject transaction",
    post: "Post transaction to ledger"
  })[action] || "Review transaction";
  $("#confirmTransactionDecision").textContent = ({
    verify: "Confirm verification",
    "verification-reject": "Confirm rejection",
    approve: "Confirm approval",
    "approval-reject": "Confirm rejection",
    post: "Confirm ledger posting"
  })[action] || "Confirm";
  $("#transactionDecisionDialog").showModal();
});

const closeTransactionDecision = () => {
  pendingTransactionAction = null;
  $("#transactionDecisionDialog").close();
};
$("#closeTransactionDecision")?.addEventListener("click", closeTransactionDecision);
$("#cancelTransactionDecision")?.addEventListener("click", closeTransactionDecision);

$("#confirmTransactionDecision")?.addEventListener("click", async () => {
  if (!pendingTransactionAction) return;
  const { transactionId, action } = pendingTransactionAction;
  const comments = $("#transactionDecisionComments").value.trim();
  const button = $("#confirmTransactionDecision");
  const message = $("#transactionDecisionMessage");
  if (action.includes("reject") && !comments) {
    message.textContent = "A written rejection reason is required.";
    return;
  }
  if(!beginAction(button,action.includes("reject")?"Rejecting…":action==="verify"?"Verifying…":action==="approve"?"Approving…":"Posting…"))return;
  message.textContent = "Recording action securely...";
  try {
    let result;
    if (action === "verify" || action === "verification-reject") {
      result = await supabaseClient.rpc("record_financial_transaction_verification", {
        target_transaction_id: transactionId,
        target_decision: action === "verify" ? "verified" : "rejected",
        target_comments: comments || null
      });
    } else if (action === "approve" || action === "approval-reject") {
      result = await supabaseClient.rpc("record_financial_transaction_decision", {
        target_transaction_id: transactionId,
        target_decision: action === "approve" ? "approved" : "rejected",
        target_comments: comments || null,
        target_delegation_id: null
      });
    } else if (action === "post") {
      result = await supabaseClient.rpc("post_financial_transaction", {
        target_transaction_id: transactionId
      });
    }
    if (result?.error) throw new Error(result.error.message);
    $("#transactionDecisionDialog").close();
    pendingTransactionAction = null;
    await loadFinanceTransactions();
    const eventType = action === "verify" ? "verification_completed"
      : action === "post" ? "transaction_posted"
      : action === "approve" ? "approval_completed"
      : "transaction_rejected";
    const { data: receipt } = await supabaseClient.from("financial_transaction_action_receipts")
      .select("*").eq("transaction_id", transactionId).eq("event_type", eventType)
      .order("created_at", { ascending: false }).limit(1).maybeSingle();
    $("#financeTransactionsMessage").textContent = "Action recorded successfully. " + (receipt?.receipt_number ? "Receipt: " + receipt.receipt_number : "Receipt saved in the transaction receipt register.");
    finishAction(button,"success","Financial action confirmed and recorded.");
    if (receipt) await openFinancialTransactionReceipt(receipt);
  } catch (error) {
    message.textContent = "Action was not recorded: " + (error?.message || String(error));
    finishAction(button,"error","Financial action not recorded. "+(error?.message||String(error)));
  } finally {
    if(button.dataset.actionBusy==="true")finishAction(button,"error","Financial action did not complete. Please review the message and retry.");
  }
});

async function openFinancialTransactionReceipt(receipt) {
  const snapshot = receipt.transaction_snapshot || {};
  await loadFinanceActorLabels([receipt.actor_user_id, receipt.recipient_user_id]);
  $("#transactionReceiptDetails").innerHTML = [
    financeField("Receipt number", receipt.receipt_number),
    financeField("Action", String(receipt.event_type).replace(/_/g, " ")),
    financeField("Transaction", snapshot.transaction_type || "—"),
    financeField("Amount", (snapshot.currency || "—") + " " + Number(snapshot.amount || 0).toLocaleString()),
    financeField("Date", snapshot.transaction_date || "—"),
    financeField("Description", snapshot.description || "—"),
    financeField("Actor", financeActorLabel(receipt.actor_user_id)),
    financeField("Recipient", financeActorLabel(receipt.recipient_user_id)),
    financeField("Decision", receipt.action_decision || "—"),
    financeField("Comments / reason", receipt.action_comments || "—"),
    financeField("Recorded at", receipt.created_at)
  ].join("");
  $("#transactionReceiptDialog").showModal();
}

async function loadFinancialTransactionReceipts() {
  const list = $("#financeTransactionReceiptsList");
  if (!list || !currentVdcId || !currentUser) return;
  const { data, error } = await supabaseClient.from("financial_transaction_action_receipts")
    .select("*").eq("vdc_id", currentVdcId)
    .order("created_at", { ascending: false }).limit(50);
  if (error) {
    list.innerHTML = '<p class="hint">Transaction receipts are not available for this account.</p>';
    return;
  }
  list.innerHTML = (data || []).map((r, index) => `<article class="record-card">
    <div class="meta"><strong>${escapeHtml(String(r.event_type).replace(/_/g, " "))}</strong>
      <small>${escapeHtml(r.receipt_number)} • ${escapeHtml(r.created_at)}</small></div>
    <button type="button" class="secondary" data-open-tx-receipt="${index}">View receipt</button>
  </article>`).join("") || '<p class="hint">No transaction action receipts yet.</p>';
  list._receiptRows = data || [];
}

$("#financeTransactionReceiptsList")?.addEventListener("click", event => {
  const button = event.target.closest("[data-open-tx-receipt]");
  if (!button) return;
  const receipt = $("#financeTransactionReceiptsList")._receiptRows?.[Number(button.dataset.openTxReceipt)];
  if (receipt) openFinancialTransactionReceipt(receipt);
});
$("#closeTransactionReceipt")?.addEventListener("click", () => $("#transactionReceiptDialog").close());
$("#printTransactionReceipt")?.addEventListener("click", () => printDialogContent("#transactionReceiptDetails","Transaction action receipt"));



/* OFFICER REPORTING — server-backed, VDC-scoped and append-only review history */
let reportCanView=false;
let reportCanCreate=false;
let reportCanSecretaryReview=false;
let reportCanChairReview=false;
let reportMemberId=null;
let reportRows=[];
let editingOfficerReportId=null;
let editingOfficerReportStatus="draft";

const reportRoleLabels={
 chairperson:"Chairperson",vice_chairperson:"Vice Chairperson",secretary_general:"Secretary General",
 assistant_secretary:"Assistant Secretary",treasurer:"Treasurer",assistant_treasurer:"Assistant Treasurer",auditor:"Auditor",
 project_officer:"Project Officer",procurement_officer:"Procurement Officer",
 mobilisation_officer:"Mobilisation Officer",welfare_officer:"Welfare Officer",
 pro:"Public Relations Officer",assistant_pro:"Assistant Public Relations Officer"
};
const reportTypesByRole={
 chairperson:["Executive oversight","Leadership and decisions","Special representation"],
 vice_chairperson:["Delegated duties","Committee supervision"],
 secretary_general:["Administration and correspondence","Meetings and resolutions","Monthly secretariat report"],
 assistant_secretary:["Administrative support","Records and dispatch"],
 treasurer:["Monthly financial activity report","Income and expenditure summary","Budget monitoring"],
 assistant_treasurer:["Finance support activity report","Ledger posting and reconciliation support","Monthly finance support summary"],
 auditor:["Financial inspection report","Audit findings and recommendations","Audit follow-up"],
 project_officer:["Project progress report","Project site inspection","Project completion report"],
 procurement_officer:["Procurement activity report","Quotation and evaluation report","Goods receipt report"],
 mobilisation_officer:["Community mobilisation report","Community consultation report"],
 welfare_officer:["Welfare activity report","Community support summary"],
 pro:["Public communication report","Stakeholder engagement report"],
 assistant_pro:["Communication support report","Media and event coverage"]
};

function reportRoleOptions(){
 return [...currentRoleCodes].filter(code=>reportRoleLabels[code]).map(code=>({code,label:reportRoleLabels[code]}));
}
function populateReportRoleOptions(){
 const select=$("#reportOfficerRole");
 const roles=reportRoleOptions();
 select.innerHTML=roles.map(r=>'<option value="'+escapeHtml(r.code)+'">'+escapeHtml(r.label)+'</option>').join("");
 select.disabled=!roles.length;
 reportCanCreate=roles.length>0;
 $("#officerReportComposer").hidden=!reportCanCreate;
 if(roles.length)populateReportTypeOptions();
}
function populateReportTypeOptions(){
 const role=$("#reportOfficerRole").value;
 const types=reportTypesByRole[role]||["Officer activity report","Special activity report"];
 $("#reportType").innerHTML=types.map(t=>'<option value="'+escapeHtml(t)+'">'+escapeHtml(t)+'</option>').join("");
}
function resetOfficerReportForm(){
 editingOfficerReportId=null;editingOfficerReportStatus="draft";
 $("#officerReportForm").reset();
 $("#reportPeriodStart").value=today();
 $("#reportPeriodEnd").value=today();
 $("#reportComposerTitle").textContent="Prepare an officer activity report";
 $("#cancelOfficerReportEditBtn").hidden=true;
 $("#saveOfficerReportDraftBtn").hidden=false;
 $("#saveOfficerReportDraftBtn").textContent="Save draft";
}
function reportFormPayload(){
 const start=$("#reportPeriodStart").value,end=$("#reportPeriodEnd").value;
 if(!start||!end||end<start)throw new Error("The reporting period end date must be on or after its start date.");
 const role=$("#reportOfficerRole").value;
 const roleLabel=reportRoleLabels[role];
 if(!role||!roleLabel||!currentRoleCodes.has(role))throw new Error("Select one of your active VDC officer roles.");
 return {
  vdc_id:currentVdcId,report_title:$("#reportTitle").value.trim(),report_type:$("#reportType").value,
  reporting_period_type:$("#reportPeriodType").value,period_start:start,period_end:end,
  confidentiality:$("#reportConfidentiality").value,created_by:currentUser.id,
  created_member_id:reportMemberId,created_role_code:role,
  report_data:{
   officer_role:roleLabel,summary:$("#reportSummary").value.trim(),
   activities:$("#reportActivities").value.trim(),outcomes:$("#reportOutcomes").value.trim(),
   challenges:$("#reportChallenges").value.trim(),next_steps:$("#reportNextSteps").value.trim(),
   supporting_references:$("#reportEvidence").value.trim()
  }
 };
}
async function saveOfficerReport(){
 const button=$("#saveOfficerReportDraftBtn");
 if(!reportCanCreate||!currentUser||!currentVdcId||!reportMemberId)return;
 let payload;
 try{payload=reportFormPayload();}catch(error){toast(error.message,"error");return;}
 if(payload.report_title.length<3||!payload.report_data.summary){toast("Enter a report title and activity summary before saving.","error");return;}
 const reviewFields=[
  ["Title",payload.report_title],["Officer role",payload.report_data.officer_role],
  ["Report category",payload.report_type],["Reporting period",payload.period_start+" to "+payload.period_end],
  ["Classification",payload.confidentiality],["Summary",payload.report_data.summary],
  ["Activities",payload.report_data.activities],["Results",payload.report_data.outcomes],
  ["Challenges",payload.report_data.challenges],["Next steps",payload.report_data.next_steps],
  ["Evidence references",payload.report_data.supporting_references]
 ];
 if(!confirmActionReview(editingOfficerReportId?"Save report changes":"Save officer report draft",reviewFields))return;
 if(!beginAction(button,editingOfficerReportId?"Saving changes…":"Saving draft…"))return;
 try{
  const reportId=editingOfficerReportId;
  if(reportId){
   const update={report_title:payload.report_title,report_type:payload.report_type,
    reporting_period_type:payload.reporting_period_type,period_start:payload.period_start,
    period_end:payload.period_end,confidentiality:payload.confidentiality,report_data:payload.report_data,
    updated_at:new Date().toISOString()};
   const {error}=await supabaseClient.from("vdc_officer_reports").update(update)
    .eq("id",reportId).eq("created_by",currentUser.id);
   if(error)throw error;
  }else{
   const {error}=await supabaseClient.from("vdc_officer_reports").insert(payload);
   if(error)throw error;
  }
  finishAction(button,"success",reportId?"Changes saved. The report remains in the register.":"Draft saved successfully. The form has been cleared; open the saved draft in the register to submit it.");
  resetOfficerReportForm();
  await loadOfficerReports();
 }catch(error){
  finishAction(button,"error","Report was not saved: "+(error?.message||"Please try again."));
 }
}
function setReportSubpage(page){
 const menu=$("#reportHubMenu"),prepare=$("#reportPreparePage"),register=$("#reportRegisterPage");
 if(menu)menu.hidden=page!=="menu";
 if(prepare)prepare.hidden=page!=="prepare";
 if(register)register.hidden=page!=="register";
 if(page==="prepare"&&reportCanCreate)$("#officerReportComposer").hidden=false;
 const target=page==="prepare"?prepare:page==="register"?register:$("#reports");
 if(target)requestAnimationFrame(()=>target.scrollIntoView({behavior:"smooth",block:"start"}));
}
document.querySelectorAll("[data-report-page]").forEach(button=>
 button.addEventListener("click",()=>setReportSubpage(button.dataset.reportPage)));
document.querySelectorAll("[data-report-back]").forEach(button=>
 button.addEventListener("click",()=>setReportSubpage("menu")));

async function initializeReportsPanel(){
 const tab=$("#reportsTab"),quick=$("#reportsQuickCard"),message=$("#reportsMessage");
 reportCanView=false;reportCanCreate=false;reportCanSecretaryReview=false;reportCanChairReview=false;reportMemberId=null;
 if(!currentVdcId||!currentUser){tab.hidden=true;if(quick)quick.hidden=true;message.textContent="Your VDC could not be identified. Reports are unavailable.";return;}
 const {data:permissions,error:permissionError}=await supabaseClient.rpc("get_my_vdc_permissions",{target_vdc_id:currentVdcId});
 if(permissionError){tab.hidden=true;if(quick)quick.hidden=true;message.textContent="Report permissions could not be checked: "+permissionError.message;return;}
 reportCanView=(permissions||[]).some(p=>p.permission_code==="view_reports");
 tab.hidden=!reportCanView;if(quick)quick.hidden=!reportCanView;
 if(!reportCanView){message.textContent="Your account does not have permission to view VDC reports.";return;}
 // Re-read role codes at the point report actions are prepared.
 const {data:reportRoleRows,error:reportRoleError}=await supabaseClient.rpc(
  "get_my_vdc_role_codes",{target_vdc_id:currentVdcId}
 );
 if(reportRoleError){
  message.textContent="Your report access is available, but officer review roles could not be verified: "+reportRoleError.message;
  return;
 }
 currentRoleCodes=new Set(Array.isArray(reportRoleRows)?reportRoleRows.map(row=>row.role_code).filter(Boolean):[]);
 reportCanSecretaryReview=currentRoleCodes.has("secretary_general");
 reportCanChairReview=currentRoleCodes.has("chairperson");
 const {data:account,error:accountError}=await supabaseClient.from("user_accounts").select("member_id").eq("id",currentUser.id).maybeSingle();
 if(accountError||!account?.member_id){message.textContent="Your approved VDC membership could not be verified. Report submission is unavailable.";return;}
 reportMemberId=account.member_id;
 populateReportRoleOptions();
 message.textContent="Reports are stored in the VDC database. Drafts can be edited by their author; submitted reports follow Secretary General review and Chairperson acknowledgement.";
 await loadOfficerReports();
}
async function loadOfficerReports(){
 const message=$("#reportsMessage"),list=$("#officerReportsList");
 if(!reportCanView||!currentVdcId){list.innerHTML="";return;}
 message.textContent="Loading VDC officer reports…";
 const {data,error}=await supabaseClient.from("vdc_officer_reports")
  .select("id,report_title,report_type,reporting_period_type,period_start,period_end,report_data,confidentiality,status,created_by,created_role_code,created_at,updated_at,submitted_at,secretary_reviewed_at,secretary_review_notes,chair_reviewed_at,chair_review_notes")
  .eq("vdc_id",currentVdcId).order("created_at",{ascending:false}).limit(100);
 if(error){message.textContent="Reports could not be loaded: "+error.message;list.innerHTML="";return;}
 reportRows=data||[];
 const eventMap=new Map();
 if(reportRows.length){
  const {data:events}=await supabaseClient.from("vdc_officer_report_events")
   .select("report_id,event_type,from_status,to_status,event_note,occurred_at,report_snapshot")
   .in("report_id",reportRows.map(r=>r.id)).order("occurred_at",{ascending:true});
  (events||[]).forEach(e=>{if(!eventMap.has(e.report_id))eventMap.set(e.report_id,[]);eventMap.get(e.report_id).push(e);});
 }
 list.innerHTML=reportRows.length?reportRows.map(r=>{
  const d=r.report_data||{},own=r.created_by===currentUser.id;
  const role=reportRoleLabels[r.created_role_code]||r.created_role_code;
  const events=eventMap.get(r.id)||[];
  const canEdit=own&&["draft","needs_clarification"].includes(r.status);
  const secretaryActions=reportCanSecretaryReview&&r.status==="submitted"
   ?'<button type="button" class="secondary" data-report-review="'+r.id+'">Complete review</button><button type="button" class="secondary" data-report-secretary-clarify="'+r.id+'">Request clarification</button>':'';
  const chairActions=reportCanChairReview&&r.status==="under_review"
   ?'<button type="button" class="primary" data-report-ack="'+r.id+'">Acknowledge report</button><button type="button" class="secondary" data-report-chair-clarify="'+r.id+'">Request clarification</button>':'';
  const canSubmit=own&&["draft","needs_clarification"].includes(r.status);
  const submitAction=canSubmit?'<button type="button" class="primary" data-report-submit="'+r.id+'">'+(r.status==="needs_clarification"?"Resubmit":"Submit")+'</button>':'';
  const editAction=canEdit?'<button type="button" class="secondary" data-report-edit="'+r.id+'">Edit draft</button>':'';
  return '<article class="record-card" style="display:block"><div class="meta"><strong>'+escapeHtml(r.report_title)+'</strong><small>'+escapeHtml(role)+' • '+escapeHtml(r.report_type)+' • '+escapeHtml(r.period_start)+' to '+escapeHtml(r.period_end)+'</small></div>'+
   '<p><strong>Status:</strong> '+escapeHtml(r.status.replaceAll("_"," "))+' <span>• '+escapeHtml(r.confidentiality)+' • '+escapeHtml(r.reporting_period_type)+'</span></p>'+
   '<p><strong>Summary:</strong> '+escapeHtml(d.summary||"No summary supplied")+'</p>'+
   (d.activities?'<p><strong>Activities:</strong> '+escapeHtml(d.activities)+'</p>':'')+
   (d.outcomes?'<p><strong>Results:</strong> '+escapeHtml(d.outcomes)+'</p>':'')+
   (d.challenges?'<p><strong>Challenges:</strong> '+escapeHtml(d.challenges)+'</p>':'')+
   (d.next_steps?'<p><strong>Next steps:</strong> '+escapeHtml(d.next_steps)+'</p>':'')+
   (d.supporting_references?'<p><strong>Evidence references:</strong> '+escapeHtml(d.supporting_references)+'</p>':'')+
   (r.secretary_review_notes?'<p><strong>Secretary General notes:</strong> '+escapeHtml(r.secretary_review_notes)+'</p>':'')+
   (r.chair_review_notes?'<p><strong>Chairperson notes:</strong> '+escapeHtml(r.chair_review_notes)+'</p>':'')+
   '<details><summary>Report action and version history ('+events.length+')</summary>'+events.map(e=>'<p class="hint">'+escapeHtml(new Date(e.occurred_at).toLocaleString())+' — '+escapeHtml(e.event_type.replaceAll("_"," "))+(e.event_note?': '+escapeHtml(e.event_note):"")+(e.report_snapshot?.report_data?.summary?'<br><small>Version summary: '+escapeHtml(e.report_snapshot.report_data.summary)+'</small>':'')+'</p>').join("")+'</details>'+
   '<div class="button-row">'+editAction+submitAction+secretaryActions+chairActions+'</div></article>';
 }).join(""):'<p class="hint">No VDC officer reports have been submitted or saved yet.</p>';
 const pendingSecretaryReviews=reportRows.filter(r=>r.status==="submitted").length;
 const pendingChairAcknowledgements=reportRows.filter(r=>r.status==="under_review").length;
 message.textContent=reportRows.length+" report(s) available to this account. "+
  (reportCanSecretaryReview?"Secretary General review access confirmed; "+pendingSecretaryReviews+" report(s) awaiting review. ":
   reportCanChairReview?"Chairperson review access confirmed; "+pendingChairAcknowledgements+" report(s) awaiting acknowledgement. ":"")+
  "Drafts remain editable by their author; submitted records retain their review history.";
}
function editOfficerReport(id){
 const r=reportRows.find(x=>x.id===id);if(!r||r.created_by!==currentUser.id||!["draft","needs_clarification"].includes(r.status))return;
 const d=r.report_data||{};
 editingOfficerReportId=r.id;editingOfficerReportStatus=r.status;
 $("#reportTitle").value=r.report_title;$("#reportOfficerRole").value=r.created_role_code;populateReportTypeOptions();
 $("#reportType").value=r.report_type;$("#reportPeriodType").value=r.reporting_period_type;
 $("#reportConfidentiality").value=r.confidentiality;$("#reportPeriodStart").value=r.period_start;$("#reportPeriodEnd").value=r.period_end;
 $("#reportSummary").value=d.summary||"";$("#reportActivities").value=d.activities||"";
 $("#reportOutcomes").value=d.outcomes||"";$("#reportChallenges").value=d.challenges||"";
 $("#reportNextSteps").value=d.next_steps||"";$("#reportEvidence").value=d.supporting_references||"";
 $("#reportComposerTitle").textContent=r.status==="needs_clarification"?"Revise report after clarification":"Edit report draft";
 setReportSubpage("prepare");
 $("#officerReportComposer").hidden=false;
 $("#cancelOfficerReportEditBtn").hidden=false;$("#saveOfficerReportDraftBtn").textContent=r.status==="needs_clarification"?"Save revised report":"Save changes";
 $("#officerReportComposer").scrollIntoView({behavior:"smooth",block:"start"});
}
async function submitExistingOfficerReport(id){
 const r=reportRows.find(x=>x.id===id);
 if(!r||r.created_by!==currentUser.id||!["draft","needs_clarification"].includes(r.status))return;
 const isRevision=r.status==="needs_clarification";
 if(!confirmActionReview(isRevision?"Resubmit revised officer report":"Submit officer report",[
  ["Title",r.report_title],["Officer role",reportRoleLabels[r.created_role_code]||r.created_role_code],
  ["Period",r.period_start+" to "+r.period_end],["Summary",r.report_data?.summary||"Not supplied"]
 ]))return;
 const button=document.querySelector('[data-report-submit="'+id+'"]');
 if(!beginAction(button,isRevision?"Resubmitting…":"Submitting…"))return;
 const rpcName=isRevision?"resubmit_vdc_officer_report":"submit_vdc_officer_report";
 const {error}=await supabaseClient.rpc(rpcName,{p_report_id:id});
 if(error){finishAction(button,"error","Report was not submitted: "+error.message);return;}
 finishAction(button,"success",isRevision?"Revised report resubmitted.":"Report submitted for Secretary General review.");
 await loadOfficerReports();
}
async function reviewOfficerReport(id,decision,button){
 const r=reportRows.find(x=>x.id===id);if(!r)return;
 const promptText=decision==="reviewed"?"Secretary General review notes (optional):":decision==="acknowledged"?"Chairperson acknowledgement notes (optional):":"Enter the reason clarification is required:";
 const note=window.prompt(promptText);
 if(note===null)return;
 if(decision==="needs_clarification"&&!note.trim()){toast("A written clarification reason is required.","error");return;}
 if(!confirmActionReview("Confirm officer report review",[["Report",r.report_title],["Decision",decision.replaceAll("_"," ")],["Comments",note||"No additional comments"]]))return;
 if(!beginAction(button,"Recording…"))return;
 const {error}=await supabaseClient.rpc("review_vdc_officer_report",{p_report_id:id,p_decision:decision,p_comments:note});
 if(error){finishAction(button,"error","Review was not recorded: "+error.message);return;}
 finishAction(button,"success",decision==="acknowledged"?"Report acknowledged successfully.":decision==="needs_clarification"?"Clarification requested successfully.":"Secretary General review recorded.");await loadOfficerReports();
}
$("#reportOfficerRole")?.addEventListener("change",populateReportTypeOptions);
$("#saveOfficerReportDraftBtn")?.addEventListener("click",()=>saveOfficerReport());
$("#cancelOfficerReportEditBtn")?.addEventListener("click",resetOfficerReportForm);
$("#refreshOfficerReportsBtn")?.addEventListener("click",loadOfficerReports);
$("#officerReportsList")?.addEventListener("click",event=>{
 const b=event.target.closest("button");if(!b)return;
 if(b.dataset.reportEdit)editOfficerReport(b.dataset.reportEdit);
 else if(b.dataset.reportSubmit)submitExistingOfficerReport(b.dataset.reportSubmit);
 else if(b.dataset.reportReview)reviewOfficerReport(b.dataset.reportReview,"reviewed",b);
 else if(b.dataset.reportSecretaryClarify)reviewOfficerReport(b.dataset.reportSecretaryClarify,"needs_clarification",b);
 else if(b.dataset.reportAck)reviewOfficerReport(b.dataset.reportAck,"acknowledged",b);
 else if(b.dataset.reportChairClarify)reviewOfficerReport(b.dataset.reportChairClarify,"needs_clarification",b);
});

// FINANCE WORKSPACE — payment requests and controlled approvals
function makePaymentRequestNumber() {
  const token = crypto.randomUUID().replace(/-/g, "").slice(0, 8).toUpperCase();
  return `TB-${new Date().getFullYear()}-${token}`;
}

async function initializeFinancePanel() {
  const tab = $("#financeTab");
  if (tab) tab.hidden = false;
  $("#financeMessage").textContent = currentVdcId
    ? "Loading finance records..."
    : "Your VDC could not be identified. Finance access is unavailable.";
  if (currentVdcId) { await initializeVdcCurrencyAdmin(); await loadFinanceTransactions(); refreshFinanceSubpages(); await loadFinanceRequests(); await initializePreviewApprovalLimits(); }
}


// CHAIRPERSON-ONLY PREVIEW APPROVAL LIMIT CONFIGURATION
let canRecordPreviewApprovalLimit = false;

async function initializePreviewApprovalLimits() {
  const message = $("#approvalLimitsMessage");
  const form = $("#previewApprovalLimitForm");
  if (!message || !form || !currentVdcId || !currentUser) {
    if (message) message.textContent = "Your authenticated VDC account could not be identified.";
    return;
  }
  message.textContent = "Checking Chairperson approval permission...";
  const { data: allowed, error: permissionError } = await supabaseClient.rpc("has_vdc_financial_permission", {
    target_vdc_id: currentVdcId,
    requested_permission: "approve_payments"
  });
  canRecordPreviewApprovalLimit = !permissionError && allowed === true;
  if (!canRecordPreviewApprovalLimit) {
    form.hidden = true;
    message.textContent = permissionError
      ? "Approval-limit permission could not be checked: " + permissionError.message
      : "Restricted: only an authenticated Chairperson with approve_payments permission may record an approval limit.";
    await loadPreviewApprovalLimits();
    return;
  }
  const enabled = (vdcEnabledCurrencies || []).map(row => row.currency_code);
  $("#previewLimitCurrency").innerHTML = enabled.map(code => currencyOption(code, code)).join("");
  if (enabled.includes("GMD")) $("#previewLimitCurrency").value = "GMD";
  const date = today();
  $("#previewLimitResolutionDate").value = date;
  $("#previewLimitEffectiveFrom").value = date;
  form.hidden = false;
  message.textContent = "Chairperson permission confirmed. This form records a test-only configuration and does not create an official VDC resolution.";
  await loadPreviewApprovalLimits();
}

async function loadPreviewApprovalLimits() {
  const list = $("#approvalLimitsList");
  if (!list || !currentVdcId) return;
  const { data, error } = await supabaseClient.from("financial_approval_limits")
    .select("id,maximum_amount,currency,resolution_reference,resolution_date,decision_summary,effective_from,effective_until,created_at")
    .eq("vdc_id", currentVdcId).order("effective_from", { ascending: false });
  if (error) {
    list.innerHTML = '<p class="notice warning">Approval limits could not be loaded: ' + escapeHtml(error.message) + '</p>';
    return;
  }
  list.innerHTML = data?.length ? data.map(row =>
    '<article class="record-card"><div class="meta"><strong>' + escapeHtml(row.currency) + ' ' + escapeHtml(Number(row.maximum_amount).toLocaleString()) + ' maximum</strong>' +
    '<small>' + escapeHtml(row.resolution_reference) + ' • Effective ' + escapeHtml(row.effective_from) +
    (row.effective_until ? ' to ' + escapeHtml(row.effective_until) : ' • No end date') + '</small>' +
    '<small>' + escapeHtml(row.decision_summary || 'No explanation recorded') + '</small></div><span class="hint">Immutable record</span></article>'
  ).join("") : '<p class="hint">No approval limits have been recorded for this VDC.</p>';
}

$("#previewApprovalLimitForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const form = $("#previewApprovalLimitForm");
  const button = $("#savePreviewApprovalLimitBtn");
  const amount = Number($("#previewLimitAmount").value);
  const currency = $("#previewLimitCurrency").value;
  const resolutionDate = $("#previewLimitResolutionDate").value;
  const effectiveFrom = $("#previewLimitEffectiveFrom").value;
  const effectiveUntil = $("#previewLimitEffectiveUntil").value || null;
  const reference = $("#previewLimitReference").value.trim();
  const summary = $("#previewLimitSummary").value.trim();
  if (!canRecordPreviewApprovalLimit || !currentUser || !currentVdcId) {
    toast("Only the authenticated Chairperson may record this Preview test limit.", "error");
    return;
  }
  if (!Number.isFinite(amount) || amount <= 0 || !currency || !resolutionDate || !effectiveFrom ||
      resolutionDate > effectiveFrom || (effectiveUntil && effectiveUntil < effectiveFrom)) {
    toast("Check the amount, currency and dates. The end date cannot be before the effective date.", "error");
    return;
  }
  if (!confirmActionReview("Record immutable Preview-only approval limit", [
    ["Maximum", currency + " " + amount],
    ["Reference", reference],
    ["Configuration date", resolutionDate],
    ["Effective from", effectiveFrom],
    ["Effective until", effectiveUntil || "No end date"],
    ["Status", "TEST ONLY — not a VDC resolution and not valid for real transactions"],
    ["Signed-in Chairperson", currentMemberFullName || currentUser.email || currentUser.id],
    ["Effect", "An immutable approval-limit record will be created. It cannot be edited or deleted."]
  ])) return;
  if (!beginAction(button, "Recording...")) return;
  try {
    const { error } = await supabaseClient.from("financial_approval_limits").insert({
      vdc_id: currentVdcId,
      maximum_amount: amount,
      currency,
      resolution_reference: reference,
      resolution_date: resolutionDate,
      decision_summary: summary,
      effective_from: effectiveFrom,
      effective_until: effectiveUntil,
      approved_by: currentUser.id,
      recorded_by: currentUser.id
    });
    if (error) throw error;
    form.reset();
    $("#previewLimitAmount").value = "10000";
    $("#previewLimitReference").value = "PREVIEW-TEST-ONLY-2026-001";
    $("#previewLimitSummary").value = "PREVIEW TEST CONFIGURATION ONLY — authorised for software workflow testing; not a VDC resolution and not valid for real VDC transactions.";
    await initializePreviewApprovalLimits();
    finishAction(button, "success", "Preview approval limit recorded. No official VDC resolution was created.");
  } catch (error) {
    finishAction(button, "error", "Approval limit was not recorded: " + (error?.message || String(error)));
  }
});

async function loadFinanceRequests() {
  const message = $("#financeMessage");
  const list = $("#financeRequestsList");

  if (!currentVdcId) {
    message.textContent = "Your VDC could not be identified. Finance access is unavailable.";
    list.innerHTML = "";
    return;
  }

  message.textContent = "Loading payment requests...";
  list.innerHTML = "";

  const { data, error } = await supabaseClient
    .from("financial_payment_requests")
    .select("id, request_number, request_title, purpose, amount, currency, request_date, required_date, budget_reference, status, created_at, requested_by, verified_by, verified_at, verification_notes, approved_by, approved_at, approval_notes, rejected_by, rejected_at, rejection_reason, payment_reference")
    .eq("vdc_id", currentVdcId)
    .order("created_at", { ascending: false });

  if (error) {
    message.textContent = "Finance records are not visible to this account. Check finance permissions and database access policies.";
    return;
  }
  
  console.log("FINANCE REQUESTS:", data);

  // Resolve only the actors referenced by this VDC's visible requests.
  financeActorLabels = new Map();
  const financeActorIds = [...new Set((data || []).flatMap(row =>
    [row.requested_by, row.verified_by, row.approved_by, row.rejected_by].filter(Boolean)
  ))];
  if (financeActorIds.length) await loadFinanceActorLabels(financeActorIds);
  const [
    { data: canVerify, error: verifyError },
    { data: canApprove, error: approveError },
    { data: canReject, error: rejectError }
  ] = await Promise.all([
    supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId,
      requested_permission: "verify_payments"
    }),
    supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId,
      requested_permission: "approve_payments"
    }),
    supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId,
      requested_permission: "reject_payments"
    })
  ]);

  const mayVerifyPayments = !verifyError && canVerify === true;
  const mayApprovePayments = !approveError && canApprove === true;
  const mayRejectPayments = !rejectError && canReject === true;

  message.textContent = data?.length
    ? `Showing ${data.length} payment request(s) for this VDC. Actions are validated by the database.`
    : "No payment requests have been recorded for this VDC.";

  financeRequestCache = new Map((data || []).map(request => [request.id, request]));
  list.innerHTML = (data || []).map(request => {
    const status = String(request.status || "").replace(/_/g, " ");
    let actions = "";
    if (request.status === "pending_verification") {
      actions = `
        ${mayVerifyPayments ? `<button class="secondary" data-finance-action="verified" data-request-id="${escapeHtml(request.id)}">Confirm verification</button>` : ""}
        ${mayVerifyPayments ? `<button class="danger" data-finance-action="verification-rejected" data-request-id="${escapeHtml(request.id)}">Reject request</button>` : ""}`;
    } else if (request.status === "pending_approval") {
      actions = `
        ${mayApprovePayments ? `<button class="primary" data-finance-action="approved" data-request-id="${escapeHtml(request.id)}">Confirm approval</button>` : ""}
        ${mayRejectPayments ? `<button class="danger" data-finance-action="approval-rejected" data-request-id="${escapeHtml(request.id)}">Reject request</button>` : ""}`;
    }
    const money = `${escapeHtml(request.currency || "GMD")} ${Number(request.amount).toLocaleString()}`;
    return `
      <article class="record-card finance-card">
        <details class="finance-review">
          <summary>
            <span class="meta">
              <strong>${escapeHtml(request.request_title)}</strong>
              <small>${escapeHtml(request.request_number)} • ${money} • ${escapeHtml(status)}</small>
            </span>
            <span class="hint">Tap to review complete request details</span>
          </summary>
          <div class="finance-detail-grid">
            <div><strong>Request reference</strong><span>${escapeHtml(request.request_number)}</span></div>
            <div><strong>Amount</strong><span>${money}</span></div>
            <div><strong>Request date</strong><span>${escapeHtml(request.request_date || "—")}</span></div>
            <div><strong>Required date</strong><span>${escapeHtml(request.required_date || "Not specified")}</span></div>
            <div><strong>Budget reference</strong><span>${escapeHtml(request.budget_reference || "Not supplied")}</span></div>
            <div><strong>Current status</strong><span>${escapeHtml(status)}</span></div>
            <div><strong>Requested by</strong><span>${escapeHtml(financeActorLabel(request.requested_by))}</span></div>
            <div><strong>Verified by</strong><span>${escapeHtml(financeActorLabel(request.verified_by))}</span></div>
            <div><strong>Approved by</strong><span>${escapeHtml(financeActorLabel(request.approved_by))}</span></div>
            <div><strong>Rejected by</strong><span>${escapeHtml(financeActorLabel(request.rejected_by))}</span></div>
            <div class="wide"><strong>Purpose and justification</strong><span>${escapeHtml(request.purpose || "—")}</span></div>
            <div><strong>Submitted</strong><span>${escapeHtml(request.created_at || "—")}</span></div>
            ${request.verification_notes ? `<div class="wide"><strong>Verification notes</strong><span>${escapeHtml(request.verification_notes)}</span></div>` : ""}
            ${request.approval_notes ? `<div class="wide"><strong>Approval notes</strong><span>${escapeHtml(request.approval_notes)}</span></div>` : ""}
            ${request.rejection_reason ? `<div class="wide"><strong>Rejection reason</strong><span>${escapeHtml(request.rejection_reason)}</span></div>` : ""}
            ${request.payment_reference ? `<div><strong>Payment reference</strong><span>${escapeHtml(request.payment_reference)}</span></div>` : ""}
          </div>
          <div class="finance-actions">${actions}</div>
        </details>
      </article>`;
  }).join("");
  await loadFinancialReceipts();
}

const paymentSubmitButton = $("#submitPaymentRequestBtn");
if (paymentSubmitButton) {
  paymentSubmitButton.addEventListener("click", () => {
    const form = $("#paymentRequestForm");
    const invalidField = Array.from(form.elements).find(field =>
      field.willValidate && !field.checkValidity()
    );
    if (invalidField) {
      const label = invalidField.labels?.[0]?.textContent || invalidField.id || "a required field";
      $("#financeMessage").textContent = "Please complete or correct: " + label;
      invalidField.reportValidity();
    } else {
      $("#financeMessage").textContent = "Button tap detected. Sending form...";
    }
  });
}

$("#paymentRequestForm").addEventListener("submit", async event => {
  event.preventDefault();
  if (!financeSubmissionConfirmed) {
    financeSubmissionPreview();
    return;
  }
  financeSubmissionConfirmed = false;
  if (!currentUser || !currentVdcId) {
    $("#financeMessage").textContent = "Your login or VDC membership is not ready. Please sign in again.";
    return;
  }
  const requestCurrency = $("#paymentRequestCurrency").value;
  if (!mayManageVdcCurrencies) {
    $("#financeMessage").textContent = "Your account does not have permission to submit payment requests.";
    return;
  }
  if (!vdcMainCurrency) {
    $("#financeMessage").textContent = "The VDC main currency must be configured before payment requests can be submitted.";
    return;
  }
  if (!vdcEnabledCurrencies.some(row => row.currency_code === requestCurrency)) {
    $("#financeMessage").textContent = "Select a currency that is enabled for this VDC.";
    return;
  }

  const button = $("#submitPaymentRequestBtn");
  if(!beginAction(button,"Submitting…"))return;
  const requestId = crypto.randomUUID();
  const payload = {
    id: requestId,
    vdc_id: currentVdcId,
    request_number: makePaymentRequestNumber(),
    request_title: $("#paymentRequestTitle").value.trim(),
    purpose: $("#paymentRequestPurpose").value.trim(),
    amount: Number($("#paymentRequestAmount").value),
    currency: requestCurrency,
    requested_by: currentUser.id,
    status: "pending_verification",
    required_date: $("#paymentRequiredDate").value || null,
    budget_reference: $("#paymentBudgetReference").value.trim() || null
  };

  let requestSave; try { requestSave = await supabaseClient
    .from("financial_payment_requests")
    .insert(payload); } catch(requestError) { const detail=requestError?.message||String(requestError); $("#financeMessage").textContent="The request was not saved: "+detail; finishAction(button,"error","Payment request not submitted. "+detail); return; }
  const { error } = requestSave;

  if (error) {
    const errorMessage = error.code === "23505"
      ? "That request number already exists. Please submit again to generate another number."
      : "The request was not saved: " + error.message;
    $("#financeMessage").textContent = errorMessage;finishAction(button,"error",errorMessage);return;
  }

  $("#paymentRequestForm").reset();
  $("#paymentRequestCurrency").value = vdcEnabledCurrencies.some(row => row.currency_code === vdcMainCurrency)
    ? vdcMainCurrency
    : (vdcEnabledCurrencies[0]?.currency_code || "");
  updatePaymentRequestAmountPrecision();
  const { data: receipt } = await supabaseClient.from("financial_action_receipts")
    .select("*").eq("payment_request_id", requestId)
    .eq("event_type", "request_submitted").maybeSingle();
  $("#financeMessage").textContent = "Payment request submitted for verification. Receipt: " + (receipt?.receipt_number || "recorded in the receipt register");
  finishAction(button,"success","Payment request submitted for verification.");
  await loadFinanceRequests();
  if (receipt) await openFinancialReceipt(receipt);
});

let pendingFinanceDecision = null;
let financeRequestCache = new Map();
let financeActorLabels = new Map();
function financeActorLabel(userId) {
  return userId
    ? (financeActorLabels.get(userId) || "Name unavailable — " + String(userId).slice(0, 8))
    : "Not recorded";
}

async function loadFinanceActorLabels(userIds) {
  const ids = [...new Set((userIds || []).filter(Boolean))];
  if (!ids.length || !currentVdcId) return;
  const { data, error } = await supabaseClient.rpc("get_financial_actor_labels", {
    target_vdc_id: currentVdcId,
    target_user_ids: ids
  });
  if (error) return;
  for (const actor of data || []) {
    financeActorLabels.set(actor.user_id, [
      actor.full_name || "Name unavailable",
      actor.role_names || "VDC role not available"
    ].join(" — "));
  }
}
let financeSubmissionConfirmed = false;

function financeField(label, value) {
  return `<div class="finance-receipt-row"><strong>${escapeHtml(label)}</strong><span>${escapeHtml(value ?? "—")}</span></div>`;
}

function financeSubmissionPreview() {
  const form = $("#paymentRequestForm");
  if (!form.reportValidity()) return;
  const currency = $("#paymentRequestCurrency").value;
  if (!mayManageVdcCurrencies || !vdcMainCurrency) {
    $("#financeSubmissionMessage").textContent = "A finance officer must configure the VDC main currency before payment requests can be submitted.";
    return;
  }
  if (!vdcEnabledCurrencies.some(row => row.currency_code === currency)) {
    $("#financeSubmissionMessage").textContent = "Select a currency that is enabled for this VDC.";
    return;
  }
  const amount = Number($("#paymentRequestAmount").value);
  $("#financeSubmissionReview").innerHTML = [
    financeField("Request title", $("#paymentRequestTitle").value.trim()),
    financeField("Purpose and justification", $("#paymentRequestPurpose").value.trim()),
    financeField("Currency", currency),
    financeField("Amount", currency + " " + amount.toLocaleString()),
    financeField("Required date", $("#paymentRequiredDate").value || "Not specified"),
    financeField("Budget reference", $("#paymentBudgetReference").value.trim() || "Not supplied")
  ].join("");
  $("#financeSubmissionMessage").textContent = "Check every detail. Nothing will be submitted until you confirm below.";
  $("#financeSubmissionDialog").showModal();
}

$("#reviewPaymentRequestBtn")?.addEventListener("click", financeSubmissionPreview);
$("#confirmFinanceSubmission")?.addEventListener("click", () => {
  financeSubmissionConfirmed = true;
  $("#financeSubmissionDialog").close();
  $("#paymentRequestForm").requestSubmit();
});

async function openFinancialReceipt(data) {
  if (!data) return;
  await loadFinanceActorLabels([data.actor_user_id, data.recipient_user_id]);
  const snap = data.request_snapshot || {};
  $("#financeReceiptTitle").textContent = "Financial action receipt";
  $("#financeReceiptDetails").innerHTML = [
    financeField("Receipt number", data.receipt_number),
    financeField("Action", String(data.event_type || "").replace(/_/g, " ")),
    financeField("Request reference", snap.request_number),
    financeField("Request title", snap.request_title),
    financeField("Purpose", snap.purpose),
    financeField("Amount", (snap.currency || "GMD") + " " + Number(snap.amount || 0).toLocaleString()),
    financeField("Actor", financeActorLabel(data.actor_user_id)),
    financeField("Recipient", financeActorLabel(data.recipient_user_id)),
    financeField("Decision", data.action_decision || "Submitted"),
    financeField("Comments / reason", data.action_comments || "—"),
    financeField("Recorded at", data.created_at)
  ].join("");
  $("#financeReceiptDialog").showModal();
}

async function loadFinancialReceipts() {
  const list = $("#financeReceiptsList");
  if (!list || !currentVdcId || !currentUser) return;
  const { data, error } = await supabaseClient
    .from("financial_action_receipts")
    .select("id, receipt_number, event_type, payment_request_id, actor_user_id, recipient_user_id, action_decision, action_comments, request_snapshot, created_at")
    .eq("vdc_id", currentVdcId)
    .or(`actor_user_id.eq.${currentUser.id},recipient_user_id.eq.${currentUser.id}`)
    .order("created_at", { ascending: false })
    .limit(20);
  if (error) {
    list.innerHTML = '<p class="hint">Receipts are temporarily unavailable for this account.</p>';
    return;
  }
  await loadFinanceActorLabels((data || []).flatMap(receipt =>
    [receipt.actor_user_id, receipt.recipient_user_id]
  ));
  list.innerHTML = (data || []).map(receipt => {
    const snap = receipt.request_snapshot || {};
    const label = receipt.event_type === "request_rejected" ? "Request rejected"
      : receipt.event_type === "verification_completed" ? "Verification recorded"
      : receipt.event_type === "approval_completed" ? "Approval decision recorded"
      : "Request submitted";
    const isNotice = receipt.recipient_user_id === currentUser.id && receipt.event_type === "request_rejected";
    return `<article class="record-card finance-receipt-card">
      <div class="meta"><strong>${escapeHtml(label)}${isNotice ? " — notification" : ""}</strong>
      <small>${escapeHtml(receipt.receipt_number)} • ${escapeHtml(snap.request_number || "")}</small>
      <small>${escapeHtml(snap.request_title || "")} • ${escapeHtml(receipt.created_at || "")}</small></div>
      <button type="button" class="secondary" data-open-finance-receipt="${escapeHtml(receipt.id)}">View receipt</button>
    </article>`;
  }).join("") || '<p class="hint">No financial receipts yet.</p>';
}

$("#financeReceiptsList")?.addEventListener("click", async event => {
  const button = event.target.closest("[data-open-finance-receipt]");
  if (!button) return;
  const { data, error } = await supabaseClient.from("financial_action_receipts")
    .select("*").eq("id", button.dataset.openFinanceReceipt).maybeSingle();
  if (error || !data) {
    $("#financeMessage").textContent = "This receipt could not be opened.";
    return;
  }
  const snap = data.request_snapshot || {};
  $("#financeReceiptTitle").textContent = "Financial action receipt";
  $("#financeReceiptDetails").innerHTML = [
    financeField("Receipt number", data.receipt_number),
    financeField("Action", data.event_type.replace(/_/g, " ")),
    financeField("Request reference", snap.request_number),
    financeField("Request title", snap.request_title),
    financeField("Purpose", snap.purpose),
    financeField("Amount", (snap.currency || "GMD") + " " + Number(snap.amount || 0).toLocaleString()),
    financeField("Actor", financeActorLabel(data.actor_user_id)),
    financeField("Recipient", financeActorLabel(data.recipient_user_id)),
    financeField("Decision", data.action_decision || "Submitted"),
    financeField("Comments / reason", data.action_comments || "—"),
    financeField("Recorded at", data.created_at)
  ].join("");
  $("#financeReceiptDialog").showModal();
});

$("#closeFinanceReceipt")?.addEventListener("click", () => $("#financeReceiptDialog").close());
$("#printFinanceReceipt")?.addEventListener("click", () => printDialogContent("#financeReceiptDetails","Financial action receipt"));



$("#financeRequestsList").addEventListener("click", event => {
  const button = event.target.closest("[data-finance-action]");
  if (!button) return;

  const action = button.dataset.financeAction;
  const rejected = action.endsWith("rejected");
  const stage = action.startsWith("verification") || action === "verified"
    ? "verification"
    : "final_approval";
  const decision = rejected ? "rejected" : (stage === "verification" ? "verified" : "approved");

  pendingFinanceDecision = { button, requestId: button.dataset.requestId, stage, decision };
  const request = financeRequestCache.get(button.dataset.requestId);
  if (request) {
    $("#financeDecisionReview").innerHTML = [
      financeField("Request reference", request.request_number),
      financeField("Title", request.request_title),
      financeField("Amount", (request.currency || "GMD") + " " + Number(request.amount).toLocaleString()),
      financeField("Purpose", request.purpose),
      financeField("Required date", request.required_date || "Not specified"),
      financeField("Budget reference", request.budget_reference || "Not supplied"),
      financeField("Request date", request.request_date || "—"),
      financeField("Submitted at", request.created_at || "—"),
      financeField("Current status", String(request.status || "").replace(/_/g, " ")),
      financeField("Requested by", financeActorLabel(request.requested_by)),
      financeField("Verified by", financeActorLabel(request.verified_by)),
      financeField("Approved by", financeActorLabel(request.approved_by)),
      financeField("Rejected by", financeActorLabel(request.rejected_by)),
      financeField("Verification notes", request.verification_notes || "—"),
      financeField("Approval notes", request.approval_notes || "—"),
      financeField("Rejection reason", request.rejection_reason || "—"),
      financeField("Payment reference", request.payment_reference || "—")
    ].join("");
  }
  $("#financeDecisionTitle").textContent = rejected
    ? "Reject payment request"
    : decision === "verified" ? "Verify payment request" : "Approve payment request";
  $("#financeDecisionPrompt").textContent = rejected
    ? "Enter the reason. A written reason is required and will be saved in the approval history."
    : "Add an optional comment, then confirm your decision.";
  $("#financeDecisionReasonLabel").textContent = rejected ? "Reason for rejection *" : "Comments (optional)";
  $("#financeDecisionReason").value = "";
  $("#financeDecisionReason").required = rejected;
  $("#financeDecisionMessage").textContent = "";
  $("#confirmFinanceDecision").textContent = rejected
    ? "Confirm rejection"
    : decision === "verified" ? "Confirm verification" : "Confirm approval";
  $("#confirmFinanceDecision").disabled = false;
  $("#financeDecisionDialog").showModal();
});

const closeFinanceDecision = () => {
  pendingFinanceDecision = null;
  $("#financeDecisionDialog").close();
};
$("#cancelFinanceDecision").addEventListener("click", closeFinanceDecision);
$("#cancelFinanceDecisionBottom").addEventListener("click", closeFinanceDecision);

window.confirmFinanceDecisionAction = async event => {
  event.preventDefault();
  const message = $("#financeDecisionMessage");
  const confirmButton = $("#confirmFinanceDecision");

  if (!pendingFinanceDecision) {
    message.textContent = "No pending finance decision was found. Close this window and try again.";
    return;
  }

  const { button, requestId, stage, decision } = pendingFinanceDecision;
  const comments = $("#financeDecisionReason").value.trim();
  if (decision === "rejected" && !comments) {
    message.textContent = "A written rejection reason is required.";
    return;
  }

  if(!beginAction(confirmButton,decision==="rejected"?"Rejecting…":decision==="verified"?"Verifying…":"Approving…"))return;
  button.disabled = true;
  message.textContent = "Recording decision... Please wait.";

  try {
    const { error } = await supabaseClient.rpc("record_financial_approval", {
      p_payment_request_id: requestId,
      p_approval_stage: stage,
      p_decision: decision,
      p_comments: comments || null,
      p_delegation_id: null
    });

    if (error) {
      message.textContent = "Decision not recorded: " + error.message;
      confirmButton.disabled = false;button.disabled = false;
      finishAction(confirmButton,"error","Finance decision not recorded. "+error.message);return;
    }

    $("#financeDecisionDialog").close();
    pendingFinanceDecision = null;
    const eventType = decision === "rejected" ? "request_rejected"
      : decision === "verified" ? "verification_completed" : "approval_completed";
    const { data: receipt } = await supabaseClient.from("financial_action_receipts")
      .select("*").eq("payment_request_id", requestId)
      .eq("event_type", eventType).eq("actor_user_id", currentUser.id)
      .order("created_at", { ascending: false }).limit(1).maybeSingle();
    $("#financeMessage").textContent = "Decision recorded. Receipt: " + (receipt?.receipt_number || "recorded in the receipt register");
    finishAction(confirmButton,"success",decision==="rejected"?"Payment request rejected.":decision==="verified"?"Payment request verified.":"Payment request approved.");
    await loadFinanceRequests();
    if (receipt) await openFinancialReceipt(receipt);
  } catch (error) {
    message.textContent = "Unexpected error: " + (error?.message || String(error));
    confirmButton.disabled = false;button.disabled = false;
    finishAction(confirmButton,"error","Finance decision failed. "+(error?.message||String(error)));
  }
};

let pendingApplicantMap = new Map();
let selectedApplicantAccountId = null;

function applicantValue(value) {
  return value === null || value === undefined || value === "" ? "Not provided" : String(value);
}

function showApplicantReview(accountId) {
  const applicant = pendingApplicantMap.get(accountId);
  if (!applicant) return;
  selectedApplicantAccountId = accountId;
  $("#applicantReviewTitle").textContent = applicant.full_name || "Applicant details";
  const details = [
    ["Full name", applicant.full_name],
    ["Membership ID", applicant.membership_id],
    ["Membership status", applicant.status],
    ["Member category", applicant.category],
    ["Phone number", applicant.phone],
    ["Email address", applicant.email],
    ["Residential status", applicant.residential_status],
    ["Current residence", applicant.current_residence],
    ["Membership registration date", applicant.registration_date],
    ["App account created", applicant.account_created_at ? new Date(applicant.account_created_at).toLocaleString() : null]
  ];
  $("#applicantReviewDetails").innerHTML = details.map(([label,value]) =>
    `<div class="detail-row"><small>${escapeHtml(label)}</small><div>${escapeHtml(applicantValue(value))}</div></div>`
  ).join("");
  $("#applicantIdentityCheck").checked = false;
  $("#applicantMembershipCheck").checked = false;
  $("#confirmApplicantApproval").disabled = true;
  $("#applicantReviewMessage").textContent = "Compare these details with the official VDC membership register before making a decision.";
  $("#applicantDialog").showModal();
}

function updateApplicantApprovalReady() {
  $("#confirmApplicantApproval").disabled =
    !($("#applicantIdentityCheck").checked && $("#applicantMembershipCheck").checked);
}

async function approveApplicant(accountId, button) {
  if (!confirm("Have you personally verified the applicant's identity and approved VDC membership, and do you intend to activate this account?")) return;
  if(!beginAction(button,"Approving…"))return;
  try{
    const { data, error } = await supabaseClient.rpc("approve_user_account", {target_user_id: accountId});
    if (error || data !== true) throw error || new Error("Approval could not be completed.");
    $("#applicantReviewMessage").textContent = "Account approved successfully.";
    finishAction(button,"success","Account approved successfully.");
    $("#applicantDialog").close();
    $("#approvalMessage").textContent = "Account approved successfully.";
    await loadPendingAccounts();
  }catch(error){
    const message=error?.message||"Unexpected approval error.";
    $("#applicantReviewMessage").textContent=message;
    finishAction(button,"error","Account approval failed. "+message);
  }
}

async function loadPendingAccounts() {
  const message = $("#approvalMessage");
  const list = $("#pendingAccountsList");
  message.textContent = "Loading pending accounts...";
  list.innerHTML = "";
  pendingApplicantMap = new Map();

  const { data: pending, error } = await supabaseClient
    .from("user_accounts")
    .select("id, member_id, created_at")
    .eq("account_status", "pending");

  if (error) {
    message.textContent = "Could not load pending accounts. Check the account access policies.";
    return;
  }
  if (!pending?.length) {
    message.textContent = "There are no pending accounts visible to you.";
    return;
  }

  const memberIds = pending.map(row => row.member_id);
  const { data: members, error: membersError } = await supabaseClient
    .from("members")
    .select("id, full_name, membership_id, status, vdc_id, phone, email, category, residential_status, current_residence, registration_date")
    .in("id", memberIds)
    .eq("vdc_id", currentVdcId);

  if (membersError) {
    message.textContent = "Could not load applicant details. Check the member-record access policy.";
    return;
  }

  const memberMap = new Map((members || []).map(m => [m.id, m]));
  const sameVdcPending = pending.filter(row => memberMap.has(row.member_id));
  if (!sameVdcPending.length) {
    message.textContent = "No pending accounts for your VDC were found.";
    return;
  }

  message.textContent = "Open View application for each applicant. Verify identity and membership against the official VDC register before approval.";
  list.innerHTML = sameVdcPending.map(row => {
    const m = memberMap.get(row.member_id);
    pendingApplicantMap.set(row.id, {...m, account_created_at: row.created_at});
    return `<article class="record-card approval-card">
      <div class="meta">
        <strong>${escapeHtml(m.full_name || "Name unavailable")}</strong>
        <small>${escapeHtml(m.membership_id || "No membership number")} • Membership: ${escapeHtml(m.status || "Unknown")}</small>
      </div>
      <button class="secondary" data-view-applicant="${escapeHtml(row.id)}">View application</button>
    </article>`;
  }).join("");
}

$("#pendingAccountsList").addEventListener("click", event => {
  const button = event.target.closest("[data-view-applicant]");
  if (button) showApplicantReview(button.dataset.viewApplicant);
});

$("#applicantIdentityCheck").addEventListener("change", updateApplicantApprovalReady);
$("#applicantMembershipCheck").addEventListener("change", updateApplicantApprovalReady);
$("#closeApplicantDialog").addEventListener("click", () => $("#applicantDialog").close());
$("#confirmApplicantApproval").addEventListener("click", async () => {
  if (!selectedApplicantAccountId) return;
  await approveApplicant(selectedApplicantAccountId, $("#confirmApplicantApproval"));
});



// Central protected-session lock. Local Officer Toolkit records remain in localStorage;
// only in-memory copies and rendered protected views are cleared.
function lockProtectedSession(message = "Your session has ended. Please sign in again.") {
  authLifecycleGeneration++;
  currentUser = null;
  currentMemberFullName = "";
  currentVdcId = null;
  currentRoleCodes = new Set();
  STORAGE_KEY = STORAGE_KEY_BASE;
  records = [];
  localRecords = [];
  currentRecordId = null;
  currentVdcMemberId = null;
  currentOfficerVacancyId = null;
  officerVacancies = [];
  officerPositionApplications = [];
  canManageOfficerVacancies = false;
  canReviewOfficerApplications = false;
  canViewMembership = false;
  canManageMembership = false;
  canApproveMembership = false;
  canIssueMembershipCards = false;
  selectedCardMemberId = null;
  currentIssuedMembershipCard = null;
  selectedCardIssueCount = 0;
  membershipMembers = [];
  membershipApplications = [];
  membershipVerifications = [];
  membershipRoles = [];
  membershipAssignments = [];
  membershipCustomPositions = [];
  membershipAppointmentRequests = [];
  selectedMembershipApplicationId = null;
  selectedProfileMemberId = null;
  canViewGroups = false;
  canManageGroups = false;
  canApproveGroupAppointments = false;
  vdcGroups = [];
  vdcGroupMemberships = [];
  selectedVdcGroupId = null;
  vdcCurrencyCatalog = [];
  vdcEnabledCurrencies = [];
  vdcMainCurrency = null;
  mayManageVdcCurrencies = false;
  mayAuditFinance = false;
  mayViewFinances = false;
  financeTransactionCache = new Map();
  financeTransactionApprovalCache = new Map();
  financeTransactionAccountLabels = new Map();
  authenticatedUserId = "unavailable";
  authLookupError = null;
  pendingTransactionAction = null;
  financeTransferRates = [];
  reportCanView = false;
  reportCanCreate = false;
  reportCanSecretaryReview = false;
  reportCanChairReview = false;
  reportMemberId = null;
  reportRows = [];
  editingOfficerReportId = null;
  editingOfficerReportStatus = "draft";
  canRecordPreviewApprovalLimit = false;
  pendingFinanceDecision = null;
  financeRequestCache = new Map();
  financeActorLabels = new Map();
  financeSubmissionConfirmed = false;
  pendingApplicantMap = new Map();
  selectedApplicantAccountId = null;
  documentsCanManage = false;
  documentsCanView = false;
  documentsCanViewAll = false;
  vdcDocuments = [];
  resetSignedInPhoto();
  document.querySelectorAll("#appShell dialog[open]").forEach(dialog => {
    try { dialog.close(); } catch {}
  });
  const recordsList = $("#recordsList");
  if (recordsList) recordsList.replaceChildren();
  // Remove rendered data and unsaved form values before another account can enter.
  document.querySelectorAll("#appShell .records-list").forEach(list => list.replaceChildren());
  document.querySelectorAll("#appShell form").forEach(form => {
    try { form.reset(); } catch {}
  });
  const membershipPrint = $("#membershipRegisterPrint");
  if (membershipPrint) { membershipPrint.replaceChildren(); membershipPrint.hidden = true; }
  const dialogBody = $("#dialogBody");
  if (dialogBody) dialogBody.replaceChildren();
  [
    "#membershipTab", "#officerOpportunitiesTab", "#approvalsTab",
    "#financeTab", "#reportsTab", "#documentsTab", "#membershipCardsTab",
    "#reportsQuickCard", "#dashboardVacancyNotificationsCard"
  ].forEach(selector => {
    const node = $(selector);
    if (node) node.hidden = true;
  });
  const signedInName = $("#signedInName");
  const signedInRoles = $("#signedInRoles");
  if (signedInName) signedInName.textContent = "Not signed in";
  if (signedInRoles) signedInRoles.textContent = "";
  const recordCount = $("#recordCount");
  const draftCount = $("#draftCount");
  if (recordCount) recordCount.textContent = "0";
  if (draftCount) draftCount.textContent = "0";
  $("#appShell").hidden = true;
  $("#loginScreen").hidden = false;
  $("#resetPasswordScreen").hidden = true;
  const standardLoginCard = $("#loginScreen > .login-card");
  if (standardLoginCard) standardLoginCard.hidden = false;
  $("#signOutBtn").hidden = true;
  $("#loginForm").reset();
  if (message) showLoginMessage(message);
}

$("#signOutBtn").addEventListener("click", async () => {
  const button=$("#signOutBtn");
  if(!beginAction(button,"Signing out…"))return;
  try{
    const { error } = await supabaseClient.auth.signOut();
    if(error)throw error;
    lockProtectedSession("You have signed out.");
    finishAction(button,"success","Signed out successfully.");
  }catch(error){
    showLoginMessage("Sign out failed: "+(error?.message||"Please try again."));
    finishAction(button,"error","Sign out failed. "+(error?.message||"Please try again."));
  }
});

async function restoreLoginSession() {
  const generation = authLifecycleGeneration;
  const { data, error } = await supabaseClient.auth.getSession();
  if (generation !== authLifecycleGeneration) return;

  if (error) {
  showLoginMessage("Sign-in failed. Check your email and password.");
  return;
  }

  if (data.session) {
    await openUserAccount(data.session.user);
  }
}supabaseClient.auth.onAuthStateChange((event, session) => {
  // Keep this callback synchronous: Supabase warns against awaiting Supabase
  // operations from inside onAuthStateChange.
  if (event === "SIGNED_OUT") {
    lockProtectedSession("Your session has ended. Please sign in again.");
    return;
  }
  if (event === "PASSWORD_RECOVERY") {
    lockProtectedSession("Set a new password to continue.");
    $("#loginScreen").hidden = false;
    $("#appShell").hidden = true;
    const standardLoginCard = $("#loginScreen > .login-card");
    if (standardLoginCard) standardLoginCard.hidden = true;
    $("#resetPasswordScreen").hidden = false;
  }
});

// Re-check account status when a backgrounded app returns to the foreground.
// A revoked VDC account is locked even if the Supabase access token has not expired.
async function revalidateActiveAccount() {
  if (!currentUser || accountRevalidationInProgress) return;
  const user = currentUser;
  const generation = authLifecycleGeneration;
  accountRevalidationInProgress = true;
  try {
    const { data: account, error } = await supabaseClient
      .from("user_accounts")
      .select("account_status")
      .eq("id", user.id)
      .maybeSingle();
    if (generation !== authLifecycleGeneration || currentUser?.id !== user.id) return;
    if (error || account?.account_status !== "active") {
      lockProtectedSession(error
        ? "Your account status could not be verified. Access has been locked; please sign in again."
        : "Your VDC account is no longer active. Please contact the administrator.");
      void supabaseClient.auth.signOut();
    }
  } catch {
    if (generation === authLifecycleGeneration && currentUser?.id === user.id) {
      lockProtectedSession("Your account status could not be verified. Access has been locked; please sign in again.");
      void supabaseClient.auth.signOut();
    }
  } finally {
    accountRevalidationInProgress = false;
  }
}
document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "visible") void revalidateActiveAccount();
});
window.addEventListener("focus", () => void revalidateActiveAccount());

const publicVerificationToken=new URLSearchParams(window.location.search).get("verify-card");
if(publicVerificationToken){verifyPublicMembershipCard(publicVerificationToken);}else{restoreLoginSession();}

$("#forgotPasswordLink").addEventListener("click", async event => {
  event.preventDefault();

  const email = $("#loginEmail").value.trim();

  if (!email) {
    showLoginMessage("Enter your email address first.");
    $("#loginEmail").focus();
    return;
  }

  showLoginMessage("Sending password reset email...");

  const { error } = await supabaseClient.auth.resetPasswordForEmail(email, {
    redirectTo: window.TORRO_BAH_CONFIG?.authRedirectUrl || window.location.href
  });

  if (error) {
    showLoginMessage("Password reset request failed: " + error.message);
    return;
  }

  showLoginMessage("Password reset instructions have been sent to your email.");
});
$("#resetPasswordForm").addEventListener("submit", async event => {
  event.preventDefault();

  const password = $("#newPassword").value;
  const confirmPassword = $("#confirmNewPassword").value;

  if (password !== confirmPassword) {
    $("#resetPasswordMessage").textContent = "Passwords do not match.";
    return;
  }

  $("#resetPasswordMessage").textContent = "Updating password...";

  const { error } = await supabaseClient.auth.updateUser({
    password: password
  });

  if (error) {
    $("#resetPasswordMessage").textContent =
      "Password update failed. Please try again.";
    return;
  }

  $("#resetPasswordMessage").textContent =
    "Password updated successfully. Please sign in.";

  await supabaseClient.auth.signOut();

  $("#resetPasswordScreen").hidden = true;
  $("#loginScreen").hidden = false;
  const standardLoginCard = $("#loginScreen > .login-card");
  if (standardLoginCard) standardLoginCard.hidden = false;
});


// DOCUMENT MANAGEMENT — private VDC file register
let documentsCanManage=false,documentsCanView=false,documentsCanViewAll=false;
let vdcDocuments=[];

const vdcDocumentCategories=[
 ["constitution","Constitution"],
 ["disciplinary_procedure","Disciplinary procedure"],
 ["governance_policy","Governance policy / code"],
 ["meeting_minutes","Meeting minutes"],
 ["meeting_attendance","Meeting attendance"],
 ["resolution","Approved resolution"],
 ["correspondence_incoming","Incoming correspondence"],
 ["correspondence_outgoing","Outgoing correspondence"],
 ["project_proposal","Project proposal"],
 ["project_agreement","Project agreement"],
 ["project_report","Project report"],
 ["project_supporting","Project supporting document"],
 ["procurement_document","Procurement document"],
 ["asset_record","Asset record"],
 ["stakeholder_document","Stakeholder document"],
 ["general_record","General VDC record"],
 ["invoice","Invoice"],
 ["quotation","Quotation"],
 ["payment_voucher","Payment voucher"],
 ["receipt","Receipt"],
 ["delivery_note","Delivery note"],
 ["completion_certificate","Completion certificate"],
 ["bank_deposit_slip","Bank deposit slip"],
 ["withdrawal_evidence","Withdrawal evidence"],
 ["transfer_confirmation","Transfer confirmation"],
 ["approval_evidence","Financial approval evidence"],
 ["construction_document","Construction document"],
 ["code_of_conduct","Code of conduct"],
 ["other","Other"]
];

function setDocumentsSubpage(page){
 if(page==="upload"&&!documentsCanManage){toast("Only the Secretary General can upload and register institutional documents.","error");page="menu";}
 const pages={menu:"#documentsMenuSection",register:"#documentsRegisterSection",upload:"#documentsUploadSection"};
 Object.entries(pages).forEach(([key,selector])=>{
  const node=$(selector);
  if(node)node.hidden=key!==page;
 });
 document.querySelectorAll("[data-document-page]").forEach(button=>{
  const active=button.dataset.documentPage===page;
  button.classList.toggle("active",active);
  button.setAttribute("aria-selected",String(active));
 });
 const target=$(pages[page]);
 if(target)requestAnimationFrame(()=>target.scrollIntoView({behavior:"smooth",block:"start"}));
}
document.querySelectorAll("[data-document-page]").forEach(button=>
 button.addEventListener("click",()=>setDocumentsSubpage(button.dataset.documentPage)));
document.querySelectorAll("[data-document-back]").forEach(button=>
 button.addEventListener("click",()=>setDocumentsSubpage("menu")));

async function initializeDocumentsPanel(){
 const tab=$("#documentsTab"),message=$("#documentsMessage");
 documentsCanManage=false;documentsCanView=false;documentsCanViewAll=false;
 if(!tab||!message)return;
 tab.hidden=true;
 if(!currentVdcId||!currentUser){message.textContent="Your VDC membership could not be identified. Documents are unavailable.";return;}
 message.textContent="Checking document permissions...";
 const {data:permissionRows,error}=await supabaseClient.rpc("get_my_vdc_permissions",{target_vdc_id:currentVdcId});
 if(error){message.textContent="Document permissions could not be checked: "+error.message;return;}
 const granted=new Set((permissionRows||[]).map(row=>row.permission_code));
 documentsCanManage=granted.has("manage_documents");
 documentsCanViewAll=documentsCanManage||granted.has("view_documents");
 documentsCanView=documentsCanViewAll||granted.has("view_member_governance_documents");
 if(!documentsCanView){
  message.textContent="Your account does not currently have permission to access the VDC document register.";
  return;
 }
 tab.hidden=false;
 const uploadButton=document.querySelector('[data-document-page="upload"]');
 if(uploadButton)uploadButton.hidden=!documentsCanManage;
 $("#documentsUploadAccessNote").textContent=documentsCanManage
  ?"Secretary General access: you can upload and register official documents. Registered originals cannot be replaced or deleted."
  :documentsCanViewAll
   ?"Authorised officer access: read-only. You can search, open and download documents allowed by your role, but cannot upload or change records."
   :"Approved member access: read-only for the Constitution, Code of Conduct, governance policies, approved resolutions and disciplinary procedures. Confidential case files, financial records and internal operational documents remain restricted.";
 await loadVdcDocuments();
 message.textContent=documentsCanManage
  ?"Secure document register ready. You may manage uploads; registered originals remain protected."
  :documentsCanViewAll
   ?"Secure document register ready in authorised read-only mode."
   :"General governance documents are ready in approved-member read-only mode.";
 setDocumentsSubpage("menu");
}

function formatDocumentSize(bytes){
 const n=Number(bytes)||0;
 return n>=1048576?(n/1048576).toFixed(1)+" MB":Math.max(1,Math.round(n/1024))+" KB";
}
function documentCategoryLabel(code){
 return vdcDocumentCategories.find(item=>item[0]===code)?.[1]||code||"Uncategorised";
}
function renderVdcDocuments(){
 const list=$("#documentsList");
 if(!list)return;
 const query=($("#documentsSearch")?.value||"").trim().toLowerCase();
 const category=$("#documentsCategoryFilter")?.value||"";
 const filtered=vdcDocuments.filter(item=>{
  const hay=[item.document_title,item.original_file_name,item.description,item.document_category].join(" ").toLowerCase();
  return (!query||hay.includes(query))&&(!category||item.document_category===category);
 });
 list.innerHTML=filtered.length?filtered.map(item=>'<article class="record-card document-record-card"><div class="meta"><strong>'+escapeHtml(item.document_title||item.original_file_name)+'</strong><small>'+escapeHtml(documentCategoryLabel(item.document_category))+' • '+escapeHtml(item.document_date||"Date not recorded")+' • '+escapeHtml(formatDocumentSize(item.file_size_bytes))+'</small><small>'+escapeHtml(item.original_file_name)+'</small></div><button type="button" data-open-vdc-document="'+escapeHtml(item.id)+'">Open file</button></article>').join(""):'<p class="hint">No matching documents are registered. Use Upload a document to add the first record.</p>';
 const count=$("#documentsCount");
 if(count)count.textContent=filtered.length+" document"+(filtered.length===1?"":"s");
}
async function loadVdcDocuments(){
 const list=$("#documentsList");
 if(list)list.innerHTML='<p class="hint">Loading VDC documents...</p>';
 const {data,error}=await supabaseClient.from("vdc_documents")
  .select("id,document_title,document_category,original_file_name,storage_path,mime_type,file_size_bytes,description,document_date,uploaded_by,created_at")
  .eq("vdc_id",currentVdcId).order("created_at",{ascending:false});
 if(error){
  if(list)list.innerHTML='<p class="notice warning">Documents could not be loaded: '+escapeHtml(error.message)+'</p>';
  return;
 }
 vdcDocuments=data||[];
 renderVdcDocuments();
}
$("#documentsSearch")?.addEventListener("input",renderVdcDocuments);
$("#documentsCategoryFilter")?.addEventListener("change",renderVdcDocuments);
$("#documentsList")?.addEventListener("click",async event=>{
 const button=event.target.closest("[data-open-vdc-document]");
 if(!button)return;
 const record=vdcDocuments.find(item=>item.id===button.dataset.openVdcDocument);
 if(!record)return;
 if(!beginAction(button,"Preparing secure link…"))return;
 try{
  const {data,error}=await supabaseClient.storage.from("vdc-documents").createSignedUrl(record.storage_path,300);
  if(error)throw error;
  const anchor=document.createElement("a");
  anchor.href=data.signedUrl;anchor.target="_blank";anchor.rel="noopener noreferrer";
  anchor.click();
  finishAction(button,"success","Secure link opened.",{finalLabel:"Opened ✓"});
 }catch(error){
  finishAction(button,"error","Could not open file: "+(error?.message||String(error)),{finalLabel:"Try again"});
 }
});

$("#vdcDocumentUploadForm")?.addEventListener("submit",async event=>{
 event.preventDefault();
 const form=$("#vdcDocumentUploadForm");
 const button=form.querySelector('button[type="submit"]');
 const title=$("#vdcDocumentTitle").value.trim();
 const category=$("#vdcDocumentCategory").value;
 const description=$("#vdcDocumentDescription").value.trim();
 const documentDate=$("#vdcDocumentDate").value||null;
 const file=$("#vdcDocumentFile").files?.[0];
 const allowed=["application/pdf","image/jpeg","image/png","application/msword","application/vnd.openxmlformats-officedocument.wordprocessingml.document","application/vnd.ms-excel","application/vnd.openxmlformats-officedocument.spreadsheetml.sheet","text/plain"];
 if(!documentsCanManage||!currentVdcId||!currentUser){toast("Only the Secretary General can upload and register institutional documents.","error");return;}
 if(!title||title.length<3||title.length>200){toast("Enter a document title between 3 and 200 characters.","error");return;}
 if(!file){toast("Choose a document file to upload.","error");return;}
 if(!allowed.includes(file.type)){toast("This file type is not supported. Use PDF, JPG, PNG, Word, Excel or TXT.","error");return;}
 if(file.size<=0||file.size>15728640){toast("The file must be smaller than or equal to 15 MB.","error");return;}
 if(!confirmActionReview("Upload VDC document",[["Title",title],["Category",documentCategoryLabel(category)],["File",file.name],["Size",formatDocumentSize(file.size)],["Document date",documentDate||"Not supplied"],["Effect","A private, read-only original will be added to the VDC document register."]]))return;
 if(!beginAction(button,"Uploading document…"))return;
 $("#vdcDocumentUploadMessage").textContent="Uploading the original file to private VDC storage...";
 let storagePath=null;
 try{
  const safeName=file.name.replace(/[^a-zA-Z0-9._-]+/g,"_").slice(-100)||"document";
  const unique=(window.crypto?.randomUUID?window.crypto.randomUUID():Date.now()+"-"+Math.random().toString(36).slice(2));
  storagePath=currentVdcId+"/"+category+"/"+currentUser.id+"/"+unique+"-"+safeName;
  const uploaded=await supabaseClient.storage.from("vdc-documents").upload(storagePath,file,{upsert:false,contentType:file.type});
  if(uploaded.error)throw uploaded.error;
  const {error}=await supabaseClient.from("vdc_documents").insert({
   vdc_id:currentVdcId,document_title:title,document_category:category,
   original_file_name:file.name,storage_path:storagePath,mime_type:file.type,
   file_size_bytes:file.size,description:description||null,document_date:documentDate,
   uploaded_by:currentUser.id
  });
  if(error){
   await supabaseClient.storage.from("vdc-documents").remove([storagePath]);
   storagePath=null;
   throw error;
  }
  form.reset();
  $("#vdcDocumentUploadMessage").textContent="Document uploaded and registered successfully.";
  await loadVdcDocuments();
  finishAction(button,"success","Document uploaded and registered successfully.",{finalLabel:"Uploaded ✓"});
  showActionFeedback("The document has been added to the private VDC register.","success");
  setDocumentsSubpage("register");
 }catch(error){
  $("#vdcDocumentUploadMessage").textContent="Upload failed: "+(error?.message||String(error));
  finishAction(button,"error","Document was not registered. "+(error?.message||String(error)),{finalLabel:"Try again"});
 }
});
