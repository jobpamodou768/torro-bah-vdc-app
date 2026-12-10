# Preview managed-schema and private-function inventory — 2026-12-10

## Scope and method

This is a read-only inventory of custom Supabase objects outside the ordinary `public` schema. It records catalog metadata and policy expressions only. No application rows, Auth users, credentials, Vault values, Storage object contents, or secrets were queried. No hosted database changes were made.

The inventory supplements the public-schema and migration-ledger reviews. It is not a complete schema dump and does not prove runtime authorization correctness.

## Private schema

The preview project contains two custom functions in the `private` schema:

| Function | Type | Security | search_path | anon EXECUTE | authenticated EXECUTE |
|---|---|---|---|---:|---:|
| `private.is_approved_vdc_member(uuid)` | boolean SQL function | SECURITY DEFINER, STABLE | empty | No | Yes |
| `private.notify_approved_members_of_officer_vacancy()` | trigger function | SECURITY DEFINER | empty | No | No |

### `private.is_approved_vdc_member(uuid)`

The function returns true only when the current Auth user has an active `public.user_accounts` row linked to an approved member in the requested VDC. It is used by the custom document-storage read policy to permit approved members to read selected governance documents.

Review requirements:
- Test with real local Supabase Auth JWTs, not only a mocked `auth.uid()`.
- Verify cross-VDC denial, inactive account denial, non-approved member denial, and approved member access.
- Verify that the SECURITY DEFINER owner and grants are intentional and that the function cannot be used to infer membership in another VDC.

### `private.notify_approved_members_of_officer_vacancy()`

This trigger function inserts vacancy notifications for active accounts belonging to approved members of the same VDC when a vacancy transitions to open. It uses `ON CONFLICT (vacancy_id, user_id) DO NOTHING`.

Review requirements:
- Confirm the trigger is attached only to the intended vacancy table and transition.
- Test same-VDC fan-out, cross-VDC exclusion, inactive-account exclusion, approved-member filtering, and duplicate prevention.
- Keep direct EXECUTE unavailable to API roles; it is trigger-only.

## Custom Storage policies

Seven custom policies were found on `storage.objects`, all scoped to the `authenticated` role:

| Policy | Command | Bucket | Main authorization rule |
|---|---|---|---|
| `vdc_documents_storage_insert` | INSERT | `vdc-documents` | Requires VDC-scoped document-management permission, or the narrower finance-document permissions for defined financial categories. |
| `vdc_documents_storage_select` | SELECT | `vdc-documents` | Requires a matching `public.vdc_documents` row and appropriate document permission; approved members may read the specified governance categories; finance categories require the corresponding finance permission or qualifying uploader/verification context. |
| `vdc_documents_storage_delete_unregistered` | DELETE | `vdc-documents` | Allows deletion only for an authenticated uploader with document-management permission when no registered document row references the object path. |
| `vdc_member_photos_upload` | INSERT | `vdc-member-photos` | Requires a VDC folder prefix and VDC-scoped `manage_members` permission. |
| `vdc_member_photos_view` | SELECT | `vdc-member-photos` | Requires VDC-scoped `view_members` permission. |
| `vdc_member_photos_update` | UPDATE | `vdc-member-photos` | Requires VDC-scoped `manage_members` permission for both existing and replacement object paths. |
| `vdc_member_photos_delete` | DELETE | `vdc-member-photos` | Requires VDC-scoped `manage_members` permission. |

Note: the catalog returned seven policy rows: three document policies and four member-photo policies. The table above lists all seven.

### Storage-policy acceptance tests required

- A user in VDC A cannot list, read, upload, update, or delete objects under VDC B paths.
- A user without the relevant permission cannot access either bucket.
- Approved members can read only the expressly permitted governance document categories.
- Ordinary members cannot read financial documents unless an explicit finance permission path applies.
- A payment-request creator, verifier, auditor, approver, and finance manager each receive only their intended category-specific access.
- A registered document cannot be removed through the unregistered-object deletion path.
- Object update cannot move an object into another VDC's path.
- Member-photo upload, view, update, and delete permissions are tested independently.
- Bucket-level public/private settings and signed-URL behaviour are inspected separately; object RLS policies alone do not establish safe bucket configuration.

## Important limitations

- Supabase-managed `auth` and `storage` schemas must not be blindly recreated from this inventory.
- The Storage policies are custom project configuration and must be preserved/reviewed as explicit customisations in any future baseline.
- This inventory does not include Storage bucket configuration, lifecycle settings, managed Storage triggers, or complete function dependency/ownership metadata.
- Catalog inspection is not a substitute for API-level tests with real JWTs.
- Do not apply repository migrations wholesale to the preview project or a new project until the 96-entry preview ledger and repository history have been semantically reconciled.
- No respondent-response tables, answer-capture endpoints, capture RPCs, Edge Functions, response UI, offline response queue, or fieldwork activation are authorised by this document.

## Next verification sequence

1. Obtain a schema-only baseline through a controlled environment that does not require the user to operate a local computer.
2. Preserve custom Storage policies and required private-schema functions as reviewed project customisations.
3. Build a clean local Supabase environment from a verified baseline.
4. Run Auth/JWT-backed, API-level RLS tests for two synthetic VDC tenants.
5. Use Playwright for browser acceptance after the backend fixture and API tests are stable.
6. Keep all work on draft feature branches; no merge or hosted mutation without explicit approval.
