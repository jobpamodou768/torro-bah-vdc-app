import test from "node:test";
import assert from "node:assert/strict";
import { webcrypto, randomBytes } from "node:crypto";

const subtle = webcrypto.subtle;
const requiredContextFields = [
  "vdcId", "studyId", "submissionId", "instrumentId",
  "instrumentVersion", "instrumentDigest", "questionId",
  "answerSchemaVersion", "keyVersion"
];

function canonicalAad(context) {
  for (const field of requiredContextFields) {
    if (typeof context[field] !== "string" || context[field].length === 0) {
      throw new TypeError(`Missing authenticated context field: ${field}`);
    }
  }
  return new TextEncoder().encode(JSON.stringify(Object.fromEntries(
    requiredContextFields.map(field => [field, context[field]])
  )));
}

function toBase64Url(bytes) {
  return Buffer.from(bytes).toString("base64url");
}
function fromBase64Url(value) {
  return new Uint8Array(Buffer.from(value, "base64url"));
}

// Test-only fixture helper. It is not imported by or used in application code.
async function encryptFixtureAnswer(answer, context, key, nonce = randomBytes(12)) {
  if (!key || key.algorithm.name !== "AES-GCM" || key.algorithm.length !== 256) {
    throw new TypeError("Expected an AES-GCM-256 CryptoKey");
  }
  if (!(nonce instanceof Uint8Array) || nonce.byteLength !== 12) {
    throw new TypeError("AES-GCM fixture nonce must be exactly 12 bytes");
  }
  const plaintext = new TextEncoder().encode(JSON.stringify(answer));
  const encrypted = await subtle.encrypt(
    { name: "AES-GCM", iv: nonce, additionalData: canonicalAad(context), tagLength: 128 },
    key,
    plaintext
  );
  return {
    algorithm: "AES-256-GCM",
    nonce: toBase64Url(nonce),
    ciphertext: toBase64Url(new Uint8Array(encrypted)),
    keyVersion: context.keyVersion
  };
}

async function decryptFixtureAnswer(envelope, context, key) {
  const clear = await subtle.decrypt(
    { name: "AES-GCM", iv: fromBase64Url(envelope.nonce), additionalData: canonicalAad(context), tagLength: 128 },
    key,
    fromBase64Url(envelope.ciphertext)
  );
  return JSON.parse(new TextDecoder().decode(clear));
}

function contextFixture(overrides = {}) {
  return {
    vdcId: "synthetic-vdc-a",
    studyId: "synthetic-study-01",
    submissionId: "00000000-0000-4000-8000-000000000001",
    instrumentId: "00000000-0000-4000-8000-000000000002",
    instrumentVersion: "3",
    instrumentDigest: "sha256:synthetic-approved-digest",
    questionId: "q-household-size",
    answerSchemaVersion: "1",
    keyVersion: "study-key-v1",
    ...overrides
  };
}

async function makeKey() {
  return subtle.generateKey({ name: "AES-GCM", length: 256 }, false, ["encrypt", "decrypt"]);
}

test("AES-GCM fixture uses a 256-bit key, 96-bit nonce and authenticated context", async () => {
  const key = await makeKey();
  const context = contextFixture();
  const answer = { value: 5 };
  const envelope = await encryptFixtureAnswer(answer, context, key);
  assert.equal(envelope.algorithm, "AES-256-GCM");
  assert.equal(fromBase64Url(envelope.nonce).byteLength, 12);
  assert.equal(envelope.keyVersion, context.keyVersion);
  assert.deepEqual(await decryptFixtureAnswer(envelope, context, key), answer);
});

test("serialized encrypted envelope contains no plaintext answer fields", async () => {
  const key = await makeKey();
  const secretAnswer = "SYNTHETIC-DO-NOT-STORE-PLAINTEXT-48291";
  const envelope = await encryptFixtureAnswer({ value: secretAnswer }, contextFixture(), key);
  const serialized = JSON.stringify(envelope);
  assert.equal(serialized.includes(secretAnswer), false);
  assert.deepEqual(Object.keys(envelope).sort(), ["algorithm", "ciphertext", "keyVersion", "nonce"]);
});

test("authenticated context prevents moving ciphertext to another VDC or question", async () => {
  const key = await makeKey();
  const envelope = await encryptFixtureAnswer({ value: "synthetic" }, contextFixture(), key);
  await assert.rejects(decryptFixtureAnswer(envelope, contextFixture({ vdcId: "synthetic-vdc-b" }), key));
  await assert.rejects(decryptFixtureAnswer(envelope, contextFixture({ questionId: "q-different" }), key));
  await assert.rejects(decryptFixtureAnswer(envelope, contextFixture({ instrumentDigest: "sha256:changed-digest" }), key));
});

test("ciphertext tampering fails authenticated decryption", async () => {
  const key = await makeKey();
  const envelope = await encryptFixtureAnswer({ value: "synthetic" }, contextFixture(), key);
  const bytes = fromBase64Url(envelope.ciphertext);
  bytes[0] ^= 1;
  await assert.rejects(decryptFixtureAnswer({ ...envelope, ciphertext: toBase64Url(bytes) }, contextFixture(), key));
});

test("AAD construction fails closed when a required binding is absent", () => {
  const incomplete = contextFixture();
  delete incomplete.instrumentDigest;
  assert.throws(() => canonicalAad(incomplete), /instrumentDigest/);
});

test("synthetic nonce sample contains no repeats under one test key", async () => {
  const key = await makeKey();
  const seen = new Set();
  for (let i = 0; i < 256; i += 1) {
    const nonce = randomBytes(12);
    const encoded = toBase64Url(nonce);
    assert.equal(seen.has(encoded), false, "Random nonce collision in fixture sample");
    seen.add(encoded);
    await encryptFixtureAnswer({ index: i }, contextFixture({ questionId: `q-${i}` }), key, nonce);
  }
  assert.equal(seen.size, 256);
});
