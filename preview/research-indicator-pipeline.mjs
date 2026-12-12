/**
 * Controlled orchestration for aggregate Research indicator calculations.
 *
 * This composes approved source lineage, quality assessment, deterministic
 * calculation and hash-linked history. Inputs must already be obtained by a
 * permission-checked backend. It does not fetch or persist data, authenticate
 * the actor, authorize a VDC, or enable fieldwork/publication.
 */
import { assessResearchDataQuality } from "./research-data-quality.mjs";
import { calculateResearchIndicator } from "./research-indicator-calculation.mjs";
import { createCalculationHistoryEntry } from "./research-calculation-history.mjs";

function sameSource(binding, qualitySource) {
  return binding.id === qualitySource.bindingId
    && binding.instrumentId === qualitySource.instrumentId
    && binding.instrumentVersion === qualitySource.instrumentVersion
    && binding.instrumentDigest === qualitySource.instrumentDigest
    && binding.questionId === qualitySource.questionId;
}

export async function runResearchIndicatorPipeline({
  qualityPolicy,
  questionResults,
  indicatorVersion,
  sourceBindings,
  numeratorCount,
  denominatorCount,
  history
}) {
  const qualityAssessment = assessResearchDataQuality({ qualityPolicy, questionResults });
  if (qualityAssessment.overallStatus !== "pass") {
    throw new Error("Calculation blocked: the approved data-quality policy was not satisfied");
  }
  if (!Array.isArray(sourceBindings) || sourceBindings.length === 0) {
    throw new TypeError("Approved indicator source bindings are required");
  }

  for (const binding of sourceBindings) {
    const matched = qualityAssessment.results.find((result) => sameSource(binding, result.source));
    if (!matched) {
      throw new Error("Calculation blocked: an indicator source is missing from the passing quality assessment");
    }
  }

  const calculationReceipt = calculateResearchIndicator({
    indicatorVersion,
    sourceBindings,
    numeratorCount,
    denominatorCount
  });

  if (!history || typeof history !== "object") {
    throw new TypeError("Trusted history metadata is required to issue a calculation receipt");
  }
  const historyEntry = await createCalculationHistoryEntry({
    calculationReceipt,
    qualityAssessment,
    sequence: history.sequence,
    previousHash: history.previousHash,
    recordedAt: history.recordedAt,
    actorId: history.actorId
  });

  return Object.freeze({
    pipelineVersion: "research-indicator-pipeline-v1",
    status: "calculated_and_recorded",
    qualityAssessment,
    calculationReceipt,
    historyEntry
  });
}
