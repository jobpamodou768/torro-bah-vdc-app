-- Minimal synthetic fixture for lifecycle identity-read policy migration.
create role authenticated nologin;
create schema auth;
create schema private;
create or replace function auth.uid() returns uuid language sql stable as $$ select null::uuid $$;
create or replace function private.is_approved_vdc_member(uuid) returns boolean language sql stable as $$ select false $$;
create or replace function public.has_vdc_financial_permission(uuid,text) returns boolean language sql stable as $$ select false $$;
create or replace function public.has_vdc_permission(text,uuid) returns boolean language sql stable as $$ select false $$;
grant usage on schema auth,private to authenticated;
grant execute on function auth.uid() to authenticated;

create table public.financial_transactions(id uuid, vdc_id uuid, created_by uuid);
create table public.financial_ledger_entries(transaction_id uuid, vdc_id uuid);
create table public.financial_transaction_approvals(transaction_id uuid, vdc_id uuid);
create table public.financial_transaction_postings(transaction_id uuid, vdc_id uuid);
create table public.financial_action_receipts(actor_user_id uuid, recipient_user_id uuid, vdc_id uuid);
create table public.financial_transaction_receipts(actor_user_id uuid, recipient_user_id uuid, vdc_id uuid);
create table public.research_device_registrations(id uuid, user_id uuid, vdc_id uuid);
create table public.research_device_key_versions(user_id uuid, vdc_id uuid);
create table public.research_device_sync_batches(user_id uuid, vdc_id uuid);
create table public.research_device_events(device_registration_id uuid, vdc_id uuid);
create table public.research_governance_authorities(id uuid, delegated_to uuid, vdc_id uuid);
create table public.research_governance_authority_events(authority_id uuid, vdc_id uuid);

do $fixture$
declare
  t text;
  p text;
  entries text[][] := array[
    ['financial_transactions','financial_transactions_view'],
    ['financial_ledger_entries','financial_ledger_entries_view'],
    ['financial_transaction_approvals','financial_transaction_approvals_view'],
    ['financial_transaction_postings','financial_transaction_postings_view'],
    ['financial_action_receipts','financial_action_receipts_read'],
    ['financial_transaction_receipts','financial_transaction_receipts_view'],
    ['research_device_registrations','research_device_registrations_read'],
    ['research_device_key_versions','research_device_key_versions_read'],
    ['research_device_sync_batches','research_device_sync_batches_read'],
    ['research_device_events','research_device_events_read'],
    ['research_governance_authorities','research_governance_authorities_read'],
    ['research_governance_authority_events','research_governance_authority_events_read']
  ];
  i integer;
begin
  for i in 1..array_length(entries,1) loop
    t := entries[i][1]; p := entries[i][2];
    execute format('alter table public.%I enable row level security',t);
    execute format('create policy %I on public.%I for select to authenticated using (true)',p,t);
  end loop;
end;
$fixture$;
