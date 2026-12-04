# Research module — key-management provider assessment

**Status:** Architecture assessment only. No provider selected, account created, billing enabled, keys generated, or production integration authorised.

## Decision criteria

The provider must support VDC-scoped key boundaries, authenticated key operations, auditable administration, rotation and revocation, a workable recovery process, predictable low-volume cost, and a region acceptable for the eventual data-governance decision. Provider-managed secrets are not automatically a general-purpose key-management service.

## Options reviewed

| Option | Published pricing / properties | Fit for this application | Assessment |
|---|---|---|---|
| Google Cloud KMS, software-protected symmetric keys | Published standard software key-version price is about US$0.06 per active key version per month; cryptographic operations about US$0.03 per 10,000. Billing account required. Autokey free allowances apply only to eligible Autokey-created keys and are not assumed for this custom application design. | A managed KEK can wrap per-VDC or per-study DEKs. IAM and audit controls are available. The application must still implement client/device encryption, authorization and recovery correctly. | **Preferred production candidate for a cost-controlled pilot**, subject to region, billing, IAM and threat-model review. Not approved to activate. |
| AWS KMS, customer-managed symmetric keys | Each customer-managed key is US$1/month, prorated; 20,000 requests/month free tier across supported regions. Some request types are excluded. | Mature managed key service, policy controls and audit integration; straightforward envelope-key wrapping. Higher fixed key cost for a multi-VDC service if each VDC receives a separate KMS key. | Strong alternative if the platform later standardises on AWS or requires AWS-native controls. |
| Cloudflare Workers Secrets / Secrets Store | Worker secrets are encrypted configuration values. Secrets Store is documented as open beta, limited to 100 secrets per account in the cited docs, and designed for Worker access. Workers Free has request and CPU limits. | Useful for protecting an edge worker's service credentials. Not a dedicated KMS API with the lifecycle and cryptographic operations required for per-VDC envelope-key wrapping. | Do not use as the primary cryptographic key-management system. Could be considered for backend secret configuration only. |
| Supabase Vault | Stores encrypted secrets in Postgres using a project-managed root key held outside the database. It is intended for database/application secrets; the decrypted view must be tightly protected. | Useful for server-side credentials. It is tied to the Supabase project key boundary, not a VDC-controlled client-side key hierarchy or device recovery system. | Do not use as the respondent-data encryption architecture or as a replacement for a dedicated KMS. |

## Recommended staged approach

### Development and testing — no paid key service

- Continue using disposable CI databases and synthetic data only.
- Use an explicitly named test key-provider adapter that generates ephemeral test keys in process memory for each test run.
- Never commit test keys, store them in GitHub repository variables, reuse them across runs, or use test keys with real respondent data.
- Add contract tests for key creation, wrap, unwrap, rotation, revocation, wrong-VDC denial, audit events and provider outage behaviour.
- The test adapter must fail closed and must not be selectable in a production build.

### Production pilot — candidate Google Cloud KMS

If and when the VDC/business approves a paid provider, run a costed proof of concept with one isolated test VDC and synthetic records. Use one KMS-managed KEK per VDC (or a separately justified key hierarchy), and short-lived, randomly generated DEKs for protected data. Store only wrapped DEKs and key-version metadata with ciphertext. Do not call KMS for every field or every record; perform key wrapping at controlled key lifecycle boundaries.

The quoted standard software-key price suggests a small base cost for a small number of key versions, but actual cost depends on active versions, operation volume, selected region, taxes, support and related cloud resources. Autokey's published free allowances must not be treated as a general free tier for arbitrary custom application keys. Billing must be monitored and budget alerts configured before any live key is created.

## Critical trust-model clarification

A KMS-backed envelope design does not automatically mean the backend cannot read the data. If a server function calls KMS to unwrap a DEK and then returns that DEK to an authorised device, the server execution environment can also access the plaintext DEK. That is a server-trusted encryption model, even though ciphertext is encrypted before database storage.

Before implementation, choose and document one of these trust models:

1. **Server-authorised envelope encryption:** the backend may unwrap a DEK after strong permission, purpose, tenant and audit checks, then securely deliver it to an authorised device over TLS. This is simpler to operate, but privileged backend compromise can expose plaintext.
2. **Device-held end-to-end encryption:** devices hold private decryption keys; the backend stores and routes ciphertext but cannot decrypt ordinary records. Recovery requires a carefully designed VDC recovery key/custodian process. A KMS may protect recovery material, but any backend path that unwraps it weakens the end-to-end guarantee.

Do not describe option 1 as end-to-end encryption. Do not claim option 2 until recovery, device enrolment, revocation, multi-device access and lost-device behaviour have been independently tested.

## Decisions and gates still open

- No provider or cloud account is selected.
- No spending is approved. The user must explicitly approve a paid proof of concept before account provisioning or key creation.
- Confirm the preferred trust model before coding the key API.
- Confirm the data-residency region and cross-border processing implications with the VDC governance process.
- Define the custodian appointment and dual-control recovery policy through a VDC resolution.
- Build a cost estimate using the expected number of VDCs, active key versions, rotation cadence and monthly unwrap operations.
- Test provider outage, account suspension, key disablement, recovery, rotation, restore, tenant-boundary enforcement and audit completeness.
- Keep the existing Supabase projects unchanged. Supabase Vault is not being enabled or modified for this work.

## Sources checked

- Google Cloud KMS pricing: https://cloud.google.com/kms/pricing
- Google Cloud KMS Autokey: https://docs.cloud.google.com/kms/docs/kms-autokey
- AWS KMS pricing: https://aws.amazon.com/kms/pricing/
- Cloudflare Workers secrets: https://developers.cloudflare.com/workers/configuration/secrets/
- Cloudflare Secrets Store: https://developers.cloudflare.com/secrets-store/
- Supabase Vault: https://supabase.com/docs/guides/database/vault
- Supabase pgsodium guidance: https://supabase.com/docs/guides/database/extensions/pgsodium
