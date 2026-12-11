import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

test("offline preview and Edge gateway use identical cryptographic primitives", async () => {
  const [preview, edge] = await Promise.all([
    readFile(new URL("../preview/research-device-crypto.mjs", import.meta.url), "utf8"),
    readFile(new URL("../supabase/functions/_shared/research-device-crypto.mjs", import.meta.url), "utf8"),
  ]);
  assert.equal(preview, edge);
});
