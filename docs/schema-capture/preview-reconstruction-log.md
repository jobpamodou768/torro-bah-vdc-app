# Preview schema reconstruction log

**Date:** 30 November 2026  
**Preview project:** `vnzqwjzqbijilppzanod` — Torro Bah Finance Preview  
**Source project:** `epijlomphuouyrucwcqg` — production  
**Data handling:** schema and catalog definitions only; no production application rows, Auth users, credentials, or financial records copied.

## Applied to the empty preview project

1. Created the 32 public base tables from the catalog-derived table draft.
2. Applied 110 CHECK / PRIMARY KEY / UNIQUE constraints first, then 75 foreign keys. The initial all-in-one constraints attempt exposed a dependency-order issue (foreign keys were listed before referenced primary keys); it rolled back atomically. The corrected two-phase application succeeded.
3. Applied the 19 standalone indexes.
4. Enabled RLS on all 32 public tables.
5. Created all 36 public functions from the captured definitions, in eight manageable batches.
6. Created all 57 public RLS policies.
7. Created all 23 non-internal public triggers.
8. Created `public.membership_number_seq` with the captured bigint, start, increment, min, max, cycle and cache settings.
9. Applied the reviewed function search-path/trigger-function restrictions, policy-derived table privilege allowlist, receipt-table read-only grants, and explicit function EXECUTE allowlist.

## Preview verification

Catalog counts match production's captured baseline:

| Object | Production capture | Preview |
|---|---:|---:|
| Public tables | 32 | 32 |
| Columns | 348 | 348 |
| Constraints | 185 | 185 |
| Indexes | 71 | 71 |
| RLS policies | 57 | 57 |
| Non-internal public triggers | 23 | 23 |
| Public functions | 36 | 37 (includes preview-only secure actor-label RPC) |
| RLS-enabled public tables | 32 | 32 |

Privilege checks:
- No anonymous data privileges on any of the 32 public tables.
- Authenticated: SELECT on 27 tables, INSERT on 16, UPDATE on 11, DELETE on 0, TRUNCATE on 0.
- Receipt table: authenticated SELECT only; no client INSERT/UPDATE/DELETE/TRUNCATE.
- Membership sequence: authenticated USAGE only; anon has no USAGE.

Security Advisor:
- Five tables have RLS but no policies and remain inaccessible: `account_status_history`, `delegations`, `membership_categories`, `membership_status_history`, and `test_table`.
- Four mutable search-path warnings are absent after the function hardening.
- No anonymous SECURITY DEFINER execution warnings remain.
- Fourteen authenticated-callable SECURITY DEFINER functions remain intentionally exposed for the captured authenticated workflows/helpers. They are explicitly granted to `authenticated`, not `anon` or `PUBLIC`; the Advisor still flags them because they are SECURITY DEFINER RPCs.
- No preview health-advisor findings.

## Not yet completed

- Preview contains schema only; it has no synthetic VDC/member/Auth test accounts or financial test records.
- Browser-based tests for Treasurer, Secretary General, Chairperson and Auditor have not been run.
- Currency design is documented separately. The GMD-only delegation constraint has not been loosened, and no exchange rates or currency data have been invented.
- Preview hosting/configuration still needs a separate origin and preview Supabase URL/publishable key. Do not deploy preview under the production GitHub Pages origin with the current service-worker scope/cache behaviour.
- The production project was not used for schema reconstruction; production financial data and payment statuses were not altered by preview setup.

## Preview-only finance actor lookup

A 37th public function, `get_financial_actor_labels(target_vdc_id, target_user_ids)`, was added to the preview and feature branch. It is SECURITY DEFINER with an empty search_path and returns only names/active roles for IDs referenced by the current VDC's finance records. Finance officers must hold a finance permission; non-finance request participants can see only the actor/recipient identities on receipts where they are themselves actor or recipient. The function is executable by authenticated only, not anon or PUBLIC.

The app now calls this RPC instead of directly querying other members' records, avoiding a role-visibility/RLS gap for Treasurer and Auditor. Preview advisor count for authenticated-callable SECURITY DEFINER functions is consequently 15 (the original 14 plus this tightly scoped identity lookup). This is expected and remains a code-level review item.


## Preview-safe app configuration groundwork

- The Supabase URL, publishable key and password-reset redirect are now read from `config.js`; the application code no longer embeds a production endpoint/key or reset URL.
- `config.js` currently contains the production public client configuration for the production app. It contains no service-role key.
- The production service worker now uses a production-only cache prefix, removes only its own previous cache (plus the known legacy v19 cache), and caches only same-origin GET requests. It no longer deletes unrelated apps' caches on the shared GitHub Pages origin.
- The preview still must receive its own preview `config.js`, separate path/origin and service-worker cache prefix before browser testing. No preview web deployment has been made.
