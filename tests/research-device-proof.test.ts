import {
  assertEquals,
  assertRejects,
} from "https://deno.land/std@0.224.0/assert/mod.ts";
import {
  p256JwkThumbprintHex,
  verifyP256DeviceProof,
} from "../supabase/functions/_shared/research-device-proof.ts";

function toBase64Url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/=/g, "").replace(/\+/g, "-").replace(/\//g, "_");
}

Deno.test("RFC 7638 thumbprint is stable and excludes non-required JWK metadata", async () => {
  const pair = await crypto.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" },
    true,
    ["sign", "verify"],
  ) as CryptoKeyPair;
  const jwk = await crypto.subtle.exportKey("jwk", pair.publicKey);
  const withMetadata = { ...jwk, alg: "ES256", key_ops: ["verify"], ext: true };
  assertEquals(
    await p256JwkThumbprintHex(jwk),
    await p256JwkThumbprintHex(withMetadata),
  );
});

Deno.test("ECDSA proof verifies only for the exact challenge", async () => {
  const pair = await crypto.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" },
    true,
    ["sign", "verify"],
  ) as CryptoKeyPair;
  const jwk = await crypto.subtle.exportKey("jwk", pair.publicKey);
  const challenge = "ab".repeat(32);
  const signature = new Uint8Array(await crypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" },
    pair.privateKey,
    new TextEncoder().encode(challenge),
  ));
  const encoded = toBase64Url(signature);
  assertEquals(await verifyP256DeviceProof(jwk, challenge, encoded), true);
  assertEquals(await verifyP256DeviceProof(jwk, "cd".repeat(32), encoded), false);
});

Deno.test("private JWK material and malformed signatures fail closed", async () => {
  const pair = await crypto.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" },
    true,
    ["sign", "verify"],
  ) as CryptoKeyPair;
  const pub = await crypto.subtle.exportKey("jwk", pair.publicKey);
  const priv = await crypto.subtle.exportKey("jwk", pair.privateKey);
  await assertRejects(() => p256JwkThumbprintHex(priv), Error, "INVALID_PUBLIC_P256_JWK");
  await assertRejects(
    () => verifyP256DeviceProof(pub, "ab".repeat(32), "bad"),
    Error,
    "INVALID_SIGNATURE_ENCODING",
  );
});
