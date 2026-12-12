-- Run after the disposable fixture and provisioning migration.
do $test$
declare
  v_member_id uuid;
  v_account_count integer;
  v_status text;
  v_security_definer boolean;
  v_search_path text[];
  v_trigger_count integer;
begin
  -- Confirm the fixture models the existing production trigger binding.
  select count(*) into v_trigger_count
  from pg_trigger t
  where t.tgrelid = 'public.membership_applications'::regclass
    and t.tgname = 'applications_register_approved_member'
    and t.tgfoid = 'public.register_approved_applicant()'::regprocedure
    and t.tgenabled = 'O'
    and not t.tgisinternal;
  if v_trigger_count <> 1 then
    raise exception 'Expected exactly one enabled membership-approval trigger bound to register_approved_applicant()';
  end if;

  -- Backfill creates a pending account without changing membership status.
  select account_status into v_status
  from public.user_accounts
  where id = '00000000-0000-0000-0000-000000000101';
  if v_status is distinct from 'pending' then
    raise exception 'Existing approved member was not backfilled as pending';
  end if;

  insert into public.membership_applications
    (id, full_name, category, application_status, applicant_user_id, vdc_id)
  values
    ('00000000-0000-0000-0000-000000000401',
     'Newly approved member', 'ordinary', 'pending',
     '00000000-0000-0000-0000-000000000102',
     '00000000-0000-0000-0000-000000000301');

  update public.membership_applications
  set application_status = 'approved'
  where id = '00000000-0000-0000-0000-000000000401';

  select id into v_member_id
  from public.members
  where source_application_id = '00000000-0000-0000-0000-000000000401';

  if v_member_id is null then
    raise exception 'Approval trigger did not create a linked member';
  end if;

  select count(*) into v_account_count
  from public.user_accounts
  where id = '00000000-0000-0000-0000-000000000102'
    and member_id = v_member_id
    and account_status = 'pending';
  if v_account_count <> 1 then
    raise exception 'Approval did not create exactly one pending linked account';
  end if;

  -- Repeated UPDATE OF application_status must not duplicate the member/account.
  update public.membership_applications
  set application_status = 'approved'
  where id = '00000000-0000-0000-0000-000000000401';

  select count(*) into v_account_count
  from public.members
  where source_application_id = '00000000-0000-0000-0000-000000000401';
  if v_account_count <> 1 then
    raise exception 'Repeated approval created duplicate members';
  end if;

  select count(*) into v_account_count
  from public.user_accounts
  where id = '00000000-0000-0000-0000-000000000102';
  if v_account_count <> 1 then
    raise exception 'Repeated approval created duplicate user accounts';
  end if;

  -- Approval without a linked auth user creates the member but no login account.
  insert into public.membership_applications
    (id, full_name, category, application_status, applicant_user_id, vdc_id)
  values
    ('00000000-0000-0000-0000-000000000402',
     'Approved member without login', 'ordinary', 'pending', null,
     '00000000-0000-0000-0000-000000000301');
  update public.membership_applications
  set application_status = 'approved'
  where id = '00000000-0000-0000-0000-000000000402';

  if not exists (
    select 1 from public.members
    where source_application_id = '00000000-0000-0000-0000-000000000402'
      and user_id is null
  ) then
    raise exception 'Approved unlinked application did not create its member record';
  end if;

  select count(*) into v_account_count
  from public.user_accounts ua
  join public.members m on m.id = ua.member_id
  where m.source_application_id = '00000000-0000-0000-0000-000000000402';
  if v_account_count <> 0 then
    raise exception 'An unlinked applicant unexpectedly received a login account';
  end if;

  select p.prosecdef, p.proconfig
  into v_security_definer, v_search_path
  from pg_proc p
  where p.oid = 'public.register_approved_applicant()'::regprocedure;
  if not v_security_definer or not (coalesce(v_search_path, array[]::text[]) @> array['search_path=""']) then
    raise exception 'Provisioning trigger function must be SECURITY DEFINER with an empty search_path';
  end if;
end;
$test$;
