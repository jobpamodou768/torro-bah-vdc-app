import test from "node:test";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";
import {
  buildDeviceSyncSigningMessage,
  RESEARCH_DEVICE_SYNC_PROTOCOL,
} from "../supabase/functions/_shared/research-device-sync-message.mjs";

const fixture = {
  environment: "isolated-test",
  challengeId: "10000000-0000-4000-8000-000000000001",
  actorUserId: "10000000-0000-4000-8000-000000000002",
  vdcId: "20000000-0000-4000-8000-000000000001",
  deviceId: "30000000-0000-4000-8000-000000000001",
  deviceFingerprint: "a".repeat(64),
  interviewId: "40000000-0000-4000-8000-000000000001",
  assignmentId: "50000000-0000-4000-8000-000000000001",
  questionnaireVersionId: "60000000-0000-4000-8000-000000000001",
  expectedRevision: 4,
  clientBatchId: "70000000-0000-4000-8000-000000000001",
  payloadSha256: "b".repeat(64),
  nonceBase64: "c".repeat(43),
};

test("device signing message is stable, canonical and domain-separated", () => {
  const first = buildDeviceSyncSigningMessage(fixture);
  const second = buildDeviceSyncSigningMessage({ ...fixture });
  assert.deepEqual(first, second);
  const decoded = new TextDecoder().decode(first);
  assert.ok(decoded.startsWith('{"actor_user_id":'));
  assert.ok(decoded.includes(`"domain":"${RESEARCH_DEVICE_SYNC_PROTOCOL}"`));
  assert.ok(decoded.includes('"expected_revision":4'));
});

test("P-256 signature verifies only for the exact server-provided signing bytes", async () => {
  const pair = await webcrypto.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" },
    true,
    ["sign", "verify"],
  );
  const message = buildDeviceSyncSigningMessage(fixture);
  const signature = new Uint8Array(await webcrypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" },
    pair.privateKey,
    message,
  ));
  assert.equal(signature.length, 64, "WebCrypto P-256 signature must be 64-byte P1363");

  assert.equal(await webcrypto.subtle.verify(
    { name: "ECDSA", hash: "SHA-256" },
    pair.publicKey,
    signature,
    message,
  ), true);

  const altered = buildDeviceSyncSigningMessage({
    ...fixture,
    expectedRevision: fixture.expectedRevision + 1,
  });
  assert.equal(await webcrypto.subtle.verify(
    { name: "ECDSA", hash: "SHA-256" },
    pair.publicKey,
    signature,
    altered,
  ), false);
});
