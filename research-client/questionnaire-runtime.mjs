const RESPONSE_TYPES = new Set([
  "short_text","long_text","integer","decimal","date","boolean",
  "single_choice","multiple_choice","location","none"
]);
const STORAGE_CLASSES = new Set([
  "aggregate_safe","protected_encrypted","sensitive_encrypted"
]);
const RULE_TYPES = new Set(["show","hide","require","follow_up","skip_to"]);
const OPERATORS = new Set([
  "equals","not_equals","contains","not_contains","greater_than",
  "less_than","answered","not_answered"
]);
const ANSWER_STATUSES = new Set([
  "answered","not_applicable","dont_know","prefer_not_to_answer","skipped"
]);
const SENSITIVE_CATEGORIES = new Set([
  "religion","religious_affiliation","religious_group","belief","ethnicity","ethnic_group","race",
  "political_affiliation","political_opinion","health","medical_history","disability",
  "sexual_orientation","sex_life","criminal_history","biometric"
]);
const AGGREGATE_SAFE_TYPES = new Set(["boolean","single_choice","multiple_choice"]);

function issue(code, questionCode = null, ruleId = null, detail = "") {
  return { issueCode:code, questionCode, ruleId, detail };
}

function isObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function stableValue(value) {
  if (Array.isArray(value)) return value.map(stableValue);
  if (isObject(value)) {
    return Object.fromEntries(Object.keys(value).sort().map(key => [key,stableValue(value[key])]));
  }
  return value;
}

function deepEqual(left,right) {
  return JSON.stringify(stableValue(left)) === JSON.stringify(stableValue(right));
}

function answerParts(answer) {
  if (!answer) return {status:null,value:null};
  return {
    status:answer.answer_status ?? answer.answerStatus ?? null,
    value:answer.answer_value ?? answer.answerValue ?? answer.value ?? null
  };
}

function getAnswer(answers,questionId) {
  if (answers instanceof Map) return answers.get(questionId);
  return answers?.[questionId];
}

function ruleMatches(rule,answers) {
  const sourceId=rule.sourceQuestionId??rule.source_question_id;
  const operator=rule.operator;
  const {status,value}=answerParts(getAnswer(answers,sourceId));
  const answered=status==="answered" && value!==null && value!==undefined;
  if (operator==="answered") return answered;
  if (operator==="not_answered") return !answered;
  if (!answered) return false;
  const comparison=rule.comparisonValue??rule.comparison_value;
  switch(operator) {
    case "equals": return deepEqual(value,comparison);
    case "not_equals": return !deepEqual(value,comparison);
    case "contains":
      if (Array.isArray(value)) return value.some(item=>deepEqual(item,comparison));
      return typeof value==="string" && typeof comparison==="string" && value.includes(comparison);
    case "not_contains":
      if (Array.isArray(value)) return !value.some(item=>deepEqual(item,comparison));
      return typeof value==="string" && typeof comparison==="string" && !value.includes(comparison);
    case "greater_than":
      return typeof value==="number" && typeof comparison==="number" && value>comparison;
    case "less_than":
      return typeof value==="number" && typeof comparison==="number" && value<comparison;
    default: return false;
  }
}

function comparisonTypeMatches(responseType,operator,value) {
  if (operator==="answered" || operator==="not_answered") return value===null || value===undefined;
  if (value===null || value===undefined) return false;
  if (["greater_than","less_than"].includes(operator)) {
    return ["integer","decimal"].includes(responseType) && typeof value==="number" && Number.isFinite(value);
  }
  if (["contains","not_contains"].includes(operator)) {
    return ["short_text","long_text","multiple_choice"].includes(responseType)
      && typeof value==="string";
  }
  switch(responseType) {
    case "integer":
    case "decimal": return typeof value==="number" && Number.isFinite(value);
    case "boolean": return typeof value==="boolean";
    case "location": return isObject(value);
    case "none": return false;
    default: return typeof value==="string";
  }
}

function validationRulesIssues(question) {
  const rules=question.validationRules ?? question.validation_rules ?? {};
  if (!isObject(rules)) return ["INVALID_QUESTION_VALIDATION_RULES"];
  for (const key of ["min","max","min_length","max_length"]) {
    if (Object.hasOwn(rules,key) && (typeof rules[key]!=="number" || !Number.isFinite(rules[key]))) {
      return ["INVALID_QUESTION_VALIDATION_RULES"];
    }
    if (["min_length","max_length"].includes(key) && Object.hasOwn(rules,key)
      && (!Number.isInteger(rules[key]) || rules[key]<0)) return ["INVALID_QUESTION_VALIDATION_RULES"];
  }
  if (typeof rules.min==="number" && typeof rules.max==="number" && rules.min>rules.max) {
    return ["INVALID_QUESTION_VALIDATION_RULES"];
  }
  if (typeof rules.min_length==="number" && typeof rules.max_length==="number" && rules.min_length>rules.max_length) {
    return ["INVALID_QUESTION_VALIDATION_RULES"];
  }
  return [];
}

function findRoutingCycles(rules) {
  const graph=new Map();
  for (const rule of rules) {
    if (!graph.has(rule.sourceQuestionId)) graph.set(rule.sourceQuestionId,[]);
    graph.get(rule.sourceQuestionId).push(rule.targetQuestionId);
  }
  const visiting=new Set(),visited=new Set(),cycles=new Set();
  function visit(node,path) {
    if (visiting.has(node)) {
      const start=path.indexOf(node);
      for (const id of path.slice(start)) cycles.add(id);
      return;
    }
    if (visited.has(node)) return;
    visiting.add(node);
    for (const next of graph.get(node)??[]) visit(next,[...path,node]);
    visiting.delete(node);
    visited.add(node);
  }
  for (const node of graph.keys()) visit(node,[]);
  return [...cycles];
}

export function validateResearchQuestionnaireDefinition(definition) {
  const issues=[];
  const questions=definition?.questions;
  const rules=definition?.rules??[];
  if (!Array.isArray(questions) || questions.length===0) {
    return [issue("QUESTIONNAIRE_QUESTIONS_REQUIRED",null,null,"At least one question is required.")];
  }
  if (!Array.isArray(rules)) return [issue("QUESTIONNAIRE_RULES_INVALID")];

  const byId=new Map(),byCode=new Map();
  for (const question of questions) {
    const id=question?.id;
    const code=question?.questionCode??question?.question_code;
    const responseType=question?.responseType??question?.response_type;
    const classification=question?.storageClassification??question?.storage_classification
      ??(question?.isSensitive??question?.is_sensitive?"sensitive_encrypted":"protected_encrypted");
    const sensitive=question?.isSensitive??question?.is_sensitive??false;
    const required=question?.isRequired??question?.is_required??false;
    const allowPrefer=question?.allowPreferNotToAnswer??question?.allow_prefer_not_to_answer??true;
    const reason=question?.sensitivityReason??question?.sensitivity_reason;
    const order=question?.displayOrder??question?.display_order;
    if (typeof id!=="string" || !id.trim() || byId.has(id)) {
      issues.push(issue("DUPLICATE_OR_INVALID_QUESTION_ID",code??null));
    } else byId.set(id,question);
    if (typeof code!=="string" || !code.trim() || byCode.has(code)) {
      issues.push(issue("DUPLICATE_OR_INVALID_QUESTION_CODE",code??null));
    } else byCode.set(code,question);
    if (!RESPONSE_TYPES.has(responseType)) issues.push(issue("INVALID_RESPONSE_TYPE",code??null));
    if (typeof sensitive!=="boolean") issues.push(issue("INVALID_SENSITIVITY_FLAG",code??null));
    if (typeof required!=="boolean") issues.push(issue("INVALID_REQUIRED_FLAG",code??null));
    if (typeof allowPrefer!=="boolean") issues.push(issue("INVALID_DECLINE_FLAG",code??null));
    if (!Number.isInteger(order)) issues.push(issue("INVALID_QUESTION_DISPLAY_ORDER",code??null));
    if (!STORAGE_CLASSES.has(classification)) issues.push(issue("INVALID_STORAGE_CLASSIFICATION",code??null));
    if (sensitive && (!reason || !String(reason).trim())) {
      issues.push(issue("SENSITIVE_QUESTION_JUSTIFICATION_REQUIRED",code??null));
    }
    if (sensitive && required) issues.push(issue("SENSITIVE_QUESTION_CANNOT_BE_REQUIRED",code??null));
    if (sensitive && !allowPrefer) issues.push(issue("SENSITIVE_QUESTION_MUST_ALLOW_DECLINE",code??null));
    if (sensitive && classification!=="sensitive_encrypted") {
      issues.push(issue("SENSITIVE_QUESTION_MUST_BE_ENCRYPTED",code??null));
    }
    if (!sensitive && classification==="sensitive_encrypted") {
      issues.push(issue("SENSITIVE_CLASSIFICATION_REQUIRES_SENSITIVE_FLAG",code??null));
    }
    if (classification==="aggregate_safe" && (sensitive || !AGGREGATE_SAFE_TYPES.has(responseType))) {
      issues.push(issue("QUESTION_NOT_ELIGIBLE_FOR_AGGREGATE_SAFE_STORAGE",code??null));
    }
    const category=question?.sensitivityCategory??question?.sensitivity_category;
    if (category && SENSITIVE_CATEGORIES.has(category) && !sensitive) {
      issues.push(issue("SENSITIVE_CATEGORY_REQUIRES_PRIVACY_CLASSIFICATION",code??null));
    }
    if (responseType==="none" && required) issues.push(issue("REQUIRED_NON_RESPONSE_QUESTION",code??null));
    if (["single_choice","multiple_choice"].includes(responseType)) {
      const options=question.options;
      const active=Array.isArray(options)?options.filter(option=>option.isActive!==false&&option.is_active!==false):[];
      if (!active.length) issues.push(issue("CHOICE_OPTIONS_REQUIRED",code??null));
      const optionCodes=new Set();
      for (const option of active) {
        const optionCode=option.optionCode??option.option_code;
        if (!optionCode || optionCodes.has(optionCode)) issues.push(issue("DUPLICATE_OR_INVALID_OPTION_CODE",code??null));
        const optionLabel=option.optionLabel??option.option_label??option.label;
        if (typeof optionLabel!=="string" || !optionLabel.trim()) issues.push(issue("CHOICE_OPTION_LABEL_REQUIRED",code??null));
        optionCodes.add(optionCode);
      }
    }
    for (const codeIssue of validationRulesIssues(question)) issues.push(issue(codeIssue,code??null));
  }

  const ruleSignatures=new Set();
  const skipCount=new Map();
  for (const rule of rules) {
    const source=byId.get(rule?.sourceQuestionId??rule?.source_question_id);
    const target=byId.get(rule?.targetQuestionId??rule?.target_question_id);
    const sourceId=rule?.sourceQuestionId??rule?.source_question_id;
    const targetId=rule?.targetQuestionId??rule?.target_question_id;
    const ruleType=rule?.ruleType??rule?.rule_type;
    const operator=rule?.operator;
    const comparison=rule?.comparisonValue??rule?.comparison_value??null;
    const ruleId=rule?.id??null;
    const sourceCode=source?.questionCode??source?.question_code??null;
    if (!source || !target) {
      issues.push(issue("RULE_QUESTION_REFERENCE_INVALID",sourceCode,ruleId));
      continue;
    }
    if (sourceId===targetId) issues.push(issue("RULE_SELF_REFERENCE",sourceCode,ruleId));
    if (!RULE_TYPES.has(ruleType)) issues.push(issue("INVALID_RULE_TYPE",sourceCode,ruleId));
    if (!OPERATORS.has(operator)) issues.push(issue("INVALID_RULE_OPERATOR",sourceCode,ruleId));
    if (source.isSensitive??source.is_sensitive) {
      issues.push(issue("SENSITIVE_SOURCE_NOT_ALLOWED",sourceCode,ruleId));
    }
    if (ruleType==="require" && (target.isSensitive??target.is_sensitive)) {
      issues.push(issue("SENSITIVE_QUESTION_CANNOT_BE_REQUIRED",target.questionCode??target.question_code,ruleId));
    }
    const sourceType=source.responseType??source.response_type;
    if (["greater_than","less_than"].includes(operator) && !["integer","decimal"].includes(sourceType)) {
      issues.push(issue("INVALID_OPERATOR_FOR_QUESTION_TYPE",sourceCode,ruleId));
    }
    if (["contains","not_contains"].includes(operator) && !["short_text","long_text","multiple_choice"].includes(sourceType)) {
      issues.push(issue("INVALID_OPERATOR_FOR_QUESTION_TYPE",sourceCode,ruleId));
    }
    if (sourceType==="none" && !["answered","not_answered"].includes(operator)) {
      issues.push(issue("INVALID_OPERATOR_FOR_QUESTION_TYPE",sourceCode,ruleId));
    }
    if (!comparisonTypeMatches(sourceType,operator,comparison)) {
      issues.push(issue("INVALID_COMPARISON_VALUE",sourceCode,ruleId));
    }
    if (ruleType==="skip_to") {
      skipCount.set(sourceId,(skipCount.get(sourceId)??0)+1);
      const sourceOrder=source.displayOrder??source.display_order;
      const targetOrder=target.displayOrder??target.display_order;
      if (!(targetOrder>sourceOrder)) issues.push(issue("SKIP_TARGET_NOT_LATER",sourceCode,ruleId));
    }
    const signature=JSON.stringify([sourceId,targetId,ruleType,operator,stableValue(comparison)]);
    if (ruleSignatures.has(signature)) issues.push(issue("DUPLICATE_QUESTION_RULE",sourceCode,ruleId));
    ruleSignatures.add(signature);
  }
  for (const [sourceId,count] of skipCount) {
    if (count>1) {
      const source=byId.get(sourceId);
      issues.push(issue("MULTIPLE_SKIP_TARGETS",source?.questionCode??source?.question_code??null));
    }
  }
  for (const questionId of findRoutingCycles(rules)) {
    const question=byId.get(questionId);
    issues.push(issue("ROUTING_CYCLE",question?.questionCode??question?.question_code??null));
  }
  return issues;
}

export function evaluateResearchQuestionStates({questions,rules=[],answers={}}) {
  if (!Array.isArray(questions) || !Array.isArray(rules)) {
    throw new TypeError("INVALID_RESEARCH_QUESTION_ROUTE_INPUT");
  }
  const byId=new Map(questions.map(question=>[question.id,question]));
  const states=questions.map(question=>{
    const questionId=question.id;
    const targeted=rules.filter(rule=>(rule.targetQuestionId??rule.target_question_id)===questionId);
    const hideRules=targeted.filter(rule=>(rule.ruleType??rule.rule_type)==="hide");
    const showRules=targeted.filter(rule=>["show","follow_up"].includes(rule.ruleType??rule.rule_type));
    const requireRules=targeted.filter(rule=>(rule.ruleType??rule.rule_type)==="require");
    const visible=!hideRules.some(rule=>ruleMatches(rule,answers))
      && (showRules.length===0||showRules.some(rule=>ruleMatches(rule,answers)));
    const sensitive=question.isSensitive??question.is_sensitive??false;
    const baseRequired=question.isRequired??question.is_required??false;
    const required=visible&&!sensitive&&(baseRequired||requireRules.some(rule=>ruleMatches(rule,answers)));
    const skipRules=rules.filter(rule=>(rule.sourceQuestionId??rule.source_question_id)===questionId
      &&(rule.ruleType??rule.rule_type)==="skip_to"&&ruleMatches(rule,answers));
    const skipTarget=skipRules.map(rule=>rule.targetQuestionId??rule.target_question_id)
      .filter(id=>byId.has(id))
      .sort((left,right)=>{
        const l=byId.get(left),r=byId.get(right);
        return (l.displayOrder??l.display_order)-(r.displayOrder??r.display_order)||String(left).localeCompare(String(right));
      })[0]??null;
    return {
      questionId,
      isVisible:visible,
      isRequired:required,
      skipToQuestionId:skipTarget
    };
  });
  return states.sort((left,right)=>{
    const l=byId.get(left.questionId),r=byId.get(right.questionId);
    return (l.displayOrder??l.display_order)-(r.displayOrder??r.display_order)
      ||String(left.questionId).localeCompare(String(right.questionId));
  });
}

export function getNextResearchQuestionId(currentQuestionId,questions,states) {
  const stateById=new Map(states.map(state=>[state.questionId,state]));
  const byId=new Map(questions.map(question=>[question.id,question]));
  const current=byId.get(currentQuestionId);
  if (!current) return null;
  const currentState=stateById.get(currentQuestionId);
  const skipTarget=currentState?.skipToQuestionId;
  if (skipTarget && stateById.get(skipTarget)?.isVisible) return skipTarget;
  const currentOrder=current.displayOrder??current.display_order;
  return questions
    .filter(question=>(question.displayOrder??question.display_order)>currentOrder
      &&stateById.get(question.id)?.isVisible)
    .sort((a,b)=>(a.displayOrder??a.display_order)-(b.displayOrder??b.display_order)
      ||String(a.id).localeCompare(String(b.id)))[0]?.id??null;
}

export function validateResearchAnswer(question,answer,state) {
  if (!question || !answer || !state) return [issue("RESEARCH_ANSWER_CONTEXT_REQUIRED")];
  if (!state.isVisible) return [issue("QUESTION_NOT_ELIGIBLE",question.questionCode??question.question_code)];
  const status=answer.answerStatus??answer.answer_status;
  const value=answer.answerValue??answer.answer_value??answer.value;
  const code=question.questionCode??question.question_code;
  if (!ANSWER_STATUSES.has(status)) return [issue("INVALID_ANSWER_STATUS",code)];
  if (status!=="answered") {
    if (value!==undefined&&value!==null) return [issue("UNANSWERED_RESPONSE_MUST_NOT_CARRY_VALUE",code)];
    if (state.isRequired&&status==="skipped") return [issue("REQUIRED_QUESTION_CANNOT_BE_SKIPPED",code)];
    if (status==="prefer_not_to_answer"
      &&(question.allowPreferNotToAnswer??question.allow_prefer_not_to_answer)===false) {
      return [issue("PREFER_NOT_TO_ANSWER_NOT_ALLOWED",code)];
    }
    return [];
  }
  if (value===undefined||value===null) return [issue("ANSWER_VALUE_REQUIRED",code)];
  const type=question.responseType??question.response_type;
  const validation=question.validationRules??question.validation_rules??{};
  let valid=true;
  switch(type) {
    case "short_text":
    case "long_text": {
      const hardMax=type==="short_text"?2000:20000;
      valid=typeof value==="string"&&value.length<=hardMax
        &&(validation.min_length===undefined||value.length>=validation.min_length)
        &&(validation.max_length===undefined||value.length<=validation.max_length);
      break;
    }
    case "integer":
      valid=Number.isInteger(value)
        &&(validation.min===undefined||value>=validation.min)
        &&(validation.max===undefined||value<=validation.max);
      break;
    case "decimal":
      valid=typeof value==="number"&&Number.isFinite(value)
        &&(validation.min===undefined||value>=validation.min)
        &&(validation.max===undefined||value<=validation.max);
      break;
    case "date":
      valid=typeof value==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(value)
        &&!Number.isNaN(Date.parse(value))
        &&new Date(value).toISOString().slice(0,10)===value;
      break;
    case "boolean": valid=typeof value==="boolean"; break;
    case "single_choice": {
      const options=(question.options??[]).filter(option=>option.isActive!==false&&option.is_active!==false);
      valid=typeof value==="string"&&options.some(option=>(option.optionCode??option.option_code)===value);
      break;
    }
    case "multiple_choice": {
      const options=(question.options??[]).filter(option=>option.isActive!==false&&option.is_active!==false);
      const allowed=new Set(options.map(option=>option.optionCode??option.option_code));
      valid=Array.isArray(value)&&value.length>0&&new Set(value).size===value.length
        &&value.every(item=>typeof item==="string"&&allowed.has(item));
      break;
    }
    case "location": {
      const hasLat=Object.hasOwn(value,"lat"),hasLong=Object.hasOwn(value,"long");
      valid=isObject(value)&&hasLat===hasLong;
      if(valid&&hasLat){
        valid=typeof value.lat==="number"&&Number.isFinite(value.lat)
          &&typeof value.long==="number"&&Number.isFinite(value.long)
          &&value.lat>=-90&&value.lat<=90&&value.long>=-180&&value.long<=180;
      }
      break;
    }
    default: valid=false;
  }
  return valid?[]:[issue("ANSWER_VALUE_TYPE_INVALID",code)];
}
