import test from "node:test";
import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { EphemeralKeyProvider } from "./helpers/ephemeral-key-provider.mjs";

const context = {
  purpose: "synthetic-contract-test",
  studyId: "study-test-001",
  recordId: "record-test-001",
  formatVersion: 1
};

function fixture() {
  const provider = new EphemeralKeyProvider();
  provider.createWrappingKey({ vdcId: "vdc-alpha", keyRef: "test-kek" });
  return provider;
}

test("ephemeral provider wraps and unwraps a 256-bit DEK for matching scope", () => {
  const provider = fixture();
  const dataKey = randomBytes(32);
  const envelope = provider.wrapDataKey({
    vdcId: "vdc-alpha", keyRef: "test-kek", dataKey, context
  });
  assert.deepEqual(provider.unwrapDataKey({
    vdcId: "vdc-alpha", keyRef: "test-kek", envelope, context
  }), dataKey);
});

test("VDC boundary and authenticated context mismatch are denied", () => {
  const provider = fixture();
  const envelope = provider.wrapDataKey({
    vdcId: "vdc-alpha", keyRef: "test-kek", dataKey: randomBytes(32), context
  });
  assert.throws(() => provider.unwrapDataKey({
    vdcId: "vdc-beta", keyRef: "test-kek", envelope, context
  }), /unknown_key/);
  assert.throws(() => provider.unwrapDataKey({
    vdcId: "vdc-alpha", keyRef: "test-kek", envelope,
    context: { ...context, purpose: "different-purpose" }
  }), /integrity_or_context_failure/);
});

test("rotation makes the prior version decrypt-only and new version active", () => {
  const provider = fixture();
  const dataKey = randomBytes(32);
  const oldEnvelope = provider.wrapDataKey({
    vdcId: "vdc-alpha", keyRef: "test-kek", dataKey, context
  });
  const rotated = provider.rotateWrappingKey({
    vdcId: "vdc-alpha", keyRef: "test-kek"
  });
  assert.equal(rotated.version, 2);
  assert.deepEqual(provider.unwrapDataKey({
    vdcId: "vdc-alpha", keyRef: "test-kek", envelope: oldEnvelope, context
  }), dataKey);
  const newEnvelope = provider.wrapDataKey({
    vdcId: "vdc-alpha", keyRef: "test-kek", dataKey, context
  });
  assert.equal(newEnvelope.version, 2);
  assert.deepEqual(provider.getKeyStatus({ vdcId: "vdc-alpha", keyRef: "test-kek" })
    .map((item) => item.state), ["decrypt_only", "active"]);
});

test("revoked versions cannot unwrap and provider outage fails closed", () => {
  const provider = fixture();
  const envelope = provider.wrapDataKey({
    vdcId: "vdc-alpha", keyRef: "test-kek", dataKey: randomBytes(32), context
  });
  provider.revokeWrappingKey({
    vdcId: "vdc-alpha", keyRef: "test-kek", version: 1, reason: "synthetic-test"
  });
  assert.throws(() => provider.unwrapDataKey({
    vdcId: "vdc-alpha", keyRef: "test-kek", envelope, context
  }), /key_revoked/);
  provider.setAvailable(false);
  assert.throws(() => provider.getKeyStatus({
    vdcId: "vdc-alpha", keyRef: "test-kek"
  }), /key_provider_unavailable/);
});

test("unknown keys fail closed and audit events contain no key bytes or plaintext", () => {
  const provider = fixture();
  assert.throws(() => provider.getKeyStatus({
    vdcId: "vdc-alpha", keyRef: "missing"
  }), /unknown_key/);
  const dataKey = randomBytes(32);
  provider.wrapDataKey({
    vdcId: "vdc-alpha", keyRef: "test-kek", dataKey, context
  });
  const audit = JSON.stringify(provider.getAuditEvents());
  assert.equal(audit.includes(dataKey.toString("base64")), false);
  assert.equal(audit.includes("synthetic-contract-test"), false);
  assert.match(audit, /wrap/);
});
