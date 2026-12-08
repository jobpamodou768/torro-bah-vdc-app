import test from "node:test";
import assert from "node:assert/strict";
import { canonicalizeJcs } from "../supabase/functions/_shared/research-jcs.mjs";

test("JCS sorts object keys recursively using UTF-16 code-unit order", () => {
  assert.equal(
    canonicalizeJcs({ z: 1, a: { y: true, b: null }, m: ["x", 2] }),
    '{"a":{"b":null,"y":true},"m":["x",2],"z":1}',
  );
});

test("JCS uses ECMAScript number serialization required by RFC 8785", () => {
  assert.equal(
    canonicalizeJcs({ numbers: [333333333.33333329, 1e30, 4.5, 2e-3, 1e-27, -0] }),
    '{"numbers":[333333333.3333333,1e+30,4.5,0.002,1e-27,0]}',
  );
});

test("JCS preserves valid Unicode and escapes JSON control characters", () => {
  assert.equal(
    canonicalizeJcs({ text: "Gambia 🇬🇲\nVillage" }),
    '{"text":"Gambia 🇬🇲\\nVillage"}',
  );
});

test("JCS rejects unpaired UTF-16 surrogates in values and keys", () => {
  assert.throws(() => canonicalizeJcs("\ud800"), /JCS_INVALID_UNICODE/);
  assert.throws(() => canonicalizeJcs({ "\udc00": "invalid key" }), /JCS_INVALID_UNICODE/);
});

test("JCS rejects non-JSON values instead of silently normalizing them", () => {
  assert.throws(() => canonicalizeJcs(Number.NaN), /JCS_INVALID_NUMBER/);
  assert.throws(() => canonicalizeJcs(undefined), /JCS_UNSUPPORTED_VALUE/);
});
