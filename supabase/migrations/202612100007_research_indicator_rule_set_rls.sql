-- Fail-closed protection for the immutable metadata rule-set catalogue.
-- The catalogue is read only by SECURITY DEFINER validation RPCs; clients receive
-- no direct table grants and intentionally have no row-level read policy.
begin;

alter table public.research_indicator_metadata_rule_sets enable row level security;
revoke all on public.research_indicator_metadata_rule_sets from public, anon, authenticated;

commit;
