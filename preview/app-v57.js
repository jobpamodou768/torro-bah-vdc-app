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
let currentRecordId = null;
let deferredInstall = null;
let currentUser = null;
let currentVdcId = null;
let currentRoleCodes = new Set();

function loadRecords(){try{return JSON.parse(localStorage.getItem(STORAGE_KEY)||"[]")}catch{return []}}
function persist(){localStorage.setItem(STORAGE_KEY,JSON.stringify(records));updateCounts()}
function updateCounts(){$("#recordCount").textContent=records.length;$("#draftCount").textContent=records.filter(r=>r.status==="Draft").length;$("#roleCount").textContent=templates.length}
let toastTimer=null;
function toast(msg,type="info"){
 const t=$("#toast");if(!t)return;
 t.textContent=msg;t.dataset.state=type;t.setAttribute("role","status");t.setAttribute("aria-live",type==="error"?"assertive":"polite");
 t.classList.add("show");clearTimeout(toastTimer);toastTimer=setTimeout(()=>t.classList.remove("show"),type==="error"?6500:4500);
}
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
 if(message)toast(message,state);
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
function save(status){
 const button=status==="Draft"?$("#saveDraftBtn"):$("#recordForm button[type='submit']");
 if(!selectedTemplate()){const message="No authorised officer template is available.";toast(message,"error");finishAction(button,"error",message);return;}
 if(!beginAction(button,status==="Draft"?"Saving…":"Submitting…"))return;
 const data=formData(status);
 if(!confirmActionReview(status==="Draft"?"Save officer record draft":"Submit officer record",Object.entries(data).filter(([key])=>!["id","createdAt","description"].includes(key)).map(([key,value])=>[key.replace(/([A-Z])/g," $1"),value])))return;
 const idx=records.findIndex(r=>r.id===data.id);
 if(idx>=0)records[idx]={...records[idx],...data,updatedAt:new Date().toISOString()};
 else records.unshift(data);
 persist();renderRecords();const message=status==="Draft"?"Draft saved on this device":"Record saved on this device";finishAction(button,"success",message);resetForm();
}
function renderRecords(){
 const q=$("#searchRecords").value.toLowerCase();
 const filtered=records.filter(r=>[r.recordTitle,r.role,r.template,r.reference].join(" ").toLowerCase().includes(q));
 $("#recordsList").innerHTML=filtered.length?filtered.map(r=>`<article class="record-card"><div class="meta"><strong>${escapeHtml(r.recordTitle||r.template)}</strong><small>${escapeHtml(r.role)} • ${escapeHtml(r.recordDate||"No date")} • ${escapeHtml(r.status)}</small></div><button data-open="${r.id}">Open</button></article>`).join(""):`<p class="hint">No saved records yet. Create a record in the Officer Toolkit.</p>`;
}
function openRecord(id){
 const r=records.find(x=>x.id===id);if(!r)return;
 currentRecordId=id;
 $("#dialogTitle").textContent=r.recordTitle||r.template;
 const skip=new Set(["id","createdAt","updatedAt","description"]);
 $("#dialogBody").innerHTML=Object.entries(r).filter(([k])=>!skip.has(k)).map(([k,v])=>`<div class="detail-row"><small>${escapeHtml(k.replace(/([A-Z])/g," $1").replace(/^./,s=>s.toUpperCase()))}</small><div>${escapeHtml(v||"—")}</div></div>`).join("");
 $("#recordDialog").showModal();
}
function printRecord(){
 const r=records.find(x=>x.id===currentRecordId);if(!r)return;
 $("#dialogBody").dataset.printTitle=r.recordTitle||r.template;
 window.print();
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
   const map=new Map(records.map(r=>[r.id,r]));parsed.records.forEach(r=>{if(r&&r.id)map.set(r.id,r)});
   records=[...map.values()].sort((a,b)=>(b.createdAt||"").localeCompare(a.createdAt||""));persist();renderRecords();toast("Backup imported successfully.");
  }catch(error){toast("Backup import failed: "+(error?.message||"Could not read that file."),"error");}
 };
 reader.onerror=()=>toast("Backup import failed: the selected file could not be read.","error");
 try{reader.readAsText(file);}catch(error){toast("Backup import failed: "+(error?.message||"Could not read that file."),"error");}
}
function switchTab(tab){
 document.querySelectorAll(".tab").forEach(b=>b.classList.toggle("active",b.dataset.tab===tab));
 document.querySelectorAll(".panel").forEach(p=>p.classList.toggle("active",p.id===tab));
}
function setModuleSubpage(module,page){
 const config=module==="membership"
  ? {buttons:"[data-membership-page]",pages:{register:"#membershipRegisterSection",applications:"#membershipApplicationsSection",officers:"#officerAppointmentsSection",groups:"#membershipGroupsSection",cards:"#membershipCardsSection"}}
  : {buttons:"[data-finance-page]",pages:{payments:"#financePaymentsPage",accounts:"#financeAccountsPage",transactions:"#financeTransactionsPage",currencies:"#financeCurrenciesPage"}};
 Object.entries(config.pages).forEach(([key,selector])=>{
  const node=$(selector);
  if(node) node.hidden=key!==page;
 });
 document.querySelectorAll(config.buttons).forEach(button=>{
  const active=button.dataset[module+"Page"]===page;
  button.classList.toggle("active",active);
  button.setAttribute("aria-selected",String(active));
 });
}
function refreshFinanceSubpages(){
 [["accounts","#financeAccountsSection"],["transactions","#financeTransactionsSection"],["currencies","#currencyAdminSection"]].forEach(([key,selector])=>{
  const button=document.querySelector('[data-finance-page="'+key+'"]');
  const panel=$(selector);
  if(button) button.hidden=!panel||panel.hidden;
 });
 const first=["payments","accounts","transactions","currencies"].find(key=>{
  const button=document.querySelector('[data-finance-page="'+key+'"]');
  return button&&!button.hidden;
 });
 if(first) setModuleSubpage("finance",first);
}
document.querySelectorAll("[data-membership-page]").forEach(button=>
 button.addEventListener("click",()=>{const page=button.dataset.membershipPage;setModuleSubpage("membership",page);if(page==="cards"&&canIssueMembershipCards)renderMembershipCardList();}));
document.querySelectorAll("[data-finance-page]").forEach(button=>
 button.addEventListener("click",()=>setModuleSubpage("finance",button.dataset.financePage)));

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
 if(confirm("Delete this record from this device? Export a backup first if you may need it.")){
  records=records.filter(r=>r.id!==currentRecordId);persist();renderRecords();$("#recordDialog").close();toast("Record deleted from this device");
 }
});
$("#exportBtn").addEventListener("click",exportBackup);
$("#importFile").addEventListener("change",e=>{if(e.target.files[0])importBackup(e.target.files[0]);e.target.value=""});
window.addEventListener("beforeinstallprompt",e=>{e.preventDefault();deferredInstall=e;$("#installBtn").hidden=false});
$("#installBtn").addEventListener("click",async()=>{if(!deferredInstall)return;deferredInstall.prompt();await deferredInstall.userChoice;deferredInstall=null;$("#installBtn").hidden=true});
populateRoles();updateCounts();renderRecords();
if("serviceWorker" in navigator && location.protocol.startsWith("http"))navigator.serviceWorker.register("./sw-v60.js",{updateViaCache:"none"}).catch(()=>{});

// SUPABASE LOGIN AND ACCOUNT ACCESS
function showLoginMessage(message) {
  $("#loginMessage").textContent = message;
}

async function openUserAccount(user) {
  const { data: account, error } = await supabaseClient
    .from("user_accounts")
    .select("account_status")
    .eq("id", user.id)
    .maybeSingle();

  if (error) {
    showLoginMessage("Could not verify your account. Please try again.");
    $("#signOutBtn").hidden = false;
    return;
  }

  if (!account) {
    showLoginMessage("No VDC account is linked to this login. Contact the administrator.");
    $("#signOutBtn").hidden = false;
    return;
  }

  if (account.account_status !== "active") {
    showLoginMessage("Your account is awaiting approval or is not active. Please contact the VDC administrator.");
    $("#signOutBtn").hidden = false;
    return;
  }

  currentUser = user;
  STORAGE_KEY = STORAGE_KEY_BASE + "_" + user.id;
  records = loadRecords();
  updateCounts();
  renderRecords();

  $("#loginScreen").hidden = true;
  $("#appShell").hidden = false;
  $("#signOutBtn").hidden = false;
  await initializeUserContext(user);
  populateRoles();
  await initializeMembershipPanel();
  await initializeApprovalPanel(user);
  await initializeFinancePanel();
}

async function initializeUserContext(user) {
  currentVdcId = null;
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

  if (accountError || !ownAccount?.member_id) {
    const message = $("#financeMessage");
    if (message) message.textContent = "Your VDC membership could not be identified. Finance access is unavailable.";
    return;
  }

  const { data: ownMember, error: memberError } = await supabaseClient
    .from("members")
    .select("vdc_id")
    .eq("id", ownAccount.member_id)
    .maybeSingle();

  if (memberError || !ownMember?.vdc_id) {
    const message = $("#financeMessage");
    if (message) message.textContent = "Your VDC could not be identified. Finance access is unavailable.";
    return;
  }

  currentVdcId = ownMember.vdc_id;
  const { data: roleRows, error: roleError } = await supabaseClient.rpc(
    "get_my_vdc_role_codes",
    { target_vdc_id: currentVdcId }
  );
  currentRoleCodes = new Set(
    !roleError && Array.isArray(roleRows)
      ? roleRows.map(row => row.role_code).filter(Boolean)
      : []
  );
}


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
 canViewMembership=view;canManageMembership=manage;canApproveMembership=approve;canIssueMembershipCards=manage;
 const groupsTab=document.querySelector('[data-membership-page="groups"]');
 if(groupsTab) groupsTab.hidden=!groupView;
 $("#membershipGroupsSection").hidden=!groupView;
 $("#vdcGroupForm").hidden=!groupManage;
 $("#vdcGroupMemberForm").hidden=!groupManage;
 $("#membershipCardsTab").hidden=!manage;$("#membershipCardsSection").hidden=!manage;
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
 list.innerHTML=membershipApplications.length?membershipApplications.map(x=>{
  const checks=membershipVerifications.filter(v=>v.application_id===x.id);
  const secretary=checks.find(v=>v.officer_role==="secretary");
  const chairperson=checks.find(v=>v.officer_role==="chairperson");
  const decisionLabel=v=>v?(v.decision==="approved"?"Approved":"Rejected"):"Pending";
  return '<article class="record-card"><strong>'+escapeHtml(x.full_name)+'</strong><small>'+escapeHtml((x.category||"").replace(/_/g," "))+' • '+escapeHtml(x.application_status)+'</small><p class="hint">Submitted: '+escapeHtml(x.submitted_at?new Date(x.submitted_at).toLocaleString():"Unavailable")+'</p><p class="hint">Secretary General: '+decisionLabel(secretary)+' • Chairperson: '+decisionLabel(chairperson)+'</p><button type="button" class="secondary" data-review-membership="'+escapeHtml(x.id)+'">Review application</button></article>';
 }).join(""):'<p class="empty-state">No membership applications are recorded.</p>';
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
 $("#appointmentRole").innerHTML=membershipRoles.map(r=>'<option value="'+escapeHtml(r.id)+'">'+escapeHtml(r.role_name)+'</option>').join("")||'<option value="">No standard roles available</option>';
 $("#appointmentCustomPosition").innerHTML=membershipCustomPositions.map(p=>'<option value="'+escapeHtml(p.id)+'">'+escapeHtml(p.position_name)+'</option>').join("")||'<option value="">No additional positions available</option>';
}
async function loadOfficerAssignments(){
 const {data,error}=await supabaseClient.from("vdc_officer_appointments").select("id,member_id,role_id,custom_position_id,start_date,end_date,appointment_reference,notes,status,appointed_by,appointed_at,approved_by,approved_at,approval_notes,roles(role_name,role_code),vdc_custom_positions(position_name),members(full_name,membership_id)").eq("vdc_id",currentVdcId).order("appointed_at",{ascending:false});
 if(error){$("#officerPendingList").innerHTML='<p class="empty-state">Officer appointments could not be loaded: '+escapeHtml(error.message)+'</p>';return;}
 membershipAppointmentRequests=data||[];
 const pending=membershipAppointmentRequests.filter(x=>x.status==="pending"),history=membershipAppointmentRequests.filter(x=>x.status!=="pending");
 const render=x=>{
  const name=x.members?.full_name||"Member record unavailable";
  const role=x.roles?.role_name||x.vdc_custom_positions?.position_name||"Position unavailable";
  const mayDecide=canApproveMembership&&x.appointed_by!==currentUser?.id;
  return '<article class="record-card"><strong>'+escapeHtml(name)+'</strong><small>'+escapeHtml(role)+' • '+escapeHtml(x.status.toUpperCase())+'</small><p class="hint">Membership ID: '+escapeHtml(x.members?.membership_id||"Not available")+' • Start: '+escapeHtml(x.start_date||"—")+' • End: '+escapeHtml(x.end_date||"No end date")+'</p>'+(x.appointment_reference?'<p>Reference: '+escapeHtml(x.appointment_reference)+'</p>':'')+(x.status==="pending"&&mayDecide?'<button type="button" class="secondary" data-review-appointment="'+escapeHtml(x.id)+'">Review full appointment</button>':'<button type="button" class="secondary" data-review-appointment="'+escapeHtml(x.id)+'">View appointment record</button>')+'</article>';
 };
 $("#officerPendingList").innerHTML=pending.length?pending.map(render).join(""):'<p class="empty-state">No officer appointments are awaiting approval.</p>';
 $("#officerHistoryList").innerHTML=history.length?history.map(render).join(""):'<p class="empty-state">No completed appointment history is recorded.</p>';
}
function openOfficerAppointmentReview(id){
 const x=membershipAppointmentRequests.find(row=>row.id===id);if(!x)return;
 const role=x.roles?.role_name||x.vdc_custom_positions?.position_name||"Position unavailable";
 const rows=[["Member",x.members?.full_name],["Membership ID",x.members?.membership_id],["Position",role],["Position type",x.role_id?"Standard system role":"Additional VDC position"],["Start date",x.start_date],["End date",x.end_date||"No end date"],["Appointment reference",x.appointment_reference],["Appointment notes",x.notes],["Submitted",x.appointed_at?new Date(x.appointed_at).toLocaleString():"—"],["Status",x.status],["Decision date",x.approved_at?new Date(x.approved_at).toLocaleString():"—"],["Decision notes",x.approval_notes]];
 $("#officerAppointmentReviewDetails").innerHTML=rows.map(([k,v])=>'<div><small>'+escapeHtml(k)+'</small><strong>'+escapeHtml(v||"—")+'</strong></div>').join("");
 const mayDecide=x.status==="pending"&&canApproveMembership&&x.appointed_by!==currentUser?.id;
 $("#officerAppointmentReviewComments").value="";
 $("#officerAppointmentReviewComments").hidden=!mayDecide;
 $("#officerAppointmentReviewDecisionActions").hidden=!mayDecide;$("#officerAppointmentReviewDecisionButtons").hidden=!mayDecide;
 $("#officerAppointmentReviewMessage").textContent=x.status==="pending"?(mayDecide?"Check the member, position, dates and supporting reference before making an independent decision.":"This request is pending. Only an authorised officer other than the person who submitted it may decide."):"This is a historical appointment record. No further decision can be made.";
 $("#officerAppointmentReviewDialog").dataset.appointmentId=id;
 $("#officerAppointmentReviewDialog").showModal();
}

function getMemberCardPosition(memberId){
 const today=new Date().toISOString().slice(0,10);
 const row=membershipAppointmentRequests.find(x=>x.member_id===memberId&&x.status==="approved"&&(!x.start_date||x.start_date<=today)&&(!x.end_date||x.end_date>=today));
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
 const photo=await supabaseClient.storage.from("vdc-member-photos").createSignedUrl(member.photo_path,600);
 if(photo.error||!photo.data?.signedUrl){$("#membershipCardsMessage").textContent="The private member photograph could not be loaded. Check photo access; no card has been issued.";return;}
 $("#cardMemberPhoto").src=photo.data.signedUrl;
 const history=await supabaseClient.rpc("get_vdc_membership_card_history",{target_member_id:memberId});
 if(history.error){$("#membershipCardHistory").innerHTML='<p class="empty-state">Card history could not be loaded: '+escapeHtml(history.error.message)+'</p>';return;}
 const records=history.data||[];selectedCardIssueCount=records.length;
 $("#membershipCardHistory").innerHTML=records.length?records.map(x=>'<article class="record-card"><strong>'+escapeHtml(x.card_serial||"Card serial unavailable")+'</strong><small>'+escapeHtml(String(x.card_status||"").toUpperCase())+' • '+escapeHtml(new Date(x.issued_at).toLocaleString())+'</small><p class="hint">'+escapeHtml(x.issue_reason||"No reason recorded")+'</p></article>').join(""):'<p class="empty-state">No card has been issued to this member yet.</p>';
 $("#membershipCardsMessage").textContent=records.some(x=>x.card_status==="active")?"An active card exists. Issuing another card will supersede it; enter a reason for reissue.":"Preview only. Review the card details before issuing.";
}
async function issueMembershipCard(){
 if(!canIssueMembershipCards||!selectedCardMemberId)return;
 if(typeof QRCode==="undefined"){ $("#membershipCardsMessage").textContent="The QR generator has not loaded. Check your internet connection and try again; no card was issued.";return; }
 const reason=$("#membershipCardIssueReason").value.trim();
 if(selectedCardIssueCount>0&&!reason){$("#membershipCardsMessage").textContent="Please enter a reason before reissuing this card.";$("#membershipCardIssueReason").focus();return;}
 const button=$("#issueMembershipCardBtn");if(!beginAction(button,"Issuing…"))return;$("#membershipCardsMessage").textContent="Issuing the card securely...";
 try{
  const result=await supabaseClient.rpc("issue_vdc_membership_card",{target_member_id:selectedCardMemberId,issue_reason:reason||null});
  if(result.error)throw result.error;
  const issued=Array.isArray(result.data)?result.data[0]:result.data;
  if(!issued||!issued.verification_token)throw new Error("The database did not return a verification token.");
  currentIssuedMembershipCard=issued;
  $("#cardSerialFront").textContent=issued.card_serial;
  $("#cardSerialBack").textContent=issued.card_serial;
  $("#cardIssueDate").textContent=new Date(issued.issued_at).toLocaleDateString();
  $("#cardExpiry").textContent="No expiry policy set";
  $("#cardSampleWatermark").hidden=true;
  const verifyUrl=new URL("index.html",window.location.href);
  verifyUrl.searchParams.set("verify-card",issued.verification_token);
  await QRCode.toCanvas($("#membershipCardQrCanvas"),verifyUrl.toString(),{width:132,margin:1,errorCorrectionLevel:"M"});
  $("#cardQrCaption").textContent="Scan to verify membership";
  $("#printMembershipCardBtn").hidden=false;
  $("#membershipCardsMessage").textContent="Card issued successfully. It is now recorded in the VDC card register. You can print it or save it as PDF.";
  finishAction(button,"success","Membership card issued successfully.");await refreshMembershipCardHistory(selectedCardMemberId);
 }catch(error){
  $("#membershipCardsMessage").textContent="Card could not be issued: "+(error?.message||String(error));
  finishAction(button,"error","Membership card could not be issued. "+(error?.message||String(error)));
 }finally{if(button.dataset.actionBusy==="true")finishAction(button,"error","Card issuance did not complete. Please review the message and retry.");}
}
async function refreshMembershipCardHistory(memberId){
 const result=await supabaseClient.rpc("get_vdc_membership_card_history",{target_member_id:memberId});
 if(result.error)return;
 const records=result.data||[];selectedCardIssueCount=records.length;
 $("#membershipCardHistory").innerHTML=records.length?records.map(x=>'<article class="record-card"><strong>'+escapeHtml(x.card_serial||"Card serial unavailable")+'</strong><small>'+escapeHtml(String(x.card_status||"").toUpperCase())+' • '+escapeHtml(new Date(x.issued_at).toLocaleString())+'</small><p class="hint">'+escapeHtml(x.issue_reason||"No reason recorded")+'</p></article>').join(""):'<p class="empty-state">No card has been issued to this member yet.</p>';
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
 $("#memberProfilePositions").innerHTML=appointments.length?appointments.map(x=>'<article class="record-card"><strong>'+escapeHtml(x.roles?.role_name||x.vdc_custom_positions?.position_name||"Position unavailable")+'</strong><small>'+escapeHtml(x.status)+' • '+escapeHtml(x.start_date||"Date unavailable")+(x.end_date?" to "+escapeHtml(x.end_date):"")+'</small>'+(x.appointment_reference?'<p>Reference: '+escapeHtml(x.appointment_reference)+'</p>':'')+(x.approval_notes?'<p>'+escapeHtml(x.approval_notes)+'</p>':'')+'</article>').join(""):'<p class="empty-state">No officer appointments are recorded for this member.</p>';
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
 if(!confirmActionReview("Submit officer appointment",[["Member",membershipMembers.find(m=>m.id===memberId)?.full_name||"Selected member"],["Position",type==="standard"?(membershipRoles.find(x=>x.id===roleId)?.role_name||"Selected role"):(membershipCustomPositions.find(x=>x.id===customPositionId)?.position_name||"Custom position")],["Start date",$("#appointmentStartDate").value||today()],["End date",$("#appointmentEndDate").value],["Reference",$("#appointmentReference").value.trim()],["Notes",$("#appointmentNotes").value.trim()],["Next step","Independent approval is required; permissions are not activated before approval"]]))return;
  const btn=$("#officerAppointmentForm").querySelector('button[type="submit"]');if(!beginAction(btn,"Submitting…"))return;
 try{
  const {error}=await supabaseClient.from("vdc_officer_appointments").insert({
   member_id:memberId,role_id:roleId,custom_position_id:customPositionId,vdc_id:currentVdcId,
   start_date:$("#appointmentStartDate").value||today(),end_date:$("#appointmentEndDate").value||null,
   appointment_reference:$("#appointmentReference").value.trim()||null,notes:$("#appointmentNotes").value.trim()||null
  });
  if(error){$("#membershipMessage").textContent="Appointment request not saved: "+error.message;finishAction(btn,"error","Appointment not submitted. "+error.message);return;}
  $("#officerAppointmentForm").reset();$("#appointmentStartDate").value=today();$("#membershipMessage").textContent="Appointment submitted and is awaiting independent approval. No role permissions are activated until approval.";finishAction(btn,"success","Officer appointment submitted for independent approval.");await loadOfficerAssignments();
 }catch(error){$("#membershipMessage").textContent="Appointment request not saved: "+(error?.message||String(error));finishAction(btn,"error","Appointment not submitted. "+(error?.message||String(error)));}
}
async function saveCustomPosition(e){
 e.preventDefault();if(!canManageMembership||!currentVdcId)return;
 const name=$("#customPositionName").value.trim();if(!name)return;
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
 const promptText=decision==="approved"?"Confirm approval after reviewing the full appointment record. A standard role's configured permissions may become effective from its approved start date.":"Confirm rejection. Your written reason will be saved in the appointment history.";
 if(!window.confirm(promptText))return;
 if(!beginAction(button,decision==="approved"?"Approving…":"Rejecting…"))return;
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
    { data: auditAllowed, error: auditError }
  ] = await Promise.all([
    supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId, requested_permission: "manage_finances"
    }),
    supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId, requested_permission: "audit_records"
    })
  ]);
  mayManageVdcCurrencies = !manageError && manageAllowed === true;
  mayAuditFinance = !auditError && auditAllowed === true;

  $("#financeAccountsSection").hidden = !mayManageVdcCurrencies && !mayAuditFinance;
  $("#currencyAdminSection").hidden = !mayManageVdcCurrencies && !mayAuditFinance;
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

  if (!mayManageVdcCurrencies && !mayAuditFinance) {
    vdcMainCurrency = null;
    vdcEnabledCurrencies = [];
    currencyAdminMessage("Currency and bank-account administration is restricted to the Treasurer and Auditor.");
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
        return `<article class="record-card"><strong>${escapeHtml(e.currency_code)} — ${escapeHtml(c?.currency_name || e.currency_code)}</strong><span>${e.currency_code === vdcMainCurrency ? "Main currency" : "Enabled"}</span></article>`;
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
  if (!mayManageVdcCurrencies && !mayAuditFinance) {
    $("#financeAccountsSection").hidden = true;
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
    const suffix = row.account_number ? " •••• " + String(row.account_number).slice(-4) : "No account number recorded";
    return `<article class="record-card"><strong>${escapeHtml(row.account_name)}</strong><span>${escapeHtml(row.bank_name)} · ${escapeHtml(row.currency)}</span><span>${escapeHtml(row.account_name_on_bank || "Account holder not specified")}</span><span>${escapeHtml(suffix)}</span><span>Opening balance: ${escapeHtml(row.currency)} ${Number(row.opening_balance).toLocaleString()}</span><span>${row.is_active ? "Active" : "Inactive"}</span></article>`;
  }).join("") : '<p class="hint">No bank accounts registered.</p>';
  $("#cashbooksList").innerHTML = books?.length ? books.map(row =>
    `<article class="record-card"><strong>${escapeHtml(row.cashbook_name)}</strong><span>${escapeHtml(row.currency)} · Opening balance: ${Number(row.opening_balance).toLocaleString()}</span><span>${escapeHtml(row.purpose || "Purpose not specified")}</span><span>${row.is_active ? "Active" : "Inactive"}</span></article>`
  ).join("") : '<p class="hint">No cashbooks registered.</p>';
  message.textContent = mayManageVdcCurrencies
    ? "Accounts are loaded. New accounts can use only currencies enabled for this VDC."
    : "Account balances and details are visible only to authorised finance roles.";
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
    <article class="record-card">
      <strong>1 ${escapeHtml(row.source_currency)} = ${escapeHtml(row.rate)} ${escapeHtml(row.target_currency)}</strong>
      <span>Effective: ${escapeHtml(new Date(row.effective_at).toLocaleString())}</span>
      <span>Source: ${escapeHtml(row.rate_source)}</span>
      ${row.reference_note ? `<span>Reference: ${escapeHtml(row.reference_note)}</span>` : ""}
    </article>`).join("") : '<p class="hint">No exchange rates have been recorded for this VDC.</p>';
}

$("#enableCurrencyBtn")?.addEventListener("click", async () => {
  if (!mayManageVdcCurrencies || !currentVdcId) return;
  const code = $("#currencyCatalogSelect").value;
  if (!code) { currencyAdminMessage("There are no additional currencies to enable."); return; }
  if(!confirmActionReview("Enable currency for this VDC",[["Currency",code]]))return;
  const button=$("#enableCurrencyBtn");if(!beginAction(button,"Saving…"))return;
  const { error } = await supabaseClient.from("vdc_enabled_currencies").upsert({
    vdc_id: currentVdcId, currency_code: code, is_enabled: true,
    enabled_by: currentUser.id, enabled_at: new Date().toISOString(),
    disabled_by: null, disabled_at: null
  }, { onConflict: "vdc_id,currency_code" });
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
  const { error } = await supabaseClient.from("vdc_currency_settings").upsert({
    vdc_id: currentVdcId, main_currency: code, updated_by: currentUser.id,
    updated_at: new Date().toISOString()
  }, { onConflict: "vdc_id" });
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
  const { error } = await supabaseClient.from("vdc_exchange_rates").insert({
    vdc_id: currentVdcId, source_currency: source, target_currency: target,
    rate, effective_at: new Date(effective).toISOString(), rate_source: rateSource,
    reference_note: $("#exchangeRateReference").value.trim() || null,
    recorded_by: currentUser.id
  });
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

  // The Secretary General verifies payment requests, not the separate
  // income/expenditure ledger register. Enforce the same boundary in the UI;
  // database RLS independently enforces it.
  const transactionViewPermissions = ["manage_finances", "approve_payments", "reject_payments", "audit_records"];
  const transactionViewChecks = await Promise.all(transactionViewPermissions.map(async permission => {
    const { data, error } = await supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId,
      requested_permission: permission
    });
    return !error && data === true;
  }));
  if (!transactionViewChecks.some(Boolean)) {
    if (section) section.hidden = true;
    list.innerHTML = "";
    message.textContent = "The income and expenditure transaction register is restricted to authorised finance officers, final approvers and the Auditor. Payment-request verification remains available separately.";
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
    Promise.all(["verify_payments","approve_payments","reject_payments","manage_finances"].map(async permission => {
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
    if (t.status === "approved" && allowed.manage_finances && !currentIsCreator && !currentIsVerifier && !currentIsApprover) {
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
$("#printTransactionReceipt")?.addEventListener("click", () => window.print());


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
  if (currentVdcId) { await initializeVdcCurrencyAdmin(); await loadFinanceTransactions(); refreshFinanceSubpages(); await loadFinanceRequests(); }
}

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

  const { error } = await supabaseClient
    .from("financial_payment_requests")
    .insert(payload);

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
$("#printFinanceReceipt")?.addEventListener("click", () => window.print());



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



$("#signOutBtn").addEventListener("click", async () => {
  const button=$("#signOutBtn");
  if(!beginAction(button,"Signing out…"))return;
  try{
    const { error } = await supabaseClient.auth.signOut();
    if(error)throw error;
    records = [];
    $("#appShell").hidden = true;
    $("#loginScreen").hidden = false;
    $("#signOutBtn").hidden = true;
    $("#loginForm").reset();
    showLoginMessage("You have signed out.");
    finishAction(button,"success","Signed out successfully.");
  }catch(error){
    showLoginMessage("Sign out failed: "+(error?.message||"Please try again."));
    finishAction(button,"error","Sign out failed. "+(error?.message||"Please try again."));
  }
});

async function restoreLoginSession() {
  const { data, error } = await supabaseClient.auth.getSession();

  if (error) {
  showLoginMessage("Sign-in failed. Check your email and password.");
  return;
  }

  if (data.session) {
    await openUserAccount(data.session.user);
  }
}supabaseClient.auth.onAuthStateChange((event, session) => {
  if (event === "PASSWORD_RECOVERY") {
    $("#loginScreen").hidden = true;
    $("#appShell").hidden = true;
    $("#resetPasswordScreen").hidden = false;
  }
});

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
});
async function submitOfficerAppointment(e){
 e.preventDefault();if(!canManageMembership||!currentVdcId)return;
 const memberId=$("#appointmentMember").value,type=$("#appointmentPositionType").value;
 const roleId=type==="standard"?$("#appointmentRole").value:null;
 const customPositionId=type==="custom"?$("#appointmentCustomPosition").value:null;
 if(!memberId||(!roleId&&!customPositionId)){ $("#membershipMessage").textContent="Select an approved member and a valid position.";return; }
 const btn=$("#officerAppointmentForm").querySelector('button[type="submit"]');if(!beginAction(btn,"Submitting…"))return;
 try{
  const {error}=await supabaseClient.from("vdc_officer_appointments").insert({
   member_id:memberId,role_id:roleId,custom_position_id:customPositionId,vdc_id:currentVdcId,
   start_date:$("#appointmentStartDate").value||today(),end_date:$("#appointmentEndDate").value||null,
   appointment_reference:$("#appointmentReference").value.trim()||null,notes:$("#appointmentNotes").value.trim()||null
  });
  if(error){$("#membershipMessage").textContent="Appointment request not saved: "+error.message;finishAction(btn,"error","Appointment not submitted. "+error.message);return;}
  $("#officerAppointmentForm").reset();$("#appointmentStartDate").value=today();$("#membershipMessage").textContent="Appointment submitted and is awaiting independent approval. No role permissions are activated until approval.";finishAction(btn,"success","Officer appointment submitted for independent approval.");await loadOfficerAssignments();
 }catch(error){$("#membershipMessage").textContent="Appointment request not saved: "+(error?.message||String(error));finishAction(btn,"error","Appointment not submitted. "+(error?.message||String(error)));}
}
async function saveCustomPosition(e){
 e.preventDefault();if(!canManageMembership||!currentVdcId)return;
 const name=$("#customPositionName").value.trim();if(!name)return;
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
 const promptText=decision==="approved"?"Confirm approval after reviewing the full appointment record. A standard role's configured permissions may become effective from its approved start date.":"Confirm rejection. Your written reason will be saved in the appointment history.";
 if(!window.confirm(promptText))return;
 if(!beginAction(button,decision==="approved"?"Approving…":"Rejecting…"))return;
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
    { data: auditAllowed, error: auditError }
  ] = await Promise.all([
    supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId, requested_permission: "manage_finances"
    }),
    supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId, requested_permission: "audit_records"
    })
  ]);
  mayManageVdcCurrencies = !manageError && manageAllowed === true;
  mayAuditFinance = !auditError && auditAllowed === true;

  $("#financeAccountsSection").hidden = !mayManageVdcCurrencies && !mayAuditFinance;
  $("#currencyAdminSection").hidden = !mayManageVdcCurrencies && !mayAuditFinance;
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

  if (!mayManageVdcCurrencies && !mayAuditFinance) {
    vdcMainCurrency = null;
    vdcEnabledCurrencies = [];
    currencyAdminMessage("Currency and bank-account administration is restricted to the Treasurer and Auditor.");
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
        return `<article class="record-card"><strong>${escapeHtml(e.currency_code)} — ${escapeHtml(c?.currency_name || e.currency_code)}</strong><span>${e.currency_code === vdcMainCurrency ? "Main currency" : "Enabled"}</span></article>`;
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
  if (!mayManageVdcCurrencies && !mayAuditFinance) {
    $("#financeAccountsSection").hidden = true;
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
    const suffix = row.account_number ? " •••• " + String(row.account_number).slice(-4) : "No account number recorded";
    return `<article class="record-card"><strong>${escapeHtml(row.account_name)}</strong><span>${escapeHtml(row.bank_name)} · ${escapeHtml(row.currency)}</span><span>${escapeHtml(row.account_name_on_bank || "Account holder not specified")}</span><span>${escapeHtml(suffix)}</span><span>Opening balance: ${escapeHtml(row.currency)} ${Number(row.opening_balance).toLocaleString()}</span><span>${row.is_active ? "Active" : "Inactive"}</span></article>`;
  }).join("") : '<p class="hint">No bank accounts registered.</p>';
  $("#cashbooksList").innerHTML = books?.length ? books.map(row =>
    `<article class="record-card"><strong>${escapeHtml(row.cashbook_name)}</strong><span>${escapeHtml(row.currency)} · Opening balance: ${Number(row.opening_balance).toLocaleString()}</span><span>${escapeHtml(row.purpose || "Purpose not specified")}</span><span>${row.is_active ? "Active" : "Inactive"}</span></article>`
  ).join("") : '<p class="hint">No cashbooks registered.</p>';
  message.textContent = mayManageVdcCurrencies
    ? "Accounts are loaded. New accounts can use only currencies enabled for this VDC."
    : "Account balances and details are visible only to authorised finance roles.";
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
    <article class="record-card">
      <strong>1 ${escapeHtml(row.source_currency)} = ${escapeHtml(row.rate)} ${escapeHtml(row.target_currency)}</strong>
      <span>Effective: ${escapeHtml(new Date(row.effective_at).toLocaleString())}</span>
      <span>Source: ${escapeHtml(row.rate_source)}</span>
      ${row.reference_note ? `<span>Reference: ${escapeHtml(row.reference_note)}</span>` : ""}
    </article>`).join("") : '<p class="hint">No exchange rates have been recorded for this VDC.</p>';
}

$("#enableCurrencyBtn")?.addEventListener("click", async () => {
  if (!mayManageVdcCurrencies || !currentVdcId) return;
  const code = $("#currencyCatalogSelect").value;
  if (!code) { currencyAdminMessage("There are no additional currencies to enable."); return; }
  if(!confirmActionReview("Enable currency for this VDC",[["Currency",code]]))return;
  const button=$("#enableCurrencyBtn");if(!beginAction(button,"Saving…"))return;
  const { error } = await supabaseClient.from("vdc_enabled_currencies").upsert({
    vdc_id: currentVdcId, currency_code: code, is_enabled: true,
    enabled_by: currentUser.id, enabled_at: new Date().toISOString(),
    disabled_by: null, disabled_at: null
  }, { onConflict: "vdc_id,currency_code" });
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
  const { error } = await supabaseClient.from("vdc_currency_settings").upsert({
    vdc_id: currentVdcId, main_currency: code, updated_by: currentUser.id,
    updated_at: new Date().toISOString()
  }, { onConflict: "vdc_id" });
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
  const { error } = await supabaseClient.from("vdc_exchange_rates").insert({
    vdc_id: currentVdcId, source_currency: source, target_currency: target,
    rate, effective_at: new Date(effective).toISOString(), rate_source: rateSource,
    reference_note: $("#exchangeRateReference").value.trim() || null,
    recorded_by: currentUser.id
  });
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

  // The Secretary General verifies payment requests, not the separate
  // income/expenditure ledger register. Enforce the same boundary in the UI;
  // database RLS independently enforces it.
  const transactionViewPermissions = ["manage_finances", "approve_payments", "reject_payments", "audit_records"];
  const transactionViewChecks = await Promise.all(transactionViewPermissions.map(async permission => {
    const { data, error } = await supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId,
      requested_permission: permission
    });
    return !error && data === true;
  }));
  if (!transactionViewChecks.some(Boolean)) {
    if (section) section.hidden = true;
    list.innerHTML = "";
    message.textContent = "The income and expenditure transaction register is restricted to authorised finance officers, final approvers and the Auditor. Payment-request verification remains available separately.";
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
    Promise.all(["verify_payments","approve_payments","reject_payments","manage_finances"].map(async permission => {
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
    if (t.status === "approved" && allowed.manage_finances && !currentIsCreator && !currentIsVerifier && !currentIsApprover) {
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
$("#printTransactionReceipt")?.addEventListener("click", () => window.print());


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
  if (currentVdcId) { await initializeVdcCurrencyAdmin(); await loadFinanceTransactions(); refreshFinanceSubpages(); await loadFinanceRequests(); }
}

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

  const { error } = await supabaseClient
    .from("financial_payment_requests")
    .insert(payload);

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
$("#printFinanceReceipt")?.addEventListener("click", () => window.print());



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



$("#signOutBtn").addEventListener("click", async () => {
  const button=$("#signOutBtn");
  if(!beginAction(button,"Signing out…"))return;
  try{
    const { error } = await supabaseClient.auth.signOut();
    if(error)throw error;
    records = [];
    $("#appShell").hidden = true;
    $("#loginScreen").hidden = false;
    $("#signOutBtn").hidden = true;
    $("#loginForm").reset();
    showLoginMessage("You have signed out.");
    finishAction(button,"success","Signed out successfully.");
  }catch(error){
    showLoginMessage("Sign out failed: "+(error?.message||"Please try again."));
    finishAction(button,"error","Sign out failed. "+(error?.message||"Please try again."));
  }
});

async function restoreLoginSession() {
  const { data, error } = await supabaseClient.auth.getSession();

  if (error) {
  showLoginMessage("Sign-in failed. Check your email and password.");
  return;
  }

  if (data.session) {
    await openUserAccount(data.session.user);
  }
}supabaseClient.auth.onAuthStateChange((event, session) => {
  if (event === "PASSWORD_RECOVERY") {
    $("#loginScreen").hidden = true;
    $("#appShell").hidden = true;
    $("#resetPasswordScreen").hidden = false;
  }
});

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
});
async function saveCustomPosition(e){
 e.preventDefault();if(!canManageMembership||!currentVdcId)return;
 const name=$("#customPositionName").value.trim();if(!name)return;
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
 const promptText=decision==="approved"?"Confirm approval after reviewing the full appointment record. A standard role's configured permissions may become effective from its approved start date.":"Confirm rejection. Your written reason will be saved in the appointment history.";
 if(!window.confirm(promptText))return;
 if(!beginAction(button,decision==="approved"?"Approving…":"Rejecting…"))return;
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
    { data: auditAllowed, error: auditError }
  ] = await Promise.all([
    supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId, requested_permission: "manage_finances"
    }),
    supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId, requested_permission: "audit_records"
    })
  ]);
  mayManageVdcCurrencies = !manageError && manageAllowed === true;
  mayAuditFinance = !auditError && auditAllowed === true;

  $("#financeAccountsSection").hidden = !mayManageVdcCurrencies && !mayAuditFinance;
  $("#currencyAdminSection").hidden = !mayManageVdcCurrencies && !mayAuditFinance;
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

  if (!mayManageVdcCurrencies && !mayAuditFinance) {
    vdcMainCurrency = null;
    vdcEnabledCurrencies = [];
    currencyAdminMessage("Currency and bank-account administration is restricted to the Treasurer and Auditor.");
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
        return `<article class="record-card"><strong>${escapeHtml(e.currency_code)} — ${escapeHtml(c?.currency_name || e.currency_code)}</strong><span>${e.currency_code === vdcMainCurrency ? "Main currency" : "Enabled"}</span></article>`;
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
  if (!mayManageVdcCurrencies && !mayAuditFinance) {
    $("#financeAccountsSection").hidden = true;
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
    const suffix = row.account_number ? " •••• " + String(row.account_number).slice(-4) : "No account number recorded";
    return `<article class="record-card"><strong>${escapeHtml(row.account_name)}</strong><span>${escapeHtml(row.bank_name)} · ${escapeHtml(row.currency)}</span><span>${escapeHtml(row.account_name_on_bank || "Account holder not specified")}</span><span>${escapeHtml(suffix)}</span><span>Opening balance: ${escapeHtml(row.currency)} ${Number(row.opening_balance).toLocaleString()}</span><span>${row.is_active ? "Active" : "Inactive"}</span></article>`;
  }).join("") : '<p class="hint">No bank accounts registered.</p>';
  $("#cashbooksList").innerHTML = books?.length ? books.map(row =>
    `<article class="record-card"><strong>${escapeHtml(row.cashbook_name)}</strong><span>${escapeHtml(row.currency)} · Opening balance: ${Number(row.opening_balance).toLocaleString()}</span><span>${escapeHtml(row.purpose || "Purpose not specified")}</span><span>${row.is_active ? "Active" : "Inactive"}</span></article>`
  ).join("") : '<p class="hint">No cashbooks registered.</p>';
  message.textContent = mayManageVdcCurrencies
    ? "Accounts are loaded. New accounts can use only currencies enabled for this VDC."
    : "Account balances and details are visible only to authorised finance roles.";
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
    <article class="record-card">
      <strong>1 ${escapeHtml(row.source_currency)} = ${escapeHtml(row.rate)} ${escapeHtml(row.target_currency)}</strong>
      <span>Effective: ${escapeHtml(new Date(row.effective_at).toLocaleString())}</span>
      <span>Source: ${escapeHtml(row.rate_source)}</span>
      ${row.reference_note ? `<span>Reference: ${escapeHtml(row.reference_note)}</span>` : ""}
    </article>`).join("") : '<p class="hint">No exchange rates have been recorded for this VDC.</p>';
}

$("#enableCurrencyBtn")?.addEventListener("click", async () => {
  if (!mayManageVdcCurrencies || !currentVdcId) return;
  const code = $("#currencyCatalogSelect").value;
  if (!code) { currencyAdminMessage("There are no additional currencies to enable."); return; }
  if(!confirmActionReview("Enable currency for this VDC",[["Currency",code]]))return;
  const button=$("#enableCurrencyBtn");if(!beginAction(button,"Saving…"))return;
  const { error } = await supabaseClient.from("vdc_enabled_currencies").upsert({
    vdc_id: currentVdcId, currency_code: code, is_enabled: true,
    enabled_by: currentUser.id, enabled_at: new Date().toISOString(),
    disabled_by: null, disabled_at: null
  }, { onConflict: "vdc_id,currency_code" });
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
  const { error } = await supabaseClient.from("vdc_currency_settings").upsert({
    vdc_id: currentVdcId, main_currency: code, updated_by: currentUser.id,
    updated_at: new Date().toISOString()
  }, { onConflict: "vdc_id" });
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
  const { error } = await supabaseClient.from("vdc_exchange_rates").insert({
    vdc_id: currentVdcId, source_currency: source, target_currency: target,
    rate, effective_at: new Date(effective).toISOString(), rate_source: rateSource,
    reference_note: $("#exchangeRateReference").value.trim() || null,
    recorded_by: currentUser.id
  });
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

  // The Secretary General verifies payment requests, not the separate
  // income/expenditure ledger register. Enforce the same boundary in the UI;
  // database RLS independently enforces it.
  const transactionViewPermissions = ["manage_finances", "approve_payments", "reject_payments", "audit_records"];
  const transactionViewChecks = await Promise.all(transactionViewPermissions.map(async permission => {
    const { data, error } = await supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId,
      requested_permission: permission
    });
    return !error && data === true;
  }));
  if (!transactionViewChecks.some(Boolean)) {
    if (section) section.hidden = true;
    list.innerHTML = "";
    message.textContent = "The income and expenditure transaction register is restricted to authorised finance officers, final approvers and the Auditor. Payment-request verification remains available separately.";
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
    Promise.all(["verify_payments","approve_payments","reject_payments","manage_finances"].map(async permission => {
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
    if (t.status === "approved" && allowed.manage_finances && !currentIsCreator && !currentIsVerifier && !currentIsApprover) {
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
$("#printTransactionReceipt")?.addEventListener("click", () => window.print());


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
  if (currentVdcId) { await initializeVdcCurrencyAdmin(); await loadFinanceTransactions(); refreshFinanceSubpages(); await loadFinanceRequests(); }
}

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

  const { error } = await supabaseClient
    .from("financial_payment_requests")
    .insert(payload);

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
$("#printFinanceReceipt")?.addEventListener("click", () => window.print());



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



$("#signOutBtn").addEventListener("click", async () => {
  const button=$("#signOutBtn");
  if(!beginAction(button,"Signing out…"))return;
  try{
    const { error } = await supabaseClient.auth.signOut();
    if(error)throw error;
    records = [];
    $("#appShell").hidden = true;
    $("#loginScreen").hidden = false;
    $("#signOutBtn").hidden = true;
    $("#loginForm").reset();
    showLoginMessage("You have signed out.");
    finishAction(button,"success","Signed out successfully.");
  }catch(error){
    showLoginMessage("Sign out failed: "+(error?.message||"Please try again."));
    finishAction(button,"error","Sign out failed. "+(error?.message||"Please try again."));
  }
});

async function restoreLoginSession() {
  const { data, error } = await supabaseClient.auth.getSession();

  if (error) {
  showLoginMessage("Sign-in failed. Check your email and password.");
  return;
  }

  if (data.session) {
    await openUserAccount(data.session.user);
  }
}supabaseClient.auth.onAuthStateChange((event, session) => {
  if (event === "PASSWORD_RECOVERY") {
    $("#loginScreen").hidden = true;
    $("#appShell").hidden = true;
    $("#resetPasswordScreen").hidden = false;
  }
});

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
});
async function submitOfficerAppointment(e){
 e.preventDefault();if(!canManageMembership||!currentVdcId)return;
 const memberId=$("#appointmentMember").value,type=$("#appointmentPositionType").value;
 const roleId=type==="standard"?$("#appointmentRole").value:null;
 const customPositionId=type==="custom"?$("#appointmentCustomPosition").value:null;
 if(!memberId||(!roleId&&!customPositionId)){ $("#membershipMessage").textContent="Select an approved member and a valid position.";return; }
 const btn=$("#officerAppointmentForm").querySelector('button[type="submit"]');if(!beginAction(btn,"Submitting…"))return;
 try{
  const {error}=await supabaseClient.from("vdc_officer_appointments").insert({
   member_id:memberId,role_id:roleId,custom_position_id:customPositionId,vdc_id:currentVdcId,
   start_date:$("#appointmentStartDate").value||today(),end_date:$("#appointmentEndDate").value||null,
   appointment_reference:$("#appointmentReference").value.trim()||null,notes:$("#appointmentNotes").value.trim()||null
  });
  if(error){$("#membershipMessage").textContent="Appointment request not saved: "+error.message;finishAction(btn,"error","Appointment not submitted. "+error.message);return;}
  $("#officerAppointmentForm").reset();$("#appointmentStartDate").value=today();$("#membershipMessage").textContent="Appointment submitted and is awaiting independent approval. No role permissions are activated until approval.";finishAction(btn,"success","Officer appointment submitted for independent approval.");await loadOfficerAssignments();
 }catch(error){$("#membershipMessage").textContent="Appointment request not saved: "+(error?.message||String(error));finishAction(btn,"error","Appointment not submitted. "+(error?.message||String(error)));}
}
async function saveCustomPosition(e){
 e.preventDefault();if(!canManageMembership||!currentVdcId)return;
 const name=$("#customPositionName").value.trim();if(!name)return;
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
 const promptText=decision==="approved"?"Confirm approval after reviewing the full appointment record. A standard role's configured permissions may become effective from its approved start date.":"Confirm rejection. Your written reason will be saved in the appointment history.";
 if(!window.confirm(promptText))return;
 if(!beginAction(button,decision==="approved"?"Approving…":"Rejecting…"))return;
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
    { data: auditAllowed, error: auditError }
  ] = await Promise.all([
    supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId, requested_permission: "manage_finances"
    }),
    supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId, requested_permission: "audit_records"
    })
  ]);
  mayManageVdcCurrencies = !manageError && manageAllowed === true;
  mayAuditFinance = !auditError && auditAllowed === true;

  $("#financeAccountsSection").hidden = !mayManageVdcCurrencies && !mayAuditFinance;
  $("#currencyAdminSection").hidden = !mayManageVdcCurrencies && !mayAuditFinance;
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

  if (!mayManageVdcCurrencies && !mayAuditFinance) {
    vdcMainCurrency = null;
    vdcEnabledCurrencies = [];
    currencyAdminMessage("Currency and bank-account administration is restricted to the Treasurer and Auditor.");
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
        return `<article class="record-card"><strong>${escapeHtml(e.currency_code)} — ${escapeHtml(c?.currency_name || e.currency_code)}</strong><span>${e.currency_code === vdcMainCurrency ? "Main currency" : "Enabled"}</span></article>`;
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
  if (!mayManageVdcCurrencies && !mayAuditFinance) {
    $("#financeAccountsSection").hidden = true;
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
    const suffix = row.account_number ? " •••• " + String(row.account_number).slice(-4) : "No account number recorded";
    return `<article class="record-card"><strong>${escapeHtml(row.account_name)}</strong><span>${escapeHtml(row.bank_name)} · ${escapeHtml(row.currency)}</span><span>${escapeHtml(row.account_name_on_bank || "Account holder not specified")}</span><span>${escapeHtml(suffix)}</span><span>Opening balance: ${escapeHtml(row.currency)} ${Number(row.opening_balance).toLocaleString()}</span><span>${row.is_active ? "Active" : "Inactive"}</span></article>`;
  }).join("") : '<p class="hint">No bank accounts registered.</p>';
  $("#cashbooksList").innerHTML = books?.length ? books.map(row =>
    `<article class="record-card"><strong>${escapeHtml(row.cashbook_name)}</strong><span>${escapeHtml(row.currency)} · Opening balance: ${Number(row.opening_balance).toLocaleString()}</span><span>${escapeHtml(row.purpose || "Purpose not specified")}</span><span>${row.is_active ? "Active" : "Inactive"}</span></article>`
  ).join("") : '<p class="hint">No cashbooks registered.</p>';
  message.textContent = mayManageVdcCurrencies
    ? "Accounts are loaded. New accounts can use only currencies enabled for this VDC."
    : "Account balances and details are visible only to authorised finance roles.";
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
    <article class="record-card">
      <strong>1 ${escapeHtml(row.source_currency)} = ${escapeHtml(row.rate)} ${escapeHtml(row.target_currency)}</strong>
      <span>Effective: ${escapeHtml(new Date(row.effective_at).toLocaleString())}</span>
      <span>Source: ${escapeHtml(row.rate_source)}</span>
      ${row.reference_note ? `<span>Reference: ${escapeHtml(row.reference_note)}</span>` : ""}
    </article>`).join("") : '<p class="hint">No exchange rates have been recorded for this VDC.</p>';
}

$("#enableCurrencyBtn")?.addEventListener("click", async () => {
  if (!mayManageVdcCurrencies || !currentVdcId) return;
  const code = $("#currencyCatalogSelect").value;
  if (!code) { currencyAdminMessage("There are no additional currencies to enable."); return; }
  if(!confirmActionReview("Enable currency for this VDC",[["Currency",code]]))return;
  const button=$("#enableCurrencyBtn");if(!beginAction(button,"Saving…"))return;
  const { error } = await supabaseClient.from("vdc_enabled_currencies").upsert({
    vdc_id: currentVdcId, currency_code: code, is_enabled: true,
    enabled_by: currentUser.id, enabled_at: new Date().toISOString(),
    disabled_by: null, disabled_at: null
  }, { onConflict: "vdc_id,currency_code" });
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
  const { error } = await supabaseClient.from("vdc_currency_settings").upsert({
    vdc_id: currentVdcId, main_currency: code, updated_by: currentUser.id,
    updated_at: new Date().toISOString()
  }, { onConflict: "vdc_id" });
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
  const { error } = await supabaseClient.from("vdc_exchange_rates").insert({
    vdc_id: currentVdcId, source_currency: source, target_currency: target,
    rate, effective_at: new Date(effective).toISOString(), rate_source: rateSource,
    reference_note: $("#exchangeRateReference").value.trim() || null,
    recorded_by: currentUser.id
  });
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

  // The Secretary General verifies payment requests, not the separate
  // income/expenditure ledger register. Enforce the same boundary in the UI;
  // database RLS independently enforces it.
  const transactionViewPermissions = ["manage_finances", "approve_payments", "reject_payments", "audit_records"];
  const transactionViewChecks = await Promise.all(transactionViewPermissions.map(async permission => {
    const { data, error } = await supabaseClient.rpc("has_vdc_financial_permission", {
      target_vdc_id: currentVdcId,
      requested_permission: permission
    });
    return !error && data === true;
  }));
  if (!transactionViewChecks.some(Boolean)) {
    if (section) section.hidden = true;
    list.innerHTML = "";
    message.textContent = "The income and expenditure transaction register is restricted to authorised finance officers, final approvers and the Auditor. Payment-request verification remains available separately.";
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
    Promise.all(["verify_payments","approve_payments","reject_payments","manage_finances"].map(async permission => {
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
    if (t.status === "approved" && allowed.manage_finances && !currentIsCreator && !currentIsVerifier && !currentIsApprover) {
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
$("#printTransactionReceipt")?.addEventListener("click", () => window.print());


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
  if (currentVdcId) { await initializeVdcCurrencyAdmin(); await loadFinanceTransactions(); refreshFinanceSubpages(); await loadFinanceRequests(); }
}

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

  const { error } = await supabaseClient
    .from("financial_payment_requests")
    .insert(payload);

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
$("#printFinanceReceipt")?.addEventListener("click", () => window.print());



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



$("#signOutBtn").addEventListener("click", async () => {
  const button=$("#signOutBtn");
  if(!beginAction(button,"Signing out…"))return;
  try{
    const { error } = await supabaseClient.auth.signOut();
    if(error)throw error;
    records = [];
    $("#appShell").hidden = true;
    $("#loginScreen").hidden = false;
    $("#signOutBtn").hidden = true;
    $("#loginForm").reset();
    showLoginMessage("You have signed out.");
    finishAction(button,"success","Signed out successfully.");
  }catch(error){
    showLoginMessage("Sign out failed: "+(error?.message||"Please try again."));
    finishAction(button,"error","Sign out failed. "+(error?.message||"Please try again."));
  }
});

async function restoreLoginSession() {
  const { data, error } = await supabaseClient.auth.getSession();

  if (error) {
  showLoginMessage("Sign-in failed. Check your email and password.");
  return;
  }

  if (data.session) {
    await openUserAccount(data.session.user);
  }
}supabaseClient.auth.onAuthStateChange((event, session) => {
  if (event === "PASSWORD_RECOVERY") {
    $("#loginScreen").hidden = true;
    $("#appShell").hidden = true;
    $("#resetPasswordScreen").hidden = false;
  }
});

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
});
