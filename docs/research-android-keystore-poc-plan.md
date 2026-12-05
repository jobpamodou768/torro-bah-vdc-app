# Android Keystore proof-of-concept plan

**Status:** implementation plan only; not a production security control.
**Related decision:** `docs/decisions/research-device-held-encryption-architecture-adr.md`
**Current branch:** `feature/research-device-held-encryption-adr`

## Repository finding

The current APK workflow creates a fresh Capacitor 6 Android project during CI with `npx cap add android`. The generated `android/` directory is not currently a maintained source module in this branch. The application is a web app whose JavaScript is copied into Capacitor's `www/` directory.

This means an Android Keystore proof must add and preserve native source code as a first-class repository artifact. Editing a generated Android project only inside a CI job would be ephemeral and would not constitute a maintainable implementation.

## Scope of the next proof

Build an isolated Capacitor Android plugin that demonstrates Android Keystore key generation and use. It must not be exposed in the VDC user interface or called by production workflows during this proof.

The proof should demonstrate:

1. Generate a device key pair inside Android Keystore; private key material is non-exportable.
2. Report whether the key is hardware-backed / StrongBox-backed where Android supports reliable attestation or key security-level inspection. Report "unknown" rather than guessing when unsupported.
3. Require an explicit device-authentication policy before private-key use; document Android-version and device capability differences.
4. Encrypt and decrypt a synthetic test payload only, with authenticated context binding (VDC, study, record, purpose, format version).
5. Reject wrong-device, wrong-context, tampered-ciphertext and unauthenticated operations.
6. Demonstrate key invalidation behavior and safe failure when a key becomes unavailable.
7. Keep private key bytes out of JavaScript, logs, analytics, local preferences, files and network requests.
8. Expose only narrow asynchronous bridge methods; never expose raw private key material or a generic signing/decryption oracle.

## Implementation shape

- Add maintained native plugin source under a repository-owned Android source directory.
- Update the APK build workflow to copy/register that source after Capacitor generates the Android shell, so every build uses the reviewed implementation.
- Pin Capacitor and Android build dependencies; avoid floating versions.
- Keep the plugin disabled from the live app until a separate reviewed integration change is approved.
- Add Android unit/instrumentation tests and a CI build job. Emulator tests can validate API behavior, but cannot prove a physical device's hardware-backed security.
- Validate hardware-backed behavior on at least one supported physical Android device before making any hardware-security claim.

## Security and privacy constraints

- Synthetic test payloads only. No respondent data, real VDC records, production credentials or live Supabase changes.
- Do not create or provision cloud KMS/HSM accounts or incur paid services.
- Do not treat a successful emulator test as proof of hardware-backed storage.
- Do not log plaintext, keys, decrypted payloads or sensitive context.
- Do not add a web/PWA fallback that silently stores protected plaintext or keys in browser storage.
- The existing Node.js cryptographic proof remains a protocol test fixture, not the Android implementation.

## Acceptance gate

The Android proof is accepted only when:

- Native source is committed and reproducibly included in APK builds.
- CI compiles the native plugin and runs its automated tests.
- Tests cover non-exportability boundary, authentication-required use, context binding, tamper rejection, key invalidation and fail-closed behavior.
- A physical-device test report records Android version, device model, reported security level and test outcomes without collecting personal identifiers.
- An independent reviewer examines the cryptographic design and bridge API.
- Limitations are documented; no production use is enabled by this proof.

## Explicitly out of scope

This proof does not implement dual-custodian recovery, device enrolment approval, device revocation, offline leases, backup/retention governance, consent management, production database schema, or production fieldwork. Those remain separate gated work items.
