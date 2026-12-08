import test from "node:test";
import assert from "node:assert/strict";
import {
  validateResearchQuestionnaireDefinition,
  evaluateResearchQuestionStates,
  getNextResearchQuestionId,
  validateResearchAnswer
} from "../research-client/questionnaire-runtime.mjs";

const questions=[
  {
    id:"occupation",questionCode:"OCCUPATION",displayOrder:1,responseType:"single_choice",
    isRequired:true,isSensitive:false,storageClassification:"aggregate_safe",
    options:[{optionCode:"farmer",option_label:"Farmer"},{optionCode:"mason",option_label:"Mason"},{optionCode:"trader",option_label:"Trader"},{optionCode:"other",option_label:"Other"}]
  },
  {
    id:"trade",questionCode:"TRADE_SPECIALISM",displayOrder:2,responseType:"short_text",
    isRequired:false,isSensitive:false,storageClassification:"protected_encrypted",
    validationRules:{max_length:120}
  },
  {
    id:"building",questionCode:"CONSTRUCTION_WORK",displayOrder:3,responseType:"multiple_choice",
    isRequired:false,isSensitive:false,storageClassification:"aggregate_safe",
    options:[{optionCode:"masonry",option_label:"Masonry"},{optionCode:"roofing",option_label:"Roofing"},{optionCode:"finishing",option_label:"Finishing"}]
  },
  {
    id:"religion",questionCode:"OPTIONAL_COMMUNITY_AFFILIATION",displayOrder:4,responseType:"single_choice",
    isRequired:false,isSensitive:true,sensitivityCategory:"religion",
    sensitivityReason:"Only if an independently approved study demonstrates a necessary community-service planning purpose.",
    allowPreferNotToAnswer:true,storageClassification:"sensitive_encrypted",
    options:[{optionCode:"choice_a",option_label:"Choice A"},{optionCode:"choice_b",option_label:"Choice B"}]
  },
  {
    id:"closing",questionCode:"CLOSING_NOTE",displayOrder:5,responseType:"short_text",
    isRequired:false,isSensitive:false,storageClassification:"protected_encrypted"
  }
];
const rules=[
  {id:"r1",sourceQuestionId:"occupation",targetQuestionId:"trade",ruleType:"show",operator:"equals",comparisonValue:"mason"},
  {id:"r2",sourceQuestionId:"occupation",targetQuestionId:"building",ruleType:"follow_up",operator:"equals",comparisonValue:"mason"},
  {id:"r3",sourceQuestionId:"occupation",targetQuestionId:"closing",ruleType:"skip_to",operator:"equals",comparisonValue:"farmer"}
];

test("mason answer reveals construction-specific follow-up questions",()=>{
  const states=evaluateResearchQuestionStates({
    questions,rules,
    answers:{occupation:{answer_status:"answered",answer_value:"mason"}}
  });
  const visible=new Set(states.filter(state=>state.isVisible).map(state=>state.questionId));
  assert.ok(visible.has("occupation"));
  assert.ok(visible.has("trade"));
  assert.ok(visible.has("building"));
  assert.ok(visible.has("closing"));
  assert.equal(states.find(state=>state.questionId==="trade").isRequired,false);
});

test("non-mason answer hides construction follow-ups and skip-to routes forward",()=>{
  const answers={occupation:{answer_status:"answered",answer_value:"farmer"}};
  const states=evaluateResearchQuestionStates({questions,rules,answers});
  assert.equal(states.find(state=>state.questionId==="trade").isVisible,false);
  assert.equal(states.find(state=>state.questionId==="building").isVisible,false);
  assert.equal(states.find(state=>state.questionId==="occupation").skipToQuestionId,"closing");
  assert.equal(getNextResearchQuestionId("occupation",questions,states),"closing");
});

test("hide rules override show rules and conditional requirements apply only to visible non-sensitive questions",()=>{
  const localRules=[
    {sourceQuestionId:"occupation",targetQuestionId:"trade",ruleType:"show",operator:"answered"},
    {sourceQuestionId:"occupation",targetQuestionId:"trade",ruleType:"hide",operator:"equals",comparisonValue:"farmer"},
    {sourceQuestionId:"occupation",targetQuestionId:"building",ruleType:"require",operator:"equals",comparisonValue:"mason"},
    {sourceQuestionId:"occupation",targetQuestionId:"religion",ruleType:"require",operator:"equals",comparisonValue:"mason"}
  ];
  const states=evaluateResearchQuestionStates({
    questions,rules:localRules,
    answers:{occupation:{answer_status:"answered",answer_value:"farmer"}}
  });
  assert.equal(states.find(state=>state.questionId==="trade").isVisible,false);
  assert.equal(states.find(state=>state.questionId==="building").isRequired,false);
  const mason=evaluateResearchQuestionStates({
    questions,rules:localRules,
    answers:{occupation:{answer_status:"answered",answer_value:"mason"}}
  });
  assert.equal(mason.find(state=>state.questionId==="building").isRequired,true);
  assert.equal(mason.find(state=>state.questionId==="religion").isRequired,false);
});

test("route evaluator accepts server snake_case rule records and object comparisons",()=>{
  const q=[
    {id:"source",displayOrder:1,responseType:"location"},
    {id:"target",displayOrder:2,responseType:"short_text"}
  ];
  const r=[{source_question_id:"source",target_question_id:"target",rule_type:"show",operator:"equals",comparison_value:{lat:13.4,long:-16.6}}];
  const states=evaluateResearchQuestionStates({
    questions:q,rules:r,
    answers:{source:{answer_status:"answered",answer_value:{long:-16.6,lat:13.4}}}
  });
  assert.equal(states.find(state=>state.questionId==="target").isVisible,true);
});

test("adaptive rule operators cover numeric ranges, choices, contains and unanswered states",()=>{
  const localQuestions=[
    {id:"size",questionCode:"SIZE",displayOrder:1,responseType:"integer"},
    {id:"occupation",questionCode:"OCC",displayOrder:2,responseType:"single_choice"},
    {id:"skills",questionCode:"SKILLS",displayOrder:3,responseType:"multiple_choice"},
    {id:"missing",questionCode:"MISSING",displayOrder:4,responseType:"short_text"},
    {id:"over5",questionCode:"OVER5",displayOrder:5,responseType:"short_text"},
    {id:"under10",questionCode:"UNDER10",displayOrder:6,responseType:"short_text"},
    {id:"notFarmer",questionCode:"NOTFARMER",displayOrder:7,responseType:"short_text"},
    {id:"hasMasonry",questionCode:"HASMASONRY",displayOrder:8,responseType:"short_text"},
    {id:"noRoofing",questionCode:"NOROOFING",displayOrder:9,responseType:"short_text"},
    {id:"missingFollowup",questionCode:"MISSINGFOLLOWUP",displayOrder:10,responseType:"short_text"}
  ];
  const localRules=[
    {sourceQuestionId:"size",targetQuestionId:"over5",ruleType:"show",operator:"greater_than",comparisonValue:5},
    {sourceQuestionId:"size",targetQuestionId:"under10",ruleType:"show",operator:"less_than",comparisonValue:10},
    {sourceQuestionId:"occupation",targetQuestionId:"notFarmer",ruleType:"show",operator:"not_equals",comparisonValue:"farmer"},
    {sourceQuestionId:"skills",targetQuestionId:"hasMasonry",ruleType:"show",operator:"contains",comparisonValue:"masonry"},
    {sourceQuestionId:"skills",targetQuestionId:"noRoofing",ruleType:"show",operator:"not_contains",comparisonValue:"roofing"},
    {sourceQuestionId:"missing",targetQuestionId:"missingFollowup",ruleType:"show",operator:"not_answered"}
  ];
  const states=evaluateResearchQuestionStates({
    questions:localQuestions,rules:localRules,
    answers:{
      size:{answer_status:"answered",answer_value:7},
      occupation:{answer_status:"answered",answer_value:"mason"},
      skills:{answer_status:"answered",answer_value:["masonry"]}
    }
  });
  const visible=new Set(states.filter(state=>state.isVisible).map(state=>state.questionId));
  for(const id of ["over5","under10","notFarmer","hasMasonry","noRoofing","missingFollowup"])assert.ok(visible.has(id),id);
});

test("questionnaire validation enforces optional encrypted sensitive questions and justified sensitive categories",()=>{
  assert.deepEqual(validateResearchQuestionnaireDefinition({questions,rules}),[]);
  const invalid=questions.map(question=>({...question}));
  invalid[3]={...invalid[3],isRequired:true,storageClassification:"aggregate_safe",allowPreferNotToAnswer:false};
  const issues=validateResearchQuestionnaireDefinition({questions:invalid,rules});
  const codes=new Set(issues.map(item=>item.issueCode));
  assert.ok(codes.has("SENSITIVE_QUESTION_CANNOT_BE_REQUIRED"));
  assert.ok(codes.has("SENSITIVE_QUESTION_MUST_ALLOW_DECLINE"));
  assert.ok(codes.has("SENSITIVE_QUESTION_MUST_BE_ENCRYPTED"));
  const unclassified=questions.map(question=>({...question}));
  unclassified[3]={...unclassified[3],isSensitive:false,isRequired:false,
    storageClassification:"protected_encrypted",sensitivityReason:null,allowPreferNotToAnswer:true};
  assert.ok(validateResearchQuestionnaireDefinition({questions:unclassified,rules})
    .some(item=>item.issueCode==="SENSITIVE_CATEGORY_REQUIRES_PRIVACY_CLASSIFICATION"));
});

test("questionnaire validation rejects sensitive routing sources, invalid skip routes and cycles",()=>{
  const localQuestions=[
    {...questions[0],id:"a",questionCode:"A",displayOrder:1},
    {...questions[1],id:"b",questionCode:"B",displayOrder:2},
    {...questions[3],id:"c",questionCode:"C",displayOrder:3}
  ];
  const localRules=[
    {id:"r1",sourceQuestionId:"c",targetQuestionId:"a",ruleType:"show",operator:"answered"},
    {id:"r2",sourceQuestionId:"b",targetQuestionId:"a",ruleType:"skip_to",operator:"answered"},
    {id:"r3",sourceQuestionId:"a",targetQuestionId:"b",ruleType:"show",operator:"answered"}
  ];
  const issues=validateResearchQuestionnaireDefinition({questions:localQuestions,rules:localRules});
  const codes=new Set(issues.map(item=>item.issueCode));
  assert.ok(codes.has("SENSITIVE_SOURCE_NOT_ALLOWED"));
  assert.ok(codes.has("SKIP_TARGET_NOT_LATER"));
  assert.ok(codes.has("ROUTING_CYCLE"));
});

test("aggregate-safe storage is limited to suitable closed-choice or boolean questions",()=>{
  const invalid=[{id:"q",questionCode:"FREE_TEXT",displayOrder:1,responseType:"short_text",
    isRequired:false,isSensitive:false,storageClassification:"aggregate_safe"}];
  const issues=validateResearchQuestionnaireDefinition({questions:invalid,rules:[]});
  assert.ok(issues.some(item=>item.issueCode==="QUESTION_NOT_ELIGIBLE_FOR_AGGREGATE_SAFE_STORAGE"));
});

test("answer validation matches server data types, choice options, dates and location coordinates",()=>{
  const shortText=questions[1];
  assert.deepEqual(validateResearchAnswer(shortText,{answerStatus:"answered",value:"bricklayer"},{isVisible:true,isRequired:false}),[]);
  assert.equal(validateResearchAnswer(shortText,{answerStatus:"answered",value:7},{isVisible:true,isRequired:false})[0].issueCode,"ANSWER_VALUE_TYPE_INVALID");
  const dateQuestion={id:"date",questionCode:"DATE",responseType:"date",validationRules:{}};
  assert.equal(validateResearchAnswer(dateQuestion,{answerStatus:"answered",value:"2026-02-31"},{isVisible:true})[0].issueCode,"ANSWER_VALUE_TYPE_INVALID");
  const location={id:"loc",questionCode:"LOC",responseType:"location"};
  assert.deepEqual(validateResearchAnswer(location,{answerStatus:"answered",value:{lat:13.4,long:-16.6}},{isVisible:true}),[]);
  assert.equal(validateResearchAnswer(location,{answerStatus:"answered",value:{lat:13.4}},{isVisible:true})[0].issueCode,"ANSWER_VALUE_TYPE_INVALID");
  const choices=questions[2];
  assert.deepEqual(validateResearchAnswer(choices,{answerStatus:"answered",value:["masonry","roofing"]},{isVisible:true}),[]);
  assert.equal(validateResearchAnswer(choices,{answerStatus:"answered",value:["masonry","masonry"]},{isVisible:true})[0].issueCode,"ANSWER_VALUE_TYPE_INVALID");
});

test("sensitive respondents may decline, but hidden questions cannot be answered",()=>{
  const sensitive=questions[3];
  assert.deepEqual(validateResearchAnswer(sensitive,{answerStatus:"prefer_not_to_answer"},{isVisible:true,isRequired:false}),[]);
  assert.equal(validateResearchAnswer(sensitive,{answerStatus:"answered",value:"choice_a"},{isVisible:false})[0].issueCode,"QUESTION_NOT_ELIGIBLE");
});
