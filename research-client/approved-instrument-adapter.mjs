import { validateResearchQuestionnaireDefinition } from "./questionnaire-runtime.mjs";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const DIGEST = /^[0-9a-f]{64}$/i;
const RESPONSE_TYPES = Object.freeze({
  text: "short_text",
  integer: "integer",
  decimal: "decimal",
  boolean: "boolean",
  single_choice: "single_choice",
  multi_choice: "multiple_choice",
  date: "date"
});

export class ResearchInstrumentAdapterError extends Error {
  constructor(code, issues = []) {
    super(code);
    this.name = "ResearchInstrumentAdapterError";
    this.code = code;
    this.issues = Object.freeze(issues);
  }
}

function isObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

/**
 * Convert one server-returned, independently approved current-schema instrument
 * into the isolated adaptive questionnaire runtime's in-memory definition.
 * This function creates no respondent data and performs no network or storage IO.
 */
export function adaptApprovedResearchInstrument(instrument) {
  if (!isObject(instrument)
    || typeof instrument.id !== "string" || !UUID.test(instrument.id)
    || typeof instrument.vdc_id !== "string" || !UUID.test(instrument.vdc_id)
    || typeof instrument.study_id !== "string" || !UUID.test(instrument.study_id)
    || instrument.status !== "approved"
    || typeof instrument.instrument_version !== "string" || !instrument.instrument_version.trim()
    || typeof instrument.content_digest !== "string" || !DIGEST.test(instrument.content_digest)
    || typeof instrument.created_by !== "string" || !UUID.test(instrument.created_by)
    || typeof instrument.approved_by !== "string" || !UUID.test(instrument.approved_by)
    || instrument.created_by === instrument.approved_by
    || typeof instrument.approved_at !== "string" || !Number.isFinite(Date.parse(instrument.approved_at))
    || !Array.isArray(instrument.question_schema)) {
    throw new ResearchInstrumentAdapterError("APPROVED_INSTRUMENT_METADATA_INVALID");
  }

  const questions = instrument.question_schema.map((question, index) => {
    if (!isObject(question) || typeof question.id !== "string" || !Object.hasOwn(RESPONSE_TYPES, question.type)) {
      throw new ResearchInstrumentAdapterError("APPROVED_INSTRUMENT_QUESTION_SCHEMA_INVALID");
    }
    const options = question.options;
    if (options !== undefined && !Array.isArray(options)) {
      throw new ResearchInstrumentAdapterError("APPROVED_INSTRUMENT_OPTIONS_INVALID");
    }
    return {
      id: question.id,
      questionCode: question.id?.toUpperCase(),
      displayOrder: index + 1,
      responseType: RESPONSE_TYPES[question.type],
      isRequired: question.required,
      isSensitive: question.is_sensitive,
      storageClassification: question.storage_classification,
      sensitivityCategory: question.sensitivity_category ?? null,
      sensitivityReason: question.sensitivity_reason ?? null,
      allowPreferNotToAnswer: question.allow_prefer_not_to_answer,
      validationRules: question.validation_rules ?? {},
      options: (options ?? []).map((label, optionIndex) => ({
        optionCode: "option_" + (optionIndex + 1),
        optionLabel: label,
        isActive: true
      }))
    };
  });

  const issues = validateResearchQuestionnaireDefinition({ questions, rules: [] });
  if (issues.length) {
    throw new ResearchInstrumentAdapterError(
      "APPROVED_INSTRUMENT_RUNTIME_VALIDATION_FAILED",
      issues
    );
  }

  return Object.freeze({
    instrumentId: instrument.id,
    vdcId: instrument.vdc_id,
    studyId: instrument.study_id,
    instrumentVersion: instrument.instrument_version,
    contentDigest: instrument.content_digest.toLowerCase(),
    approvedAt: instrument.approved_at,
    questions: Object.freeze(questions.map(question => Object.freeze({
      ...question,
      options: Object.freeze(question.options.map(option => Object.freeze(option)))
    }))),
    rules: Object.freeze([])
  });
}
