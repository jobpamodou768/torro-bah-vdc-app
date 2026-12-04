-- Provision a pending login account whenever a membership application is fully approved.
-- The member must still pass the existing independent account-approval workflow.
create or replace function public.register_approved_applicant()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  created_member_id uuid;
begin
  if new.application_status = 'approved'
     and old.application_status is distinct from 'approved' then
    insert into public.members (
      full_name, phone, email, category, status,
      residential_status, current_residence, registration_date,
      source_application_id, vdc_id, user_id
    )
    values (
      new.full_name, new.phone, new.email, new.category, 'approved',
      new.residential_status, new.current_residence, current_date,
      new.id, new.vdc_id, new.applicant_user_id
    )
    on conflict (source_application_id)
      where source_application_id is not null
      do nothing
    returning id into created_member_id;

    if created_member_id is null then
      select m.id into created_member_id
      from public.members m
      where m.source_application_id = new.id;
    end if;

    if new.applicant_user_id is not null and created_member_id is not null then
      insert into public.user_accounts (id, member_id, account_status, status_reason)
      values (
        new.applicant_user_id,
        created_member_id,
        'pending',
        'Membership approved; awaiting account activation'
      )
      on conflict do nothing;
    end if;
  end if;
  return new;
end;
$function$;

-- Repair approved, linked memberships created before this provisioning fix.
-- Never overwrite an existing account status or account-to-member association.
insert into public.user_accounts (id, member_id, account_status, status_reason)
select m.user_id, m.id, 'pending',
       'Membership approved; awaiting account activation'
from public.members m
where m.status = 'approved'
  and m.user_id is not null
  and not exists (
    select 1 from public.user_accounts ua where ua.id = m.user_id
  )
  and not exists (
    select 1 from public.user_accounts ua where ua.member_id = m.id
  )
on conflict do nothing;
