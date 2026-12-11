import { registerPlugin } from '@capacitor/core';

const ResearchDeviceKey = registerPlugin('ResearchDeviceKey');
const PAYLOAD = 'TORRO-BAH-SYNTHETIC-RESEARCH-TEST-PAYLOAD-V1';
const CONTEXT = Object.freeze({
  vdcId: 'TORRO-BAH-SYNTHETIC',
  studyId: 'SYNTHETIC-STUDY-0001',
  recordId: 'SYNTHETIC-RECORD-0001',
  purpose: 'device-key-proof-test'
});
let envelope = null;
let deleted = false;
const statusNode = document.getElementById('status');
const buttons = Array.from(document.querySelectorAll('button'));

function report(message) {
  statusNode.textContent = message;
}
function errorCode(error) {
  return error && typeof error.code === 'string' ? error.code : 'UNKNOWN_ERROR';
}
async function run(buttonId, operation) {
  buttons.forEach(button => { button.disabled = true; });
  try {
    await operation();
  } catch (error) {
    report('Operation failed closed (' + errorCode(error) + '). No plaintext is shown.');
  } finally {
    buttons.forEach(button => { button.disabled = false; });
  }
}
function contextWith(overrides) {
  return Object.assign({}, CONTEXT, overrides || {});
}

document.getElementById('create').addEventListener('click', () => run('create', async () => {
  const result = await ResearchDeviceKey.createKey();
  deleted = false;
  report('Key creation/status returned. Exists: ' + String(result.exists) +
    '\nAuthentication required: ' + String(result.authenticationRequired) +
    '\nPolicy: ' + String(result.authenticationPolicy) +
    '\nReported security level: ' + String(result.securityLevel || 'not reported') +
    '\nProduction ready: ' + String(result.productionReady));
}));

document.getElementById('encrypt').addEventListener('click', () => run('encrypt', async () => {
  const result = await ResearchDeviceKey.encrypt(Object.assign({
    plaintext: PAYLOAD
  }, CONTEXT));
  envelope = { ciphertext: result.ciphertext, iv: result.iv };
  report('Encryption succeeded after the device authentication prompt. Ciphertext retained in memory only.');
}));

document.getElementById('decrypt').addEventListener('click', () => run('decrypt', async () => {
  if (!envelope) throw Object.assign(new Error('No in-memory test envelope.'), { code: 'NO_ENVELOPE' });
  const result = await ResearchDeviceKey.decrypt(Object.assign({}, envelope, CONTEXT));
  if (result.plaintext !== PAYLOAD) throw Object.assign(new Error('Payload mismatch.'), { code: 'ROUND_TRIP_MISMATCH' });
  report('PASS: authenticated decryption recovered the exact fixed synthetic payload. Payload was not displayed.');
}));

document.getElementById('wrong-context').addEventListener('click', () => run('wrong-context', async () => {
  if (!envelope) throw Object.assign(new Error('Encrypt the fixed payload first.'), { code: 'NO_ENVELOPE' });
  try {
    await ResearchDeviceKey.decrypt(Object.assign({}, envelope, contextWith({ purpose: 'wrong-purpose' })));
    report('FAIL: decryption accepted a changed purpose context.');
  } catch (error) {
    report(errorCode(error) === 'CRYPTO_OPERATION_FAILED'
      ? 'PASS: wrong authenticated context was rejected after device authentication.'
      : 'INCONCLUSIVE: operation rejected with ' + errorCode(error) + '. Confirm the biometric prompt was completed before counting this test.');
  }
}));

document.getElementById('tamper').addEventListener('click', () => run('tamper', async () => {
  if (!envelope) throw Object.assign(new Error('Encrypt the fixed payload first.'), { code: 'NO_ENVELOPE' });
  const damaged = envelope.ciphertext.slice(0, -1) + (envelope.ciphertext.slice(-1) === 'A' ? 'B' : 'A');
  try {
    await ResearchDeviceKey.decrypt(Object.assign({ ciphertext: damaged, iv: envelope.iv }, CONTEXT));
    report('FAIL: modified ciphertext was accepted.');
  } catch (error) {
    report(errorCode(error) === 'CRYPTO_OPERATION_FAILED'
      ? 'PASS: modified ciphertext was rejected after device authentication.'
      : 'INCONCLUSIVE: operation rejected with ' + errorCode(error) + '. Confirm the biometric prompt was completed before counting this test.');
  }
}));

document.getElementById('delete').addEventListener('click', () => run('delete', async () => {
  const result = await ResearchDeviceKey.deleteKey();
  deleted = true;
  report('Proof key deleted: ' + String(result.exists === false) +
    '\nWarning: existing test ciphertext is now intentionally unreadable.');
}));

document.getElementById('missing-key').addEventListener('click', () => run('missing-key', async () => {
  if (!deleted || !envelope) throw Object.assign(new Error('Delete the key after creating an encrypted test envelope.'), { code: 'TEST_ORDER_INVALID' });
  try {
    await ResearchDeviceKey.decrypt(Object.assign({}, envelope, CONTEXT));
    report('FAIL: decryption succeeded after key deletion.');
  } catch (error) {
    report(errorCode(error) === 'DECRYPT_INIT_FAILED'
      ? 'PASS: deleted key cannot decrypt the retained test envelope.'
      : 'INCONCLUSIVE: operation rejected with ' + errorCode(error) + '.');
  } finally {
    envelope = null;
  }
}));
