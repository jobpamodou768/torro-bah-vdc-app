-- Revalidate the candidate and selected position at decision time.
-- This prevents a pending request becoming effective after a member or position
-- has been suspended, moved, or deactivated.
begin;

create or replace function public.record_officer_appointment_decision(
  p_appointment_id uuid,
  p_decision text,
  p_comments text default null
)
returns text
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_appointment public.vdc_officer_appointments%rowtype;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_decision not in ('approved','rejected') then raise exception 'Invalid appointment decision'; end if;

  select * into v_appointment
  from public.vdc_officer_appointments
  where id=p_appointment_id
  for update;

  if not found then raise exception 'Appointment request not found'; end if;
  if not public.has_vdc_permission('approve_members',v_appointment.vdc_id) then
    raise exception 'You are not authorised to approve officer appointments';
  end if;
  if v_appointment.status <> 'pending' then raise exception 'This appointment is no longer pending'; end if;
  if v_appointment.appointed_by=auth.uid() then
    raise exception 'You cannot approve your own appointment request';
  end if;
  if exists (
    select 1 from public.user_accounts ua
    where ua.member_id=v_appointment.member_id and ua.id=auth.uid()
  ) then
    raise exception 'The appointed candidate cannot approve their own appointment';
  end if;

  if p_decision='approved' then
    if not exists (
      select 1 from public.members m
      where m.id=v_appointment.member_id
        and m.vdc_id=v_appointment.vdc_id
        and m.status='approved'
    ) then
      raise exception 'The candidate is no longer an approved member of this VDC';
    end if;

    if v_appointment.role_id is not null and not exists (
      select 1 from public.roles r
      where r.id=v_appointment.role_id
        and r.is_active=true
        and r.role_code <> 'system_admin'
    ) then
      raise exception 'The selected application role is no longer eligible for appointment';
    end if;

    if v_appointment.custom_position_id is not null and not exists (
      select 1 from public.vdc_custom_positions cp
      where cp.id=v_appointment.custom_position_id
        and cp.vdc_id=v_appointment.vdc_id
        and cp.is_active=true
    ) then
      raise exception 'The selected custom position is no longer active in this VDC';
    end if;
  end if;

  if p_decision='rejected' and length(btrim(coalesce(p_comments,'')))=0 then
    raise exception 'A written rejection reason is required';
  end if;

  update public.vdc_officer_appointments
  set status=p_decision, approved_by=auth.uid(), approved_at=now(),
      approval_notes=nullif(btrim(p_comments),''), updated_at=now()
  where id=p_appointment_id;

  if p_decision='approved'
     and v_appointment.role_id is not null
     and v_appointment.record_scope='official' then
    insert into public.member_role_assignments
      (member_id,role_id,vdc_id,start_date,end_date,is_active,notes)
    values
      (v_appointment.member_id,v_appointment.role_id,v_appointment.vdc_id,
       v_appointment.start_date,v_appointment.end_date,true,
       concat_ws(E'\\n',nullif(v_appointment.notes,''),'Approved appointment: '||v_appointment.id::text));
  end if;
  return p_decision;
end;
$function$;

do $verify$
begin
  if not exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public'
      and p.proname='record_officer_appointment_decision'
      and p.prosecdef
      and pg_get_userbyid(p.proowner)='postgres'
      and coalesce(array_to_string(p.proconfig,','),'') like '%search_path=%'
      and position('The candidate is no longer an approved member of this VDC' in pg_get_functiondef(p.oid)) > 0
      and position('The selected custom position is no longer active in this VDC' in pg_get_functiondef(p.oid)) > 0
  ) then
    raise exception 'Security verification failed for appointment decision revalidation';
  end if;
end;
$verify$;

commit;