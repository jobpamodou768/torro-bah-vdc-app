-- Resolve the Supabase auth_rls_initplan warnings without changing policy logic.
-- Only the 17 policies identified by the advisor are touched. Wrapping auth.uid()
-- in a scalar SELECT evaluates it once per statement rather than once per row.
begin;

do $migration$
declare
  p record;
  v_using text;
  v_check text;
  v_roles text;
begin
  for p in
    select *
    from pg_policies
    where schemaname = 'public'
      and (tablename, policyname) in (
        ('financial_approvals','financial_approvals_insert'),
        ('members','members_select_own_linked_record'),
        ('research_device_events','research_device_events_read'),
        ('research_device_key_versions','research_device_key_versions_read'),
        ('research_device_registrations','research_device_registrations_read'),
        ('research_device_sync_batches','research_device_sync_batches_read'),
        ('research_enumerator_assignment_events','research_enumerator_assignment_events_read'),
        ('research_enumerator_assignments','research_enumerator_assignments_read'),
        ('research_fieldwork_authorization_events','research_fieldwork_authorization_events_read'),
        ('research_fieldwork_authorizations','research_fieldwork_authorizations_read'),
        ('research_governance_authorities','research_governance_authorities_read'),
        ('research_governance_authority_events','research_governance_authority_events_read'),
        ('research_participant_consent_events','research_participant_consent_events_read'),
        ('research_participant_consents','research_participant_consents_read'),
        ('user_accounts','Users can view own account'),
        ('vdc_custom_positions','vdc_custom_positions_insert'),
        ('vdc_documents','vdc_documents_select')
      )
      and (
        regexp_replace(coalesce(qual, ''), '\\(select auth\\.uid\\(\\)\\)', '', 'g') like '%auth.uid()%'
        or regexp_replace(coalesce(with_check, ''), '\\(select auth\\.uid\\(\\)\\)', '', 'g') like '%auth.uid()%'
      )
  loop
    v_using := case when p.qual is null then null
      else replace(p.qual, 'auth.uid()', '(select auth.uid())') end;
    v_check := case when p.with_check is null then null
      else replace(p.with_check, 'auth.uid()', '(select auth.uid())') end;
    select string_agg(quote_ident(role_name::text), ', ' order by role_name::text)
      into v_roles
      from unnest(p.roles) as role_name;

    execute format('drop policy %I on %I.%I',
      p.policyname, p.schemaname, p.tablename);

    execute format(
      'create policy %I on %I.%I as %s for %s to %s%s%s',
      p.policyname, p.schemaname, p.tablename, p.permissive, p.cmd, v_roles,
      case when v_using is null then '' else format(' using (%s)', v_using) end,
      case when v_check is null then '' else format(' with check (%s)', v_check) end
    );
  end loop;

  if exists (
    select 1
    from pg_policies
    where schemaname = 'public'
      and (tablename, policyname) in (
        ('financial_approvals','financial_approvals_insert'),
        ('members','members_select_own_linked_record'),
        ('research_device_events','research_device_events_read'),
        ('research_device_key_versions','research_device_key_versions_read'),
        ('research_device_registrations','research_device_registrations_read'),
        ('research_device_sync_batches','research_device_sync_batches_read'),
        ('research_enumerator_assignment_events','research_enumerator_assignment_events_read'),
        ('research_enumerator_assignments','research_enumerator_assignments_read'),
        ('research_fieldwork_authorization_events','research_fieldwork_authorization_events_read'),
        ('research_fieldwork_authorizations','research_fieldwork_authorizations_read'),
        ('research_governance_authorities','research_governance_authorities_read'),
        ('research_governance_authority_events','research_governance_authority_events_read'),
        ('research_participant_consent_events','research_participant_consent_events_read'),
        ('research_participant_consents','research_participant_consents_read'),
        ('user_accounts','Users can view own account'),
        ('vdc_custom_positions','vdc_custom_positions_insert'),
        ('vdc_documents','vdc_documents_select')
      )
      and (
        regexp_replace(coalesce(qual, ''), '\\(select auth\\.uid\\(\\)\\)', '', 'g') like '%auth.uid()%'
        or regexp_replace(coalesce(with_check, ''), '\\(select auth\\.uid\\(\\)\\)', '', 'g') like '%auth.uid()%'
      )
  ) then
    raise exception 'RLS auth.uid() initplan optimization incomplete';
  end if;
end;
$migration$;

commit;
