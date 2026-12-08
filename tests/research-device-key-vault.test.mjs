import test from "node:test";
import assert from "node:assert/strict";
import "fake-indexeddb/auto";
import { webcrypto } from "node:crypto";
import { createDeviceKeyPair, createDeviceProofKeyPair, signDeviceProofChallenge, encryptResearchRecord, decryptResearchRecord } from "../preview/research-crypto-v1.mjs";
import {
  storeDevicePrivateKey, loadDevicePrivateKey, loadDeviceKeyBundle, listDeviceKeyMetadata,
  deleteDevicePrivateKey, researchDeviceVaultInfo
} from "../preview/research-key-vault-v1.mjs";
globalThis.crypto ??= webcrypto;
const ctx = {
  vdcId: "synthetic-vdc", studyId: "synthetic-study", interviewId: "synthetic-interview",
  fieldPurpose: "vault-test", keyVersion: "v1", schemaVersion: 1
};

test("IndexedDB persists a non-extractable CryptoKey object and it can decrypt after reload", async () => {
  const pair = await createDeviceKeyPair();
  const deviceId = "synthetic-device-a";
  await storeDevicePrivateKey({ deviceId, keyPair: pair });
  const loaded = await loadDevicePrivateKey(deviceId);
  assert.ok(loaded);
  assert.equal(loaded.privateKey.extractable, false);
  assert.deepEqual(loaded.publicKeyJwk, pair.publicKeyJwk);
  const envelope = await encryptResearchRecord({
    payload: { testValue: "synthetic persisted-key round trip" }, context: ctx,
    recipients: [{ deviceId, publicKeyJwk: pair.publicKeyJwk }]
  });
  assert.deepEqual(await decryptResearchRecord({
    envelope, context: ctx, deviceId, privateKey: loaded.privateKey
  }), { testValue: "synthetic persisted-key round trip" });
});

test("vault persists a separate non-extractable ECDSA proof key and signs server challenges", async () => {
  const encryptionPair = await createDeviceKeyPair();
  const proofPair = await createDeviceProofKeyPair();
  const deviceId = "synthetic-device-proof";
  await storeDevicePrivateKey({ deviceId, keyPair: encryptionPair, proofKeyPair: proofPair });
  const loaded = await loadDeviceKeyBundle(deviceId);
  assert.ok(loaded);
  assert.equal(loaded.privateKey.extractable, false);
  assert.equal(loaded.proofPrivateKey.extractable, false);
  assert.equal(loaded.proofPrivateKey.algorithm.name, "ECDSA");
  assert.equal(loaded.proofPrivateKey.algorithm.namedCurve, "P-256");
  assert.ok(loaded.proofPrivateKey.usages.includes("sign"));
  assert.equal("d" in loaded.proofPublicKeyJwk, false);

  const challenge = "a".repeat(64);
  const signature = await signDeviceProofChallenge({
    privateKey: loaded.proofPrivateKey, challengeValue: challenge
  });
  assert.match(signature, /^[A-Za-z0-9_-]{86}$/);
  const publicKey = await webcrypto.subtle.importKey(
    "jwk", loaded.proofPublicKeyJwk,
    { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"]
  );
  const raw = Uint8Array.from(atob(signature.replace(/-/g, "+").replace(/_/g, "/")), c => c.charCodeAt(0));
  assert.equal(await webcrypto.subtle.verify(
    { name: "ECDSA", hash: "SHA-256" }, publicKey, raw,
    new TextEncoder().encode(challenge)
  ), true);
  await assert.rejects(
    signDeviceProofChallenge({ privateKey: loaded.proofPrivateKey, challengeValue: "bad" }),
    /INVALID_DEVICE_PROOF_CHALLENGE/
  );
});

test("metadata listing never returns the private CryptoKey", async () => {
  const pair = await createDeviceKeyPair();
  await storeDevicePrivateKey({ deviceId: "synthetic-device-b", keyPair: pair });
  const rows = await listDeviceKeyMetadata();
  const row = rows.find(x => x.deviceId === "synthetic-device-b");
  assert.ok(row);
  assert.equal("privateKey" in row, false);
  assert.equal("proofPrivateKey" in row, false);
  assert.equal(row.hasProofSigningKey, false);
  assert.equal(row.localState, "not-enrolled");
  assert.equal("d" in row.publicKeyJwk, false);
});

test("vault rejects extractable or non-ECDH private keys", async () => {
  const extractable = await webcrypto.subtle.generateKey(
    { name: "ECDH", namedCurve: "P-256" }, true, ["deriveBits"]
  );
  await assert.rejects(
    storeDevicePrivateKey({
      deviceId: "synthetic-bad-device",
      keyPair: {
        privateKey: extractable.privateKey,
        publicKeyJwk: await webcrypto.subtle.exportKey("jwk", extractable.publicKey)
      }
    }),
    /NON_EXTRACTABLE_ECDH_PRIVATE_KEY_REQUIRED/
  );
});

test("device key can be explicitly deleted from the local vault", async () => {
  const pair = await createDeviceKeyPair();
  await storeDevicePrivateKey({ deviceId: "synthetic-device-delete", keyPair: pair });
  assert.ok(await loadDevicePrivateKey("synthetic-device-delete"));
  assert.equal(await deleteDevicePrivateKey("synthetic-device-delete"), true);
  assert.equal(await loadDevicePrivateKey("synthetic-device-delete"), null);
});

test("vault metadata makes its storage boundary explicit", () => {
  assert.equal(researchDeviceVaultInfo.storesPrivateCryptoKeyObjects, true);
  assert.equal(researchDeviceVaultInfo.storesProofSigningKeyObjects, true);
  assert.equal(researchDeviceVaultInfo.exportsPrivateKeyBytes, false);
  assert.equal(researchDeviceVaultInfo.storesRespondentData, false);
});
