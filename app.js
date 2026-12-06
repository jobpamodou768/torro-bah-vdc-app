// SUPABASE CONFIGURATION
const SUPABASE_URL = "https://epijlomphuouyrucwcqg.supabase.co";

const SUPABASE_PUBLISHABLE_KEY = "sb_publishable_Axa7ZzaQ_aRbmUV_C-uVBA_YyzG-Jv4";

// INITIALISE SUPABASE CLIENT
const supabaseClient = window.supabase.createClient(
  SUPABASE_URL,
  SUPABASE_PUBLISHABLE_KEY
 
);
const $ = s => document.querySelector(s);
const STORAGE_KEY_BASE = "torroBahVdcRecordsV1";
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
let currentGovernanceRecordId = null;
let currentCorrespondenceRecordId = null;
let deferredInstall = null;
let currentUser = null;
let currentVdcId = null;
let currentMemberFullName = "";
let currentRoleCodes = new Set();
let signedInPhotoRequest = 0;
let canIssueMembershipCards=false,membershipCardMembers=[],membershipCardAppointments=[],selectedCardMemberId=null,selectedCardIssueCount=0,selectedCardPhotoReady=false,selectedCardHistoryLoaded=false;

function loadRecords(){try{return JSON.parse(localStorage.getItem(STORAGE_KEY)||"[]")}catch{return []}}
function persist(){localStorage.setItem(STORAGE_KEY,JSON.stringify(records));updateCounts()}
function updateCounts(){$("#recordCount").textContent=records.length;$("#draftCount").textContent=records.filter(r=>r.status==="Draft").length;$("#roleCount").textContent=templates.length}
function toast(msg){const t=$("#toast");t.textContent=msg;t.classList.add("show");setTimeout(()=>t.classList.remove("show"),2400)}
function today(){return new Date().toISOString().slice(0,10)}
function escapeHtml(s){return String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]))}
function selectedTemplate(){const role=templates.find(t=>t.role===$("#roleSelect").value);return role?.items[Number($("#templateSelect").value)]}
function populateRoles(){
 $("#roleSelect").innerHTML=templates.map(t=>`<option>${escapeHtml(t.role)}</option>`).join("");
 populateTemplates();
}
function populateTemplates(){
 const role=templates.find(t=>t.role===$("#roleSelect").value);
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
function recordModuleFor(role){
 if(["Chairperson","Vice Chairperson","Secretary General","Assistant Secretary"].includes(role))return "governance";
 if(["Treasurer","Auditor"].includes(role))return "finance";
 if(["Project Officer","Procurement Officer","Mobilisation Officer"].includes(role))return "projects";
 if(["Welfare Officer"].includes(role))return "stakeholders";
 if(["PRO","Assistant PRO"].includes(role))return "correspondence";
 return "governance";
}
function recordTypeFor(template){
 return String(template||"record").toLowerCase().replace(/[^a-z0-9]+/g,"_").replace(/^_+|_+$/g,"");
}
function makeCoreRecordMetadata(data, existing){
 const now=new Date().toISOString();
 const role=data.role||"";
 const actor=data.preparedBy||role||"Not specified";
 const previous=existing?.coreRecord;
 const history=Array.isArray(previous?.history)?[...previous.history]:[];
 history.push({
  event:existing?"updated":"created",
  at:now,
  actorMemberId:currentUser?.id||null,
  actorDisplayName:actor,
  note:existing?"Record updated in the local prototype":"Record created in the local prototype"
 });
 return {
  schemaVersion:1,
  vdcCode:"TORRO-BAH",
  module:previous?.module||recordModuleFor(role),
  recordType:previous?.recordType||recordTypeFor(data.template),
  title:data.recordTitle||data.template||"Untitled record",
  recordDate:data.recordDate||null,
  summary:"",
  details:data.details||"",
  workflowStatus:String(data.status||"Submitted").toLowerCase(),
  preparedBy:{memberId:currentUser?.id||null,displayName:actor,role},
  responsibleOfficer:null,
  relatedRecordIds:[],
  attachments:[],
  classification:previous?.classification||(role==="Welfare Officer"?"confidential":role==="Treasurer"||role==="Auditor"?"financial":"internal"),
  data:{
   ...(previous?.data||{}),
   templateSpecific:data.templateSpecific||"",
   actionRequired:data.actionRequired||"",
   relatedDocuments:data.relatedDocuments||""
  },
  createdAt:previous?.createdAt||data.createdAt||now,
  updatedAt:now,
  version:(Number(previous?.version)||0)+1,
  history
 };
}
function validateCoreRecordMetadata(meta){
 const modules=new Set(["membership","governance","correspondence","projects","finance","assets","stakeholders","reports","enterprise"]);
 const statuses=new Set(["draft","submitted","under_review","approved","rejected","in_progress","completed","closed","archived"]);
 return !!meta&&meta.schemaVersion===1&&meta.vdcCode==="TORRO-BAH"&&modules.has(meta.module)&&
  typeof meta.recordType==="string"&&meta.recordType.length>0&&typeof meta.title==="string"&&
  typeof meta.recordDate==="string"&&typeof meta.details==="string"&&statuses.has(meta.workflowStatus)&&
  Number.isInteger(meta.version)&&meta.version>0&&Array.isArray(meta.history)&&
  Array.isArray(meta.relatedRecordIds)&&Array.isArray(meta.attachments)&&typeof meta.data==="object";
}
function formData(status){
 const data=Object.fromEntries(new FormData($("#recordForm")).entries());
 const item=selectedTemplate();
 const existing=records.find(r=>r.id===currentRecordId);
 const record={id:currentRecordId||crypto.randomUUID(),role:$("#roleSelect").value,template:item[0],description:item[1],createdAt:existing?.createdAt||new Date().toISOString(),status,...data,status:status||data.status||"Submitted"};
 record.coreRecord=makeCoreRecordMetadata(record,existing);
 return record;
}
function resetForm(){currentRecordId=null;$("#recordForm").reset();$("#recordDate").value=today();$("#status").value="Submitted"}
function save(status){
 const data=formData(status);
 if(data.coreRecord?.module==="finance"||data.coreRecord?.classification==="financial"||data.coreRecord?.classification==="confidential"){
  toast("This local-only Officer Toolkit cannot store financial or confidential records. Use only the separately permission-controlled finance workflow; no cashbook entry was saved.");
  return;
 }
 if(!validateCoreRecordMetadata(data.coreRecord)){
  toast("Record validation failed. Nothing was saved.");
  return;
 }
 const idx=records.findIndex(r=>r.id===data.id);
 const existing=idx>=0?records[idx]:null;
 if(existing&&isRestrictedLocalRecord(existing)){toast("Restricted records cannot be edited here.");return}
 if(existing&&existing.reference!==data.reference&&records.some(r=>r.id!==existing.id&&r.reference===data.reference&&data.reference)){toast("That reference is already used by another record.");return}
 if(idx>=0)records[idx]={...existing,...data,createdAt:existing.createdAt,updatedAt:new Date().toISOString()};
 else records.unshift(data);
 persist();renderRecords();renderGovernanceRegisters();renderGovernanceMeetingReferences();renderCorrespondenceRegisters();renderProjectRegisters();renderAssetRegisters();renderStakeholderRegisters();renderMembershipRegisters();renderReports();
 toast(idx>=0?"Record updated on this device with its history preserved":status==="Draft"?"Draft saved on this device":"Record saved on this device");resetForm();
}
function isOfficerToolkitRecord(r){
 if(!r||isRestrictedLocalRecord(r)||!r.coreRecord)return false;
 const allowed=new Set(["templateSpecific","actionRequired","relatedDocuments"]);
 return Object.keys(r.coreRecord.data||{}).every(key=>allowed.has(key))&&
  typeof r.role==="string"&&templates.some(group=>group.role===r.role&&group.items.some(item=>item[0]===r.template));
}
function editCorrespondenceRecord(r){
 const types={incoming:"incoming",outgoing:"outgoing",document:"document_register_entry"};
 const type=r.coreRecord?.recordType==="incoming_correspondence"?"incoming":r.coreRecord?.recordType==="outgoing_correspondence"?"outgoing":r.coreRecord?.recordType==="document_register_entry"?"document":null;
 if(!type||r.coreRecord?.module!=="correspondence"){toast("This is not an editable correspondence register entry.");return false}
 if(isRestrictedLocalRecord(r)){toast("Restricted records cannot be edited in this local-only workspace.");return false}
 const d=r.coreRecord?.data||{};
 currentCorrespondenceRecordId=r.id;
 $("#correspondenceType").value=type;renderCorrespondenceFields();
 const values={correspondenceTitle:r.recordTitle||r.coreRecord?.title||"",correspondenceDate:r.recordDate||"",correspondenceReference:r.reference||"",correspondenceSender:d.sender||"",correspondenceRecipient:d.recipient||"",correspondenceSubject:d.subject||"",correspondenceReceivedSentDate:d.receivedSentDate||"",correspondenceChannel:d.channel||"Physical letter",correspondenceDocumentType:d.documentType||"Other",correspondenceDocumentFormat:d.documentFormat||"Other / not specified",correspondenceCopyLocation:d.copyLocation||"",correspondenceActionRequired:d.actionRequired||"",correspondenceResponsible:d.responsibleOfficer||"",correspondenceResponseDue:d.responseDueDate||"",correspondenceRelatedReference:d.relatedReference||"",correspondenceClassification:r.coreRecord?.classification||"internal",correspondenceStatus:r.status||"Submitted",correspondencePreparedBy:r.preparedBy||r.coreRecord?.preparedBy?.displayName||"",correspondenceNotes:d.notes||""};
 Object.entries(values).forEach(([id,value])=>{const el=$("#"+id);if(el)el.value=value});
 $("#correspondenceType").disabled=true;$("#correspondenceClassification").disabled=true;
 $("#correspondenceForm").querySelector("h3").textContent="Edit correspondence / document entry";
 $("#cancelCorrespondenceEditBtn").hidden=false;
 $("#recordDialog").close();switchTab("correspondence");
 toast("Entry loaded for editing. Its reference, classification, relationships and history will be checked when saved.");
 return true;
}
function editGovernanceRecord(r){
 const type=String(r.coreRecord?.recordType||"").replace(/^governance_/,"");
 const allowed=new Set(["meeting","attendance","minutes","resolution","action"]);
 if(!allowed.has(type)){toast("This Meeting Workspace note or officer contribution remains read-only in this editing stage.");return false}
 const d=r.coreRecord?.data||{};
 currentGovernanceRecordId=r.id;
 $("#govType").value=type;renderGovernanceFields();
 $("#govTitle").value=r.recordTitle||r.coreRecord?.title||"";
 $("#govDate").value=r.recordDate||r.coreRecord?.recordDate||"";
 $("#govMeetingRef").value=d.meetingReference||r.reference||"";
 $("#govPreparedBy").value=r.preparedBy||r.coreRecord?.preparedBy?.displayName||"";
 $("#govRecordStatus").value=r.status||"Submitted";
 const keys=["meetingType","venue","chair","attendees","discussion","decisions","resolutionText","movedBy","secondedBy","responsible","deadline","actionStatus","notes"];
 keys.forEach(key=>{const field=$("#gov"+key.charAt(0).toUpperCase()+key.slice(1));if(field)field.value=d[key]??""});
 $("#governanceForm").querySelector("h3").textContent="Edit governance entry";$("#cancelGovernanceEditBtn").hidden=false;
 $("#recordDialog").close();switchTab("governance");
 toast("Governance entry loaded. Review carefully and save to retain its record ID and update history.");
 return true;
}
function editCurrentRecord(){
 const r=records.find(x=>x.id===currentRecordId);
 if(!r){toast("The selected record could not be found.");return}
 if(r.coreRecord?.module==="governance"){editGovernanceRecord(r);return}
 if(r.coreRecord?.module==="correspondence"){editCorrespondenceRecord(r);return}
 if(r.coreRecord?.module==="projects"){editProjectRecord(r);return}
 if(r.coreRecord?.module==="assets"){editAssetRecord(r);return}
 if(r.coreRecord?.module==="enterprise"){editEnterpriseRecord(r);return}
 if(r.coreRecord?.module==="stakeholders"){editStakeholderRecord(r);return}
 if(!isOfficerToolkitRecord(r)){toast("This record type needs its own workspace editing form. No changes were made.");return}
 const group=templates.find(t=>t.role===r.role);
 const index=group.items.findIndex(item=>item[0]===r.template);
 if(index<0){toast("The original record template could not be found.");return}
 $("#roleSelect").value=r.role;
 populateTemplates();
 $("#templateSelect").value=String(index);
 renderFields();
 const values={recordTitle:r.recordTitle||"",reference:r.reference||"",recordDate:r.recordDate||"",preparedBy:r.preparedBy||"",details:r.details||"",actionRequired:r.actionRequired||"",relatedDocuments:r.relatedDocuments||"",status:r.status||"Submitted",templateSpecific:r.coreRecord?.data?.templateSpecific||""};
 Object.entries(values).forEach(([key,value])=>{const field=$("#"+key);if(field)field.value=value});
 $("#recordDialog").close();
 switchTab("workspace");
 toast("Record loaded for editing. Review the fields and save to preserve its history.");
}
function isRestrictedLocalRecord(r){
 const classification=String(r?.coreRecord?.classification||"").toLowerCase();
 return classification==="financial"||classification==="confidential"||r?.coreRecord?.module==="finance";
}
function renderRecords(){
 const q=$("#searchRecords").value.toLowerCase();
 const filtered=records.filter(r=>!isRestrictedLocalRecord(r)&&[r.recordTitle,r.role,r.template,r.reference].join(" ").toLowerCase().includes(q));
 $("#recordsList").innerHTML=filtered.length?filtered.map(r=>`<article class="record-card"><div class="meta"><strong>${escapeHtml(r.recordTitle||r.template)}</strong><small>${escapeHtml(r.role)} • ${escapeHtml(r.recordDate||"No date")} • ${escapeHtml(r.status)}</small></div><button data-open="${r.id}">Open</button></article>`).join(""):`<p class="hint">No saved records yet. Create a record in the Officer Toolkit.</p>`;
}
function openRecord(id){
 const r=records.find(x=>x.id===id);if(!r)return;
 if(isRestrictedLocalRecord(r)){toast("This financial or confidential local record is not available in the general record viewer.");return}
 currentRecordId=id;
 $("#dialogTitle").textContent=r.recordTitle||r.template;
 $("#dialogBody").innerHTML=recordPrintRows(r).map(item=>'<div class="detail-row"><small>'+escapeHtml(item.label)+'</small><div>'+escapeHtml(item.value||"—")+"</div></div>").join("");
 const editable=isOfficerToolkitRecord(r)||(["incoming_correspondence","outgoing_correspondence","document_register_entry"].includes(r.coreRecord?.recordType)&&!isRestrictedLocalRecord(r))||(["governance_meeting","governance_attendance","governance_minutes","governance_resolution","governance_action"].includes(r.coreRecord?.recordType))||(r.coreRecord?.module==="projects"&&["project","project_proposal","project_work_plan","project_activity","project_progress_update","project_site_inspection","project_completion_report"].includes(r.coreRecord?.recordType))||(r.coreRecord?.module==="assets"&&["asset_register_entry","asset_inspection","asset_maintenance_record","asset_allocation_record","asset_disposal_record"].includes(r.coreRecord?.recordType))||(r.coreRecord?.module==="enterprise"&&["income_generating_asset","income_generating_activity","income_performance_update"].includes(r.coreRecord?.recordType))||(r.coreRecord?.module==="stakeholders"&&["stakeholder_directory_entry","visitor_log_entry","stakeholder_engagement_record","stakeholder_followup_action"].includes(r.coreRecord?.recordType));
 $("#editRecordBtn").hidden=!editable;
 $("#editRecordBtn").textContent="Edit record";
 $("#recordDialog").showModal();
}
function printRows(rows){
 const area=$("#printArea");if(!area)return;
 area.innerHTML='<header class="print-header"><h1>Torro Bah Village Development Committee</h1><p>Lower Baddib District • North Bank Region • The Gambia</p><h2>'+escapeHtml(rows.title||"VDC Record")+'</h2></header>'+
  '<div class="print-meta"><span>Printed: '+escapeHtml(new Date().toLocaleString())+'</span></div>'+
  rows.items.map(item=>'<section class="print-row"><h3>'+escapeHtml(item.label)+'</h3><div>'+escapeHtml(item.value||"—")+'</div></section>').join("")+
  '<footer class="print-footer">Torro Bah VDC • Administrative record • Verify against the official approved record where required</footer>';
 window.print();
}
function recordPrintRows(r){
 const items=[
  {label:"Record title",value:r.recordTitle||r.template},
  {label:"Register / template",value:r.template},
  {label:"Reference",value:r.reference||"Not recorded"},
  {label:"Date",value:r.recordDate||"Not recorded"},
  {label:"Prepared by",value:r.preparedBy||"Not recorded"},
  {label:"Status",value:r.status||"Not recorded"},
  {label:"Details",value:r.details||"Not recorded"},
  {label:"Action required / next steps",value:r.actionRequired||"Not recorded"},
  {label:"Supporting documents / receipt references",value:r.relatedDocuments||"Not recorded"}
 ];
 const data=r.coreRecord?.data;
 if(data&&typeof data==="object"){
  const labels={category:"Stakeholder category",contactName:"Contact person",contactRole:"Contact person role",organisation:"Organisation / group",phone:"Contact phone",email:"Contact email",address:"Office / contact location",interest:"Area of work / potential support",visitorName:"Visitor name",visitorOrganisation:"Visitor organisation / community",visitorPurpose:"Purpose of visit",visitorHost:"VDC officer / person visited",arrivalTime:"Arrival time",departureTime:"Departure time",engagementType:"Engagement type",venue:"Venue / location",participants:"Participants / organisations represented",purpose:"Purpose / agenda",outcome:"Discussion summary / outcome",commitments:"Commitments stated",followupAction:"Follow-up action",followupOwner:"Responsible officer / group",dueDate:"Target follow-up date",followupStatus:"Follow-up status",followupOutcome:"Outcome / completion note",stakeholderReference:"Related stakeholder reference",assetReference:"Master asset reference",assetCategory:"Asset category",assetSource:"Source / acquisition method",assetOwnership:"Ownership / title status as recorded",ownershipEvidence:"Ownership / acquisition evidence reference",location:"Location",condition:"Condition",custodian:"Custodian / responsible officer",acquiredDate:"Date acquired / received",serialNumber:"Serial / identifying number",description:"Description / identifying features",inspectionType:"Inspection type",inspector:"Inspected by",inspectionFindings:"Inspection findings",maintenanceType:"Maintenance / repair type",workDone:"Work carried out / parts replaced",serviceProvider:"Service provider / responsible person",nextServiceDate:"Next inspection / maintenance date",allocatedTo:"Allocated to / receiving officer",allocationPurpose:"Purpose / terms of use",returnDate:"Expected return date",disposalMethod:"Disposal / transfer method",disposalAuthority:"VDC decision / authority reference",disposalRecipient:"Recipient / destination",responsibleOfficer:"Responsible officer / group",notes:"Notes / supporting document references",sender:"Sender / from",recipient:"Recipient / to",subject:"Subject",receivedSentDate:"Date received / sent",channel:"Communication channel",documentType:"Document type",documentFormat:"Document format",copyLocation:"Copy location / storage reference",actionRequired:"Action required",responsibleOfficer:"Responsible officer",responseDueDate:"Response due date",relatedReference:"Related correspondence / document reference",notes:"Notes",projectReference:"Parent project reference",supportingPartners:"Supporting partners / stakeholders",projectName:"Project name",location:"Project / activity location",leadOfficer:"Lead officer / committee",objective:"Project objective",scope:"Scope / main components",startDate:"Planned start date",targetEndDate:"Target end date",actualEndDate:"Actual completion date",activityDate:"Activity date",activityType:"Activity type",milestone:"Milestone / stage",workCompleted:"Work completed / progress observed",progressPercent:"Estimated progress (%)",inspectionFindings:"Inspection findings",correctiveActions:"Corrective actions",completionOutcome:"Completion outcome / handover notes",lessonsLearned:"Lessons learned",nextSteps:"Next steps / action required",notes:"Notes / supporting details",projectName:"Project name",location:"Project / activity location",leadOfficer:"Lead officer",supportingPartners:"Supporting partners",objective:"Project objective",scope:"Scope of work",startDate:"Planned start date",targetEndDate:"Target end date",actualEndDate:"Actual end date",activityDate:"Activity date",activityType:"Activity type",milestone:"Milestone",workCompleted:"Work completed",progressPercent:"Progress percentage",inspectionFindings:"Inspection findings",correctiveActions:"Corrective actions",completionOutcome:"Completion outcome",lessonsLearned:"Lessons learned",nextSteps:"Next steps",notes:"Notes",entryType:"Entry type",meetingReference:"Meeting reference",meetingDate:"Meeting date",meetingType:"Meeting type",startTime:"Start time",endTime:"End time",venue:"Venue",presidingOfficer:"Presiding officer / chair",minuteTaker:"Minute-taker",attendees:"Participants present",apologies:"Apologies / absentees",agendaItem:"Agenda item / subject",officerName:"Officer name",officerRole:"Officer role / committee",rawNotes:"Original notes (preserved)",organisedDraft:"Suggested structured draft",report:"Original contribution notes",discussion:"Discussion summary",contributions:"Important contributions",decisions:"Decisions made",resolutions:"Formal resolutions",actions:"Actions noted",otherMatters:"Other matters",closing:"Closing remarks",observations:"Observations / challenges",recommendations:"Recommendations / proposals",followUp:"Follow-up requested",meetingType:"Meeting type",venue:"Venue",chair:"Chair / presiding officer",attendees:"Attendance details",resolutionText:"Resolution / decision text",movedBy:"Moved / proposed by",secondedBy:"Seconded by",responsible:"Responsible officer / group",deadline:"Target completion date",actionStatus:"Action status",notes:"Additional notes / follow-up"};
  Object.entries(data).forEach(([key,value])=>{if(value!==null&&value!==undefined&&String(value).trim()!=="")items.push({label:labels[key]||key,value:String(value)})});
 }
 items.push({label:"Record classification",value:r.coreRecord?.classification||"Not recorded"});
 return items;
}
function printRecord(){
 const r=records.find(x=>x.id===currentRecordId);if(!r)return;
 if(isRestrictedLocalRecord(r)){toast("Financial or confidential local records cannot be printed from the general record viewer.");return}
 printRows({title:r.recordTitle||r.template||"VDC record",items:recordPrintRows(r)});
}
function printGovernanceRegister(type){
 const names={meeting:"Meetings register",attendance:"Attendance register",minutes:"Meeting minutes register",resolution:"Resolutions and decisions register",action:"Action-point register"};
 const items=records.filter(r=>r.coreRecord?.module==="governance"&&r.coreRecord?.recordType==="governance_"+type).sort((a,b)=>String(a.recordDate||"").localeCompare(String(b.recordDate||"")));
 if(!items.length){toast("There are no entries in this register to print.");return}
 const rows=[];
 items.forEach((r,index)=>{rows.push({label:"Entry "+(index+1)+" — "+(r.recordTitle||r.template),value:""});recordPrintRows(r).forEach(item=>rows.push(item))});
 printRows({title:names[type]||"Governance register",items:rows});
}
function exportBackup(){
 const blob=new Blob([JSON.stringify({app:"Torro Bah VDC",version:1,exportedAt:new Date().toISOString(),records},null,2)],{type:"application/json"});
 const a=document.createElement("a");a.href=URL.createObjectURL(blob);a.download=`torro-bah-vdc-backup-${today()}.json`;a.click();URL.revokeObjectURL(a.href);
}
function importBackup(file){
 const reader=new FileReader();reader.onload=()=>{
  try{
   const parsed=JSON.parse(reader.result);
   if(!parsed||!Array.isArray(parsed.records))throw Error("Invalid backup");
   const map=new Map(records.map(r=>[r.id,r]));
   let imported=0,skipped=0;
   for(const candidate of parsed.records){
    if(!candidate||typeof candidate!=="object"||Array.isArray(candidate)||
       typeof candidate.id!=="string"||!candidate.id.trim()||candidate.id.length>128){
     skipped++;continue;
    }
    if(candidate.coreRecord&&!validateCoreRecordMetadata(candidate.coreRecord)){
     skipped++;continue;
    }
    // Never overwrite an existing local record during restore/import.
    if(map.has(candidate.id)){skipped++;continue;}
    map.set(candidate.id,candidate);imported++;
   }
   records=[...map.values()].sort((a,b)=>(String(b.createdAt||"")).localeCompare(String(a.createdAt||"")));
   persist();renderRecords();renderGovernanceRegisters();renderGovernanceMeetingReferences();renderCorrespondenceRegisters();renderProjectRegisters();renderAssetRegisters();renderEnterpriseRegisters();renderStakeholderRegisters();renderMembershipRegisters();renderReports();
   toast(`Backup import: ${imported} added, ${skipped} skipped`);
  }catch{toast("Could not read that backup file. No records were imported.")}
 };reader.readAsText(file);
}
function nextMembershipReference(kind,date){
 const year=String(date||today()).slice(0,4),prefix=kind==="member"?"TBVDC-MBR-":"TBVDC-OFF-";
 const nums=records.map(r=>String(r.reference||"")).filter(ref=>ref.startsWith(prefix+year+"-")).map(ref=>Number(ref.split("-").at(-1))).filter(Number.isFinite);
 return prefix+year+"-"+String(Math.max(0,...nums)+1).padStart(3,"0");
}
function membershipEntries(type){
 return records.filter(r=>r.coreRecord?.module==="membership"&&(!type||r.coreRecord?.recordType===type));
}
function renderMembershipMemberOptions(){
 const select=$("#officerMemberReference");if(!select)return;
 const current=select.value;
 const members=membershipEntries("member_register_entry").filter(r=>r.coreRecord?.workflowStatus!=="draft"&&r.coreRecord?.data?.memberStatus==="Active");
 select.innerHTML='<option value="">Select a registered member</option>'+members.map(r=>'<option value="'+escapeHtml(r.reference)+'">'+escapeHtml((r.recordTitle||r.coreRecord.title)+" • "+r.reference)+'</option>').join("");
 if(members.some(r=>r.reference===current))select.value=current;
}
function renderMembershipRegisters(){
 const query=($("#membershipSearch")?.value||"").trim().toLowerCase();
 const members=membershipEntries("member_register_entry").filter(r=>[r.recordTitle,r.reference,r.coreRecord?.data?.membershipNumber,r.coreRecord?.data?.phone,r.coreRecord?.data?.residence].join(" ").toLowerCase().includes(query));
 const officers=membershipEntries("officer_appointment").filter(r=>[r.recordTitle,r.reference,r.coreRecord?.data?.memberReference,r.coreRecord?.data?.position,r.coreRecord?.data?.committee].join(" ").toLowerCase().includes(query));
 $("#membershipMemberCount").textContent=String(membershipEntries("member_register_entry").length);
 $("#membershipOfficerCount").textContent=String(membershipEntries("officer_appointment").length);
 $("#membershipMembersList").innerHTML=members.length?members.map(r=>'<article class="record-card"><div class="meta"><strong>'+escapeHtml(r.recordTitle)+'</strong><small>'+escapeHtml(r.reference)+' • '+escapeHtml(r.coreRecord?.data?.memberStatus||"Status not recorded")+' • '+escapeHtml(r.coreRecord?.data?.membershipNumber||"No official membership number entered")+'</small></div><button type="button" data-membership-open="'+escapeHtml(r.id)+'">Open</button></article>').join(""):'<p class="hint">No matching members. Add a member using the form above.</p>';
 $("#membershipOfficersList").innerHTML=officers.length?officers.map(r=>'<article class="record-card"><div class="meta"><strong>'+escapeHtml(r.coreRecord?.data?.position||r.recordTitle)+'</strong><small>'+escapeHtml(r.coreRecord?.data?.memberName||"Member not recorded")+' • '+escapeHtml(r.coreRecord?.data?.memberReference||"No member reference")+' • '+escapeHtml(r.coreRecord?.data?.appointmentStatus||"Status not recorded")+'</small></div><button type="button" data-membership-open="'+escapeHtml(r.id)+'">Open</button></article>').join(""):'<p class="hint">No officer appointments have been recorded yet.</p>';
 renderMembershipMemberOptions();
}
function saveMembershipEntry(kind,status){
 const isMember=kind==="member";
 const date=isMember?$("#memberJoinedDate").value:$("#officerAppointedDate").value;
 const preparedBy=isMember?$("#memberRecordedBy").value.trim():$("#officerRecordedBy").value.trim();
 if(!date||!preparedBy){toast("Complete the date and recorded-by fields.");return}
 let title="",reference="",data={},relatedRecordIds=[];
 if(isMember){
  title=$("#memberFullName").value.trim();
  if(!title){toast("Enter the member's full name.");return}
  reference=$("#memberRecordReference").value.trim()||nextMembershipReference("member",date);
  const officialNumber=$("#memberOfficialNumber").value.trim();
  if(officialNumber&&membershipEntries("member_register_entry").some(r=>r.coreRecord?.data?.membershipNumber===officialNumber)){toast("That official membership number is already recorded.");return}
  data={membershipNumber:officialNumber,memberStatus:$("#memberStatus").value,category:$("#memberCategory").value.trim(),phone:$("#memberPhone").value.trim(),email:$("#memberEmail").value.trim(),residence:$("#memberResidence").value.trim(),joinedDate:date,notes:$("#memberNotes").value.trim()};
 }else{
  const memberReference=$("#officerMemberReference").value;
  const member=membershipEntries("member_register_entry").find(r=>r.reference===memberReference&&r.coreRecord?.workflowStatus!=="draft"&&r.coreRecord?.data?.memberStatus==="Active");
  if(!member){toast("Select an active, submitted member record before recording an appointment.");return}
  const position=$("#officerPosition").value.trim();
  if(!position){toast("Enter the officer position or committee role.");return}
  title=position+" — "+member.recordTitle;
  reference=$("#officerRecordReference").value.trim()||nextMembershipReference("officer",date);
  data={memberReference,memberName:member.recordTitle,position,committee:$("#officerCommittee").value.trim(),appointmentDate:date,termEndDate:$("#officerTermEnd").value,appointmentStatus:$("#officerAppointmentStatus").value,appointmentAuthority:$("#officerAuthority").value.trim(),notes:$("#officerNotes").value.trim()};
  relatedRecordIds=[member.id];
 }
 if(records.some(r=>r.reference===reference)){toast("That reference is already in use. Generate a new reference or check the register.");return}
 const now=new Date().toISOString(),recordType=isMember?"member_register_entry":"officer_appointment";
 const record={id:crypto.randomUUID(),role:isMember?"Membership register":"Officer appointments",template:isMember?"Member register entry":"Officer appointment",description:isMember?"Local VDC membership register entry":"Local officer appointment history entry",recordTitle:title,reference,recordDate:date,preparedBy,details:isMember?data.notes:data.notes,status:status||"Submitted",createdAt:now,updatedAt:now,coreRecord:{schemaVersion:1,vdcCode:"TORRO-BAH",module:"membership",recordType,title,recordDate:date,summary:isMember?data.category:data.position,details:data.notes||title,workflowStatus:String(status||"Submitted").toLowerCase(),preparedBy:{memberId:currentUser?.id||null,displayName:preparedBy,role:isMember?"Membership register":"Officer appointments"},responsibleOfficer:isMember?null:data.memberName,relatedRecordIds,attachments:[],classification:"internal",data,createdAt:now,updatedAt:now,version:1,history:[{event:"created",at:now,actorMemberId:currentUser?.id||null,actorDisplayName:preparedBy,note:isMember?"Membership entry created locally":"Officer appointment recorded locally"}]}};
 if(!validateCoreRecordMetadata(record.coreRecord)){toast("Membership record validation failed. Nothing was saved.");return}
 records.unshift(record);persist();renderRecords();renderMembershipRegisters();renderReports();
 if(isMember){$("#membershipMemberForm").reset();$("#memberJoinedDate").value=today();$("#memberRecordReference").value=nextMembershipReference("member",today())}
 else{$("#officerAppointmentForm").reset();$("#officerAppointedDate").value=today();$("#officerRecordReference").value=nextMembershipReference("officer",today())}
 toast(status==="Draft"?"Membership draft saved on this device":"Membership record saved on this device");
}
function printMembershipRegister(type){
 const rows=membershipEntries(type);
 if(!rows.length){toast("There are no entries in this register to print.");return}
 const items=[];
 rows.forEach((r,i)=>{
  const d=r.coreRecord.data||{};
  items.push({label:(i+1)+". "+(r.recordTitle||r.coreRecord.title),value:[
   "Reference: "+(r.reference||"—"),
   type==="member_register_entry"?"Official membership number: "+(d.membershipNumber||"Not entered"):"Member: "+(d.memberName||"—"),
   type==="member_register_entry"?"Membership status: "+(d.memberStatus||"—"):"Position: "+(d.position||"—"),
   type==="member_register_entry"?"Category: "+(d.category||"—"):"Committee/group: "+(d.committee||"—"),
   type==="member_register_entry"?"Joined: "+(d.joinedDate||"—"):"Appointment date: "+(d.appointmentDate||"—"),
   type==="member_register_entry"?"Phone: "+(d.phone||"Not entered"):"Term end: "+(d.termEndDate||"Not recorded"),
   "Recorded by: "+(r.preparedBy||"—")
  ].join("\n")});
 });
 printRows({title:type==="member_register_entry"?"VDC Membership Register":"VDC Officer Appointment Register",items});
}

function renderGovernanceFields(){
 const type=$("#govType").value;
 document.querySelectorAll("[data-gov-field]").forEach(el=>{el.hidden=el.dataset.govField!==type});
 const refField=$("#govMeetingRef");
 refField.placeholder=type==="meeting"?"Leave blank to generate a meeting reference":"Choose a meeting reference or enter a historical reference";
 renderGovernanceMeetingReferences();
}
function renderGovernanceMeetingReferences(){
 const list=$("#govMeetingReferences");if(!list)return;
 const meetings=records.filter(r=>r.coreRecord?.module==="governance"&&r.coreRecord?.recordType==="governance_meeting"&&r.reference);
 const unique=[...new Set(meetings.map(r=>r.reference))];
 list.innerHTML=unique.map(ref=>'<option value="'+escapeHtml(ref)+'"></option>').join("");
}
function nextGovernanceMeetingReference(date){
 const year=String(date||today()).slice(0,4);
 const prefix="TBVDC-MTG-"+year+"-";
 const used=new Set(records.map(r=>r.reference).filter(v=>typeof v==="string"));
 let sequence=1,candidate="";
 do{candidate=prefix+String(sequence).padStart(3,"0");sequence++}while(used.has(candidate));
 return candidate;
}
function saveGovernanceEntry(status){
 const type=$("#govType").value;
 const title=$("#govTitle").value.trim();
 const date=$("#govDate").value;
 const preparedBy=$("#govPreparedBy").value.trim();
 if(!title||!date||!preparedBy){toast("Complete the title, date and recorded-by fields.");return}
 const labels={meeting:"Meeting record",attendance:"Attendance register",minutes:"Meeting minutes",resolution:"Resolution / decision",action:"Action point"};
 const fields=["govMeetingType","govVenue","govChair","govAttendees","govDiscussion","govDecisions","govResolutionText","govMovedBy","govSecondedBy","govResponsible","govDeadline","govActionStatus","govNotes"];
 const data={};
 fields.forEach(id=>{const el=$("#"+id);if(el)data[id.replace(/^gov/,"").replace(/^./,c=>c.toLowerCase())]=el.value.trim()});
 data.meetingReference=$("#govMeetingRef").value.trim();
 if(type==="meeting"&&!data.meetingReference)data.meetingReference=nextGovernanceMeetingReference(date);
 data.entryType=type;
 const recordStatus=status||$("#govRecordStatus").value;
 const now=new Date().toISOString();
 const existing=currentGovernanceRecordId?records.find(r=>r.id===currentGovernanceRecordId):null;
 if(currentGovernanceRecordId&&!existing){toast("The record being edited could not be found. Nothing was saved.");return}
 if(existing&&existing.coreRecord?.recordType!=="governance_"+type){toast("The register type cannot be changed while editing an existing record.");return}
 if(records.some(r=>r.id!==existing?.id&&r.reference===data.meetingReference&&data.meetingReference&&type==="meeting")){toast("That meeting reference is already in use.");return}
 if(existing&&type==="meeting"&&existing.reference!==data.meetingReference){
  const linked=records.some(r=>r.id!==existing.id&&(r.coreRecord?.relatedRecordIds||[]).includes(existing.id));
  if(linked){toast("This meeting has linked records. Its meeting reference cannot be changed here; existing links have been protected.");return}
 }
 const linkedMeeting=type==="meeting"?null:records.find(r=>r.coreRecord?.recordType==="governance_meeting"&&r.reference===data.meetingReference);
 if(type!=="meeting"&&data.meetingReference&& !linkedMeeting && existing?.coreRecord?.relatedRecordIds?.length){
  toast("The existing linked meeting could not be verified. No changes were saved.");return;
 }
 const relatedRecordIds=type==="meeting"?[...(existing?.coreRecord?.relatedRecordIds||[])]:linkedMeeting?[linkedMeeting.id]:[];
 const history=[...(existing?.coreRecord?.history||[]),{event:existing?"updated":"created",at:now,actorMemberId:currentUser?.id||null,actorDisplayName:preparedBy,note:existing?"Governance register entry updated locally":"Governance register entry created locally"}];
 const record={
  ...(existing||{}),id:existing?.id||crypto.randomUUID(),role:existing?.role||"Secretary General",template:labels[type],description:"Dedicated VDC governance register entry",
  recordTitle:title,recordDate:date,preparedBy,reference:data.meetingReference,
  details:$("#govNotes").value.trim(),actionRequired:type==="action"?data.responsible||"": "",
  relatedDocuments:existing?.relatedDocuments||"",status:recordStatus,createdAt:existing?.createdAt||now,updatedAt:now,
  coreRecord:{
   ...(existing?.coreRecord||{}),schemaVersion:1,vdcCode:"TORRO-BAH",module:"governance",recordType:"governance_"+type,
   title,recordDate:date,summary:existing?.coreRecord?.summary||"",details:$("#govNotes").value.trim(),
   workflowStatus:recordStatus.toLowerCase(),preparedBy:{memberId:currentUser?.id||null,displayName:preparedBy,role:"Secretary General"},
   responsibleOfficer:data.responsible||null,relatedRecordIds,attachments:[...(existing?.coreRecord?.attachments||[])],
   classification:existing?.coreRecord?.classification||"internal",data,createdAt:existing?.coreRecord?.createdAt||existing?.createdAt||now,updatedAt:now,
   version:(Number(existing?.coreRecord?.version)||0)+1,history
  }
 };
 if(!validateCoreRecordMetadata(record.coreRecord)){toast("Entry validation failed. Nothing was saved.");return}
 const index=records.findIndex(r=>r.id===record.id);
 if(index>=0)records[index]=record;else records.unshift(record);
 currentGovernanceRecordId=null;
 persist();renderRecords();renderGovernanceRegisters();renderGovernanceMeetingReferences();renderMeetingWorkspaceRecords();renderReports();
 $("#governanceForm").reset();$("#govDate").value=today();$("#govRecordStatus").value="Submitted";$("#governanceForm").querySelector("h3").textContent="New governance entry";$("#cancelGovernanceEditBtn").hidden=true;renderGovernanceFields();
 toast(existing?"Governance entry updated on this device with history preserved":recordStatus==="Draft"?"Governance draft saved on this device":"Governance entry saved on this device");
}
function organiseMeetingNotes(raw, agenda, authorLabel){
 const entries=String(raw||"").split(/\r?\n+/).map(line=>line.trim()).filter(Boolean);
 const paragraphs=entries.length?entries.map((line,index)=>(index+1)+". "+line).join("\n"):"No notes have been entered yet.";
 return "WORKING DRAFT — "+authorLabel+"\n"+
  "Agenda item: "+(agenda||"Not specified")+"\n\n"+
  "Notes captured (formatted only; original wording retained):\n"+paragraphs+
  "\n\nSECRETARY REVIEW REQUIRED\n"+
  "• Confirm whether any decisions were actually reached.\n"+
  "• Confirm whether any formal resolution was adopted.\n"+
  "• Confirm action owners and deadlines from the meeting record.\n"+
  "• Correct names, dates and wording before preparing official minutes.\n"+
  "No decisions, resolutions, responsibilities or deadlines have been inferred by the app.";
}
function showOrganisedNotes(kind){
 const isSecretary=kind==="minutes";
 const prefix=isSecretary?"minute":"contrib";
 const get=id=>$("#"+prefix+id);
 const raw=get(isSecretary?"Discussion":"Report").value;
 const agenda=get("AgendaItem").value.trim();
 const output=get("OrganisedDraft");
 output.value=organiseMeetingNotes(raw,agenda,isSecretary?"Secretary's notes":"Officer contribution");
 output.hidden=false;
 toast("Formatted draft prepared. Please review it against the original notes.");
}
function saveMeetingWorkspaceEntry(kind,status){
 const isSecretary=kind==="minutes";
 const prefix=isSecretary?"minute":"contrib";
 const get=id=>$("#"+prefix+id);
 const meetingRef=get("MeetingRef").value.trim();
 const meeting=records.find(r=>r.coreRecord?.recordType==="governance_meeting"&&r.reference===meetingRef);
 const date=get("Date").value;
 const name=get("RecordedBy").value.trim();
 const subject=get("AgendaItem").value.trim();
 const rawNotes=get(isSecretary?"Discussion":"Report").value.trim();
 const organisedDraft=get("OrganisedDraft").value.trim();
 if(!meetingRef||!date||!name||!subject||!rawNotes){toast("Complete the meeting reference, date, name, agenda item and notes.");return}
 const meetingInfo={
  meetingReference:meetingRef,meetingDate:date,
  meetingType:get("MeetingType").value,startTime:get("StartTime").value,
  endTime:get("EndTime").value,venue:get("Venue").value.trim(),
  presidingOfficer:get("PresidingOfficer").value.trim(),
  minuteTaker:(isSecretary?name:get("MinuteTaker").value.trim()),
  attendees:get("Attendees").value.trim(),apologies:get("Apologies").value.trim()
 };
 const data=isSecretary?{
  ...meetingInfo,agendaItem:subject,minuteTaker:name,organisedDraft
 }:{
  ...meetingInfo,officerRole:get("Role").value,officerName:name,agendaItem:subject,organisedDraft
 };
 const now=new Date().toISOString(), recordStatus=status||"Submitted";
 const title=isSecretary?"Secretary meeting notes — "+subject:"Officer contribution — "+subject;
 const record={
  id:crypto.randomUUID(),role:isSecretary?"Secretary General":data.officerRole,
  template:isSecretary?"Meeting notes (working draft)":"Officer meeting contribution",
  description:isSecretary?"Working notes prepared during a VDC meeting":"Officer contribution to a VDC meeting",
  recordTitle:title,recordDate:date,preparedBy:name,reference:meetingRef,
  details:rawNotes,actionRequired:"",relatedDocuments:"",
  status:recordStatus,createdAt:now,updatedAt:now,
  coreRecord:{
   schemaVersion:1,vdcCode:"TORRO-BAH",module:"governance",
   recordType:isSecretary?"governance_meeting_notes":"governance_officer_contribution",
   title,recordDate:date,summary:subject,details:rawNotes,
   workflowStatus:recordStatus.toLowerCase(),
   preparedBy:{memberId:currentUser?.id||null,displayName:name,role:isSecretary?"Secretary General":data.officerRole},
   responsibleOfficer:isSecretary?"Secretary General":data.officerRole,
   relatedRecordIds:meeting?[meeting.id]:[],attachments:[],classification:"internal",
   data:{...data,entryType:isSecretary?"meeting_notes":"officer_contribution"},
   createdAt:now,updatedAt:now,version:1,
   history:[{event:"created",at:now,actorMemberId:currentUser?.id||null,actorDisplayName:name,note:"Meeting workspace entry saved locally"}]
  }
 };
 if(!validateCoreRecordMetadata(record.coreRecord)){toast("Meeting note validation failed. Nothing was saved.");return}
 records.unshift(record);persist();renderRecords();renderMeetingWorkspaceRecords();renderGovernanceMeetingReferences();
 $("#"+(isSecretary?"secretaryNotesForm":"officerContributionForm")).reset();
 get("Date").value=today();
 get("OrganisedDraft").hidden=true;
 toast(recordStatus==="Draft"?"Meeting notes draft saved on this device":"Meeting notes saved on this device");
}
function renderMeetingWorkspaceRecords(){
 const groups=[
  {type:"governance_meeting_notes",id:"secretaryNotesList"},
  {type:"governance_officer_contribution",id:"officerContributionsList"}
 ];
 groups.forEach(group=>{
  const target=$("#"+group.id);if(!target)return;
  const items=records.filter(r=>r.coreRecord?.recordType===group.type);
  target.innerHTML=items.length?items.map(r=>'<article class="record-card"><div class="meta"><strong>'+escapeHtml(r.recordTitle||r.template)+'</strong><small>'+escapeHtml(r.recordDate||"No date")+' • '+escapeHtml(r.reference||"No meeting reference")+' • '+escapeHtml(r.status||"")+'</small></div><button type="button" data-gov-open="'+escapeHtml(r.id)+'">Open</button></article>').join(""):'<p class="hint">No notes submitted yet.</p>';
 });
}

function renderGovernanceRegisters(){
 const groups={meeting:"govMeetings",attendance:"govAttendance",minutes:"govMinutes",resolution:"govResolutions",action:"govActions"};
 Object.entries(groups).forEach(([type,id])=>{
  const list=$("#"+id);if(!list)return;
  const items=records.filter(r=>r.coreRecord?.module==="governance"&&r.coreRecord?.recordType==="governance_"+type);
  list.innerHTML=items.length?items.map(r=>'<article class="record-card"><div class="meta"><strong>'+escapeHtml(r.recordTitle||r.template)+'</strong><small>'+escapeHtml(r.recordDate||"No date")+' • '+escapeHtml(r.reference||r.coreRecord?.data?.meetingReference||"No meeting ref")+' • '+escapeHtml(r.status||"")+'</small></div><button type="button" data-gov-open="'+escapeHtml(r.id)+'">Open</button></article>').join(""):'<p class="hint">No entries recorded yet.</p>';
 });
}


function nextCorrespondenceReference(kind,date){
 const year=String(date||today()).slice(0,4),prefix=kind==="incoming"?"TBVDC-COR-IN-"+year+"-":kind==="outgoing"?"TBVDC-COR-OUT-"+year+"-":"TBVDC-DOC-"+year+"-";
 const used=new Set(records.map(r=>r.reference).filter(v=>typeof v==="string"));let n=1,ref="";
 do{ref=prefix+String(n).padStart(3,"0");n++}while(used.has(ref));return ref;
}
function saveCorrespondenceEntry(status){
 const type=$("#correspondenceType").value,title=$("#correspondenceTitle").value.trim(),date=$("#correspondenceDate").value,preparedBy=$("#correspondencePreparedBy").value.trim();
 if(!title||!date||!preparedBy){toast("Complete the title, date and recorded-by fields.");return}
 const existing=currentCorrespondenceRecordId?records.find(r=>r.id===currentCorrespondenceRecordId):null;
 if(currentCorrespondenceRecordId&&!existing){toast("The correspondence record being edited could not be found. Nothing was saved.");return}
 if(existing&&existing.coreRecord?.module!=="correspondence"){toast("The selected record is not a correspondence record.");return}
 const typeToRecord={incoming:"incoming_correspondence",outgoing:"outgoing_correspondence",document:"document_register_entry"};
 if(existing&&existing.coreRecord?.recordType!==typeToRecord[type]){toast("The register type cannot be changed while editing. Nothing was saved.");return}
 const classification=existing?String(existing.coreRecord?.classification||"internal").toLowerCase():$("#correspondenceClassification").value;
 if(classification==="confidential"||classification==="financial"){toast("Confidential and financial correspondence cannot be stored or edited in this local-only workspace. Use an approved secure record process.");return}
 const data={entryType:type,sender:$("#correspondenceSender").value.trim(),recipient:$("#correspondenceRecipient").value.trim(),subject:$("#correspondenceSubject").value.trim(),receivedSentDate:$("#correspondenceReceivedSentDate").value,channel:$("#correspondenceChannel").value,documentType:$("#correspondenceDocumentType").value,documentFormat:$("#correspondenceDocumentFormat").value,copyLocation:$("#correspondenceCopyLocation").value.trim(),actionRequired:$("#correspondenceActionRequired").value.trim(),responsibleOfficer:$("#correspondenceResponsible").value.trim(),responseDueDate:$("#correspondenceResponseDue").value,relatedReference:$("#correspondenceRelatedReference").value.trim(),notes:$("#correspondenceNotes").value.trim()};
 const kind=type==="incoming"?"incoming":type==="outgoing"?"outgoing":"document";
 const reference=$("#correspondenceReference").value.trim()||(existing?.reference||nextCorrespondenceReference(kind,date));
 const recordStatus=status||$("#correspondenceStatus").value,now=new Date().toISOString();
 if(records.some(r=>r.id!==existing?.id&&r.reference===reference&&reference)){toast("That reference number is already in use. Enter a different reference.");return}
 const linked=data.relatedReference?records.find(r=>r.id!==existing?.id&&r.coreRecord?.module==="correspondence"&&["incoming_correspondence","outgoing_correspondence","document_register_entry"].includes(r.coreRecord?.recordType)&&r.reference===data.relatedReference):null;
 if(data.relatedReference&&!linked&&data.relatedReference!==existing?.coreRecord?.data?.relatedReference){toast("The related reference does not match an existing correspondence or document record. Check it or leave it blank.");return}
 if(data.relatedReference&&!linked&&!existing?.coreRecord?.relatedRecordIds?.length){toast("The related record could not be verified. Nothing was saved.");return}
 const relatedRecordIds=linked?[linked.id]:data.relatedReference?[...(existing?.coreRecord?.relatedRecordIds||[])]:[];
 const history=[...(existing?.coreRecord?.history||[]),{event:existing?"updated":"created",at:now,actorMemberId:currentUser?.id||null,actorDisplayName:preparedBy,note:existing?"Correspondence/document entry updated locally":"Correspondence/document entry created locally"}];
 const record={...(existing||{}),id:existing?.id||crypto.randomUUID(),role:existing?.role||"Correspondence & Documents workspace",template:existing?.template||(type==="incoming"?"Incoming correspondence":type==="outgoing"?"Outgoing correspondence":"Document register entry"),description:"Dedicated correspondence and document register entry",recordTitle:title,reference,recordDate:date,preparedBy,details:data.notes||data.subject||title,actionRequired:data.actionRequired,relatedDocuments:data.relatedReference,status:recordStatus,createdAt:existing?.createdAt||now,updatedAt:now,coreRecord:{...(existing?.coreRecord||{}),schemaVersion:1,vdcCode:"TORRO-BAH",module:"correspondence",recordType:typeToRecord[type],title,recordDate:date,summary:data.subject,details:data.notes||data.subject||title,workflowStatus:recordStatus.toLowerCase().replace(/ /g,"_"),preparedBy:{memberId:currentUser?.id||null,displayName:preparedBy,role:"Recorded by officer"},responsibleOfficer:data.responsibleOfficer||null,relatedRecordIds,attachments:[...(existing?.coreRecord?.attachments||[])],classification,data,createdAt:existing?.coreRecord?.createdAt||existing?.createdAt||now,updatedAt:now,version:(Number(existing?.coreRecord?.version)||0)+1,history}};
 if(!validateCoreRecordMetadata(record.coreRecord)){toast("Entry validation failed. Nothing was saved.");return}
 const index=records.findIndex(r=>r.id===record.id);if(index>=0)records[index]=record;else records.unshift(record);
 currentCorrespondenceRecordId=null;
 persist();renderRecords();renderCorrespondenceRegisters();
 $("#correspondenceForm").reset();$("#correspondenceDate").value=today();$("#correspondenceForm").querySelector("h3").textContent="New correspondence / document entry";$("#cancelCorrespondenceEditBtn").hidden=true;$("#correspondenceType").disabled=false;$("#correspondenceClassification").disabled=false;renderCorrespondenceFields();
 toast(existing?"Correspondence/document entry updated with history preserved":recordStatus==="Draft"?"Correspondence draft saved on this device":"Correspondence/document entry saved on this device");
}
function renderCorrespondenceFields(){
 const type=$("#correspondenceType").value;
 document.querySelectorAll("[data-correspondence-field]").forEach(el=>{
  el.hidden=el.dataset.correspondenceField!=="all"&&el.dataset.correspondenceField!==type;
  if(el.hidden){const control=el.querySelector("input,textarea,select");if(control){if(control.tagName==="SELECT")control.selectedIndex=0;else control.value=""}}
 });
}
function renderCorrespondenceRegisters(){
 const groups={incoming:"correspondenceIncoming",outgoing:"correspondenceOutgoing",document:"correspondenceDocuments"};
 Object.entries(groups).forEach(([type,id])=>{const list=$("#"+id);if(!list)return;const rt=type==="incoming"?"incoming_correspondence":type==="outgoing"?"outgoing_correspondence":"document_register_entry";const query=($("#correspondenceSearch")?.value||"").trim().toLowerCase();const items=records.filter(r=>r.coreRecord?.module==="correspondence"&&r.coreRecord?.recordType===rt&&!isRestrictedLocalRecord(r)&&(!query||[r.recordTitle,r.reference,r.recordDate,r.preparedBy,JSON.stringify(r.coreRecord?.data||{})].join(" ").toLowerCase().includes(query)));list.innerHTML=items.length?items.map(r=>'<article class="record-card"><div class="meta"><strong>'+escapeHtml(r.recordTitle||r.template)+'</strong><small>'+escapeHtml(r.recordDate||"No date")+' • '+escapeHtml(r.reference||"No reference")+' • '+escapeHtml(r.status||"")+'</small></div><button type="button" data-correspondence-open="'+escapeHtml(r.id)+'">Open</button></article>').join(""):'<p class="hint">No entries recorded yet.</p>'});
}
function printCorrespondenceRegister(type){
 const names={incoming:"Incoming correspondence register",outgoing:"Outgoing correspondence register",document:"Document register"},rt=type==="incoming"?"incoming_correspondence":type==="outgoing"?"outgoing_correspondence":"document_register_entry";
 const items=records.filter(r=>r.coreRecord?.module==="correspondence"&&r.coreRecord?.recordType===rt).sort((a,b)=>String(a.recordDate||"").localeCompare(String(b.recordDate||"")));
 if(!items.length){toast("There are no entries in this register to print.");return}
 const rows=[];items.forEach((r,i)=>{rows.push({label:"Entry "+(i+1)+" — "+(r.recordTitle||r.template),value:""});recordPrintRows(r).forEach(x=>rows.push(x))});printRows({title:names[type],items:rows});
}


function nextProjectReference(kind,date){
 const year=String(date||today()).slice(0,4);
 const prefixes={project:"TBVDC-PRJ-",proposal:"TBVDC-PRP-",workplan:"TBVDC-WPL-",activity:"TBVDC-ACT-",progress:"TBVDC-PRG-",inspection:"TBVDC-INS-",completion:"TBVDC-CMP-"};
 const prefix=(prefixes[kind]||"TBVDC-PRJ-")+year+"-";
 const used=new Set(records.map(r=>r.reference).filter(v=>typeof v==="string"));let n=1,ref="";
 do{ref=prefix+String(n).padStart(3,"0");n++}while(used.has(ref));return ref;
}
function renderProjectFields(){
 const type=$("#projectRecordType").value;
 document.querySelectorAll("[data-project-field]").forEach(el=>{
  el.hidden=el.dataset.projectField!=="all"&&el.dataset.projectField!==(type==="project"?"project":type)&&!(el.dataset.projectField==="child"&&type!=="project");
  if(el.hidden){const control=el.querySelector("input,textarea,select");if(control){if(control.tagName==="SELECT")control.selectedIndex=0;else control.value=""}}
 });
 const link=$("#projectParentReference");
 if(link){link.required=type!=="project";if(type==="project")link.value="";}
 renderProjectReferenceOptions();
}
function renderProjectReferenceOptions(){
 const list=$("#projectReferenceOptions");if(!list)return;
 const projects=records.filter(r=>r.coreRecord?.module==="projects"&&r.coreRecord?.recordType==="project");
 list.innerHTML=projects.map(r=>'<option value="'+escapeHtml(r.reference||"")+'">'+escapeHtml(r.recordTitle||r.template)+'</option>').join("");
}
function saveProjectEntry(status){
 const type=$("#projectRecordType").value,title=$("#projectTitle").value.trim(),date=$("#projectDate").value,preparedBy=$("#projectPreparedBy").value.trim();
 if(!title||!date||!preparedBy){toast("Complete the title, date and recorded-by fields.");return}
 const existing=records.find(r=>r.id===currentProjectRecordId);
 if(existing&&(existing.coreRecord?.module!=="projects"||!["project","project_proposal","project_work_plan","project_activity","project_progress_update","project_site_inspection","project_completion_report"].includes(existing.coreRecord?.recordType))){toast("This is not an editable project workspace record.");return}
 const parentRef=type==="project"?"":$("#projectParentReference").value.trim();
 if(type!=="project"&&!parentRef){toast("Select or enter the parent project reference for this record.");return}
 const parent=parentRef?records.find(r=>r.coreRecord?.module==="projects"&&r.coreRecord?.recordType==="project"&&r.reference===parentRef):null;
 const oldParentRef=existing?.coreRecord?.data?.projectReference||"";
 if(type!=="project"&&!parent&&!(existing&&parentRef===oldParentRef)){toast("The parent project reference was not found. Select an existing project; the previous saved relationship has not been changed.");return}
 if(existing&&existing.coreRecord?.recordType!==({project:"project",proposal:"project_proposal",workplan:"project_work_plan",activity:"project_activity",progress:"project_progress_update",inspection:"project_site_inspection",completion:"project_completion_report"}[type])){toast("The register type cannot be changed while editing.");return}
 const ref=$("#projectReference").value.trim()||nextProjectReference(type,date);
 const data={
  projectReference:type==="project"?ref:parentRef,
  projectName:type==="project"?title:(parent?.recordTitle||""),
  location:$("#projectLocation").value.trim(),
  leadOfficer:$("#projectLead").value.trim()||$("#projectLeadResponsible").value.trim(),
  supportingPartners:$("#projectPartners").value.trim(),
  objective:$("#projectObjective").value.trim()||$("#projectObjectiveProposal").value.trim(),
  scope:$("#projectScope").value.trim()||$("#projectScopeWorkplan").value.trim(),
  startDate:$("#projectStartDate").value,
  targetEndDate:$("#projectTargetEnd").value,
  actualEndDate:$("#projectActualEnd").value,
  activityDate:$("#projectActivityDate").value,
  activityType:$("#projectActivityType").value,
  milestone:$("#projectMilestone").value.trim(),
  workCompleted:$("#projectWorkCompleted").value.trim(),
  progressPercent:$("#projectProgressPercent").value,
  inspectionFindings:$("#projectInspectionFindings").value.trim(),
  correctiveActions:$("#projectCorrectiveActions").value.trim(),
  completionOutcome:$("#projectCompletionOutcome").value.trim(),
  lessonsLearned:$("#projectLessonsLearned").value.trim(),
  nextSteps:$("#projectNextSteps").value.trim(),
  notes:$("#projectNotes").value.trim()
 };
 const recordStatus=status||$("#projectStatus").value,now=new Date().toISOString();
 if(records.some(r=>r.id!==currentProjectRecordId&&r.reference===ref)){toast("That reference number is already in use. Enter a different reference.");return}
 const recordType={project:"project",proposal:"project_proposal",workplan:"project_work_plan",activity:"project_activity",progress:"project_progress_update",inspection:"project_site_inspection",completion:"project_completion_report"}[type];
 const previousCore=existing?.coreRecord||null;
 const relatedIds=type==="project"?[]:parent?[parent.id]:(existing?.coreRecord?.relatedRecordIds||[]);
 const preservedData={...(previousCore?.data||{}),...data,projectReference:type==="project"?ref:parentRef,projectName:type==="project"?title:(parent?.recordTitle||previousCore?.data?.projectName||"")};
 const record={id:currentProjectRecordId||crypto.randomUUID(),role:"Projects & Community Activities workspace",template:{project:"Project register entry",proposal:"Project proposal",workplan:"Project work plan",activity:"Community activity",progress:"Project progress update",inspection:"Project site inspection",completion:"Project completion report"}[type],description:existing?.description||"Dedicated project and community activity record",recordTitle:title,reference:ref,recordDate:date,preparedBy,details:data.objective||data.workCompleted||data.notes||title,actionRequired:data.nextSteps,status:recordStatus,createdAt:existing?.createdAt||now,updatedAt:now,coreRecord:{schemaVersion:previousCore?.schemaVersion||1,vdcCode:previousCore?.vdcCode||"TORRO-BAH",module:"projects",recordType,title,recordDate:date,summary:data.objective||data.milestone||"",details:data.notes||data.workCompleted||data.objective||title,workflowStatus:recordStatus.toLowerCase().replace(/ /g,"_"),preparedBy:{memberId:currentUser?.id||previousCore?.preparedBy?.memberId||null,displayName:preparedBy,role:previousCore?.preparedBy?.role||"Recorded by officer"},responsibleOfficer:data.leadOfficer||null,relatedRecordIds:relatedIds,attachments:previousCore?.attachments||[],classification:previousCore?.classification||"internal",data:preservedData,createdAt:previousCore?.createdAt||existing?.createdAt||now,updatedAt:now,version:(Number(previousCore?.version)||0)+1,history:[...(previousCore?.history||[]),{event:existing?"updated":"created",at:now,actorMemberId:currentUser?.id||null,actorDisplayName:preparedBy,note:existing?"Project record updated locally":"Project record created locally"}]}}
 if(!validateCoreRecordMetadata(record.coreRecord)){toast("Project record validation failed. Nothing was saved.");return}
 const index=records.findIndex(r=>r.id===record.id);if(index>=0)records[index]={...records[index],...record};else records.unshift(record);
 persist();renderRecords();renderProjectRegisters();toast(existing?"Project record updated on this device; its history and links were preserved":status==="Draft"?"Project draft saved on this device":"Project record saved on this device");
 resetProjectForm();
}
let currentProjectRecordId=null;
function resetProjectForm(){
 currentProjectRecordId=null;$("#projectForm").reset();$("#projectDate").value=today();
 $("#projectForm").querySelector("h3").textContent="New project / activity record";
 $("#projectRecordType").disabled=false;$("#cancelProjectEditBtn").hidden=true;renderProjectFields();
}
function editProjectRecord(r){
 const typeMap={project:"project",project_proposal:"proposal",project_work_plan:"workplan",project_activity:"activity",project_progress_update:"progress",project_site_inspection:"inspection",project_completion_report:"completion"};
 const type=typeMap[r.coreRecord?.recordType];
 if(r.coreRecord?.module!=="projects"||!type){toast("This project record type cannot be edited here.");return false}
 const d=r.coreRecord?.data||{};
 currentProjectRecordId=r.id;$("#projectRecordType").value=type;renderProjectFields();
 const values={projectTitle:r.recordTitle||r.coreRecord?.title||"",projectDate:r.recordDate||r.coreRecord?.recordDate||"",projectReference:r.reference||"",projectParentReference:type==="project"?"":(d.projectReference||""),projectLocation:d.location||"",projectLead:d.leadOfficer||"",projectPartners:d.supportingPartners||"",projectObjective:d.objective||"",projectObjectiveProposal:d.objective||"",projectScope:d.scope||"",projectScopeWorkplan:d.scope||"",projectStartDate:d.startDate||"",projectTargetEnd:d.targetEndDate||"",projectActualEnd:d.actualEndDate||"",projectActivityDate:d.activityDate||"",projectActivityType:d.activityType||"Community work",projectMilestone:d.milestone||"",projectWorkCompleted:d.workCompleted||"",projectProgressPercent:d.progressPercent||"",projectInspectionFindings:d.inspectionFindings||"",projectCorrectiveActions:d.correctiveActions||"",projectCompletionOutcome:d.completionOutcome||"",projectLessonsLearned:d.lessonsLearned||"",projectNextSteps:d.nextSteps||"",projectStatus:r.status||"Submitted",projectPreparedBy:r.preparedBy||r.coreRecord?.preparedBy?.displayName||"",projectLeadResponsible:d.leadOfficer||d.responsibleOfficer||"",projectNotes:d.notes||""};
 Object.entries(values).forEach(([id,value])=>{const el=$("#"+id);if(el)el.value=value});
 $("#projectRecordType").disabled=true;$("#projectForm").querySelector("h3").textContent="Edit project / activity record";$("#cancelProjectEditBtn").hidden=false;
 $("#recordDialog").close();switchTab("projects");toast("Project record loaded. Its type and existing project link are protected during editing.");return true;
}
function renderProjectRegisters(){
 const query=($("#projectSearch")?.value||"").trim().toLowerCase();
 const types={project:"project",proposal:"project_proposal",workplan:"project_work_plan",activity:"project_activity",progress:"project_progress_update",inspection:"project_site_inspection",completion:"project_completion_report"};
 Object.entries(types).forEach(([key,recordType])=>{
  const list=$("#projectRegister_"+key);if(!list)return;
  const items=records.filter(r=>r.coreRecord?.module==="projects"&&r.coreRecord?.recordType===recordType&&(!query||[r.recordTitle,r.reference,r.recordDate,r.preparedBy,JSON.stringify(r.coreRecord?.data||{})].join(" ").toLowerCase().includes(query)));
  list.innerHTML=items.length?items.map(r=>'<article class="record-card"><div class="meta"><strong>'+escapeHtml(r.recordTitle||r.template)+'</strong><small>'+escapeHtml(r.recordDate||"No date")+' • '+escapeHtml(r.reference||"No reference")+' • '+escapeHtml(r.status||"")+'</small></div><button type="button" data-project-open="'+escapeHtml(r.id)+'">Open</button></article>').join(""):'<p class="hint">No records yet.</p>';
 });
 renderProjectReferenceOptions();
}
function printProjectRegister(type){
 const labels={project:"Project register",proposal:"Project proposals",workplan:"Project work plans",activity:"Community activities",progress:"Project progress updates",inspection:"Project site inspections",completion:"Project completion reports"};
 const types={project:"project",proposal:"project_proposal",workplan:"project_work_plan",activity:"project_activity",progress:"project_progress_update",inspection:"project_site_inspection",completion:"project_completion_report"};
 const items=records.filter(r=>r.coreRecord?.module==="projects"&&r.coreRecord?.recordType===types[type]).sort((a,b)=>String(a.recordDate||"").localeCompare(String(b.recordDate||"")));
 if(!items.length){toast("There are no records in this register to print.");return}
 const rows=[];items.forEach((r,i)=>{rows.push({label:"Record "+(i+1)+" — "+(r.recordTitle||r.template),value:""});recordPrintRows(r).forEach(x=>rows.push(x))});printRows({title:labels[type],items:rows});
}


function renderAssetFields(){
 const type=$("#assetRecordType").value;
 document.querySelectorAll("[data-asset-field]").forEach(el=>{
  el.hidden=el.dataset.assetField!=="all"&&el.dataset.assetField!==(type==="asset"?"asset":type)&&!(el.dataset.assetField==="child"&&type!=="asset");
  if(el.hidden){const control=el.querySelector("input,textarea,select");if(control){if(control.tagName==="SELECT")control.selectedIndex=0;else control.value=""}}
 });
 const parent=$("#assetParentReference");if(parent){parent.required=type!=="asset";if(type==="asset")parent.value=""}
 renderAssetReferenceOptions();
}
function renderAssetReferenceOptions(){
 const list=$("#assetReferenceOptions");if(!list)return;
 const assets=records.filter(r=>r.coreRecord?.module==="assets"&&r.coreRecord?.recordType==="asset_register_entry"&&r.reference);
 list.innerHTML=assets.map(r=>'<option value="'+escapeHtml(r.reference)+'">'+escapeHtml(r.recordTitle||r.template)+'</option>').join("");
}
function nextAssetReference(kind,date){
 const year=String(date||today()).slice(0,4),prefix="TBVDC-AST-"+year+"-"+kind.toUpperCase()+"-";
 const used=new Set(records.map(r=>r.reference).filter(v=>typeof v==="string"));let n=1,candidate="";
 do{candidate=prefix+String(n).padStart(3,"0");n++}while(used.has(candidate));return candidate;
}
let currentAssetRecordId=null;
function resetAssetForm(){
 currentAssetRecordId=null;$("#assetForm").reset();$("#assetDate").value=today();
 $("#assetForm").querySelector("h3").textContent="New asset / property record";
 $("#assetRecordType").disabled=false;$("#cancelAssetEditBtn").hidden=true;renderAssetFields();
}
function editAssetRecord(r){
 const typeMap={asset_register_entry:"asset",asset_inspection:"inspection",asset_maintenance_record:"maintenance",asset_allocation_record:"allocation",asset_disposal_record:"disposal"};
 const type=typeMap[r.coreRecord?.recordType];
 if(r.coreRecord?.module!=="assets"||!type){toast("This asset record type cannot be edited here.");return false}
 const d=r.coreRecord?.data||{};
 currentAssetRecordId=r.id;$("#assetRecordType").value=type;renderAssetFields();
 const values={assetTitle:r.recordTitle||r.coreRecord?.title||"",assetDate:r.recordDate||r.coreRecord?.recordDate||"",assetReference:r.reference||"",assetParentReference:type==="asset"?"":(d.assetReference||""),assetCategory:d.assetCategory||"Other",assetSource:d.assetSource||"Other / not established",assetOwnership:d.assetOwnership||"Ownership not verified",assetEvidence:d.ownershipEvidence||"",assetLocation:d.location||"",assetCondition:d.condition||"Not inspected",assetCustodian:d.custodian||"",assetAcquiredDate:d.acquiredDate||"",assetSerial:d.serialNumber||"",assetDescription:d.description||"",assetInspectionType:d.inspectionType||"Routine inspection",assetInspector:d.inspector||"",assetInspectionFindings:d.inspectionFindings||"",assetMaintenanceType:d.maintenanceType||"",assetWorkDone:d.workDone||"",assetServiceProvider:d.serviceProvider||"",assetNextService:d.nextServiceDate||"",assetAllocatedTo:d.allocatedTo||"",assetAllocationPurpose:d.allocationPurpose||"",assetReturnDate:d.returnDate||"",assetDisposalMethod:d.disposalMethod||"Other",assetDisposalAuthority:d.disposalAuthority||"",assetDisposalRecipient:d.disposalRecipient||"",assetResponsible:d.responsibleOfficer||"",assetStatus:r.status||"Submitted",assetPreparedBy:r.preparedBy||r.coreRecord?.preparedBy?.displayName||"",assetNotes:d.notes||""};
 Object.entries(values).forEach(([id,value])=>{const el=$("#"+id);if(el)el.value=value});
 $("#assetRecordType").disabled=true;$("#assetForm").querySelector("h3").textContent="Edit asset / property record";$("#cancelAssetEditBtn").hidden=false;
 $("#recordDialog").close();switchTab("assets");toast("Asset record loaded. Its type and existing asset link are protected during editing.");return true;
}
function saveAssetEntry(status){
 const type=$("#assetRecordType").value,title=$("#assetTitle").value.trim(),date=$("#assetDate").value,preparedBy=$("#assetPreparedBy").value.trim();
 if(!title||!date||!preparedBy){toast("Complete the title, date and recorded-by fields.");return}
 const existing=records.find(r=>r.id===currentAssetRecordId);
 if(existing&&(existing.coreRecord?.module!=="assets"||!["asset_register_entry","asset_inspection","asset_maintenance_record","asset_allocation_record","asset_disposal_record"].includes(existing.coreRecord?.recordType))){toast("This is not an editable asset workspace record.");return}
 const parentRef=type==="asset"?"":$("#assetParentReference").value.trim();
 if(type!=="asset"&&!parentRef){toast("Select or enter the master asset reference for this record.");return}
 const parent=parentRef?records.find(r=>r.coreRecord?.module==="assets"&&r.coreRecord?.recordType==="asset_register_entry"&&r.reference===parentRef):null;
 const oldParentRef=existing?.coreRecord?.data?.assetReference||"";
 if(type!=="asset"&&!parent&&!(existing&&parentRef===oldParentRef)){toast("The master asset reference was not found. Select an existing asset; the previous saved relationship has not been changed.");return}
 const typeMap={asset:"asset_register_entry",inspection:"asset_inspection",maintenance:"asset_maintenance_record",allocation:"asset_allocation_record",disposal:"asset_disposal_record"};
 if(existing&&existing.coreRecord?.recordType!==typeMap[type]){toast("The register type cannot be changed while editing.");return}
 const kind={asset:"REG",inspection:"INS",maintenance:"MNT",allocation:"ALC",disposal:"DSP"}[type];
 const ref=$("#assetReference").value.trim()||nextAssetReference(kind,date);
 if(records.some(r=>r.id!==currentAssetRecordId&&r.reference===ref)){toast("That reference is already in use. Enter a unique reference.");return}
 const data={
  assetReference:type==="asset"?ref:parentRef,
  assetCategory:$("#assetCategory").value,assetSource:$("#assetSource").value,assetOwnership:$("#assetOwnership").value,
  ownershipEvidence:$("#assetEvidence").value.trim(),location:$("#assetLocation").value.trim(),condition:$("#assetCondition").value,
  custodian:$("#assetCustodian").value.trim(),acquiredDate:$("#assetAcquiredDate").value,serialNumber:$("#assetSerial").value.trim(),
  description:$("#assetDescription").value.trim(),inspectionType:$("#assetInspectionType").value,inspector:$("#assetInspector").value.trim(),
  inspectionFindings:$("#assetInspectionFindings").value.trim(),maintenanceType:$("#assetMaintenanceType").value.trim(),
  workDone:$("#assetWorkDone").value.trim(),serviceProvider:$("#assetServiceProvider").value.trim(),nextServiceDate:$("#assetNextService").value,
  allocatedTo:$("#assetAllocatedTo").value.trim(),allocationPurpose:$("#assetAllocationPurpose").value.trim(),returnDate:$("#assetReturnDate").value,
  disposalMethod:$("#assetDisposalMethod").value,disposalAuthority:$("#assetDisposalAuthority").value.trim(),
  disposalRecipient:$("#assetDisposalRecipient").value.trim(),responsibleOfficer:$("#assetResponsible").value.trim(),
  notes:$("#assetNotes").value.trim()
 };
 const previousCore=existing?.coreRecord||null,now=new Date().toISOString();
 const relatedIds=type==="asset"?[]:parent?[parent.id]:(previousCore?.relatedRecordIds||[]);
 const preservedData={...(previousCore?.data||{}),...data,assetReference:type==="asset"?ref:parentRef};
 const record={id:currentAssetRecordId||crypto.randomUUID(),role:"Asset Register",template:{asset:"Asset register entry",inspection:"Asset inspection",maintenance:"Asset maintenance",allocation:"Asset allocation / custody",disposal:"Asset disposal / transfer"}[type],description:existing?.description||"Asset and village property record",recordTitle:title,reference:ref,recordDate:date,preparedBy,details:data.description||data.notes||data.inspectionFindings||data.workDone||"",status:status||$("#assetStatus").value,createdAt:existing?.createdAt||now,updatedAt:now,coreRecord:{
  schemaVersion:previousCore?.schemaVersion||1,vdcCode:previousCore?.vdcCode||"TORRO-BAH",module:"assets",recordType:{asset:"asset_register_entry",inspection:"asset_inspection",maintenance:"asset_maintenance_record",allocation:"asset_allocation_record",disposal:"asset_disposal_record"}[type],
  title,recordDate:date,summary:previousCore?.summary||"",details:data.description||data.notes||data.inspectionFindings||data.workDone||"",workflowStatus:String(status||$("#assetStatus").value).toLowerCase().replace(/ /g,"_"),
  preparedBy:{memberId:currentUser?.id||previousCore?.preparedBy?.memberId||null,displayName:preparedBy,role:previousCore?.preparedBy?.role||"Asset Register"},responsibleOfficer:data.responsibleOfficer||data.custodian||null,
  relatedRecordIds:relatedIds,attachments:previousCore?.attachments||[],classification:previousCore?.classification||"internal",data:preservedData,
  createdAt:previousCore?.createdAt||existing?.createdAt||now,updatedAt:now,version:(Number(previousCore?.version)||0)+1,
  history:[...(previousCore?.history||[]),{event:existing?"updated":"created",at:now,actorMemberId:currentUser?.id||null,actorDisplayName:preparedBy,note:existing?"Asset record updated locally":"Asset record created locally"}]
 }};
 if(!validateCoreRecordMetadata(record.coreRecord)){toast("Asset record validation failed. Nothing was saved.");return}
 const index=records.findIndex(r=>r.id===record.id);if(index>=0)records[index]={...records[index],...record};else records.unshift(record);
 persist();renderRecords();renderAssetRegisters();toast(existing?"Asset record updated on this device; its history and links were preserved":record.status==="Draft"?"Asset draft saved on this device":"Asset record saved on this device");
 resetAssetForm();
}
function renderAssetRegisters(){
 const query=($("#assetSearch")?.value||"").trim().toLowerCase();
 const types={asset:"asset_register_entry",inspection:"asset_inspection",maintenance:"asset_maintenance_record",allocation:"asset_allocation_record",disposal:"asset_disposal_record"};
 Object.entries(types).forEach(([key,recordType])=>{
  const list=$("#assetRegister_"+key);if(!list)return;
  const items=records.filter(r=>r.coreRecord?.module==="assets"&&r.coreRecord?.recordType===recordType&&(!query||[r.recordTitle,r.reference,r.recordDate,r.preparedBy,JSON.stringify(r.coreRecord?.data||{})].join(" ").toLowerCase().includes(query)));
  list.innerHTML=items.length?items.map(r=>'<article class="record-card"><div class="meta"><strong>'+escapeHtml(r.recordTitle||r.template)+'</strong><small>'+escapeHtml(r.recordDate||"No date")+' • '+escapeHtml(r.reference||"No reference")+' • '+escapeHtml(r.status||"")+'</small></div><button type="button" data-asset-open="'+escapeHtml(r.id)+'">Open</button></article>').join(""):'<p class="hint">No records yet.</p>';
 });
 renderAssetReferenceOptions();
}
function printAssetRegister(type){
 const labels={asset:"Asset and property register",inspection:"Asset inspections",maintenance:"Asset maintenance history",allocation:"Asset allocation and custody register",disposal:"Asset disposal and transfer history"};
 const types={asset:"asset_register_entry",inspection:"asset_inspection",maintenance:"asset_maintenance_record",allocation:"asset_allocation_record",disposal:"asset_disposal_record"};
 const items=records.filter(r=>r.coreRecord?.module==="assets"&&r.coreRecord?.recordType===types[type]).sort((x,y)=>String(x.recordDate||"").localeCompare(String(y.recordDate||"")));
 if(!items.length){toast("There are no records in this register to print.");return}
 const rows=[];items.forEach((r,i)=>{rows.push({label:"Record "+(i+1)+" — "+(r.recordTitle||r.template),value:""});recordPrintRows(r).forEach(x=>rows.push(x))});printRows({title:labels[type],items:rows});
}


function renderStakeholderFields(){
 const type=$("#stakeholderRecordType").value;
 document.querySelectorAll("[data-stakeholder-field]").forEach(el=>{
  el.hidden=el.dataset.stakeholderField!=="all"&&el.dataset.stakeholderField!==(type==="stakeholder"?"stakeholder":type)&&!(el.dataset.stakeholderField==="child"&&type!=="stakeholder");
  if(el.hidden){const control=el.querySelector("input,textarea,select");if(control){if(control.tagName==="SELECT")control.selectedIndex=0;else control.value=""}}
 });
 const parent=$("#stakeholderParentReference");if(parent){parent.required=type==="engagement"||type==="followup";if(type==="stakeholder")parent.value=""}
 const action=$("#followupAction");if(action)action.required=type==="followup";
 renderStakeholderReferenceOptions();
}
function renderStakeholderReferenceOptions(){
 const list=$("#stakeholderReferenceOptions");if(!list)return;
 const items=records.filter(r=>r.coreRecord?.module==="stakeholders"&&r.coreRecord?.recordType==="stakeholder_directory_entry"&&r.reference);
 list.innerHTML=items.map(r=>'<option value="'+escapeHtml(r.reference)+'">'+escapeHtml(r.recordTitle||r.template)+'</option>').join("");
}
function nextStakeholderReference(kind,date){
 const year=String(date||today()).slice(0,4),prefix="TBVDC-"+kind.toUpperCase()+"-"+year+"-";
 const used=new Set(records.map(r=>r.reference).filter(v=>typeof v==="string"));let n=1,candidate="";
 do{candidate=prefix+String(n).padStart(3,"0");n++}while(used.has(candidate));return candidate;
}
let currentStakeholderRecordId=null;

function saveStakeholderEntry(status){
 const type=$("#stakeholderRecordType").value,title=$("#stakeholderTitle").value.trim(),date=$("#stakeholderDate").value,preparedBy=$("#stakeholderPreparedBy").value.trim(),existing=records.find(r=>r.id===currentStakeholderRecordId);
 const tm={stakeholder:"stakeholder_directory_entry",visitor:"visitor_log_entry",engagement:"stakeholder_engagement_record",followup:"stakeholder_followup_action"},templatesMap={stakeholder:"Stakeholder directory entry",visitor:"Visitor log entry",engagement:"Stakeholder engagement / consultation",followup:"Stakeholder follow-up action"};
 if(!title||!date||!preparedBy){toast("Complete the title, date and recorded-by fields.");return}
 if(existing&&(existing.coreRecord?.module!=="stakeholders"||existing.coreRecord?.recordType!==tm[type])){toast("The register type cannot be changed while editing.");return}
 if(type==="followup"&&!$("#followupAction").value.trim()){toast("Describe the follow-up action before saving.");return}
 const parentRef=type==="stakeholder"?"":$("#stakeholderParentReference").value.trim(),required=type==="engagement"||type==="followup";
 if(required&&!parentRef){toast("Select the related stakeholder reference for this record.");return}
 const parent=parentRef?records.find(r=>r.coreRecord?.module==="stakeholders"&&r.coreRecord?.recordType==="stakeholder_directory_entry"&&r.reference===parentRef):null,oldRef=existing?.coreRecord?.data?.stakeholderReference||"";
 if(parentRef&&!parent&&!(existing&&parentRef===oldRef)){toast("The stakeholder reference was not found. The saved relationship has not been changed.");return}
 const kind={stakeholder:"STK",visitor:"VST",engagement:"ENG",followup:"FUP"}[type],ref=$("#stakeholderReference").value.trim()||existing?.reference||nextStakeholderReference(kind,date);
 if(records.some(r=>r.id!==existing?.id&&r.reference===ref)){toast("That reference is already in use. Enter a unique reference.");return}
 const data={stakeholderReference:type==="stakeholder"?ref:parentRef,category:$("#stakeholderCategory").value,contactName:$("#stakeholderContactName").value.trim(),contactRole:$("#stakeholderRole").value.trim(),organisation:$("#stakeholderOrganisation").value.trim(),phone:$("#stakeholderPhone").value.trim(),email:$("#stakeholderEmail").value.trim(),address:$("#stakeholderAddress").value.trim(),interest:$("#stakeholderInterest").value.trim(),visitorName:$("#visitorName").value.trim(),visitorOrganisation:$("#visitorOrganisation").value.trim(),visitorPurpose:$("#visitorPurpose").value.trim(),visitorHost:$("#visitorHost").value.trim(),arrivalTime:$("#visitorCheckIn").value,departureTime:$("#visitorCheckOut").value,engagementType:$("#engagementType").value,venue:$("#engagementVenue").value.trim(),participants:$("#engagementParticipants").value.trim(),purpose:$("#engagementPurpose").value.trim(),outcome:$("#engagementOutcome").value.trim(),commitments:$("#engagementCommitments").value.trim(),followupAction:$("#followupAction").value.trim(),followupOwner:$("#followupOwner").value.trim(),dueDate:$("#followupDueDate").value,followupStatus:$("#followupStatus").value,followupOutcome:$("#followupOutcome").value.trim(),responsibleOfficer:$("#stakeholderResponsible").value.trim(),notes:$("#stakeholderNotes").value.trim()};
 const summary={stakeholder:data.organisation||data.interest,visitor:data.visitorPurpose,engagement:data.outcome||data.purpose,followup:data.followupAction}[type]||"",now=new Date().toISOString(),previous=existing?.coreRecord||null,st=status||$("#stakeholderStatus").value;
 const related=type==="stakeholder"?[]:parent?[parent.id]:(existing&&parentRef===oldRef?(previous?.relatedRecordIds||[]):[]);
 const record={...(existing||{}),id:existing?.id||crypto.randomUUID(),role:"Stakeholders",template:templatesMap[type],recordTitle:title,reference:ref,recordDate:date,preparedBy,details:summary,status:st,createdAt:existing?.createdAt||now,updatedAt:now,coreRecord:{...(previous||{}),schemaVersion:previous?.schemaVersion||1,vdcCode:previous?.vdcCode||"TORRO-BAH",module:"stakeholders",recordType:tm[type],title,recordDate:date,summary,details:summary,workflowStatus:String(st).toLowerCase().replace(/ /g,"_"),preparedBy:{memberId:currentUser?.id||previous?.preparedBy?.memberId||null,displayName:preparedBy,role:previous?.preparedBy?.role||"Stakeholders"},responsibleOfficer:data.responsibleOfficer||data.followupOwner||null,relatedRecordIds:related,attachments:previous?.attachments||[],classification:previous?.classification||"internal",data:{...(previous?.data||{}),...data},createdAt:previous?.createdAt||existing?.createdAt||now,updatedAt:now,version:(Number(previous?.version)||0)+1,history:[...(previous?.history||[]),{event:existing?"updated":"created",at:now,actorMemberId:currentUser?.id||null,actorDisplayName:preparedBy,note:"Visitor / stakeholder record saved locally"}]}};
 if(!validateCoreRecordMetadata(record.coreRecord)){toast("Record validation failed. Nothing was saved.");return}
 const idx=records.findIndex(r=>r.id===record.id);if(idx>=0)records[idx]=record;else records.unshift(record);
 persist();renderRecords();renderStakeholderRegisters();toast(existing?"Record updated; history and linked stakeholder preserved":st==="Draft"?"Draft saved on this device":"Record saved on this device");resetStakeholderForm();
}
function editStakeholderRecord(r){
 const map={stakeholder_directory_entry:"stakeholder",visitor_log_entry:"visitor",stakeholder_engagement_record:"engagement",stakeholder_followup_action:"followup"},type=map[r.coreRecord?.recordType];
 if(r.coreRecord?.module!=="stakeholders"||!type){toast("This is not an editable visitor / stakeholder record.");return false}
 const d=r.coreRecord?.data||{};currentStakeholderRecordId=r.id;$("#stakeholderRecordType").value=type;renderStakeholderFields();
 const v={stakeholderTitle:r.recordTitle||r.coreRecord?.title||"",stakeholderDate:r.recordDate||"",stakeholderReference:r.reference||"",stakeholderParentReference:type==="stakeholder"?"":(d.stakeholderReference||""),stakeholderCategory:d.category||"Other",stakeholderContactName:d.contactName||"",stakeholderRole:d.contactRole||"",stakeholderOrganisation:d.organisation||"",stakeholderPhone:d.phone||"",stakeholderEmail:d.email||"",stakeholderAddress:d.address||"",stakeholderInterest:d.interest||"",visitorName:d.visitorName||"",visitorOrganisation:d.visitorOrganisation||"",visitorPurpose:d.visitorPurpose||"",visitorHost:d.visitorHost||"",visitorCheckIn:d.arrivalTime||"",visitorCheckOut:d.departureTime||"",engagementType:d.engagementType||"Consultation",engagementVenue:d.venue||"",engagementParticipants:d.participants||"",engagementPurpose:d.purpose||"",engagementOutcome:d.outcome||"",engagementCommitments:d.commitments||"",followupAction:d.followupAction||"",followupOwner:d.followupOwner||"",followupDueDate:d.dueDate||"",followupStatus:d.followupStatus||"Not started",followupOutcome:d.followupOutcome||"",stakeholderResponsible:d.responsibleOfficer||"",stakeholderStatus:r.status||"Submitted",stakeholderPreparedBy:r.preparedBy||r.coreRecord?.preparedBy?.displayName||"",stakeholderNotes:d.notes||""};
 Object.entries(v).forEach(([id,value])=>{const el=$("#"+id);if(el)el.value=value});
 $("#stakeholderRecordType").disabled=true;$("#stakeholderForm").querySelector("h3").textContent="Edit visitor / stakeholder record";$("#cancelStakeholderEditBtn").hidden=false;$("#recordDialog").close();switchTab("stakeholders");toast("Record loaded. Its type, history, attachments and saved stakeholder link are protected.");return true;
}
function resetStakeholderForm(){currentStakeholderRecordId=null;$("#stakeholderForm").reset();$("#stakeholderRecordType").disabled=false;$("#stakeholderDate").value=today();$("#stakeholderForm").querySelector("h3").textContent="New visitor / stakeholder record";$("#cancelStakeholderEditBtn").hidden=true;renderStakeholderFields()}

function renderStakeholderRegisters(){
 const query=($("#stakeholderSearch")?.value||"").trim().toLowerCase();
 const types={stakeholder:"stakeholder_directory_entry",visitor:"visitor_log_entry",engagement:"stakeholder_engagement_record",followup:"stakeholder_followup_action"};
 Object.entries(types).forEach(([key,recordType])=>{
  const list=$("#stakeholderRegister_"+key);if(!list)return;
  const items=records.filter(r=>r.coreRecord?.module==="stakeholders"&&r.coreRecord?.recordType===recordType&&(!query||[r.recordTitle,r.reference,r.recordDate,r.preparedBy,JSON.stringify(r.coreRecord?.data||{})].join(" ").toLowerCase().includes(query)));
  list.innerHTML=items.length?items.map(r=>'<article class="record-card"><div class="meta"><strong>'+escapeHtml(r.recordTitle||r.template)+'</strong><small>'+escapeHtml(r.recordDate||"No date")+' • '+escapeHtml(r.reference||"No reference")+' • '+escapeHtml(r.status||"")+'</small></div><button type="button" data-stakeholder-open="'+escapeHtml(r.id)+'">Open</button></article>').join(""):'<p class="hint">No records yet.</p>';
 });
 renderStakeholderReferenceOptions();
}
function printStakeholderRegister(type){
 const labels={stakeholder:"Stakeholder directory",visitor:"Visitor log",engagement:"Stakeholder engagements and consultations",followup:"Stakeholder follow-up actions"};
 const types={stakeholder:"stakeholder_directory_entry",visitor:"visitor_log_entry",engagement:"stakeholder_engagement_record",followup:"stakeholder_followup_action"};
 const items=records.filter(r=>r.coreRecord?.module==="stakeholders"&&r.coreRecord?.recordType===types[type]).sort((x,y)=>String(x.recordDate||"").localeCompare(String(y.recordDate||"")));
 if(!items.length){toast("There are no records in this register to print.");return}
 const rows=[];items.forEach((r,i)=>{rows.push({label:"Record "+(i+1)+" — "+(r.recordTitle||r.template),value:""});recordPrintRows(r).forEach(x=>rows.push(x))});printRows({title:labels[type],items:rows});
}





let currentEnterpriseRecordId=null;
function resetEnterpriseForm(){currentEnterpriseRecordId=null;$("#enterpriseForm").reset();$("#enterpriseDate").value=today();$("#enterpriseRecordType").disabled=false;$("#enterpriseForm").querySelector("h3").textContent="New income-generating record";$("#cancelEnterpriseEditBtn").hidden=true;renderEnterpriseFields()}
function renderEnterpriseFields(){const t=$("#enterpriseRecordType").value;document.querySelectorAll("[data-enterprise-field]").forEach(e=>{e.hidden=e.dataset.enterpriseField!=="all"&&e.dataset.enterpriseField!==(t==="income_asset"?"master":t==="income_activity"?"master":t)&&!(e.dataset.enterpriseField==="child"&&t==="performance");if(e.hidden){const c=e.querySelector("input,textarea,select");if(c)c.value=""}});const p=$("#enterpriseParentReference");p.required=t==="performance";if(t!=="performance")p.value="";renderEnterpriseRefs()}
function renderEnterpriseRefs(){const l=$("#enterpriseReferenceOptions");if(!l)return;l.innerHTML=records.filter(r=>r.coreRecord?.module==="enterprise"&&["income_generating_asset","income_generating_activity"].includes(r.coreRecord?.recordType)).map(r=>'<option value="'+escapeHtml(r.reference||"")+'">'+escapeHtml(r.recordTitle||r.template)+'</option>').join("")}
function nextEnterpriseRef(t,d){const y=String(d||today()).slice(0,4),p="TBVDC-"+({income_asset:"IGA",income_activity:"IACT",performance:"IPR"}[t]||"IGA")+"-"+y+"-",used=new Set(records.map(r=>r.reference));let n=1,x;do{x=p+String(n++).padStart(3,"0")}while(used.has(x));return x}
function saveEnterpriseEntry(status){
 const t=$("#enterpriseRecordType").value,title=$("#enterpriseTitle").value.trim(),date=$("#enterpriseDate").value,by=$("#enterprisePreparedBy").value.trim(),existing=records.find(r=>r.id===currentEnterpriseRecordId);
 if(!title||!date||!by){toast("Complete the title, date and recorded-by fields.");return}
 const tm={income_asset:"income_generating_asset",income_activity:"income_generating_activity",performance:"income_performance_update"};
 if(existing&&(existing.coreRecord?.module!=="enterprise"||existing.coreRecord?.recordType!==tm[t])){toast("The record type cannot be changed while editing.");return}
 const parentRef=t==="performance"?$("#enterpriseParentReference").value.trim():"";
 if(t==="performance"&&!parentRef){toast("Select the asset or activity being reviewed.");return}
 const parent=parentRef?records.find(r=>r.coreRecord?.module==="enterprise"&&["income_generating_asset","income_generating_activity"].includes(r.coreRecord?.recordType)&&r.reference===parentRef):null;
 const oldRef=existing?.coreRecord?.data?.linkedReference||"";
 if(t==="performance"&&!parent&&!(existing&&parentRef===oldRef)){toast("The related asset/activity reference was not found. No changes were saved.");return}
 const ref=$("#enterpriseReference").value.trim()||existing?.reference||nextEnterpriseRef(t,date);
 if(records.some(r=>r.id!==existing?.id&&r.reference===ref)){toast("That reference is already in use.");return}
 const d={category:$("#enterpriseCategory").value,location:$("#enterpriseLocation").value.trim(),ownershipOrControl:$("#enterpriseOwnership").value.trim(),operator:$("#enterpriseOperator").value.trim(),purpose:$("#enterprisePurpose").value.trim(),startDate:$("#enterpriseStartDate").value,operatingStatus:$("#enterpriseOperatingStatus").value,productiveUse:$("#enterpriseUse").value.trim(),maintenanceNeeds:$("#enterpriseMaintenance").value.trim(),period:$("#enterprisePeriod").value.trim(),outputs:$("#enterpriseOutputs").value.trim(),challenges:$("#enterpriseChallenges").value.trim(),nextSteps:$("#enterpriseNextSteps").value.trim(),incomeRecordReference:$("#enterpriseIncomeRef").value.trim(),expenseRecordReference:$("#enterpriseExpenseRef").value.trim(),financeReference:$("#enterpriseFinanceRef").value.trim(),responsibleOfficer:$("#enterpriseResponsible").value.trim(),notes:$("#enterpriseNotes").value.trim(),linkedReference:parentRef};
 const now=new Date().toISOString(),previous=existing?.coreRecord||null,st=status||$("#enterpriseStatus").value,summary=t==="performance"?(d.outputs||d.challenges||title):(d.purpose||d.productiveUse||title);
 const r={...(existing||{}),id:existing?.id||crypto.randomUUID(),role:"Income-generating assets & activities",template:{income_asset:"Income-generating asset",income_activity:"Income-generating activity",performance:"Income-generating performance review"}[t],description:"Productive VDC resource record",recordTitle:title,reference:ref,recordDate:date,preparedBy:by,details:summary,status:st,createdAt:existing?.createdAt||now,updatedAt:now,coreRecord:{schemaVersion:1,vdcCode:"TORRO-BAH",module:"enterprise",recordType:tm[t],title,recordDate:date,summary,details:summary,workflowStatus:st.toLowerCase().replace(/ /g,"_"),preparedBy:{memberId:currentUser?.id||previous?.preparedBy?.memberId||null,displayName:by,role:"Recorded by officer"},responsibleOfficer:d.responsibleOfficer||d.operator||null,relatedRecordIds:t==="performance"?(parent?[parent.id]:(previous?.relatedRecordIds||[])):[],attachments:previous?.attachments||[],classification:previous?.classification||"internal",data:{...(previous?.data||{}),...d},createdAt:previous?.createdAt||existing?.createdAt||now,updatedAt:now,version:(Number(previous?.version)||0)+1,history:[...(previous?.history||[]),{event:existing?"updated":"created",at:now,actorMemberId:currentUser?.id||null,actorDisplayName:by,note:"Income-generating register entry saved locally"}]}};
 if(!validateCoreRecordMetadata(r.coreRecord)){toast("Record validation failed. Nothing was saved.");return}
 const i=records.findIndex(x=>x.id===r.id);if(i>=0)records[i]=r;else records.unshift(r);
 persist();renderRecords();renderEnterpriseRegisters();toast(existing?"Record updated; history and links preserved":st==="Draft"?"Draft saved on this device":"Record saved on this device");resetEnterpriseForm()
}
function editEnterpriseRecord(r){const map={income_generating_asset:"income_asset",income_generating_activity:"income_activity",income_performance_update:"performance"};const t=map[r.coreRecord?.recordType];if(r.coreRecord?.module!=="enterprise"||!t){toast("This record cannot be edited here.");return false}const d=r.coreRecord?.data||{};currentEnterpriseRecordId=r.id;$("#enterpriseRecordType").value=t;renderEnterpriseFields();const v={enterpriseTitle:r.recordTitle||"",enterpriseDate:r.recordDate||"",enterpriseReference:r.reference||"",enterpriseParentReference:d.linkedReference||"",enterpriseCategory:d.category||"Other",enterpriseLocation:d.location||"",enterpriseOwnership:d.ownershipOrControl||"",enterpriseOperator:d.operator||"",enterprisePurpose:d.purpose||"",enterpriseStartDate:d.startDate||"",enterpriseOperatingStatus:d.operatingStatus||"Operating",enterpriseUse:d.productiveUse||"",enterpriseMaintenance:d.maintenanceNeeds||"",enterprisePeriod:d.period||"",enterpriseOutputs:d.outputs||"",enterpriseChallenges:d.challenges||"",enterpriseNextSteps:d.nextSteps||"",enterpriseIncomeRef:d.incomeRecordReference||"",enterpriseExpenseRef:d.expenseRecordReference||"",enterpriseFinanceRef:d.financeReference||"",enterpriseResponsible:d.responsibleOfficer||"",enterpriseNotes:d.notes||"",enterpriseStatus:r.status||"Submitted",enterprisePreparedBy:r.preparedBy||""};Object.entries(v).forEach(([k,x])=>{const e=$("#"+k);if(e)e.value=x});$("#enterpriseRecordType").disabled=true;$("#enterpriseForm").querySelector("h3").textContent="Edit income-generating record";$("#cancelEnterpriseEditBtn").hidden=false;$("#recordDialog").close();switchTab("enterprise");return true}
function renderEnterpriseRegisters(){const q=($("#enterpriseSearch")?.value||"").toLowerCase();const types={asset:"income_generating_asset",activity:"income_generating_activity",performance:"income_performance_update"};Object.entries(types).forEach(([k,t])=>{const l=$("#enterpriseRegister_"+k);if(!l)return;const a=records.filter(r=>r.coreRecord?.module==="enterprise"&&r.coreRecord?.recordType===t&&(!q||[r.recordTitle,r.reference,JSON.stringify(r.coreRecord?.data||{})].join(" ").toLowerCase().includes(q)));l.innerHTML=a.length?a.map(r=>'<article class="record-card"><div class="meta"><strong>'+escapeHtml(r.recordTitle||r.template)+'</strong><small>'+escapeHtml(r.recordDate||"No date")+' • '+escapeHtml(r.reference||"")+' • '+escapeHtml(r.status||"")+'</small></div><button type="button" data-enterprise-open="'+escapeHtml(r.id)+'">Open</button></article>').join(""):'<p class="hint">No records yet.</p>'});renderEnterpriseRefs()}
function printEnterpriseRegister(k){const m={asset:["Income-generating asset register","income_generating_asset"],activity:["Income-generating activity register","income_generating_activity"],performance:["Income-generating performance reviews","income_performance_update"]}[k];const a=records.filter(r=>r.coreRecord?.module==="enterprise"&&r.coreRecord?.recordType===m[1]);if(!a.length){toast("No entries to print.");return}const rows=[];a.forEach((r,i)=>{rows.push({label:"Entry "+(i+1)+" — "+r.recordTitle,value:""});recordPrintRows(r).forEach(x=>rows.push(x))});printRows({title:m[0],items:rows})}

const REPORTABLE_MODULES = new Set(["membership","governance","correspondence","projects","assets","stakeholders","enterprise"]);
const REPORT_MODULE_LABELS = {membership:"Membership & officers",governance:"Meetings & governance",correspondence:"Correspondence & documents",projects:"Projects & activities",assets:"Assets & property",stakeholders:"Visitors & stakeholders",enterprise:"Income-generating assets & activities"};
function getReportRecords(){
 const from=$("#reportFrom")?.value||"",to=$("#reportTo")?.value||"",module=$("#reportModule")?.value||"all",status=$("#reportStatus")?.value||"all";
 return records.filter(r=>{
  const meta=r.coreRecord;
  if(!meta||!REPORTABLE_MODULES.has(meta.module))return false;
  const classification=String(meta.classification||"").toLowerCase();
  if(classification==="confidential"||classification==="financial"||meta.module==="finance")return false;
  const date=String(meta.recordDate||r.recordDate||"");
  if(from&&(!date||date<from))return false;
  if(to&&(!date||date>to))return false;
  if(module!=="all"&&meta.module!==module)return false;
  const currentStatus=String(r.status||meta.workflowStatus||"").toLowerCase().replace(/_/g," ");
  if(status!=="all"&&currentStatus!==status)return false;
  return true;
 }).sort((x,y)=>String(x.coreRecord?.recordDate||"").localeCompare(String(y.coreRecord?.recordDate||"")));
}
function renderReports(){
 const list=$("#reportResults");if(!list)return;
 const items=getReportRecords();
 const byModule={},byStatus={};
 items.forEach(r=>{
  const m=r.coreRecord.module,s=String(r.status||r.coreRecord.workflowStatus||"Not stated").replace(/_/g," ");
  byModule[m]=(byModule[m]||0)+1;byStatus[s]=(byStatus[s]||0)+1;
 });
 $("#reportTotal").textContent=String(items.length);
 $("#reportModules").textContent=String(Object.keys(byModule).length);
 $("#reportStatuses").textContent=String(Object.keys(byStatus).length);
 const range=[$("#reportFrom").value||"Start not set",$("#reportTo").value||"End not set"].join(" to ");
 $("#reportRangeLabel").textContent=range;
 const moduleRows=Object.entries(REPORT_MODULE_LABELS).filter(([key])=>byModule[key]).map(([key,label])=>'<div class="report-summary-row"><span>'+escapeHtml(label)+'</span><strong>'+byModule[key]+'</strong></div>').join("");
 const statusRows=Object.entries(byStatus).sort((x,y)=>x[0].localeCompare(y[0])).map(([label,count])=>'<div class="report-summary-row"><span>'+escapeHtml(label)+'</span><strong>'+count+'</strong></div>').join("");
 $("#reportModuleBreakdown").innerHTML=moduleRows||'<p class="hint">No matching records.</p>';
 $("#reportStatusBreakdown").innerHTML=statusRows||'<p class="hint">No matching records.</p>';
 list.innerHTML=items.length?items.map(r=>'<article class="record-card"><div class="meta"><strong>'+escapeHtml(r.coreRecord.title||r.recordTitle||r.template||"Untitled record")+'</strong><small>'+escapeHtml(REPORT_MODULE_LABELS[r.coreRecord.module]||r.coreRecord.module)+' • '+escapeHtml(r.coreRecord.recordDate||"No date")+' • '+escapeHtml(r.reference||"No reference")+' • '+escapeHtml(r.status||r.coreRecord.workflowStatus||"Status not stated")+'</small></div><button type="button" data-report-open="'+escapeHtml(r.id)+'">Open</button></article>').join(""):'<p class="hint">No reportable records match these filters. Records without the standard record metadata are not counted.</p>';
}
function printReports(){
 const items=getReportRecords();if(!items.length){toast("There are no matching reportable records to print.");return}
 const rows=[
  {label:"Reporting period",value:($("#reportFrom").value||"Not set")+" to "+($("#reportTo").value||"Not set")},
  {label:"Report area",value:$("#reportModule").selectedOptions[0]?.textContent||"All reportable areas"},
  {label:"Status filter",value:$("#reportStatus").selectedOptions[0]?.textContent||"All statuses"},
  {label:"Records included",value:String(items.length)},
  {label:"Confidentiality boundary",value:"Financial and confidential records are excluded from this general report."}
 ];
 const modules={},statuses={};
 items.forEach(r=>{const m=r.coreRecord.module,s=String(r.status||r.coreRecord.workflowStatus||"Not stated").replace(/_/g," ");modules[m]=(modules[m]||0)+1;statuses[s]=(statuses[s]||0)+1});
 Object.entries(REPORT_MODULE_LABELS).forEach(([key,label])=>{if(modules[key])rows.push({label:"Module — "+label,value:String(modules[key])})});
 Object.entries(statuses).sort((x,y)=>x[0].localeCompare(y[0])).forEach(([label,count])=>rows.push({label:"Status — "+label,value:String(count)}));
 items.forEach((r,i)=>rows.push({label:"Record "+(i+1)+" — "+(r.coreRecord.title||r.recordTitle||r.template||"Untitled"),value:[r.coreRecord.recordDate||"No date",REPORT_MODULE_LABELS[r.coreRecord.module],r.reference||"No reference",r.status||r.coreRecord.workflowStatus||"Status not stated"].filter(Boolean).join(" • ")}));
 printRows({title:"VDC Record Summary Report",items:rows});
}

function switchTab(tab){
 document.querySelectorAll(".tab").forEach(b=>b.classList.toggle("active",b.dataset.tab===tab));
 document.querySelectorAll(".panel").forEach(p=>p.classList.toggle("active",p.id===tab));
 if(tab==="reports")renderReports();
}
document.querySelectorAll("[data-go]").forEach(b=>b.addEventListener("click",()=>document.querySelector(`.tab[data-tab="${b.dataset.go}"]`)?.click()));
$("#roleSelect").addEventListener("change",populateTemplates);
$("#templateSelect").addEventListener("change",renderFields);
$("#recordForm").addEventListener("submit",e=>{e.preventDefault();save("Submitted")});
$("#saveDraftBtn").addEventListener("click",()=>save("Draft"));
document.querySelectorAll(".tab").forEach(b=>b.addEventListener("click",()=>switchTab(b.dataset.tab)));
$("#searchRecords").addEventListener("input",renderRecords);
["#reportFrom","#reportTo","#reportModule","#reportStatus"].forEach(selector=>$(selector).addEventListener("change",renderReports));
$("#reports").addEventListener("click",e=>{const b=e.target.closest("[data-report-open]");if(b)openRecord(b.dataset.reportOpen)});
$("#printReportsBtn").addEventListener("click",printReports);
$("#resetReportFiltersBtn").addEventListener("click",()=>{$("#reportFrom").value="";$("#reportTo").value="";$("#reportModule").value="all";$("#reportStatus").value="all";renderReports()});
$("#correspondenceSearch").addEventListener("input",renderCorrespondenceRegisters);

$("#projectRecordType").addEventListener("change",renderProjectFields);
$("#projectForm").addEventListener("submit",e=>{e.preventDefault();saveProjectEntry()});
$("#projectDraftBtn").addEventListener("click",()=>saveProjectEntry("Draft"));
$("#cancelProjectEditBtn").addEventListener("click",()=>{resetProjectForm();toast("Editing cancelled. The saved project record was not changed.")});
$("#projectSearch").addEventListener("input",renderProjectRegisters);
$("#assetRecordType").addEventListener("change",renderAssetFields);
$("#enterpriseRecordType").addEventListener("change",renderEnterpriseFields);
$("#enterpriseForm").addEventListener("submit",e=>{e.preventDefault();saveEnterpriseEntry()});
$("#enterpriseDraftBtn").addEventListener("click",()=>saveEnterpriseEntry("Draft"));
$("#cancelEnterpriseEditBtn").addEventListener("click",()=>{resetEnterpriseForm();toast("Editing cancelled. The saved record was not changed.")});
$("#enterpriseSearch").addEventListener("input",renderEnterpriseRegisters);
$("#enterprise").addEventListener("click",e=>{const b=e.target.closest("[data-enterprise-open]");if(b)openRecord(b.dataset.enterpriseOpen);const k=e.target.closest("[data-enterprise-print]")?.dataset.enterprisePrint;if(k)printEnterpriseRegister(k)});
$("#stakeholderRecordType").addEventListener("change",renderStakeholderFields);
$("#stakeholderForm").addEventListener("submit",e=>{e.preventDefault();saveStakeholderEntry()});
$("#stakeholderDraftBtn").addEventListener("click",()=>saveStakeholderEntry("Draft"));
$("#cancelStakeholderEditBtn").addEventListener("click",()=>{resetStakeholderForm();toast("Editing cancelled. The saved visitor / stakeholder record was not changed.")});
$("#stakeholderSearch").addEventListener("input",renderStakeholderRegisters);
$("#stakeholders").addEventListener("click",e=>{const open=e.target.closest("[data-stakeholder-open]");if(open)openRecord(open.dataset.stakeholderOpen);const print=e.target.closest("[data-stakeholder-print]")?.dataset.stakeholderPrint;if(print)printStakeholderRegister(print)});

$("#assetForm").addEventListener("submit",e=>{e.preventDefault();saveAssetEntry()});
$("#assetDraftBtn").addEventListener("click",()=>saveAssetEntry("Draft"));
$("#cancelAssetEditBtn").addEventListener("click",()=>{resetAssetForm();toast("Editing cancelled. The saved asset record was not changed.")});
$("#assetSearch").addEventListener("input",renderAssetRegisters);
$("#assets").addEventListener("click",e=>{const open=e.target.closest("[data-asset-open]");if(open)openRecord(open.dataset.assetOpen);const print=e.target.closest("[data-asset-print]")?.dataset.assetPrint;if(print)printAssetRegister(print)});

$("#projects").addEventListener("click",e=>{const open=e.target.closest("[data-project-open]");if(open)openRecord(open.dataset.projectOpen);const print=e.target.closest("[data-project-print]")?.dataset.projectPrint;if(print)printProjectRegister(print)});

$("#correspondenceType").addEventListener("change",renderCorrespondenceFields);
$("#correspondenceForm").addEventListener("submit",e=>{e.preventDefault();saveCorrespondenceEntry("Submitted")});
$("#correspondenceDraftBtn").addEventListener("click",()=>saveCorrespondenceEntry("Draft"));
$("#cancelCorrespondenceEditBtn").addEventListener("click",()=>{currentCorrespondenceRecordId=null;$("#correspondenceForm").reset();$("#correspondenceDate").value=today();$("#correspondenceForm").querySelector("h3").textContent="New correspondence / document entry";$("#cancelCorrespondenceEditBtn").hidden=true;$("#correspondenceType").disabled=false;$("#correspondenceClassification").disabled=false;renderCorrespondenceFields();toast("Editing cancelled. The saved correspondence record was not changed.")});
$("#correspondence").addEventListener("click",e=>{const b=e.target.closest("[data-correspondence-open]");if(b)openRecord(b.dataset.correspondenceOpen)});
document.querySelector("#correspondence .correspondence-register-grid").addEventListener("click",e=>{const t=e.target.closest("[data-correspondence-print]")?.dataset.correspondencePrint;if(t)printCorrespondenceRegister(t)});

$("#membershipMemberForm").addEventListener("submit",e=>{e.preventDefault();saveMembershipEntry("member","Submitted")});
$("#memberDraftBtn").addEventListener("click",()=>saveMembershipEntry("member","Draft"));
$("#officerAppointmentForm").addEventListener("submit",e=>{e.preventDefault();saveMembershipEntry("officer","Submitted")});
$("#officerDraftBtn").addEventListener("click",()=>saveMembershipEntry("officer","Draft"));
$("#membershipSearch").addEventListener("input",renderMembershipRegisters);
$("#membership").addEventListener("click",e=>{
 const open=e.target.closest("[data-membership-open]");
 if(open){openRecord(open.dataset.membershipOpen);return}
 const printType=e.target.closest("[data-membership-print]")?.dataset.membershipPrint;
 if(printType)printMembershipRegister(printType);
});

$("#cancelGovernanceEditBtn").addEventListener("click",()=>{
 currentGovernanceRecordId=null;
 $("#governanceForm").reset();$("#govDate").value=today();$("#govRecordStatus").value="Submitted";
 $("#governanceForm").querySelector("h3").textContent="New governance entry";
 $("#cancelGovernanceEditBtn").hidden=true;renderGovernanceFields();
 toast("Editing cancelled. The saved record was not changed.");
});
$("#govType").addEventListener("change",renderGovernanceFields);
$("#governanceForm").addEventListener("submit",e=>{e.preventDefault();saveGovernanceEntry()});
$("#govDraftBtn").addEventListener("click",()=>saveGovernanceEntry("Draft"));
$("#secretaryNotesForm").addEventListener("submit",e=>{e.preventDefault();saveMeetingWorkspaceEntry("minutes","Submitted")});
$("#secretaryNotesDraftBtn").addEventListener("click",()=>saveMeetingWorkspaceEntry("minutes","Draft"));
$("#organiseSecretaryNotesBtn").addEventListener("click",()=>showOrganisedNotes("minutes"));
$("#officerContributionForm").addEventListener("submit",e=>{e.preventDefault();saveMeetingWorkspaceEntry("contribution","Submitted")});
$("#officerContributionDraftBtn").addEventListener("click",()=>saveMeetingWorkspaceEntry("contribution","Draft"));
$("#organiseOfficerNotesBtn").addEventListener("click",()=>showOrganisedNotes("contribution"));
$("#meetingWorkspace").addEventListener("click",e=>{const b=e.target.closest("[data-gov-open]");if(b)openRecord(b.dataset.govOpen)});

document.querySelector(".gov-register-grid").addEventListener("click",e=>{
 const printType=e.target.closest("[data-gov-print]")?.dataset.govPrint;
 if(printType){printGovernanceRegister(printType);return}
 const openButton=e.target.closest("[data-gov-open]");
 if(openButton)openRecord(openButton.dataset.govOpen);
});
$("#recordsList").addEventListener("click",e=>{const id=e.target.dataset.open;if(id)openRecord(id)});
$("#closeDialog").addEventListener("click",()=>$("#recordDialog").close());
$("#editRecordBtn").addEventListener("click",editCurrentRecord);
$("#printRecordBtn").addEventListener("click",printRecord);
$("#deleteRecordBtn").addEventListener("click",()=>{
 if(!currentRecordId)return;
 const selected=records.find(r=>r.id===currentRecordId);
 const linked=records.some(r=>(r.coreRecord?.relatedRecordIds||[]).includes(currentRecordId));
 if(selected?.coreRecord?.recordType==="member_register_entry"&&linked){toast("This member has linked officer appointment history. Preserve the member record; end or update appointments instead of deleting it.");return}
 if(confirm("Delete this record from this device? Export a backup first if you may need it.")){
  records=records.filter(r=>r.id!==currentRecordId);persist();renderRecords();renderMembershipRegisters();$("#recordDialog").close();toast("Record deleted from this device");
 }
});
$("#exportBtn").addEventListener("click",exportBackup);
$("#importFile").addEventListener("change",e=>{if(e.target.files[0])importBackup(e.target.files[0]);e.target.value=""});
window.addEventListener("beforeinstallprompt",e=>{e.preventDefault();deferredInstall=e;$("#installBtn").hidden=false});
$("#installBtn").addEventListener("click",async()=>{if(!deferredInstall)return;deferredInstall.prompt();await deferredInstall.userChoice;deferredInstall=null;$("#installBtn").hidden=true});
populateRoles();updateCounts();renderRecords();
$("#govDate").value=today();$("#correspondenceDate").value=today();renderGovernanceFields();renderGovernanceRegisters();renderGovernanceMeetingReferences();renderMeetingWorkspaceRecords();renderCorrespondenceFields();renderCorrespondenceRegisters();renderProjectFields();renderProjectRegisters();renderAssetRegisters();renderEnterpriseFields();$("#enterpriseDate").value=today();renderEnterpriseRegisters();renderMembershipRegisters();
$("#memberJoinedDate").value=today();$("#officerAppointedDate").value=today();$("#memberRecordReference").value=nextMembershipReference("member",today());$("#officerRecordReference").value=nextMembershipReference("officer",today());
if("serviceWorker" in navigator && location.protocol.startsWith("http"))navigator.serviceWorker.register("./sw.js").catch(()=>{});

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
  renderGovernanceRegisters();
  renderGovernanceMeetingReferences();
  renderMeetingWorkspaceRecords();
  renderCorrespondenceRegisters();
  renderProjectRegisters();
  renderAssetRegisters();
  renderEnterpriseFields();
  $("#enterpriseDate").value=today();
  renderEnterpriseRegisters();
  $("#assetDate").value=today();
  renderAssetFields();
  renderStakeholderRegisters();
  renderMembershipRegisters();
  $("#memberJoinedDate").value=today();$("#officerAppointedDate").value=today();
  $("#memberRecordReference").value=nextMembershipReference("member",today());$("#officerRecordReference").value=nextMembershipReference("officer",today());
  renderReports();
  $("#stakeholderDate").value=today();
  renderStakeholderFields();

  $("#loginScreen").hidden = true;
  $("#appShell").hidden = false;
  $("#signOutBtn").hidden = false;
  await initializeUserContext(user);
  await initializeMembershipCardPanel();
  await initializeApprovalPanel(user);
  await initializeFinancePanel();
}


function resetSignedInPhoto(){
 signedInPhotoRequest++;
 const image=$("#signedInPhoto"),placeholder=$("#signedInPhotoPlaceholder");
 if(image){image.hidden=true;image.removeAttribute("src")}
 if(placeholder)placeholder.hidden=false;
}
async function loadSignedInPhoto(photoPath){
 resetSignedInPhoto();const request=signedInPhotoRequest;if(!photoPath)return;
 try{
  const {data,error}=await supabaseClient.storage.from("vdc-member-photos").createSignedUrl(photoPath,3600);
  if(error||!data?.signedUrl||request!==signedInPhotoRequest)return;
  const image=$("#signedInPhoto"),placeholder=$("#signedInPhotoPlaceholder");if(!image||!placeholder)return;
  image.onload=()=>{if(request!==signedInPhotoRequest)return;image.hidden=false;placeholder.hidden=true};
  image.onerror=()=>{if(request!==signedInPhotoRequest)return;image.hidden=true;placeholder.hidden=false;image.removeAttribute("src")};
  image.src=data.signedUrl;
 }catch(error){console.warn("Signed-in member photograph is unavailable.",error)}
}
function renderSignedInIdentity(){
 const name=$("#signedInName"),roles=$("#signedInRoles");if(!name||!roles)return;
 name.textContent=currentMemberFullName||"Member name unavailable";
 const roleNames=[...new Set([...currentRoleCodes].map(code=>String(code||"").trim()).filter(Boolean).map(value=>value.toLowerCase()==="pro"?"PRO":value.toLowerCase().endsWith("_pro")?value.split("_").map((part,index,parts)=>index===parts.length-1?"PRO":part.charAt(0).toUpperCase()+part.slice(1)).join(" "):value.split("_").map(part=>part.charAt(0).toUpperCase()+part.slice(1)).join(" ")))].sort((x,y)=>x.localeCompare(y));
 roles.innerHTML=roleNames.length?roleNames.map(value=>'<span class="signed-in-role-chip">'+escapeHtml(value)+'</span>').join(""):'<span class="signed-in-no-role">No active VDC role assignment is recorded.</span>';
}

async function initializeUserContext(user) {
 currentVdcId=null;currentMemberFullName="";currentRoleCodes=new Set();resetSignedInPhoto();renderSignedInIdentity();
 const {data:ownAccount,error:accountError}=await supabaseClient.from("user_accounts").select("member_id").eq("id",user.id).maybeSingle();
 if(accountError||!ownAccount?.member_id){const message=$("#financeMessage");if(message)message.textContent="Your VDC membership could not be identified. Finance access is unavailable.";return}
 const {data:ownMember,error:memberError}=await supabaseClient.from("members").select("vdc_id,full_name,photo_path").eq("id",ownAccount.member_id).maybeSingle();
 if(memberError||!ownMember?.vdc_id){const message=$("#financeMessage");if(message)message.textContent="Your VDC could not be identified. Finance access is unavailable.";return}
 currentVdcId=ownMember.vdc_id;currentMemberFullName=ownMember.full_name||"";loadSignedInPhoto(ownMember.photo_path);
 const {data:roleRows,error:roleError}=await supabaseClient.rpc("get_my_vdc_role_codes",{target_vdc_id:currentVdcId});
 currentRoleCodes=new Set(!roleError&&Array.isArray(roleRows)?roleRows.map(row=>row.role_code).filter(Boolean):[]);
 renderSignedInIdentity();
}



function resetMembershipCardWorkspace(){
 selectedCardMemberId=null;selectedCardIssueCount=0;selectedCardPhotoReady=false;selectedCardHistoryLoaded=false;
 const preview=$("#membershipCardPreview"),photo=$("#cardMemberPhoto"),canvas=$("#membershipCardQrCanvas"),history=$("#membershipCardHistory");
 if(preview)preview.hidden=true;if(photo){photo.removeAttribute("src");photo.hidden=false}
 if(canvas)canvas.getContext("2d")?.clearRect(0,0,canvas.width,canvas.height);
 if(history)history.replaceChildren();
 if($("#issueMembershipCardBtn"))$("#issueMembershipCardBtn").hidden=true;
 if($("#printMembershipCardBtn"))$("#printMembershipCardBtn").hidden=true;
}

async function initializeMembershipCardPanel(){
 resetMembershipCardWorkspace();
 const section=$("#membershipCardsSection"),message=$("#membershipCardsMessage");if(!section||!message)return;section.hidden=true;canIssueMembershipCards=false;
 if(!currentVdcId){message.textContent="Your VDC could not be identified.";return}
 const {data:permissions,error}=await supabaseClient.rpc("get_my_vdc_permissions",{target_vdc_id:currentVdcId});
 if(error){message.textContent="Membership card permissions could not be checked.";return}
 const granted=new Set((permissions||[]).map(x=>x.permission_code));if(!granted.has("issue_membership_cards")){message.textContent="This account does not have permission to issue or view membership cards.";return}
 canIssueMembershipCards=true;section.hidden=false;message.textContent="Loading approved members...";
 const {data:members,error:memberError}=await supabaseClient.from("members").select("id,full_name,membership_id,status,photo_path").eq("vdc_id",currentVdcId).eq("status","approved").order("membership_id");
 if(memberError){message.textContent="Approved members could not be loaded.";return}membershipCardMembers=members||[];
 const {data:appointments,error:appointmentError}=await supabaseClient.from("vdc_officer_appointments").select("member_id,start_date,end_date,status,record_scope,roles(role_name),vdc_custom_positions(position_name)").eq("vdc_id",currentVdcId);
 membershipCardAppointments=!appointmentError&&Array.isArray(appointments)?appointments:[];renderMembershipCardList();
 message.textContent=membershipCardMembers.length?"Only approved members are listed. A photograph and membership number are required.":"No approved members are available.";
}
function getMemberCardPosition(memberId){const d=today(),x=membershipCardAppointments.find(a=>a.member_id===memberId&&a.record_scope==="official"&&a.status==="approved"&&(!a.start_date||a.start_date<=d)&&(!a.end_date||a.end_date>=d));return x?.roles?.role_name||x?.vdc_custom_positions?.position_name||"VDC Member"}
function renderMembershipCardList(){const list=$("#membershipCardsList");if(!list)return;const rows=membershipCardMembers.filter(m=>m.status==="approved");list.innerHTML=rows.length?rows.map(m=>{const ready=!!m.photo_path&&!!m.membership_id;return '<article class="record-card membership-card-choice"><div><strong>'+escapeHtml(m.full_name)+'</strong><small>'+escapeHtml(m.membership_id||"Membership number missing")+' • Approved</small><span class="membership-card-meta">'+(m.photo_path?"Photograph recorded":"Photograph required")+'</span></div><button type="button" class="secondary" data-preview-membership-card="'+escapeHtml(m.id)+'" '+(ready?"":"disabled")+'>'+(ready?"Preview card":"Not ready")+'</button></article>'}).join(""):'<p class="hint">No approved members are available.</p>'}
async function previewMembershipCard(id){
 if(!canIssueMembershipCards)return;const m=membershipCardMembers.find(x=>x.id===id);if(!m||m.status!=="approved"||!m.membership_id||!m.photo_path)return;
 selectedCardMemberId=id;selectedCardIssueCount=0;selectedCardPhotoReady=false;selectedCardHistoryLoaded=false;$("#membershipCardPreview").hidden=false;$("#printMembershipCardBtn").hidden=true;$("#issueMembershipCardBtn").hidden=false;$("#membershipCardIssueReason").closest(".field").hidden=false;$("#membershipCardIssueReason").value="";
 $("#cardVdcName").textContent="TORRO BAH VILLAGE DEVELOPMENT COMMITTEE";$("#cardVdcLocation").textContent="LOWER BADDIB DISTRICT • NORTH BANK REGION • THE GAMBIA";$("#cardMemberName").textContent=m.full_name;$("#cardMemberNumber").textContent=m.membership_id;$("#cardMemberPosition").textContent=getMemberCardPosition(id);$("#cardMemberStatus").textContent="APPROVED MEMBER";$("#cardSerialFront").textContent="PREVIEW — NOT ISSUED";$("#cardSerialBack").textContent="To be assigned";$("#cardIssueDate").textContent="After issue";$("#cardExpiry").textContent="Not set";$("#cardSampleWatermark").hidden=false;
 const photo=await supabaseClient.storage.from("vdc-member-photos").createSignedUrl(m.photo_path,600);if(photo.error||!photo.data?.signedUrl){$("#membershipCardsMessage").textContent="The private member photograph could not be loaded. No card was issued.";return}$("#cardMemberPhoto").src=photo.data.signedUrl;selectedCardPhotoReady=true;$("#cardQrCaption").textContent="QR generated on issue";const qr=$("#membershipCardQrCanvas");qr?.getContext("2d")?.clearRect(0,0,qr.width,qr.height);
 const history=await supabaseClient.rpc("get_vdc_membership_card_history",{target_member_id:id});if(history.error){$("#membershipCardHistory").textContent="Card history could not be loaded.";return}const rows=history.data||[];selectedCardIssueCount=rows.length;selectedCardHistoryLoaded=true;renderMembershipCardHistory(rows);$("#membershipCardsMessage").textContent=rows.some(x=>x.card_status==="active")?"An active card exists. A written reason is required for reissue.":"Preview only. The card is not valid until issued.";
}
function renderMembershipCardHistory(rows){const box=$("#membershipCardHistory");box.replaceChildren();if(!rows.length){const p=document.createElement("p");p.className="hint";p.textContent="No card has been issued yet.";box.append(p);return}rows.forEach(x=>{const a=document.createElement("article");a.className="record-card membership-card-history-item";const d=document.createElement("div");d.className="membership-card-history-details";const s=document.createElement("strong");s.textContent=x.card_serial||"Card serial unavailable";const m=document.createElement("small");m.textContent=String(x.card_status||"").toUpperCase()+" • "+(x.issued_at?new Date(x.issued_at).toLocaleString():"Issue date unavailable");const p=document.createElement("p");p.className="hint";p.textContent=x.issue_reason||"No reason recorded";d.append(s,m,p);const b=document.createElement("button");b.type="button";b.className="secondary";b.textContent="View issued card";b.dataset.viewIssuedCard=String(x.issue_id||x.id||"");b.disabled=!b.dataset.viewIssuedCard;a.append(d,b);box.append(a)})}
async function issueMembershipCard(){
 const m=membershipCardMembers.find(x=>x.id===selectedCardMemberId),reason=$("#membershipCardIssueReason").value.trim(),msg=$("#membershipCardsMessage"),btn=$("#issueMembershipCardBtn");
 if(!canIssueMembershipCards||!selectedCardPhotoReady||!selectedCardHistoryLoaded||!m||m.status!=="approved"||!m.membership_id||!m.photo_path){msg.textContent="The selected member is not eligible or card issuance is not authorised. No card was issued.";return}
 if(typeof QRCode==="undefined"){msg.textContent="QR generator unavailable. No card was issued.";return}if(selectedCardIssueCount>0&&!reason){msg.textContent="Enter a reason before reissuing this card.";$("#membershipCardIssueReason").focus();return}
 if(!window.confirm("Issue an official VDC membership card for "+m.full_name+" ("+m.membership_id+")? "+(reason?"Reissue reason: "+reason:"This is the first recorded issue.")))return;
 btn.disabled=true;msg.textContent="Recording card in the official register...";
 try{const result=await supabaseClient.rpc("issue_vdc_membership_card",{target_member_id:m.id,issue_reason:reason||null});if(result.error)throw result.error;const issued=Array.isArray(result.data)?result.data[0]:result.data;if(!issued?.verification_token)throw new Error("The card register did not return verification details.");$("#cardSerialFront").textContent=issued.card_serial;$("#cardSerialBack").textContent=issued.card_serial;$("#cardIssueDate").textContent=new Date(issued.issued_at).toLocaleDateString();$("#cardExpiry").textContent="No expiry policy set";$("#cardSampleWatermark").hidden=true;const url=new URL("index.html",window.location.href);url.searchParams.set("verify-card",issued.verification_token);let qrReady=true;try{await QRCode.toCanvas($("#membershipCardQrCanvas"),url.toString(),{width:132,margin:1,errorCorrectionLevel:"M"});$("#cardQrCaption").textContent="Scan to verify membership"}catch(qrError){qrReady=false;$("#cardQrCaption").textContent="Card issued; QR could not be rendered. Reopen card history.";console.warn("Card issued but QR rendering failed",qrError)}$("#printMembershipCardBtn").hidden=false;msg.textContent=qrReady?"Card issued and recorded successfully. You can print it or save it as PDF.":"Card issued and recorded, but QR rendering failed. Reopen card history before taking further action.";await refreshMembershipCardHistory(m.id)}catch(error){msg.textContent="Card could not be issued: "+(error?.message||String(error))+". Check card history before retrying."}finally{btn.disabled=false}
}
async function refreshMembershipCardHistory(id){selectedCardHistoryLoaded=false;const r=await supabaseClient.rpc("get_vdc_membership_card_history",{target_member_id:id});if(r.error)return;const rows=r.data||[];selectedCardIssueCount=rows.length;selectedCardHistoryLoaded=true;renderMembershipCardHistory(rows)}
async function viewIssuedMembershipCard(id){
 const msg=$("#membershipCardsMessage");msg.textContent="Loading issued card...";
 try{const r=await supabaseClient.rpc("get_vdc_membership_card_details",{target_issue_id:id});if(r.error)throw r.error;const card=Array.isArray(r.data)?r.data[0]:r.data;if(!card)throw new Error("Issued card not found.");const p=await supabaseClient.storage.from("vdc-member-photos").createSignedUrl(card.member_photo_path,600);if(p.error||!p.data?.signedUrl)throw new Error("Private member photograph unavailable.");
 selectedCardMemberId=card.member_id;selectedCardPhotoReady=true;$("#membershipCardPreview").hidden=false;$("#cardVdcName").textContent=card.vdc_name||"TORRO BAH VILLAGE DEVELOPMENT COMMITTEE";$("#cardVdcLocation").textContent=[card.vdc_district,card.vdc_region,card.vdc_country].filter(Boolean).join(" • ").toUpperCase();$("#cardMemberName").textContent=card.member_name;$("#cardMemberNumber").textContent=card.membership_number;$("#cardMemberPosition").textContent=getMemberCardPosition(card.member_id);$("#cardMemberStatus").textContent=String(card.member_status||"").toUpperCase()+" MEMBER";$("#cardMemberPhoto").src=p.data.signedUrl;selectedCardPhotoReady=true;$("#cardSerialFront").textContent=card.card_serial;$("#cardSerialBack").textContent=card.card_serial;$("#cardIssueDate").textContent=new Date(card.issued_at).toLocaleDateString();$("#cardExpiry").textContent="No expiry policy set";$("#cardSampleWatermark").hidden=true;$("#membershipCardIssueReason").closest(".field").hidden=true;$("#issueMembershipCardBtn").hidden=true;$("#printMembershipCardBtn").hidden=false;const url=new URL("index.html",window.location.href);url.searchParams.set("verify-card",card.verification_token);await QRCode.toCanvas($("#membershipCardQrCanvas"),url.toString(),{width:132,margin:1,errorCorrectionLevel:"M"});$("#cardQrCaption").textContent=card.card_status==="active"?"Scan to verify membership":"Card status: "+String(card.card_status||"unknown");msg.textContent="Issued card loaded. You can print or save it as PDF."}catch(error){msg.textContent="Issued card could not be displayed: "+(error?.message||String(error))}
}
function printMembershipCard(){document.body.classList.add("printing-membership-card");window.addEventListener("afterprint",()=>document.body.classList.remove("printing-membership-card"),{once:true});window.print()}
async function verifyPublicMembershipCard(token){
 $("#publicCardVerification").hidden=false;$("#loginScreen").hidden=true;$("#appShell").hidden=true;const box=$("#publicCardVerificationResult");box.textContent="Checking card...";
 try{const r=await supabaseClient.rpc("verify_vdc_membership_card",{card_token:token});if(r.error)throw r.error;const x=Array.isArray(r.data)?r.data[0]:r.data;if(!x){box.innerHTML='<p class="membership-verification-invalid">CARD NOT FOUND</p><p>This verification code is not recognised. Contact the VDC for confirmation.</p>';return}const valid=x.verification_status==="VALID";box.innerHTML='<p class="'+(valid?"membership-verification-valid":"membership-verification-invalid")+'">'+(valid?"VALID MEMBERSHIP CARD":"CARD NOT VALID")+'</p><dl class="public-verification-details"><dt>VDC</dt><dd>'+escapeHtml(x.vdc_name)+'</dd><dt>Member</dt><dd>'+escapeHtml(x.member_name)+'</dd><dt>Membership number</dt><dd>'+escapeHtml(x.membership_number)+'</dd><dt>Membership status</dt><dd>'+escapeHtml(x.membership_status)+'</dd><dt>Card serial</dt><dd>'+escapeHtml(x.card_serial)+'</dd><dt>Issued</dt><dd>'+escapeHtml(new Date(x.issued_at).toLocaleDateString())+'</dd></dl>'}catch(error){box.textContent="Verification could not be completed. Please try again later."}
}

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
  if (currentVdcId) await loadFinanceRequests();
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
    .select("id, request_number, request_title, purpose, amount, currency, request_date, required_date, budget_reference, status, created_at")
    .eq("vdc_id", currentVdcId)
    .order("created_at", { ascending: false });

  if (error) {
    message.textContent = "Finance records are not visible to this account. Check finance permissions and database access policies.";
    return;
  }
  
  console.log("FINANCE REQUESTS:", data);
  const [

  
    { data: canVerify, error: verifyError },
    { data: canApprove, error: approveError }
  ] = await Promise.all([
    supabaseClient.rpc("has_permission", {
      requested_permission: "verify_payments"
    }),
    supabaseClient.rpc("has_permission", {
      requested_permission: "approve_payments"
    })
  ]);

  const mayVerifyPayments = !verifyError && canVerify === true;
  const mayApprovePayments = !approveError && canApprove === true;

  message.textContent = data?.length
    ? `Showing ${data.length} payment request(s) for this VDC. Actions are validated by the database.`
    : "No payment requests have been recorded for this VDC.";

  list.innerHTML = (data || []).map(request => {
    const status = String(request.status || "").replace(/_/g, " ");
    let actions = "";

    if (request.status === "pending_verification" && mayVerifyPayments) {
      actions = `
        <button class="secondary"
          data-finance-action="verified"
          data-request-id="${escapeHtml(request.id)}">Verify</button>
        <button class="danger"
          data-finance-action="verification-rejected"
          data-request-id="${escapeHtml(request.id)}">Reject</button>`;
    } else if (request.status === "pending_approval" && mayApprovePayments) {
      actions = `
        <button class="primary"
          data-finance-action="approved"
          data-request-id="${escapeHtml(request.id)}">Approve</button>
        <button class="danger"
          data-finance-action="approval-rejected"
          data-request-id="${escapeHtml(request.id)}">Reject</button>`;
    }

    return `
      <article class="record-card finance-card">
        <div class="meta">
          <strong>${escapeHtml(request.request_title)}</strong>
          <small>
            ${escapeHtml(request.request_number)}
            • ${escapeHtml(request.currency || "GMD")}
            ${Number(request.amount).toLocaleString()}
            • ${escapeHtml(status)}
          </small>
          <small>
            Requested: ${escapeHtml(request.request_date || "—")}
            ${request.required_date
              ? " • Needed: " + escapeHtml(request.required_date)
              : ""}
          </small>
          <small>${escapeHtml(request.purpose)}</small>
        </div>
        <div class="finance-actions">${actions}</div>
      </article>`;
  }).join("");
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
  if (!currentUser || !currentVdcId) {
    $("#financeMessage").textContent = "Your login or VDC membership is not ready. Please sign in again.";
    return;
  }

  const button = $("#submitPaymentRequestBtn");
  button.disabled = true;
  button.textContent = "Submitting...";
  const requestId = crypto.randomUUID();
  const payload = {
    id: requestId,
    vdc_id: currentVdcId,
    request_number: makePaymentRequestNumber(),
    request_title: $("#paymentRequestTitle").value.trim(),
    purpose: $("#paymentRequestPurpose").value.trim(),
    amount: Number($("#paymentRequestAmount").value),
    requested_by: currentUser.id,
    status: "pending_verification",
    required_date: $("#paymentRequiredDate").value || null,
    budget_reference: $("#paymentBudgetReference").value.trim() || null
  };

  const { error } = await supabaseClient
    .from("financial_payment_requests")
    .insert(payload);

  button.disabled = false;
  button.textContent = "Submit for verification";

  if (error) {
    $("#financeMessage").textContent = error.code === "23505"
      ? "That request number already exists. Please submit again to generate another number."
      : "The request was not saved: " + error.message;
    return;
  }

  $("#paymentRequestForm").reset();
  $("#financeMessage").textContent = "Payment request submitted for verification.";
  await loadFinanceRequests();
});

let pendingFinanceDecision = null;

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

  confirmButton.disabled = true;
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
      confirmButton.disabled = false;
      button.disabled = false;
      return;
    }

    $("#financeDecisionDialog").close();
    pendingFinanceDecision = null;
    $("#financeMessage").textContent = "Decision recorded successfully. Refreshing the request list...";
    await loadFinanceRequests();
    $("#financeMessage").textContent = "Decision recorded successfully.";
  } catch (error) {
    message.textContent = "Unexpected error: " + (error?.message || String(error));
    confirmButton.disabled = false;
    button.disabled = false;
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
  button.disabled = true;
  button.textContent = "Approving...";
  const { data, error } = await supabaseClient.rpc("approve_user_account", {
    target_user_id: accountId
  });
  if (error || data !== true) {
    $("#applicantReviewMessage").textContent = error?.message || "Approval could not be completed.";
    button.disabled = false;
    button.textContent = "Approve account";
    return;
  }
  $("#applicantReviewMessage").textContent = "Account approved successfully.";
  $("#applicantDialog").close();
  $("#approvalMessage").textContent = "Account approved successfully.";
  await loadPendingAccounts();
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

$("#loginForm").addEventListener("submit", async event => {
  event.preventDefault();
  const email = $("#loginEmail").value.trim();
  const password = $("#loginPassword").value;

  showLoginMessage("Signing in...");

  const { data, error } = await supabaseClient.auth.signInWithPassword({
    email,
    password
  });

  if (error) {
  showLoginMessage("Reset error: " + error.message);
  return;
  }

  await openUserAccount(data.user);
});

$("#signOutBtn").addEventListener("click", async () => {
  const { error } = await supabaseClient.auth.signOut();

  if (error) {
    showLoginMessage("Sign out failed. Please try again.");
    return;
  }

  records = [];
  currentMemberFullName="";currentRoleCodes=new Set();currentVdcId=null;resetSignedInPhoto();renderSignedInIdentity();resetMembershipCardWorkspace();
  $("#appShell").hidden = true;
  $("#loginScreen").hidden = false;
  $("#signOutBtn").hidden = true;
  $("#loginForm").reset();
  showLoginMessage("You have signed out.");
});

async function restoreLoginSession() {
  const cardToken=new URLSearchParams(window.location.search).get("verify-card");
  if(cardToken){await verifyPublicMembershipCard(cardToken);return;}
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

restoreLoginSession();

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
    redirectTo: "https://jobpamodou768.github.io/torro-bah-vdc-app/"
  });

  showLoginMessage("Reset error: " + error.message);

  showLoginMessage("Password reset instructions have been sent to your email.");
});
$("#membershipCardsSection").addEventListener("click",e=>{const p=e.target.closest("[data-preview-membership-card]");if(p)previewMembershipCard(p.dataset.previewMembershipCard);const v=e.target.closest("[data-view-issued-card]");if(v)viewIssuedMembershipCard(v.dataset.viewIssuedCard)});
$("#issueMembershipCardBtn").addEventListener("click",issueMembershipCard);
$("#printMembershipCardBtn").addEventListener("click",printMembershipCard);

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
