import test from "node:test";
import assert from "node:assert/strict";
import {
  RESEARCH_QUESTIONNAIRE_CATALOGUE,
  ADAPTIVE_OCCUPATION_QUESTIONS,
  validateResearchQuestionnaireCatalogue,
  getQuestionsForAnswers,
  buildQuestionnaireCreateArgs,
  buildQuestionnaireSaveDraftArgs
} from "../research-client/questionnaire-catalogue.mjs";

test("the Research catalogue contains 20 valid, uniquely coded questionnaire templates", () => {
  assert.equal(RESEARCH_QUESTIONNAIRE_CATALOGUE.length, 20);
  assert.deepEqual(validateResearchQuestionnaireCatalogue(), []);
  const codes = RESEARCH_QUESTIONNAIRE_CATALOGUE.map(form => form.code);
  assert.equal(new Set(codes).size, 20);
});

test("mason occupation activates construction-specific questions only", () => {
  const questions = getQuestionsForAnswers("LIVELIHOODS_OCCUPATIONS", { PRIMARY_OCCUPATION: "mason" });
  const codes = questions.map(item => item.code);
  assert.ok(codes.includes("MASON_WORK_TYPE"));
  assert.ok(codes.includes("MASON_SAFETY"));
  assert.ok(!codes.includes("FARM_CROPS"));
  assert.equal(questions.length, 10);
});

test("farmer and trader answers activate their own relevant question sets", () => {
  const farmer = getQuestionsForAnswers("LIVELIHOODS_OCCUPATIONS", { PRIMARY_OCCUPATION: "farmer" }).map(item => item.code);
  const trader = getQuestionsForAnswers("LIVELIHOODS_OCCUPATIONS", { PRIMARY_OCCUPATION: "trader" }).map(item => item.code);
  assert.ok(farmer.includes("FARM_WATER_ACCESS"));
  assert.ok(!farmer.includes("TRADE_GOODS"));
  assert.ok(trader.includes("TRADE_MARKET_ACCESS"));
  assert.ok(!trader.includes("MASON_TOOLS"));
});

test("community identity questions are disabled by default and remain optional and skippable", () => {
  const form = RESEARCH_QUESTIONNAIRE_CATALOGUE.find(item => item.code === "COMMUNITY_REPRESENTATION");
  assert.equal(form.activation, "requires_vdc_approval_and_specific_consent");
  const identity = form.questions.find(item => item.code === "VOLUNTARY_GROUP_SELF_DESCRIPTION");
  assert.equal(identity.sensitive, true);
  assert.equal(identity.required, false);
  assert.equal(identity.allowPreferNotToAnswer, true);
  assert.ok(identity.sensitivityReason);
});

test("question storage classifications keep sensitive and free-text data out of automatic aggregates", () => {
  const allQuestions = [
    ...RESEARCH_QUESTIONNAIRE_CATALOGUE.flatMap(form => form.questions),
    ...Object.values(ADAPTIVE_OCCUPATION_QUESTIONS).flat()
  ];
  const aggregateTypes = new Set(["integer", "decimal", "boolean", "single_choice", "multiple_choice", "date"]);
  for (const item of allQuestions) {
    if (item.sensitive) assert.equal(item.storageClassification, "sensitive_encrypted", item.code);
    if (item.storageClassification === "aggregate_safe") {
      assert.equal(item.sensitive, false, item.code);
      assert.ok(aggregateTypes.has(item.responseType), item.code);
    }
    if (["short_text", "long_text", "location"].includes(item.responseType)) {
      assert.notEqual(item.storageClassification, "aggregate_safe", item.code);
    }
  }
});


test("questionnaire templates compile into secure authoring RPC payloads with adaptive rules", () => {
  const form = RESEARCH_QUESTIONNAIRE_CATALOGUE.find(item => item.code === "LIVELIHOODS_OCCUPATIONS");
  const createArgs = buildQuestionnaireCreateArgs(
    "a2020202-0202-4202-8202-a20202020202", form,
    "This study is voluntary. You may skip any question or stop at any time."
  );
  assert.equal(createArgs.p_questionnaire_code, "LIVELIHOODS_OCCUPATIONS");
  const saveArgs = buildQuestionnaireSaveDraftArgs(
    "a2020202-0202-4202-8202-a20202020202",
    "d5050505-0505-4505-8505-d50505050505",
    form
  );
  const mason = saveArgs.p_questions.find(item => item.code === "MASON_WORK_TYPE");
  assert.ok(mason);
  assert.equal(mason.rules[0].sourceQuestionCode, "PRIMARY_OCCUPATION");
  assert.equal(mason.rules[0].operator, "equals");
  assert.equal(mason.rules[0].comparisonValue, "mason");
  assert.equal(mason.storageClassification, "aggregate_safe");
  assert.equal(mason.options[0].label, "Blockwork");
});

test("sensitive community representation questionnaire requires explicit approval and purpose-specific consent text", () => {
  const form = RESEARCH_QUESTIONNAIRE_CATALOGUE.find(item => item.code === "COMMUNITY_REPRESENTATION");
  assert.throws(() => buildQuestionnaireCreateArgs(
    "a2020202-0202-4202-8202-a20202020202", form,
    "This study is voluntary. You may skip any question or stop at any time."
  ), /VDC_APPROVAL_REQUIRED_FOR_THIS_QUESTIONNAIRE/);
  const args = buildQuestionnaireCreateArgs(
    "a2020202-0202-4202-8202-a20202020202", form,
    "This study is voluntary. You may skip any question or stop at any time.",
    true
  );
  assert.equal(args.p_questionnaire_code, "COMMUNITY_REPRESENTATION");
  const saveArgs = buildQuestionnaireSaveDraftArgs(
    "a2020202-0202-4202-8202-a20202020202",
    "d5050505-0505-4505-8505-d50505050505",
    form
  );
  const identity = saveArgs.p_questions.find(item => item.code === "VOLUNTARY_GROUP_SELF_DESCRIPTION");
  assert.equal(identity.storageClassification, "sensitive_encrypted");
  assert.equal(identity.required, false);
  assert.equal(identity.allowPreferNotToAnswer, true);
});

test("all adaptive question definitions use supported response types and optional answers", () => {
  const supported = new Set(["short_text", "long_text", "integer", "decimal", "date", "boolean", "single_choice", "multiple_choice", "location", "none"]);
  for (const items of Object.values(ADAPTIVE_OCCUPATION_QUESTIONS)) {
    for (const item of items) {
      assert.ok(supported.has(item.responseType), item.code);
      assert.equal(item.required, false, item.code);
      assert.equal(item.allowPreferNotToAnswer, true, item.code);
    }
  }
});
