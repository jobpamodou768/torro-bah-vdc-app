-- ADDITIVE CATALOG MIGRATION — RESEARCH & STATISTICS.
-- Adds permission definitions only. It deliberately creates NO role mappings,
-- assignments, VDC-specific grants, or data records.
-- Do not apply to a hosted Supabase project without the approved release process.

begin;

with expected(permission_code, permission_name, description) as (
 values
  ('manage_research','Manage Research','Create and manage research studies, questionnaires and instruments.'),
  ('collect_research','Collect Research Data','Conduct authorised research interviews and submit responses.'),
  ('review_research','Review Research Submissions','Independently review submitted research interviews and findings.'),
  ('verify_research','Verify Research Data','Independently verify reviewed research records and findings.'),
  ('approve_research_findings','Approve Research Findings','Approve verified research findings before publication review.'),
  ('publish_research_statistics','Publish Research Statistics','Authorise publication of approved and disclosure-cleared statistics.'),
  ('view_research_aggregates','View Research Aggregates','View approved aggregate research statistics and released snapshots.'),
  ('view_restricted_research','View Restricted Research','Access specifically authorised restricted research records through audited workflows.'),
  ('audit_research_history','Audit Research History','Inspect authorised research audit events and workflow history.'),
  ('manage_research_devices','Manage Research Devices','Approve, suspend, reactivate and revoke registered research devices.'),
  ('manage_external_statistics','Manage External Statistics','Register and maintain external statistical sources and observations.'),
  ('review_external_statistics','Review External Statistics','Independently review external statistical observations.'),
  ('approve_external_statistics','Approve External Statistics','Approve reviewed external statistical observations.'),
  ('view_external_statistics','View External Statistics','View approved external statistical sources, observations and comparisons.')
)
insert into public.permissions(permission_code,permission_name,description)
select permission_code,permission_name,description
from expected
on conflict (permission_code) do nothing;

do $migration_check$
declare v_missing text;
begin
 with expected(permission_code,permission_name,description) as (
  values
   ('manage_research','Manage Research','Create and manage research studies, questionnaires and instruments.'),
   ('collect_research','Collect Research Data','Conduct authorised research interviews and submit responses.'),
   ('review_research','Review Research Submissions','Independently review submitted research interviews and findings.'),
   ('verify_research','Verify Research Data','Independently verify reviewed research records and findings.'),
   ('approve_research_findings','Approve Research Findings','Approve verified research findings before publication review.'),
   ('publish_research_statistics','Publish Research Statistics','Authorise publication of approved and disclosure-cleared statistics.'),
   ('view_research_aggregates','View Research Aggregates','View approved aggregate research statistics and released snapshots.'),
   ('view_restricted_research','View Restricted Research','Access specifically authorised restricted research records through audited workflows.'),
   ('audit_research_history','Audit Research History','Inspect authorised research audit events and workflow history.'),
   ('manage_research_devices','Manage Research Devices','Approve, suspend, reactivate and revoke registered research devices.'),
   ('manage_external_statistics','Manage External Statistics','Register and maintain external statistical sources and observations.'),
   ('review_external_statistics','Review External Statistics','Independently review external statistical observations.'),
   ('approve_external_statistics','Approve External Statistics','Approve reviewed external statistical observations.'),
   ('view_external_statistics','View External Statistics','View approved external statistical sources, observations and comparisons.')
 )
 select string_agg(e.permission_code, ', ')
 into v_missing
 from expected e
 left join public.permissions p on p.permission_code=e.permission_code
 where p.permission_code is null
    or p.permission_name is distinct from e.permission_name
    or p.description is distinct from e.description;

 if v_missing is not null then
  raise exception 'Research permission catalogue mismatch: %',v_missing;
 end if;
end;
$migration_check$;

commit;
