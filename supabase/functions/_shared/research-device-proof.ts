const encoder = new TextEncoder();

export interface P256PublicJwk {
  kty: string;
  crv: string;
  x: string;
  y: string;
  d?: string;
  [key: string]: unknown;
}

export function isPublicP256Jwk(value: unknown): value is P256PublicJwk {
  if (!value || typeof value !== "object") return false;
  const jwk = value as Record<string, unknown>;
  const coordinate = (v: unknown) =>
    typeof v === "string" && v.length === 43 && /^[A-Za-z0-9_-]+$/.test(v);
  return jwk.kty === "EC" && jwk.crv === "P-256" &&
    coordinate(jwk.x) && coordinate(jwk.y) &&
    !("d" in jwk);
}

function toHex(bytes: Uint8Array): string {
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

export async function p256JwkThumbprintHex(value: unknown): Promise<string> {
  if (!isPublicP256Jwk(value)) throw new Error("INVALID_PUBLIC_P256_JWK");
  // RFC 7638 canonical required members for an EC public key, lexicographically ordered.
  const canonical =
    `{"crv":"P-256","kty":"EC","x":"${value.x}","y":"${value.y}"}`;
  const digest = await crypto.subtle.digest("SHA-256", encoder.encode(canonical));
  return toHex(new Uint8Array(digest));
}

function decodeBase64Url(value: string): Uint8Array {
  if (!/^[A-Za-z0-9_-]{86}$/.test(value)) {
    throw new Error("INVALID_SIGNATURE_ENCODING");
  }
  const base64 = value.replace(/-/g, "+").replace(/_/g, "/");
  const binary = atob(base64 + "==");
  return Uint8Array.from(binary, (c) => c.charCodeAt(0));
}

export async function verifyP256DeviceProof(
  publicJwk: unknown,
  challengeValue: string,
  signatureBase64Url: string,
): Promise<boolean> {
  if (!isPublicP256Jwk(publicJwk)) throw new Error("INVALID_PUBLIC_P256_JWK");
  if (typeof challengeValue !== "string" || challengeValue.length !== 64 || !/^[a-f0-9]{64}$/.test(challengeValue)) {
    throw new Error("INVALID_CHALLENGE");
  }
  const key = await crypto.subtle.importKey(
    "jwk",
    publicJwk as JsonWebKey,
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["verify"],
  );
  const signature = decodeBase64Url(signatureBase64Url);
  const signatureBuffer = new ArrayBuffer(signature.byteLength);
  new Uint8Array(signatureBuffer).set(signature);
  return await crypto.subtle.verify(
    { name: "ECDSA", hash: "SHA-256" },
    key,
    signatureBuffer,
    encoder.encode(challengeValue),
  );
}
