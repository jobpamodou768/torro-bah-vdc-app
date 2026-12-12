/**
 * Append-only, tamper-evident Research calculation history primitives.
 *
 * Produces hash-linked receipts for already-completed aggregate calculations.
 * Persistence, actor authentication, authorization, trusted timestamps and
 * database immutability must be enforced by the backend; this module alone
 * does not provide those controls.
 */

const HASH_HEX = /^[0-9a-f]{64}$/;
const GENESIS = "0".repeat(64);

function canonical(value) {
  if (value === null || typeof value === "string" || typeof value === "boolean") {
    return JSON.stringify(value);
  }
  if (typeof value === "number") {
    if (!Number.isFinite(value)) throw new TypeError("History values must contain finite numbers only");
    return JSON.stringify(value);
  }
  if (Array.isArray(value)) return "[" + value.map(canonical).join(",") + "]";
  if (typeof value === "object") {
    const proto = Object.getPrototypeOf(value);
    if (proto !== Object.prototype && proto !== null) {
      throw new TypeError("History values must use plain objects");
    }
    const keys = Object.keys(value).sort();
    return "{" + keys.map((key) => JSON.stringify(key) + ":" + canonical(value[key])).join(",") + "}";
  }
  throw new TypeError("History values cannot contain undefined, functions, symbols or bigints");
}

async function sha256(value) {
  if (!globalThis.crypto?.subtle) {
    throw new Error("Web Crypto SHA-256 is required to create or verify calculation history");
  }
  const bytes = new TextEncoder().encode(value);
  const digest = await globalThis.crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
}

function requireText(value, name) {
  if (typeof value !== "string" || !value.trim()) throw new TypeError(name + " is required");
  return value;
}

function validateReceipt(receipt) {
  if (!receipt || typeof receipt !== "object"
    || typeof receipt.indicatorId !== "string" || !receipt.indicatorId.trim()
    || typeof receipt.indicatorVersionId !== "string" || !receipt.indicatorVersionId.trim()
    || typeof receipt.definitionDigest !== "string" || !HASH_HEX.test(receipt.definitionDigest)
    || !["count", "ratio"].includes(receipt.operation)
    || !Number.isSafeInteger(receipt.numeratorCount) || receipt.numeratorCount < 0
    || (receipt.operation === "ratio" && (!Number.isSafeInteger(receipt.denominatorCount) || receipt.denominatorCount < 1))
    || !Array.isArray(receipt.sourceBindings) || receipt.sourceBindings.length === 0) {
    throw new TypeError("Calculation receipt is incomplete or invalid");
  }
  return receipt;
}

export async function createCalculationHistoryEntry({
  calculationReceipt,
  qualityAssessment,
  sequence,
  previousHash = GENESIS,
  recordedAt,
  actorId
}) {
  const receipt = validateReceipt(calculationReceipt);
  if (!Number.isSafeInteger(sequence) || sequence < 1) {
    throw new TypeError("History sequence must be a positive safe integer");
  }
  if (sequence === 1 && previousHash !== GENESIS) {
    throw new TypeError("The first history entry must use the genesis hash");
  }
  if (sequence > 1 && !HASH_HEX.test(previousHash)) {
    throw new TypeError("A subsequent history entry requires the previous entry hash");
  }
  requireText(recordedAt, "recordedAt");
  if (!Number.isFinite(Date.parse(recordedAt)) || new Date(recordedAt).toISOString() !== recordedAt) {
    throw new TypeError("recordedAt must be a canonical ISO 8601 UTC timestamp");
  }
  requireText(actorId, "actorId");

  let qualityReference = null;
  if (qualityAssessment !== undefined && qualityAssessment !== null) {
    if (qualityAssessment.overallStatus !== "pass"
      || typeof qualityAssessment.qualityPolicyId !== "string"
      || qualityAssessment.assessmentVersion !== "research-data-quality-v1"
      || typeof qualityAssessment.qualityPolicyDigest !== "string"
      || !HASH_HEX.test(qualityAssessment.qualityPolicyDigest)
      || !Array.isArray(qualityAssessment.results)) {
      throw new TypeError("Only a passing quality assessment with approved policy lineage can be linked");
    }
    qualityReference = Object.freeze({
      assessmentVersion: qualityAssessment.assessmentVersion,
      assessmentDigest: await sha256(canonical(qualityAssessment)),
      qualityPolicyId: qualityAssessment.qualityPolicyId,
      qualityPolicyDigest: qualityAssessment.qualityPolicyDigest
    });
  }

  const body = Object.freeze({
    historyVersion: "research-calculation-history-v1",
    sequence,
    previousHash,
    recordedAt,
    actorId,
    indicatorId: receipt.indicatorId,
    indicatorVersionId: receipt.indicatorVersionId,
    definitionDigest: receipt.definitionDigest,
    calculationReceipt: receipt,
    qualityReference
  });
  const entryHash = await sha256(canonical(body));
  return Object.freeze({ ...body, entryHash });
}

export async function verifyCalculationHistory(entries) {
  if (!Array.isArray(entries)) throw new TypeError("History entries must be an array");
  let previousHash = GENESIS;
  const errors = [];
  for (let index = 0; index < entries.length; index += 1) {
    const entry = entries[index];
    const expectedSequence = index + 1;
    if (!entry || entry.sequence !== expectedSequence) {
      errors.push({ index, reason: "sequence_mismatch" });
      break;
    }
    if (entry.previousHash !== previousHash) {
      errors.push({ index, reason: "previous_hash_mismatch" });
      break;
    }
    if (typeof entry.entryHash !== "string" || !HASH_HEX.test(entry.entryHash)) {
      errors.push({ index, reason: "entry_hash_invalid" });
      break;
    }
    const { entryHash, ...body } = entry;
    const expectedHash = await sha256(canonical(body));
    if (entryHash !== expectedHash) {
      errors.push({ index, reason: "entry_content_tampered" });
      break;
    }
    previousHash = entryHash;
  }
  return Object.freeze({
    valid: errors.length === 0,
    verifiedEntries: errors.length === 0 ? entries.length : errors[0].index,
    latestHash: previousHash,
    errors: Object.freeze(errors.map((error) => Object.freeze(error)))
  });
}
