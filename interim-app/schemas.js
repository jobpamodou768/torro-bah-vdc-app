/* Field definitions and validation for the interim Torro Bah VDC registers.
 * These are application-level checks only; they are NOT access control or security boundaries.
 */
(() => {
  "use strict";
  const text = (label, max = 240, required = false) => ({ label, type: "text", max, required });
  const date = (label, required = false) => ({ label, type: "date", required });
  const choice = (label, values, required = false) => ({ label, type: "choice", values, required });
  const number = (label, min = 0, required = false) => ({ label, type: "number", min, required });
  const money = (label, required = false) => ({ label, type: "money", min: 0, required });
  const correctableRegisters = [
    "members","officerAppointments","committees","meetings","agendaItems","attendance","minutes","handovers",
    "resolutions","actionItems","correspondence","documents","documentVersions","projects",
    "projectMilestones","activities","progressUpdates","assets","assetMovements","assetMaintenance",
    "visitors","stakeholders","engagements"
  ];
  const evidenceTargetRegisters = [
    "members","officerAppointments","committees","meetings","agendaItems","attendance","minutes","handovers",
    "resolutions","actionItems","correspondence","projects","projectMilestones","activities",
    "progressUpdates","assets","assetMovements","assetMaintenance","visitors","stakeholders","engagements"
  ];
  const schemas = {
    evidenceLinks: { title: "Evidence references", referencePrefix: "EVD", fields: {
      targetStore: choice("Related record register", evidenceTargetRegisters, true),
      targetRecordId: text("Related record ID", 80, true),
      targetReference: text("Related record reference", 40, true),
      evidenceType: choice("Evidence type", ["signed_minutes","attendance_sheet","receipt","quotation","invoice","project_photo","completion_certificate","correspondence","other"], true),
      evidenceTitle: text("Evidence title / description", 240, true),
      evidenceDate: date("Evidence date"),
      source: text("Source / issuer", 180),
      documentRecordId: text("Linked document register record ID", 80),
      notes: text("Notes (not verification)", 1500),
      confidentiality: choice("Confidentiality", ["public","member","internal","confidential","restricted"], true)
    }},
    recordCorrections: { title: "Correction proposals", referencePrefix: "COR", fields: {
      targetStore: choice("Original record register", correctableRegisters, true),
      targetRecordId: text("Original record ID", 80, true),
      targetReference: text("Original record reference", 40, true),
      reason: text("Reason for proposed correction", 2000, true),
      proposedChanges: text("Proposed corrected information", 12000, true),
      supportingEvidenceNotes: text("Supporting evidence notes (no file upload)", 2000),
      preparedOn: date("Date prepared", true)
    }},
    members: { title: "Members", referencePrefix: "MEM", fields: {
      privacyClassification: choice("Privacy classification label", ["public","member","internal","confidential","restricted"]),
      fullName: text("Full name", 160, true), membershipNumber: text("Membership number", 40),
      phone: text("Phone number", 40), email: text("Email address", 160),
      villageArea: text("Village area", 120), joinedOn: date("Date joined"),
      membershipStatus: choice("Membership status", ["active","inactive","deceased","suspended","pending"]),
      statusEffectiveDate: date("Effective date of current status"),
      statusChangeReason: choice("Reason for current status", ["initial_registration","temporary_suspension","voluntary_withdrawal","administrative_inactivation","deceased","reinstatement","pending_review","other"]),
      statusChangeDetails: text("Status change explanation", 1000),
      notes: text("Notes", 1000)
    }},
    memberCorrectionReviews: { title: "Membership correction & verification register", referencePrefix: "MCR", fields: {
      privacyClassification: choice("Privacy classification label", ["internal","confidential","restricted"]),
      memberId: text("Linked member record ID", 80, true),
      issueType: choice("Issue identified", ["duplicate_membership_number","missing_membership_number","incomplete_member_details","incorrect_member_details","incorrect_membership_status","other"], true),
      issueDescription: text("Finding / discrepancy description", 2000, true),
      proposedCorrection: text("Proposed correction", 3000, true),
      supportingEvidenceReference: text("Supporting document or evidence reference", 160),
      checkedBy: text("Officer who checked the finding", 160),
      checkedDate: date("Date checked"),
      verificationOutcome: choice("Verification outcome", ["awaiting_check","verified_against_evidence","not_verified","clarification_required"], true),
      verificationNotes: text("Verification findings / explanation", 2000),
      decisionOutcome: choice("Recorded VDC decision", ["awaiting_vdc_decision","authorised_by_vdc_decision","not_authorised_by_vdc_decision"], true),
      decisionRecordedBy: text("Officer recording the VDC decision"),
      decisionDate: date("Date of VDC decision"),
      decisionReference: text("Minute / resolution / authority reference", 160),
      implementationNote: text("Correction implementation note (record only)", 1000)
    }},
    memberStatusHistory: { title: "Membership status history", referencePrefix: "MSH", fields: {
      privacyClassification: choice("Privacy classification label", ["public","member","internal","confidential","restricted"]),
      memberId: text("Linked member record ID", 80, true),
      effectiveDate: date("Effective date of status change", true),
      previousStatus: choice("Previous membership status", ["active","inactive","deceased","suspended","pending"], true),
      newStatus: choice("New membership status", ["active","inactive","deceased","suspended","pending"], true),
      changeReason: choice("Reason for status change", ["initial_registration","temporary_suspension","voluntary_withdrawal","administrative_inactivation","deceased","reinstatement","pending_review","other"], true),
      changeDetails: text("Explanation / decision context", 1000),
      recordedBy: text("Officer recording the change", 160, true),
      decisionReference: text("VDC decision or supporting record reference", 100)
    }},
    officerAppointments: { title: "Officer appointments", referencePrefix: "OFF", fields: {
      privacyClassification: choice("Privacy classification label", ["public","member","internal","confidential","restricted"]),
      memberId: text("Member record ID", 80, true), position: text("Position", 100, true),
      appointedOn: date("Appointment date", true), termEnd: date("Scheduled term end date"),
      appointmentStatus: choice("Appointment status", ["active","ended","suspended"]),
      endedOn: date("Effective end date"),
      endReason: choice("Reason appointment ended", ["term_completed","resignation","removal","replacement","death","other"]),
      endReasonDetails: text("End reason details", 1000),
      appointedBy: text("Appointed by", 160), notes: text("Notes", 1000)
    }},
    committees: { title: "Committees", referencePrefix: "COM", fields: {
      name: text("Committee name", 120, true), purpose: text("Purpose", 1000),
      chairperson: text("Chairperson", 160), formedOn: date("Date formed"),
      committeeStatus: choice("Status", ["active","inactive","dissolved"])
    }},
    meetings: { title: "Meetings", referencePrefix: "MTG", fields: {
      meetingTitle: text("Meeting title", 180, true), meetingDate: date("Meeting date", true),
      startTime: text("Start time", 10), venue: text("Venue", 180, true),
      meetingType: choice("Meeting type", ["ordinary","executive","committee","special","community"]),
      meetingStatus: choice("Meeting status", ["scheduled","held","postponed","cancelled"]),
      calledBy: text("Called by", 160), notes: text("Notes", 1500)
    }},
    agendaItems: { title: "Agenda items", referencePrefix: "AGD", fields: {
      meetingId: text("Meeting record ID", 80, true), title: text("Agenda item", 240, true),
      itemOrder: number("Order", 1), leadPerson: text("Lead person", 160), notes: text("Notes", 1000)
    }},
    attendance: { title: "Attendance", referencePrefix: "ATT", fields: {
      privacyClassification: choice("Privacy classification label", ["public","member","internal","confidential","restricted"]),
      meetingId: text("Meeting record ID", 80, true), personName: text("Person name", 160, true),
      attendanceStatus: choice("Attendance", ["present","absent","apology","late","excused"], true),
      arrivalTime: text("Arrival time", 10), notes: text("Notes", 500)
    }},
    minutes: { title: "Minutes", referencePrefix: "MIN", fields: {
      privacyClassification: choice("Privacy classification label", ["public","member","internal","confidential","restricted"]),
      meetingId: text("Meeting record ID", 80, true), preparedBy: text("Prepared by", 160, true),
      minutesDate: date("Minutes date", true), minutesText: text("Minutes", 12000, true),
      reviewedBy: text("Reviewed by", 160), approvalStatus: choice("Status stated in source (not verified as an approval)", ["draft","submitted_for_review","approved","returned_for_changes"])
    }},
    resolutions: { title: "Resolutions", referencePrefix: "RES", fields: {
      privacyClassification: choice("Privacy classification label", ["public","member","internal","confidential","restricted"]),
      title: text("Resolution title", 220, true), meetingId: text("Originating meeting ID", 80, true),
      resolutionText: text("Resolution text", 4000, true), adoptedOn: date("Date adopted", true),
      resolutionStatus: choice("Status", ["adopted","in_progress","completed","superseded","rescinded"]),
      responsiblePerson: text("Responsible person", 160), dueDate: date("Due date")
    }},
    actionItems: { title: "Action items", referencePrefix: "ACT", fields: {
      title: text("Action", 220, true), sourceMeetingId: text("Source meeting ID", 80),
      resolutionId: text("Related resolution ID", 80), assignedTo: text("Assigned to", 160, true),
      dueDate: date("Due date"), actionStatus: choice("Status", ["open","in_progress","blocked","completed","cancelled"], true),
      completionEvidence: text("Completion evidence", 2000)
    }},
    correspondence: { title: "Correspondence", referencePrefix: "COR", fields: {
      direction: choice("Direction", ["incoming","outgoing"], true), subject: text("Subject", 240, true),
      correspondent: text("From / To", 200, true), correspondenceDate: date("Date", true),
      referenceNumber: text("Reference number", 80), assignedTo: text("Responsible officer", 160),
      followUpDate: date("Follow-up date"), summary: text("Summary", 2000),
      confidentiality: choice("Confidentiality", ["public","member","internal","confidential","restricted"], true)
    }},
    documents: { title: "Documents", referencePrefix: "DOC", fields: {
      title: text("Document title", 240, true), documentCategory: choice("Category", ["constitution","minutes","correspondence","finance","project","membership","report","policy","other"], true),
      documentDate: date("Document date"), description: text("Description", 1500),
      confidentiality: choice("Confidentiality", ["public","member","internal","confidential","restricted"], true),
      fileName: text("File name", 240), linkedRecordId: text("Linked record ID", 80)
    }},
    documentVersions: { title: "Document versions", referencePrefix: "DVR", fields: {
      documentId: text("Document record ID", 80, true), versionLabel: text("Version", 40, true),
      changedOn: date("Change date", true), changeSummary: text("Change summary", 1000),
      fileName: text("File name", 240)
    }},
    projects: { title: "Projects", referencePrefix: "PRJ", fields: {
      name: text("Project name", 220, true), objective: text("Objective", 3000),
      startDate: date("Start date"), targetEndDate: date("Target end date"),
      projectStatus: choice("Status", ["idea","planned","seeking_funding","approved","in_progress","paused","completed","cancelled"]),
      responsibleOfficer: text("Responsible officer", 160), location: text("Location", 180),
      budgetAmount: money("Budget amount"), budgetCurrency: choice("Currency", ["GMD","other"])
    }},
    projectMilestones: { title: "Project milestones", referencePrefix: "MLS", fields: {
      projectId: text("Project record ID", 80, true), title: text("Milestone", 220, true),
      dueDate: date("Due date"), milestoneStatus: choice("Status", ["not_started","in_progress","completed","delayed"]),
      evidence: text("Evidence / notes", 1500)
    }},
    activities: { title: "Activities", referencePrefix: "ACTV", fields: {
      title: text("Activity title", 220, true), activityDate: date("Activity date"),
      location: text("Location", 180), leadPerson: text("Lead person", 160),
      description: text("Description", 2500), activityStatus: choice("Status", ["planned","ongoing","completed","cancelled"])
    }},
    progressUpdates: { title: "Progress updates", referencePrefix: "UPD", fields: {
      projectId: text("Project record ID", 80), activityId: text("Activity record ID", 80),
      updateDate: date("Update date", true), updateText: text("Progress update", 3000, true),
      reportedBy: text("Reported by", 160, true), nextSteps: text("Next steps", 1500)
    }},
    financialEntries: { title: "Financial entries", referencePrefix: "FIN", fields: {
      entryDate: date("Entry date", true), entryType: choice("Entry type", ["income","expense","transfer","adjustment"], true),
      description: text("Description", 240, true), amount: money("Amount", true),
      currency: choice("Currency", ["GMD"], true), paymentMethod: choice("Payment method", ["cash","bank","mobile_money","other"]),
      preparedBy: text("Prepared by", 160, true), receiptReference: text("Receipt / voucher reference", 100),
      workflowStatus: choice("Workflow status", ["draft","pending_verification","pending_approval","approved","rejected","posted","reversed"])
    }},
    paymentRequests: { title: "Payment requests", referencePrefix: "PAY", fields: {
      requestDate: date("Request date", true), payee: text("Payee", 180, true),
      purpose: text("Purpose", 1200, true), amount: money("Amount", true), currency: choice("Currency", ["GMD"], true),
      preparedBy: text("Prepared by", 160, true), workflowStatus: choice("Workflow status", ["draft","pending_verification","pending_approval","approved","rejected","posted","reversed"]),
      rejectionReason: text("Rejection reason", 1000)
    }},
    financialVerifications: { title: "Financial verifications", referencePrefix: "VER", fields: {
      financialRecordId: text("Financial record ID", 80, true), verifiedBy: text("Verified by", 160, true),
      verificationDate: date("Verification date", true), verificationResult: choice("Result", ["verified","returned","rejected"], true),
      notes: text("Verification notes", 1200)
    }},
    financialApprovals: { title: "Financial approvals", referencePrefix: "APR", fields: {
      financialRecordId: text("Financial record ID", 80, true), decisionBy: text("Decision by", 160, true),
      decisionDate: date("Decision date", true), decision: choice("Decision", ["approved","rejected"], true),
      rejectionReason: text("Rejection reason", 1000)
    }},
    cashbookPeriods: { title: "Cashbook periods", referencePrefix: "CBP", fields: {
      periodStart: date("Period start", true), periodEnd: date("Period end", true),
      openingBalance: money("Opening balance", true), closingBalance: money("Closing balance"),
      preparedBy: text("Prepared by", 160, true), reviewedBy: text("Reviewed by", 160)
    }},
    assets: { title: "Assets & property", referencePrefix: "AST", fields: {
      assetName: text("Asset name", 180, true), assetCategory: choice("Category", ["land","building","equipment","furniture","vehicle","water_system","agricultural_asset","commercial_asset","other"], true),
      assetOwnership: choice("Ownership", ["vdc_owned","community_owned","government_owned","leased","donated","privately_owned_for_community_use","other"]),
      ownershipEvidence: text("Ownership / acquisition document reference", 120),
      acquiredOn: date("Date acquired"), acquisitionValue: money("Acquisition value"),
      location: text("Location", 180), custodian: text("Custodian", 160),
      operatingResponsible: text("Officer / person responsible for operation", 160),
      condition: choice("Condition", ["excellent","good","fair","poor","unserviceable"]),
      assetStatus: choice("Status", ["in_use","in_storage","under_repair","disposed","missing"]),
      incomeGenerating: choice("Income-generating potential / use", ["yes","no","potential","under_assessment"]),
      productiveUse: text("Current productive or commercial use", 500),
      incomeUseApprovalRef: text("VDC resolution / authorisation reference", 100),
      usageRestrictions: text("Restrictions or community-use conditions", 500),
      insuranceOrPermitRef: text("Insurance / permit reference (if applicable)", 120),
      nextInspectionDate: date("Next inspection date")
    }},
    incomeActivities: { title: "Income-generating activities", referencePrefix: "IGA", fields: {
      activityName: text("Activity / enterprise name", 180, true),
      linkedAssetId: text("Related asset record ID (optional)", 80),
      activityType: choice("Activity type", ["rental_or_leasing","market_or_stall_fees","agriculture_or_gardening","livestock","water_supply_service","transport_service","equipment_hire","building_or_facility_use","production_or_processing","community_shop","other"], true),
      activityDescription: text("Description of activity and services", 1200, true),
      operatingLocation: text("Operating location", 180),
      ownershipArrangement: choice("Ownership / benefit arrangement", ["vdc_operated","community_group_operated","contracted_operator","leased_to_operator","joint_venture","other"]),
      operatorNameOrGroup: text("Operator name / group", 180),
      operatorAgreementRef: text("Agreement / contract reference", 120),
      approvedByResolutionRef: text("VDC approval / resolution reference", 120),
      startDate: date("Start date"), reviewDate: date("Next review date"),
      activityStatus: choice("Status", ["proposed","approved_not_started","active","temporarily_suspended","closed"]),
      beneficiaries: text("Intended community beneficiaries", 500),
      communityBenefitPurpose: text("How the activity is intended to benefit the village", 800),
      operatingRisks: text("Operational risks / safeguards", 800),
      incomeRecordReference: text("Reference to separately controlled finance records", 120),
      expenditureRecordReference: text("Reference to separately controlled finance records", 120),
      performanceNotes: text("Non-financial performance notes", 1200),
      responsibleOfficer: text("VDC officer responsible for oversight", 160)
    }},
    assetMovements: { title: "Asset movements", referencePrefix: "MOV", fields: {
      assetId: text("Asset record ID", 80, true), movementDate: date("Movement date", true),
      fromLocation: text("From location", 180), toLocation: text("To location", 180),
      authorisedBy: text("Authorised by", 160, true), reason: text("Reason", 1000)
    }},
    assetMaintenance: { title: "Asset maintenance", referencePrefix: "MNT", fields: {
      assetId: text("Asset record ID", 80, true), maintenanceDate: date("Maintenance date", true),
      workDescription: text("Work description", 1500, true), performedBy: text("Performed by", 160),
      cost: money("Cost"), nextDueDate: date("Next due date")
    }},
    visitors: { title: "Visitor register", referencePrefix: "VIS", fields: {
      privacyClassification: choice("Privacy classification label", ["public","member","internal","confidential","restricted"]),
      visitorName: text("Visitor name", 160, true), visitDate: date("Visit date", true),
      arrivalTime: text("Arrival time", 10), departureTime: text("Departure time", 10),
      visitorCategory: choice("Visitor category", ["government_official","ngo_or_donor","community_member","researcher","business","diaspora_member","other"]),
      organisation: text("Organisation / institution", 180), position: text("Position / role", 140),
      purpose: text("Purpose of visit", 1000, true), areasDiscussed: text("Main matters discussed", 1800),
      receivedBy: text("VDC officer receiving visitor", 160), otherOfficersPresent: text("Other officers present", 300),
      outcome: text("Visit outcome / agreed next step", 1500),
      followUpRequired: choice("Follow-up required", ["yes","no"]),
      followUpDate: date("Follow-up date"), followUpResponsible: text("Officer responsible for follow-up", 160),
      followUpStatus: choice("Follow-up action status", ["pending","completed"]),
      followUpCompletedDate: date("Follow-up completed date"),
      followUpCompletedBy: text("Follow-up completion recorded by", 160),
      followUpCompletionNote: text("Follow-up completion note", 1000),
      contactDetails: text("Contact details (optional; personal data)", 240)
    }},
    stakeholders: { title: "Stakeholder directory", referencePrefix: "STK", fields: {
      privacyClassification: choice("Privacy classification label", ["public","member","internal","confidential","restricted"]),
      name: text("Stakeholder / organisation name", 180, true),
      stakeholderType: choice("Stakeholder type", ["government","ngo","community_group","business","donor","educational_institution","health_provider","utility_provider","development_partner","diaspora_association","other"], true),
      organisation: text("Parent organisation / department", 180),
      contactPerson: text("Main contact person", 160), position: text("Contact person's position", 140),
      contactDetails: text("Contact details (optional; personal data)", 240),
      location: text("Location / area served", 180),
      relationshipStatus: choice("Relationship status", ["prospective","active","inactive","closed"]),
      areasOfInterest: text("Areas of interest / possible collaboration", 1200),
      supportTypes: choice("Known or proposed support type", ["technical_assistance","funding","materials","training","service_delivery","advocacy","partnership","other"]),
      firstContactDate: date("Date first contacted"), lastEngagementDate: date("Date of last engagement"),
      nextFollowUpDate: date("Next follow-up date"), responsibleOfficer: text("VDC officer responsible", 160),
      nextFollowUpStatus: choice("Next follow-up action status", ["pending","completed"]),
      nextFollowUpCompletedDate: date("Follow-up completed date"),
      nextFollowUpCompletedBy: text("Follow-up completion recorded by", 160),
      nextFollowUpCompletionNote: text("Follow-up completion note", 1000),
      engagementNotes: text("General relationship notes (no confidential details)", 1500)
    }},
    handovers: { title: "Handover & transition", referencePrefix: "HDO", fields: {
      handoverType: choice("Handover type", ["routine_officer_transition","committee_transition","special_handover","historical_handover"], true),
      handoverDate: date("Handover date", true), handoverTime: text("Handover time", 20),
      venue: text("Venue", 180, true), outgoingChairperson: text("Outgoing chairperson / lead officer", 160, true),
      incomingChairperson: text("Incoming chairperson / lead officer", 160, true),
      outgoingOfficers: text("Outgoing officers and positions", 3000, true),
      incomingOfficers: text("Incoming officers and positions", 3000, true),
      recordsTransferred: text("Registers, minutes, reports and documents transferred (list each item and its reference)", 4000),
      recordsTransferCondition: text("Records transfer check: completeness, missing pages/files, access credentials or items not supplied", 2000),
      assetsTransferred: text("Assets, equipment, keys and property transferred (identify each item)", 3000),
      assetConditionAndCustody: text("Asset condition, quantity/identifying details, working status and person accepting custody", 2000),
      financeHandoverSummary: text("Finance records, balances and outstanding obligations — references and reconciliation notes only; no amounts", 3000),
      projectsAndCommitments: text("Ongoing projects, commitments and pending actions (include responsible person and next step)", 3000),
      unresolvedMatters: text("Outstanding matters, risks, exceptions or items not handed over", 3000),
      handoverConditions: text("Conditions, explanations and agreed follow-up", 2000),
      followUpDetails: text("Specific actions required to complete the handover", 2000),
      preparedBy: text("Handover record prepared by", 160, true),
      outgoingAcknowledgement: text("Outgoing officers' acknowledgement / signature reference", 500),
      incomingAcknowledgement: text("Incoming officers' acknowledgement / signature reference", 500),
      witnesses: text("Witnesses and positions", 1000),
      handoverReportReference: text("Related signed report / minutes / document reference", 120),
      followUpResponsible: text("Officer responsible for outstanding follow-up", 160),
      followUpDueDate: date("Follow-up due date"),
      recordStatus: choice("Record status", ["draft_notes","handover_completed","handover_partly_completed","follow_up_required"], true),
      notes: text("Additional notes", 2000)
    }},
    engagements: { title: "Stakeholder engagement register", referencePrefix: "ENG", fields: {
      privacyClassification: choice("Privacy classification label", ["public","member","internal","confidential","restricted"]),
      stakeholderId: text("Stakeholder record ID (optional)", 80),
      stakeholderName: text("Stakeholder name (if not linked to directory)", 180),
      linkedProjectId: text("Related project record ID (optional)", 80),
      correspondenceRecordId: text("Related correspondence record ID (optional)", 80),
      visitorRecordId: text("Related visitor record ID (optional)", 80),
      documentRecordId: text("Related document register ID (optional)", 80),
      engagementDate: date("Engagement date", true),
      engagementType: choice("Engagement type", ["meeting","village_visit","site_visit","call","letter","email","consultation","event","training","other"], true),
      subject: text("Subject / purpose", 240, true),
      participants: text("VDC representatives / participants", 400),
      summary: text("Discussion summary", 1800, true),
      outcome: text("Outcome / decision / response", 1500),
      commitments: text("Commitments made (record who made each commitment)", 1500),
      followUpRequired: choice("Follow-up required", ["yes","no"]),
      followUpDate: date("Follow-up date"), responsibleOfficer: text("Responsible officer", 160),
      followUpStatus: choice("Follow-up action status", ["pending","completed"]),
      followUpCompletedDate: date("Follow-up completed date"),
      followUpCompletedBy: text("Follow-up completion recorded by", 160),
      followUpCompletionNote: text("Follow-up completion note", 1000),
      evidenceReference: text("Related correspondence / document reference", 100),
      notes: text("Additional notes", 1000)
    }}
  };
  function isValidDate(value) {
    if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
    const [year, month, day] = value.split("-").map(Number);
    const candidate = new Date(Date.UTC(year, month - 1, day));
    return candidate.getUTCFullYear() === year && candidate.getUTCMonth() === month - 1 && candidate.getUTCDate() === day;
  }
  function validate(storeName, record, partial = false) {
    const schema = schemas[storeName];
    if (!schema) throw new Error("No field schema exists for register: " + storeName);
    const errors = [];
    for (const key of Object.keys(record)) {
      if (!Object.prototype.hasOwnProperty.call(schema.fields, key)) errors.push("Unknown or protected field: " + key + ".");
    }
    for (const [key, rule] of Object.entries(schema.fields)) {
      const value = record[key];
      if (value === undefined || value === null || (typeof value === "string" && value.trim() === "")) {
        if (rule.required && !partial) errors.push(rule.label + " is required.");
        continue;
      }
      if (rule.type === "text" && (typeof value !== "string" || value.length > rule.max)) errors.push(rule.label + " must be text up to " + rule.max + " characters.");
      if (rule.type === "choice" && !rule.values.includes(value)) errors.push(rule.label + " must be one of: " + rule.values.join(", ") + ".");
      if (rule.type === "number" || rule.type === "money") {
        const numericText = typeof value === "string" && /^-?(?:\d+(?:\.\d*)?|\.\d+)$/.test(value.trim());
        const numericValue = typeof value === "number" ? value : numericText ? Number(value) : NaN;
        if (!Number.isFinite(numericValue) || numericValue < rule.min ||
            (rule.type === "number" && !Number.isInteger(numericValue))) {
          errors.push(rule.label + " must be a valid " + (rule.type === "number" ? "whole number" : "number") + " not below " + rule.min + ".");
        }
      }
      if (rule.type === "date" && !isValidDate(value)) errors.push(rule.label + " must be a valid YYYY-MM-DD date.");
    }
    const orderedDatePairs = {
      officerAppointments: [["appointedOn", "termEnd", "Scheduled term end date"], ["appointedOn", "endedOn", "Effective end date"]],
      resolutions: [["adoptedOn", "dueDate", "Due date"]],
      correspondence: [["correspondenceDate", "followUpDate", "Follow-up date"]],
      projects: [["startDate", "targetEndDate", "Target end date"]],
      cashbookPeriods: [["periodStart", "periodEnd", "Period end"]],
      assetMaintenance: [["maintenanceDate", "nextDueDate", "Next due date"]],
      incomeActivities: [["startDate", "reviewDate", "Next review date"]],
      visitors: [["visitDate", "followUpDate", "Follow-up date"]],
      stakeholders: [
        ["firstContactDate", "lastEngagementDate", "Last engagement date"],
        ["lastEngagementDate", "nextFollowUpDate", "Next follow-up date"],
        ["firstContactDate", "nextFollowUpDate", "Next follow-up date"]
      ],
      engagements: [["engagementDate", "followUpDate", "Follow-up date"]],
      handovers: [["handoverDate", "followUpDueDate", "Follow-up due date"]]
    };
    for (const [startField, endField, endLabel] of orderedDatePairs[storeName] || []) {
      const startValue = record[startField];
      const endValue = record[endField];
      if (isValidDate(startValue) && isValidDate(endValue) && endValue < startValue) {
        errors.push(endLabel + " cannot be earlier than " + schemas[storeName].fields[startField].label + ".");
      }
    }
    if (storeName === "memberStatusHistory") {
      if (record.previousStatus && record.newStatus && record.previousStatus === record.newStatus) errors.push("Previous and new membership status must be different.");
      if (record.previousStatus === "deceased") errors.push("A deceased membership record cannot be reinstated or transitioned to another status.");
      const expectedStatus = {
        temporary_suspension: "suspended", voluntary_withdrawal: "inactive",
        administrative_inactivation: "inactive", deceased: "deceased",
        reinstatement: "active", pending_review: "pending"
      }[record.changeReason];
      if (expectedStatus && record.newStatus !== expectedStatus) errors.push("The selected status does not match the recorded reason for this transition.");
      if (record.changeReason === "initial_registration") errors.push("Initial registration is recorded when the member is first registered, not as a later status transition.");
      if (record.changeReason === "other" && !(typeof record.changeDetails === "string" && record.changeDetails.trim())) errors.push("Explain the status change when 'other' is selected.");
    }
    if (storeName === "members") {
      const hasStatusDetails = Boolean(record.statusEffectiveDate || record.statusChangeReason || record.statusChangeDetails);
      if (hasStatusDetails) {
        if (!isValidDate(record.statusEffectiveDate)) errors.push("A valid effective date is required when status-change details are recorded.");
        if (!record.statusChangeReason) errors.push("A reason is required when status-change details are recorded.");
      }
      if (record.statusChangeReason === "other" && !(typeof record.statusChangeDetails === "string" && record.statusChangeDetails.trim())) {
        errors.push("Explain the membership status reason when 'other' is selected.");
      }
      if (isValidDate(record.joinedOn) && isValidDate(record.statusEffectiveDate) && record.statusEffectiveDate < record.joinedOn) {
        errors.push("Membership status effective date cannot be earlier than the date joined.");
      }
    }
    if (storeName === "officerAppointments") {
      const ended = record.appointmentStatus === "ended";
      const hasEndDetails = Boolean(record.endedOn || record.endReason || record.endReasonDetails);
      if (ended) {
        if (!isValidDate(record.endedOn)) errors.push("Effective end date is required when an appointment is ended.");
        if (!record.endReason) errors.push("Reason appointment ended is required when an appointment is ended.");
      } else if (hasEndDetails) {
        errors.push("Effective end date and end-reason details may only be recorded when appointment status is ended. Use suspended for a temporary suspension.");
      }
      if (record.endReason === "other" && !(typeof record.endReasonDetails === "string" && record.endReasonDetails.trim())) {
        errors.push("Explain the end reason when 'other' is selected.");
      }
    }
    if (storeName === "memberCorrectionReviews") {
      if (record.verificationOutcome !== "awaiting_check" && (!record.checkedBy || !record.checkedDate)) {
        errors.push("A completed verification review requires the checking officer and date.");
      }
      if (record.verificationOutcome === "awaiting_check" && (record.checkedBy || record.checkedDate)) {
        errors.push("Clear the checker and date while the finding is still awaiting verification.");
      }
      if (record.decisionOutcome === "authorised_by_vdc_decision" || record.decisionOutcome === "not_authorised_by_vdc_decision") {
        if (!record.decisionRecordedBy || !record.decisionDate || !record.decisionReference) {
          errors.push("A recorded VDC decision requires the recording officer, decision date and minute/resolution reference.");
        }
      } else if (record.decisionRecordedBy || record.decisionDate || record.decisionReference) {
        errors.push("Decision officer, date and reference must be cleared while awaiting a VDC decision.");
      }
      if (record.verificationOutcome === "verified_against_evidence" && !record.supportingEvidenceReference && !record.verificationNotes) {
        errors.push("A verified finding must include an evidence reference or verification explanation.");
      }
    }
    if (storeName === "visitors") {
      const arrival = record.arrivalTime;
      const departure = record.departureTime;
      const validTime = value => typeof value === "string" && /^(?:[01]\d|2[0-3]):[0-5]\d$/.test(value);
      if (arrival && !validTime(arrival)) errors.push("Arrival time must use 24-hour HH:MM format.");
      if (departure && !validTime(departure)) errors.push("Departure time must use 24-hour HH:MM format.");
      if (arrival && departure && validTime(arrival) && validTime(departure) && departure <= arrival) {
        errors.push("Departure time must be later than arrival time.");
      }
    }
    if (storeName === "handovers" &&
        ["handover_partly_completed", "follow_up_required"].includes(record.recordStatus)) {
      if (typeof record.followUpResponsible !== "string" || !record.followUpResponsible.trim()) {
        errors.push("Officer responsible for outstanding handover actions is required when the handover is partly completed or follow-up is required.");
      }
      if (!isValidDate(record.followUpDueDate)) {
        errors.push("Follow-up due date is required when the handover is partly completed or follow-up is required.");
      }
      if (typeof record.followUpDetails !== "string" || !record.followUpDetails.trim()) {
        errors.push("Specific follow-up actions are required when the handover is partly completed or follow-up is required.");
      }
    }
    const followUpRequirements = {
      visitors: { trigger: "followUpRequired", date: "followUpDate", officer: "followUpResponsible" },
      engagements: { trigger: "followUpRequired", date: "followUpDate", officer: "responsibleOfficer" }
    };
    const followUpRule = followUpRequirements[storeName];
    if (followUpRule && record[followUpRule.trigger] === "yes") {
      if (typeof record[followUpRule.date] !== "string" || !isValidDate(record[followUpRule.date])) {
        errors.push(schemas[storeName].fields[followUpRule.date].label + " is required when follow-up is marked yes.");
      }
      if (typeof record[followUpRule.officer] !== "string" || !record[followUpRule.officer].trim()) {
        errors.push(schemas[storeName].fields[followUpRule.officer].label + " is required when follow-up is marked yes.");
      }
    }
    if (storeName === "stakeholders" && record.nextFollowUpDate &&
        (typeof record.responsibleOfficer !== "string" || !record.responsibleOfficer.trim())) {
      errors.push("VDC officer responsible is required when a next follow-up date is recorded.");
    }
    const completionRules = {
      visitors: { status: "followUpStatus", date: "followUpCompletedDate", by: "followUpCompletedBy", trigger: "followUpRequired" },
      engagements: { status: "followUpStatus", date: "followUpCompletedDate", by: "followUpCompletedBy", trigger: "followUpRequired" },
      stakeholders: { status: "nextFollowUpStatus", date: "nextFollowUpCompletedDate", by: "nextFollowUpCompletedBy", trigger: "nextFollowUpDate" }
    };
    const completionRule = completionRules[storeName];
    if (completionRule && record[completionRule.status] === "completed" &&
        (!record[completionRule.trigger] || record[completionRule.trigger] === "no")) {
      errors.push("A follow-up must be scheduled before it can be marked completed.");
    }
    if (completionRule && record[completionRule.trigger] && record[completionRule.trigger] !== "no" &&
        record[completionRule.status] === "completed") {
      if (!isValidDate(record[completionRule.date])) errors.push("A valid completion date is required when the follow-up is marked completed.");
      if (typeof record[completionRule.by] !== "string" || !record[completionRule.by].trim()) {
        errors.push("The officer recording completion is required when the follow-up is marked completed.");
      }
    }
    if (completionRule && record[completionRule.status] === "pending" &&
        (record[completionRule.date] || record[completionRule.by] || record[storeName === "stakeholders" ? "nextFollowUpCompletionNote" : "followUpCompletionNote"])) {
      errors.push("Clear completion details when the follow-up status is pending.");
    }
    return errors;
  }
  globalThis.TBValidation = Object.freeze({
    schemas: Object.freeze(schemas),
    validate,
    getSchema: (storeName) => schemas[storeName] || null
  });
})();
