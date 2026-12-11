import {
  readResearchOfflineItem,
  listResearchOfflineQueue,
  signResearchOfflineDeviceEnvelope,
  updateResearchOfflineQueueStatus,
  removeAcceptedResearchOfflineItem,
  retireResearchOfflineDeviceKeyAfterReconciliation,
  listResearchOfflineKeyTransitions,
  listResearchOfflineMigrationTargets,
  acquireResearchOfflineQueueLease,
  releaseResearchOfflineQueueLease,
} from "./research-offline-queue.mjs";
import { canonicalizeResearchEnvelope } from "./research-device-crypto.mjs";

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

function hex(bytes) {
  return [...bytes].map((value) => value.toString(16).padStart(2, "0")).join("");
}

function normalizeHex(value) {
  return String(value ?? "").replace(/^\\x/, "").toLowerCase();
}

async function payloadDigest(cryptoImpl, answers) {
  const bytes = new TextEncoder().encode(canonicalizeResearchEnvelope(answers));
  return hex(new Uint8Array(await cryptoImpl.subtle.digest("SHA-256", bytes)));
}

function isUuid(value) {
  return typeof value === "string"
    && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);
}

function safeErrorCode(value) {
  const normalized = String(value ?? "SYNC_REQUEST_FAILED")
    .toUpperCase().replace(/[^A-Z0-9_]/g, "_").replace(/_+/g, "_").slice(0, 80);
  return normalized || "SYNC_REQUEST_FAILED";
}

function validatePayload(value) {
  assert(value && typeof value === "object" && value.schema_version === 1,
    "OFFLINE_SYNC_PAYLOAD_VERSION_INVALID");
  assert(isUuid(value.interview_id), "OFFLINE_SYNC_INTERVIEW_BINDING_MISSING");
  assert(Number.isSafeInteger(value.expected_revision) && value.expected_revision >= 1,
    "OFFLINE_SYNC_REVISION_INVALID");
  assert(Array.isArray(value.answers) && value.answers.length >= 1 && value.answers.length <= 100,
    "OFFLINE_SYNC_ANSWERS_INVALID");
  return value;
}

function validateReceipt(receipt, identity, queueItemId, interviewId, expectedRevision, digest, expectedChallengeId = null, expectedSavedCount = null) {
  assert(receipt && receipt.receipt_version === 1 && receipt.status === "accepted",
    "SYNC_RECEIPT_STATUS_INVALID");
  assert(receipt.batch_id === queueItemId, "SYNC_RECEIPT_BATCH_BINDING_INVALID");
  assert(receipt.device_id === identity.device_id, "SYNC_RECEIPT_DEVICE_BINDING_INVALID");
  assert(receipt.interview_id === interviewId, "SYNC_RECEIPT_INTERVIEW_BINDING_INVALID");
  assert(receipt.payload_sha256 === digest, "SYNC_RECEIPT_DIGEST_BINDING_INVALID");
  assert(receipt.previous_revision === expectedRevision
    && receipt.new_revision === expectedRevision + 1, "SYNC_RECEIPT_REVISION_BINDING_INVALID");
  assert(Number.isSafeInteger(receipt.saved_count) && receipt.saved_count >= 0,
    "SYNC_RECEIPT_COUNT_INVALID");
  assert(typeof receipt.challenge_id === "string" && receipt.challenge_id.length > 0,
    "SYNC_RECEIPT_CHALLENGE_BINDING_MISSING");
  if (expectedChallengeId !== null) {
    assert(receipt.challenge_id === expectedChallengeId, "SYNC_RECEIPT_CHALLENGE_BINDING_INVALID");
  }
  if (expectedSavedCount !== null) {
    assert(receipt.saved_count === expectedSavedCount, "SYNC_RECEIPT_COUNT_BINDING_INVALID");
  }
  assert(typeof receipt.accepted_at === "string" && Number.isFinite(Date.parse(receipt.accepted_at)),
    "SYNC_RECEIPT_TIMESTAMP_INVALID");
  return receipt;
}

async function errorCode(error) {
  let value = error?.message || "SYNC_REQUEST_FAILED";
  const context = error?.context;
  if (context && typeof context.clone === "function") {
    try {
      const body = await context.clone().json();
      if (typeof body?.error === "string") value = body.error;
    } catch { /* retain the SDK error message */ }
  }
  const normalized = String(value).toUpperCase().replace(/[^A-Z0-9_]/g, "_").slice(0, 80);
  return /^[A-Z0-9_]{1,80}$/.test(normalized) ? normalized : "SYNC_REQUEST_FAILED";
}

async function invokeGateway(client, route, body) {
  if (!client?.functions?.invoke) throw new Error("DEVICE_GATEWAY_CLIENT_UNAVAILABLE");
  const { data, error } = await client.functions.invoke(
    "research-device-gateway/" + route, { body },
  );
  if (error) throw new Error(await errorCode(error));
  if (!data || typeof data !== "object") throw new Error("SYNC_GATEWAY_RESPONSE_INVALID");
  return data;
}

async function findAcceptedReceipt({ client, identity, queueItemId, interviewId, expectedRevision, digest }) {
  const { data, error } = await client.from("research_device_sync_batches")
    .select("batch_id,payload_sha256,receipt_data")
    .eq("device_registration_id", identity.device_id)
    .eq("user_id", identity.user_id)
    .eq("batch_id", queueItemId)
    .maybeSingle();
  if (error) throw new Error("SYNC_RECEIPT_LOOKUP_FAILED");
  if (!data) return null;
  assert(normalizeHex(data.payload_sha256) === digest, "SYNC_BATCH_ID_PAYLOAD_CONFLICT");
  return validateReceipt(
    data.receipt_data, identity, queueItemId, interviewId, expectedRevision, digest,
  );
}

async function removeAcceptedItemWithServerReceipt({
  client, identity, queue_item_id, cryptoImpl, indexedDBImpl,
}) {
  const removal = await removeAcceptedResearchOfflineItem({
    identity, queue_item_id, cryptoImpl, indexedDBImpl,
    verifyServerReceipt: ({ device_id, batch_id }) => invokeGateway(
      client, "sync/receipt/verify", { device_id, batch_id },
    ),
  });
  if (!removal.retained_for_key_retirement) {
    return { ...removal, retirement_status: "not_required" };
  }
  const results = await retryPendingResearchDeviceKeyRetirements({
    client, identity, cryptoImpl, indexedDBImpl,
  });
  const result = results.find((entry) => entry.transition_id === removal.transition_id);
  return {
    ...removal,
    retirement_status: result?.status ?? "pending",
    ...(result?.error_code ? { retirement_error: result.error_code } : {}),
  };
}

export async function retireResearchDeviceKeyAfterSyncReconciliation({
  client,
  identity,
  transition_id,
  cryptoImpl = globalThis.crypto,
  indexedDBImpl = globalThis.indexedDB,
  now = Date.now(),
}) {
  assert(client?.functions?.invoke, "DEVICE_GATEWAY_CLIENT_UNAVAILABLE");
  return retireResearchOfflineDeviceKeyAfterReconciliation({
    identity,
    transition_id,
    cryptoImpl,
    indexedDBImpl,
    now,
    verifyServerReceipt: ({ device_id, batch_id }) => invokeGateway(
      client, "sync/receipt/verify", { device_id, batch_id },
    ),
    verifyServerRetirement: (args) => invokeGateway(
      client, "key-rotation/retirement/verify", args,
    ),
  });
}

export async function retryPendingResearchDeviceKeyRetirements({
  client,
  identity,
  cryptoImpl = globalThis.crypto,
  indexedDBImpl = globalThis.indexedDB,
  now = Date.now(),
}) {
  assert(client?.functions?.invoke, "DEVICE_GATEWAY_CLIENT_UNAVAILABLE");
  const transitions = await listResearchOfflineKeyTransitions({ identity, indexedDBImpl });
  const pending = transitions.filter((transition) => transition.state === "activated"
    && transition.key_version === identity.key_version);
  const results = [];
  for (const transition of pending) {
    try {
      const targets = await listResearchOfflineMigrationTargets({
        identity,
        transition_id: transition.transition_id,
        indexedDBImpl,
      });
      for (const target of targets.filter((item) => item.status === "accepted" && !item.has_acceptance_receipt)) {
        await removeAcceptedResearchOfflineItem({
          identity,
          queue_item_id: target.queue_item_id,
          cryptoImpl,
          indexedDBImpl,
          verifyServerReceipt: ({ device_id, batch_id }) => invokeGateway(
            client, "sync/receipt/verify", { device_id, batch_id },
          ),
        });
      }
      const result = await retireResearchDeviceKeyAfterSyncReconciliation({
        client,
        identity: { ...identity, key_version: transition.old_key_version },
        transition_id: transition.transition_id,
        cryptoImpl,
        indexedDBImpl,
        now,
      });
      results.push(result);
    } catch (error) {
      results.push({
        status: "pending",
        transition_id: transition.transition_id,
        error_code: safeErrorCode(error instanceof Error ? error.message : "KEY_RETIREMENT_PENDING"),
      });
    }
  }
  return results;
}

async function syncResearchOfflineQueueItemUnlocked({
  client,
  identity,
  queue_item_id,
  cryptoImpl = globalThis.crypto,
  indexedDBImpl = globalThis.indexedDB,
}) {
  assert(client && identity && isUuid(queue_item_id), "OFFLINE_SYNC_INPUT_INVALID");
  assert(cryptoImpl?.subtle && cryptoImpl?.getRandomValues, "WEBCRYPTO_UNAVAILABLE");
  const queue = await listResearchOfflineQueue({ identity, indexedDBImpl });
  const item = queue.find((row) => row.queue_item_id === queue_item_id);
  assert(item, "QUEUE_ITEM_NOT_FOUND_FOR_DEVICE");
  assert(item.status !== "conflict", "QUEUE_ITEM_REQUIRES_CONFLICT_REVIEW");
  let acceptedReceiptPersisted = item.status === "accepted";

  const plaintext = await readResearchOfflineItem({
    identity, queue_item_id, cryptoImpl, indexedDBImpl,
  });
  let payload;
  try { payload = validatePayload(JSON.parse(plaintext)); }
  catch (error) {
    const code = error instanceof Error ? error.message : "OFFLINE_SYNC_PAYLOAD_INVALID";
    if (item.status === "queued" || item.status === "retryable_failure" || item.status === "sending") {
      await updateResearchOfflineQueueStatus({
        identity, queue_item_id, status: "conflict", error_code: code, indexedDBImpl,
      });
    }
    throw error;
  }
  const digest = await payloadDigest(cryptoImpl, payload.answers);

  // Recover a lost HTTP receipt before requesting a new challenge. The server
  // batch row is the durable source of truth after an accepted sync.
  try {
    const priorReceipt = await findAcceptedReceipt({
      client, identity, queueItemId: queue_item_id, interviewId: payload.interview_id,
      expectedRevision: payload.expected_revision, digest,
    });
    if (priorReceipt) {
      if (item.status !== "accepted") {
        if (item.status !== "sending") {
          await updateResearchOfflineQueueStatus({
            identity, queue_item_id, status: "sending", indexedDBImpl,
          });
        }
        await updateResearchOfflineQueueStatus({
          identity, queue_item_id, status: "accepted", receipt: priorReceipt, indexedDBImpl,
        });
        acceptedReceiptPersisted = true;
      }
      await removeAcceptedItemWithServerReceipt({ client, identity, queue_item_id, cryptoImpl, indexedDBImpl });
      return priorReceipt;
    }
  } catch (error) {
    if (error instanceof Error && error.message === "SYNC_BATCH_ID_PAYLOAD_CONFLICT") {
      if (item.status !== "accepted" && item.status !== "conflict") {
        if (item.status !== "sending") {
          await updateResearchOfflineQueueStatus({
            identity, queue_item_id, status: "sending", indexedDBImpl,
          });
        }
        await updateResearchOfflineQueueStatus({
          identity, queue_item_id, status: "conflict", error_code: error.message, indexedDBImpl,
        });
      }
    }
    throw error;
  }

  assert(item.status !== "accepted", "ACCEPTED_QUEUE_ITEM_HAS_NO_SERVER_RECEIPT");
  if (item.status !== "sending") {
    await updateResearchOfflineQueueStatus({
      identity, queue_item_id, status: "sending", indexedDBImpl,
    });
  }

  try {
    const challenge = await invokeGateway(client, "sync/challenge", {
      vdc_id: identity.vdc_id,
      device_id: identity.device_id,
      interview_id: payload.interview_id,
      expected_revision: payload.expected_revision,
      batch_id: queue_item_id,
      answers: payload.answers,
    });
    const envelope = challenge.signed_envelope;
    assert(challenge.status === "challenge_issued" && challenge.challenge_id === envelope?.challenge_id,
      "SYNC_CHALLENGE_RESPONSE_INVALID");
    assert(envelope.protocol === "torro-bah-research-device-sync-v1"
      && envelope.purpose === "response_batch_sync"
      && envelope.key_version === identity.key_version
      && envelope.user_id === identity.user_id
      && envelope.vdc_id === identity.vdc_id
      && envelope.study_id === identity.study_id
      && envelope.assignment_id === identity.assignment_id
      && envelope.device_registration_id === identity.device_id
      && envelope.interview_id === payload.interview_id
      && envelope.expected_revision === payload.expected_revision
      && envelope.batch_id === queue_item_id
      && envelope.payload_sha256 === digest
      && typeof envelope.nonce === "string",
    "SYNC_CHALLENGE_BINDING_INVALID");

    const signature = await signResearchOfflineDeviceEnvelope({
      identity, signedEnvelope: envelope, cryptoImpl, indexedDBImpl,
    });
    const accepted = await invokeGateway(client, "sync/accept", {
      challenge_id: challenge.challenge_id,
      nonce: envelope.nonce,
      signature,
      answers: payload.answers,
    });
    const receipt = validateReceipt(
      accepted, identity, queue_item_id, payload.interview_id, payload.expected_revision, digest,
      challenge.challenge_id, payload.answers.length,
    );
    await updateResearchOfflineQueueStatus({
      identity, queue_item_id, status: "accepted", receipt, indexedDBImpl,
    });
    acceptedReceiptPersisted = true;
    const removal = await removeAcceptedItemWithServerReceipt({
      client, identity, queue_item_id, cryptoImpl, indexedDBImpl,
    });
    return { ...receipt, key_retirement_status: removal.retirement_status };
  } catch (error) {
    const code = safeErrorCode(error instanceof Error ? error.message : "SYNC_REQUEST_FAILED");
    if (code === "SYNC_BATCH_ALREADY_ACCEPTED") {
      try {
        const receipt = await findAcceptedReceipt({
          client, identity, queueItemId: queue_item_id, interviewId: payload.interview_id,
          expectedRevision: payload.expected_revision, digest,
        });
        if (receipt) {
          await updateResearchOfflineQueueStatus({
            identity, queue_item_id, status: "accepted", receipt, indexedDBImpl,
          });
          const removal = await removeAcceptedItemWithServerReceipt({
            client, identity, queue_item_id, cryptoImpl, indexedDBImpl,
          });
          return { ...receipt, key_retirement_status: removal.retirement_status };
        }
      } catch (receiptError) {
        if (receiptError instanceof Error && !acceptedReceiptPersisted) {
          const receiptLookupFailed = receiptError.message === "SYNC_RECEIPT_LOOKUP_FAILED";
          await updateResearchOfflineQueueStatus({
            identity, queue_item_id,
            status: receiptLookupFailed ? "retryable_failure" : "conflict",
            error_code: safeErrorCode(receiptError.message), indexedDBImpl,
          });
        }
        throw receiptError;
      }
    }
    const conflict = new Set([
      "SYNC_REVISION_CONFLICT", "SYNC_CHALLENGE_INVALID", "SYNC_BATCH_ID_PAYLOAD_CONFLICT",
      "ACTIVE_APPROVED_DEVICE_REQUIRED", "ACTIVE_FIELDWORK_CONSENT_AND_INSTRUMENT_REQUIRED",
      "ACTIVE_AGREED_PARTICIPANT_CONSENT_REQUIRED", "ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED",
      "INTERVIEW_REVISION_OR_SCOPE_CONFLICT", "SYNC_RESPONSE_VALIDATION_FAILED",
    ]).has(code) || code.startsWith("SYNC_RECEIPT_")
      || code.startsWith("SYNC_CHALLENGE_") || code.includes("BINDING");
    if (!acceptedReceiptPersisted) {
      await updateResearchOfflineQueueStatus({
        identity, queue_item_id,
        status: conflict ? "conflict" : "retryable_failure",
        error_code: code, indexedDBImpl,
      });
    }
    throw new Error(code);
  }
}


export async function syncResearchOfflineQueueItem({
  client,
  identity,
  queue_item_id,
  cryptoImpl = globalThis.crypto,
  indexedDBImpl = globalThis.indexedDB,
}) {
  assert(client && identity && isUuid(queue_item_id), "OFFLINE_SYNC_INPUT_INVALID");
  const lease = await acquireResearchOfflineQueueLease({
    identity, queue_item_id, cryptoImpl, indexedDBImpl,
  });
  assert(lease, "QUEUE_ITEM_SYNC_IN_PROGRESS");
  try {
    return await syncResearchOfflineQueueItemUnlocked({
      client, identity, queue_item_id, cryptoImpl, indexedDBImpl,
    });
  } finally {
    // A failed release is safe: the bounded lease expires and permits recovery.
    await releaseResearchOfflineQueueLease({
      identity, queue_item_id, owner_token: lease.owner_token, indexedDBImpl,
    }).catch(() => {});
  }
}
