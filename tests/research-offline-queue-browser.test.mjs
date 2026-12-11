import test from "node:test";
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { chromium } from "playwright";

const files = new Map([
  ["/research-offline-queue.mjs", new URL("../preview/research-offline-queue.mjs", import.meta.url)],
  ["/research-device-crypto.mjs", new URL("../preview/research-device-crypto.mjs", import.meta.url)],
  ["/research-device-sync.mjs", new URL("../preview/research-device-sync.mjs", import.meta.url)],
]);

test("real Chromium persists only encrypted queue data and non-extractable keys", async () => {
  const server = createServer(async (req, res) => {
    const path = new URL(req.url, "http://localhost").pathname;
    if (path === "/") {
      res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
      res.end("<!doctype html><html><head><meta charset='utf-8'></head><body>Research offline queue test</body></html>");
      return;
    }
    const file = files.get(path);
    if (!file) {
      res.writeHead(404);
      res.end("not found");
      return;
    }
    try {
      const source = await readFile(file, "utf8");
      res.writeHead(200, {
        "content-type": "text/javascript; charset=utf-8",
        "cache-control": "no-store",
      });
      res.end(source);
    } catch {
      res.writeHead(500);
      res.end("file unavailable");
    }
  });

  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const address = server.address();
  const origin = `http://127.0.0.1:${address.port}`;
  const browser = await chromium.launch({ headless: true });
  try {
    const page = await browser.newPage();
    await page.goto(origin);
    const initial = await page.evaluate(async () => {
      const queue = await import("/research-offline-queue.mjs");
      const { canonicalizeResearchEnvelope } = await import("/research-device-crypto.mjs");
      const identity = {
        user_id: "browser-synthetic-user",
        vdc_id: "browser-synthetic-vdc",
        study_id: "browser-synthetic-study",
        assignment_id: "browser-synthetic-assignment",
        device_id: "browser-synthetic-device-001",
        key_version: 1,
      };
      const keys = await queue.initializeResearchOfflineDevice({ identity });
      const plaintext = JSON.stringify({ answer: "synthetic-only", respondent: "NOT-REAL" });
      const saved = await queue.enqueueResearchOfflineItem({
        identity,
        queue_item_id: "browser-synthetic-queue-001",
        schema_version: 1,
        plaintext,
      });
      const db = await queue.openResearchOfflineDatabase();
      const tx = db.transaction(["device_key_versions", "queue_item_versions"], "readonly");
      const deviceRequest = tx.objectStore("device_key_versions").get([identity.device_id, identity.key_version]);
      const itemRequest = tx.objectStore("queue_item_versions").get([saved.queue_item_id, identity.key_version]);
      const [device, item] = await Promise.all([
        new Promise((resolve, reject) => {
          deviceRequest.onsuccess = () => resolve(deviceRequest.result);
          deviceRequest.onerror = () => reject(deviceRequest.error);
        }),
        new Promise((resolve, reject) => {
          itemRequest.onsuccess = () => resolve(itemRequest.result);
          itemRequest.onerror = () => reject(itemRequest.error);
        }),
      ]);
      await new Promise((resolve, reject) => {
        tx.oncomplete = resolve;
        tx.onerror = () => reject(tx.error);
        tx.onabort = () => reject(tx.error);
      });
      db.close();
      const restored = await queue.readResearchOfflineItem({
        identity, queue_item_id: saved.queue_item_id,
      });
      return {
        reused: keys.reused,
        savedStatus: saved.status,
        signingPrivateExtractable: device.signingPrivateKey.extractable,
        agreementPrivateExtractable: device.agreementPrivateKey.extractable,
        hasPlaintextField: Object.hasOwn(item, "plaintext"),
        ciphertextContainsPlaintext: item.ciphertext.includes("NOT-REAL"),
        restored,
      };
    });

    assert.equal(initial.reused, false);
    assert.equal(initial.savedStatus, "queued");
    assert.equal(initial.signingPrivateExtractable, false);
    assert.equal(initial.agreementPrivateExtractable, false);
    assert.equal(initial.hasPlaintextField, false);
    assert.equal(initial.ciphertextContainsPlaintext, false);
    assert.equal(JSON.parse(initial.restored).respondent, "NOT-REAL");

    await page.reload();
    const afterReload = await page.evaluate(async () => {
      const queue = await import("/research-offline-queue.mjs");
      return queue.readResearchOfflineItem({
        identity: {
          user_id: "browser-synthetic-user",
          vdc_id: "browser-synthetic-vdc",
          study_id: "browser-synthetic-study",
          assignment_id: "browser-synthetic-assignment",
          device_id: "browser-synthetic-device-001",
          key_version: 1,
        },
        queue_item_id: "browser-synthetic-queue-001",
      });
    });
    assert.equal(afterReload, initial.restored);

    const switchedAccount = await page.evaluate(async () => {
      const queue = await import("/research-offline-queue.mjs");
      try {
        await queue.readResearchOfflineItem({
          identity: {
            user_id: "different-user",
            vdc_id: "browser-synthetic-vdc",
            study_id: "browser-synthetic-study",
            assignment_id: "browser-synthetic-assignment",
            device_id: "browser-synthetic-device-001",
            key_version: 1,
          },
          queue_item_id: "browser-synthetic-queue-001",
        });
        return false;
      } catch (error) {
        return String(error.message).includes("IDENTITY_MISMATCH");
      }
    });
    assert.equal(switchedAccount, true);
  } finally {
    await browser.close();
    await new Promise((resolve) => server.close(resolve));
  }
});


test("mobile-sized Chromium keeps encrypted queue operations available while offline", async () => {
  const server = createServer(async (req, res) => {
    const path = new URL(req.url, "http://localhost").pathname;
    if (path === "/") {
      res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
      res.end("<!doctype html><html lang='en'><meta name='viewport' content='width=device-width,initial-scale=1'><body>Mobile offline queue test</body></html>");
      return;
    }
    const file = files.get(path);
    if (!file) { res.writeHead(404); res.end("not found"); return; }
    try {
      res.writeHead(200, { "content-type": "text/javascript; charset=utf-8", "cache-control": "no-store" });
      res.end(await readFile(file, "utf8"));
    } catch { res.writeHead(500); res.end("file unavailable"); }
  });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  const origin = `http://127.0.0.1:${server.address().port}`;
  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext({
    viewport: { width: 360, height: 800 },
    screen: { width: 360, height: 800 },
    isMobile: true,
    hasTouch: true,
  });
  try {
    const page = await context.newPage();
    await page.goto(origin);
    assert.equal(await page.evaluate(() => ({
      width: window.innerWidth,
      touch: navigator.maxTouchPoints > 0,
    })).then(result => result.width <= 360 && result.touch), true);

    // Load the module while online; offline mode must test its already-loaded
    // local capabilities, not block the browser's first network module fetch.
    await page.evaluate(async () => {
      window.researchOfflineQueue = await import("/research-offline-queue.mjs");
    });
    await context.setOffline(true);
    const offlineResult = await page.evaluate(async () => {
      const queue = window.researchOfflineQueue;
      const identity = {
        user_id: "mobile-synthetic-user",
        vdc_id: "mobile-synthetic-vdc",
        study_id: "mobile-synthetic-study",
        assignment_id: "mobile-synthetic-assignment",
        device_id: "mobile-synthetic-device-001",
        key_version: 1,
      };
      await queue.initializeResearchOfflineDevice({ identity });
      const saved = await queue.enqueueResearchOfflineItem({
        identity,
        queue_item_id: "mobile-synthetic-queue-001",
        schema_version: 1,
        plaintext: JSON.stringify({ answer: "offline-synthetic", respondent: "NOT-REAL" }),
      });
      const listed = await queue.listResearchOfflineQueue({ identity });
      const restored = await queue.readResearchOfflineItem({
        identity, queue_item_id: saved.queue_item_id,
      });
      return { savedStatus: saved.status, count: listed.length, restored };
    });
    assert.equal(offlineResult.savedStatus, "queued");
    assert.equal(offlineResult.count, 1);
    assert.equal(JSON.parse(offlineResult.restored).respondent, "NOT-REAL");
  } finally {
    await context.close();
    await browser.close();
    await new Promise(resolve => server.close(resolve));
  }
});


test("real Chromium verifies accepted receipt against decrypted payload before queue deletion", async () => {
  const server = createServer(async (req, res) => {
    const path = new URL(req.url, "http://localhost").pathname;
    if (path === "/") {
      res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
      res.end("<!doctype html><html lang='en'><body>Receipt verification test</body></html>");
      return;
    }
    const file = files.get(path);
    if (!file) { res.writeHead(404); res.end("not found"); return; }
    try {
      res.writeHead(200, { "content-type": "text/javascript; charset=utf-8", "cache-control": "no-store" });
      res.end(await readFile(file, "utf8"));
    } catch { res.writeHead(500); res.end("file unavailable"); }
  });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  const browser = await chromium.launch({ headless: true });
  try {
    const page = await browser.newPage();
    await page.goto(`http://127.0.0.1:${server.address().port}`);
    const result = await page.evaluate(async () => {
      const queue = await import("/research-offline-queue.mjs");
      const { canonicalizeResearchEnvelope } = await import("/research-device-crypto.mjs");
      const identity = {
        user_id: "receipt-browser-user",
        vdc_id: "receipt-browser-vdc",
        study_id: "receipt-browser-study",
        assignment_id: "receipt-browser-assignment",
        device_id: "receipt-browser-device-001",
        key_version: 1,
      };
      const queueId = "receipt-browser-batch-001";
      const answers = [{ question_id: "synthetic-q1", answer_status: "answered", answer_value: "synthetic-yes" }];
      const payload = {
        schema_version: 1,
        interview_id: "receipt-browser-interview-001",
        expected_revision: 1,
        answers,
      };
      const digestBytes = await crypto.subtle.digest(
        "SHA-256", new TextEncoder().encode(canonicalizeResearchEnvelope(answers)),
      );
      const digest = Array.from(new Uint8Array(digestBytes), byte => byte.toString(16).padStart(2, "0")).join("");
      await queue.initializeResearchOfflineDevice({ identity });
      await queue.enqueueResearchOfflineItem({
        identity, queue_item_id: queueId, schema_version: 1, plaintext: JSON.stringify(payload),
      });
      await queue.updateResearchOfflineQueueStatus({ identity, queue_item_id: queueId, status: "sending" });
      const receipt = {
        receipt_version: 1,
        challenge_id: "receipt-browser-challenge-001",
        batch_id: queueId,
        interview_id: payload.interview_id,
        device_id: identity.device_id,
        saved_count: answers.length,
        previous_revision: 1,
        new_revision: 2,
        payload_sha256: digest,
        accepted_at: new Date().toISOString(),
        status: "accepted",
      };
      await queue.updateResearchOfflineQueueStatus({
        identity, queue_item_id: queueId, status: "accepted", receipt,
      });

      const db = await queue.openResearchOfflineDatabase();
      const tamperTx = db.transaction("queue_item_versions", "readwrite");
      const tamperDone = new Promise((resolve, reject) => {
        tamperTx.oncomplete = resolve;
        tamperTx.onerror = () => reject(tamperTx.error);
        tamperTx.onabort = () => reject(tamperTx.error);
      });
      const store = tamperTx.objectStore("queue_item_versions");
      const row = await new Promise((resolve, reject) => {
        const request = store.get([queueId, identity.key_version]);
        request.onsuccess = () => resolve(request.result);
        request.onerror = () => reject(request.error);
      });
      row.receipt.payload_sha256 = "0".repeat(64);
      store.put(row);
      await tamperDone;
      db.close();

      let tamperedReceiptRejected = false;
      try {
        await queue.removeAcceptedResearchOfflineItem({
          identity,
          queue_item_id: queueId,
          verifyServerReceipt: async () => ({ status: "verified", receipt }),
        });
      } catch (error) {
        tamperedReceiptRejected = String(error.message).includes("SYNC_RECEIPT_SERVER_VERIFICATION_FAILED");
      }
      const retainedAfterTamper = (await queue.listResearchOfflineQueue({ identity }))
        .some(item => item.queue_item_id === queueId && item.status === "accepted");
      let unavailableVerifierRejected = false;
      try {
        await queue.removeAcceptedResearchOfflineItem({
          identity,
          queue_item_id: queueId,
          verifyServerReceipt: async () => { throw new Error("SYNC_RECEIPT_SERVER_UNAVAILABLE"); },
        });
      } catch (error) {
        unavailableVerifierRejected = String(error.message).includes("SYNC_RECEIPT_SERVER_UNAVAILABLE");
      }
      const retainedAfterUnavailableVerifier = (await queue.listResearchOfflineQueue({ identity }))
        .some(item => item.queue_item_id === queueId && item.status === "accepted");

      const restoreDb = await queue.openResearchOfflineDatabase();
      const restoreTx = restoreDb.transaction("queue_item_versions", "readwrite");
      const restoreDone = new Promise((resolve, reject) => {
        restoreTx.oncomplete = resolve;
        restoreTx.onerror = () => reject(restoreTx.error);
        restoreTx.onabort = () => reject(restoreTx.error);
      });
      const restoreStore = restoreTx.objectStore("queue_item_versions");
      const restoredRow = await new Promise((resolve, reject) => {
        const request = restoreStore.get([queueId, identity.key_version]);
        request.onsuccess = () => resolve(request.result);
        request.onerror = () => reject(request.error);
      });
      restoredRow.receipt = receipt;
      restoreStore.put(restoredRow);
      await restoreDone;
      restoreDb.close();

      const removed = await queue.removeAcceptedResearchOfflineItem({
        identity,
        queue_item_id: queueId,
        verifyServerReceipt: async () => ({ status: "verified", receipt }),
      });
      const remaining = await queue.listResearchOfflineQueue({ identity });
      return {
        tamperedReceiptRejected,
        retainedAfterTamper,
        unavailableVerifierRejected,
        retainedAfterUnavailableVerifier,
        removed: removed.removed,
        remainingCount: remaining.length,
      };
    });
    assert.equal(result.tamperedReceiptRejected, true);
    assert.equal(result.retainedAfterTamper, true);
    assert.equal(result.unavailableVerifierRejected, true);
    assert.equal(result.retainedAfterUnavailableVerifier, true);
    assert.equal(result.removed, true);
    assert.equal(result.remainingCount, 0);
  } finally {
    await browser.close();
    await new Promise(resolve => server.close(resolve));
  }
});

test("real Chromium resumes interrupted versioned key migration without deleting source ciphertext", async () => {
  const server = createServer(async (req, res) => {
    const path = new URL(req.url, "http://localhost").pathname;
    if (path === "/") {
      res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
      res.end("<!doctype html><html lang='en'><body>Key rotation migration test</body></html>");
      return;
    }
    const file = files.get(path);
    if (!file) { res.writeHead(404); res.end("not found"); return; }
    try {
      res.writeHead(200, { "content-type": "text/javascript; charset=utf-8", "cache-control": "no-store" });
      res.end(await readFile(file, "utf8"));
    } catch { res.writeHead(500); res.end("file unavailable"); }
  });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  const browser = await chromium.launch({ headless: true });
  try {
    const page = await browser.newPage();
    await page.goto(`http://127.0.0.1:${server.address().port}`);
    const result = await page.evaluate(async () => {
      const queue = await import("/research-offline-queue.mjs");
      const { canonicalizeResearchEnvelope } = await import("/research-device-crypto.mjs");
      const identity = {
        user_id: "rotation-browser-user",
        vdc_id: "rotation-browser-vdc",
        study_id: "rotation-browser-study",
        assignment_id: "rotation-browser-assignment",
        device_id: "rotation-browser-device-001",
        key_version: 1,
      };
      await queue.initializeResearchOfflineDevice({ identity });
      const payloads = [
        ["rotation-browser-queue-001", {
          schema_version: 1, interview_id: "rotation-browser-interview-001",
          expected_revision: 1,
          answers: [{ question_id: "synthetic-q1", answer_status: "answered", answer_value: "synthetic-first" }],
        }],
        ["rotation-browser-queue-002", {
          schema_version: 1, interview_id: "rotation-browser-interview-002",
          expected_revision: 3,
          answers: [{ question_id: "synthetic-q2", answer_status: "answered", answer_value: "synthetic-second" }],
        }],
      ];
      for (const [queue_item_id, payload] of payloads) {
        await queue.enqueueResearchOfflineItem({
          identity, queue_item_id, schema_version: 1, plaintext: JSON.stringify(payload),
        });
      }
      // Seed pre-versioned IndexedDB stores so retirement must also remove
      // the original private-key and encrypted queue copies.
      const legacySeedDb = await queue.openResearchOfflineDatabase();
      try {
        const tx = legacySeedDb.transaction(
          ["device_key_versions", "device_keys", "queue_item_versions", "queue_items"],
          "readwrite",
        );
        const [oldKey, sourceRows] = await Promise.all([
          new Promise((resolve, reject) => {
            const request = tx.objectStore("device_key_versions").get([
              identity.device_id, identity.key_version,
            ]);
            request.onsuccess = () => resolve(request.result);
            request.onerror = () => reject(request.error);
          }),
          new Promise((resolve, reject) => {
            const request = tx.objectStore("queue_item_versions").getAll();
            request.onsuccess = () => resolve(request.result);
            request.onerror = () => reject(request.error);
          }),
        ]);
        const { key_version: _oldKeyVersion, ...legacyDevice } = oldKey;
        tx.objectStore("device_keys").put(legacyDevice);
        for (const source of sourceRows.filter(item => item.device_id === identity.device_id)) {
          const { key_version: _sourceKeyVersion, ...legacyQueueItem } = source;
          tx.objectStore("queue_items").put(legacyQueueItem);
        }
        await new Promise((resolve, reject) => {
          tx.oncomplete = resolve;
          tx.onerror = () => reject(tx.error);
          tx.onabort = () => reject(tx.error);
        });
      } finally {
        legacySeedDb.close();
      }
      const candidate = await queue.createResearchOfflineKeyRotationCandidate({ identity });
      const bound = await queue.bindResearchOfflineKeyRotationCandidate({
        identity,
        transition_id: candidate.transition_id,
        key_version_id: "synthetic-browser-server-key-version-2",
        key_version: 2,
        challenge_id: "synthetic-browser-rotation-challenge-2",
        challenge_expires_at: new Date(Date.now() + 60_000).toISOString(),
      });
      await queue.updateResearchOfflineKeyTransitionState({
        transition_id: candidate.transition_id, next_state: "proof_verified",
      });
      await queue.updateResearchOfflineKeyTransitionState({
        transition_id: candidate.transition_id, next_state: "approved",
      });
      const safeTransition = await queue.readResearchOfflineKeyTransition({
        transition_id: candidate.transition_id,
      });
      const started = await queue.beginResearchOfflineQueueMigration({
        identity, transition_id: candidate.transition_id,
      });
      const first = await queue.migrateResearchOfflineQueueItem({
        identity, transition_id: candidate.transition_id,
        queue_item_id: payloads[0][0],
      });
      // This is the restart boundary: a second call resumes from the durable
      // staged target/journal and completes the remaining queue item.
      const completed = await queue.migrateResearchOfflineQueue({
        identity, transition_id: candidate.transition_id,
      });
      const successorIdentity = { ...identity, key_version: bound.key_version };
      const migratedPlaintext = [];
      for (const [queue_item_id] of payloads) {
        migratedPlaintext.push(await queue.readResearchOfflineItem({
          identity: successorIdentity, queue_item_id,
        }));
      }
      const originalPlaintext = await queue.readResearchOfflineItem({
        identity, queue_item_id: payloads[0][0],
      });
      let activationAttempts = 0;
      let firstManifest = null;
      let retryManifest = null;
      let finalManifest = null;
      const activationArgs = {
        identity,
        transition_id: candidate.transition_id,
        gateway_url: "https://gateway.synthetic.test",
        access_token: "synthetic-browser-access-token-long-enough",
        fetchImpl: async (_url, options) => {
          const requestBody = JSON.parse(options.body);
          activationAttempts += 1;
          if (activationAttempts === 1) {
            firstManifest = requestBody.manifest;
            return new Response(JSON.stringify({ error: "INDEPENDENT_APPROVAL_REQUIRED" }), {
              status: 403, headers: { "content-type": "application/json" },
            });
          }
          if (activationAttempts === 2) {
            retryManifest = requestBody.manifest;
            throw new Error("SIMULATED_RESPONSE_LOST_AFTER_SERVER_COMMIT");
          }
          finalManifest = requestBody.manifest;
          return new Response(JSON.stringify({
            status: "activated",
            device_id: identity.device_id,
            active_key_version: bound.key_version,
            manifest_digest: requestBody.manifest.manifest_digest,
          }), { status: 200, headers: { "content-type": "application/json" } });
        },
      };
      let deniedError = "";
      try {
        await queue.activateResearchOfflineDeviceKeyRotation(activationArgs);
      } catch (error) {
        deniedError = error.message;
      }
      const afterDenial = await queue.listResearchOfflineQueue({ identity: successorIdentity });
      let lostResponseError = "";
      try {
        await queue.activateResearchOfflineDeviceKeyRotation(activationArgs);
      } catch (error) {
        lostResponseError = error.message;
      }
      const afterLostResponse = await queue.listResearchOfflineQueue({ identity: successorIdentity });
      const activated = await queue.activateResearchOfflineDeviceKeyRotation(activationArgs);
      const oldItemsBeforeCleanup = await queue.listResearchOfflineQueue({ identity });
      const newItemsBeforeCleanup = await queue.listResearchOfflineQueue({ identity: successorIdentity });
      const serverReceipts = new Map();
      for (const [queue_item_id] of payloads) {
        const plaintext = await queue.readResearchOfflineItem({
          identity: successorIdentity, queue_item_id,
        });
        const acceptedPayload = JSON.parse(plaintext);
        await queue.updateResearchOfflineQueueStatus({
          identity: successorIdentity, queue_item_id, status: "sending",
        });
        const payloadDigest = [...new Uint8Array(await crypto.subtle.digest(
          "SHA-256",
          new TextEncoder().encode(canonicalizeResearchEnvelope(acceptedPayload.answers)),
        ))].map(byte => byte.toString(16).padStart(2, "0")).join("");
        const receipt = {
          receipt_version: 1,
          challenge_id: "rotation-browser-sync-challenge-" + queue_item_id.slice(-3),
          batch_id: queue_item_id,
          interview_id: acceptedPayload.interview_id,
          device_id: identity.device_id,
          saved_count: acceptedPayload.answers.length,
          previous_revision: acceptedPayload.expected_revision,
          new_revision: acceptedPayload.expected_revision + 1,
          payload_sha256: payloadDigest,
          accepted_at: new Date().toISOString(),
          status: "accepted",
        };
        await queue.updateResearchOfflineQueueStatus({
          identity: successorIdentity, queue_item_id, status: "accepted", receipt,
        });
        serverReceipts.set(queue_item_id, receipt);
      }
      // Simulate a crash after the server accepted both batches but before
      // the client persisted their reconciliation receipts in the migration journal.
      const acceptedTargetsBeforeReconcile = await queue.listResearchOfflineQueue({
        identity: successorIdentity,
      });
      const syncModule = await import("/research-device-sync.mjs");
      const blockedRetirementClient = {
        functions: {
          invoke: async (name, options = {}) => {
            if (name === "research-device-gateway/sync/receipt/verify") {
              return {
                data: { status: "verified", receipt: serverReceipts.get(options.body.batch_id) },
                error: null,
              };
            }
            if (name === "research-device-gateway/key-rotation/retirement/verify") {
              return {
                data: {
                  status: "active",
                  device_id: options.body.device_id,
                  retired_key_version: options.body.old_key_version,
                  active_key_version: options.body.successor_key_version,
                },
                error: null,
              };
            }
            return { data: null, error: { message: "UNEXPECTED_BLOCKED_RETIREMENT_ROUTE" } };
          },
        },
      };
      const blockedResults = await syncModule.retryPendingResearchDeviceKeyRetirements({
        client: blockedRetirementClient,
        identity: successorIdentity,
      });
      const oldItemsAfterBlockedRetirement = await queue.listResearchOfflineQueue({ identity });
      const newItemsAfterBlockedRetirement = await queue.listResearchOfflineQueue({
        identity: successorIdentity,
      });
      const blockedDb = await queue.openResearchOfflineDatabase();
      let oldKeyPresentAfterBlockedRetirement = false;
      try {
        const tx = blockedDb.transaction("device_key_versions", "readonly");
        const request = tx.objectStore("device_key_versions").get([
          identity.device_id, identity.key_version,
        ]);
        const oldKey = await new Promise((resolve, reject) => {
          request.onsuccess = () => resolve(request.result);
          request.onerror = () => reject(request.error);
        });
        await new Promise((resolve, reject) => {
          tx.oncomplete = resolve;
          tx.onerror = () => reject(tx.error);
          tx.onabort = () => reject(tx.error);
        });
        oldKeyPresentAfterBlockedRetirement = Boolean(oldKey);
      } finally {
        blockedDb.close();
      }
      const retirementClient = {
        functions: {
          invoke: async (name, options = {}) => {
            if (name === "research-device-gateway/sync/receipt/verify") {
              return {
                data: { status: "verified", receipt: serverReceipts.get(options.body.batch_id) },
                error: null,
              };
            }
            if (name === "research-device-gateway/key-rotation/retirement/verify") {
              return {
                data: {
                  status: "retired",
                  device_id: options.body.device_id,
                  retired_key_version: options.body.old_key_version,
                  active_key_version: options.body.successor_key_version,
                },
                error: null,
              };
            }
            return { data: null, error: { message: "UNEXPECTED_RETIREMENT_ROUTE" } };
          },
        },
      };
      const retirementResults = await syncModule.retryPendingResearchDeviceKeyRetirements({
        client: retirementClient,
        identity: successorIdentity,
      });
      const retirement = retirementResults[0];
      const oldItems = await queue.listResearchOfflineQueue({ identity });
      const newItems = await queue.listResearchOfflineQueue({ identity: successorIdentity });
      const retiredTransition = await queue.readResearchOfflineKeyTransition({
        transition_id: candidate.transition_id,
      });
      const inspectDb = await queue.openResearchOfflineDatabase();
      let oldKeyPresent = false;
      let legacyDevicePresent = false;
      let legacyQueueCount = 0;
      let journalAcceptanceCount = 0;
      try {
        const tx = inspectDb.transaction(
          ["device_key_versions", "device_keys", "queue_items", "queue_migration_items"],
          "readonly",
        );
        const [oldKey, legacyDevice, legacyQueue, journals] = await Promise.all([
          new Promise((resolve, reject) => {
            const request = tx.objectStore("device_key_versions").get([
              identity.device_id, identity.key_version,
            ]);
            request.onsuccess = () => resolve(request.result);
            request.onerror = () => reject(request.error);
          }),
          new Promise((resolve, reject) => {
            const request = tx.objectStore("device_keys").get(identity.device_id);
            request.onsuccess = () => resolve(request.result);
            request.onerror = () => reject(request.error);
          }),
          new Promise((resolve, reject) => {
            const request = tx.objectStore("queue_items").getAll();
            request.onsuccess = () => resolve(request.result);
            request.onerror = () => reject(request.error);
          }),
          new Promise((resolve, reject) => {
            const request = tx.objectStore("queue_migration_items").getAll();
            request.onsuccess = () => resolve(request.result);
            request.onerror = () => reject(request.error);
          }),
        ]);
        await new Promise((resolve, reject) => {
          tx.oncomplete = resolve;
          tx.onerror = () => reject(tx.error);
          tx.onabort = () => reject(tx.error);
        });
        oldKeyPresent = Boolean(oldKey);
        legacyDevicePresent = Boolean(legacyDevice);
        legacyQueueCount = legacyQueue.filter(item => item.device_id === identity.device_id).length;
        journalAcceptanceCount = journals.filter(item =>
          item.transition_id === candidate.transition_id && item.acceptance_receipt?.status === "accepted"
        ).length;
      } finally {
        inspectDb.close();
      }
      return {
        started: started.state,
        first: first.state,
        completed: completed.state,
        migratedCount: completed.migrated_count,
        safeTransitionHasPrivateKey: Object.hasOwn(safeTransition, "signingPrivateKey")
          || Object.hasOwn(safeTransition, "agreementPrivateKey")
          || Object.hasOwn(safeTransition, "kdfSalt"),
        migratedPlaintext,
        originalPlaintext,
        oldCountBeforeCleanup: oldItemsBeforeCleanup.length,
        oldStatusesBeforeCleanup: oldItemsBeforeCleanup.map(item => item.status),
        newCountBeforeCleanup: newItemsBeforeCleanup.length,
        newStatusesBeforeCleanup: newItemsBeforeCleanup.map(item => item.status),
        oldCountAfterCleanup: oldItems.length,
        newCountAfterCleanup: newItems.length,
        retirementStatus: retirement.status,
        retiredTransitionState: retiredTransition.state,
        oldKeyPresent,
        legacyDevicePresent,
        legacyQueueCount,
        journalAcceptanceCount,
        acceptedTargetsBeforeReconcileCount: acceptedTargetsBeforeReconcile.length,
        acceptedTargetsBeforeReconcileStatuses: acceptedTargetsBeforeReconcile.map(item => item.status),
        blockedRetirementStatus: blockedResults[0]?.status,
        oldCountAfterBlockedRetirement: oldItemsAfterBlockedRetirement.length,
        newCountAfterBlockedRetirement: newItemsAfterBlockedRetirement.length,
        oldKeyPresentAfterBlockedRetirement,
        activationAttempts,
        deniedError,
        deniedKeepsQueueStaged: afterDenial.every(item => item.status === "migration_staged"),
        lostResponseError,
        lostResponseKeepsQueueStaged: afterLostResponse.every(item => item.status === "migration_staged"),
        activationState: activated.status,
        activationManifestStable: firstManifest?.manifest_digest === retryManifest?.manifest_digest
          && retryManifest?.manifest_digest === finalManifest?.manifest_digest,
        oldSourcePreservedAfterActivation: oldItemsBeforeCleanup.length === 2
          && oldItemsBeforeCleanup.every(item => item.status === "queued"),
      };
    });
    assert.equal(result.started, "migrating");
    assert.equal(result.first, "staged");
    assert.equal(result.completed, "migrated");
    assert.equal(result.migratedCount, 2);
    assert.equal(result.safeTransitionHasPrivateKey, false);
    assert.deepEqual(result.migratedPlaintext, [
      JSON.stringify({
        schema_version: 1, interview_id: "rotation-browser-interview-001",
        expected_revision: 1,
        answers: [{ question_id: "synthetic-q1", answer_status: "answered", answer_value: "synthetic-first" }],
      }),
      JSON.stringify({
        schema_version: 1, interview_id: "rotation-browser-interview-002",
        expected_revision: 3,
        answers: [{ question_id: "synthetic-q2", answer_status: "answered", answer_value: "synthetic-second" }],
      }),
    ]);
    assert.equal(result.originalPlaintext, result.migratedPlaintext[0]);
    assert.equal(result.oldCountBeforeCleanup, 2);
    assert.deepEqual(result.oldStatusesBeforeCleanup, ["queued", "queued"]);
    assert.equal(result.newCountBeforeCleanup, 2);
    assert.deepEqual(result.newStatusesBeforeCleanup, ["queued", "queued"]);
    assert.equal(result.oldCountAfterCleanup, 0);
    assert.equal(result.newCountAfterCleanup, 0);
    assert.equal(result.retirementStatus, "retired");
    assert.equal(result.retiredTransitionState, "retired");
    assert.equal(result.oldKeyPresent, false);
    assert.equal(result.legacyDevicePresent, false);
    assert.equal(result.legacyQueueCount, 0);
    assert.equal(result.journalAcceptanceCount, 2);
    assert.equal(result.acceptedTargetsBeforeReconcileCount, 2);
    assert.deepEqual(result.acceptedTargetsBeforeReconcileStatuses, ["accepted", "accepted"]);
    assert.equal(result.blockedRetirementStatus, "pending");
    assert.equal(result.oldCountAfterBlockedRetirement, 2);
    assert.equal(result.newCountAfterBlockedRetirement, 2);
    assert.equal(result.oldKeyPresentAfterBlockedRetirement, true);
    assert.equal(result.activationAttempts, 3);
    assert.equal(result.deniedError, "DEVICE_KEY_ROTATION_SERVER_ACTIVATION_NOT_CONFIRMED");
    assert.equal(result.deniedKeepsQueueStaged, true);
    assert.equal(result.lostResponseError, "SIMULATED_RESPONSE_LOST_AFTER_SERVER_COMMIT");
    assert.equal(result.lostResponseKeepsQueueStaged, true);
    assert.equal(result.activationState, "activated");
    assert.equal(result.activationManifestStable, true);
    assert.equal(result.oldSourcePreservedAfterActivation, true);
  } finally {
    await browser.close();
    await new Promise(resolve => server.close(resolve));
  }
});
