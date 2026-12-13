(function(){
  "use strict";

  const taskNames={
    proposal:"Research proposal",
    questionnaire:"Questionnaire and instrument outline",
    consent:"Participant information and consent protocol",
    sampling:"Sampling and methodology plan",
    fieldwork:"Fieldwork and enumerator plan",
    data_management:"Data management and privacy plan",
    budget:"Budget and implementation timeline"
  };

  const taskInstructions={
    proposal:"Prepare a complete, practical research proposal with an executive summary, local context, problem statement, rationale, goal, measurable objectives, research questions, methodology, sampling approach, ethics and safeguarding, data management, workplan, budget in GMD, monitoring, dissemination, limitations and approval checklist.",
    questionnaire:"Design a neutral, accessible questionnaire outline. For each proposed question include a stable machine-friendly identifier, clear label, question type, required/optional status, decline option, response options with stable option identifiers where relevant, skip logic, sensitivity/privacy classification, storage category and a short justification. Avoid leading, double-barrelled or unnecessarily intrusive questions. Include translation and pre-test guidance.",
    consent:"Draft a plain-language participant information sheet and consent protocol covering who is conducting the study, purpose, what participation involves, duration, voluntary choice, right to decline or withdraw, foreseeable risks and benefits, confidentiality, data use and retention, contact/complaint route, safeguarding, local-language translation and assent/guardian considerations where relevant. Do not invent legal requirements.",
    sampling:"Develop a defensible sampling and methodology plan: target population, unit of analysis, sampling frame, inclusion/exclusion criteria, sampling design, sample-size rationale, non-response handling, bias risks, limitations and field feasibility. Do not invent population figures or sample sizes; state what local data is needed.",
    fieldwork:"Prepare a fieldwork implementation plan with roles, enumerator selection, training, supervision, safeguarding, informed-consent checks, assignment and authorization controls, daily quality checks, incident escalation, device/offline handling, upload deadlines, fieldwork dates and close-out procedures.",
    data_management:"Prepare a data management and privacy plan covering data minimization, purpose limitation, question-level sensitivity, least-privilege access, VDC data ownership, encryption, device security, offline handling, synchronization, retention, deletion, backup/restore, breach response, anonymisation and disclosure control. Separate approved policy from recommendations.",
    budget:"Prepare a realistic itemised implementation budget in Gambian Dalasi (GMD), with quantities, unit costs, subtotals, assumptions, contingency, funding gaps, responsibilities and a phased timeline. Do not invent market prices; mark estimates requiring local quotations and identify potential community/in-kind contributions separately."
  };

  function value(id){
    return String(document.getElementById(id)?.value||"").trim();
  }

  function privacyConfirmed(){
    const confirmation=document.getElementById("researchAiPrivacyConfirm");
    const output=document.getElementById("researchAiPrompt");
    const message=document.getElementById("researchAiMessage");
    if(!confirmation?.checked){
      if(output)output.value="";
      if(message){
        message.textContent="Before generating or copying, confirm that these planning notes contain no participant personal or sensitive information.";
        message.dataset.state="warning";
      }
      return false;
    }
    return true;
  }

  function buildPrompt(){
    if(!privacyConfirmed())return "";
    const task=document.getElementById("researchAiTask")?.value||"proposal";
    const fields=[
      ["Working title",value("researchAiTitle")],
      ["VDC / study area",value("researchAiVdc")],
      ["Problem or community need",value("researchAiProblem")],
      ["Purpose and objectives",value("researchAiPurpose")],
      ["Target population / groups",value("researchAiPopulation")],
      ["Proposed methods or approach",value("researchAiMethod")],
      ["Expected outputs and practical use",value("researchAiOutputs")],
      ["Ethical, privacy and safeguarding concerns",value("researchAiRisks")],
      ["Budget ceiling or cost notes (GMD)",value("researchAiBudget")],
      ["Other constraints or questions",value("researchAiConstraints")]
    ];
    const context=fields.map(([label,content])=>label+": "+(content||"Not yet specified; identify the information needed.")).join("\n");
    const prompt=[
      "You are an experienced research-planning assistant supporting a Village Development Committee (VDC) in The Gambia.",
      "TASK: "+(taskNames[task]||taskNames.proposal),
      "",
      "PURPOSE AND REQUIRED OUTPUT",
      taskInstructions[task]||taskInstructions.proposal,
      "",
      "STUDY CONTEXT",
      context,
      "",
      "QUALITY, ETHICS AND RELIABILITY RULES",
      "- Use practical, locally appropriate language and consider community consultation and relevant local languages.",
      "- Do not invent statistics, population figures, legal requirements, approvals, citations, quotations or market prices.",
      "- Clearly label assumptions, estimates, evidence gaps and questions that require local verification.",
      "- Identify where the VDC, community members, relevant government institutions or an independent ethics reviewer must make decisions.",
      "- Apply data minimisation, voluntary informed consent, confidentiality, safeguarding and a clear retention/deletion plan.",
      "- Do not request or reproduce participant names, phone numbers, member IDs, health details or other personal/sensitive respondent information.",
      "- Distinguish draft recommendations from formally approved decisions, instruments, budgets and fieldwork authorizations.",
      "",
      "RESPONSE FORMAT",
      "1. Provide the requested structured draft.",
      "2. List assumptions and missing information.",
      "3. Provide a practical review and validation checklist.",
      "4. Identify decisions requiring VDC or independent ethical approval.",
      "5. Use GMD for any budget estimates and mark them as estimates until local quotations are obtained.",
      "",
      "This is planning assistance only. Do not claim that the output is approved, legally certified or permission to begin data collection."
    ].join("\n");
    const output=document.getElementById("researchAiPrompt");
    const message=document.getElementById("researchAiMessage");
    if(output)output.value=prompt;
    if(message){
      message.textContent="Prompt generated locally. Nothing has been sent to an AI service or saved to the database.";
      message.dataset.state="success";
    }
    return prompt;
  }

  async function copyPrompt(){
    const output=document.getElementById("researchAiPrompt");
    const message=document.getElementById("researchAiMessage");
    if(!output||!message||!privacyConfirmed())return;
    const prompt=output.value.trim()||buildPrompt();
    if(!prompt)return;
    try{
      if(navigator.clipboard?.writeText){
        await navigator.clipboard.writeText(prompt);
      }else{
        output.focus();output.select();
        if(!document.execCommand("copy"))throw new Error("Clipboard copy is unavailable.");
      }
      message.textContent="Prompt copied. Paste it into your chosen AI assistant only after checking that it contains no personal or confidential participant information.";
      message.dataset.state="success";
    }catch{
      output.focus();output.select();
      message.textContent="Automatic copy was unavailable. The prompt is selected; use your device's Copy command.";
      message.dataset.state="warning";
    }
  }

  window.initializeResearchAiWorkspace=function(){
    const tab=document.querySelector('[data-research-page="ai_workspace"]');
    if(!tab||tab.hidden)return;
    const generate=document.getElementById("researchAiGenerate");
    const copy=document.getElementById("researchAiCopy");
    const confirmation=document.getElementById("researchAiPrivacyConfirm");
    const watchedFields=[
      "researchAiTask","researchAiTitle","researchAiVdc","researchAiProblem",
      "researchAiPurpose","researchAiPopulation","researchAiMethod","researchAiOutputs",
      "researchAiRisks","researchAiBudget","researchAiConstraints"
    ];
    watchedFields.forEach(id=>{
      const field=document.getElementById(id);
      if(!field||field.dataset.privacyGuardBound)return;
      field.dataset.privacyGuardBound="true";
      const invalidateConfirmation=()=>{
        const output=document.getElementById("researchAiPrompt");
        const message=document.getElementById("researchAiMessage");
        if(!confirmation?.checked&&!output?.value)return;
        if(confirmation)confirmation.checked=false;
        if(output)output.value="";
        if(message){
          message.textContent="Your planning notes changed. Review them again and confirm they contain no participant personal or sensitive information before generating or copying.";
          message.dataset.state="warning";
        }
      };
      field.addEventListener(field.tagName==="SELECT"?"change":"input",invalidateConfirmation);
    });
    if(generate&&!generate.dataset.bound){
      generate.dataset.bound="true";
      generate.addEventListener("click",buildPrompt);
    }
    if(copy&&!copy.dataset.bound){
      copy.dataset.bound="true";
      copy.addEventListener("click",copyPrompt);
    }
  };
})();
