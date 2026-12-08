// RFC 8785 JSON Canonicalization Scheme for JSON values parsed from request bodies.
// Object keys are sorted by JavaScript's UTF-16 code-unit ordering, as required by JCS.
// Number serialization and string escaping use ECMAScript JSON.stringify semantics.

function assertWellFormedUnicode(value) {
  for (let i = 0; i < value.length; i++) {
    const code = value.charCodeAt(i);
    if (code >= 0xd800 && code <= 0xdbff) {
      const next = value.charCodeAt(i + 1);
      if (!(next >= 0xdc00 && next <= 0xdfff)) {
        throw new TypeError("JCS_INVALID_UNICODE");
      }
      i++;
    } else if (code >= 0xdc00 && code <= 0xdfff) {
      throw new TypeError("JCS_INVALID_UNICODE");
    }
  }
}

export function canonicalizeJcs(value) {
  if (value === null) return "null";
  if (typeof value === "string") {
    assertWellFormedUnicode(value);
    return JSON.stringify(value);
  }
  if (typeof value === "boolean") return value ? "true" : "false";
  if (typeof value === "number") {
    if (!Number.isFinite(value)) throw new TypeError("JCS_INVALID_NUMBER");
    return JSON.stringify(value);
  }
  if (Array.isArray(value)) {
    return "[" + value.map((item) => canonicalizeJcs(item)).join(",") + "]";
  }
  if (typeof value === "object") {
    const prototype = Object.getPrototypeOf(value);
    if (prototype !== Object.prototype && prototype !== null) {
      throw new TypeError("JCS_UNSUPPORTED_OBJECT");
    }
    const keys = Object.keys(value).sort();
    const entries = keys.map((key) => {
      assertWellFormedUnicode(key);
      return JSON.stringify(key) + ":" + canonicalizeJcs(value[key]);
    });
    return "{" + entries.join(",") + "}";
  }
  throw new TypeError("JCS_UNSUPPORTED_VALUE");
}
