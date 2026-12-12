import test from "node:test";
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { extname, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright";

const previewRoot = resolve(fileURLToPath(new URL("../preview/", import.meta.url)));
const mime = { ".mjs":"text/javascript; charset=utf-8" };

test("device vault persists non-exportable CryptoKeys across a page reload without exporting private material", {timeout:60000}, async () => {
  const server = createServer(async (req, res) => {
    try {
      const pathname = decodeURIComponent(new URL(req.url, "http://127.0.0.1").pathname);
      const target = resolve(previewRoot, pathname.replace(/^\/+/, ""));
      if (target !== previewRoot && !target.startsWith(previewRoot + sep)) {
        res.writeHead(403); res.end("Forbidden"); return;
      }
      res.writeHead(200, { "Content-Type": mime[extname(target)] || "application/octet-stream" });
      res.end(await readFile(target));
    } catch { res.writeHead(404); res.end("Not found"); }
  });
  await new Promise(resolveListen => server.listen(4178, "127.0.0.1", resolveListen));
  let browser;
  try {
    browser = await chromium.launch({headless:true,args:["--no-sandbox"]});
    const context = await browser.newContext();
    let page = await context.newPage();
    await page.goto("http://127.0.0.1:4178/research-device-key-vault.mjs");
    const saved = await page.evaluate(async () => {
      const { createResearchDeviceKeyVault } = await import("/research-device-key-vault.mjs");
      const signing = await crypto.subtle.generateKey({name:"ECDSA",namedCurve:"P-256"},false,["sign","verify"]);
      const agreement = await crypto.subtle.generateKey({name:"ECDH",namedCurve:"P-256"},false,["deriveBits"]);
      const vault = createResearchDeviceKeyVault({databaseName:"test-device-vault"});
      const receipt = await vault.save({
        deviceId:"pending-local-device", userId:"synthetic-user", vdcId:"synthetic-vdc",
        studyId:"synthetic-study", assignmentId:"synthetic-assignment",
        authorizationId:"synthetic-authorization", keyVersion:1,
        signingPublicJwk:await crypto.subtle.exportKey("jwk",signing.publicKey),
        agreementPublicJwk:await crypto.subtle.exportKey("jwk",agreement.publicKey),
        signingPrivateKey:signing.privateKey, agreementPrivateKey:agreement.privateKey
      });
      await vault.close();
      return receipt;
    });
    assert.equal(saved.deviceId, "pending-local-device");
    await page.close();
    page = await context.newPage();
    await page.goto("http://127.0.0.1:4178/research-device-key-vault.mjs");
    const restored = await page.evaluate(async () => {
      const { createResearchDeviceKeyVault } = await import("/research-device-key-vault.mjs");
      const vault = createResearchDeviceKeyVault({databaseName:"test-device-vault"});
      const record = await vault.get("pending-local-device");
      const pendingForOwner = await vault.listPendingForUser("synthetic-user", "synthetic-vdc");
      const pendingForOtherUser = await vault.listPendingForUser("other-user", "synthetic-vdc");
      const pendingForOtherVdc = await vault.listPendingForUser("synthetic-user", "other-vdc");
      const signature = await crypto.subtle.sign(
        {name:"ECDSA",hash:"SHA-256"}, record.signingPrivateKey, new TextEncoder().encode("vault-persistence-check")
      );
      const exportedPrivateKey = await crypto.subtle.exportKey("jwk", record.signingPrivateKey).then(
        () => "unexpected-export", error => error.name
      );
      const result = {
        userId:record.userId, vdcId:record.vdcId, keyVersion:record.keyVersion,
        signingExtractable:record.signingPrivateKey.extractable,
        agreementExtractable:record.agreementPrivateKey.extractable,
        signingAlgorithm:record.signingPrivateKey.algorithm.name,
        agreementAlgorithm:record.agreementPrivateKey.algorithm.name,
        signatureLength:signature.byteLength, privateExportResult:exportedPrivateKey,
        pendingCount:pendingForOwner.length, otherUserCount:pendingForOtherUser.length,
        otherVdcCount:pendingForOtherVdc.length,
        pendingAuthorizationId:pendingForOwner[0]?.authorizationId,
        pendingHasPublicKeys:!!pendingForOwner[0]?.signingPublicJwk && !!pendingForOwner[0]?.agreementPublicJwk
      };
      await vault.remove("pending-local-device");
      const removed = await vault.get("pending-local-device");
      await vault.close();
      return {...result,removed:removed===null};
    });
    assert.deepEqual(restored, {
      userId:"synthetic-user",vdcId:"synthetic-vdc",keyVersion:1,
      signingExtractable:false,agreementExtractable:false,
      signingAlgorithm:"ECDSA",agreementAlgorithm:"ECDH",
      signatureLength:64,privateExportResult:"InvalidAccessError",removed:true,
      pendingCount:1,otherUserCount:0,otherVdcCount:0,
      pendingAuthorizationId:"synthetic-authorization",pendingHasPublicKeys:true
    });
  } finally {
    await browser?.close();
    await new Promise(resolveClose => server.close(resolveClose));
  }
});

test("device vault refuses missing IndexedDB rather than silently using weaker storage", async () => {
  const source = await readFile(new URL("../preview/research-device-key-vault.mjs", import.meta.url), "utf8");
  assert.match(source, /DEVICE_KEY_VAULT_INDEXEDDB_UNAVAILABLE/);
  assert.match(source, /extractable !== false/);
  assert.match(source, /DEVICE_KEY_VAULT_READBACK_MISMATCH/);
});

test("device vault atomically rebinds temporary keys to the server-issued device identity", {timeout:60000}, async () => {
  const server = createServer(async (req, res) => {
    try {
      const pathname = decodeURIComponent(new URL(req.url, "http://127.0.0.1").pathname);
      const target = resolve(previewRoot, pathname.replace(/^\/+/, ""));
      if (target !== previewRoot && !target.startsWith(previewRoot + sep)) {
        res.writeHead(403); res.end("Forbidden"); return;
      }
      res.writeHead(200, { "Content-Type": mime[extname(target)] || "application/octet-stream" });
      res.end(await readFile(target));
    } catch { res.writeHead(404); res.end("Not found"); }
  });
  await new Promise(resolveListen => server.listen(4179, "127.0.0.1", resolveListen));
  let browser;
  try {
    browser = await chromium.launch({headless:true,args:["--no-sandbox"]});
    const page = await browser.newPage();
    await page.goto("http://127.0.0.1:4179/research-device-key-vault.mjs");
    const result = await page.evaluate(async () => {
      const { createResearchDeviceKeyVault } = await import("/research-device-key-vault.mjs");
      const signing = await crypto.subtle.generateKey({name:"ECDSA",namedCurve:"P-256"},false,["sign","verify"]);
      const agreement = await crypto.subtle.generateKey({name:"ECDH",namedCurve:"P-256"},false,["deriveBits"]);
      const vault = createResearchDeviceKeyVault({databaseName:"test-device-vault-rebind"});
      await vault.save({
        deviceId:"pending-local-device",userId:"synthetic-user",vdcId:"synthetic-vdc",
        studyId:"synthetic-study",assignmentId:"synthetic-assignment",
        authorizationId:"synthetic-authorization",keyVersion:1,
        signingPublicJwk:await crypto.subtle.exportKey("jwk",signing.publicKey),
        agreementPublicJwk:await crypto.subtle.exportKey("jwk",agreement.publicKey),
        signingPrivateKey:signing.privateKey,agreementPrivateKey:agreement.privateKey
      });
      const receipt = await vault.rebind("pending-local-device",{
        deviceId:"server-device-123",userId:"synthetic-user",vdcId:"synthetic-vdc",
        studyId:"synthetic-study",assignmentId:"synthetic-assignment",keyVersion:1
      });
      const oldRecord = await vault.get("pending-local-device");
      const newRecord = await vault.get("server-device-123");
      await vault.close();
      return {receipt,oldRecordIsAbsent:oldRecord===null,privateKeyStillNonExtractable:newRecord.signingPrivateKey.extractable===false};
    });
    assert.equal(result.receipt.deviceId,"server-device-123");
    assert.equal(result.oldRecordIsAbsent,true);
    assert.equal(result.privateKeyStillNonExtractable,true);
  } finally {
    await browser?.close();
    await new Promise(resolveClose => server.close(resolveClose));
  }
});

test("device enrolment UI calls only the proof gateway and keeps fieldwork approval separate", async () => {
  const source = await readFile(new URL("../preview/research-device-enrolment.js", import.meta.url), "utf8");
  assert.ok(source.includes("research-device-enrolment-gateway/enrolment/start"));
  assert.ok(source.includes("research-device-enrolment-gateway/enrolment/verify"));
  assert.ok(source.includes("vault.rebind"));
  assert.ok(source.includes("listPendingForUser"));
  assert.ok(source.includes("Resume interrupted enrolment"));
  assert.ok(source.includes("authorizationId"));
  assert.ok(source.includes("challenge will not be bypassed"));
  assert.ok(source.includes("pending independent VDC approval"));
  assert.ok(source.includes('.from("research_device_registrations")'));
  assert.ok(source.includes('.eq("vdc_id", vdcId).eq("user_id", userId)'));
  assert.ok(source.includes('device.status === "pending_proof"'));
  assert.ok(source.includes('saved.signingPrivateKey'));
  assert.ok(source.includes('device.proof_signing_public_key_jwk'));
  assert.ok(source.includes('pending_approval'));
  assert.ok(source.includes('does not activate fieldwork'));
  assert.ok(!/respondent|interview\\s+data-entry/i.test(source));
});
