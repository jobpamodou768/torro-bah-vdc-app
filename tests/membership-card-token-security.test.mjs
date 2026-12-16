import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const migration = await readFile(new URL("../docs/preview-migrations/202612160003_restrict_membership_card_qr_token_to_membership_managers.sql", import.meta.url), "utf8");
const client = await readFile(new URL("../preview/app-v80.js", import.meta.url), "utf8");
const entrypoint = await readFile(new URL("../preview/index.html", import.meta.url), "utf8");

test("new membership QR tokens are random, hashed, and never persisted in plaintext", () => {
  assert.match(migration, /extensions\.gen_random_bytes\(32\)/);
  assert.match(migration, /extensions\.digest\(convert_to\(new_token, 'UTF8'\), 'sha256'\)/);
  assert.match(migration, /verification_token, token_hash/);
  assert.match(migration, /null,\s*extensions\.digest/);
  assert.match(migration, /octet_length\(token_hash\) = 32/);
});

test("legacy UUID cards remain verifiable while new cards use token hashes", () => {
  assert.match(migration, /ci\.token_hash = extensions\.digest/);
  assert.match(migration, /ci\.verification_token::text = btrim\(card_token\)/);
  assert.match(migration, /Existing UUID tokens remain valid as legacy credentials/);
});

test("card details never reveal new hashed tokens and auditors cannot retrieve legacy QR tokens", () => {
  assert.match(migration, /can_retrieve_legacy_qr :=\s*public\.has_vdc_permission\('manage_members', target_vdc\)/);
  assert.match(migration, /when can_retrieve_legacy_qr and ci\.token_hash is null/);
  assert.match(migration, /else null::text/);
});

test("Preview client does not offer printing without an available QR credential", () => {
  assert.match(client, /if\(card\.verification_token\)/);
  assert.match(client, /#printMembershipCardBtn"\)\.hidden=true/);
  assert.match(client, /The QR token is shown only once at issuance/);
  assert.match(client, /Issue replacement card & create new QR/);
  assert.match(client, /issueMembershipCardBtn"\)\.textContent="Issue membership card"/);
});

test("Preview client treats QR generation failure as partial issuance, not a printable success", () => {
  assert.match(client, /let qrReady=false/);
  assert.match(client, /#printMembershipCardBtn"\)\.hidden=!qrReady/);
  assert.match(client, /The raw token is not stored and cannot be recovered/);
});

test("Preview entrypoint cache-busts the updated membership-card client", () => {
  assert.match(entrypoint, /app-v80\.js\?v=133/);
});
