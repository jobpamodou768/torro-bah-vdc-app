-- Durable server-only receipt for Storage objects that could not be
-- compensated after a failed metadata/member-link operation.
create table if not exists public.vdc_file_cleanup_queue (
  id uuid primary key default gen_random_uuid(),
  storage_bucket text not null check (storage_bucket in ('vdc-documents','vdc-member-photos')),
  object_path text not null check (length(object_path) between 1 and 1024),
  vdc_id uuid not null,
  actor_user_id uuid not null,
  member_id uuid,
  document_category text,
  reason text not null check (length(reason) between 1 and 120),
  attempt_count integer not null default 0 check (attempt_count >= 0),
  created_at timestamptz not null default now(),
  last_attempt_at timestamptz,
  resolved_at timestamptz,
  last_error text
);

create index if not exists vdc_file_cleanup_queue_pending_idx
  on public.vdc_file_cleanup_queue (created_at)
  where resolved_at is null;

alter table public.vdc_file_cleanup_queue enable row level security;
revoke all on table public.vdc_file_cleanup_queue from public, anon, authenticated;
grant all on table public.vdc_file_cleanup_queue to service_role;
