import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const app = await readFile(new URL("../../preview/app-v80.js", import.meta.url), "utf8");

function section(start, end) {
  const from = app.indexOf(start);
  assert.notEqual(from, -1, `missing source section: ${start}`);
  const to = app.indexOf(end, from);
  assert.notEqual(to, -1, `missing section boundary: ${end}`);
  return app.slice(from, to);
}

test("central session lock clears protected in-memory state and hides the workspace", () => {
  const lock = section("function lockProtectedSession(", '$("#signOutBtn").addEventListener');
  for (const token of [
    "currentUser = null", "currentVdcId = null", "currentRoleCodes = new Set()",
    "records = []", "localRecords = []", "selectedProfileMemberId = null",
    'authenticatedUserId = "unavailable"', "membershipMembers = []",
    "financeTransactionCache = new Map()", "reportRows = []", "vdcDocuments = []",
    'document.querySelectorAll("#appShell .records-list")', 'document.querySelectorAll("#appShell form")',
    'node.hidden = true', 'membershipPrint.replaceChildren()',
    '$("#appShell").hidden = true', '$("#loginScreen").hidden = false'
  ]) assert.ok(lock.includes(token), `session lock is missing: ${token}`);
});

test("session lock preserves device drafts and does not clear browser storage", () => {
  const lock = section("function lockProtectedSession(", '$("#signOutBtn").addEventListener');
  assert.doesNotMatch(lock, /localStorage\s*\.\s*(clear|removeItem)\s*\(/);
  assert.doesNotMatch(lock, /indexedDB\s*\.\s*deleteDatabase/);
  assert.match(app, /Local Officer Toolkit records remain in localStorage/);
});

test("external Supabase sign-out centrally locks the app without async callback work", () => {
  const listener = section("supabaseClient.auth.onAuthStateChange(", "// Re-check account status");
  assert.match(listener, /event === "SIGNED_OUT"/);
  assert.match(listener, /lockProtectedSession\(/);
  assert.doesNotMatch(listener, /onAuthStateChange\s*\(\s*async/);
  assert.match(listener, /event === "PASSWORD_RECOVERY"/);
  assert.ok(listener.includes('const standardLoginCard = $("#loginScreen > .login-card");'));
  assert.ok(listener.includes("standardLoginCard.hidden = true"));
});

test("explicit sign-out uses the same central lock path", () => {
  const handler = section('$("#signOutBtn").addEventListener', "async function restoreLoginSession");
  assert.match(handler, /supabaseClient\.auth\.signOut\(\)/);
  assert.match(handler, /lockProtectedSession\("You have signed out\."/);
});

test("account bootstrap and session restoration reject stale asynchronous results", () => {
  const open = section("async function openUserAccount(", "async function initializeUserContext");
  const restore = section("async function restoreLoginSession", "supabaseClient.auth.onAuthStateChange");
  assert.ok(open.includes("const generation = ++authLifecycleGeneration"));
  assert.match(open, /generation !== authLifecycleGeneration/);
  assert.match(open, /currentUser\?\.id !== user\.id/);
  assert.match(restore, /const generation = authLifecycleGeneration/);
  assert.match(restore, /generation !== authLifecycleGeneration/);
});

test("missing, inactive or unverifiable VDC accounts fail closed", () => {
  const open = section("async function openUserAccount(", "async function initializeUserContext");
  assert.match(open, /if \(error\)[\s\S]*?lockProtectedSession/);
  assert.match(open, /if \(!account\)[\s\S]*?lockProtectedSession/);
  assert.match(open, /account\.account_status !== "active"[\s\S]*?lockProtectedSession/);
  assert.match(open, /if \(!currentVdcId\)[\s\S]*?lockProtectedSession/);
});

test("returning to a visible app revalidates account status and locks revoked accounts", () => {
  const revalidation = section("async function revalidateActiveAccount", "const publicVerificationToken");
  assert.match(revalidation, /\.from\("user_accounts"\)/);
  assert.match(revalidation, /account_status/);
  assert.match(revalidation, /account\?\.account_status !== "active"/);
  assert.match(revalidation, /lockProtectedSession\(/);
  assert.match(revalidation, /visibilitychange/);
  assert.match(revalidation, /addEventListener\("focus"/);
});

test("reauthentication restores only the signed-in user's existing local draft key", () => {
  const open = section("async function openUserAccount(", "async function initializeUserContext");
  assert.match(open, /STORAGE_KEY = STORAGE_KEY_BASE \+ "_" \+ user\.id/);
  assert.match(open, /localRecords = loadRecords\(\)/);
  assert.match(app, /standardLoginCard\.hidden = false/);
});
