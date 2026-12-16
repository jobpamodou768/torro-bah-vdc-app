-- A financial approval limit must be recorded and approved by two different officers.
-- Existing rows are checked before constraint validation; no records are rewritten.
alter table public.financial_approval_limits
  add constraint financial_approval_limits_distinct_officers
  check (recorded_by is distinct from approved_by) not valid;

alter table public.financial_approval_limits
  validate constraint financial_approval_limits_distinct_officers;
